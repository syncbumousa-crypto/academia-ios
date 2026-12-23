import Foundation

/// `GET /catalog` — مرقّم بـ`v`، ٣٤٠–٥٣٤ ك.ب لكل مجتمع. يُخبأ على القرص بمفتاح (المجتمع، v).
struct Catalog: Codable, Sendable {
    var v: String
    var tags: [Tag]
    var courses: [Course]

    init(v: String, tags: [Tag], courses: [Course]) { self.v = v; self.tags = tags; self.courses = courses }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        if let s = try? c.decode(String.self, forKey: .v) { v = s }
        else if let n = try? c.decode(Int64.self, forKey: .v) { v = String(n) }
        else { v = "0" }
        tags = (try? c.decode([Tag].self, forKey: .tags)) ?? []
        courses = (try? c.decode([Course].self, forKey: .courses)) ?? []
    }
}

struct Tag: Codable, Hashable, Identifiable, Sendable {
    var id: String
    var ar: String
    var en: String?
    /// مستوى البرنامج: pyp | bs | ms | phd — غيابه = bs
    var lv: String?

    var level: ProgramLevel { ProgramLevel(rawValue: lv ?? "bs") ?? .bs }
    var name: String { L10n.current == .ar ? ar : (en?.isEmpty == false ? en! : ar) }
}

enum ProgramLevel: String, CaseIterable, Identifiable, Sendable {
    case pyp, bs, ms, phd
    var id: String { rawValue }
    var label: L10n.Pair {
        switch self {
        case .pyp: .init("السنة التحضيرية", "Preparatory year")
        case .bs: .init("البكالوريوس", "Bachelor's")
        case .ms: .init("الماجستير", "Master's")
        case .phd: .init("الدكتوراه", "PhD")
        }
    }
}

enum CourseKind: String, CaseIterable, Identifiable, Sendable {
    case major, college, common, elective
    var id: String { rawValue }
    var label: L10n.Pair {
        switch self {
        case .major: .init("مواد تخصص", "Major courses")
        case .college: .init("مواد كلية", "College courses")
        case .common: .init("مواد مشتركة", "Common courses")
        case .elective: .init("مواد اختيارية", "Electives")
        }
    }
}

enum BadgeKind: Equatable { case summer, coop, grad }

struct Course: Codable, Hashable, Identifiable, Sendable {
    var code: String          // "ACCT 300"
    var ar: String            // «محاسبة 300»
    var full: String?         // الاسم الكامل
    var h: Int                // الساعات
    @LenientBool var lab: Bool
    var tags: [String]
    var kinds: [String: String]

    var id: String { code }

    enum CodingKeys: String, CodingKey { case code, ar, full, h, lab, tags, kinds }

    init(code: String, ar: String, full: String? = nil, h: Int = 3, lab: Bool = false, tags: [String] = [], kinds: [String: String] = [:]) {
        self.code = code; self.ar = ar; self.full = full; self.h = h; self._lab = LenientBool(wrappedValue: lab); self.tags = tags; self.kinds = kinds
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        code = try c.decode(String.self, forKey: .code)
        ar = (try? c.decode(String.self, forKey: .ar)) ?? code
        full = try? c.decode(String.self, forKey: .full)
        h = (try? c.decode(Int.self, forKey: .h)) ?? Int((try? c.decode(Double.self, forKey: .h)) ?? 3)
        _lab = try c.decode(LenientBool.self, forKey: .lab)
        tags = (try? c.decode([String].self, forKey: .tags)) ?? []
        kinds = (try? c.decode([String: String].self, forKey: .kinds)) ?? [:]
    }

    /// الاسم المعروض: «محاسبة 300» بالعربي، و"ACCT 300" بالإنجليزي (كما `arShort`)
    var displayName: String {
        if L10n.current == .en { return code }
        // الاسم العربي يُهمل إن لم يكن عربيًّا (المدرج والخلية)
        return ar.unicodeScalars.contains(where: { (0x0600...0x06FF).contains($0.value) }) ? ar : code
    }

    /// المعمل خيطٌ مستقلّ بمفتاح «CODE::معمل»
    func key(lab: Bool) -> String { lab ? "\(code)::معمل" : code }

    var number: String { code.split(separator: " ").last.map(String.init) ?? code }
    var dept: String { code.split(separator: " ").first.map(String.init) ?? code }

    /// مقرّرات التدريب ومشاريع التخرّج تُرسم بطاقةَ موظّف لا كتابًا (كـ`badgeKind` في الموقع):
    /// الكتالوج يقول نوعها إن عرفه (`kinds`)، وإلا أرقام جامعة الملك فهد: ‎399‎ صيفيّ · ‎398‎ تعاونيّ · قائمة مشاريع التخرّج
    var badgeKind: BadgeKind? {
        let v = kinds.values
        if v.contains("project") { return .grad }
        if v.contains("training") { return .summer }
        // (كانت تُرجِع «لا بطاقة» لكلّ مادّةٍ لها نوعيّاتٌ في تخصّصاتها — وموادّ المسلخ كلّها لها — فلم تظهر بطاقةٌ قطّ)
        if number == "399" { return .summer }
        if number == "398" { return .coop }
        return Course.gradProjects.contains(code) ? .grad : nil
    }
    var isTraining: Bool { badgeKind != nil }

    /// اسم القسم على الغلاف المرسوم: «محاسبة» بالعربي (كـ`bookFace`)، والرمز بالإنجليزي
    var deptLabel: String {
        guard L10n.current == .ar else { return dept }
        if let a = Course.deptAr[dept] { return a }
        let first = ar.split(separator: " ").first.map(String.init) ?? ""
        if !first.isEmpty, first.unicodeScalars.allSatisfy({ (0x0600...0x06FF).contains($0.value) }) { return first }
        return dept
    }

    static let deptAr: [String: String] = [
        "ENGL": "انجليزي", "IAS": "اسلامي", "PE": "لياقة", "MATH": "رياضيات", "STAT": "احصاء", "ICS": "حاسب", "GS": "عام",
        "ISE": "صناعية", "COE": "هندسة حاسب", "ACCT": "محاسبة", "ECON": "اقتصاد", "BUS": "أعمال", "FIN": "مالية", "MKT": "تسويق",
        "MGT": "إدارة", "OM": "عمليات", "MIS": "نظم", "CGS": "مهارات", "SWE": "برمجيات", "HRM": "موارد", "ENTR": "ريادة",
    ]
    static let gradProjects: Set<String> = Set("ACCT 477|ACCT 478|ACF 411|ACF 412|AE 411|AE 412|ARE 411|ARE 412|AS 411|AS 412|BAI 411|BAI 412|BIOE 411|BIOE 412|CE 410|CE 412|CHE 411|CHE 412|CIE 411|CIE 413|COE 411|COE 412|DATA 411|DATA 412|DSMM 411|DSMM 412|EE 411|EE 412|ENTR 411|ENTR 412|ESE 411|ESE 412|FFE 411|FFE 412|FIN 477|FIN 478|GEOL 411|GEOL 412|GEOP 411|GEOP 412|ICS 413|ICS 414|ISE 411|ISE 412|MATH 413|MATH 414|ME 411|ME 412|MINE 411|MINE 412|MIS 477|MIS 478|MSE 411|MSE 412|OSC 411|OSC 412|PETE 411|PETE 412|PHYS 411|PHYS 412|SWE 413|SWE 414|".split(separator: "|").map(String.init))

    func kind(for tag: String) -> CourseKind? { kinds[tag].flatMap(CourseKind.init(rawValue:)) }
}
