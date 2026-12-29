import Foundation
import Observation

/// ما يخصّ صاحبَ الحساب في مجتمع: مساهماتُه في موادّه كلِّها (‎/posts?mine=1‎)، ووقتُ مذاكرته كما حفظه الموقعُ في حسابه (‎/udoc?list=act‎)
@MainActor
@Observable
final class MineStore {
    /// سطرُ مساهمةٍ بلا متنها
    struct Item: Codable, Hashable, Identifiable, Sendable {
        var id: String
        var code: String?
        var sec: String?
        var st: String?
        var likes: FlexInt?

        /// رمزُ المادة بلا علامة المعمل
        var course: String { (code ?? "").components(separatedBy: "::")[0] }
        var isLab: Bool { (code ?? "").contains("::") }
        var isOut: Bool { st == nil || st == "" || st == "pub" }
        var tab: CourseTab? { sec.flatMap(PostSection.init(rawValue:)).flatMap { s in CourseTab.allCases.first { $0.sections.contains(s) } } }
        /// اسمُ القسم كما يسمّيه الموقع في مساهماتك (‎mobile-mk.js · SEC‎)
        var title: String {
            switch sec ?? "" {
            case "info": return L("المادة", "Course")
            case "doc": return L("الدكاترة", "Doctors")
            case "grade": return L("الدرجات", "Grades")
            case "abs": return L("الغياب", "Absence")
            case "srcU", "srcP": return L("مراجع", "References")
            case "lessons": return L("المواضيع", "Topics")
            case "videos": return L("شروح", "Videos")
            case "cards": return L("ملخصات وبنوك", "Summaries & banks")
            case "drx": return L("اقتراح دكتور", "Doctor suggestion")
            case let s: return s
            }
        }
    }

    let community: Community
    /// ‎nil‎: لم تُجلب بعد
    private(set) var items: [Item]?
    private(set) var failed = false
    /// ثواني كلِّ يومٍ من أجهزته كلِّها على الموقع
    private(set) var days: [String: Int] = [:]
    @ObservationIgnored private var owner: String?

    init(community: Community) { self.community = community }

    /// ميدانُ الركن في مفتاحٍ وحدَه (‎app.js · NK_SFX‎) وليس مساهمة
    private static let nook = "::ركن"

    var out: [Item] { (items ?? []).filter(\.isOut) }
    var kept: [Item] { (items ?? []).filter { !$0.isOut } }
    /// إعجاباتُ المنشور منها
    var likes: Int { out.reduce(0) { $0 + Int($1.likes?.value ?? 0) } }
    var seconds: Int { days.values.reduce(0, +) }

    /// لصاحبه وحدَه: خرج أو دخل غيرُه فلا يبقى منه شيء. وآخرُ ما عُرف يُرى من أوّل لحظةٍ ثمّ يُجدَّد
    func pull(_ uid: String?) async {
        if uid != owner {
            if let owner { DiskCache.remove(key(owner)) }
            owner = uid; days = [:]; failed = false
            items = uid.flatMap { DiskCache.load([Item].self, key: key($0)) }
        }
        guard uid != nil else { return }
        async let a: Void = pullPosts()
        async let b: Void = pullDays()
        _ = await (a, b)
    }

    private func key(_ uid: String) -> String { "mine.\(community.rawValue).\(uid)" }

    private func pullPosts() async {
        struct R: Decodable { let posts: [Item] }
        let who = owner
        do {
            let r: R = try await APIClient.shared.json(.init(path: "/posts", query: [.init(name: "mine", value: "1")], community: community))
            // خرج وهي في الطريق: ليست لمن بعده
            guard who == owner, let who else { return }
            let got = r.posts.filter { !$0.course.isEmpty && $0.code?.hasSuffix(Self.nook) != true }
            items = got
            failed = false
            DiskCache.save(got, key: key(who))
        } catch { failed = true }
    }

    private func pullDays() async {
        struct R: Decodable { struct Item: Decodable { let data: JSONValue? }; let list: [Item] }
        guard let r: R = try? await APIClient.shared.json(.init(path: "/udoc", query: [.init(name: "list", value: "act")], community: community)) else { return }
        var sum: [String: Int] = [:]
        for it in r.list {
            for (day, v) in it.data?["days"]?.object ?? [:] { sum[day, default: 0] += (v["ms"]?.int ?? 0) / 1000 }
        }
        days = sum
    }

    /// للفحص التلقائيّ (‎Rehearsal‎)
    func pretend(_ uid: String, _ xs: [Item], seconds: Int) { owner = uid; items = xs; days = ["2026-01-01": seconds] }
}
