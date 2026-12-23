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

    /// مقرّرات التدريب ومشاريع التخرّج تُرسم بطاقةَ موظّف لا كتابًا
    var isTraining: Bool { ["399", "398"].contains(number) }

    func kind(for tag: String) -> CourseKind? { kinds[tag].flatMap(CourseKind.init(rawValue:)) }
}
