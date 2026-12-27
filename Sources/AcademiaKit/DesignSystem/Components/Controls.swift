import SwiftUI
import ImageIO
import UIKit

/// المبدّل ذو الكبسولة الذهبية — «المكتبة / الركن / الاختبارات» في رأس الجوال.
/// المختار تدرّجٌ ذهبيّ ونصّه كحليّ داكن في الجلدين، والكبسولة الواحدة **تنزلق** (لا تُستبدل).
struct GoldSegment<T: Hashable>: View {
    @Environment(\.theme) private var theme
    @Namespace private var ns
    let items: [(T, String)]
    @Binding var selection: T

    var body: some View {
        HStack(spacing: 0) {
            ForEach(items.indices, id: \.self) { i in
                let item = items[i]
                let on = item.0 == selection
                Button {
                    withAnimation(Motion.morph) { selection = item.0 }
                } label: {
                    Text(item.1)
                        .font(.plex(size: 13, weight: on ? .bold : .semibold))
                        .foregroundStyle(on ? theme.onAccent : (theme.isDark ? Color(hex: 0xa9c0c4) : Color(hex: 0x5d6b82)))
                        .lineLimit(1)
                        .padding(.horizontal, 14)
                        .frame(height: 32)
                        .frame(maxWidth: .infinity)
                        .background {
                            if on {
                                Capsule().fill(theme.pill)
                                    .shadow(color: .black.opacity(0.18), radius: 4, y: 2)
                                    .matchedGeometryEffect(id: "pill", in: ns)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(3)
        .background(Capsule().fill(theme.isDark ? Color(hex: 0x768a8f, alpha: 0.16) : Color(hex: 0x14233f, alpha: 0.06)))
    }
}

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

/// شريحة اختيار (تصنيفات، أترام، فلاتر) — العدد بجانبها، والصفرية مطفأة
/// جلود الشريحة المختارة داخل ورقة التصنيفات — تُجرَّب من أعلاها
enum ChipSkin: String, CaseIterable, Identifiable {
    case gold, petrolGlow, outline, glass, softGold, ink
    var id: String { rawValue }
    var title: L10n.Pair {
        switch self {
        case .gold: .init("ذهبي ممتلئ", "Solid gold")
        case .petrolGlow: .init("بتروليّ مضيء", "Petrol glow")
        case .outline: .init("إطار ذهبي", "Gold outline")
        case .glass: .init("زجاجي", "Glass")
        case .softGold: .init("ذهبي ناعم", "Soft gold")
        case .ink: .init("أبيض", "White")
        }
    }
}

struct Chip: View {
    @Environment(\.theme) private var theme
    @Environment(\.usePostFont) private var postFont
    @Environment(\.chipSkinOverride) private var forcedSkin
    @AppStorage("chipSkin") private var skinRaw = ChipSkin.gold.rawValue
    let title: String
    var count: Int? = nil
    var selected: Bool
    var action: () -> Void

    /// الجلد لا يُطبَّق إلا داخل الورقة (حيث خطّ المساهمات) — وخارجها الذهبيّ المعتاد
    /// داخل ورقة الفلاتر: «ذهبيّ ناعم» مقرَّر — وخارجها الذهبيّ الممتلئ المعتاد
    private var skin: ChipSkin { forcedSkin ?? (postFont ? .softGold : .gold) }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Text(title).font(postFont ? .postText(size: 13, weight: selected ? .bold : .semibold) : .plex(.footnote, weight: selected ? .bold : .semibold))
                if let count { Text("(\(count))").font(postFont ? .postText(size: 11) : .plex(.caption2)).monospacedDigit().opacity(0.7) }
            }
            .padding(.horizontal, 12)
            .frame(height: 32)
            .foregroundStyle(selected ? selectedInk : theme.ink)
            .background { if selected { selectedFill } else { Capsule().fill(theme.ink.opacity(0.07)) } }
            .overlay { if selected { selectedEdge } }
            .shadow(color: selected && skin == .petrolGlow ? theme.tint.opacity(0.7) : .clear, radius: 8)
        }
        .buttonStyle(.plain)
        .disabled(count == 0 && !selected)
        .opacity(count == 0 && !selected ? 0.4 : 1)
        .animation(.smooth(duration: 0.2), value: selected)
    }

    private var gold: Color { theme.isDark ? Color(hex: 0xe1c172) : theme.gold }

    private var selectedInk: Color {
        switch skin {
        case .gold: theme.isDark ? theme.onAccent : .white
        case .petrolGlow, .glass: .white
        case .outline, .softGold: gold
        case .ink: theme.isDark ? Color(hex: 0x10242b) : .white
        }
    }

    @ViewBuilder private var selectedFill: some View {
        switch skin {
        case .gold: Capsule().fill(theme.isDark ? AnyShapeStyle(theme.pill) : AnyShapeStyle(theme.tint))
        case .petrolGlow: Capsule().fill(LinearGradient(colors: [theme.tint.mix(with: .white, by: 0.18), theme.tint], startPoint: .top, endPoint: .bottom))
        case .outline: Capsule().fill(gold.opacity(0.06))
        case .glass: Capsule().fill(.white.opacity(0.18))
        case .softGold: Capsule().fill(gold.opacity(0.2))
        case .ink: Capsule().fill(theme.isDark ? Color.white : theme.ink)
        }
    }

    @ViewBuilder private var selectedEdge: some View {
        switch skin {
        case .outline: Capsule().strokeBorder(gold, lineWidth: 1.5)
        case .glass: Capsule().strokeBorder(LinearGradient(colors: [.white.opacity(0.6), .white.opacity(0.12)], startPoint: .top, endPoint: .bottom), lineWidth: 1)
        case .softGold: Capsule().strokeBorder(gold.opacity(0.45), lineWidth: 1)
        case .petrolGlow: Capsule().strokeBorder(.white.opacity(0.22), lineWidth: 1)
        default: EmptyView()
        }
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

/// صورة المساهم: صورته أو حرفه الأول على لونٍ من لوحة المجموعات
struct AvatarView: View {
    @Environment(\.theme) private var theme
    let name: String?
    let img: String?
    var size: CGFloat = 32

    var body: some View {
        let initial = String((name ?? "؟").prefix(1))
        let color = Theme.folderColors[(name ?? "").unicodeScalars.reduce(0) { $0 &+ Int($1.value) } % Theme.folderColors.count]
        ZStack {
            Circle().fill(color.opacity(0.9))
            Text(initial).font(.plex(size: size * 0.42, weight: .bold)).foregroundStyle(.white)
            if let url = APIClient.assetURL(img), !(img ?? "").hasPrefix("data:") {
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
                Button(action.title, action: action.run)
                    .font(.plex(.subheadline, weight: .bold))
                    .padding(.horizontal, 18).frame(height: 40)
                    .background(Capsule().fill(theme.pill))
                    .foregroundStyle(theme.onAccent)
                    .padding(.top, 4)
            }
        }
        .padding(28)
        .frame(maxWidth: .infinity)
    }
}

/// الكبسولة الموجّهة: «اختر قسمًا من فوق لتظهر مساهماته»
struct PickHint: View {
    @Environment(\.theme) private var theme
    let text: String
    var body: some View {
        ZStack {
            SkeletonRows(count: 3).blur(radius: 3).opacity(0.7)
            HStack(spacing: 8) {
                Image(systemName: "arrow.up").font(.system(size: 13, weight: .bold)).foregroundStyle(theme.tintText)
                Text(text).font(.plex(.footnote, weight: .semibold)).foregroundStyle(theme.ink)
            }
            .padding(.horizontal, 16).frame(height: 44)
            .glassRounded(14)
        }
        .padding(.horizontal)
    }
}

/// علامة أكاديميا: النجمة وفي فراغها الثعلب — أصل متّجه `Mark` بلونٍ واحد
struct AcademiaMark: View {
    var size: CGFloat = 26
    var body: some View {
        Image("Mark", bundle: .app).renderingMode(.template).resizable().scaledToFit().frame(width: size, height: size)
    }
}

/// نافذة «للأعضاء» — تُعرض حين يضغط الزائر ما يحتاج حسابًا
struct MemberGateBanner: View {
    @Environment(\.theme) private var theme
    let message: String
    var onJoin: () -> Void
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "lock.fill").foregroundStyle(theme.gold)
            Text(message).font(.plex(.footnote, weight: .semibold)).foregroundStyle(theme.ink)
            Spacer(minLength: 6)
            Button(L("أنشئ حسابك", "Create account"), action: onJoin)
                .font(.plex(.footnote, weight: .bold))
                .padding(.horizontal, 12).frame(height: 32)
                .background(Capsule().fill(theme.pill))
                .foregroundStyle(theme.onAccent)
        }
        .padding(12)
        .glassRounded(18)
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
        guard let img, !img.hasPrefix("data:"), let url = APIClient.assetURL(img) else { image = nil; return }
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
        .onAppear { avatar.update(model.session.isSignedIn ? model.session.user?.img : nil) }
        .onChange(of: model.session.user?.img) { _, v in avatar.update(model.session.isSignedIn ? v : nil) }
        .onChange(of: model.session.isSignedIn) { _, s in avatar.update(s ? model.session.user?.img : nil) }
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

/// حقل كتابةٍ محاذاته **مفروضةٌ صراحةً**: يمينًا بالعربي ويسارًا بالإنجليزي، للنصّ والعبارة الدالّة معًا —
/// لا «طبيعيّ» يتبع لغة الجهاز ولا ترجمةٌ من SwiftUI قد تُخطئ
struct AlignedTextField: UIViewRepresentable {
    let placeholder: String
    @Binding var text: String
    var font: UIFont
    var textColor: UIColor
    var placeholderColor: UIColor
    var capitalization: UITextAutocapitalizationType = .none
    var onSubmit: () -> Void = {}

    func makeUIView(context: Context) -> UITextField {
        let f = UITextField()
        f.delegate = context.coordinator
        f.addTarget(context.coordinator, action: #selector(Coordinator.changed(_:)), for: .editingChanged)
        f.autocorrectionType = .no
        f.returnKeyType = .search
        f.clearButtonMode = .never
        f.setContentHuggingPriority(.defaultLow, for: .horizontal)
        f.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return f
    }

    func updateUIView(_ f: UITextField, context: Context) {
        context.coordinator.parent = self
        let ar = L10n.current == .ar
        f.semanticContentAttribute = ar ? .forceRightToLeft : .forceLeftToRight
        f.textAlignment = ar ? .right : .left
        f.font = font
        f.textColor = textColor
        f.autocapitalizationType = capitalization
        let para = NSMutableParagraphStyle()
        para.alignment = ar ? .right : .left
        para.baseWritingDirection = ar ? .rightToLeft : .leftToRight
        f.attributedPlaceholder = NSAttributedString(string: placeholder, attributes: [
            .font: font, .foregroundColor: placeholderColor, .paragraphStyle: para,
        ])
        if f.text != text { f.text = text }
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UITextFieldDelegate {
        var parent: AlignedTextField
        init(_ p: AlignedTextField) { parent = p }
        @objc func changed(_ f: UITextField) { parent.text = f.text ?? "" }
        func textFieldShouldReturn(_ f: UITextField) -> Bool { parent.onSubmit(); f.resignFirstResponder(); return true }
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

private struct ChipSkinOverrideKey: EnvironmentKey { static let defaultValue: ChipSkin? = nil }
extension EnvironmentValues {
    /// معاينة جلدٍ بعينه (أزرار التجربة تعرض كلٌّ جلدَه)
    var chipSkinOverride: ChipSkin? {
        get { self[ChipSkinOverrideKey.self] }
        set { self[ChipSkinOverrideKey.self] = newValue }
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
