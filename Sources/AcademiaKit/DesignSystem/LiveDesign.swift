import SwiftUI
import Observation

/// ===== العقيدة التصميمية: الطبقة الحيّة =====
/// كل قرارٍ بصريّ في التطبيق (لون، مقاس، زاوية، مسافة، نصّ، إظهار) يُقرأ من الرموز (tokens)،
/// والرموز تُقرأ من `live.json` في المستودع العام **وهو يعمل** — كل ٥ ثوانٍ في الواجهة.
/// فيتبدّل الشكل أمام المستخدم بلا بناءٍ ولا إغلاق. القيمة الغائبة من الملف = قيمة الشيفرة.
///
/// القاعدة لكل شاشةٍ جديدة: **لا رقمَ ولا لونَ مكتوبًا مباشرة** — بل `Live.num("مفتاح", افتراضي)`
/// أو `Live.color("مفتاح", افتراضي)` أو حقول `Theme`. والمفاتيح موثّقة في `docs/03-LIVE-DESIGN.md`.
struct LiveTokens: Codable, Equatable, Sendable {
    /// ألوان: "maslakh.dark.gold" أو "all.dark.gold" أو "all.gold" ⇐ "#e1c172"
    var colors: [String: String]? = nil
    /// أرقام: "font.scale"، "font.body"، "radius.card"، "book.width"، "space.screen"…
    var numbers: [String: Double]? = nil
    /// نصوص: المفتاح هو النصّ الأصليّ (عربيًّا أو إنجليزيًّا) ⇐ البديل
    var texts: [String: String]? = nil
    /// مفاتيح مخفيّة: "tab.abs"، "explore.soonShelves"، "explore.academicShelf"…
    var hide: [String]? = nil
    /// رسالةٌ تظهر أعلى «استكشاف» (اختيارية)
    var notice: String? = nil
}

/// قراءة الرموز من أيّ مكان (لقطةٌ تُحدَّث على الخيط الرئيسي)
enum Live {
    nonisolated(unsafe) static var t = LiveTokens()

    static func num(_ key: String, _ fallback: CGFloat) -> CGFloat {
        t.numbers?[key].map { CGFloat($0) } ?? fallback
    }
    static func dbl(_ key: String, _ fallback: Double) -> Double { t.numbers?[key] ?? fallback }

    static func hidden(_ key: String) -> Bool { t.hide?.contains(key) ?? false }

    static func text(_ s: String) -> String { t.texts?[s] ?? s }

    /// أوّل مفتاحٍ موجود من الأخصّ إلى الأعمّ
    static func color(_ keys: [String], _ fallback: Color) -> Color {
        for k in keys { if let h = t.colors?[k], let c = Color(hexString: h) { return c } }
        return fallback
    }
    static func color(_ key: String, _ fallback: Color) -> Color { color([key], fallback) }
}

extension Color {
    /// "#rrggbb" أو "#rrggbbaa"
    init?(hexString s: String) {
        var h = s.trimmingCharacters(in: .whitespaces)
        if h.hasPrefix("#") { h.removeFirst() }
        guard h.count == 6 || h.count == 8, let v = UInt64(h, radix: 16) else { return nil }
        if h.count == 6 { self.init(hex: UInt32(v)) }
        else { self.init(hex: UInt32(v >> 8), alpha: Double(v & 0xFF) / 255) }
    }
}

@MainActor
@Observable
final class LiveDesign {
    static let shared = LiveDesign()
    static let url = "https://raw.githubusercontent.com/syncbumousa-crypto/academia-ios/main/live.json"

    /// يزيد مع كل تبدّل — `ThemeProvider` يقرؤه فيُعاد رسم كلّ ما يلبس الجلد
    private(set) var revision = 0
    private(set) var lastError: String?
    @ObservationIgnored private var task: Task<Void, Never>?

    init() {
        if let cached = LocalPrefs.get("live.tokens", as: LiveTokens.self) { Live.t = cached }
    }

    func start() {
        guard task == nil else { return }
        task = Task { [weak self] in
            while !Task.isCancelled {
                await self?.fetch()
                try? await Task.sleep(for: .seconds(Live.dbl("live.interval", 5)))
            }
        }
    }

    func stop() { task?.cancel(); task = nil }

    func fetch() async {
        guard var c = URLComponents(string: Self.url) else { return }
        c.queryItems = [URLQueryItem(name: "t", value: String(Int(Date().timeIntervalSince1970)))]   // يتجاوز خبء GitHub
        guard let u = c.url else { return }
        var req = URLRequest(url: u)
        req.cachePolicy = .reloadIgnoringLocalCacheData
        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard (resp as? HTTPURLResponse)?.statusCode == 200 else { return }
            let new = try JSONDecoder().decode(LiveTokens.self, from: data)
            lastError = nil
            if new != Live.t {
                Live.t = new
                LocalPrefs.set("live.tokens", new)
                withAnimation(.smooth(duration: 0.35)) { revision += 1 }
            }
        } catch is DecodingError {
            lastError = "live.json غير صالح"
        } catch {
            // بلا شبكة: تبقى آخر رموزٍ وصلت
        }
    }
}
