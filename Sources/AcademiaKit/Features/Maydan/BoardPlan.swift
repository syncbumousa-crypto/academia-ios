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

extension NodeTree {
    static func removed(_ ids: Set<String>, _ ns: [JSONValue], _ taken: inout [JSONValue]) -> [JSONValue] { remove(ids, ns, taken: &taken) }
    static func insert(_ ns: [JSONValue], _ xs: [JSONValue], into f: String?) -> [JSONValue] { insert(xs, ns, at: .end(f)) }
}
