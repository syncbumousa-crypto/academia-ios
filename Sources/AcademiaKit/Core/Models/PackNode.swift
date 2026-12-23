import Foundation

/// شجرة «الميدان»: مجلدات وبطائق وأسئلة وفيديوهات. المميِّز هو `t`:
/// `f` مجلد · `c` بطاقة · `q` سؤال · `v` فيديو. والمتن HTML.
indirect enum PackNode: Identifiable, Hashable, Sendable {
    case folder(Folder)
    case card(Card)
    case question(Question)
    case video(Video)

    struct Folder: Hashable, Sendable {
        var id: String
        var name: String
        var colorIndex: Int?
        var emoji: String?
        var page: String?
        var children: [PackNode]
    }

    enum CardType: String, Sendable { case basic, cloze, io, q }

    struct Card: Hashable, Sendable {
        var id: String
        var front: String
        var back: String
        var type: CardType
        var lang: String?
        /// معرّف الأصل لنسخةٍ مستوردة — مفتاح سجلّ التكرار المتباعد (`recId = n.src || n.id`)
        var src: String?
        var recordID: String { src ?? id }
    }

    struct Question: Hashable, Sendable {
        var id: String
        var stem: String
        var optionsHTML: String
        var correct: Int?
        var explanation: String?
        var type: CardType
        var key: String?
        var recordID: String { id }
        var options: [String] { HTMLText.listItems(optionsHTML) }
    }

    struct Video: Hashable, Sendable {
        var id: String
        var name: String
        var url: String?
        var duration: Double?
        var isLink: Bool
    }

    var id: String {
        switch self {
        case .folder(let f): f.id
        case .card(let c): c.id
        case .question(let q): q.id
        case .video(let v): v.id
        }
    }

    var title: String {
        switch self {
        case .folder(let f): f.name
        case .card(let c): HTMLText.plain(c.front)?.prefix(80).description ?? L("بطاقة", "Card")
        case .question(let q): HTMLText.plain(q.stem)?.prefix(80).description ?? L("سؤال", "Question")
        case .video(let v): v.name
        }
    }

    var children: [PackNode] { if case .folder(let f) = self { return f.children }; return [] }
    var isFolder: Bool { if case .folder = self { return true }; return false }

    // MARK: فكّ الشجرة

    static func parse(_ j: JSONValue?) -> [PackNode] {
        (j?.array ?? []).compactMap(parseOne)
    }

    static func parseOne(_ j: JSONValue) -> PackNode? {
        let id = j["id"]?.string ?? UUID().uuidString
        let t = j["t"]?.string ?? (j["ch"] != nil ? "f" : (j["v"] != nil ? "v" : "c"))
        let ctype = CardType(rawValue: j["ctype"]?.string ?? "basic") ?? .basic
        switch t {
        case "f":
            return .folder(.init(id: id, name: j["name"]?.string ?? L("مجلد", "Folder"),
                                 colorIndex: j["ci"]?.int, emoji: j["em"]?.string ?? j["face"]?.string,
                                 page: j["page"]?.string, children: parse(j["ch"])))
        case "q":
            return .question(.init(id: id, stem: j["f"]?.string ?? "", optionsHTML: j["b"]?.string ?? "",
                                   correct: j["ok"]?.int, explanation: j["ex"]?.string, type: ctype == .basic ? .q : ctype,
                                   key: j["ak"]?.string))
        case "v":
            return .video(.init(id: id, name: j["name"]?.string ?? L("فيديو", "Video"), url: j["v"]?.string ?? j["url"]?.string,
                                duration: j["dur"]?.double, isLink: j["vt"]?.string == "link"))
        default:
            if j["lk"]?.int == 1 { return nil } // جزءٌ مقفل (`lk:1`) — يُعرض قفلًا في مستوى المجلد
            return .card(.init(id: id, front: j["f"]?.string ?? "", back: j["b"]?.string ?? "", type: ctype,
                               lang: j["lang"]?.string, src: j["src"]?.string))
        }
    }

    // MARK: عدّ

    var flatLeaves: [PackNode] {
        switch self {
        case .folder(let f): return f.children.flatMap { $0.flatLeaves }
        default: return [self]
        }
    }

    var folderCount: Int {
        if case .folder(let f) = self { return 1 + f.children.reduce(0) { $0 + $1.folderCount } }
        return 0
    }
}

extension Array where Element == PackNode {
    var leaves: [PackNode] { flatMap { $0.flatLeaves } }
    var cards: [PackNode.Card] { leaves.compactMap { if case .card(let c) = $0 { return c }; return nil } }
    var questions: [PackNode.Question] { leaves.compactMap { if case .question(let q) = $0 { return q }; return nil } }
    var videos: [PackNode.Video] { leaves.compactMap { if case .video(let v) = $0 { return v }; return nil } }
    var folders: Int { reduce(0) { $0 + $1.folderCount } }
}

/// ملفات «المراجع» (`src.files`) — كتب PDF في تخزين Supabase بمفتاح sha256
struct ReferenceFile: Identifiable, Hashable, Sendable {
    var id: String
    var name: String
    var pages: Int?
    var size: Int?
    var kind: String
    var hash: String?

    var kindLabel: String {
        switch kind {
        case "book": L("كتاب", "Book")
        case "q": L("بنك أسئلة", "Question bank")
        case "note": L("ملزمة", "Notes")
        case "slide": L("شرائح المحاضرة", "Lecture slides")
        case "exam": L("اختبارات سابقة", "Past exams")
        default: L("آخر", "Other")
        }
    }

    var url: URL? { hash.flatMap { URL(string: APIClient.storagePublic + $0) } }
    var thumbURL: URL? { hash.flatMap { URL(string: APIClient.storagePublic + "pv/\($0).webp") } }
}

/// مساهمة «الميدان» كاملة: مراجع · ملخصات · بنوك · شروح
struct PackData: Hashable, Sendable {
    var title: String?
    var cover: String?
    var summary: [PackNode]
    var bank: [PackNode]
    var videos: [PackNode]
    var references: [ReferenceFile]
    var price: Double?
    var mode: String?        // org | prog (مساحة مبرمجة)

    init(_ j: JSONValue?, videosPost: JSONValue? = nil) {
        title = j?["title"]?.string
        cover = j?["img"]?.string
        summary = PackNode.parse(j?["deck"])
        bank = PackNode.parse(j?["qb"])
        let v1 = PackNode.parse(j?["vids"])
        let v2 = PackNode.parse(videosPost?["deck"])
        videos = v1 + v2
        references = (j?["src"]?["files"]?.array ?? []).enumerated().map { i, f in
            ReferenceFile(id: f["h"]?.string ?? "f\(i)", name: f["n"]?.string ?? L("ملف", "File"),
                          pages: f["p"]?.int, size: f["z"]?.int, kind: f["t"]?.string ?? "other", hash: f["h"]?.string)
        }
        price = j?["sale"]?["price"]?.double
        mode = j?["mode"]?.string
    }

    var isEmpty: Bool { summary.isEmpty && bank.isEmpty && videos.isEmpty && references.isEmpty }

    /// في البيانات الحقيقية ملخصاتٌ من أسئلة وبنوكٌ من بطائق (`qb` بعناصر `t:"c"`) — فيُعدّ النوع الآخر إن خلا الأصل
    var summaryCount: Int { let c = summary.cards.count; return c > 0 ? c : summary.questions.count }
    var bankCount: Int { let q = bank.questions.count; return q > 0 ? q : bank.cards.count }

    /// هل تُذاكَر هذه العقد بطائقَ (لا أسئلة)؟ الملخص بطائقُ ما لم يخلُ منها، والبنك أسئلةٌ ما لم يخلُ منها
    static func studiesAsCards(_ nodes: [PackNode], summary: Bool) -> Bool {
        let hasCards = !nodes.cards.isEmpty, hasQuestions = !nodes.questions.isEmpty
        return summary ? (hasCards || !hasQuestions) : (!hasQuestions && hasCards)
    }
}

enum PackArea: String, CaseIterable, Identifiable, Hashable, Sendable {
    case references, summary, bank, videos
    var id: String { rawValue }
    var title: L10n.Pair {
        switch self {
        case .references: .init("مراجع", "References")
        case .summary: .init("ملخصات", "Summaries")
        case .bank: .init("بنوك", "Banks")
        case .videos: .init("شروح", "Explanations")
        }
    }
    var symbol: String {
        switch self {
        case .references: "quote.opening"
        case .summary: "doc.text"
        case .bank: "questionmark.square"
        case .videos: "play.rectangle"
        }
    }
}

// MARK: - الفراغ (cloze): `{{c1::الجواب::تلميح}}` — كل رقمٍ وجه

enum Cloze {
    private static let pattern = #"\{\{c(\d+)::(.*?)(?:::(.*?))?\}\}"#

    /// الوجه: الفراغات مخفيّة بـ[…] (أو بالتلميح)
    static func front(_ html: String) -> String {
        replace(html) { _, _, hint in "<span class=\"cz\">[\(hint ?? "…")]</span>" }
    }
    /// الظهر: الجواب مُبرَزًا في موضعه
    static func back(_ html: String) -> String {
        replace(html) { _, answer, _ in "<span class=\"cz\">\(answer)</span>" }
    }

    private static func replace(_ s: String, _ f: (Int, String, String?) -> String) -> String {
        guard let re = try? NSRegularExpression(pattern: pattern, options: [.dotMatchesLineSeparators]) else { return s }
        let ns = s as NSString
        var out = ""
        var last = 0
        for m in re.matches(in: s, range: NSRange(location: 0, length: ns.length)) {
            out += ns.substring(with: NSRange(location: last, length: m.range.location - last))
            let n = Int(ns.substring(with: m.range(at: 1))) ?? 1
            let a = ns.substring(with: m.range(at: 2))
            let h = m.range(at: 3).location == NSNotFound ? nil : ns.substring(with: m.range(at: 3))
            out += f(n, a, h)
            last = m.range.location + m.range.length
        }
        out += ns.substring(from: last)
        return out
    }
}

extension PackNode.Card {
    var displayFront: String { type == .cloze ? Cloze.front(front) : front }
    /// ظهر الفراغ: النصّ كاملًا بجوابه، ثم ما كُتب في الظهر إن وُجد
    var displayBack: String { type == .cloze ? Cloze.back(front) + (back.isEmpty ? "" : "<hr>" + back) : back }
}
