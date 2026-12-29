import SwiftUI

/// شجرةُ الرحلة (البنكُ والشروح): دائرةٌ بعددها، فخطٌّ، فمربّعُ التحديد، فالمثلّث، فالمجلد باسمه وأعداده الصغيرة.
/// والأبعادُ أبعادُ الموقع من حافّة البداية؛ واللوحُ الضيّق (الآيفون) يقرّب المستويات ولا يغيّر الترتيب
struct TreeMetrics: Equatable {
    var width: CGFloat
    var touch: Bool

    private var narrow: Bool { width < 430 }
    private var step: CGFloat { narrow ? 24 : 55 }

    func ring(_ d: Int) -> CGFloat {
        if narrow { return 30 + step * CGFloat(d) }
        return d == 0 ? 39 : 100 + step * CGFloat(d - 1)
    }
    func grip(_ d: Int) -> CGFloat { (narrow ? 59 : 73.5) + step * CGFloat(d) }
    func tri(_ d: Int) -> CGFloat { (narrow ? 79 : 94) + step * CGFloat(d) }
    /// حافّةُ أيقونة المجلد
    func label(_ d: Int) -> CGFloat { (narrow ? 91 : 108) + step * CGFloat(d) }
    /// قطرُ الكرة يصغر مع العمق
    func ball(_ d: Int) -> CGFloat { [22, 18.9, 15.9, 12.8][min(d, 3)] }

    var row: CGFloat { touch ? 42 : 40 }
    var firstChild: CGFloat { touch ? 32 : 26 }
    var leaf: CGFloat { touch ? 34 : 30 }
    var nameSize: CGFloat { touch ? 13.5 : 12.5 }
}

struct TreeRow: Identifiable, Equatable {
    let node: PackNode
    let depth: Int
    /// دائرةٌ للمستوى الأوّل ولكلّ مستوًى فيه مجلد
    let ringed: Bool
    /// ما يصعد إلى الأخ السابق وما ينزل إلى التالي
    let up: Bool
    let down: Bool
    /// أعمدةُ الآباء التي يمرّ خطُّها بهذا الصفّ
    let rails: [Int]
    var top: CGFloat = 20
    var bottom: CGFloat = 20
    var id: String { node.id }
    static func == (a: Self, b: Self) -> Bool {
        a.id == b.id && a.depth == b.depth && a.up == b.up && a.down == b.down && a.rails == b.rails && a.top == b.top && a.bottom == b.bottom && a.ringed == b.ringed
    }

    /// ‎tip‎: ورقةٌ مقفلةٌ يُرى تحتها بكم تُفتح
    static let tipHeight: CGFloat = 32
    static func build(_ nodes: [PackNode], metrics m: TreeMetrics, tip: String? = nil, folded: (String) -> Bool) -> [TreeRow] {
        var out: [TreeRow] = []
        func walk(_ ns: [PackNode], _ depth: Int, _ rails: [Int]) {
            let ringed = depth == 0 || ns.contains(where: \.isFolder)
            for (i, n) in ns.enumerated() {
                let last = i == ns.count - 1
                out.append(TreeRow(node: n, depth: depth, ringed: ringed, up: ringed && i > 0, down: ringed && !last, rails: rails))
                if n.isFolder, !folded(n.id), !n.children.isEmpty {
                    walk(n.children, depth + 1, ringed && !last ? rails + [depth] : rails)
                }
            }
        }
        walk(nodes, 0, [])
        for i in out.indices.dropFirst() {
            let a = out[i - 1], b = out[i]
            let gap: CGFloat
            if b.depth > a.depth { gap = b.node.isFolder ? m.firstChild : m.leaf }
            else if !a.node.isFolder && !b.node.isFolder && a.depth == b.depth && !b.ringed { gap = m.leaf }
            else if !a.node.isFolder && b.depth < a.depth { gap = m.row + 4 }
            else { gap = m.row }
            out[i - 1].bottom = gap / 2
            out[i].top = gap / 2
        }
        if let i = out.firstIndex(where: { $0.id == tip }) { out[i].bottom += tipHeight }
        return out
    }
}

struct PackTree: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    let area: PackArea
    let nodes: [PackNode]
    let state: MaydanState
    let community: Community
    let size: CGSize
    let touch: Bool
    /// حيّزٌ في القاع يخلو للشقوق
    var foot: CGFloat = 14
    var head: CGFloat = 14
    var onLeaf: (PackNode) -> Void

    var body: some View {
        let m = TreeMetrics(width: size.width, touch: touch)
        let study = model.study(community)
        let stats = state.stats(area, study: study)
        let rows = TreeRow.build(nodes, metrics: m, tip: state.tip) { state.isFolded(area, $0) }
        ScrollView(.vertical, showsIndicators: false) {
            LazyVStack(spacing: 0) {
                ForEach(rows) { r in
                    TreeRowView(area: area, row: r, m: m, state: state, study: study, stats: stats, timed: state.timed.contains(area)) { onLeaf(r.node) }
                        .transition(.opacity)
                }
            }
            .padding(.top, head).padding(.bottom, foot)
        }
        .scrollBounceBehavior(.basedOnSize)
    }
}

struct TreeRowView: View {
    @Environment(\.theme) private var theme
    let area: PackArea
    let row: TreeRow
    let m: TreeMetrics
    let state: MaydanState
    let study: StudyStore
    let stats: AreaStats
    let timed: Bool
    var onLeaf: () -> Void
    @State private var fan = false

    private var rtl: Bool { L10n.current == .ar }
    private func x(_ s: CGFloat) -> CGFloat { rtl ? m.width - s : s }
    /// المدفوع: حالُه، وهل أُقفل كلُّه
    private var spot: PackLock.Spot? { state.entry.pack.lock?.spots[row.id] }
    private var shut: Bool { spot?.isShut == true }

    var body: some View {
        let d = row.depth
        let tipped = state.tip == row.id
        let h = row.top + row.bottom - (tipped ? TreeRow.tipHeight : 0)
        let folder = row.node.isFolder
        let ink = theme.pack
        // الورقةُ تحت مجلدها: محاذيةٌ لأيقونته — وبجانب المجلدات في خانتها مثلَها
        let start = folder || row.ringed ? m.label(d) : m.label(d - 1) + 6
        let grip = folder || row.ringed ? m.grip(d) : m.tri(d - 1)
        ZStack(alignment: .topLeading) {
            if area == .videos ? state.entry.pack.videoJourney : state.entry.pack.journey {
                TreeRails(row: row, m: m, rtl: rtl).stroke(ink.rail, style: StrokeStyle(lineWidth: 2))
            }
            if row.ringed {
                ball.frame(width: 34, height: 34).contentShape(Circle())
                    .onTapGesture { fan = true }
                    .popover(isPresented: $fan) { StageFan(stat: stat, timed: timed, title: row.node.title).presentationCompactAdaptation(.popover) }
                    .offset(x: x(m.ring(d)) - 17, y: row.top - 17)
            }
            GripBox(state: state.pickState(row.node), leaf: !folder, tick: !shut)
                .opacity(shut ? 0.38 : 1)
                .frame(width: 32, height: min(h, 40)).contentShape(Rectangle())
                .allowsHitTesting(!shut)
                .onTapGesture { state.togglePick(row.node); state.focus = area }
                .offset(x: x(grip) - 16, y: row.top - min(h, 40) / 2)
                .accessibilityElement().accessibilityAddTraits(.isButton)
                .accessibilityLabel(L("تحديد \(row.node.title)", "Select \(row.node.title)"))
            if folder {
                TreeTriangle(open: !state.isFolded(area, row.id), rtl: rtl).fill(ink.tri.opacity(shut ? 0.4 : 1))
                    .frame(width: 18, height: 18)
                    .offset(x: x(m.tri(d)) - 9, y: row.top - 9)
                    .allowsHitTesting(false)
            }
            Group { if folder { folderLabel } else { leafLabel } }
                .frame(width: max(40, m.width - start - 12), alignment: .leading)
                .environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight)
                .offset(x: rtl ? 12 : start, y: row.top - 14)
                .allowsHitTesting(false)
            if tipped, let p = spot?.price {
                LockOffer(price: p, state: state)
                    .environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight)
                    .frame(width: max(40, m.width - start - 12), alignment: rtl ? .trailing : .leading)
                    .offset(x: rtl ? 12 : start, y: h - 1)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .frame(width: m.width, height: h + (tipped ? TreeRow.tipHeight : 0), alignment: .topLeading)
        .background(alignment: .topLeading) {
            // كلُّ الصفّ بعد المربّع يُلمس
            Color.clear.contentShape(Rectangle())
                .frame(width: max(40, m.width - grip - 14), height: h)
                .offset(x: rtl ? 0 : grip + 14)
                .onTapGesture {
                    if folder { withAnimation(.smooth(duration: 0.3)) { state.toggleFold(area, row.id) } }
                    else if shut { withAnimation(.smooth(duration: 0.25)) { state.tip = tipped ? nil : row.id } }
                    else { onLeaf() }
                }
                .accessibilityElement().accessibilityAddTraits(.isButton)
                .accessibilityLabel(shut && !folder ? L("مقفل، يفتح بالشراء", "Locked, unlocks with purchase") : row.node.title)
        }
        .environment(\.layoutDirection, .leftToRight)
    }

    private var stat: FolderStat {
        if case .folder(let f) = row.node { return stats.of(f.id) }
        return PackCounter.build([row.node], area: area, study: study).root
    }

    private var ball: some View {
        StageBall(stat: stat, timed: timed, size: m.ball(row.depth), ring: area != .videos)
    }

    // MARK: المجلد

    private var folderLabel: some View {
        let picked = state.pickState(row.node) == true
        return ViewThatFits(in: .horizontal) {
            folderLine(counts: 2, full: true)
            folderLine(counts: 1, full: true)
            folderLine(counts: 2, full: false)
            folderLine(counts: 1, full: false)
            folderLine(counts: 0, full: false)
        }
        .frame(height: 28)
        .background {
            if picked { RoundedRectangle(cornerRadius: 8, style: .continuous).fill(theme.isDark ? Color.white.opacity(0.1) : Color(hex: 0x14233f).opacity(0.07)).padding(.leading, -5) }
        }
    }

    private func folderLine(counts: Int, full: Bool) -> some View {
        HStack(spacing: 0) {
            HStack(spacing: 5) {
                FolderMark(color: Theme.folder(row.node), size: 16)
                Text(row.node.title.trimmingCharacters(in: .whitespaces)).font(.display(size: m.nameSize, weight: .bold)).foregroundStyle(theme.pack.name)
                    .lineLimit(1)
                    .frame(minWidth: full ? nil : 60, idealWidth: full ? nil : (counts > 0 ? 88 : 60), alignment: .leading)
                if counts > 0 { smallCounts(all: counts > 1).padding(.leading, 5).padding(.trailing, 4).fixedSize() }
            }
            .opacity(shut ? 0.4 : 1)
            .frame(height: 24)
            .overlay(alignment: .bottom) { Rectangle().fill(theme.pack.line).frame(height: 1) }
            LockPills(spot: spot).padding(.leading, 6)
        }
    }

    @ViewBuilder private func smallCounts(all: Bool) -> some View {
        let s = stat
        HStack(spacing: 8.5) {
            if all { count("fold", "\(s.folders)", zero: s.folders == 0) }
            if area == .videos {
                if all { count("video", "\(s.leaves)", zero: s.leaves == 0) }
                count("clock", s.seconds > 0 ? Clock.text(s.seconds) : "0:00", zero: s.seconds <= 0)
            } else {
                count("cards", "\(s.leaves)", zero: s.leaves == 0)
            }
        }
    }

    private func count(_ g: String, _ t: String, zero: Bool) -> some View {
        HStack(spacing: 2) {
            GlyphIcon(g, size: 11).scaleEffect(x: g == "fold" && L10n.current == .ar ? -1 : 1)
            Text(verbatim: t).font(.postText(size: 11, weight: .bold)).monospacedDigit()
        }
        .foregroundStyle(theme.pack.count.opacity(zero ? 0.38 : 1))
    }

    // MARK: السؤالُ والبطاقةُ والشرح

    private var leafLabel: some View {
        let picked = state.pickState(row.node) == true
        let gold = theme.pack.gold
        return HStack(spacing: 5) {
            GlyphIcon(leafGlyph, size: 15).foregroundStyle(shut ? theme.pack.count.opacity(0.6) : gold)
            if shut && area == .bank {
                // سؤالُ البنك المقفل شبح: شريطٌ مموَّهٌ مكانَ عنوانه
                Capsule().fill(Color(hex: 0x8a96a0).opacity(0.3)).frame(height: 9).frame(minWidth: 24, idealWidth: ghost, maxWidth: ghost).blur(radius: 1.5)
            } else {
                Text(row.node.title).font(.postText(size: m.touch ? 13 : 12, weight: .bold)).foregroundStyle(shut ? theme.pack.count.opacity(0.6) : gold)
                    .lineLimit(1).truncationMode(.tail)
                    .frame(maxWidth: m.width > 700 ? 420 : nil, alignment: .leading)
                    .layoutPriority(-1)
            }
            if shut {
                if case .video(let v) = row.node, let s = v.duration { Text(verbatim: Clock.text(s)).font(.postText(size: 11, weight: .semibold)).monospacedDigit().foregroundStyle(theme.pack.count.opacity(0.4)).padding(.leading, 5) }
            } else if case .video(let v) = row.node {
                if let s = v.duration { Text(verbatim: Clock.text(s)).font(.postText(size: 11, weight: .semibold)).monospacedDigit().foregroundStyle(theme.pack.count).padding(.leading, 5) }
                WatchBox(value: PackProgress.shared.watched(v.id)).padding(.leading, 4)
            } else {
                MyAnswers(record: study.record(recordID)).padding(.leading, 6)
            }
            LockPills(spot: spot).padding(.leading, 4)
        }
        .padding(.trailing, 6)
        .frame(height: 28)
        .background {
            if picked { RoundedRectangle(cornerRadius: 8, style: .continuous).fill(theme.isDark ? Color.white.opacity(0.1) : Color(hex: 0x14233f).opacity(0.07)).padding(.leading, -5) }
        }
    }

    /// عرضُ الشبح من معرّفه، فلا تتساوى الأشباح
    private var ghost: CGFloat {
        var h: UInt32 = 0
        for u in row.id.utf16 { h = h &* 33 &+ UInt32(u) }
        return 70 + CGFloat(h % 90)
    }

    private var recordID: String {
        switch row.node {
        case .card(let c): return c.recordID
        case .question(let q): return q.recordID
        default: return row.id
        }
    }

    private var leafGlyph: String {
        switch row.node {
        case .video: return "video"
        case .question(let q): return q.type == .cloze ? "k-cloze" : q.type == .io ? "k-io" : "k-q"
        case .card(let c): return c.type == .cloze ? "k-cloze" : c.type == .io ? "k-io" : "k-c"
        case .folder: return "folder"
        }
    }
}

/// خطوطُ الشجرة: عمودٌ بين دوائر الإخوة، وشَرطةٌ من الدائرة إلى مربّعها
struct TreeRails: Shape {
    let row: TreeRow
    let m: TreeMetrics
    let rtl: Bool
    func path(in r: CGRect) -> Path {
        func x(_ s: CGFloat) -> CGFloat { rtl ? m.width - s : s }
        var p = Path()
        let h = row.top + row.bottom
        for d in row.rails {
            p.move(to: CGPoint(x: x(m.ring(d)), y: 0)); p.addLine(to: CGPoint(x: x(m.ring(d)), y: h))
        }
        guard row.ringed else { return p }
        let c = x(m.ring(row.depth))
        let out = m.ball(row.depth) / 22 * 15.1 + (row.depth == 0 ? 0 : 3)
        if row.up { p.move(to: CGPoint(x: c, y: 0)); p.addLine(to: CGPoint(x: c, y: max(0, row.top - out))) }
        if row.down { p.move(to: CGPoint(x: c, y: min(h, row.top + out))); p.addLine(to: CGPoint(x: c, y: h)) }
        let from = m.ring(row.depth) + m.ball(row.depth) / 22 * 15.1, to = m.grip(row.depth) - 10
        if to > from + 1 { p.move(to: CGPoint(x: x(from), y: row.top)); p.addLine(to: CGPoint(x: x(to), y: row.top)) }
        return p
    }
}

/// مثلّثُ الطيّ: إلى النهاية وهو مطويّ، وإلى أسفل وهو مبسوط
struct TreeTriangle: Shape {
    var turn: Double
    let rtl: Bool
    init(open: Bool, rtl: Bool) { turn = open ? 1 : 0; self.rtl = rtl }
    var animatableData: Double { get { turn } set { turn = newValue } }
    func path(in r: CGRect) -> Path {
        // مثلّثٌ يشير يسارًا، بزوايا مدوّرة
        let k: CGFloat = min(r.width, r.height) / 18
        let q: [(Double, Double, Double)] = [(-5.1, 0, 1.6), (4.6, -7.2, 1.6), (4.6, 7.2, 1.6)]
        var p = Path()
        let n = q.count
        func pt(_ i: Int) -> CGPoint { CGPoint(x: q[i].0, y: q[i].1) }
        p.move(to: CGPoint(x: 4.6, y: 0))
        for i in [2, 0, 1] { p.addArc(tangent1End: pt(i), tangent2End: pt((i + 1) % n), radius: q[i].2) }
        p.closeSubpath()
        let a: Double = -turn * Double.pi / 2
        let side: CGFloat = rtl ? 1 : -1
        let spin = CGAffineTransform(rotationAngle: CGFloat(a)), flip = CGAffineTransform(scaleX: side, y: 1)
        let size = CGAffineTransform(scaleX: k, y: k), move = CGAffineTransform(translationX: r.midX, y: r.midY)
        return p.applying(spin.concatenating(flip).concatenating(size).concatenating(move))
    }
}

/// مربّعُ التحديد: فارغٌ بصحٍّ باهت، وممتلئٌ إن حُدِّد — والمجلدُ أهدأُ لونًا من أوراقه، وبعضُه نصفُ امتلاء
struct GripBox: View {
    @Environment(\.theme) private var theme
    let state: Bool?
    let leaf: Bool
    var tick = true
    var body: some View {
        let dark = theme.isDark
        let line = dark ? Color.white.opacity(0.24) : Color(hex: 0x14233f).opacity(0.22)
        let on = dark ? Color(hex: leaf ? 0x5fa9b5 : 0x3f7f8a) : Color(hex: leaf ? 0x2c7f8c : 0x5b9aa4)
        ZStack {
            RoundedRectangle(cornerRadius: 4.6, style: .continuous)
                .fill(state == true ? on : state == nil ? on.opacity(0.35) : .clear)
            RoundedRectangle(cornerRadius: 4.6, style: .continuous)
                .strokeBorder(state == true ? .clear : state == nil ? on : line, lineWidth: 1.5)
            if tick {
                CheckMark().stroke(state == true ? (dark ? Color(hex: 0x16262a) : .white) : state == nil ? on : line,
                                   style: StrokeStyle(lineWidth: 1.7, lineCap: .round, lineJoin: .round))
            }
        }
        .frame(width: 15, height: 15)
        .environment(\.layoutDirection, .leftToRight)
    }
}

struct CheckMark: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX + r.width * 0.27, y: r.minY + r.height * 0.52))
        p.addLine(to: CGPoint(x: r.minX + r.width * 0.44, y: r.minY + r.height * 0.68))
        p.addLine(to: CGPoint(x: r.minX + r.width * 0.74, y: r.minY + r.height * 0.35))
        return p
    }
}

/// مجلدُ الموقع: ظهرٌ نصفُ شفّاف وصدرٌ بلونه، ولسانُه في جهة البداية
struct FolderMark: View {
    @Environment(\.theme) private var theme
    let color: Color
    var size: CGFloat = 16
    var body: some View {
        GlyphIcon("folder", size: size)
            .foregroundStyle(color)
            .brightness(theme.isDark ? 0.05 : 0)
            .scaleEffect(x: L10n.current == .ar ? -1 : 1)
    }
}

/// أجوبتُك أنت: مربّعٌ فارغٌ حتى تجيب، ثمّ أخضرُ بصوابك وأحمرُ بخطئك
private struct MyAnswers: View {
    @Environment(\.theme) private var theme
    let record: SRSRecord
    var body: some View {
        HStack(spacing: 7) {
            if record.ok == 0 && record.no == 0 {
                RoundedRectangle(cornerRadius: 2.5).strokeBorder(theme.pack.soft.opacity(0.45), lineWidth: 1).frame(width: 9, height: 9)
            } else {
                if record.ok > 0 { one(record.ok, Color(hex: 0x4e9d57)) }
                if record.no > 0 { one(record.no, Color(hex: 0xc0455f)) }
            }
        }
        .fixedSize()
    }
    private func one(_ n: Int, _ c: Color) -> some View {
        HStack(spacing: 3) {
            RoundedRectangle(cornerRadius: 2.5).fill(c).frame(width: 9, height: 9)
            Text(verbatim: "\(n)").font(.postText(size: 9.5, weight: .bold)).foregroundStyle(theme.pack.count)
        }
    }
}

/// مربّعُ المشاهدة: يمتلئ ذهبًا بقدر ما شوهد
struct WatchBox: View {
    @Environment(\.theme) private var theme
    let value: Double
    var size: CGFloat = 9
    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.28).strokeBorder(value > 0 ? theme.pack.gold : theme.pack.soft.opacity(0.45), lineWidth: 1)
            .background(alignment: .bottom) { Rectangle().fill(theme.pack.gold).frame(height: size * CGFloat(min(1, value))) }
            .clipShape(RoundedRectangle(cornerRadius: size * 0.28))
            .frame(width: size, height: size)
    }
}

/// ما في الدائرة مفصّلًا: كلُّ مرحلةٍ بلونها وعددها
struct StageFan: View {
    @Environment(\.theme) private var theme
    let stat: FolderStat
    let timed: Bool
    let title: String
    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 12) {
                StageBall(stat: stat, timed: timed, size: 34).padding(8)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.display(size: 14, weight: .bold)).foregroundStyle(theme.ink).lineLimit(2)
                    Text(L("أكملت \(Int((stat.fraction * 100).rounded()))%", "\(Int((stat.fraction * 100).rounded()))% done")).font(.postText(size: 12, weight: .medium)).foregroundStyle(theme.inkSoft)
                }
            }
            ForEach(0..<8, id: \.self) { i in
                if stat.stages[i] > 0 {
                    HStack(spacing: 8) {
                        Circle().fill(theme.stage(PackCounter.stage(i))).frame(width: 10, height: 10)
                        Text(PackCounter.stage(i).label.now).font(.postText(size: 13, weight: .medium)).foregroundStyle(theme.ink)
                        Spacer(minLength: 18)
                        Text(verbatim: timed ? Clock.text(stat.stageSeconds[i]) : "\(stat.stages[i])").font(.postText(size: 13, weight: .bold)).monospacedDigit().foregroundStyle(theme.inkSoft)
                    }
                }
            }
        }
        .padding(16)
        .frame(minWidth: 210)
        .environment(\.layoutDirection, L10n.current.direction)
        .background(theme.surface)
    }
}
