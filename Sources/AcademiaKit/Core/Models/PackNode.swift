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
        /// صفحةٌ مبرمَجة تملأ مساحة الملخّص مكان الجدول (`sp: "index.html"`)
        var space: String? = nil
        /// أسهمُ اللوحة بين مفاهيم المجلد: من · إلى · ما يُكتب عليها
        var links: [Link] = []
        /// أسماءُ أعمدة الجدول كما سمّاها صاحبُها
        var headers: [String] = []
        /// وقتُ مفاهيمه: `each` لكلٍّ مثلُه · `fill` لما لا وقتَ له · `own` كما حُدِّد
        var timeMode: String? = nil
        var timeValue: Double? = nil
        /// أصلُ منطقته على لوحة أبيه إن سُحبت
        var zone: Spot? = nil
        /// موضعُ الترويسة الأولى: قبل أيّ مفهوم (`$end` آخرَ الجدول)، وترويساتٌ أضافها صاحبُها
        var headAt: String? = nil
        var heads: [Head] = []
        /// أعمدتُه بلغاتٍ أخرى كتبها صاحبُها (`kthL`)
        var headTongues: [String: [String]] = [:]

        /// ما فيه هو وحدَه بلا مجلداته
        var alone: Folder { var f = self; f.children = children.filter { !$0.isFolder }; return f }
    }

    /// صفُّ ترويسةٍ مضاف
    struct Head: Hashable, Sendable, Identifiable {
        var id: String
        var at: String
        var cells: [String]
        var tongues: [String: [String]] = [:]
    }

    /// نقطةٌ على اللوحة
    struct Spot: Hashable, Sendable { var x: Double; var y: Double }

    struct Link: Hashable, Sendable, Identifiable {
        var id: String
        var from: String
        var to: String
        var label: String
    }

    enum CardType: String, Sendable { case basic, cloze, io, q }

    /// نسخةُ البطاقة بلغةٍ أخرى كتبها صاحبُها (`L[لغة]`)
    struct Side: Hashable, Sendable { var front = ""; var back = "" }

    struct Card: Hashable, Sendable {
        var id: String
        var front: String
        var back: String
        var type: CardType
        var lang: String?
        /// معرّف الأصل لنسخةٍ مستوردة — مفتاح سجلّ التكرار المتباعد (`recId = n.src || n.id`)
        var src: String?
        var recordID: String { src ?? id }
        /// موضعُها على اللوحة إن رتّبها صاحبُها
        var pos: Spot? = nil
        /// وقتُها بالثواني (`tm`)
        var seconds: Double? = nil
        /// مفتاحُها في الصفحة المبرمَجة (`ak`)
        var key: String? = nil
        /// صفُّها في الجدول ملتصقٌ بما فوقه (`ja`)، ولونُه (`clr`: y · g · b)، و«غير مطلوب» (`nr`)
        var joined = false
        var tint: String? = nil
        var optional = false
        /// في البنك: المفاهيمُ التي تختبرها (`lk`)
        var links: [String] = []
        var polled: Polled? = nil
        var seal = Seal()
        /// لغةُ ما في وجهيها إن خالفت لغةَ المساهمة (`ln`)، ونسخُها بغيرها (`L`)
        var tongue: String? = nil
        var tongues: [String: Side] = [:]
    }

    /// ختمُها: نسختُها (`v`)، ومن نبّه على خطأٍ فيها (`wl`)، وما عُرض عليها من تعديل (`pr`) — لهذه النسخة وحدَها
    struct Seal: Hashable, Sendable {
        var version = 1
        var warns = 0
        var offers = 0
        init(_ j: JSONValue) {
            // المسوّدةُ التي لم تُنشر لا يقرؤها أحد: الرقمُ رقمُ ما عند الناس
            let v = max(1, (j["pend"]?.bool == true ? j["pv"]?.int : j["v"]?.int) ?? 1)
            func mine(_ k: String) -> Int { (j[k]?.array ?? []).filter { max(1, $0["v"]?.int ?? 1) == v }.count }
            version = v; warns = mine("wl"); offers = mine("pr")
        }
        init() {}
    }

    /// من أجاب عنها (`a`): صوابُهم وخطؤهم، وتوزيعُهم على الخيارات
    struct Polled: Hashable, Sendable {
        var ok = 0
        var no = 0
        var options: [String: Int] = [:]
        init?(_ j: JSONValue?) {
            guard let j, j.object != nil else { return nil }
            ok = j["ok"]?.int ?? 0
            no = j["no"]?.int ?? 0
            for (k, v) in j["o"]?.object ?? [:] { options[k] = v.int ?? 0 }
        }
    }

    struct Question: Hashable, Sendable {
        var id: String
        var stem: String
        var optionsHTML: String
        var correct: Int?
        var explanation: String?
        var type: CardType
        var key: String?
        /// أصلُه إن كان نسخةً (ميدانُ الركن): فسجلُّه وسجلُّ أصله واحد (‎recId‎)
        var src: String? = nil
        var recordID: String { src ?? id }
        /// المفاهيمُ التي يختبرها (`lk`)
        var links: [String] = []
        var seconds: Double? = nil
        var polled: Polled? = nil
        var seal = Seal()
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
        case .card(let c): CardName.of(c)
        case .question(let q): CardName.of(q)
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
        case "f": return .folder(parseFolder(j, id: id))
        case "q":
            return .question(parseQuestion(j, id: id, type: ctype == .basic ? .q : ctype))
        case "v":
            return .video(.init(id: id, name: j["name"]?.string ?? L("فيديو", "Video"), url: j["v"]?.string ?? j["url"]?.string,
                                duration: Clock.seconds(j["dur"]), isLink: j["vt"]?.string == "link"))
        default:
            if j["lk"]?.int == 1 { return nil } // جزءٌ مقفل (`lk:1`) — يُعرض قفلًا في مستوى المجلد
            return .card(parseCard(j, id: id, type: ctype))
        }
    }

    /// ما على المساهمة نفسِها من صفات المجلد (ترويسةُ جدول الجذر وأسهمُه)
    static func root(_ j: JSONValue, id: String) -> Folder {
        guard var o = j.object else { return Folder(id: id, name: "", colorIndex: nil, emoji: nil, page: nil, children: []) }
        for k in ["deck", "qb", "src", "hl", "ch"] { o[k] = nil }
        return parseFolder(.object(o), id: id)
    }

    private static func parseFolder(_ j: JSONValue, id: String) -> Folder {
        var f = Folder(id: id, name: j["name"]?.string ?? L("مجلد", "Folder"), colorIndex: j["ci"]?.int,
                       emoji: j["em"]?.string ?? j["face"]?.string, page: j["page"]?.string, children: parse(j["ch"]))
        f.space = j["sp"]?.string
        f.headers = headers(j["kth"])
        for (k, v) in j["kthL"]?.object ?? [:] { f.headTongues[k] = headers(v) }
        f.timeMode = j["tmm"]?.string
        f.timeValue = j["tmv"]?.double
        f.headAt = j["kthAt"]?.string
        f.zone = point(j["zone"])
        for x in j["kx"]?.array ?? [] {
            guard let hid = x["id"]?.string else { continue }
            var h = Head(id: hid, at: x["at"]?.string ?? "", cells: headers(x["c"]))
            for (k, v) in x["cL"]?.object ?? [:] { h.tongues[k] = headers(v) }
            f.heads.append(h)
        }
        for (i, l) in (j["links"]?.array ?? []).enumerated() {
            guard let a = l["a"]?.string, let b = l["b"]?.string else { continue }
            f.links.append(Link(id: l["id"]?.string ?? "l\(i)", from: a, to: b, label: l["label"]?.string ?? ""))
        }
        return f
    }

    private static func parseQuestion(_ j: JSONValue, id: String, type: CardType) -> Question {
        var q = Question(id: id, stem: j["f"]?.string ?? "", optionsHTML: j["b"]?.string ?? "",
                         correct: j["ok"]?.int, explanation: j["ex"]?.string, type: type, key: j["ak"]?.string)
        for l in j["lk"]?.array ?? [] { if let s = l.string { q.links.append(s) } }
        q.seconds = j["tm"]?.double
        q.src = j["src"]?.string
        q.polled = Polled(j["a"])
        q.seal = Seal(j)
        return q
    }

    private static func parseCard(_ j: JSONValue, id: String, type: CardType) -> Card {
        var c = Card(id: id, front: j["f"]?.string ?? "", back: j["b"]?.string ?? "", type: type,
                     lang: j["lang"]?.string, src: j["src"]?.string)
        c.pos = point(j["pos"])
        c.seconds = j["tm"]?.double
        c.key = j["ak"]?.string
        c.joined = j["ja"]?.bool ?? false
        c.tint = j["clr"]?.string
        c.optional = j["nr"]?.bool ?? false
        c.links = (j["lk"]?.array ?? []).compactMap(\.string)
        c.polled = Polled(j["a"])
        c.seal = Seal(j)
        c.tongue = j["ln"]?.string
        for (k, v) in j["L"]?.object ?? [:] { c.tongues[k] = Side(front: v["f"]?.string ?? "", back: v["b"]?.string ?? "") }
        return c
    }

    private static func point(_ j: JSONValue?) -> Spot? {
        guard let x = j?["x"]?.double, let y = j?["y"]?.double else { return nil }
        return Spot(x: x, y: y)
    }

    private static func headers(_ j: JSONValue?) -> [String] {
        if let a = j?.array { return a.map { $0.string ?? "" } }
        guard let o = j?.object else { return [] }
        return ["0", "1", "2"].map { o[$0]?.string ?? "" }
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

/// المددُ في البيانات نصٌّ («1:57:31» أو «8:39») أو ثوانٍ — وتُكتب كما يكتبها الموقع
enum Clock {
    static func seconds(_ j: JSONValue?) -> Double? {
        guard let j else { return nil }
        if case .number(let n) = j { return n > 0 ? n : nil }
        guard let s = j.string, !s.isEmpty else { return nil }
        let parts = s.split(separator: ":").map { Double($0.trimmingCharacters(in: .whitespaces)) }
        guard !parts.isEmpty, !parts.contains(where: { $0 == nil }) else { return nil }
        let t = parts.reduce(0.0) { $0 * 60 + ($1 ?? 0) }
        return t > 0 ? t : nil
    }

    /// 7:05 · 53:53:34
    static func text(_ secs: Double) -> String {
        let t = Int(secs.rounded())
        let h = t / 3600, m = (t % 3600) / 60, s = t % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
    }
}

/// اسمُ البطاقة في الشجرة: السؤالُ لا الجواب — نصُّ الوجه، والفراغُ مكانَه شَرَطة، وما كان صورةً فاسمُ ملفّها
enum CardName {
    static func of(_ c: PackNode.Card) -> String {
        if c.type == .io { return image(c.front) ?? image(c.back) ?? L("صورة", "Image") }
        let s = c.type == .cloze ? c.front.replacingOccurrences(of: #"\{\{c\d+::.*?\}\}"#, with: "-", options: .regularExpression) : c.front
        return line(s) ?? image(c.front) ?? L("بطاقة", "Card")
    }
    static func of(_ q: PackNode.Question) -> String { line(q.stem) ?? image(q.stem) ?? L("سؤال", "Question") }

    private static func line(_ html: String) -> String? {
        guard let t = HTMLText.plain(html) else { return nil }
        let one = t.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespaces)
        return one.isEmpty ? nil : String(one.prefix(140))
    }

    private static func image(_ html: String) -> String? {
        guard html.contains("<img") else { return nil }
        for key in ["data-fn=\"", "src=\""] {
            guard let a = html.range(of: key), let b = html[a.upperBound...].firstIndex(of: "\"") else { continue }
            let file = html[a.upperBound..<b].split(separator: "/").last.map(String.init) ?? ""
            let base = file.split(separator: ".").first.map(String.init) ?? file
            if !base.isEmpty, base.count < 48 { return "IM-" + base }
        }
        return L("صورة", "Image")
    }
}

extension Array where Element == PackNode {
    var leaves: [PackNode] { flatMap { $0.flatLeaves } }
    /// بترتيب الجدول: ما في المجلد نفسِه أوّلًا، ثمّ مجلداتُه واحدًا واحدًا
    var tableOrder: [PackNode] { filter { !$0.isFolder } + filter(\.isFolder).flatMap { $0.children.tableOrder } }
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
    /// لاحقتُه في تظليلات المساهمة (`s`): الأوّلُ "" ثمّ s2 …
    var suffix: String = ""
    var coverHash: String? = nil
    var color: String? = nil
    /// ملفُّه وغلافُه بعنوانهما لا ببصمتهما (‎u‎ و‎cu‎): كتابُ العيّنة ملفٌّ من ملفّات الموقع
    var address: String? = nil
    var coverAddress: String? = nil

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

    /// اسمُه بلا لاحقة الملفّ — للعرض
    var title: String { name.lowercased().hasSuffix(".pdf") ? String(name.dropLast(4)) : name }
    /// كتابُ المقرّر محفوظُ الحقوق: لا يُعرض لغير صاحبه
    var isProtected: Bool { kind == "book" }

    var url: URL? { hash.flatMap { URL(string: APIClient.storagePublic + $0) } ?? APIClient.assetURL(address) }
    /// غلافُ المحميّ من ملفّ غلافه، وغيرُه من صفحته الأولى
    var coverURL: URL? {
        (coverHash ?? (isProtected ? nil : hash)).flatMap { URL(string: APIClient.storagePublic + "pv/\($0).webp") } ?? APIClient.assetURL(coverAddress)
    }
    /// ملفٌّ بلا بصمة: مفتاحُه من عنوانه، فلا يختلط ملفّان من مساهمتين
    static func key(_ address: String?) -> String? {
        address.map { "u-" + String($0.map { $0.isLetter || $0.isNumber ? $0 : "-" }.suffix(60)) }
    }
}

/// تظليلٌ على صفحةٍ من المرجع، قد يكون مربوطًا بمفهوم: الأشرطةُ كسورٌ من الصفحة (يسار · يمين · أعلى · أسفل)
struct HighlightMark: Identifiable, Hashable, Sendable {
    var id: String
    var source: String
    var page: Int
    var concepts: [String]
    var bars: [Bar]
    var text: String
    var color: String     // y · g · b · p
    var isBox: Bool
    /// ما جُمّع معًا تظليلٌ واحد (`g`)
    var group: String?

    /// كسورٌ من الصفحة
    struct Bar: Hashable, Sendable {
        var left: Double, right: Double, top: Double, bottom: Double
        func rect(in s: CGSize) -> CGRect {
            CGRect(x: left * s.width, y: top * s.height, width: max(0, right - left) * s.width, height: max(0, bottom - top) * s.height)
        }
    }

    init?(_ j: JSONValue) {
        guard let k = j["k"]?.int else { return nil }
        id = j["id"]?.string ?? UUID().uuidString
        source = j["s"]?.string ?? ""
        page = k
        concepts = (j["c"]?.array ?? []).compactMap(\.string)
        bars = (j["bars"]?.array ?? []).compactMap { b in
            let v = (b.array ?? []).compactMap(\.double)
            guard v.count >= 4 else { return nil }
            return Bar(left: v[0], right: v[1], top: v[2], bottom: v[3])
        }
        text = j["tx"]?.string ?? ""
        color = j["col"]?.string ?? "y"
        isBox = j["kind"]?.string == "box"
        group = j["g"]?.string
    }
}

/// غلافُ المساهمة: رسمةٌ جاهزة برقمها ولونها، أو صورةٌ رُفعت، أو غلافُ كتاب المادة
enum PackCover: Hashable, Sendable {
    case scene(Int, String)
    case image(String)
    case book(Double?)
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
    /// ‎part‎ جزءٌ منها مجانيّ · ‎lock‎ مقفلة
    var saleMode: String? = nil
    var mode: String?        // org | prog (مساحة مبرمجة)
    var marks: [HighlightMark] = []
    var art: PackCover? = nil
    /// لغةُ ملخّصها (`d.ln`)
    var tongue: String? = nil
    /// «رحلة»: خطٌّ بين دوائر الشجرة (وبدونه «قائمة»)
    var journey = true
    var videoJourney = true
    /// صفاتُ الجذر كمجلد (بلا أبناء)
    var root = PackNode.Folder(id: "§root", name: "", colorIndex: nil, emoji: nil, page: nil, children: [])

    /// ما يُقفل منها على من لم يشترِ، وما أُقفل فعلًا على هذا القارئ (وصاحبُها لا يُقفل عليه شيء)
    var paid: PackLock?
    var lock: PackLock?

    /// `reading`: كما يقرؤها الناس — مسوّدةُ صاحبها في سؤالٍ لا تصلهم حتّى يُنزلها
    init(_ j: JSONValue?, videosPost: JSONValue? = nil, reading: Bool = false) {
        // للشروح وحدَها عنوانُها وغلافُها وثمنُها من منشورها
        let face = j ?? videosPost
        title = face?["title"]?.string
        cover = face?["img"]?.string
        summary = PackNode.parse(j?["deck"])
        bank = PackNode.parse(reading ? CardVersions.published(j?["qb"]) : j?["qb"])
        let v1 = PackNode.parse(j?["vids"])
        let v2 = PackNode.parse(videosPost?["deck"])
        videos = v1 + v2
        references = (j?["src"]?["files"]?.array ?? []).enumerated().map { i, f in
            ReferenceFile(id: f["h"]?.string ?? ReferenceFile.key(f["u"]?.string) ?? "f\(i)", name: f["n"]?.string ?? L("ملف", "File"),
                          pages: f["p"]?.int, size: f["z"]?.int, kind: f["t"]?.string ?? "other", hash: f["h"]?.string,
                          suffix: f["s"]?.string ?? "", coverHash: f["ch"]?.string, color: f["cc"]?.string,
                          address: f["u"]?.string, coverAddress: f["cu"]?.string)
        }
        marks = (j?["hl"]?["marks"]?.array ?? []).compactMap(HighlightMark.init)
        if let cv = face?["cv"], let k = cv["k"]?.string {
            switch k {
            case "sc": art = .scene(cv["n"]?.int ?? 1, cv["c"]?.string ?? "teal")
            case "book": art = .book(cv["y"]?.double)
            default: art = cover.map { PackCover.image($0) }
            }
        } else if let cover, !cover.isEmpty { art = .image(cover) }
        price = face?["sale"]?["price"]?.double
        saleMode = face?["sale"]?["m"]?.string
        paid = reading ? PackLock(face?["sale"], summary: summary, bank: bank, videos: videos) : nil
        journey = j?["jr"]?.bool ?? true
        if let j { root = PackNode.root(j, id: "§root") }
        videoJourney = videosPost?["jr"]?.bool ?? true
        mode = j?["mode"]?.string
        tongue = j?["ln"]?.string
    }

    var isEmpty: Bool { summary.isEmpty && bank.isEmpty && videos.isEmpty && references.isEmpty }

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
