import SwiftUI

/// ما يُفعل بصفوف جدول الملخّص — بقواعد الموقع نفسِها: الصفوفُ بترتيبها الظاهر (ما في المجلد ثمّ مجلداتُه)،
/// واللصقاتُ تبقى في مواضعها إذا تحرّكت الصفوف
enum RowTool: String { case up, dn, swap, num, jup, jdn, sup, sdn, nr, y, g, b, del }

extension NodeTree {
    /// يمرّ على العقد كلِّها مرّةً واحدة
    static func map(_ ns: [JSONValue], _ f: (inout Node) -> Void) -> [JSONValue] {
        ns.map { n in
            guard var o = n.object else { return n }
            f(&o)
            if let ch = o["ch"]?.array, !ch.isEmpty { o["ch"] = .array(map(ch, f)) }
            return .object(o)
        }
    }
}

extension MaydanDraft {
    /// المجلدُ المفتوح — ‎nil‎ للجذر، حيث الصفاتُ على المساهمة نفسِها
    private var holder: String? { state.folder == MaydanState.rootFolder ? nil : state.folder }

    private func setHolder(key: String = "", _ f: (inout [String: JSONValue]) -> Void) {
        if let h = holder { put(.summary, NodeTree.update(h, nodes(.summary), f), key: key) }
        else { var c = cards; f(&c); commit(c, films, key: key) }
    }

    private var line: [Concept] { state.concepts }
    private func at(_ id: String) -> Int? { line.firstIndex { $0.id == id } }

    // MARK: الكتابة

    func write(_ id: String, _ field: String, _ text: String) {
        let base = written
        put(.summary, NodeTree.update(id, nodes(.summary)) { n in
            guard n[field]?.string ?? "" != text else { return }
            n[field] = .string(text)
            LingoSwap.touched(&n, field, n["ln"]?.string ?? base)
        }, key: "cell·\(id)·\(field)")
    }

    func writeHead(_ row: String, _ i: Int, _ text: String) {
        let blank: [JSONValue] = [.string("#"), .string(TableDefault.name(1)), .string(TableDefault.name(2)), .string("")]
        let k = String(row.dropFirst(2))
        setHolder(key: "head·\(row)·\(i)") { o in
            if k == "main" {
                var c = o["kth"]?.array ?? blank
                while c.count <= i { c.append(.string("")) }
                c[i] = .string(text)
                o["kth"] = .array(c)
            } else {
                o["kx"] = .array((o["kx"]?.array ?? []).map { x in
                    guard var h = x.object, h["id"]?.string == k else { return x }
                    var c = h["c"]?.array ?? blank
                    while c.count <= i { c.append(.string("")) }
                    c[i] = .string(text)
                    h["c"] = .array(c)
                    return .object(h)
                })
            }
        }
    }

    /// الخانةُ التي تلي هذه ممّا يُكتب في مكانه (والمنسَّقُ يُكتب في نافذته)
    func cell(after key: String) -> String? {
        let all = state.concepts.filter { !$0.selfAnswering }.flatMap { c in [("\(c.id)|f", c.front), ("\(c.id)|b", c.back)] }
        guard let i = all.firstIndex(where: { $0.0 == key }) else { return nil }
        return all[(i + 1)...].first { !HTMLText.isRich($0.1) }?.0
    }

    func nextCell(after key: String) {
        guard let k = cell(after: key) else { state.cell = nil; return }
        state.row = String(k.dropLast(2))
        state.cell = k
    }

    // MARK: الإضافة

    /// مفهومٌ جديد: ملتصقًا بعد الصفّ المحدَّد، وإلّا آخرَ المجلد المفتوح — والمؤشّرُ في مصطلحه
    func addConcept() {
        if state.folder == nil {
            guard let f = state.summaryFolders.first else { addFolder(.summary); return }
            state.folder = f.id
        }
        let id = NodeTree.newID()
        var o: [String: JSONValue] = ["id": .string(id), "t": .string("c"), "f": .string(""), "b": .string("")]
        if state.summaryView != .table { state.choose(.summary, "table") }
        if let r = state.row, at(r) != nil {
            o["ja"] = .bool(true)
            // ما كان ملتصقًا بالصفّ من تحته يبقى ملتصقًا بالجديد
            put(.summary, NodeTree.insert([.object(o)], nodes(.summary), at: .after(r)))
        } else {
            put(.summary, NodeTree.insert([.object(o)], nodes(.summary), at: .end(holder)))
        }
        state.focus = .summary
        state.cell = "\(id)|f"
        state.row = id
    }

    /// صفُّ ترويسةٍ بعد الصفّ المحدَّد، وإلّا آخرَ الجدول
    func addHead() {
        guard state.folder != nil else { return }
        if state.summaryView != .table { state.choose(.summary, "table") }
        let xs = line
        let a = state.row.flatMap(at)
        let spot = a.flatMap { $0 + 1 < xs.count ? xs[$0 + 1].id : nil } ?? "$end"
        let id = NodeTree.newID()
        setHolder { o in
            let c: [JSONValue] = [.string("#"), .string(TableDefault.name(1)), .string(TableDefault.name(2)), .string("")]
            o["kx"] = .array((o["kx"]?.array ?? []) + [.object(["id": .string(id), "at": .string(spot), "c": .array(c)])])
        }
        state.row = "h:" + id
        state.cell = nil
    }

    // MARK: أدواتُ الصفّ

    /// ما يصلح للصفّ المحدَّد الآن
    func allowed() -> Set<RowTool> {
        let rows = state.tableRows
        guard let r = state.row, let i = rows.firstIndex(where: { $0.id == r }) else { return [] }
        let xs = line
        if rows[i].isHead {
            var out: Set<RowTool> = []
            let p = headIndex(r)
            if p > 0 { out.insert(.up) }
            if p < xs.count { out.insert(.dn) }
            if r != "h:main" { out.insert(.del) }
            return out
        }
        guard let a = at(r) else { return [] }
        var out: Set<RowTool> = [.nr, .y, .g, .b, .del]
        if a > 0 { out.insert(.up) }
        if a < xs.count - 1 { out.insert(.dn) }
        if xs.count > 1 { out.formUnion([.swap, .num]) }
        // لا يلتصق صفٌّ بما فوقه وبينهما ترويسة
        let above = i > 0 && !rows[i - 1].isHead, below = i + 1 < rows.count && !rows[i + 1].isHead
        if above { out.insert(rows[i].up ? .sup : .jup) }
        if below { out.insert(rows[i + 1].up ? .sdn : .jdn) }
        return out
    }

    /// كم مفهومًا قبل الترويسة
    private func headIndex(_ row: String) -> Int {
        var n = 0
        for r in state.tableRows { if r.id == row { return n }; if !r.isHead { n += 1 } }
        return n
    }

    /// ‎`to`‎: رقمُ الصفّ الآخر (من صفر) لـ«تبديل» و«نقل إلى رقم»
    func row(_ t: RowTool, to: Int? = nil) {
        guard let r = state.row else { return }
        state.cell = nil
        let xs = line
        if r.hasPrefix("h:") { headDo(t, r, xs); return }
        guard let a = at(r) else { return }
        let ns = nodes(.summary)
        func set(_ id: String, _ k: String, _ v: JSONValue?) { put(.summary, NodeTree.update(id, ns) { $0[k] = v }) }
        switch t {
        case .up: if a > 0 { reorder(xs) { swap(xs[a].id, xs[a - 1].id, $0) } }
        case .dn: if a + 1 < xs.count { reorder(xs) { swap(xs[a].id, xs[a + 1].id, $0) } }
        case .swap: if let m = to, m != a, xs.indices.contains(m) { reorder(xs) { swap(xs[a].id, xs[m].id, $0) } }
        case .num:
            if let m = to, m != a, xs.indices.contains(m) {
                reorder(xs) { ns in
                    var taken: [JSONValue] = []
                    let left = NodeTree.remove([xs[a].id], ns, taken: &taken)
                    return NodeTree.insert(taken, left, at: a < m ? .after(xs[m].id) : .before(xs[m].id))
                }
            }
        case .jup: set(r, "ja", .bool(true))
        case .jdn: if a + 1 < xs.count { set(xs[a + 1].id, "ja", .bool(true)) }
        case .sup: set(r, "ja", nil)
        case .sdn: if a + 1 < xs.count { set(xs[a + 1].id, "ja", nil) }
        case .nr: set(r, "nr", xs[a].optional ? nil : .bool(true))
        case .y, .g, .b: set(r, "clr", xs[a].tint == t.rawValue ? nil : .string(t.rawValue))
        case .del:
            var taken: [JSONValue] = []
            var left = NodeTree.remove([r], ns, taken: &taken)
            // الملتصقُ بما فوقه وتحته: يبقى ما بعده ملتصقًا بما قبله
            if a + 1 < xs.count, xs[a + 1].joined, !xs[a].joined { left = NodeTree.update(xs[a + 1].id, left) { $0["ja"] = nil } }
            put(.summary, left)
            state.row = nil
        }
    }

    private func headDo(_ t: RowTool, _ r: String, _ xs: [Concept]) {
        let p = headIndex(r), k = String(r.dropFirst(2))
        func place(_ at: String) {
            setHolder { o in
                if k == "main" { o["kthAt"] = at.isEmpty || at == xs.first?.id ? nil : .string(at) }
                else {
                    o["kx"] = .array((o["kx"]?.array ?? []).map { x in
                        guard var h = x.object, h["id"]?.string == k else { return x }
                        h["at"] = .string(at)
                        return .object(h)
                    })
                }
            }
        }
        switch t {
        case .up: if p > 0 { place(xs[p - 1].id) }
        case .dn: if p < xs.count { place(p + 1 < xs.count ? xs[p + 1].id : "$end") }
        case .del:
            guard k != "main" else { return }
            setHolder { o in
                let left = (o["kx"]?.array ?? []).filter { $0["id"]?.string != k }
                o["kx"] = left.isEmpty ? nil : .array(left)
            }
            state.row = nil
        default: break
        }
    }

    /// اللصقاتُ بمواضعها لا بصفوفها: تُحفظ قبل التحريك وتُعاد على الترتيب الجديد
    private func reorder(_ xs: [Concept], _ f: ([JSONValue]) -> [JSONValue]) {
        let joined = Set(xs.enumerated().compactMap { $1.joined && $0 > 0 ? $0 : nil })
        var ns = f(nodes(.summary))
        let ids = Set(xs.map(\.id))
        var order: [String] = []
        // الترتيبُ الظاهر بعد التحريك: ما في المجلد ثمّ مجلداتُه
        func walk(_ ns: [JSONValue]) {
            for n in ns where n["t"]?.string != "f" { if let id = n["id"]?.string, ids.contains(id) { order.append(id) } }
            for n in ns where n["t"]?.string == "f" { walk(n["ch"]?.array ?? []) }
        }
        walk(holder.map { NodeTree.find($0, ns)?["ch"]?.array ?? [] } ?? ns)
        let stuck = Set(order.enumerated().compactMap { joined.contains($0) ? $1 : nil })
        ns = NodeTree.map(ns) { o in
            guard let id = o["id"]?.string, ids.contains(id) else { return }
            o["brk"] = nil
            o["ja"] = stuck.contains(id) ? .bool(true) : nil
        }
        withAnimation(Motion.morph) { put(.summary, ns) }
    }

    private func swap(_ a: String, _ b: String, _ ns: [JSONValue]) -> [JSONValue] {
        guard let x = NodeTree.find(a, ns), let y = NodeTree.find(b, ns) else { return ns }
        func walk(_ ns: [JSONValue]) -> [JSONValue] {
            ns.map { n in
                let id = n["id"]?.string
                if id == a { return y }
                if id == b { return x }
                guard var o = n.object, let ch = o["ch"]?.array, !ch.isEmpty else { return n }
                o["ch"] = .array(walk(ch))
                return .object(o)
            }
        }
        return walk(ns)
    }

    // MARK: الزمن

    var rowSeconds: Int { Int(line.first { $0.id == state.row }?.seconds ?? 0) }
    func addSeconds(_ d: Int) {
        guard let r = state.row, at(r) != nil else { return }
        let v = max(0, min(5999, rowSeconds + d))
        put(.summary, NodeTree.update(r, nodes(.summary)) { $0["tm"] = v == 0 ? nil : .number(Double(v)) }, key: "tm·" + r)
    }
}

/// أسماءُ الأعمدة ما لم يُسمِّها صاحبُها
enum TableDefault { static func name(_ i: Int) -> String { L("اسم العمود \(i)", "COLUMN \(i)") } }
