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
    /// صفُّه في الجدول: ملتصقٌ بما فوقه، ولونُه، و«غير مطلوب»، وزمنُه
    var joined = false
    var tint: String?
    var optional = false
    var seconds: Double?

    init?(_ n: PackNode, number: Int) {
        self.number = number
        switch n {
        case .card(let c):
            id = c.id; recordID = c.recordID; front = c.front; back = c.back; kind = c.type; pos = c.pos; key = c.key
            joined = c.joined; tint = c.tint; self.optional = c.optional; seconds = c.seconds
        case .question(let q):
            id = q.id; recordID = q.recordID; front = q.stem
            let why: String = q.explanation ?? ""
            if let i = q.correct, q.options.indices.contains(i) {
                let tail: String = q.explanation == nil ? "" : "<br>" + why
                back = "<b>" + q.options[i] + "</b>" + tail
            } else { back = why }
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
        let deck = deck
        let folders = deck.filter(\.isFolder)
        let loose = deck.filter { !$0.isFolder }
        guard !loose.isEmpty else { return folders }
        var root = entry.pack.root
        root.name = L("الجذر", "Root"); root.children = loose
        return [.folder(root)] + folders
    }

    func find(_ id: String) -> PackNode.Folder? {
        func walk(_ ns: [PackNode]) -> PackNode.Folder? {
            for n in ns { if case .folder(let f) = n { if f.id == id { return f }; if let hit = walk(f.children) { return hit } } }
            return nil
        }
        return walk(summaryFolders)
    }

    var openFolder: PackNode.Folder? {
        guard let f = folder.flatMap(find) else { return nil }
        guard let l = entry.pack.lock else { return f }
        // المفاهيمُ المقفلة لا تدخل العرضَ جدولًا كان أو أوراقًا أو لوحة
        func readable(_ ns: [PackNode]) -> [PackNode] {
            ns.compactMap { n in
                if case .folder(var x) = n { x.children = readable(x.children); return .folder(x) }
                return l.isShut(n.id) ? nil : n
            }
        }
        var x = f
        x.children = readable(f.children)
        return x
    }

    /// كم مفهومًا مقفلًا في المجلد المفتوح
    var shutHere: Int {
        guard let l = entry.pack.lock, let f = folder.flatMap(find) else { return 0 }
        let xs = solo ? f.children.filter { !$0.isFolder } : f.children.leaves
        return xs.filter { l.isShut($0.id) }.count
    }

    /// ما يُعرض: مفاهيمُ المجلد وما تحته، أو ما فيه هو وحدَه
    var concepts: [Concept] {
        guard let f = openFolder else { return [] }
        let xs = solo ? f.children.filter { !$0.isFolder } : f.children.tableOrder
        return xs.enumerated().compactMap { Concept($1, number: $0 + 1) }
    }

    /// صفوفُ الجدول: الترويساتُ في مواضعها بين المفاهيم — وما التصق منها بجاره
    var tableRows: [ConceptRow] {
        let xs = concepts
        let f = openFolder
        let ids = Set(xs.map(\.id)), first = xs.first?.id ?? "$end"
        func place(_ at: String?) -> String { at == "$end" ? "$end" : at.flatMap { ids.contains($0) ? $0 : nil } ?? first }
        var heads: [(String, String, [String])] = [("main", place(f?.headAt), f?.headers ?? [])]
        for h in f?.heads ?? [] { heads.append((h.id, place(h.at), h.cells)) }
        let taken = Set(heads.map(\.1))
        func rows(_ at: String) -> [ConceptRow] { heads.filter { $0.1 == at }.map { ConceptRow(id: "h:" + $0.0, kind: .head($0.2)) } }
        var out: [ConceptRow] = []
        for (i, c) in xs.enumerated() {
            out += rows(c.id)
            let next = i + 1 < xs.count ? xs[i + 1] : nil
            out.append(ConceptRow(id: c.id, kind: .concept(c), up: c.joined && i > 0 && !taken.contains(c.id), down: next.map { $0.joined && !taken.contains($0.id) } ?? false))
        }
        return out + rows("$end")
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
    }

    /// المثلّثُ يفتح ويطوي ولا يختار — وطيُّ ما فيه المختارُ ينقل الاختيارَ إليه
    func toggleTray(_ f: PackNode.Folder) {
        if expanded.contains(f.id) {
            expanded.remove(f.id)
            if folder == f.id { solo = false }
            else if let s = folder, f.children.contains(where: { Self.has($0, s) }) { folder = f.id; solo = false }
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
            framed = Set(m.group.map { g in entry.pack.marks.filter { $0.group == g }.map(\.id) } ?? [m.id])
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

/// وجهُ المجلد حرفًا: يُحفظ في الموقع باسمه
enum FolderFace {
    static func emoji(_ name: String) -> String? {
        guard !name.isEmpty else { return nil }
        // حرفٌ محفوظٌ كما هو
        if name.unicodeScalars.contains(where: { $0.value > 0x2000 }) { return name }
        return FolderEmoji.char(name)
    }
}

/// صفٌّ في جدول الملخّص: مفهومٌ أو ترويسة. و«الملتصق» يتّصل بجاره بلا فسحة فيُقرآن جدولًا واحدًا
struct ConceptRow: Identifiable {
    enum Kind { case head([String]), concept(Concept) }
    let id: String
    let kind: Kind
    var up = false
    var down = false
    var isHead: Bool { if case .head = kind { return true }; return false }
}

extension MaydanState {
    /// ما تطلبه قائمةُ الصفّ فيفتحه لوحُ الملخّص بعد أن تُغلق
    enum Ask: Equatable { case card(String), exam(String, [String]) }

    /// تظليلاتُ مفهومٍ وحداتٍ (المجموعةُ وحدةٌ واحدة) بترتيبها في المصدر
    func units(of c: Concept) -> [[HighlightMark]] {
        var out: [String: [HighlightMark]] = [:], order: [String] = []
        func top(_ m: HighlightMark) -> Double { m.bars.map(\.top).min() ?? 0 }
        func before(_ a: HighlightMark, _ b: HighlightMark) -> Bool { (a.source, a.page, top(a)) < (b.source, b.page, top(b)) }
        for m in entry.pack.marks.filter({ $0.concepts.contains(c.id) || c.key.map($0.concepts.contains) == true }).sorted(by: before) {
            let k = m.group ?? m.id
            if out[k] == nil { order.append(k) }
            out[k, default: []].append(m)
        }
        return order.compactMap { out[$0] }
    }

    /// أسئلةُ البنك المربوطةُ به
    func questions(of c: Concept) -> [PackNode] {
        entry.pack.bank.leaves.filter { n in
            let ls: [String] = { switch n { case .question(let q): return q.links; case .card(let x): return x.links; default: return [] } }()
            return ls.contains { $0 == c.id || $0 == c.key }
        }
    }
}
