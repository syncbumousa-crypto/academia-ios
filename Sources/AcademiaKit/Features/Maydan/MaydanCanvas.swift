import SwiftUI

/// ترتيبُ لوحة الملخّص كما يرتّبها الموقع: ما وضعه صاحبُها في موضعه، وما لم يوضع فأعمدةٌ تمتدّ يسارًا من أصل مجلده،
/// ولكلّ مجلدٍ داخليٍّ منطقتُه تحت بطائق أبيه لا تتراكب مع غيرها. والإحداثيّاتُ إحداثيّاتُ الموقع بعينها
struct BoardPlan {
    static let wide: CGFloat = 240, gapX: CGFloat = 50, gapY: CGFloat = 58, pad: CGFloat = 24, tab: CGFloat = 40
    private static let ring: CGFloat = 20, apart: CGFloat = 44

    /// موضعُ كلّ بطاقةٍ على اللوحة كلِّها
    private(set) var rects: [String: CGRect] = [:]
    /// مجلدُ كلّ بطاقة (‎""‎ للمفتوح نفسِه)
    private(set) var homes: [String: String] = [:]
    /// أصلُ كلّ مجلد: مواضعُ بطائقه نسبةً إليه
    private(set) var origins: [String: CGPoint] = ["": .zero]
    private(set) var zones: [String: CGRect] = [:]
    /// ما لا موضعَ محفوظًا له
    private(set) var loose: Set<String> = []
    private(set) var order: [String] = []
    private(set) var links: [PackNode.Link] = []
    private(set) var bounds: CGRect = .zero

    init(_ f: PackNode.Folder, height: (String) -> CGFloat) {
        var rel: [String: CGRect] = [:], offs: [String: CGPoint] = [:], frames: [String: CGRect] = [:]
        func cards(_ ns: [PackNode]) -> [(String, PackNode.Spot?)] {
            ns.compactMap { n in
                switch n {
                case .card(let c): return (c.id, c.pos)
                case .question(let q): return (q.id, nil)
                default: return nil
                }
            }
        }
        func own(_ ns: [PackNode], _ z: String) -> CGRect? {
            let xs = cards(ns)
            for x in xs { homes[x.0] = z; order.append(x.0) }
            var top: CGFloat = 0
            let placed = xs.filter { $0.1 != nil }, auto = xs.filter { $0.1 == nil }
            for x in placed { rel[x.0] = CGRect(x: CGFloat(x.1!.x), y: CGFloat(x.1!.y), width: Self.wide, height: height(x.0)) }
            if !auto.isEmpty {
                if let low = placed.compactMap({ rel[$0.0]?.maxY }).max() { top = low + Self.gapY * 2 }
                let cols = max(1, min(3, Int(Double(auto.count).squareRoot().rounded(.up))))
                var ys = [CGFloat](repeating: top, count: cols)
                for x in auto {
                    var k = 0
                    for i in 1..<max(1, cols) where ys[i] < ys[k] - 1 { k = i }
                    let h = height(x.0)
                    let left: CGFloat = CGFloat(k + 1) * Self.wide + CGFloat(k) * Self.gapX
                    rel[x.0] = CGRect(x: -left, y: ys[k], width: Self.wide, height: h)
                    ys[k] += h + Self.gapY
                    loose.insert(x.0)
                }
            }
            return xs.compactMap { rel[$0.0] }.reduce(nil) { a, b in a.map { $0.union(b) } ?? b }
        }
        func measure(_ ns: [PackNode], _ z: String) -> CGRect? {
            let mine = own(ns, z)
            var box = mine
            var done: [CGRect] = mine.map { [$0.insetBy(dx: -Self.ring, dy: -Self.ring)] } ?? []
            let x0 = mine?.maxX ?? 0
            var cx = x0, ty = (mine?.maxY ?? 0) + Self.apart, rowH: CGFloat = 0, inRow = 0
            for n in ns {
                guard case .folder(let g) = n else { continue }
                let cb = measure(g.children, g.id) ?? CGRect(x: -Self.wide, y: 0, width: Self.wide, height: 64)
                let fr = cb.insetBy(dx: -Self.ring, dy: -Self.ring)
                var o: CGPoint
                if let s = g.zone { o = CGPoint(x: s.x, y: s.y) } else {
                    if inRow == 3 { cx = x0; ty += rowH + Self.apart; rowH = 0; inRow = 0 }
                    o = CGPoint(x: cx - fr.maxX, y: ty - fr.minY)
                    cx = o.x + fr.minX - Self.apart
                    rowH = max(rowH, fr.height)
                    inRow += 1
                }
                var r = fr.offsetBy(dx: o.x, dy: o.y)
                // لا تراكب: يُدفع تحت ما اصطدم به
                var turns = 0
                while turns < 60, let q = done.first(where: { $0.minX < r.maxX && r.minX < $0.maxX && $0.minY < r.maxY && r.minY < $0.maxY }) {
                    let dy = q.maxY + Self.apart / 2 - r.minY
                    o.y += dy; r = r.offsetBy(dx: 0, dy: dy); turns += 1
                }
                done.append(r)
                offs[g.id] = o; frames[g.id] = fr
                box = box.map { $0.union(r) } ?? r
            }
            return box
        }
        _ = measure(f.children, "")
        func place(_ ns: [PackNode], _ z: String, _ o: CGPoint) {
            origins[z] = o
            for c in cards(ns) { if let r = rel[c.0] { rects[c.0] = r.offsetBy(dx: o.x, dy: o.y) } }
            for n in ns {
                guard case .folder(let g) = n, let s = offs[g.id], let fr = frames[g.id] else { continue }
                let p = CGPoint(x: o.x + s.x, y: o.y + s.y)
                zones[g.id] = fr.offsetBy(dx: p.x, dy: p.y)
                place(g.children, g.id, p)
            }
        }
        place(f.children, "", .zero)
        func wires(_ g: PackNode.Folder) { links += g.links.filter { rects[$0.from] != nil && rects[$0.to] != nil && $0.from != $0.to }; for n in g.children { if case .folder(let k) = n { wires(k) } } }
        wires(f)
        let all = rects.values.map { CGRect(x: $0.minX, y: $0.minY - Self.tab, width: $0.width, height: $0.height + Self.tab) }
        bounds = all.reduce(nil as CGRect?) { a, b in a.map { $0.union(b) } ?? b } ?? CGRect(x: -Self.wide, y: 0, width: Self.wide, height: 120)
    }

    /// اللوحةُ بحواشيها
    var extent: CGRect { bounds.insetBy(dx: -Self.pad, dy: -Self.pad) }

    /// أصغرُ منطقةٍ تحوي النقطة
    func zone(at p: CGPoint) -> String { zones.filter { $0.value.contains(p) }.min { $0.value.width * $0.value.height < $1.value.width * $1.value.height }?.key ?? "" }

    // MARK: الأسهم

    enum Side: CaseIterable { case top, right, bottom, left
        var dir: CGPoint { switch self { case .top: CGPoint(x: 0, y: -1); case .right: CGPoint(x: 1, y: 0); case .bottom: CGPoint(x: 0, y: 1); case .left: CGPoint(x: -1, y: 0) } }
        /// نقطةُ الوصل: على الحافّة وخارجَها قليلًا
        func port(_ r: CGRect) -> CGPoint { let a = anchor(r); return CGPoint(x: a.x + dir.x * 4, y: a.y + dir.y * 4) }
        func anchor(_ r: CGRect) -> CGPoint { switch self { case .top: CGPoint(x: r.midX, y: r.minY); case .right: CGPoint(x: r.maxX, y: r.midY); case .bottom: CGPoint(x: r.midX, y: r.maxY); case .left: CGPoint(x: r.minX, y: r.midY) } }
    }

    /// أقربُ حافّتين متقابلتين
    static func sides(_ a: CGRect, _ b: CGRect) -> (Side, Side) {
        let dx: CGFloat = b.midX - a.midX, dy: CGFloat = b.midY - a.midY
        let gx: CGFloat = max(b.minX - a.maxX, a.minX - b.maxX), gy: CGFloat = max(b.minY - a.maxY, a.minY - b.maxY)
        let across: Bool = gx >= gy || abs(dx) > abs(dy)
        if gx > 0, across { return dx > 0 ? (.right, .left) : (.left, .right) }
        return dy > 0 ? (.bottom, .top) : (.top, .bottom)
    }

    struct Wire { let a: CGPoint, c1: CGPoint, c2: CGPoint, b: CGPoint
        var path: Path { var p = Path(); p.move(to: a); p.addCurve(to: b, control1: c1, control2: c2); return p }
        var mid: CGPoint {
            let ex: CGFloat = a.x + b.x, ey: CGFloat = a.y + b.y
            let px: CGFloat = c1.x + c2.x, py: CGFloat = c1.y + c2.y
            return CGPoint(x: (ex + px * 3) / 8, y: (ey + py * 3) / 8)
        }
        func seen(_ e: BoardEye, _ box: CGSize) -> Wire { Wire(a: e.screen(a, box), c1: e.screen(c1, box), c2: e.screen(c2, box), b: e.screen(b, box)) }
        /// رأسُ السهم في منتهاه
        func tip(_ size: CGFloat) -> Path {
            let q = c2 == b ? a : c2
            let d = atan2(Double(b.y - q.y), Double(b.x - q.x))
            var p = Path()
            p.move(to: b)
            for s: Double in [-0.42, 0.42] {
                let dx: CGFloat = size * CGFloat(cos(d + s)), dy: CGFloat = size * CGFloat(sin(d + s))
                p.addLine(to: CGPoint(x: b.x - dx, y: b.y - dy))
            }
            p.closeSubpath()
            return p
        }
    }

    static func wire(_ a: CGRect, _ b: CGRect) -> Wire {
        let s = sides(a, b)
        return wire(s.0.anchor(a), s.1.anchor(b), s.0.dir, s.1.dir)
    }
    static func wire(_ a: CGPoint, _ b: CGPoint, _ da: CGPoint, _ db: CGPoint) -> Wire {
        let far: CGFloat = hypot(b.x - a.x, b.y - a.y)
        let k: CGFloat = max(14, min(140, far / 2.6))
        let c1 = CGPoint(x: a.x + da.x * k, y: a.y + da.y * k)
        let c2 = CGPoint(x: b.x + db.x * k, y: b.y + db.y * k)
        return Wire(a: a, c1: c1, c2: c2, b: b)
    }
}

/// نظرُ القارئ إلى لوحة مجلد: ما في وسطها وتكبيرُها، بإحداثيّات الموقع — فلا تقفز حين يكبر ما فيها
struct BoardEye: Equatable {
    var center: CGPoint
    var zoom: CGFloat

    static let steps: [CGFloat] = [0.1, 0.15, 0.2, 0.25, 0.33, 0.5, 0.67, 0.75, 1, 1.25, 1.5, 2, 2.5, 3, 4]
    /// الدرجةُ التالية أو السابقة، كأزرار الموقع
    func step(_ up: Bool) -> CGFloat { up ? Self.steps.first { $0 > zoom + 0.001 } ?? 4 : Self.steps.last { $0 < zoom - 0.001 } ?? 0.1 }

    func screen(_ p: CGPoint, _ box: CGSize) -> CGPoint {
        let x: CGFloat = (p.x - center.x) * zoom, y: CGFloat = (p.y - center.y) * zoom
        return CGPoint(x: x + box.width / 2, y: y + box.height / 2)
    }
    func screen(_ r: CGRect, _ box: CGSize) -> CGRect { CGRect(origin: screen(r.origin, box), size: CGSize(width: r.width * zoom, height: r.height * zoom)) }
    func world(_ p: CGPoint, _ box: CGSize) -> CGPoint {
        let x: CGFloat = p.x - box.width / 2, y: CGFloat = p.y - box.height / 2
        return CGPoint(x: x / zoom + center.x, y: y / zoom + center.y)
    }
    func sight(_ box: CGSize) -> CGRect {
        let w: CGFloat = box.width / zoom, h: CGFloat = box.height / zoom
        return CGRect(x: center.x - w / 2, y: center.y - h / 2, width: w, height: h)
    }
}

/// النظرةُ الأولى إلى اللوحة، والنظرةُ التي تسعها كلَّها
struct BoardFrame: Equatable { var start: BoardEye; var whole: BoardEye }

/// ما تفعله اليدُ على اللوحة الآن
private enum BoardAct: Equatable {
    case pan
    case move(String, CGSize)
    case wire(String, BoardPlan.Side, CGPoint, String?)
}

/// اللوحةُ المنقّطة تُبسط عليها بطائقُ المجلد وتُوصل بأسهم. في القراءة تُجرّ وتُكبَّر وتُفتح بطاقتُها؛
/// وفي التحرير تُحمل البطاقةُ إلى حيث تريد، ومن نقاط حافّتها يُجرّ سهمٌ إلى أختها. وتكبيرُها في التذييل كالموقع
struct ConceptBoard: View {
    @Environment(\.theme) private var theme
    @Environment(\.paneNotch) private var notch
    let folder: PackNode.Folder
    let state: MaydanState
    let community: Community
    let size: CGSize
    let foot: CGFloat
    var onOpen: (Concept) -> Void

    @State private var sizes: [String: CGFloat] = [:]
    @State private var act: BoardAct?
    /// النظرُ حين بدأت اليد
    @State private var from: BoardEye?
    @State private var pinch: BoardEye?
    /// أين الإصبعُ على الشاشة، وأين أمسكت من اللوحة
    @State private var finger: CGPoint = .zero
    @State private var grab: CGPoint = .zero
    @State private var glide: Task<Void, Never>?

    private var key: String { state.boardKey }

    var body: some View {
        let side: CGFloat = size.width < 420 ? 8 : 14
        let box = CGSize(width: max(80, size.width - 2 * side), height: max(80, size.height - 14 - side))
        // حوافُّها حوافُّ اللوح: تلتفّ حول شقّيه بالمسافة نفسِها
        let shape = PaneShape(vec: PaneVec(rect: CGRect(origin: .zero, size: box), left: notch.left, right: notch.right))
        let line = PaneShape(vec: PaneVec(rect: CGRect(origin: .zero, size: box).insetBy(dx: 0.5, dy: 0.5), left: notch.left, right: notch.right))
        let items = Dictionary(state.concepts.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let plan = BoardPlan(state.solo ? folder.alone : folder) { id in sizes[id] ?? items[id].map(BoardCard.guess) ?? 90 }
        let frame = framing(plan, box)
        let raw = state.eyes[key] ?? frame.start
        let eye = act == .pan || pinch != nil ? raw : clamp(raw, plan, box)
        BoardWorld(center: eye.center, zoom: eye.zoom, plan: plan, stubs: stubs(plan), items: items, state: state, community: community, box: box, act: act, sizes: $sizes, tap: tap)
            .frame(width: box.width, height: box.height)
            .background(shape.fill(theme.isDark ? Color.white.opacity(0.035) : Color.white.opacity(0.65)))
            .clipShape(shape)
            .overlay(line.stroke(theme.pack.line, lineWidth: 1).allowsHitTesting(false))
            .contentShape(shape)
            .onTapGesture(count: 2) { p in if let d = state.draft { add(d, at: eye.world(p, box), plan) } }
            .onTapGesture { state.focus = .summary; withAnimation(Motion.micro) { state.card = nil; state.wire = nil } }
            .highPriorityGesture(DragGesture(minimumDistance: 6)
                .onChanged { v in drag(v, plan, eye, box) }
                .onEnded { v in drop(v, plan, box) })
            .simultaneousGesture(MagnifyGesture()
                .onChanged { v in squeeze(v, eye, box) }
                .onEnded { _ in
                    pinch = nil
                    withAnimation(.smooth(duration: 0.25)) { state.eyes[key] = clamp(state.eyes[key] ?? frame.start, plan, box) }
                })
            .overlay(alignment: L10n.current == .ar ? .bottomLeading : .bottomTrailing) {
                if state.minimap {
                    BoardMap(plan: plan, eye: eye, box: box) { p in state.eyes[key] = clamp(BoardEye(center: p, zoom: eye.zoom), plan, box) }
                        .padding(12).padding(.bottom, (L10n.current == .ar ? notch.left : notch.right) > 0 ? PaneNotch.height : 0)
                        .transition(.opacity)
                }
            }
            .onChange(of: frame, initial: true) { _, f in if state.boardFrame != f { state.boardFrame = f } }
            // أُشير إليه من الكتاب أو من سؤال: يأتي إلى وسط النظر، ثمّ تنطفئ الإشارة
            .onChange(of: state.pointed, initial: true) { _, p in
                guard let p, let r = plan.rects[p] else { return }
                withAnimation(.smooth(duration: 0.35)) { state.eyes[key] = clamp(BoardEye(center: CGPoint(x: r.midX, y: r.midY), zoom: max(eye.zoom, 0.6)), plan, box) }
                Task { try? await Task.sleep(for: .seconds(2.6)); if state.pointed == p { withAnimation(.easeOut(duration: 0.4)) { state.pointed = nil } } }
            }
            .onDisappear { glide?.cancel(); state.boardFrame = nil }
            .offset(y: 14)
            .frame(width: size.width, height: size.height, alignment: .top)
            .environment(\.layoutDirection, .leftToRight)
    }

    // MARK: النظر

    /// كلُّ ما في اللوحة في النظر، من اليمين ومن الأعلى كما في الموقع — إلّا أن يصغر عن القراءة
    private func framing(_ p: BoardPlan, _ box: CGSize) -> BoardFrame {
        let e: CGRect = p.extent
        let low: CGFloat = notch.any ? PaneNotch.height : 0
        let across: CGFloat = box.width / e.width, down: CGFloat = (box.height - low) / e.height
        let all: CGFloat = min(1, min(across, down))
        let least: CGFloat = size.width < 420 ? 0.52 : 0.42
        let z: CGFloat = max(least, all), w: CGFloat = max(0.1, all)
        let hw: CGFloat = box.width / z / 2, hh: CGFloat = box.height / z / 2, sink: CGFloat = low / w / 2
        let start = BoardEye(center: CGPoint(x: e.maxX - hw, y: e.minY + hh), zoom: z)
        return BoardFrame(start: start, whole: BoardEye(center: CGPoint(x: e.midX, y: e.midY + sink), zoom: w))
    }

    /// لا تضيع اللوحةُ خارج النظر — وفي التحرير فسحةٌ حولها تُوضع فيها البطائق
    private func clamp(_ v: BoardEye, _ p: BoardPlan, _ box: CGSize) -> BoardEye {
        var e = p.extent
        let room: CGFloat = state.editing ? 320 : 0
        // وآخرُ البطائق يُجرّ حتى يعلو الشقّين
        if notch.any { e.size.height += PaneNotch.height / v.zoom }
        let hw: CGFloat = box.width / v.zoom / 2, hh: CGFloat = box.height / v.zoom / 2
        func hold(_ x: CGFloat, _ lo: CGFloat, _ hi: CGFloat, _ half: CGFloat) -> CGFloat {
            let near: CGFloat = lo + half, far: CGFloat = hi - half
            if far > near { return min(max(x, near - room), far + room) }
            // أصغرُ من النظر: حيث شاء القارئُ ما دام كلُّه ظاهرًا
            return min(max(x, far - room), near + room)
        }
        let x: CGFloat = hold(v.center.x, e.minX, e.maxX, hw), y: CGFloat = hold(v.center.y, e.minY, e.maxY, hh)
        return BoardEye(center: CGPoint(x: x, y: y), zoom: v.zoom)
    }

    private func squeeze(_ v: MagnifyGesture.Value, _ eye: BoardEye, _ box: CGSize) {
        if pinch == nil { glide?.cancel(); glide = nil; act = nil; from = nil; pinch = eye }
        guard let p = pinch else { return }
        // ما بين الإصبعين يبقى بينهما
        let z: CGFloat = min(4, max(0.1, p.zoom * v.magnification))
        let w: CGPoint = p.world(v.startLocation, box)
        let dx: CGFloat = v.startLocation.x - box.width / 2, dy: CGFloat = v.startLocation.y - box.height / 2
        state.eyes[key] = BoardEye(center: CGPoint(x: w.x - dx / z, y: w.y - dy / z), zoom: z)
    }

    /// أسهمٌ طرفُها الآخرُ في مجلدٍ فوق هذا
    private func stubs(_ p: BoardPlan) -> [BoardStub] {
        guard folder.id != MaydanState.rootFolder else { return [] }
        return (state.trail(folder.id, .summary) ?? []).flatMap { f -> [BoardStub] in
            guard case .folder(let g) = f else { return [] }
            return g.links.compactMap { l in
                let a = p.rects[l.from] != nil, b = p.rects[l.to] != nil
                return a == b ? nil : BoardStub(id: l.id, card: a ? l.from : l.to, out: a, up: g.id)
            }
        }
    }

    // MARK: اليد

    private func tap(_ it: Concept) {
        state.focus = .summary
        guard let d = state.draft else { onOpen(it); return }
        // نقرةٌ تحدّد، وثانيةٌ تفتحها للكتابة
        if state.card == it.id { d.edit(it.id, .summary) } else { withAnimation(Motion.micro) { state.card = it.id; state.wire = nil } }
    }

    private func drag(_ v: DragGesture.Value, _ p: BoardPlan, _ eye: BoardEye, _ box: CGSize) {
        guard pinch == nil else { return }
        if act == nil {
            act = .pan
            from = eye
            state.focus = .summary
            if state.editing {
                let q = eye.world(v.startLocation, box)
                grab = q
                if let id = state.card, let r = p.rects[id], let s = BoardPlan.Side.allCases.first(where: { s in let a = s.port(r); return hypot(a.x - q.x, a.y - q.y) < 24 / eye.zoom }) { act = .wire(id, s, q, nil) }
                else if let id = p.order.last(where: { p.rects[$0]?.insetBy(dx: -2, dy: -2).contains(q) == true }) { act = .move(id, .zero); state.card = id; state.wire = nil }
            }
            state.eyes[key] = eye
        }
        finger = v.location
        if act == .pan {
            guard let f = from else { return }
            state.eyes[key] = BoardEye(center: CGPoint(x: f.center.x - v.translation.width / f.zoom, y: f.center.y - v.translation.height / f.zoom), zoom: f.zoom)
        } else {
            follow(p, box)
            if glide == nil { glide = Task { await slide(p, box) } }
        }
    }

    /// المحمولُ حيث الإصبع
    private func follow(_ p: BoardPlan, _ box: CGSize) {
        guard let eye = state.eyes[key] else { return }
        let q = eye.world(finger, box)
        switch act {
        case .move(let id, let was)?:
            // على شبكة ثمانيةٍ كالموقع
            func snap(_ x: CGFloat) -> CGFloat { (x / 8).rounded() * 8 }
            let d = CGSize(width: snap(q.x - grab.x), height: snap(q.y - grab.y))
            if d != was { act = .move(id, d) }
        case .wire(let id, let s, _, _)?:
            act = .wire(id, s, q, p.order.last { $0 != id && p.rects[$0]?.insetBy(dx: -8, dy: -8).contains(q) == true })
        default: break
        }
    }

    /// قربَ الطرف تنزلق اللوحةُ تحت الإصبع
    private func slide(_ p: BoardPlan, _ box: CGSize) async {
        while !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(16))
            if Task.isCancelled { return }
            guard let a = act, a != .pan, let e = state.eyes[key] else { return }
            let edge: CGFloat = 34
            func push(_ x: CGFloat, _ len: CGFloat) -> CGFloat {
                if x < edge { let near: CGFloat = max(0, x) - edge; return near / edge }
                if x > len - edge { let over: CGFloat = min(len, x) - len + edge; return over / edge }
                return 0
            }
            let v = CGSize(width: push(finger.x, box.width), height: push(finger.y, box.height))
            if v == .zero { continue }
            let dx: CGFloat = v.width * 9 / e.zoom, dy: CGFloat = v.height * 9 / e.zoom
            state.eyes[key] = BoardEye(center: CGPoint(x: e.center.x + dx, y: e.center.y + dy), zoom: e.zoom)
            follow(p, box)
        }
    }

    private func drop(_ v: DragGesture.Value, _ p: BoardPlan, _ box: CGSize) {
        glide?.cancel(); glide = nil
        let was = act
        defer { from = nil }
        switch was {
        case .move(let id, let d)?:
            act = nil
            if d != .zero, let draft = state.draft, let r = p.rects[id]?.offsetBy(dx: d.width, dy: d.height) { draft.place(p, moved: id, to: r) }
        case .wire(let id, let s, let q, let t)?:
            act = nil
            guard let draft = state.draft, let r = p.rects[id] else { return }
            if let t { draft.connect(id, t); return }
            // إفلاتُ السهم في الفراغ يولّد بطاقةً موصولةً هناك، والسحبُ القصير يُلغى
            let a = s.anchor(r), w = BoardPlan.wide
            guard hypot(q.x - a.x, q.y - a.y) > 60 else { return }
            let x = s == .right ? q.x : s == .left ? q.x - w : q.x - w / 2, y = s == .top ? q.y - 70 : s == .bottom ? q.y : q.y - 30
            draft.addCard(p, at: CGPoint(x: x, y: y), from: id)
        case .pan?:
            guard let f = from, let e = state.eyes[key] else { act = nil; return }
            let t = v.predictedEndTranslation
            let end = BoardEye(center: CGPoint(x: f.center.x - t.width / f.zoom, y: f.center.y - t.height / f.zoom), zoom: e.zoom)
            withAnimation(.smooth(duration: 0.35)) { act = nil; state.eyes[key] = clamp(end, p, box) }
        case nil: break
        }
    }

    private func add(_ d: MaydanDraft, at q: CGPoint, _ p: BoardPlan) { d.addCard(p, at: CGPoint(x: q.x - BoardPlan.wide / 2, y: q.y - 20), from: nil) }
}

private struct BoardStub: Identifiable, Equatable { let id: String; let card: String; let out: Bool; let up: String }

/// العالمُ من نقطةٍ وبتكبير — يُستكمل بين نظرتين معًا، فلا تسبق الأسهمُ بطائقَها
private struct BoardWorld: View {
    @Environment(\.theme) private var theme
    var center: CGPoint
    var zoom: CGFloat
    let plan: BoardPlan
    let stubs: [BoardStub]
    let items: [String: Concept]
    let state: MaydanState
    let community: Community
    let box: CGSize
    let act: BoardAct?
    @Binding var sizes: [String: CGFloat]
    var tap: (Concept) -> Void

    private var eye: BoardEye { BoardEye(center: center, zoom: zoom) }

    var body: some View {
        let e = eye
        // ما خرج عن النظر لا يُرسم: لوحةُ أربعمئة مفهومٍ تُجرّ بخفّة
        let sight = e.sight(box).insetBy(dx: -260, dy: -260)
        let near = plan.order.filter { sight.intersects(shown($0)) }
        let zero = plan.bounds.origin, at = e.screen(zero, box)
        ZStack(alignment: .topLeading) {
            dots(e)
            wires(e)
            ZStack(alignment: .topLeading) {
                ForEach(near, id: \.self) { id in if let it = items[id] { card(it, zero) } }
                if state.editing {
                    ForEach(plan.links) { l in label(l, zero) }.zIndex(3)
                    if let id = state.card, plan.rects[id] != nil, act == nil { ports(shown(id), zero).zIndex(4) }
                }
            }
            .frame(width: plan.bounds.width, height: plan.bounds.height, alignment: .topLeading)
            .scaleEffect(zoom, anchor: .topLeading)
            .offset(x: at.x, y: at.y)
            .frame(width: box.width, height: box.height, alignment: .topLeading)
            if !stubs.isEmpty { ForEach(stubs) { s in stub(s, e) } }
        }
        .frame(width: box.width, height: box.height, alignment: .topLeading)
    }

    private func shown(_ id: String) -> CGRect {
        let r = plan.rects[id] ?? .zero
        if case .move(let m, let d)? = act, m == id { return r.offsetBy(dx: d.width, dy: d.height) }
        return r
    }

    private func card(_ it: Concept, _ zero: CGPoint) -> some View {
        let id = it.id, r = shown(id)
        let lifted: Bool = { if case .move(let m, _)? = act { return m == id }; return false }()
        let aimed: Bool = { if case .wire(_, _, _, let t?)? = act { return t == id }; return false }()
        return BoardCard(item: it, community: community, state: state, chosen: state.card == id || aimed || state.pointed == id, lifted: lifted)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { h in if abs((sizes[id] ?? 0) - h) > 0.5 { sizes[id] = h } }
            .onTapGesture { tap(it) }
            .offset(x: r.minX - zero.x, y: r.minY - zero.y)
            .zIndex(lifted ? 2 : state.card == id ? 1 : 0)
    }

    private func dots(_ e: BoardEye) -> some View {
        let c = theme.isDark ? Color.white.opacity(0.16) : Color(hex: 0x14233f).opacity(0.14)
        var step = 20 * e.zoom
        while step < 14 { step *= 2 }
        let o = e.screen(CGPoint.zero, box)
        let dx = o.x.truncatingRemainder(dividingBy: step), dy = o.y.truncatingRemainder(dividingBy: step)
        let r = max(0.8, min(1.8, 0.6 + 0.5 * e.zoom))
        return Canvas { ctx, sz in
            var p = Path()
            var y = dy - step
            while y < sz.height + step {
                var x = dx - step
                while x < sz.width + step { p.addEllipse(in: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)); x += step }
                y += step
            }
            ctx.fill(p, with: .color(c))
        }
        .allowsHitTesting(false)
    }

    private var tone: Color { theme.isDark ? Color(hex: 0x9fb4b9) : Color(hex: 0x6b8087) }

    /// الخطُّ بثخنٍ واحدٍ مهما كان التكبير
    private func wires(_ e: BoardEye) -> some View {
        let quiet = !state.editing, z: CGFloat = e.zoom
        let tip: CGFloat = 11 * max(0.65, min(1.15, z))
        return Canvas { ctx, _ in
            for l in plan.links {
                let w = BoardPlan.wire(shown(l.from), shown(l.to)).seen(e, box)
                let on = state.wire == l.id
                let c = on ? theme.pack.gold : tone
                ctx.stroke(w.path, with: .color(c), style: StrokeStyle(lineWidth: on ? 2.4 : 1.8, lineCap: .round))
                ctx.fill(w.tip(tip), with: .color(c))
                if quiet, !l.label.isEmpty {
                    let t = ctx.resolve(Text(verbatim: l.label).font(.postText(size: 12 * z, weight: .semibold)).foregroundStyle(theme.pack.name))
                    let m: CGSize = t.measure(in: CGSize(width: 180 * z, height: 60 * z)), mid: CGPoint = w.mid
                    let wide: CGFloat = m.width + 16 * z, tall: CGFloat = m.height + 8 * z
                    let r = CGRect(x: mid.x - wide / 2, y: mid.y - tall / 2, width: wide, height: tall)
                    let plate = Path(roundedRect: r, cornerRadius: tall / 2)
                    ctx.fill(plate, with: .color(theme.pack.pane))
                    ctx.stroke(plate, with: .color(theme.pack.line), lineWidth: 1)
                    ctx.draw(t, at: CGPoint(x: r.midX, y: r.midY))
                }
            }
            for s in stubs {
                let r: CGRect = e.screen(shown(s.card), box)
                let h: CGFloat = 54 * z, x: CGFloat = r.midX + 34 * z
                let top = CGPoint(x: x, y: r.minY - h), low = CGPoint(x: x, y: r.minY)
                let w = BoardPlan.Wire(a: s.out ? low : top, c1: s.out ? low : top, c2: s.out ? low : top, b: s.out ? top : low)
                ctx.stroke(w.path, with: .color(tone), style: StrokeStyle(lineWidth: 1.8, lineCap: .round, dash: [4, 4]))
                ctx.fill(w.tip(tip), with: .color(tone))
            }
            if case .wire(let id, let s, let q, let t)? = act {
                let a = shown(id)
                let w = (t.map { BoardPlan.wire(a, shown($0)) } ?? BoardPlan.wire(s.anchor(a), q, s.dir, .zero)).seen(e, box)
                ctx.stroke(w.path, with: .color(theme.pack.gold), style: StrokeStyle(lineWidth: 2.4, lineCap: .round))
                ctx.fill(w.tip(tip), with: .color(theme.pack.gold))
            }
        }
        .allowsHitTesting(false)
    }

    /// السهمُ القصيرُ يفتح المجلدَ الذي فيه طرفاه
    private func stub(_ s: BoardStub, _ e: BoardEye) -> some View {
        let r = e.screen(shown(s.card), box)
        return Button { withAnimation(Motion.morph) { state.focus = .summary; state.folder = s.up; state.solo = false } } label: { Color.clear.frame(width: 40, height: max(36, 54 * e.zoom)).contentShape(Rectangle()) }
            .buttonStyle(.plain)
            .position(x: r.midX + 34 * e.zoom, y: r.minY - 27 * e.zoom)
            .accessibilityLabel(L("موصولةٌ بما في المجلد الأعلى", "Linked outside this folder"))
    }

    /// ما كُتب على السهم — وفي التحرير يُلمس ليُحدَّد السهم، ولو كان بلا كلام
    private func label(_ l: PackNode.Link, _ zero: CGPoint) -> some View {
        let m = BoardPlan.wire(shown(l.from), shown(l.to)).mid
        let on = state.wire == l.id
        return Button { withAnimation(Motion.micro) { state.wire = on ? nil : l.id; state.card = nil }; state.focus = .summary } label: {
            Group {
                if l.label.isEmpty { Circle().fill(on ? theme.pack.gold : theme.pack.pane).frame(width: 12, height: 12).overlay(Circle().strokeBorder(on ? theme.pack.gold : tone, lineWidth: 2)) }
                else {
                    Text(l.label).font(.postText(size: 12, weight: .semibold)).foregroundStyle(theme.pack.name).lineLimit(2).hug(170).padding(.horizontal, 9).padding(.vertical, 4)
                        .background(Capsule().fill(theme.pack.pane)).overlay(Capsule().strokeBorder(on ? theme.pack.gold : theme.pack.line, lineWidth: on ? 2 : 1))
                }
            }
            .frame(minWidth: 40, minHeight: 40).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .position(x: m.x - zero.x, y: m.y - zero.y)
        .accessibilityLabel(l.label.isEmpty ? L("سهم", "Arrow") : l.label)
    }

    private func ports(_ r: CGRect, _ zero: CGPoint) -> some View {
        let d = min(26, max(13, 14 / zoom))
        return ForEach(BoardPlan.Side.allCases, id: \.self) { s in
            let a = s.port(r)
            Circle().fill(theme.isDark ? Color(hex: 0x3a4246) : .white).frame(width: d, height: d).overlay(Circle().strokeBorder(theme.pack.gold, lineWidth: d * 0.19))
                .position(x: a.x - zero.x, y: a.y - zero.y)
        }
        .allowsHitTesting(false)
    }
}

extension BoardWorld: Animatable {
    var animatableData: AnimatablePair<CGFloat, AnimatablePair<CGFloat, CGFloat>> {
        get { AnimatablePair(zoom, AnimatablePair(center.x, center.y)) }
        set { zoom = newValue.first; center = CGPoint(x: newValue.second.first, y: newValue.second.second) }
    }
}

/// الخريطةُ المصغّرة: البطائقُ كلُّها وإطارُ النظر، ولمسُها ينقل النظر
private struct BoardMap: View {
    @Environment(\.theme) private var theme
    let plan: BoardPlan
    let eye: BoardEye
    let box: CGSize
    var go: (CGPoint) -> Void
    var body: some View {
        let e = plan.extent
        let k = min(150 / e.width, 110 / e.height)
        let sz = CGSize(width: max(40, e.width * k), height: max(30, e.height * k))
        let dark = theme.isDark
        Canvas { ctx, _ in
            func at(_ r: CGRect) -> CGRect { CGRect(x: (r.minX - e.minX) * k, y: (r.minY - e.minY) * k, width: r.width * k, height: r.height * k) }
            var p = Path()
            for r in plan.rects.values { p.addRoundedRect(in: at(r), cornerSize: CGSize(width: 1.5, height: 1.5)) }
            ctx.fill(p, with: .color(dark ? Color.white.opacity(0.34) : Color(hex: 0x14233f).opacity(0.3)))
            let s = at(eye.sight(box)).intersection(CGRect(origin: .zero, size: sz))
            ctx.stroke(Path(roundedRect: s.insetBy(dx: 1, dy: 1), cornerRadius: 3), with: .color(theme.pack.gold), lineWidth: 1.6)
        }
        .frame(width: sz.width, height: sz.height)
        .padding(6)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(dark ? Color(hex: 0x3a4246) : .white).shadow(color: .black.opacity(0.2), radius: 7, y: 3))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(theme.pack.line, lineWidth: 1))
        .contentShape(Rectangle())
        .highPriorityGesture(DragGesture(minimumDistance: 0).onChanged { v in go(CGPoint(x: (v.location.x - 6) / k + e.minX, y: (v.location.y - 6) / k + e.minY)) })
        .accessibilityHidden(true)
    }
}

/// كبسولةُ التكبير في التذييل: ملاءمة · تصغير · النسبة · تكبير · المزيد
struct BoardZoom: View {
    @Environment(\.theme) private var theme
    let state: MaydanState
    var body: some View {
        if let f = state.boardFrame {
            let e = state.eyes[state.boardKey] ?? f.start
            HStack(spacing: 0) {
                ToolButton(glyph: "fit", title: L("ملاءمة الشاشة", "Fit to screen")) { set(f.whole) }
                ToolButton(glyph: "zout", title: L("تصغير", "Zoom out")) { set(BoardEye(center: e.center, zoom: e.step(false))) }
                Button { set(BoardEye(center: e.center, zoom: 1)) } label: {
                    Text(verbatim: "\(Int((e.zoom * 100).rounded()))%").font(.postText(size: 13, weight: .bold)).monospacedDigit().foregroundStyle(theme.pack.name).frame(width: 48, height: 36).contentShape(Rectangle())
                }
                .buttonStyle(PressScale())
                ToolButton(glyph: "zin", title: L("تكبير", "Zoom in")) { set(BoardEye(center: e.center, zoom: e.step(true))) }
                Menu {
                    Toggle(L("الخريطة المصغّرة", "Minimap"), isOn: Binding(get: { state.minimap }, set: { on in withAnimation(Motion.micro) { state.minimap = on } }))
                    Divider()
                    Button(L("ملاءمة الشاشة", "Fit to screen")) { set(f.whole) }
                    ForEach([0.5, 1.0, 2.0], id: \.self) { z in Button { set(BoardEye(center: e.center, zoom: CGFloat(z))) } label: { Text(verbatim: "\(Int(z * 100))%") } }
                } label: {
                    Image(systemName: "chevron.down").font(.system(size: 10, weight: .bold)).foregroundStyle(theme.pack.name).frame(width: 30, height: 36).contentShape(Rectangle())
                }
                .accessibilityLabel(L("المزيد", "More"))
            }
            .padding(2).toolCapsule()
        }
    }
    private func set(_ e: BoardEye) { state.focus = .summary; withAnimation(.smooth(duration: 0.22)) { state.eyes[state.boardKey] = e } }
}

/// بطاقةُ اللوحة: لسانٌ برقمها، فالمفهوم، فخطّ، فالمعنى
private struct BoardCard: View {
    @Environment(\.theme) private var theme
    let item: Concept
    let community: Community
    let state: MaydanState
    var chosen = false
    var lifted = false

    /// قامتُها قبل أن تُرسم: من طول كلامها
    @MainActor static func guess(_ it: Concept) -> CGFloat {
        func lines(_ html: String, _ size: CGFloat, _ per: Double) -> CGFloat {
            let t: String = HTMLText.plain(html) ?? ""
            var n: Double = 0
            for l in t.split(separator: "\n", omittingEmptySubsequences: false) {
                let full: Double = Double(l.count) / per
                n += max(1, full.rounded(.up))
            }
            let rows = CGFloat(max(1, n))
            return rows * size * 1.62
        }
        var h: CGFloat = 20 + lines(it.front, 14, 30)
        if it.front.contains("<img") { h += 150 }
        if it.selfAnswering || it.back.isEmpty { return h }
        h += 21 + lines(it.back, 13, 33)
        if it.back.contains("<img") { h += 150 }
        return h
    }

    var body: some View {
        let dark = theme.isDark
        let shape = PaperShape(tab: 0.7, radius: 12, unit: 1.19)
        VStack(alignment: .leading, spacing: 0) {
            RichHTML(html: item.front.isEmpty ? "…" : item.front, size: 14, weight: .bold, ink: item.optional ? theme.pack.soft : nil, maxImage: 180).padding(.horizontal, 13).padding(.vertical, 10)
            if !item.selfAnswering, !item.back.isEmpty {
                Rectangle().fill(theme.pack.line).frame(height: 1)
                RichHTML(html: item.back, size: 13, weight: .medium, ink: item.optional ? theme.pack.soft : nil, maxImage: 200).padding(.horizontal, 13).padding(.vertical, 10)
            }
        }
        .frame(width: BoardPlan.wide, alignment: .leading)
        .environment(\.layoutDirection, L10n.current.direction)
        .background {
            shape.fill(dark ? Color(hex: 0x3a4448) : .white)
                .overlay(shape.stroke(chosen ? theme.pack.gold : dark ? Color.white.opacity(0.12) : Color(hex: 0x14233f).opacity(0.12), lineWidth: chosen ? 2 : 1))
                .shadow(color: .black.opacity(dark ? 0.25 : 0.08), radius: lifted ? 14 : 6, y: lifted ? 10 : 4)
        }
        .overlay(alignment: .topLeading) {
            NumberDisc(item: item, community: community, size: 30, state: state).offset(x: BoardPlan.wide * 0.7 - 15, y: -36)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .contain)
    }
}

// MARK: - التحرير

extension MaydanDraft {
    private var boardHolder: String? { state.folder == MaydanState.rootFolder ? nil : state.folder }

    /// تُثبَّت مواضعُ ما رُتّب آليًّا كما تُرى، وتوضع البطاقةُ حيث أُفلتت — وفي منطقة مجلدٍ آخر تنتقل إليه وتصعد أسهمُها إلى المفتوح
    func place(_ p: BoardPlan, moved id: String, to r: CGRect) {
        let home = p.homes[id] ?? "", next = p.zone(at: CGPoint(x: r.midX, y: r.midY))
        var ns = nodes(.summary)
        var c = cards
        let o = p.origins[next] ?? .zero
        let spot: JSONValue = .object(["x": .number(Double(r.minX - o.x).rounded()), "y": .number(Double(r.minY - o.y).rounded())])
        ns = settle(p, ns, except: id)
        ns = NodeTree.update(id, ns) { $0["pos"] = spot }
        if next != home {
            var taken: [JSONValue] = []
            ns = NodeTree.insert(NodeTree.removed([id], ns, &taken), taken, into: next.isEmpty ? boardHolder : next)
            var up: [JSONValue] = []
            let holder = boardHolder
            ns = NodeTree.map(ns) { n in
                guard n["id"]?.string != holder, let ls = n["links"]?.array else { return }
                let mine = ls.filter { $0["a"]?.string == id || $0["b"]?.string == id }
                guard !mine.isEmpty else { return }
                up += mine
                n["links"] = .array(ls.filter { l in !mine.contains(l) })
            }
            if !up.isEmpty {
                if let holder { ns = NodeTree.update(holder, ns) { $0["links"] = .array(($0["links"]?.array ?? []) + up) } }
                else { c["links"] = .array((c["links"]?.array ?? []) + up) }
            }
        }
        c["deck"] = .array(ns)
        commit(c, films, key: "")
    }

    private func settle(_ p: BoardPlan, _ ns: [JSONValue], except id: String?) -> [JSONValue] {
        guard !p.loose.isEmpty else { return ns }
        return NodeTree.map(ns) { o in
            guard let k = o["id"]?.string, k != id, p.loose.contains(k), let r = p.rects[k] else { return }
            let g = p.origins[p.homes[k] ?? ""] ?? .zero
            o["pos"] = .object(["x": .number(Double(r.minX - g.x).rounded()), "y": .number(Double(r.minY - g.y).rounded())])
        }
    }

    private func setLinks(_ f: ([JSONValue]) -> [JSONValue], _ ns: [JSONValue]) {
        var c = cards
        if let h = boardHolder { c["deck"] = .array(NodeTree.update(h, ns) { o in let ls = f(o["links"]?.array ?? []); o["links"] = ls.isEmpty ? nil : .array(ls) }) }
        else { c["deck"] = .array(ns); let ls = f(c["links"]?.array ?? []); c["links"] = ls.isEmpty ? nil : .array(ls) }
        commit(c, films, key: "")
    }

    func connect(_ a: String, _ b: String) {
        func has(_ f: PackNode.Folder) -> Bool {
            f.links.contains { $0.from == a && $0.to == b } || f.children.contains { if case .folder(let g) = $0 { return has(g) }; return false }
        }
        guard a != b, let f = state.openFolder, !has(f) else { return }
        let id = NodeTree.newID()
        setLinks({ $0 + [.object(["id": .string(id), "a": .string(a), "b": .string(b)])] }, nodes(.summary))
        state.wire = id; state.card = nil
    }

    /// ‎`text`‎ ‎nil‎ يحذف السهم
    func setWire(_ id: String, _ text: String?) {
        var c = cards
        func fix(_ ls: [JSONValue]) -> [JSONValue] {
            ls.compactMap { l in
                guard l["id"]?.string == id, var o = l.object else { return l }
                guard let text else { return nil }
                o["label"] = text.isEmpty ? nil : .string(text)
                return .object(o)
            }
        }
        if let ls = c["links"]?.array { let x = fix(ls); c["links"] = x.isEmpty ? nil : .array(x) }
        c["deck"] = .array(NodeTree.map(nodes(.summary)) { o in if let ls = o["links"]?.array { let x = fix(ls); o["links"] = x.isEmpty ? nil : .array(x) } })
        commit(c, films, key: text == nil ? "" : "wire·" + id)
        if text == nil { state.wire = nil }
    }

    /// بطاقةٌ جديدةٌ في موضعٍ من اللوحة، وقد تولد موصولةً بأخرى — وتُفتح نافذتُها للكتابة
    func addCard(_ p: BoardPlan, at q: CGPoint, from: String?) {
        let id = NodeTree.newID()
        let z = from == nil ? p.zone(at: CGPoint(x: q.x + BoardPlan.wide / 2, y: q.y + 20)) : ""
        let o = p.origins[z] ?? .zero
        func snap(_ v: CGFloat) -> Double { Double((v / 8).rounded() * 8) }
        let n: JSONValue = .object(["id": .string(id), "t": .string("c"), "f": .string(""), "b": .string(""), "pos": .object(["x": .number(snap(q.x - o.x)), "y": .number(snap(q.y - o.y))])])
        let ns = NodeTree.insert([n], settle(p, nodes(.summary), except: nil), at: .end(z.isEmpty ? boardHolder : z))
        if let from { setLinks({ $0 + [.object(["id": .string(NodeTree.newID()), "a": .string(from), "b": .string(id)])] }, ns) } else { put(.summary, ns) }
        state.card = id; state.wire = nil
        editor = CardEdit(id: id, area: .summary, kind: .sides, folder: z.isEmpty ? boardHolder : z, exists: true)
    }

    /// أُغلقت نافذتُها ولم يُكتب فيها شيء
    func sweep(_ id: String) {
        guard let n = node(id, .summary) else { return }
        if CardSheet.blank(n["f"]?.string ?? ""), CardSheet.blank(n["b"]?.string ?? "") { removeCard(id) }
    }

    func removeCard(_ id: String) {
        var taken: [JSONValue] = []
        var c = cards
        func loose(_ ls: [JSONValue]) -> [JSONValue] { ls.filter { $0["a"]?.string != id && $0["b"]?.string != id } }
        let left = NodeTree.remove([id], nodes(.summary), taken: &taken)
        c["deck"] = .array(NodeTree.map(left) { o in if let ls = o["links"]?.array { let x = loose(ls); o["links"] = x.isEmpty ? nil : .array(x) } })
        if let ls = c["links"]?.array { let x = loose(ls); c["links"] = x.isEmpty ? nil : .array(x) }
        commit(c, films, key: "")
        if state.card == id { state.card = nil }
        if state.row == id { state.row = nil }
    }
}

private extension NodeTree {
    static func removed(_ ids: Set<String>, _ ns: [JSONValue], _ taken: inout [JSONValue]) -> [JSONValue] { remove(ids, ns, taken: &taken) }
    static func insert(_ ns: [JSONValue], _ xs: [JSONValue], into f: String?) -> [JSONValue] { insert(xs, ns, at: .end(f)) }
}
