import SwiftUI
import ImageIO
import UIKit

/// قرص الملف الشخصي الذهبي (٣٦ نقطة)
struct ProfileDisc: View {
    @Environment(\.theme) private var theme
    var user: PublicUser?
    var size: CGFloat = 36
    var body: some View {
        ZStack {
            Circle().fill(theme.pill)
            if let u = user, let url = APIClient.assetURL(u.img) {
                RemoteImage(url: url) { Image(systemName: "person.fill").foregroundStyle(theme.onAccent) }
                    .clipShape(Circle())
                    .padding(2)
            } else if let u = user {
                Text(String(u.name.prefix(1))).font(.plex(size: size * 0.42, weight: .bold)).foregroundStyle(theme.onAccent)
            } else {
                Image(systemName: "person").font(.system(size: size * 0.42, weight: .semibold)).foregroundStyle(theme.onAccent)
            }
        }
        .frame(width: size, height: size)
        .overlay(Circle().strokeBorder(theme.accentB.opacity(0.55), lineWidth: 1.5).padding(-2.5))
    }
}

/// شريحة اختيار (تصنيفات، أترام، فلاتر) — العدد بجانبها، والصفرية مطفأة.
/// داخل ورقة الفلاتر (حيث خطّ المساهمات): «ذهبيّ ناعم»، وخارجها الذهبيّ الممتلئ المعتاد
struct Chip: View {
    @Environment(\.theme) private var theme
    @Environment(\.usePostFont) private var soft
    let title: String
    var count: Int? = nil
    var selected: Bool
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Text(title).font(titleFont)
                if let count { Text("(\(count))").font(soft ? .postText(size: 11) : .plex(.caption2)).monospacedDigit().opacity(0.7) }
            }
            .padding(.horizontal, 12)
            .frame(height: 32)
            .foregroundStyle(ink)
            .background(Capsule().fill(ground))
            .overlay { if selected && soft { Capsule().strokeBorder(gold.opacity(0.45), lineWidth: 1) } }
        }
        .buttonStyle(.plain)
        .disabled(count == 0 && !selected)
        .opacity(count == 0 && !selected ? 0.4 : 1)
        .animation(.smooth(duration: 0.2), value: selected)
    }

    private var titleFont: Font {
        let w: Font.Weight = selected ? .bold : .semibold
        return soft ? .postText(size: 13, weight: w) : .plex(.footnote, weight: w)
    }
    private var gold: Color { theme.isDark ? Color(hex: 0xe1c172) : theme.gold }
    private var ink: Color {
        if !selected { return theme.ink }
        if soft { return gold }
        return theme.isDark ? theme.onAccent : .white
    }
    private var ground: AnyShapeStyle {
        if !selected { return AnyShapeStyle(theme.ink.opacity(0.07)) }
        if soft { return AnyShapeStyle(gold.opacity(0.2)) }
        return theme.isDark ? AnyShapeStyle(theme.pill) : AnyShapeStyle(theme.tint)
    }
}

/// صورة بعيدة بخبءٍ في الذاكرة والقرص (URLCache)
struct RemoteImage<Placeholder: View>: View {
    let url: URL?
    /// يُجرَّب إن تعثّر الأوّل (نسختُنا من الصورة ثمّ أصلُها)
    var fallback: URL? = nil
    var contentMode: ContentMode = .fill
    @ViewBuilder var placeholder: () -> Placeholder
    @State private var image: UIImage?

    var body: some View {
        Group {
            if let image { Image(uiImage: image).resizable().aspectRatio(contentMode: contentMode).transition(.opacity) }
            else { placeholder() }
        }
        .task(id: url) {
            guard let url else { image = nil; return }
            if let hit = ImageLoader.cached(url) ?? fallback.flatMap(ImageLoader.cached) { image = hit; return }
            image = nil
            if let got = await ImageLoader.load(url) { withAnimation(.easeOut(duration: 0.22)) { image = got }; return }
            if let fb = fallback, let got = await ImageLoader.load(fb) { withAnimation(.easeOut(duration: 0.22)) { image = got } }
        }
    }
}

/// محمّل الصور: بدل ‎AsyncImage‎ (يلغي تحميله عند التمرير ولا يحفظ شيئًا، ويرسل هويّة «تطبيق» يردّها بعضُ الخوادم
/// كمنتدى STKFUPM خلف حمايته) — طلبٌ بهويّة متصفّح كالموقع، وذاكرةٌ تبقى بين الصفوف، ومحاولةٌ ثانية عند التعثّر
// على الخيط الرئيسيّ وحده: سجلّ التعثّر قاموسٌ عاديّ، وكانت التحميلاتُ المتوازية تكتبه معًا من خيوطٍ شتّى فيفسد
// ويسقط التطبيق (‎-[__NSTaggedDate count]‎). والانتظارُ على الشبكة لا يحجز الخيط الرئيسيّ
@MainActor
enum ImageLoader {
    private static let cache: NSCache<NSURL, UIImage> = { let c = NSCache<NSURL, UIImage>(); c.countLimit = 600; return c }()
    private static let session: URLSession = {
        let cfg = URLSessionConfiguration.default
        cfg.requestCachePolicy = .returnCacheDataElseLoad
        cfg.urlCache = URLCache(memoryCapacity: 16 << 20, diskCapacity: 120 << 20)
        cfg.timeoutIntervalForRequest = 20
        cfg.httpAdditionalHeaders = [
            "User-Agent": "Mozilla/5.0 (iPad; CPU OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1",
            "Accept": "image/avif,image/webp,image/png,image/jpeg,image/*;q=0.8,*/*;q=0.5",
            "Referer": "https://acdemia.com/"
        ]
        return URLSession(configuration: cfg)
    }()

    static func cached(_ url: URL) -> UIImage? { cache.object(forKey: url as NSURL) }

    /// يفكّ الصورة مصغَّرةً (أطولُ ضلعٍ ٦٠٠ نقطةً ضوئيّة — تكفي غلافًا وصورةَ حساب) ومهيّأةً للرسم
    nonisolated static func decode(_ data: Data) -> UIImage? {
        let opts = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let src = CGImageSourceCreateWithData(data as CFData, opts) else { return UIImage(data: data) }
        let t: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: 600
        ]
        guard let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, t as CFDictionary) else { return UIImage(data: data) }
        let img = UIImage(cgImage: cg)
        return img.preparingForDisplay() ?? img
    }

    /// تشخيص: سبب آخر تعثّرٍ لكلّ رابط (رمز الخادم أو خطأ الشبكة أو تعذّر فكّ الصورة) — يُعرض بالضغط المطوّل على الصورة
    static var failures: [URL: String] = [:]

    static func load(_ url: URL) async -> UIImage? {
        if url.scheme == "data" {      // صورةٌ في المتن نفسه: تُفكّ ولا تُطلب
            let raw = url.absoluteString
            let img = await Task.detached(priority: .userInitiated) { () -> UIImage? in
                guard let comma = raw.firstIndex(of: ","), let d = Data(base64Encoded: String(raw[raw.index(after: comma)...])) else { return nil }
                return decode(d)
            }.value
            if let img { cache.setObject(img, forKey: url as NSURL) }
            return img
        }
        for attempt in 0..<2 {
            if Task.isCancelled { return nil }
            do {
                let (data, resp) = try await session.data(from: url)
                let http = resp as? HTTPURLResponse
                let code = http?.statusCode ?? 0
                let type = http?.value(forHTTPHeaderField: "Content-Type") ?? "?"
                let final = resp.url?.host ?? "?"
                if (200..<300).contains(code) || http == nil {
                    // الفكّ والتصغير خارج الخيط الرئيسيّ: كان فكُّ صورٍ كاملة الحجم (أغلفة وصور حسابات) فيه يعلق التمرير
                    if let img = await Task.detached(priority: .userInitiated, operation: { ImageLoader.decode(data) }).value {
                        cache.setObject(img, forKey: url as NSURL)
                        failures[url] = nil
                        return img
                    }
                    failures[url] = "HTTP \(code) · \(type) · \(data.count) bytes · from \(final) — not a decodable image"
                } else {
                    failures[url] = "HTTP \(code) · \(type) · from \(final)"
                }
            } catch {
                let e = error as NSError
                failures[url] = "\(e.domain) \(e.code): \(e.localizedDescription)"
            }
            if attempt == 0 { try? await Task.sleep(nanoseconds: 600_000_000) }
        }
        return nil
    }
}

/// وجهُ من لا صورةَ له كالموقع (‎FLAT_AVATAR‎): قرصٌ خافتٌ فيه رأسٌ وكتفان
struct FlatFace: View {
    @Environment(\.theme) private var theme
    let size: CGFloat
    var body: some View {
        Circle().fill(theme.ink.opacity(theme.isDark ? 0.18 : 0.10))
            .overlay { Image(systemName: "person.fill").resizable().scaledToFit().foregroundStyle(theme.ink.opacity(0.8)).frame(width: size * 0.7, height: size * 0.7).offset(y: size * 0.1) }
            .frame(width: size, height: size).clipShape(Circle())
    }
}

/// صورة المساهم: صورته أو حرفه الأول على لونٍ من لوحة المجموعات
struct AvatarView: View {
    @Environment(\.theme) private var theme
    let name: String?
    let img: String?
    var size: CGFloat = 32
    /// الدكاترة: من لا صورةَ له وجهٌ لا حرف
    var flat = false

    var body: some View {
        let initial = String((name ?? "؟").prefix(1))
        let color = Theme.folderColors[(name ?? "").unicodeScalars.reduce(0) { $0 &+ Int($1.value) } % Theme.folderColors.count]
        ZStack {
            if flat { FlatFace(size: size) } else {
                Circle().fill(color.opacity(0.9))
                Text(initial).font(.plex(size: size * 0.42, weight: .bold)).foregroundStyle(.white)
            }
            if let url = APIClient.assetURL(img) {
                RemoteImage(url: url) { Color.clear }.clipShape(Circle())
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        // الحلقة حول الصورة لا فوقها: قرصٌ بلون الأرض خلفها أكبرُ منها، فتكتمل الحلقة من كلّ جهة ولو تراكبت الوجوه
        .padding(max(1.5, size * 0.08))
        .background(Circle().fill(theme.bg))
    }
}

/// وجوه المساهمين المتراكبة مع «+N» — تحت كل تبويب
struct FacesStack: View {
    @Environment(\.theme) private var theme
    let faces: [PostAuthor]
    var max: Int = 3
    var size: CGFloat = 18

    var body: some View {
        HStack(spacing: -size * 0.35) {
            ForEach(Array(faces.prefix(max).enumerated()), id: \.offset) { _, f in
                AvatarView(name: f.name, img: f.img, size: size)
            }
            if faces.count > max {
                Text(verbatim: "+\(faces.count - max)")
                    .font(.plex(size: size * 0.5, weight: .bold))
                    .monospacedDigit()
                    .lineLimit(1).fixedSize()      // تحت قسمٍ ضيّقٍ كان ينكسر سطرين
                    .padding(.horizontal, 5)
                    .frame(height: size)
                    .background(Capsule().fill(theme.tint))
                    .foregroundStyle(.white)
            }
        }
    }
}

/// صفوف الهيكل أثناء التحميل (دائرة + شريطان)
struct SkeletonRows: View {
    @Environment(\.theme) private var theme
    var count = 3
    @State private var pulse = false
    var body: some View {
        VStack(spacing: 18) {
            ForEach(0..<count, id: \.self) { i in
                HStack(spacing: 12) {
                    Circle().frame(width: 38, height: 38)
                    VStack(alignment: .leading, spacing: 8) {
                        Capsule().frame(width: 140 + CGFloat(i * 30), height: 9)
                        Capsule().frame(maxWidth: .infinity).frame(height: 9)
                    }
                }
                .foregroundStyle(theme.ink.opacity(pulse ? 0.10 : 0.05))
            }
        }
        .onAppear { withAnimation(.easeInOut(duration: 1.4).repeatForever()) { pulse = true } }
    }
}

/// حالة فارغة/دعوة — «لا مشاركات بعد — كن أول من يشارك علمه»
struct EmptyHint: View {
    @Environment(\.theme) private var theme
    var symbol: String = "sparkles"
    let title: String
    var subtitle: String? = nil
    var action: (title: String, run: () -> Void)? = nil

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: symbol).font(.system(size: 28, weight: .light)).foregroundStyle(theme.gold)
            Text(title).font(.plex(.callout)).foregroundStyle(theme.ink).multilineTextAlignment(.center)
            if let subtitle { Text(subtitle).font(.plex(.footnote, weight: .medium)).foregroundStyle(theme.inkSoft).multilineTextAlignment(.center) }
            if let action {
                Button(action: action.run) {
                    Text(action.title).font(.plex(.subheadline, weight: .bold)).foregroundStyle(theme.onAccent)
                        .padding(.horizontal, 18).frame(height: 40)
                        .background(Capsule().fill(theme.pill)).contentShape(Capsule())
                }
                .buttonStyle(PressScale())
                .padding(.top, 4)
            }
        }
        .padding(28)
        .frame(maxWidth: .infinity)
    }
}

/// علامة أكاديميا: النجمة وفي فراغها الثعلب — أصل متّجه `Mark` بلونٍ واحد
struct AcademiaMark: View {
    var size: CGFloat = 26
    var body: some View {
        Image("Mark", bundle: .app).renderingMode(.template).resizable().scaledToFit().frame(width: size, height: size)
    }
}

/// أيقونات شريط الأقسام والساحات **من الموقع نفسه** (‎TAB_IC2‎): لكلٍّ وجهان — خطٌّ وهو غير مختار، وملءٌ وهو مختار
struct SiteIcon: View {
    let name: String
    var filled = false
    var size: CGFloat = 18
    var body: some View {
        Image(filled ? "tab-\(name)-fill" : "tab-\(name)", bundle: .app)
            .renderingMode(.template)
            .resizable()
            .interpolation(.high)
            .scaledToFit()
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

extension CourseTab {
    /// اسم أيقونته في الموقع
    var siteIcon: String {
        switch self {
        case .info: "info"
        case .doc: "doc"
        case .abs: "abs"
        case .grade: "grade"
        case .src: "src"
        case .maydan: "sum"
        }
    }
}

extension PackArea {
    var siteIcon: String {
        switch self {
        case .videos: "vid"
        case .references: "ref"
        case .summary: "sum"
        case .bank: "bank"
        }
    }
}

/// صورة الحساب لأيقونة تبويب «حسابي»: الشريط لا يرسم صورًا بعيدة، فتُنزَّل مرّةً وتُقصّ دائرةً بقدّ الأيقونة
@MainActor
@Observable
final class AccountAvatar {
    static let shared = AccountAvatar()
    private(set) var image: UIImage?
    private var loadedFor: String?

    func update(_ img: String?) {
        guard img != loadedFor else { return }
        loadedFor = img
        guard let url = APIClient.assetURL(img) else { image = nil; return }
        Task {
            guard let (data, _) = try? await URLSession.shared.data(from: url), let raw = UIImage(data: data) else { return }
            guard loadedFor == img else { return }
            let side: CGFloat = 28
            let r = UIGraphicsImageRenderer(size: CGSize(width: side, height: side))
            let round = r.image { _ in
                UIBezierPath(ovalIn: CGRect(x: 0, y: 0, width: side, height: side)).addClip()
                let s = max(side / raw.size.width, side / raw.size.height)
                let w = raw.size.width * s, h = raw.size.height * s
                raw.draw(in: CGRect(x: (side - w) / 2, y: (side - h) / 2, width: w, height: h))
            }
            image = round.withRenderingMode(.alwaysOriginal)
        }
    }
}

/// كلُّ شريطٍ فيه بابُ الحساب: تُجلب صورتُه حين يظهر، وتتبدّل إذا غيّرها أو دخل أو خرج
struct KeepsAccountAvatar: ViewModifier {
    @Environment(AppModel.self) private var model
    func body(content: Content) -> some View {
        content.onChange(of: model.session.isSignedIn ? model.session.user?.img : nil, initial: true) { _, v in AccountAvatar.shared.update(v) }
    }
}

/// أيقونة تبويب «حسابي»: صورة صاحب الحساب إن كان له حسابٌ وصورة، وإلا الأيقونة المجرّدة
struct AccountTabLabel: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        let avatar = AccountAvatar.shared
        Label {
            Text(L("حسابي", "Account"))
        } icon: {
            if model.session.isSignedIn, let img = avatar.image {
                Image(uiImage: img).renderingMode(.original)
            } else {
                Image(systemName: "person.crop.circle")
            }
        }
        .modifier(KeepsAccountAvatar())
    }
}

extension View {
    /// حقول الكتابة: محاذاةٌ لا لبس فيها — يُثبَّت اتّجاهُ الحقل يساريًّا فيصير «الطرف» يمينًا حتمًا،
    /// ثمّ يُطلب الطرفُ بالعربي والبدايةُ بالإنجليزي. (الطبيعيّ يتبع لغة الجهاز لا التطبيق، فلا يُعتمد عليه)
    func fieldAlignment() -> some View {
        multilineTextAlignment(L10n.current == .ar ? .trailing : .leading)
            .environment(\.layoutDirection, .leftToRight)
    }
}

/// نصوصٌ بخطّ المساهمات (IBM Plex) داخل ورقةٍ أو قائمة — تقرؤه الشرائح
private struct UsePostFontKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    var usePostFont: Bool {
        get { self[UsePostFontKey.self] }
        set { self[UsePostFontKey.self] = newValue }
    }
}

/// القاعُ يقف عنده التمرير بلا ارتداد: ارتدادُ القاع يقرؤه النظام صعودًا فيكبر الشريط السفليّ ثمّ يصغر.
/// والقمّةُ على حالها (سحبُ التحديث يحتاج ارتدادها). يوضع على محتوى الـ‎ScrollView‎ لا عليها.
extension View {
    func stopsAtBottom() -> some View { background(BottomStop().allowsHitTesting(false)) }
}

private struct BottomStop: UIViewRepresentable {
    func makeUIView(context: Context) -> Probe { Probe() }
    func updateUIView(_ uiView: Probe, context: Context) {}

    final class Probe: UIView {
        private var watch: NSKeyValueObservation?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            watch = nil
            guard window != nil else { return }
            DispatchQueue.main.async { [weak self] in self?.attach() }
        }

        private func attach() {
            var v = superview
            while let x = v, !(x is UIScrollView) { v = x.superview }
            guard let scroll = v as? UIScrollView else { return }
            watch = scroll.observe(\.contentOffset) { s, _ in
                MainActor.assumeIsolated {
                    let top = -s.adjustedContentInset.top
                    let bottom = s.contentSize.height + s.adjustedContentInset.bottom - s.bounds.height
                    // النصفُ الأعلى يرتدّ (للتحديث)، والنصفُ الأسفل يقف
                    let bounce = bottom - top < 2 || s.contentOffset.y < (top + bottom) / 2
                    if s.bounces != bounce { s.bounces = bounce }
                }
            }
        }
    }
}

struct FlowLayout: Layout {
    var spacing: CGFloat = 8
    /// عرضُه عرضُ أطول سطوره لا عرضُ ما أُعطي
    var hug = false
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let w = proposal.width ?? 360
        var x: CGFloat = 0, y: CGFloat = 0, row: CGFloat = 0, wide: CGFloat = 0
        for s in subviews {
            let z = Self.size(s, max: w)
            if x + z.width > w, x > 0 { x = 0; y += row + spacing; row = 0 }
            wide = max(wide, x + z.width)
            x += z.width + spacing; row = max(row, z.height)
        }
        return CGSize(width: hug ? min(w, wide) : w, height: y + row)
    }
    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x: CGFloat = 0, y: CGFloat = 0, row: CGFloat = 0
        for s in subviews {
            let z = Self.size(s, max: b.width)
            if x + z.width > b.width + (hug ? 0.5 : 0), x > 0 { x = 0; y += row + spacing; row = 0 }
            s.place(at: CGPoint(x: b.minX + x, y: b.minY + y), proposal: ProposedViewSize(z))
            x += z.width + spacing; row = max(row, z.height)
        }
    }
    /// حجمُ العنصر بلا قيد — إلّا إن زاد على عرض السطر: فيُعطى عرضَ السطر فيقصّ نصَّه بـ«…» (اسم كتابٍ طويل)
    private static func size(_ s: LayoutSubview, max w: CGFloat) -> CGSize {
        let z = s.sizeThatFits(.unspecified)
        guard z.width > w, w > 0 else { return z }
        let c = s.sizeThatFits(ProposedViewSize(width: w, height: nil))
        return CGSize(width: min(c.width, w), height: c.height)
    }
}

/// «مسح» في ورقة الفلاتر
struct ClearButton: View {
    let enabled: Bool
    let action: () -> Void
    var body: some View {
        let rose = Color(hex: 0xd9707f)
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: "xmark").font(.system(size: 10, weight: .bold))
                Text(L("مسح", "Clear")).font(.postText(size: 14, weight: .semibold))
            }
            .foregroundStyle(rose)
            .padding(.horizontal, 13).frame(height: 30)
            .background(Capsule().fill(rose.opacity(0.16)))
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.4)
    }
}

/// أرض ورقة التصنيفات: زجاجٌ مضبَّب بصبغة المجتمع («ليليّ حالك») — يُرى ما خلفه غائمًا
struct FilterSheetGround: View {
    @Environment(\.theme) private var theme
    var body: some View {
        let dark = theme.isDark
        ZStack {
            Rectangle().fill(.ultraThinMaterial)
            Color(hex: 0x0a1a1f).opacity(dark ? 0.74 : 0.36)
            theme.tint.opacity(dark ? 0.10 : 0.12)
        }
        .ignoresSafeArea()
    }
}
