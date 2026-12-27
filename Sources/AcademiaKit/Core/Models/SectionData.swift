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
    var lang: String?        // ar | en
    var type: String?        // none | theory | practical | both
    var rel: Int?            // نسبة الترابط بالمنهج ٠–١٠٠
    var topics: Int = 0      // عدد المواضيع المكتوبة
    /// المواضيع نفسها (رقم الفصل والاسم) — لمنبثقة «مواضيع المادة»
    var topicList: [InfoTopic] = []

    init(_ j: JSONValue?) {
        topicList = (j?["topics"]?.array ?? []).compactMap { x in
            let num = x["num"]?.string ?? x["num"]?.int.map(String.init) ?? ""
            let name = x["name"]?.string ?? ""
            return num.isEmpty && name.isEmpty ? nil : InfoTopic(num: num, name: name)
        }
        topics = topicList.count
        book = j?["book"]?.string
        bookImg = j?["bookImg"]?.string
        desc = j?["desc"]?.string ?? HTMLText.plain(j?["descH"]?.string)
        lang = j?["lang"]?.string
        type = j?["type"]?.string
        rel = j?["rel"]?.int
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

    /// اكتمال المساهمة (دائرة الاكتمال): الكتاب · اللغة · النوعيّة · الترابط · المواضيع · الوصف
    var completeness: Double {
        let parts: [Bool] = [book?.isEmpty == false || bookImg?.isEmpty == false, lang != nil, type != nil, (rel ?? 0) > 0, topics > 0, desc?.isEmpty == false]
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
        let h = Int(v["h"]?.string ?? v["h"]?.int.map(String.init) ?? "") ?? 0
        let m = v["m"]?.string ?? v["m"]?.int.map { String(format: "%02d", $0) } ?? "00"
        guard h > 0 || !(v["m"]?.string ?? "").isEmpty else { return "" }
        let pm = (v["ap"]?.string ?? "am") == "pm"
        let H = (h % 12) + (pm ? 12 : 0)
        return String(format: "%02d:", H) + (m.isEmpty ? "00" : m)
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
    var hours: [OfficeHour]
    var teach: Double?     // الشرح
    var grade: Double?     // سخاء وعدل تصحيحه

    init(_ j: JSONValue, fallbackID: String) {
        id = j["id"]?.string ?? fallbackID
        name = j["n"]?.string ?? j["name"]?.string ?? L("دكتور", "Instructor")
        nameEn = j["en"]?.string
        img = j["img"]?.string
        email = j["e"]?.string
        building = j["bld"]?.string
        room = j["room"]?.string
        review = j["d"]?.string ?? HTMLText.plain(j["dH"]?.string)
        teach = j["teach"]?.double
        grade = j["grade"]?.double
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
    /// كُتبت طريقة التقييم فعلًا؟ (الموقع لا يرسم كبسولتها إلّا حينئذ)
    var methodSet = false

    init(_ j: JSONValue?) {
        method = j?["method"]?.string ?? "avg"
        methodSet = (j?["method"]?.string ?? "").isEmpty == false
        items = (j?["items"]?.array ?? []).enumerated().map { i, it in
            GradeItem(id: i, name: it["name"]?.string ?? "", pct: it["pct"]?.double ?? it["w"]?.double ?? 0)
        }
        note = j?["note"]?.string ?? HTMLText.plain(j?["noteH"]?.string)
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
}

struct SourcesData: Hashable, Sendable {
    var title: String?
    var text: String?
    var files: [SourceFile]
    var channel: PostSection

    init(_ j: JSONValue?, channel: PostSection) {
        self.channel = channel
        title = j?["title"]?.string
        text = HTMLText.plain(j?["html"]?.string)
        files = (j?["files"]?.object ?? [:]).map { k, v in
            SourceFile(id: k, name: v["name"]?.string ?? k, url: v["v"]?.string, isLink: v["k"]?.string == "link")
        }.sorted { $0.name < $1.name }
    }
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
