import SwiftUI

/// ما يُكتب في إطار المساحة: عددُها البطل وتفصيلان تحته
struct AreaFacts: Hashable {
    var hero = 0
    var first = ("", "")
    var second = ("", "")
    /// هل للمساحة عمودُ تفاعل (المراجعُ بلا عمود)
    var social = true
    /// من نبّه على خطأٍ في شيءٍ منها
    var warns = 0

    static func == (a: Self, b: Self) -> Bool { a.hero == b.hero && a.first == b.first && a.second == b.second && a.social == b.social && a.warns == b.warns }
    func hash(into h: inout Hasher) { h.combine(hero) }

    init(_ a: PackArea, _ p: PackData) {
        func n(_ v: Int, _ w: String) -> (String, String) { ("\(v)", w) }
        let folder = L("مجلد", "folders")
        switch a {
        case .videos:
            let vs = p.videos.videos
            let secs = vs.reduce(0.0) { $0 + ($1.duration ?? 0) }
            hero = vs.count
            first = n(p.videos.folders, folder)
            second = (Clock.text(secs), L("ساعة", "hours"))
        case .references:
            hero = p.references.count
            first = n(p.references.reduce(0) { $0 + ($1.pages ?? 0) }, L("صفحة", "pages"))
            second = n(p.marks.count, L("تظليل", "highlights"))
            social = false
        case .summary:
            let cards = p.summary.leaves
            hero = cards.count
            warns = cards.reduce(0) { if case .card(let c) = $1 { return $0 + c.seal.warns }; return $0 }
            first = n(p.summary.folders, folder)
            second = n(Set(p.marks.flatMap(\.concepts)).count, L("مربوطة", "linked"))
        case .bank:
            let leaves = p.bank.leaves
            hero = leaves.count
            warns = leaves.reduce(0) { if case .question(let q) = $1 { return $0 + q.seal.warns }; return $0 }
            first = n(p.bank.folders, folder)
            second = n(leaves.filter { if case .question(let q) = $0 { return !q.links.isEmpty || q.key != nil }; return false }.count, L("مربوطة", "linked"))
        }
    }
}

/// خطُّ الإطار، وفي حافّته السفلى فتحةٌ يقف فيها زرُّ المساحة
struct FrameOutline: Shape {
    var radius: CGFloat = 20
    var gapStart: CGFloat = 10
    var gapWidth: CGFloat = 0
    var animatableData: CGFloat { get { gapWidth } set { gapWidth = newValue } }
    func path(in r: CGRect) -> Path {
        if gapWidth < 1 { return Path(roundedRect: r, cornerRadius: radius) }
        let q = radius
        let mid = gapStart + gapWidth / 2, half = gapWidth / 2
        var p = Path()
        p.move(to: CGPoint(x: r.minX + mid + half, y: r.maxY))
        p.addArc(tangent1End: CGPoint(x: r.maxX, y: r.maxY), tangent2End: CGPoint(x: r.maxX, y: r.minY), radius: q)
        p.addArc(tangent1End: CGPoint(x: r.maxX, y: r.minY), tangent2End: CGPoint(x: r.minX, y: r.minY), radius: q)
        p.addArc(tangent1End: CGPoint(x: r.minX, y: r.minY), tangent2End: CGPoint(x: r.minX, y: r.maxY), radius: q)
        // الزاويةُ التي بجوار الفتحة: تقف عندها ولا تتجاوزها
        let start = max(r.minX + 1, r.minX + mid - half)
        if start >= r.minX + q {
            p.addArc(tangent1End: CGPoint(x: r.minX, y: r.maxY), tangent2End: CGPoint(x: r.maxX, y: r.maxY), radius: q)
            p.addLine(to: CGPoint(x: start, y: r.maxY))
        } else {
            let u = Double((q - (start - r.minX)) / q)          // ‎cos‎ زاوية نهاية القوس من مركزه
            let a = Double.pi - acos(min(1, max(0, u)))
            p.addArc(center: CGPoint(x: r.minX + q, y: r.maxY - q), radius: q, startAngle: .radians(.pi), endAngle: .radians(a), clockwise: true)
        }
        return p
    }
}

/// إطارُ مساحةٍ في رأس المساهمة، وزرُّها نصفُه داخل حافّته السفلى
struct AreaFrame: View {
    @Environment(\.theme) private var theme
    let area: PackArea
    let facts: AreaFacts
    /// تعليقاتُ المساحة (‎nil‎: لم يصل عددُها)
    var comments: Int? = nil
    /// والمساهمةُ مفتوحة: نزلت الأزرارُ مساحاتٍ تحت، فيتّصل خطُّ الإطار
    var open = false
    /// يملأ عرضَ خانته (شبكة الآيفون)
    var fills = false
    var action: () -> Void

    static let height: CGFloat = 111
    private let inset: CGFloat = 15.7

    var body: some View {
        let dark = theme.isDark
        HStack(alignment: .top, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(verbatim: "\(facts.hero)").font(.postText(size: 20, weight: .bold)).foregroundStyle(area.tone(dark))
                    Text(area.unit).font(.postText(size: 16, weight: .medium)).foregroundStyle(area.word(dark))
                }
                .opacity(facts.hero == 0 ? 0.4 : 1)
                .frame(height: 26)
                line(facts.first).padding(.top, 2)
                line(facts.second).padding(.top, 1.5)
            }
            .fixedSize()
            if fills { Spacer(minLength: 0) }
            if facts.social {
                DashedDivider().stroke(area.rgb.color.opacity(dark ? 0.3 : 0.35), style: StrokeStyle(lineWidth: 1.1, dash: [3.4, 3.4]))
                    .frame(width: 1.1, height: 76)
                    .padding(.leading, fills ? 6 : 12.5)
                engagement.padding(.leading, 11)
            }
        }
        .padding(.leading, inset).padding(.trailing, facts.social ? 17 : 15.7)
        .padding(.top, 15)
        .frame(minWidth: 118, maxWidth: fills ? .infinity : nil, alignment: .leading)
        .frame(height: Self.height, alignment: .top)
        .overlay {
            FrameOutline(gapStart: inset - 6, gapWidth: open ? 0 : 81.4)
                .stroke(area.rgb.color.opacity(0.38), style: StrokeStyle(lineWidth: 1.7))
                .padding(0.85)
        }
        .overlay(alignment: .bottomLeading) {
            if !open {
                AreaButton(area: area, action: action)
                    .padding(.leading, inset).offset(y: 15.7)
                    .transition(.opacity.combined(with: .scale(scale: 0.7)))
            }
        }
        .padding(.bottom, open ? 0 : 15.7)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(area.name): \(facts.hero) \(area.unit)")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { action() }
    }

    private func line(_ x: (String, String)) -> some View {
        let zero = x.0 == "0" || x.0 == "0:00"
        return HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(verbatim: x.0).font(.postText(size: 12.9, weight: .semibold)).monospacedDigit()
            Text(x.1).font(.postText(size: 12.9, weight: .medium))
        }
        .foregroundStyle(area.detail(theme.isDark).opacity(zero ? 0.4 : 1))
        .frame(height: 20)
    }

    private var engagement: some View {
        VStack(alignment: .leading, spacing: 1.1) {
            social("save", 0)
            social("eye", 0)
            social("talk", comments ?? 0)
            social("warn", facts.warns, warn: true)
        }
        .fixedSize()
    }

    private func social(_ g: String, _ n: Int, warn: Bool = false) -> some View {
        HStack(spacing: 4) {
            GlyphIcon(g, size: 12)
            Text(verbatim: "\(n)").font(.postText(size: 11.8, weight: .semibold)).monospacedDigit()
        }
        .foregroundStyle((warn ? (theme.isDark ? Color(hex: 0xe5c47c) : Color(hex: 0xa8842e)) : area.faint(theme.isDark)).opacity(n == 0 ? 0.3 : 1))
        .frame(height: 18)
    }
}

private struct DashedDivider: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.midX, y: r.minY)); p.addLine(to: CGPoint(x: r.midX, y: r.maxY))
        return p
    }
}

/// كبسولةُ المساحة على حافّة إطارها: أيقونتُها المملوءة بلونها على صبغةٍ خفيفة منه
struct AreaButton: View {
    @Environment(\.theme) private var theme
    let area: PackArea
    var action: () -> Void
    var body: some View {
        let dark = theme.isDark
        Button(action: action) {
            SiteIcon(name: area.site, filled: true, size: 20)
                .foregroundStyle(area.tone(dark))
                .frame(width: 69.4, height: 31.4)
                .background {
                    Capsule().fill(theme.bg)
                        .overlay(Capsule().fill(area.rgb.color.opacity(dark ? 0.18 : 0.14)))
                        .overlay(Capsule().strokeBorder(area.rgb.color.opacity(0.45), lineWidth: 1))
                        .overlay(Capsule().inset(by: 1).stroke(LinearGradient(colors: [.white.opacity(dark ? 0.15 : 0.6), .clear], startPoint: .top, endPoint: .center), lineWidth: 1))
                        .shadow(color: .black.opacity(dark ? 0.35 : 0.08), radius: 6, y: 5)
                }
                .contentShape(Rectangle().inset(by: -8))
        }
        .buttonStyle(PressScale())
        .accessibilityLabel(area.name)
    }
}

extension PackArea {
    /// اسمُ أيقونته في ‎SiteIcon‎
    var site: String {
        switch self {
        case .videos: return "vid"
        case .references: return "ref"
        case .summary: return "sum"
        case .bank: return "bank"
        }
    }
}

// MARK: - رأسُ المساهمة

/// كما في الكمبيوتر: الصورةُ والاسم، ثمّ الغلافُ وتحته الإبهامان، ثمّ العنوانُ والسعرُ والاكتمال، ثمّ إطارٌ لكلّ مساحة.
/// يضيق العرضُ فينزل صفُّ الإطارات تحتهما، وعلى الآيفون يصير شبكةً من عمودين
struct MaydanHead: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    let entry: MaydanEntry
    let state: MaydanState
    let store: CourseStore
    let community: Community
    let width: CGFloat
    let compact: Bool
    @Binding var showAccount: Bool
    @Binding var error: String?
    var onEdit: (() -> Void)?
    var onDelete: () -> Void
    var onOpen: (PackArea) -> Void
    @State private var reported = false

    private var isMine: Bool { entry.post.uid != nil && entry.post.uid == model.session.uid }

    private var framesWidth: CGFloat {
        let w: [PackArea: CGFloat] = L10n.current == .ar ? [.videos: 171, .references: 118, .summary: 154, .bank: 160]
                                                         : [.videos: 176, .references: 122, .summary: 178, .bank: 196]
        var sum: CGFloat = -16
        for a in state.areas { sum += (w[a] ?? 160) + 16 }
        return sum
    }
    /// سطرٌ واحد كالكمبيوتر ما دام للعنوان ما يكفيه
    private var single: Bool {
        if compact { return false }
        // الصورةُ والغلافُ والهوامشُ ثابتةُ العرض: ‎60 + 168 + 22 + 16 + 40‎
        let room: CGFloat = width - 306 - framesWidth
        return room >= 100
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: compact ? 10 : 14) {
                PostAvatar(post: entry.post, size: compact ? 40 : 46)
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 0) {
                        if state.draft == nil { PostNameLine(post: entry.post, compact: compact) { EmptyView() } }
                        else { Text(entry.post.authorName).font(.display(size: compact ? 15 : 16, weight: .bold)).foregroundStyle(theme.ink).lineLimit(1) }
                        Spacer(minLength: 8)
                        if compact { menu(vertical: false) }
                    }
                    .frame(minHeight: 20)
                    HStack(alignment: .top, spacing: 0) {
                        cover
                        titleBlock.padding(.leading, compact ? 14 : 22)
                        if single { frames.fixedSize().padding(.leading, 16).offset(y: -4) }
                        Spacer(minLength: 0)
                    }
                    .padding(.top, single ? 20 : compact ? 10 : 18)
                }
            }
            if !compact && !single {
                // صفُّهم وحدَهم: من عمود النصّ إن وسعهم، وإلّا فمن أوّل الصفّ
                frames.fixedSize().padding(.top, 16).padding(.leading, max(0, min(60, width - 34 - framesWidth)))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.trailing, compact || !single ? 0 : 40)
        .overlay(alignment: single ? .trailing : .topTrailing) { if !compact { menu(vertical: true).padding(.top, single ? 0 : 60) } }
    }

    private var cover: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let d = state.draft {
                EditCover(draft: d, entry: entry, width: compact ? 126 : 168)
                EditActions(draft: d, store: store)
            } else {
                PackCoverView(entry: entry, community: community, width: compact ? 126 : 168)
                    .shadow(color: theme.isDark ? .black.opacity(0.5) : Color(hex: 0x14233f).opacity(0.22), radius: 9, y: 8)
                PostThumbs(post: entry.post, store: store, showAccount: $showAccount, error: $error) { EmptyView() }
            }
        }
    }

    private var titleBlock: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let d = state.draft { EditTitle(draft: d, size: compact ? 15.5 : 16.8) } else {
                Text(state.title ?? "—")
                    .font(.postText(size: compact ? 15.5 : 16.8, weight: .bold)).foregroundStyle(theme.pack.name)
                    .lineLimit(2).multilineTextAlignment(.leading)
                    .frame(minHeight: 25)
            }
            Spacer(minLength: 0)
            if let d = state.draft { PriceChip(draft: d, entry: entry) } else { SaleLine(pack: entry.pack, mine: isMine) }
            Spacer(minLength: 0)
            ProgressLine(state: state, community: community)
        }
        .padding(.top, compact ? 0 : 4)
        .frame(height: (compact ? 106 : 116) + (state.editing ? 8 : 0))
    }

    private var frames: some View {
        HStack(alignment: .top, spacing: 16) {
            ForEach(state.areas) { a in
                AreaFrame(area: a, facts: state.facts(a), comments: state.comments(a), open: state.isOpen) { onOpen(a) }
            }
        }
    }

    @ViewBuilder private func menu(vertical: Bool) -> some View {
        if let d = state.draft { EditStatus(draft: d) } else {
            PostOptionsMenu(isMine: isMine, vertical: vertical, small: !vertical, reported: $reported, onEdit: onEdit, onDelete: onDelete)
        }
    }
}

/// إطاراتُ الآيفون: اثنان في كلّ سطر بمقاسها نفسِه — وحين تُفتح المساهمة تنضمّ في سطرٍ واحد بعددها وحدَه
struct PhoneFrames: View {
    @Environment(\.theme) private var theme
    let entry: MaydanEntry
    let state: MaydanState
    let width: CGFloat
    var onOpen: (PackArea) -> Void

    var body: some View {
        let xs = state.areas
        if state.isOpen {
            HStack(spacing: 8) {
                ForEach(xs) { a in
                    let dark = theme.isDark
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(verbatim: "\(state.facts(a).hero)").font(.postText(size: 15, weight: .bold)).foregroundStyle(a.tone(dark))
                        Text(a.unit).font(.postText(size: 12, weight: .medium)).foregroundStyle(a.word(dark))
                    }
                    .lineLimit(1).minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity).frame(height: 36)
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(a.rgb.color.opacity(0.38), lineWidth: 1.5))
                }
            }
        } else {
            let rows = stride(from: 0, to: xs.count, by: 2).map { Array(xs[$0..<min($0 + 2, xs.count)]) }
            VStack(spacing: 14) {
                ForEach(rows, id: \.self) { r in
                    HStack(alignment: .top, spacing: 12) {
                        ForEach(r) { a in
                            AreaFrame(area: a, facts: state.facts(a), comments: state.comments(a), fills: true) { onOpen(a) }
                        }
                        // مساحةٌ وحدَها في سطرها: بعرض نصفه لا كلِّه
                        if r.count == 1 { Color.clear.frame(maxWidth: .infinity, maxHeight: 1) }
                    }
                }
            }
        }
    }
}

/// «مجانية» بهديّتها، أو قفلٌ وسعر
struct SaleLine: View {
    @Environment(\.theme) private var theme
    let pack: PackData
    /// صاحبُها لا يُعرض له سعرُ ما كتب: «مدفوعة» وحدَها
    var mine = false
    var body: some View {
        let ink = theme.isDark ? Color(hex: 0x8fc9c9) : Color(hex: 0x2c5e65)
        let preview = L("يوجد معاينة مجانية", "Free preview available")
        HStack(spacing: 9) {
            if let p = pack.price, p > 0 {
                if mine {
                    Text(pack.saleMode == "part" ? preview : L("مدفوعة", "Paid")).font(.postText(size: 14, weight: .semibold))
                } else {
                    GlyphIcon("lock", size: 16.8)
                    HStack(spacing: 4) {
                        Text(verbatim: p.formatted(.number.precision(.fractionLength(0...2)).locale(Locale(identifier: "en_US")))).font(.postText(size: 14, weight: .semibold))
                        RiyalMark().fill(ink).frame(width: 12, height: 13).environment(\.layoutDirection, .leftToRight)
                    }
                    if pack.saleMode == "part" { Text(preview).font(.postText(size: 11.5, weight: .medium)).foregroundStyle(theme.inkSoft) }
                }
            } else {
                GlyphIcon("gift", size: 16.8)
                Text(L("مجانية", "Free")).font(.postText(size: 14, weight: .semibold))
            }
        }
        .foregroundStyle(ink)
        .frame(height: 22)
    }
}

/// رمزُ الريال السعوديّ الرسميّ — مسارُه من الموقع
struct RiyalMark: Shape {
    private static let d = "M750,1119C730,1163,716,1211,711,1262L1136,1172C1156,1127,1169,1079,1174,1028ZM1136,901C1156,857,1169,809,1174,758L843,828L843,693L1136,631C1156,587,1169,538,1174,488L843,558L843,72C793,100,748,138,711,183L711,586L579,614L579,6C528,34,483,72,447,117L447,642L151,705C131,750,117,798,112,849L447,777L447,948L88,1024C68,1068,55,1117,50,1167L425,1088C456,1081,482,1063,499,1038L568,936C575,926,579,913,579,899L579,749L711,721L711,992Z"
    func path(in r: CGRect) -> Path {
        let k = min(r.width / 1150, r.height / 1270)
        return Glyph.path(Self.d[...]).applying(CGAffineTransform(translationX: -40, y: 0).concatenating(CGAffineTransform(scaleX: k, y: k)))
            .applying(CGAffineTransform(translationX: r.minX, y: r.minY))
    }
}

/// دائرةُ المساهمة: إكمالُ مفاهيمها وأسئلتِها وشروحِها، وحلقتُها مراحلُ مفاهيم الملخّص — وكلمتُها بجانبها
struct ProgressLine: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    let state: MaydanState
    let community: Community

    var body: some View {
        let t = total
        let pct = Int((t.fraction * 100).rounded())
        HStack(spacing: 14) {
            StageBall(stat: t, size: 24.6)
                .padding(.leading, 4.6)
            Text(pct <= 0 ? L("لم تبدأ بعد", "Not started") : pct >= 100 ? L("مكتملة ✓", "Completed ✓") : L("أكملت \(pct)%", "\(pct)% done"))
                .font(.postText(size: 14, weight: .semibold))
                .foregroundStyle(theme.isDark ? Color.white.opacity(0.62) : Color(hex: 0x5d6b82))
        }
        .frame(height: 30)
    }

    private var total: FolderStat {
        let study = model.study(community)
        var t = FolderStat()
        for a in [PackArea.summary, .bank, .videos] {
            let r = state.stats(a, study: study).root
            t.leaves += r.leaves; t.done += r.done
            if a == .summary { t.stages = r.stages }
        }
        return t
    }
}
