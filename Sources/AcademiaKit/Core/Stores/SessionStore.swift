import Foundation
import Observation

/// الحساب: إيميل وكلمة مرور فقط، ورمز استرجاعٍ يُعرض مرة. حسابٌ واحد لكل المجتمعات.
/// الزائر يقرأ كل ما هو عام، ويذاكر ويختبر (تُحفظ اختباراته محليًّا ثم تُضمّ عند إنشاء الحساب).
@MainActor
@Observable
final class SessionStore {
    private(set) var user: PublicUser?
    private(set) var checking = false
    /// يُعرض بعد الإنشاء أو الاسترجاع — «حفظته» هو المخرج الوحيد
    var pendingRecoveryCode: String?
    private var lastAttempt = Date.distantPast
    @ObservationIgnored private var pretending = false

    var isSignedIn: Bool { user != nil }
    var uid: String? { user?.id }

    init() {
        user = LocalPrefs.get("user", as: PublicUser.self)
        // كل إغلاقٍ يأسر `self` ضعيفًا بنفسه — لا يُشار إلى متغيّرٍ مأسور من إغلاقٍ متزامن
        let handler: @Sendable () -> Void = { [weak self] in
            Task { @MainActor [weak self] in self?.dropToGuest() }
        }
        Task { await APIClient.shared.setUnauthorizedHandler(handler) }
    }

    /// عند الإقلاع: ٢٠٠ يحدّث، ٤٠١ يرجع زائرًا (الجلسة ستون يومًا بلا تجديد)
    func reconcile() async {
        guard !pretending else { return }
        guard TokenStore.shared.token != nil else { user = nil; return }
        checking = true; defer { checking = false }
        do {
            let r: MeResponse = try await APIClient.shared.json(.init(path: "/auth/me"))
            setUser(r.user)
        } catch let e as APIError where e.isAuth {
            dropToGuest()
        } catch { /* بلا شبكة: يبقى المستخدم كما حُفظ */ }
    }

    func login(email: String, password: String) async throws {
        try throttle()
        struct B: Encodable { let email: String; let password: String }
        let r: AuthResponse = try await APIClient.shared.json(.init(method: .post, path: "/auth/login", body: APIClient.body(B(email: email.trimmingCharacters(in: .whitespaces).lowercased(), password: password))))
        TokenStore.shared.save(r.tok)
        setUser(r.user)
    }

    func join(name: String, email: String, password: String) async throws {
        try throttle()
        guard password.count >= 6 else { throw APIError.server(code: "pass", status: 400, ref: nil, extra: [:]) }
        struct B: Encodable { let name: String; let email: String; let password: String }
        let r: AuthResponse = try await APIClient.shared.json(.init(method: .post, path: "/auth/join", body: APIClient.body(B(name: name, email: email.trimmingCharacters(in: .whitespaces).lowercased(), password: password))))
        TokenStore.shared.save(r.tok)
        setUser(r.user)
        pendingRecoveryCode = r.recovery
    }

    func recover(email: String, code: String, newPassword: String) async throws {
        try throttle()
        struct B: Encodable { let email: String; let code: String; let password: String }
        let r: AuthResponse = try await APIClient.shared.json(.init(method: .post, path: "/auth/recover", body: APIClient.body(B(email: email.lowercased(), code: code.uppercased(), password: newPassword))))
        TokenStore.shared.save(r.tok)
        setUser(r.user)
        pendingRecoveryCode = r.recovery
    }

    func updateProfile(name: String? = nil, img: String? = nil, password: String? = nil, current: String? = nil) async throws {
        struct B: Encodable { let name: String?; let img: String?; let password: String?; let current: String? }
        let r: MeResponse = try await APIClient.shared.json(.init(method: .patch, path: "/auth/me", body: APIClient.body(B(name: name, img: img, password: password, current: current))))
        setUser(r.user)
    }

    /// رفع صورة: بايتات خام (لا multipart)، ١ م.ب حدًّا، والمفتاح بصمة المحتوى
    func uploadImage(_ data: Data) async throws -> String {
        struct R: Decodable { let k: String; let url: String }
        let r: R = try await APIClient.shared.json(.init(method: .post, path: "/media", body: data, contentType: "application/octet-stream"))
        return APIClient.functionsRoot + r.url
    }

    func logout() async {
        _ = try? await APIClient.shared.data(.init(method: .post, path: "/auth/logout"))
        dropToGuest()
    }

    func dropToGuest() {
        TokenStore.shared.clear()
        setUser(nil)
    }

    /// للفحص التلقائيّ (‎Rehearsal‎): عضوٌ بلا رمز دخول، لا يُحفظ ولا يُسأل عنه الخادم
    func pretend(_ u: PublicUser) { user = u; pretending = true }

    private func setUser(_ u: PublicUser?) {
        user = u
        LocalPrefs.set("user", u)
    }

    /// الخادم بلا حدّ للمحاولات — فنُبطئ نحن
    private func throttle() throws {
        if Date().timeIntervalSince(lastAttempt) < 1.2 { throw APIError.server(code: "rate", status: 429, ref: nil, extra: [:]) }
        lastAttempt = Date()
    }
}
