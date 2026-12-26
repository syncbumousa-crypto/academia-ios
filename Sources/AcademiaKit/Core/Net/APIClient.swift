import Foundation

/// أخطاء الخادم دائمًا `{error:"<رمز>", …}` بحالة HTTP لها معنى، و٥٠٠ = `{error:"server", ref}`.
enum APIError: Error, LocalizedError, Sendable {
    case server(code: String, status: Int, ref: String?, extra: [String: JSONValue])
    case wrongCommunity(expected: String, got: String?)
    case offline
    case decoding(String)

    var status: Int? { if case .server(_, let s, _, _) = self { return s }; return nil }
    var code: String? { if case .server(let c, _, _, _) = self { return c }; return nil }
    var isAuth: Bool { status == 401 }

    var errorDescription: String? {
        switch self {
        case .offline: return L("تعذّر الوصول إلى الخادم — تحقّق من اتصالك", "Couldn't reach the server — check your connection")
        case .wrongCommunity: return L("وصلت بيانات مجتمعٍ آخر — أُهملت", "Data from another community arrived — ignored")
        case .decoding(let m): return L("ردٌّ لم يُفهم", "Unreadable response") + " (\(m))"
        case .server(let code, let status, let ref, _):
            switch code {
            case "bad": return L("الإيميل أو كلمة المرور غير صحيحة", "Wrong email or password")
            case "taken": return L("هذا الإيميل مسجَّل — سجّل دخولك", "This email is registered — sign in")
            case "name": return L("اكتب اسمك", "Write your name")
            case "email": return L("اكتب إيميلًا صحيحًا", "Write a valid email")
            case "pass": return L("كلمة المرور ٦ أحرف فأكثر", "Password must be 6+ characters")
            case "current": return L("كلمة المرور الحالية غير صحيحة", "Current password is wrong")
            case "auth", "login": return L("سجّل دخولك أولًا", "Sign in first")
            case "self": return L("لا تقدر تعجب بمساهمتك", "You can't like your own contribution")
            case "duplicate": return L("لديك مساهمة بالفعل في هذا القسم", "You already have a contribution here")
            case "too-big": return L("المساهمة أكبر من المسموح", "Contribution is too large")
            case "rate": return L("مهلًا قليلًا ثم أعد المحاولة", "Slow down a little and try again")
            case "server": return L("خطأ في الخادم", "Server error") + (ref.map { " · \($0)" } ?? "")
            default: return "\(code) (\(status))"
            }
        }
    }
}

/// جسر الخادم — ما يفعله `platform/api-base.js` في المتصفّح، بعينه:
/// عنوان الدالّة، ورمز `Bearer` من الجرّة، و`?com=` في العنوان لا في ترويسة (فلا يختلط خبءُ مجتمعٍ بمجتمع)،
/// والتحقّق من `x-com` في الردّ قبل قبول أي بيانات.
actor APIClient {
    static let shared = APIClient()

    static let base = URL(string: "https://cyuufavrbqyqywhftbjw.supabase.co/functions/v1/api")!
    static let functionsRoot = "https://cyuufavrbqyqywhftbjw.supabase.co/functions/v1"
    static let site = URL(string: "https://acdemia.com/")!
    static let storagePublic = "https://cyuufavrbqyqywhftbjw.supabase.co/storage/v1/object/public/books/"

    private let session: URLSession
    private let tokens: TokenStore
    /// يُنادى عند ٤٠١ من مسارٍ يحتاج جلسة — فيرجع التطبيق إلى وضع الزائر دون أن يمحو المسوّدات
    var onUnauthorized: (@Sendable () -> Void)?

    init(tokens: TokenStore = .shared) {
        let cfg = URLSessionConfiguration.default
        cfg.httpShouldSetCookies = false
        cfg.httpCookieAcceptPolicy = .never
        cfg.requestCachePolicy = .useProtocolCachePolicy
        cfg.urlCache = URLCache(memoryCapacity: 16 << 20, diskCapacity: 256 << 20)
        cfg.timeoutIntervalForRequest = 25
        self.session = URLSession(configuration: cfg)
        self.tokens = tokens
    }

    func setUnauthorizedHandler(_ h: @escaping @Sendable () -> Void) { onUnauthorized = h }

    enum Method: String { case get = "GET", post = "POST", put = "PUT", patch = "PATCH", delete = "DELETE" }

    struct Request: Sendable {
        var method: Method = .get
        var path: String               // مثل "/posts"
        var query: [URLQueryItem] = []
        var body: Data? = nil
        var contentType: String? = "application/json"
        var community: Community? = nil
        var revalidate = false          // `cache: no-cache` للكتالوج كما في الموقع
    }

    func data(_ r: Request) async throws -> (Data, HTTPURLResponse) {
        // لصقٌ نصّيّ صريح: المسارات تبدأ بـ`/` وقد تحوي `/` داخلها (`/groups/mine`)
        guard var comps = URLComponents(string: Self.base.absoluteString + r.path) else { throw APIError.offline }
        var items = r.query
        if let com = r.community?.queryValue { items.append(URLQueryItem(name: "com", value: com)) }
        comps.queryItems = items.isEmpty ? nil : items
        // الخادم يحسب `+` مسافةً في الاستعلام — نرمّزها صراحة
        comps.percentEncodedQuery = comps.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")

        guard let url = comps.url else { throw APIError.offline }
        var req = URLRequest(url: url)
        req.httpMethod = r.method.rawValue
        if r.revalidate { req.cachePolicy = .reloadRevalidatingCacheData }
        if let tok = tokens.token { req.setValue("Bearer \(tok)", forHTTPHeaderField: "Authorization") }
        if let body = r.body {
            req.httpBody = body
            if let ct = r.contentType { req.setValue(ct, forHTTPHeaderField: "Content-Type") }
        }

        let (data, resp): (Data, URLResponse)
        do { (data, resp) = try await session.data(for: req) }
        catch { throw APIError.offline }
        guard let http = resp as? HTTPURLResponse else { throw APIError.offline }

        // المجتمع الصحيح وإلا أُهمل الردّ (`platform/com.js` يفعل الشيء نفسه)
        if let want = r.community, (200..<300).contains(http.statusCode) {
            let got = http.value(forHTTPHeaderField: "x-com")
            if let got, got != want.serverTag { throw APIError.wrongCommunity(expected: want.serverTag, got: got) }
        }

        guard (200..<300).contains(http.statusCode) else {
            let obj = (try? JSONDecoder().decode([String: JSONValue].self, from: data)) ?? [:]
            let code = obj["error"]?.string ?? (http.statusCode == 401 ? "auth" : "http")
            if http.statusCode == 401, tokens.token != nil, r.path.hasPrefix("/auth/me") || code == "auth" {
                onUnauthorized?()
            }
            throw APIError.server(code: code, status: http.statusCode, ref: obj["ref"]?.string, extra: obj)
        }
        return (data, http)
    }

    func json<T: Decodable>(_ r: Request, as: T.Type = T.self) async throws -> T {
        let (data, _) = try await data(r)
        do { return try JSONDecoder().decode(T.self, from: data) }
        catch { throw APIError.decoding(String(describing: error).prefix(160).description) }
    }

    static func body<T: Encodable>(_ v: T) -> Data? { try? JSONEncoder().encode(v) }

    // MARK: - عناوين الأصول

    /// يحوّل مسارات الأصول في البيانات إلى عناوين مطلقة:
    /// `/api/media/<k>` ⇐ الدالّة · `assets/…` ⇐ جذر الموقع · `../assets/…` ⇐ جذر الموقع كذلك (الصفحة على عمقٍ واحد)
    static func assetURL(_ raw: String?) -> URL? {
        guard var s = raw?.trimmingCharacters(in: .whitespaces), !s.isEmpty else { return nil }
        if s.hasPrefix("data:") { return URL(string: s) }
        if s.hasPrefix("http://") || s.hasPrefix("https://") { return URL(string: s) }
        if s.hasPrefix("/api/") { return URL(string: functionsRoot + s) }
        while s.hasPrefix("../") { s.removeFirst(3) }
        if s.hasPrefix("/") { s.removeFirst() }
        return URL(string: s, relativeTo: site)?.absoluteURL
    }

    /// صورة مساهمٍ منقولة من منتدى STKFUPM ⇐ نسختُها عندنا (‎/api/avatar‎): الخادمُ يجلبها أوّلَ مرّة ويحفظها
    static func avatarMirror(_ url: URL?) -> URL? {
        guard let url, url.host == "community.stkfupm.com" else { return nil }
        var c = URLComponents(string: functionsRoot + "/api/avatar")
        c?.queryItems = [URLQueryItem(name: "u", value: url.absoluteString)]
        return c?.url
    }

    /// صور البطائق تُخبز ثلاثًا: `original/` ⇐ `light/` أو `dark/` حسب الجلد
    static func cardImageVariant(_ html: String, dark: Bool) -> String {
        html.replacingOccurrences(of: "assets/cards/original/", with: "assets/cards/\(dark ? "dark" : "light")/")
    }
}
