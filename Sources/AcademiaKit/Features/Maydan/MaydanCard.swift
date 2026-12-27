import SwiftUI

/// نافذةُ البطاقة كما في الموقع: صندوقٌ للسؤال فصندوقٌ لكلّ خيار (أو وجهٌ وظهر)، ولكلٍّ لسانٌ من أعلاه بأيقونته —
/// وتحتها مسارُها في المساهمة وتعليقاتُها والتنقّلُ بين أخواتها
struct CardLaunch: Identifiable, Hashable {
    let area: PackArea
    /// أخواتُها بترتيبها — يُتنقَّل بينها
    let siblings: [PackNode]
    var index: Int
    var path: [String]
    /// لونُ مجلدها
    var color: Color?
    var id: String { siblings.indices.contains(index) ? siblings[index].id : "-" }
}

extension MaydanState {
    /// البطاقةُ في سياقها: أخواتُها في مجلدها، واسمُ كلّ مجلدٍ فوقها
    func launch(_ id: String, _ area: PackArea) -> CardLaunch? {
        let roots = area == .summary ? deck : area == .videos ? entry.pack.videos : entry.pack.bank
        func walk(_ ns: [PackNode], _ path: [String], _ color: Color?) -> CardLaunch? {
            let leaves = ns.filter { !$0.isFolder }
            if let i = leaves.firstIndex(where: { $0.id == id }) { return CardLaunch(area: area, siblings: leaves, index: i, path: path, color: color) }
            for n in ns { if case .folder(let f) = n, let hit = walk(f.children, path + [f.name.trimmingCharacters(in: .whitespaces)], Theme.folder(f)) { return hit } }
            return nil
        }
        return walk(roots, [], nil)
    }
}

/// ألوانُ نافذة البطاقة: الرأسُ والذيلُ درجةٌ فوق جوفها، وصناديقُها ورقٌ مخطَّطٌ يقول «تُقرأ ولا تُكتب»
struct CardInk2 {
    let dark: Bool
    var bar: Color { Color(hex: dark ? 0x1d3036 : 0xf7fafa) }
    var body: Color { Color(hex: dark ? 0x0f2126 : 0xc8cccd) }
    var field: Color { Color(hex: dark ? 0x1a2e34 : 0xffffff) }
    var edge: Color { dark ? Color.white.opacity(0.62) : Color(hex: 0x14233f).opacity(0.45) }
    var hatch: Color { dark ? Color.white.opacity(0.043) : Color(hex: 0x14233f).opacity(0.043) }
    var text: Color { Color(hex: dark ? 0xeef5f6 : 0x35455c) }
    var soft: Color { Color(hex: dark ? 0xcfe0e3 : 0x5d6b82) }
    var line: Color { dark ? Color.white.opacity(0.14) : Color(hex: 0x2c5e65).opacity(0.18) }
    static let seal = Color(hex: 0x4e9d57)
}

struct CardWindow: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    @Environment(\.horizontalSizeClass) private var width
    @State var launch: CardLaunch
    let state: MaydanState
    let community: Community
    let course: Course
    @State private var talk = false
    @State private var zoom = CardRuler.kept

    private var ink: CardInk2 { CardInk2(dark: theme.isDark) }
    private var compact: Bool { width == .compact }

    var body: some View {
        let n = launch.siblings.indices.contains(launch.index) ? launch.siblings[launch.index] : nil
        VStack(spacing: 0) {
            header(n)
            ScrollView {
                VStack(spacing: 10) {
                    CardRuler(zoom: $zoom, color: ink.soft)
                    if let n { content(n) }
                }
                .padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 24)
                .frame(maxWidth: 760)
                .frame(maxWidth: .infinity)
                .id(launch.index)
                .transition(.opacity)
            }
            footer(n)
        }
        .background(ink.body.ignoresSafeArea())
        .sheet(isPresented: $talk) {
            if let s = state.talk, let n { CommentsSheet(store: s, nid: n.id, title: n.title).themed(.community(community)) }
        }
    }

    // MARK: الترويسة: ختمُ البطاقة وصاحبُها

    private func header(_ n: PackNode?) -> some View {
        ZStack {
            SealedBy(seal: seal(n), owner: owner).padding(.horizontal, 52)
            HStack {
                Button { dismiss() } label: { Image(systemName: "xmark").font(.system(size: 14, weight: .bold)).foregroundStyle(ink.soft).frame(width: 44, height: 44).contentShape(Rectangle()) }
                    .buttonStyle(.plain).accessibilityLabel(L("إغلاق", "Close"))
                Spacer()
                if let n, launch.area == .summary { DoneToggle(id: record(n)) }
            }
        }
        .padding(.horizontal, 8).frame(height: 54)
        .background(ink.bar)
        .overlay(alignment: .bottom) { ink.line.frame(height: 1) }
    }

    private var owner: String {
        let p = state.entry.post
        return p.uid != nil && p.uid == model.session.uid ? L("أنت", "You") : p.authorName
    }
    private func seal(_ n: PackNode?) -> PackNode.Seal {
        switch n { case .card(let c)?: return c.seal; case .question(let q)?: return q.seal; default: return PackNode.Seal() }
    }

    // MARK: الصناديق

    @ViewBuilder private func content(_ n: PackNode) -> some View {
        switch n {
        case .question(let q):
            box(q.stem, tall: true) { if q.type == .q { QuestionMark(on: false, tint: ink.edge) } else { GlyphIcon(q.type == .io ? "k-io" : "k-cloze", size: 18) } }
            if q.type == .q || !q.options.isEmpty {
                ForEach(Array(q.options.enumerated()), id: \.offset) { i, o in
                    box(o) { GlyphIcon("opt", size: 19).foregroundStyle(Color(hex: i == q.correct ? 0x4e9d57 : 0xc0455f)) }
                }
            } else if !q.optionsHTML.isEmpty { box(q.optionsHTML) { GlyphIcon("back", size: 18) } }
            linked(q)
        case .card(let c):
            box(c.front, tall: true) { GlyphIcon(c.type == .io ? "k-io" : c.type == .cloze ? "k-cloze" : "front", size: 18) }
            if !c.back.isEmpty { box(c.back, tall: true) { GlyphIcon("back", size: 18) } }
            pages(c.id)
        default: EmptyView()
        }
    }

    private func box<I: View>(_ html: String, tall: Bool = false, @ViewBuilder icon: () -> I) -> some View {
        ReadBox(ink: ink, tall: tall, icon: icon()) {
            RichHTML(html: html, size: 15.5 * CGFloat(zoom), weight: .regular, ink: ink.text, spacing: 8, hug: true)
        }
    }
    /// المفاهيمُ التي يختبرها السؤال: ضغطُها يفتح مجلدها في الملخّص
    @ViewBuilder private func linked(_ q: PackNode.Question) -> some View {
        let xs = q.links.compactMap { id in state.entry.pack.summary.leaves.first { $0.id == id } }
        if !xs.isEmpty {
            FlowLayout(spacing: 7) {
                ForEach(xs) { c in
                    Button { dismiss(); state.reveal(concept: c.id) } label: { chip("link", c.title, PackArea.summary) }.buttonStyle(PressScale())
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// تظليلاتُ المفهوم في المصدر: ضغطُها يفتح صفحتها
    @ViewBuilder private func pages(_ id: String) -> some View {
        let xs = state.entry.pack.marks.filter { $0.concepts.contains(id) }
        if !xs.isEmpty {
            FlowLayout(spacing: 7) {
                ForEach(xs) { m in
                    Button { dismiss(); state.openPage(m) } label: { chip("mark", L("صفحة \(m.page)", "Page \(m.page)"), PackArea.references) }.buttonStyle(PressScale())
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func chip(_ g: String, _ t: String, _ a: PackArea) -> some View {
        HStack(spacing: 6) { GlyphIcon(g, size: 14); Text(t).font(.postText(size: 12.5, weight: .bold)).lineLimit(1) }
            .foregroundStyle(a.tone(theme.isDark))
            .padding(.horizontal, 11).frame(height: 32)
            .background(Capsule().fill(ink.field).overlay(Capsule().fill(a.rgb.color.opacity(0.14))))
    }

    // MARK: الذيل: مسارُها وأخبارُها، والتنقّلُ بين أخواتها

    private func footer(_ n: PackNode?) -> some View {
        Group {
            if compact {
                VStack(spacing: 6) {
                    path
                    HStack(spacing: 0) { steps; Spacer(); news(n, flat: true) }
                }
            } else {
                HStack(spacing: 10) {
                    steps.frame(width: 118, alignment: .leading)
                    path.frame(maxWidth: .infinity)
                    news(n, flat: false).frame(width: 118, alignment: .trailing)
                }
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 7)
        .background(ink.bar.ignoresSafeArea(edges: .bottom))
        .overlay(alignment: .top) { ink.line.frame(height: 1) }
    }

    private var steps: some View {
        HStack(spacing: 0) {
            move(-1)
            Text(verbatim: "\(launch.index + 1)/\(launch.siblings.count)").font(.postText(size: 12.5, weight: .bold)).monospacedDigit().foregroundStyle(ink.soft)
                .environment(\.layoutDirection, .leftToRight).frame(minWidth: 34)
            move(1)
        }
    }

    private func news(_ n: PackNode?, flat: Bool) -> some View {
        let polled: PackNode.Polled? = { switch n { case .card(let c)?: return c.polled; case .question(let q)?: return q.polled; default: return nil } }()
        let r = n.map { model.study(community).record(record($0)) } ?? SRSRecord()
        return Button { talk = true } label: {
            FactCluster(comments: n.map { state.talk?.count($0.id) ?? 0 } ?? 0, right: (polled?.ok ?? 0) + r.ok, wrong: (polled?.no ?? 0) + r.no, flat: flat)
        }
        .buttonStyle(PressScale())
    }

    private var path: some View {
        CardPath(course: course, community: community, status: Visibility(rawValue: state.entry.post.st ?? "") ?? .pub,
                 names: launch.path, color: launch.color ?? launch.area.rgb.color, count: launch.siblings.count, brief: compact)
    }

    private func move(_ d: Int) -> some View {
        let to = launch.index + d
        let ok = launch.siblings.indices.contains(to)
        let left = (d > 0) == (L10n.current == .ar)
        return Button { withAnimation(.smooth(duration: 0.24)) { launch.index = to } } label: {
            Image(systemName: left ? "chevron.left" : "chevron.right").font(.system(size: 14, weight: .bold))
                .foregroundStyle(ink.soft.opacity(ok ? 1 : 0.25)).frame(width: 38, height: 38).contentShape(Rectangle())
        }
        .buttonStyle(PressScale()).disabled(!ok)
        .accessibilityLabel(d > 0 ? L("التالي", "Next") : L("السابق", "Previous"))
    }

    private func record(_ n: PackNode) -> String {
        switch n { case .card(let c): return c.recordID; case .question(let q): return q.recordID; default: return n.id }
    }
}

/// «المكتبة / مساهمةٌ في رياضيات 105 / مجلدُها» — وفي التحرير يُضغط فتُنقل إلى غيره
struct CardPath: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    let course: Course
    let community: Community
    let status: Visibility
    /// مجلداتُها من أعلاها — وخاليةٌ في الجذر
    let names: [String]
    let color: Color
    let count: Int
    /// في الضيق: يملأ السطر
    var brief = false
    var tone: Color = CardInk2.seal
    /// يُضغط: سهمٌ قبل المجلد
    var opens = false

    /// كاملًا إن وسعه المكان، وإلّا فالمادةُ والمجلد: اسمُ المجلد أحقُّ بالسعة
    var body: some View {
        if brief { line(whole: false) } else { ViewThatFits(in: .horizontal) { line(whole: true); line(whole: false) } }
    }

    private func line(whole: Bool) -> some View {
        let ink = CardInk2(dark: theme.isDark)
        let slash = Text(verbatim: "/").foregroundStyle(ink.soft.opacity(0.6))
        // في الجذر: اسمُه، ورمزُه كتابُ المادة لا مجلد
        let root = names.isEmpty
        return HStack(spacing: 7) {
            GlyphIcon("library", size: 16)
            if whole {
                Text(L("المكتبة", "Library"))
                slash
                Text(L("مساهمة", "Contribution"))
                Image("pst-\(status.rawValue)", bundle: .app).renderingMode(.template).resizable().frame(width: 12, height: 12)
                Text(L("في", "in"))
            }
            book
            Text(course.displayName).fixedSize()
            slash
            HStack(spacing: 6) {
                if opens { Image(systemName: "chevron.down").font(.system(size: 9.5, weight: .bold)).foregroundStyle(tone) }
                if root { book } else { FolderMark(color: color, size: 16) }
                Text(root ? L("الجذر", "Top level") : names.joined(separator: " :: "))
                    .font(.display(size: 12.5, weight: .bold)).foregroundStyle(theme.isDark ? .white : Color(hex: 0x14233f)).truncationMode(.head)
                Text(verbatim: "(\(count))").fixedSize()
            }
            .overlay(alignment: .bottom) { DotLine().stroke(tone, style: StrokeStyle(lineWidth: 1.2, lineCap: .round, dash: [0.5, 3])).frame(height: 1).offset(y: 5) }
        }
        .font(.display(size: 12, weight: .regular)).foregroundStyle(ink.soft).lineLimit(1)
        .padding(.horizontal, 13).frame(height: 34).frame(maxWidth: brief ? .infinity : nil, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(ink.dark ? Color.white.opacity(0.045) : Color(hex: 0x14233f).opacity(0.035)))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(ink.line, lineWidth: 1))
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
    private var book: some View { BookCover(course: course, imageURL: model.catalog(community).coverURL(course.code), width: 14, tilt: 0) }
    private struct DotLine: Shape { func path(in r: CGRect) -> Path { Path { $0.move(to: CGPoint(x: r.minX, y: r.midY)); $0.addLine(to: CGPoint(x: r.maxX, y: r.midY)) } } }
}

/// مسطرةُ التقريب: لنافذة البطاقة قراءةً وتحريرًا
struct CardRuler: View {
    @Binding var zoom: Double
    let color: Color
    var body: some View {
        HStack(spacing: 2) {
            step("minus", L("تصغير", "Smaller"), -0.1)
            Button { set(1) } label: { Text(verbatim: "\(Int((zoom * 100).rounded()))%").font(.postText(size: 12, weight: .bold)).monospacedDigit().frame(width: 42, height: 26).contentShape(Rectangle()) }
            step("plus", L("تكبير", "Bigger"), 0.1)
        }
        .buttonStyle(.plain).foregroundStyle(color)
        .environment(\.layoutDirection, .rightToLeft)
        .padding(.bottom, -6)
    }
    private func step(_ g: String, _ t: String, _ d: Double) -> some View {
        Button { set(zoom + d) } label: { Image(systemName: g).font(.system(size: 11, weight: .bold)).frame(width: 36, height: 26).contentShape(Rectangle()) }.accessibilityLabel(t)
    }
    private func set(_ z: Double) {
        withAnimation(Motion.micro) { zoom = min(2, max(0.7, (z * 10).rounded() / 10)) }
        LocalPrefs.set(Self.key, zoom)
    }
    static let key = "maydan.cardZoom"
    static var kept: Double { LocalPrefs.get(key, as: Double.self) ?? 1 }
}

/// الختمُ وصاحبُ البطاقة إلى جنبه — في نافذة البطاقة، وفي الاختبار حين يخرج الجواب
struct SealedBy: View {
    let seal: PackNode.Seal
    let owner: String
    var tone: Color = CardInk2.seal
    /// لم تنزل بعد: رقمُها وحدَه
    var bare = false
    /// تحته نسخٌ تُفتح
    var opens = false
    var body: some View {
        HStack(spacing: 9) {
            CardSeal(seal: seal, tone: tone, bare: bare, opens: opens)
            if !owner.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    Text(L("صاحبها", "owner")).font(.postText(size: 9.5, weight: .medium)).fixedSize()
                    Text(owner).font(.postText(size: 12.5, weight: .bold)).lineLimit(1)
                }
                .foregroundStyle(tone)
                .accessibilityElement(children: .combine)
            }
        }
    }
}

/// ختمُ البطاقة: طوقان، فيهما نسختُها ثمّ كعبٌ بعدد من نبّه على خطأٍ فيها وما عُرض عليها من تعديل
struct CardSeal: View {
    let seal: PackNode.Seal
    var tone: Color = CardInk2.seal
    var bare = false
    var opens = false
    var body: some View {
        let c = tone
        HStack(spacing: 0) {
            HStack(spacing: 4) {
                if opens { Image(systemName: "chevron.down").font(.system(size: 8.5, weight: .bold)).padding(.trailing, 2) }
                Text(L("نسخة", "ver")).font(.display(size: 9.5, weight: .regular)).opacity(0.85)
                Text(verbatim: "\(seal.version).0").font(.display(size: 12.5, weight: .bold))
            }
            .padding(.leading, 12).padding(.trailing, 10)
            if !bare {
                HStack(spacing: 7) {
                    stat("warn", seal.warns)
                    c.opacity(0.5).frame(width: 1)
                    stat("offers", seal.offers)
                }
                .padding(.horizontal, 8).frame(maxHeight: .infinity)
                .background(c.opacity(0.09))
                .overlay(alignment: .leading) { c.opacity(0.5).frame(width: 1) }
            }
        }
        .frame(height: 23)
        .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 3, style: .continuous).strokeBorder(c.opacity(0.55), lineWidth: 1))
        .padding(3.5)
        .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(c, lineWidth: 2))
        .foregroundStyle(c)
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L("نسخة \(seal.version)، التنبيهات \(seal.warns)، الاقتراحات \(seal.offers)", "Version \(seal.version), \(seal.warns) warnings, \(seal.offers) suggestions"))
    }
    private func stat(_ g: String, _ n: Int) -> some View {
        HStack(spacing: 3) { GlyphIcon(g, size: 12); Text(verbatim: "\(n)").font(.display(size: 10, weight: .bold)) }.opacity(n == 0 ? 0.6 : 1)
    }
}

/// صندوقٌ يُقرأ: لسانُه أيقونتُه، وورقُه مخطَّط، وفي زاويته قفل
struct ReadBox<Icon: View, Content: View>: View {
    let ink: CardInk2
    var tall = false
    let icon: Icon
    @ViewBuilder var content: Content
    var body: some View {
        let shape = TabBoxShape(w: 26, h: 26)
        content
            .frame(maxWidth: .infinity, minHeight: tall ? 58 : 44, alignment: .topLeading)
            .padding(.leading, 14).padding(.trailing, 30).padding(.vertical, 12)
            .background {
                shape.fill(ink.field)
                    .overlay(Stripes(gap: 18.4).stroke(ink.hatch, lineWidth: 6).clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous)).environment(\.layoutDirection, .leftToRight))
                    .overlay(shape.stroke(ink.edge, lineWidth: 1))
            }
            .overlay(alignment: tall ? .bottomTrailing : .trailing) { GlyphIcon("lock", size: tall ? 16 : 14).foregroundStyle(ink.edge).opacity(0.75).padding(11) }
            .overlay(alignment: .top) { icon.foregroundStyle(ink.edge).frame(height: 26).offset(y: -25) }
            .padding(.top, 27)
    }
}

/// علامةُ «أكملته» في رأس نافذة المفهوم
private struct DoneToggle: View {
    @Environment(\.theme) private var theme
    let id: String
    var body: some View {
        let on = PackProgress.shared.isDone(id)
        Button { withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) { PackProgress.shared.toggleDone(id) } } label: {
            ZStack {
                Circle().fill(on ? Color(hex: 0x4e9d57) : .clear)
                Circle().strokeBorder(on ? .clear : theme.inkSoft.opacity(0.6), lineWidth: 1.6)
                CheckMark().stroke(on ? .white : theme.inkSoft.opacity(0.7), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round)).padding(3)
            }
            .frame(width: 26, height: 26).environment(\.layoutDirection, .leftToRight)
            .frame(width: 40, height: 40).contentShape(Rectangle())
        }
        .buttonStyle(PressScale())
        .sensoryFeedback(.success, trigger: on) { _, n in n }
        .accessibilityLabel(on ? L("أكملته", "Done") : L("علّمه مكتملًا", "Mark done"))
    }
}

struct TabBoxShape: Shape {
    /// نصفُ عرض اللسان وقامتُه
    var w: CGFloat = 24
    var h: CGFloat = 22
    var animatableData: AnimatablePair<CGFloat, CGFloat> { get { AnimatablePair(w, h) } set { w = newValue.first; h = newValue.second } }
    func path(in r: CGRect) -> Path {
        let m = r.midX
        let q: [(Double, Double, Double)] = [
            (Double(r.minX), Double(r.minY), 18), (Double(m - w), Double(r.minY), 11), (Double(m - w), Double(r.minY - h), 13), (Double(m + w), Double(r.minY - h), 13),
            (Double(m + w), Double(r.minY), 11), (Double(r.maxX), Double(r.minY), 18), (Double(r.maxX), Double(r.maxY), 18), (Double(r.minX), Double(r.maxY), 18)
        ]
        return PaneVec.rounded(q)
    }
}
