import SwiftUI

/// مفهومٌ في الملخّص برقمه في ترتيبه
struct Concept: Identifiable, Hashable {
    let id: String
    let recordID: String
    let number: Int
    let front: String
    let back: String
    let kind: PackNode.CardType
    let pos: PackNode.Spot?
    let key: String?

    init?(_ n: PackNode, number: Int) {
        self.number = number
        switch n {
        case .card(let c):
            id = c.id; recordID = c.recordID; front = c.front; back = c.back; kind = c.type; pos = c.pos; key = c.key
        case .question(let q):
            id = q.id; recordID = q.recordID; front = q.stem
            let right = q.correct.flatMap { q.options.indices.contains($0) ? q.options[$0] : nil }
            back = right.map { "<b>" + $0 + "</b>" + (q.explanation.map { "<br>" + $0 } ?? "") } ?? q.explanation ?? ""
            kind = q.type; pos = nil; key = q.key
        default: return nil
        }
    }

    /// فراغٌ في وجهه، أو صورةٌ أُخفي بعضُها: جوابُه في الوجه نفسِه
    var selfAnswering: Bool { kind == .cloze || kind == .io }
}

extension MaydanState {
    /// جذرُ الملخّص: مفاهيمُ خارج المجلدات
    static let rootFolder = "§root"

    var summaryFolders: [PackNode] {
        let folders = entry.pack.summary.filter(\.isFolder)
        let loose = entry.pack.summary.filter { !$0.isFolder }
        guard !loose.isEmpty else { return folders }
        let root = PackNode.folder(.init(id: Self.rootFolder, name: L("الجذر", "Root"), colorIndex: nil, emoji: nil, page: nil, children: loose))
        return [root] + folders
    }

    func find(_ id: String) -> PackNode.Folder? {
        func walk(_ ns: [PackNode]) -> PackNode.Folder? {
            for n in ns { if case .folder(let f) = n { if f.id == id { return f }; if let hit = walk(f.children) { return hit } } }
            return nil
        }
        return walk(summaryFolders)
    }

    var openFolder: PackNode.Folder? { folder.flatMap(find) }

    /// ما يُعرض: مفاهيمُ المجلد وما تحته، أو ما فيه هو وحدَه
    var concepts: [Concept] {
        guard let f = openFolder else { return [] }
        let xs = solo ? f.children.filter { !$0.isFolder } : f.children.leaves
        return xs.enumerated().compactMap { Concept($1, number: $0 + 1) }
    }

    /// الوجهُ يختار ولا يطوي؛ والمفتوحُ المختارُ يبدّل «وحدَه» (ما فيه هو بلا مجلداته)
    func pick(_ f: PackNode.Folder) {
        let kids = f.children.contains(where: \.isFolder)
        if kids && expanded.contains(f.id) {
            solo = !(folder == f.id && solo)
            // لا مفاهيمَ فيه هو: لا معنى لـ«وحدَه»
            if !f.children.contains(where: { !$0.isFolder }) { solo = false }
        } else { solo = false }
        folder = f.id
        paper = 0
    }

    /// المثلّثُ يفتح ويطوي ولا يختار — وطيُّ ما فيه المختارُ ينقل الاختيارَ إليه
    func toggleTray(_ f: PackNode.Folder) {
        if expanded.contains(f.id) {
            expanded.remove(f.id)
            if folder == f.id { solo = false }
            else if let s = folder, f.children.contains(where: { Self.has($0, s) }) { folder = f.id; solo = false; paper = 0 }
        } else { expanded.insert(f.id) }
    }

    private static func has(_ n: PackNode, _ id: String) -> Bool { n.id == id || n.children.contains { has($0, id) } }

    /// لُمس تظليلٌ في الكتاب: يُفتح مجلدُ مفهومه ويُشار إليه
    func show(mark m: HighlightMark) {
        guard let c = m.concepts.first else { return }
        reveal(concept: c)
    }

    /// صفحةُ التظليل في مصدرها
    func openPage(_ m: HighlightMark) {
        guard let i = entry.pack.references.firstIndex(where: { $0.suffix == m.source }) else { return }
        withAnimation(Motion.pane) {
            if !isOpen(.references) { toggle(.references) }
            source = i; page = max(0, m.page - 1); bookOpen = true; focus = .references
        }
    }

    func reveal(concept id: String) {
        func path(_ ns: [PackNode], _ trail: [PackNode.Folder]) -> [PackNode.Folder]? {
            for n in ns {
                if n.id == id { return trail }
                if case .folder(let f) = n, let hit = path(f.children, trail + [f]) { return hit }
            }
            return nil
        }
        guard let t = path(summaryFolders, []), let last = t.last else { return }
        withAnimation(Motion.pane) {
            if !isOpen(.summary) { toggle(.summary) }
            for f in t.dropLast() { expanded.insert(f.id) }
            folder = last.id; solo = false
            if let i = concepts.firstIndex(where: { $0.id == id }) { paper = i }
            pointed = id
        }
    }

    /// قامةُ صفّ المجلدات: ثمانٍ وثلاثون، ويطول بما انفتح فيه
    func trayHeight(_ ns: [PackNode]) -> CGFloat {
        var h: CGFloat = 38
        for n in ns { if case .folder(let f) = n, expanded.contains(f.id), f.children.contains(where: \.isFolder) { h = max(h, 49 + trayHeight(f.children.filter(\.isFolder)) + 6.5) } }
        return h
    }
    var stripHeight: CGFloat { trayHeight(summaryFolders) + 19 }
}

// MARK: - شريطُ المجلدات

/// كبسولاتٌ زجاجيّة تتقاسم العرض بالتساوي، وما طال اسمُه أخذ عرضَه؛ وما زاد عن العرض يُمرَّر
private struct EqualShare: Layout {
    var total: CGFloat
    var spacing: CGFloat = 6

    private func widths(_ subs: Subviews) -> [CGFloat] {
        let ideal = subs.map { $0.sizeThatFits(.unspecified).width }
        var out = ideal
        var rest = total - spacing * CGFloat(max(0, subs.count - 1))
        guard ideal.reduce(0, +) < rest else { return ideal }
        // من زاد على نصيبه أخذ عرضَه، والباقون يتقاسمون ما بقي
        var open = Array(ideal.indices)
        while !open.isEmpty {
            let share = rest / CGFloat(open.count)
            let big = open.filter { ideal[$0] > share }
            if big.isEmpty { for i in open { out[i] = share }; break }
            for i in big { rest -= ideal[i] }
            open.removeAll { big.contains($0) }
        }
        return out
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let w = widths(subviews)
        let h = subviews.enumerated().map { $1.sizeThatFits(ProposedViewSize(width: w[$0], height: proposal.height)).height }.max() ?? 0
        return CGSize(width: w.reduce(0, +) + spacing * CGFloat(max(0, w.count - 1)), height: max(h, proposal.height ?? 0))
    }

    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let w = widths(subviews)
        var x = b.minX
        for (i, s) in subviews.enumerated() {
            s.place(at: CGPoint(x: x, y: b.minY), anchor: .topLeading, proposal: ProposedViewSize(width: w[i], height: b.height))
            x += w[i] + spacing
        }
    }
}

struct FolderStrip: View {
    @Environment(AppModel.self) private var model
    let entry: MaydanEntry
    let state: MaydanState
    let community: Community
    let width: CGFloat

    /// زاويةُ البداية لأيقونة المساحة وأقواس عرضها
    private let corner: CGFloat = 36

    var body: some View {
        let folders = state.summaryFolders
        let stats = state.stats(.summary, study: model.study(community))
        let h = state.trayHeight(folders)
        ScrollView(.horizontal, showsIndicators: false) {
            StripRow(nodes: folders, total: max(60, width - corner - 8), height: h, state: state, stats: stats)
                .frame(height: h)
                .padding(.trailing, 8)
        }
        .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
        .scrollClipDisabled()
        .frame(width: max(0, width - corner))
        .clipShape(Rectangle().inset(by: -1))
        .padding(.leading, corner)
        .padding(.top, 11).padding(.bottom, 8)
        .frame(width: width, alignment: .leading)
    }
}

private struct StripRow: View {
    let nodes: [PackNode]
    let total: CGFloat
    let height: CGFloat
    let state: MaydanState
    let stats: AreaStats
    var body: some View {
        EqualShare(total: total) {
            ForEach(nodes) { n in
                if case .folder(let f) = n { FolderPill(folder: f, state: state, stats: stats, height: height).frame(maxWidth: .infinity) }
            }
        }
        .frame(height: height)
    }
}

private struct FolderPill: View {
    @Environment(\.theme) private var theme
    let folder: PackNode.Folder
    let state: MaydanState
    let stats: AreaStats
    let height: CGFloat

    var body: some View {
        let kids = folder.children.filter(\.isFolder)
        let open = !kids.isEmpty && state.expanded.contains(folder.id)
        let on = state.folder == folder.id
        let dark = theme.isDark
        let r: CGFloat = open ? 24 : 19
        let shape = RoundedRectangle(cornerRadius: r, style: .continuous)
        VStack(alignment: .leading, spacing: 0) {
            face(kids: !kids.isEmpty, open: open)
                .frame(height: open ? 49 : 38)
            if open {
                StripRow(nodes: kids, total: 0, height: state.trayHeight(kids), state: state, stats: stats)
                    .padding(.horizontal, 6).padding(.bottom, 6.5)
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: height, alignment: .top)
        .background {
            shape.fill(dark ? Color.white.opacity(on && !open ? 0.15 : 0.067) : Color.white.opacity(on && !open ? 0.95 : 0.55))
                .overlay(shape.fill(open ? Theme.folder(folder).opacity(dark ? 0.06 : 0.05) : .clear))
                .overlay(shape.strokeBorder(LinearGradient(colors: [.white.opacity(dark ? 0.16 : 0.95), .white.opacity(dark ? 0.03 : 0.3)], startPoint: .top, endPoint: .bottom), lineWidth: 0.8))
                .shadow(color: .black.opacity(dark ? 0.16 : 0.06), radius: 5, y: 3)
        }
        .overlay { if on { shape.strokeBorder(Theme.folder(folder), lineWidth: 1.6) } }
        .contentShape(shape)
        .onTapGesture { withAnimation(Motion.morph) { state.pick(folder); state.focus = .summary } }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(folder.name)
    }

    private func face(kids: Bool, open: Bool) -> some View {
        // المفتوحُ يقول ما فيه هو، والمطويُّ ما فيه كلَّه
        let s = stats.of(folder.id)
        let root = folder.id == MaydanState.rootFolder
        return HStack(spacing: 8) {
            if kids {
                TreeTriangle(open: open, rtl: L10n.current == .ar).fill(theme.pack.tri.opacity(0.75))
                    .frame(width: 11, height: 11)
                    .environment(\.layoutDirection, .leftToRight)
                    .frame(width: 26, height: 38).contentShape(Rectangle())
                    .onTapGesture { withAnimation(.smooth(duration: 0.3)) { state.toggleTray(folder); state.focus = .summary } }
                    .padding(.trailing, -8)
                    .accessibilityElement().accessibilityAddTraits(.isButton)
                    .accessibilityLabel(open ? L("طيّ \(folder.name)", "Collapse \(folder.name)") : L("توسيع \(folder.name)", "Expand \(folder.name)"))
            }
            if let e = folder.emoji.flatMap(FolderFace.emoji) { Text(verbatim: e).font(.system(size: 17)).frame(width: 22, height: 22) }
            else { FolderMark(color: root ? theme.pack.count : Theme.folder(folder), size: 22) }
            Text(folder.name.trimmingCharacters(in: .whitespaces)).font(.postText(size: 13, weight: .bold)).foregroundStyle(theme.isDark ? Color(hex: 0xeef2f3) : Color(hex: 0x14233f))
                .lineLimit(1).truncationMode(.tail)
                .frame(maxWidth: 210, alignment: .leading)
                .fixedSize()
            StageBall(stat: s, timed: state.timed.contains(.summary), size: 22, count: open ? s.direct : nil)
                .padding(.leading, 4)
        }
        .padding(.leading, kids ? 4 : 14).padding(.trailing, 15)
        .fixedSize()
    }
}

/// وجهُ المجلد حرفًا: يُحفظ في الموقع باسمه
enum FolderFace {
    static func emoji(_ name: String) -> String? {
        guard !name.isEmpty else { return nil }
        // حرفٌ محفوظٌ كما هو
        if name.unicodeScalars.contains(where: { $0.value > 0x2000 }) { return name }
        return FolderEmoji.char(name)
    }
}

// MARK: - لوحُ الملخّص

struct SummaryPane: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    let entry: MaydanEntry
    let state: MaydanState
    let community: Community
    let course: Course
    let size: CGSize
    let foot: CGFloat
    let touch: Bool
    @Binding var showAccount: Bool
    var onOpen: (Concept) -> Void

    var body: some View {
        let xs = state.concepts
        // الصفحةُ المبرمَجة هي «لوحُ» مجلدها، وعرضا الجدول والأوراق لبطائقه إن كانت له
        let page = state.openFolder?.space.flatMap { state.summaryView == .tree || xs.isEmpty ? $0 : nil }
        Group {
            if state.folder == nil {
                SummaryWaiting(size: size)
            } else if let page {
                SpacePane(entry: entry, state: state, page: page, community: community, course: course, size: size, foot: foot, showAccount: $showAccount)
            } else if xs.isEmpty {
                Text(L("لا مفاهيم في هذا المجلد", "No concepts in this folder"))
                    .font(.postText(size: 15, weight: .bold)).foregroundStyle(theme.pack.name)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                switch state.summaryView {
                case .table: ConceptTable(items: xs, headers: state.openFolder?.headers ?? [], state: state, community: community, size: size, foot: foot, onOpen: onOpen)
                case .cards: ConceptPapers(items: xs, state: state, community: community, size: size, foot: foot, onOpen: onOpen)
                case .tree: ConceptBoard(items: xs, links: state.openFolder?.links ?? [], state: state, community: community, size: size, foot: foot, onOpen: onOpen)
                }
            }
        }
        .id("\(state.folder ?? "")·\(state.solo)·\(page == nil ? state.summaryView.rawValue : "sp")")
        .transition(.opacity)
        .frame(width: size.width, height: size.height)
    }
}

/// قبل أن يُختار مجلد: رسمةٌ و«هنا يظهر الملخص» وسهمٌ إلى المجلدات
struct SummaryWaiting: View {
    @Environment(\.theme) private var theme
    let size: CGSize
    @State private var nudge = false

    var body: some View {
        let w = min(170, size.width * 0.62)
        VStack(spacing: 0) {
            art.frame(width: w, height: w * 0.65)
            Text(L("هنا يظهر الملخص", "The summary appears here")).font(.postText(size: 18, weight: .bold)).foregroundStyle(theme.pack.name)
                .multilineTextAlignment(.center)
                .padding(.top, 20)
            HStack(spacing: 9) {
                Image(systemName: "arrow.up").font(.system(size: 12, weight: .bold)).offset(y: nudge ? -3 : 1)
                    .animation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true), value: nudge)
                Text(L("يمكنك من الأعلى اختيار المجلد المطلوب", "Choose a folder from above")).font(.postText(size: 13, weight: .semibold))
                    .multilineTextAlignment(.center)
            }
            .foregroundStyle(theme.pack.soft)
            .padding(.top, 14).padding(.horizontal, 12)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear { nudge = true }
    }

    private var art: some View {
        let ln = theme.isDark ? Color(hex: 0x3f4a4d) : Color(hex: 0xc9d4d7), hi = theme.isDark ? Color(hex: 0x5b686c) : Color(hex: 0x8fa3a9)
        let bg = theme.pack.pane
        return Canvas { ctx, sz in
            let k = sz.width / 200
            var c = ctx
            c.scaleBy(x: k, y: k); c.translateBy(x: 0, y: 6)
            func round(_ g: GraphicsContext, _ r: CGRect, _ q: CGFloat, fill: Color?, _ s: Color, _ w: CGFloat) {
                let p = Path(roundedRect: r, cornerRadius: q)
                if let fill { g.fill(p, with: .color(fill)) }
                g.stroke(p, with: .color(s), lineWidth: w)
            }
            func line(_ g: GraphicsContext, _ d: String, _ s: Color, _ w: CGFloat) {
                g.stroke(Glyph.path(d[...]), with: .color(s), style: StrokeStyle(lineWidth: w, lineCap: .round, lineJoin: .round))
            }
            // الجدول
            var a = c
            a.translateBy(x: 52, y: 70); a.rotate(by: .degrees(-11)); a.translateBy(x: -52, y: -70)
            round(a, CGRect(x: 18, y: 26, width: 68, height: 88), 11, fill: bg, ln, 1.8)
            line(a, "M18,44L86,44M18,62L86,62M18,80L86,80M18,98L86,98M42,26L42,114", ln, 1.5)
            line(a, "M26,35L34,35M50,35L76,35M26,53L34,53M50,53L70,53M26,71L34,71M50,71L74,71M26,89L34,89M50,89L66,89", ln, 4)
            // اللوحة
            var b = c
            b.translateBy(x: 148, y: 70); b.rotate(by: .degrees(11)); b.translateBy(x: -148, y: -70)
            round(b, CGRect(x: 114, y: 26, width: 68, height: 88), 11, fill: bg, ln, 1.8)
            round(b, CGRect(x: 134, y: 38, width: 28, height: 12), 4, fill: nil, ln, 1.6)
            line(b, "M148,50L148,59M128,59L168,59M128,59L128,67M148,59L148,67M168,59L168,67M148,79L148,87", ln, 1.6)
            for r in [CGRect(x: 120, y: 67, width: 16, height: 11), CGRect(x: 140, y: 67, width: 16, height: 11), CGRect(x: 160, y: 67, width: 16, height: 11), CGRect(x: 140, y: 87, width: 16, height: 11)] {
                round(b, r, 3.5, fill: nil, ln, 1.6)
            }
            // الورقة
            let front = Glyph.path("M80,18L120,18C128,18,132,22,132,30L132,94C132,102,128,106,120,106L98,106L68,76L68,30C68,22,72,18,80,18Z"[...])
            c.fill(front, with: .color(bg)); c.stroke(front, with: .color(hi), lineWidth: 2)
            c.draw(Text(verbatim: "؟").font(.postText(size: 34, weight: .bold)).foregroundStyle(hi), at: CGPoint(x: 102, y: 50))
            let fold = Glyph.path("M68,76C79.3,72.7,89,73.3,97,78C100.3,87.3,100.7,96.7,98,106Z"[...])
            c.fill(fold, with: .color(bg)); c.stroke(fold, with: .color(hi), style: StrokeStyle(lineWidth: 2, lineJoin: .round))
            line(c, "M80,82L90,82M86,90L92,90", hi.opacity(0.7), 2.6)
        }
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }
}

/// دائرةُ رقم المفهوم: رقمُه فوق وصحُّه تحت — ضغطُها يعلّمه «أكملته»، وحلقتُها مرحلتُه في الذاكرة
struct NumberDisc: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    let item: Concept
    let community: Community
    var size: CGFloat = 46
    /// على ورقٍ كريميّ
    var paper = false

    var body: some View {
        let done = PackProgress.shared.isDone(item.recordID)
        let stage = AcademiaModel.stage(model.study(community).record(item.recordID))
        let k = size / 46
        let dark = theme.isDark && !paper
        let ink: Color = done ? (dark ? Color(hex: 0x8fd0b0) : Color(hex: 0x2f7d5c)) : dark ? Color(hex: 0x93a5a9) : Color(hex: 0x6f7d83)
        ZStack {
            Circle().fill(done ? (dark ? Color(hex: 0x2c5a48) : Color(hex: 0xcfe6da)) : dark ? Color(hex: 0x2d3f41) : paper ? Color(hex: 0xd9d5ca) : Color(hex: 0xe3eaec))
                .frame(width: 37 * k, height: 37 * k)
            Circle().strokeBorder(done ? (dark ? Color(hex: 0x5fa986) : Color(hex: 0x64a58b)) : paper ? Color(hex: 0x525d62) : theme.stage(stage), lineWidth: 3 * k)
            VStack(spacing: 2.4 * k) {
                Text(verbatim: "\(item.number)").font(.digits(size: (item.number > 99 ? 12 : 15) * k))
                    .frame(height: 13 * k)
                Rectangle().frame(width: 15 * k, height: 1).opacity(0.45)
                CheckMark().stroke(style: StrokeStyle(lineWidth: (done ? 2.2 : 1.5) * k, lineCap: .round, lineJoin: .round)).frame(width: 12 * k, height: 11 * k).opacity(done ? 1 : 0.6)
            }
            .foregroundStyle(ink)
            .offset(y: -0.5 * k)
        }
        .frame(width: size, height: size)
        .environment(\.layoutDirection, .leftToRight)
        .contentShape(Circle())
        .onTapGesture { withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) { PackProgress.shared.toggleDone(item.recordID) } }
        .sensoryFeedback(.success, trigger: done) { _, n in n }
        .accessibilityElement().accessibilityAddTraits(.isButton)
        .accessibilityLabel(done ? L("مكتمل \(item.number)", "Done \(item.number)") : L("علّم \(item.number) مكتملًا", "Mark \(item.number) done"))
    }
}

// MARK: - الجدول

struct ConceptTable: View {
    @Environment(\.theme) private var theme
    let items: [Concept]
    let headers: [String]
    let state: MaydanState
    let community: Community
    let size: CGSize
    let foot: CGFloat
    var onOpen: (Concept) -> Void

    var body: some View {
        let side: CGFloat = size.width < 420 ? 8 : 14
        let inner = size.width - 2 * side
        let num: CGFloat = inner < 270 ? 38 : inner < 400 ? 44 : 52
        // عمودُ المفهوم ثلثُه أو أقلّ، والمعنى ما بقي
        let term = (inner - num) * (inner < 270 ? 0.44 : inner < 400 ? 0.38 : inner < 640 ? 0.34 : 0.295)
        ScrollViewReader { proxy in
            ScrollView(.vertical, showsIndicators: false) {
                LazyVStack(spacing: 0) {
                    header(num, term).padding(.bottom, 9)
                    ForEach(items) { it in
                        row(it, num, term).padding(.bottom, inner < 400 ? 10 : 14).id(it.id)
                    }
                }
                .padding(.horizontal, side)
                .padding(.top, 14).padding(.bottom, foot)
            }
            .onChange(of: state.pointed, initial: true) { _, p in
                guard let p else { return }
                withAnimation(Motion.settle) { proxy.scrollTo(p, anchor: .center) }
            }
        }
    }

    private var line: Color { theme.isDark ? Color.white.opacity(0.14) : Color(hex: 0x14233f).opacity(0.13) }

    private func header(_ num: CGFloat, _ term: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return HStack(spacing: 0) {
            Text(verbatim: "#").frame(width: num)
            line.frame(width: 1)
            Text(name(0)).lineLimit(1).padding(.horizontal, 10).frame(width: term, alignment: .leading)
            line.frame(width: 1)
            Text(name(1)).lineLimit(1).padding(.horizontal, 12).frame(maxWidth: .infinity, alignment: .leading)
        }
        .font(.postText(size: 12.5, weight: .bold)).foregroundStyle(theme.pack.count)
        .frame(height: 37)
        .background(shape.fill(theme.isDark ? Color.white.opacity(0.065) : Color.white.opacity(0.7)))
        .overlay(shape.strokeBorder(line, lineWidth: 1))
    }

    private func name(_ i: Int) -> String {
        if headers.indices.contains(i), !headers[i].isEmpty { return HTMLText.plain(headers[i]) ?? headers[i] }
        return L("اسم العمود \(i + 1)", "Column \(i + 1)")
    }

    private func row(_ it: Concept, _ num: CGFloat, _ term: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        let tight = num < 50, slim = num < 40
        return HStack(spacing: 0) {
            NumberDisc(item: it, community: community, size: slim ? 31 : tight ? 36 : 44).frame(width: num)
            if it.selfAnswering {
                // جوابُه في متنه: عمودٌ واحد بعرض الاثنين
                RichHTML(html: it.front, size: 13.5, weight: .semibold, maxImage: 260).padding(12).frame(maxWidth: .infinity, alignment: .leading)
            } else {
                RichHTML(html: it.front, size: slim ? 12 : tight ? 13 : 14, weight: .bold, maxImage: 160).padding(.horizontal, slim ? 6 : 10).padding(.vertical, 12).frame(width: term, alignment: .leading)
                RichHTML(html: it.back, size: slim ? 12.5 : tight ? 13 : 13.5, weight: .medium, maxImage: 260).padding(slim ? 8 : 12).frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .frame(minHeight: 64)
        .overlay(alignment: .leading) { line.frame(width: 1).padding(.leading, num) }
        .overlay(alignment: .leading) { if !it.selfAnswering { line.frame(width: 1).padding(.leading, num + term) } }
        .background { if state.pointed == it.id { shape.fill(PackArea.summary.rgb.color.opacity(0.14)) } }
        .overlay(shape.strokeBorder(state.pointed == it.id ? PackArea.summary.tone(theme.isDark) : line, lineWidth: state.pointed == it.id ? 1.6 : 1))
        .contentShape(shape)
        .onTapGesture { onOpen(it) }
    }
}
