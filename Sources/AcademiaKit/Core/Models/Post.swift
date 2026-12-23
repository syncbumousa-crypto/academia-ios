import Foundation

/// أقسام صفحة المادة — مساهمةٌ واحدة لكل مستخدم في كل قسم من كل مادة (`UNIQUE(uid, code, sec)`).
enum PostSection: String, Codable, CaseIterable, Identifiable, Sendable {
    case info, doc, abs, grade, srcU, srcP, lessons, videos, cards, drx
    var id: String { rawValue }
}

/// تبويبات شريط المادة كما تظهر (المصادر تجمع srcU وsrcP، و«الميدان» = cards)
enum CourseTab: String, CaseIterable, Identifiable, Hashable, Sendable {
    case info, doc, abs, grade, src, maydan
    var id: String { rawValue }

    var title: L10n.Pair {
        switch self {
        case .info: .init("المادة", "Course")
        case .doc: .init("الدكاترة", "Instructors")
        case .abs: .init("الغياب والتأخير", "Absence & lates")
        case .grade: .init("توزيع الدرجات", "Grade breakdown")
        case .src: .init("المصادر", "Sources")
        case .maydan: .init("الميدان", "The Field")
        }
    }

    /// الخلية تسمّي بعض الأقسام بأسماء جامعتها: «المحاضرين» و«طريقة التقييم»
    func title(_ c: Community) -> L10n.Pair {
        guard c == .hive else { return title }
        switch self {
        case .doc: return .init("المحاضرين", "Lecturers")
        case .grade: return .init("طريقة التقييم", "Assessment")
        default: return title
        }
    }

    var sections: [PostSection] {
        switch self {
        case .info: [.info]
        case .doc: [.doc]
        case .abs: [.abs]
        case .grade: [.grade]
        case .src: [.srcU, .srcP]
        case .maydan: [.cards, .videos]
        }
    }
}

struct PostAuthor: Codable, Hashable, Sendable {
    var name: String?
    var img: String?
}

/// مساهمة («منشور»). `data` متعدّد الأشكال: يُقرأ بحسب `sec`.
struct Post: Codable, Identifiable, Hashable, Sendable {
    var id: String
    var uid: String?
    var code: String?
    var sec: String
    var ts: Int64?
    var st: String?             // pub | priv | unlist
    var pin: Int?
    var likes: Int?
    @LenientBool var liked: Bool
    var u: PostAuthor?
    var data: JSONValue?
    var updated: Int64?

    enum CodingKeys: String, CodingKey { case id, uid, code, sec, ts, st, pin, likes, liked, u, data, updated }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        uid = try? c.decode(String.self, forKey: .uid)
        code = try? c.decode(String.self, forKey: .code)
        sec = (try? c.decode(String.self, forKey: .sec)) ?? "info"
        ts = Self.int64(c, .ts)
        st = try? c.decode(String.self, forKey: .st)
        pin = (try? c.decode(Int.self, forKey: .pin)) ?? ((try? c.decode(Bool.self, forKey: .pin)) == true ? 1 : 0)
        likes = try? c.decode(Int.self, forKey: .likes)
        _liked = try c.decode(LenientBool.self, forKey: .liked)
        u = try? c.decode(PostAuthor.self, forKey: .u)
        data = try? c.decode(JSONValue.self, forKey: .data)
        updated = Self.int64(c, .updated)
    }

    init(id: String, uid: String?, code: String?, sec: PostSection, data: JSONValue, st: String = "pub") {
        self.id = id; self.uid = uid; self.code = code; self.sec = sec.rawValue; self.data = data; self.st = st
        self.ts = Stamp.ms(); self._liked = LenientBool(wrappedValue: false); self.likes = 0; self.pin = 0
    }

    private static func int64(_ c: KeyedDecodingContainer<CodingKeys>, _ k: CodingKeys) -> Int64? {
        if let i = try? c.decode(Int64.self, forKey: k) { return i }
        if let d = try? c.decode(Double.self, forKey: k) { return Int64(d) }
        if let s = try? c.decode(String.self, forKey: k) { return Int64(s) }
        return nil
    }

    var section: PostSection? { PostSection(rawValue: sec) }
    var date: Date? { Stamp.date(ts) }
    var isPinned: Bool { (pin ?? 0) != 0 }
    var isImported: Bool { (uid ?? "").hasPrefix("stk-") || data?["imp"] != nil }
    var authorName: String { u?.name?.isEmpty == false ? u!.name! : L("مجهول", "Anonymous") }
}

struct PostsResponse: Codable, Sendable { var code: String?; var posts: [Post] }
struct PostsByCode: Codable, Sendable { var byCode: [String: [Post]] }
struct CoversResponse: Codable, Sendable { var covers: [Post] }

struct LikeResponse: Codable, Sendable { var id: String; var likes: Int; @LenientBool var liked: Bool }
struct OKResponse: Codable, Sendable { var ok: Bool?; var id: String?; var uid: String? }

/// الظهور: «عامة» · «غير مدرجة» · «خاصة»
enum Visibility: String, CaseIterable, Identifiable, Sendable {
    case pub, unlist, priv
    var id: String { rawValue }
    var title: L10n.Pair {
        switch self {
        case .pub: .init("عامة", "Public")
        case .unlist: .init("غير مدرجة", "Unlisted")
        case .priv: .init("خاصة", "Private")
        }
    }
    var detail: L10n.Pair {
        switch self {
        case .pub: .init("تظهر لكل من يفتح المادة", "Shown to everyone who opens the course")
        case .unlist: .init("تراها أنت وحدك — لا تظهر في قوائم المادة", "Only you see it — not listed in the course")
        case .priv: .init("لك وحدك — ولا رابط لها", "Yours alone — no link")
        }
    }
}
