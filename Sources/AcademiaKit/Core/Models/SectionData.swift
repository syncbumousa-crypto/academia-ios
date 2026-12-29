import Foundation

// قراءةُ أجسام الأقسام من `JSONValue` — متسامحة: ما غاب يُترك، ولا يُسقط حقلٌ غريب المساهمةَ كلّها.

// MARK: - «المادة» (info)

struct InfoTopic: Hashable, Sendable {
    var num: String
    var name: String
}

struct InfoData: Hashable, Sendable {
    var book: String?
    var bookImg: String?
    var desc: String?
    /// الوصفُ بتنسيقه
    var words = PeekText()
    var lang: String?        // ar | en
    var type: String?        // none | theory | practical | both
    var rel: Int?            // نسبة الترابط بالمنهج ٠–١٠٠
    var topics: Int = 0      // عدد المواضيع المكتوبة
    /// المواضيع نفسها (رقم الفصل والاسم) — لمنبثقة «مواضيع المادة»
    var topicList: [InfoTopic] = []

    init(_ j: JSONValue?) {
        topicList = (j?["topics"]?.array ?? []).compactMap(Self.topic)
        topics = topicList.count
        book = j?["book"]?.string
        bookImg = j?["bookImg"]?.string
        desc = j?["desc"]?.string ?? HTMLText.plain(j?["descH"]?.string)
        words = .of(html: j?["descH"]?.string, plain: desc)
        lang = j?["lang"]?.string
        type = j?["type"]?.string
        rel = j?["rel"]?.int
    }

    private static func topic(_ x: JSONValue) -> InfoTopic? {
        let num: String = x["num"]?.string ?? ""
        let name: String = x["name"]?.string ?? ""
        return num.isEmpty && name.isEmpty ? nil : InfoTopic(num: num, name: name)
    }

    var typeLabel: String? {
        switch type {
        case "none": L("لا تحتاج مذاكرة", "Needs no study")
        case "theory": L("نظرية فقط", "Theory only")
        case "practical": L("عملية فقط", "Practical only")
        case "both": L("نظرية وعملية", "Theory & practical")
        default: nil
        }
    }
    var langLabel: String? { lang == "ar" ? L("عربي", "Arabic") : lang == "en" ? L("إنجليزي", "English") : nil }

    /// اكتمال المساهمة (دائرة الاكتمال): الكتاب · اللغة · النوعيّة · الترابط · الوصف (‎infoCompleteness‎)
    var completeness: Double {
        let parts: [Bool] = [book?.isEmpty == false || bookImg?.isEmpty == false, lang != nil, type != nil, (rel ?? 0) > 0, desc?.isEmpty == false]
        return Double(parts.filter { $0 }.count) / Double(parts.count)
    }
}

// MARK: - «الدكاترة» (doc)

struct OfficeHour: Hashable, Sendable {
    var day: Int        // ٠ الأحد … ٤ الخميس
    var from: String    // «HH:MM» بنظام ٢٤ ساعة
    var to: String

    /// الوقت كما يحفظه الموقع: نصٌّ «13:30» أو كائنٌ ‎{h, m, ap}‎ (‎normTime‎) ⇐ «HH:MM»
    static func time(_ v: JSONValue?) -> String {
        if let s = v?.string { return s }
        guard let v else { return "" }
        // (قراءةُ الرقم نصًّا من ‎JSONValue‎ نفسها)
        let hour: String = v["h"]?.string ?? "", minute: String = v["m"]?.string ?? ""
        let h: Int = Int(hour) ?? 0
        guard h > 0 || !minute.isEmpty else { return "" }
        let noon: Int = v["ap"]?.string == "pm" ? 12 : 0
        let head: String = String(format: "%02d:", h % 12 + noon)
        return head + (minute.isEmpty ? "00" : minute)
    }

    static let daysAr = ["الأحد", "الاثنين", "الثلاثاء", "الأربعاء", "الخميس"]
    static let daysEn = ["Sun", "Mon", "Tue", "Wed", "Thu"]

    /// «11:00 ص» كالموقع (‎fmtTime‎)
    static func fmt(_ t: String) -> String {
        let p = t.split(separator: ":")
        guard p.count >= 2, let H = Int(p[0]) else { return "؟" }
        var h12 = H % 12; if h12 == 0 { h12 = 12 }
        return "\(h12):\(p[1].prefix(2)) " + (H >= 12 ? L("م", "PM") : L("ص", "AM"))
    }

    /// «الأحد 11:00 ص–12:00 م»
    var label: String {
        let days = L10n.current == .ar ? Self.daysAr : Self.daysEn
        let d = days.indices.contains(day) ? days[day] : ""
        return "\(d) \(Self.fmt(from))–\(Self.fmt(to))"
    }
}

struct DoctorEntry: Hashable, Identifiable, Sendable {
    var id: String
    var name: String
    var nameEn: String?
    var img: String?
    var email: String?
    var building: String?
    var room: String?
    var review: String?
    /// الانطباعُ بتنسيقه
    var words = PeekText()
    var hours: [OfficeHour]
    var teach: Double?     // الشرح
    var grade: Double?     // سخاء وعدل تصحيحه
    /// صفٌّ منقول: مصدرُه وتاريخُ كتابته هناك (‎docs[i].imp‎)
    var imported: JSONValue?
    var written: Int64?

    init(_ j: JSONValue, fallbackID: String) {
        id = j["id"]?.string ?? fallbackID
        name = j["n"]?.string ?? j["name"]?.string ?? L("دكتور", "Instructor")
        nameEn = j["en"]?.string
        img = j["img"]?.string
        email = j["e"]?.string
        building = j["bld"]?.string
        room = j["room"]?.string
        review = j["d"]?.string ?? HTMLText.plain(j["dH"]?.string)
        words = .of(html: j["dH"]?.string, plain: review)
        // الصفرُ في الموقع «لم يُقيَّم»: لا يظهر ولا يُنزل المتوسط
        teach = j["teach"]?.double.flatMap { $0 > 0 ? $0 : nil }
        grade = j["grade"]?.double.flatMap { $0 > 0 ? $0 : nil }
        imported = j["imp"].flatMap { $0["src"]?.string == nil ? nil : $0 }
        written = imported?["ts"]?.double.map { Int64($0) }
        hours = (j["hours"]?.array ?? []).compactMap { h in
            guard let d = h["day"]?.int else { return nil }
            return OfficeHour(day: d, from: OfficeHour.time(h["from"]), to: OfficeHour.time(h["to"]))
        }
        // الصيغة القديمة (‎days/from/to‎) كما يرحّلها الموقع
        if j["hours"] == nil {
            hours = (j["days"]?.array ?? []).compactMap { x in
                x.int.map { OfficeHour(day: $0, from: OfficeHour.time(j["from"]), to: OfficeHour.time(j["to"])) }
            }
        }
    }

    /// الإيميلُ والساعاتُ والمكتبُ والتقييمان والانطباع (‎docCompleteness‎)
    var completeness: Double {
        let office: Bool = !(building ?? "").isEmpty || !(room ?? "").isEmpty
        let parts: [Bool] = [!(email ?? "").isEmpty, !hours.isEmpty, office, teach != nil, grade != nil, !(review ?? "").isEmpty]
        return Double(parts.filter { $0 }.count) / 6
    }

    /// اسمُه وحدَه: وسمٌ يُدخله قائمةَ التصفية، وليس مساهمةً عنه (‎docRowEmpty‎)
    var isBare: Bool {
        [email, building, room, review].allSatisfy { ($0 ?? "").isEmpty } && hours.isEmpty && rating == nil
    }

    /// مفتاح التجميع عبر المساهمات (`drTermKey`): بلا لقب ولا تشكيل، حروفٌ فقط
    var key: String { DoctorEntry.key(name) }
    static func key(_ name: String) -> String {
        var s = name.lowercased()
        for p in ["prof.", "prof ", "dr.", "dr ", "د.", "د "] where s.hasPrefix(p) { s.removeFirst(p.count) }
        return String(ArabicSearch.normalize(s).filter { $0.isLetter })
    }

    var rating: Double? {
        let xs = [teach, grade].compactMap { $0 }
        return xs.isEmpty ? nil : xs.reduce(0, +) / Double(xs.count)
    }
}

/// دكتورٌ مُجمَّع: كل المراجعات عنه من كل المساهمات
struct DoctorGroup: Identifiable, Hashable, Sendable {
    var id: String { key }
    var key: String
    var name: String
    var img: String?
    var entries: [(post: Post, entry: DoctorEntry)]

    static func == (a: DoctorGroup, b: DoctorGroup) -> Bool { a.key == b.key && a.entries.count == b.entries.count }
    func hash(into h: inout Hasher) { h.combine(key) }

    var averageRating: Double? {
        let xs = entries.compactMap { $0.entry.rating }
        return xs.isEmpty ? nil : xs.reduce(0, +) / Double(xs.count)
    }
    var ratingsCount: Int { entries.filter { $0.entry.rating != nil }.count }

    static func group(_ posts: [Post]) -> [DoctorGroup] {
        var map: [String: DoctorGroup] = [:]
        var order: [String] = []
        for p in posts where p.section == .doc {
            for (i, d) in (p.data?["docs"]?.array ?? []).enumerated() {
                let e = DoctorEntry(d, fallbackID: "\(p.id)-\(i)")
                let k = e.key.isEmpty ? e.id : e.key
                if map[k] == nil { map[k] = DoctorGroup(key: k, name: e.name, img: e.img, entries: []); order.append(k) }
                map[k]!.entries.append((p, e))
                if map[k]!.img?.isEmpty != false, let im = e.img, !im.isEmpty { map[k]!.img = im }
            }
        }
        return order.compactMap { map[$0] }.sorted { $0.entries.count > $1.entries.count }
    }
}

// MARK: - «الغياب والتأخير» (abs)

struct AbsencePolicy: Hashable, Codable, Sendable {
    var free: Int = 3        // غيابات مجانية
    var dedFrom: Int = 4     // الخصم يبدأ في الغياب
    var dedAmt: Double = 1   // الخصم لكل غياب ٪
    var dn: Int = 9          // DN عند الغياب رقم
    var late: Int = 3        // كم تأخير يعادل غيابًا

    init() {}
    init(_ j: JSONValue?) {
        free = j?["free"]?.int ?? free
        dedFrom = j?["dedFrom"]?.int ?? dedFrom
        dedAmt = j?["dedAmt"]?.double ?? dedAmt
        dn = j?["dn"]?.int ?? dn
        late = max(1, j?["late"]?.int ?? late)
    }
}

// MARK: - «توزيع الدرجات» (grade)

struct GradeItem: Hashable, Identifiable, Sendable {
    var id: Int
    var name: String
    var pct: Double
}

struct GradeData: Hashable, Sendable {
    var method: String
    var items: [GradeItem]
    var note: String?
    /// الملاحظةُ بتنسيقها
    var words = PeekText()
    /// كُتبت طريقة التقييم فعلًا؟ (الموقع لا يرسم كبسولتها إلّا حينئذ)
    var methodSet = false

    init(_ j: JSONValue?) {
        method = j?["method"]?.string ?? "avg"
        methodSet = (j?["method"]?.string ?? "").isEmpty == false
        items = (j?["items"]?.array ?? []).enumerated().map { i, it in
            GradeItem(id: i, name: it["name"]?.string ?? "", pct: it["pct"]?.double ?? it["w"]?.double ?? 0)
        }
        note = j?["note"]?.string ?? HTMLText.plain(j?["noteH"]?.string)
        words = .of(html: j?["noteH"]?.string, plain: note)
    }
    var total: Double { items.reduce(0) { $0 + $1.pct } }
    var methodLabel: String { method == "std" ? L("ستاندرد", "Standard") : L("متوسط", "Average") }
}

// MARK: - «المصادر» (srcU / srcP)

struct SourceFile: Hashable, Identifiable, Sendable {
    var id: String
    var name: String
    var url: String?
    var isLink: Bool
    /// بالبايت: المسجَّل، أو المحسوبُ من ملفٍّ محفوظٍ في المتن نفسه (‎data:‎)
    var size: Int?

    var isYouTube: Bool { isLink && (url ?? "").range(of: "youtu\\.?be", options: [.regularExpression, .caseInsensitive]) != nil }
    /// «‎1.2 م.ب‎» كالموقع (‎scapSz‎)
    var sizeText: String {
        guard let size, size > 0 else { return "" }
        if size < 1_048_576 { return "\(max(1, Int((Double(size) / 1024).rounded()))) " + L("ك.ب", "KB") }
        let mb = (Double(size) / 1_048_576).formatted(.number.precision(.fractionLength(0...1)).locale(Locale(identifier: "en_US_POSIX")))
        return mb + " " + L("م.ب", "MB")
    }
}

/// عقدةٌ في درج «المصادر» (‎data.tree‎): مجلدٌ بلونه أو إيموجيه، أو ملفٌّ أو رابط
indirect enum SourceNode: Hashable, Identifiable, Sendable {
    case folder(id: String, name: String, color: UInt32, emoji: String?, children: [SourceNode])
    case file(SourceFile)

    var id: String {
        switch self {
        case .folder(let id, _, _, _, _): return id
        case .file(let f): return f.id
        }
    }
    var isFolder: Bool { if case .folder = self { return true }; return false }
    var children: [SourceNode] { if case .folder(_, _, _, _, let c) = self { return c }; return [] }
    /// كم ملفًّا في المجلد (بما في جوف مجلداته)
    var fileCount: Int { isFolder ? children.reduce(0) { $0 + $1.fileCount } : 1 }

    static func find(_ id: String, in nodes: [SourceNode]) -> SourceNode? {
        for n in nodes {
            if n.id == id { return n }
            if let x = find(id, in: n.children) { return x }
        }
        return nil
    }
}

struct SourcesData: Hashable, Sendable {
    var title: String?
    /// الوصفُ بتنسيقه، بلا شرائح ملفّاته: مكانُها الكبسولة
    var words = PeekText()
    /// كلُّ ما في الدرج مسطّحًا
    var files: [SourceFile]
    /// الدرج: المجلدات أوّلًا ثمّ الملفّات والروابط — كالموقع (‎srcTree‎)
    var tree: [SourceNode]
    var channel: PostSection

    static let folderColors: [UInt32] = [0x2f7d86, 0x5f8f4a, 0xc0912f, 0xb3634a, 0x4a6fa5, 0x8367a6, 0xa8536e, 0x3f9a92]

    init(_ j: JSONValue?, channel: PostSection) {
        self.channel = channel
        title = j?["title"]?.string
        let html = j?["html"]?.string ?? ""
        words = .of(html: html, plain: nil)
        var byID: [String: SourceFile] = [:]
        for (k, v) in j?["files"]?.object ?? [:] {
            let name = v["name"]?.string ?? "", url = v["v"]?.string ?? ""
            if name.isEmpty && url.isEmpty { continue }      // شريحةٌ فارغة: ليست ملفًّا
            var size = v["sz"]?.int
            if size == nil, url.hasPrefix("data:"), let comma = url.firstIndex(of: ",") {
                size = url.utf8.distance(from: comma, to: url.endIndex) * 3 / 4
            }
            byID[k] = SourceFile(id: k, name: name.isEmpty ? k : name, url: url.isEmpty ? nil : url,
                                 isLink: v["k"]?.string == "link", size: size)
        }
        var seen = Set<String>()
        var nodes = Self.nodes(j?["tree"]?.array ?? [], byID, &seen)
        // ما لا مرجعَ له في الشجرة يلحق بالجذر: بترتيب وروده في النصّ ثمّ بالاسم
        var order: [String] = []
        var rest = html[...]
        while let r = rest.range(of: "data-fid=\"") {
            rest = rest[r.upperBound...]
            guard let q = rest.firstIndex(of: "\"") else { break }
            order.append(String(rest[..<q]))
            rest = rest[q...]
        }
        order += byID.values.sorted { $0.name < $1.name }.map(\.id)
        for id in order where !seen.contains(id) {
            if let f = byID[id] { seen.insert(id); nodes.append(.file(f)) }
        }
        tree = Self.foldersFirst(nodes)
        files = Self.flat(tree)
    }

    private static func nodes(_ xs: [JSONValue], _ byID: [String: SourceFile], _ seen: inout Set<String>) -> [SourceNode] {
        var out: [SourceNode] = []
        for n in xs {
            guard let id = n["id"]?.string else { continue }
            if n["t"]?.string == "f" {
                let kids = foldersFirst(nodes(n["ch"]?.array ?? [], byID, &seen))
                let name = n["name"]?.string ?? ""
                out.append(.folder(id: id, name: name.isEmpty ? L("مجلد", "Folder") : name, color: color(n["ci"]?.int, id),
                                   emoji: FolderEmoji.char(n["em"]?.string), children: kids))
            } else if n["t"]?.string == "x", !seen.contains(id), let f = byID[id] {
                seen.insert(id)
                out.append(.file(f))
            }
        }
        return out
    }

    private static func foldersFirst(_ xs: [SourceNode]) -> [SourceNode] { xs.filter(\.isFolder) + xs.filter { !$0.isFolder } }

    private static func flat(_ xs: [SourceNode]) -> [SourceFile] {
        xs.flatMap { n -> [SourceFile] in
            if case .file(let f) = n { return [f] }
            return flat(n.children)
        }
    }

    /// لون المجلد كالموقع (‎folderColor‎): المسجَّل، وإلّا من معرّفه
    private static func color(_ ci: Int?, _ id: String) -> UInt32 {
        let n = folderColors.count
        if let ci { return folderColors[((ci % n) + n) % n] }
        var h: UInt32 = 0
        for u in id.utf16 { h = h &* 31 &+ UInt32(u) }
        return folderColors[Int(h % UInt32(n))]
    }
}

/// إيموجي المجلد محفوظٌ في الموقع باسمه (‎red-heart‎) ⇐ الحرفُ نفسه
enum FolderEmoji {
    private static let map: [String: String] = {
        guard let u = Bundle.app.url(forResource: "emoji-slugs", withExtension: "json"), let d = try? Data(contentsOf: u),
              let m = try? JSONDecoder().decode([String: String].self, from: d) else { return [:] }
        return m
    }()
    static func char(_ slug: String?) -> String? {
        guard let slug, !slug.isEmpty else { return nil }
        return map[slug]
    }
    /// بحثٌ بالاسم (بالإنجليزيّة) أو بالحرف نفسِه
    static func search(_ q: String) -> [(slug: String, char: String)] {
        let k = q.trimmingCharacters(in: .whitespaces).lowercased().replacingOccurrences(of: " ", with: "-")
        guard !k.isEmpty else { return [] }
        if k.unicodeScalars.contains(where: { $0.value > 0x2000 }) {
            return Array(map.filter { k.contains($0.value) }.prefix(20)).map { (slug: $0.key, char: $0.value) }
        }
        let hits = map.filter { $0.key.contains(k) }
        return hits.sorted { ($0.key.hasPrefix(k) ? 0 : 1, $0.key) < ($1.key.hasPrefix(k) ? 0 : 1, $1.key) }.prefix(60).map { (slug: $0.key, char: $0.value) }
    }
    /// ما يُختار منه لأيقونة المجلد: (الاسم المحفوظ، الحرف)
    static let choices: [(slug: String, char: String)] = [
        "books", "open-book", "memo", "pushpin", "star", "fire", "brain", "light-bulb", "test-tube", "microscope",
        "laptop", "triangular-ruler", "graduation-cap", "movie-camera", "check-mark-button", "red-heart", "direct-hit",
        "bar-chart", "abacus", "high-voltage"
    ].compactMap { s in map[s].map { (slug: s, char: $0) } }
}

// MARK: - HTML → نص

enum HTMLText {
    static func plain(_ html: String?) -> String? {
        guard var s = html, !s.isEmpty else { return nil }
        for (a, b) in [("<br>", "\n"), ("<br/>", "\n"), ("<br />", "\n"), ("</p>", "\n"), ("</li>", "\n"), ("</div>", "\n")] {
            s = s.replacingOccurrences(of: a, with: b, options: .caseInsensitive)
        }
        s = s.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
        for (a, b) in [("&nbsp;", " "), ("&amp;", "&"), ("&lt;", "<"), ("&gt;", ">"), ("&quot;", "\""), ("&#39;", "'")] {
            s = s.replacingOccurrences(of: a, with: b)
        }
        s = s.replacingOccurrences(of: "\n{3,}", with: "\n\n", options: .regularExpression)
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? nil : t
    }

    /// فيه وسومٌ أو فراغاتٌ (كُتب في نافذة البطاقة)، لا نصٌّ مجرّد
    static func isRich(_ s: String) -> Bool {
        if s.contains("{{c") { return true }
        guard s.contains("<") else { return false }
        return s.range(of: #"</?[a-zA-Z][^>]*>"#, options: .regularExpression) != nil
    }

    /// خيارات سؤال «المتعدّد» محفوظة كـ`<ul><li>…</li></ul>`
    static func listItems(_ html: String?) -> [String] {
        guard let html else { return [] }
        let parts = html.components(separatedBy: "<li")
        guard parts.count > 1 else { return plain(html).map { $0.components(separatedBy: "\n").filter { !$0.isEmpty } } ?? [] }
        return parts.dropFirst().map { part in
            let body = part.drop(while: { $0 != ">" }).dropFirst()
            let end = body.range(of: "</li>")?.lowerBound ?? body.endIndex
            return String(body[..<end])
        }
    }
}

// MARK: - ترمات الدكاترة (المسلخ) — من جدول الطرح، مضمَّنة `doctor-terms.json`

enum DoctorTerms {
    struct Entry: Decodable, Sendable { let t: [String]; let d: [String: [String]] }
    private static let table: [String: Entry] = {
        guard let url = Bundle.app.url(forResource: "doctor-terms", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return [:] }
        return (try? JSONDecoder().decode([String: Entry].self, from: data)) ?? [:]
    }()

    /// أحدث الترمات أولًا لمادةٍ (أو معملها)
    static func terms(_ key: String) -> [String] { table[key]?.t ?? [] }

    /// هل درّس هذا الدكتور المادة في هذا الترم؟
    static func teaches(_ key: String, doctor: String, term: String) -> Bool {
        table[key]?.d[DoctorEntry.key(doctor)]?.contains(term) ?? false
    }
}
