import Foundation
import Observation

/// مساهمات مادةٍ واحدة (`GET /posts?code=`). مساهمتي أولًا، ثم المثبّت، ثم الأفضل أو الأحدث.
@MainActor
@Observable
final class CourseStore {
    let community: Community
    let key: String           // "ICS 104" أو "ICS 104::معمل"
    private(set) var posts: [Post] = []
    private(set) var loaded = false
    private(set) var loading = false
    private(set) var error: String?
    /// متى جاء آخرُ جوابٍ من الخادم (‎nil‎: ما هنا من القرص)
    private(set) var fetched: Date?
    /// 👎 محلّيّ فقط — لا يُرسل للخادم (كما في الموقع)
    var dislikes: Set<String> = []

    init(community: Community, key: String) {
        self.community = community
        self.key = key
        if let cached = DiskCache.load([Post].self, key: "posts.\(community.rawValue).\(key)") {
            posts = cached + DemoPosts.posts(key)
        }
        dislikes = Set(LocalPrefs.get("dislikes", as: [String].self) ?? [])
    }

    func load(force: Bool = false) async {
        if loading || (loaded && !force) { return }
        loading = true; defer { loading = false }
        do {
            let r: PostsResponse = try await APIClient.shared.json(.init(path: "/posts", query: [.init(name: "code", value: key)], community: community))
            posts = r.posts + DemoPosts.posts(key)
            loaded = true
            fetched = .now
            error = nil
            DiskCache.save(r.posts, key: "posts.\(community.rawValue).\(key)")
        } catch {
            self.error = (error as? LocalizedError)?.errorDescription
            loaded = !posts.isEmpty
        }
    }

    /// من الخادم ولا بدّ: إن كان جلبٌ جارٍ انتُظر ثمّ جُلب
    func reload() async {
        for _ in 0..<200 where loading { try? await Task.sleep(for: .milliseconds(50)) }
        await load(force: true)
    }

    enum Sort: String, CaseIterable, Identifiable { case best, newest
        var id: String { rawValue }
        var label: L10n.Pair { self == .best ? .init("الأفضل", "Best") : .init("الأحدث", "Newest") }
    }

    func posts(for tab: CourseTab, me: String?, sort: Sort = .best) -> [Post] {
        let secs = Set(tab.sections.map(\.rawValue))
        let xs = posts.filter { secs.contains($0.sec) && ($0.st == nil || $0.st == "pub" || $0.uid == me) }
        return xs.sorted { a, b in
            let am = a.uid != nil && a.uid == me, bm = b.uid != nil && b.uid == me
            if am != bm { return am }
            // مساهمات المعاينة (🧪) أوّلًا فلا تضيع بين الحقيقيّة
            let ad = a.id.hasPrefix("demo-"), bd = b.id.hasPrefix("demo-")
            if ad != bd { return ad }
            if a.isPinned != b.isPinned { return a.isPinned }
            switch sort {
            case .best:
                let na = net(a), nb = net(b)
                if na != nb { return na > nb }
                return (a.ts ?? 0) > (b.ts ?? 0)
            case .newest:
                return (a.ts ?? 0) > (b.ts ?? 0)
            }
        }
    }

    func net(_ p: Post) -> Int { (p.likes ?? 0) - (dislikes.contains(p.id) ? 1 : 0) }

    func count(_ tab: CourseTab, me: String?) -> Int { posts(for: tab, me: me).count }

    /// وجوه المساهمين تحت كل تبويب
    func faces(_ tab: CourseTab, me: String?) -> [PostAuthor] {
        var seen = Set<String>()
        return posts(for: tab, me: me).compactMap { p in
            let k = p.uid ?? p.id
            guard !seen.contains(k) else { return nil }
            seen.insert(k)
            return p.u ?? PostAuthor(name: nil, img: nil)
        }
    }

    var doctors: [DoctorGroup] { DoctorGroup.group(posts) }

    func mine(_ sec: PostSection, me: String?) -> Post? {
        guard let me else { return nil }
        return posts.first { $0.sec == sec.rawValue && $0.uid == me }
    }

    /// للفحص التلقائيّ (‎Rehearsal‎)
    func pretend(_ xs: [Post]) { posts = xs; loaded = true; fetched = .now }

    // MARK: التفاعل

    func toggleLike(_ post: Post) async throws {
        struct B: Encodable { let id: String }
        let r: LikeResponse = try await APIClient.shared.json(.init(method: .post, path: "/likes", body: APIClient.body(B(id: post.id)), community: community))
        if let i = posts.firstIndex(where: { $0.id == post.id }) {
            posts[i].likes = r.likes
            posts[i].liked = r.liked
        }
    }

    func toggleDislike(_ post: Post) {
        if dislikes.contains(post.id) { dislikes.remove(post.id) } else { dislikes.insert(post.id) }
        LocalPrefs.set("dislikes", Array(dislikes))
    }

    /// `PUT /posts` — مساهمةٌ واحدة لكل قسم. ٤٠٩ `duplicate` ⇐ أعد الجلب وتبنَّ معرّف الخادم.
    /// ‎`as`‎: معرّفُها إن لم تكن على الخادم بعد (نسخةُ الركن من مساهمةٍ معرّفُها مشتقٌّ من أصلها) · ‎`fresh`‎: يُجلب بعدها ما صار على الخادم
    @discardableResult
    func publish(sec: PostSection, data: JSONValue, visibility: PostVisibility, me: String, as given: String? = nil, fresh: Bool = true) async throws -> Post {
        let id = mine(sec, me: me)?.id ?? given ?? "p" + String(UInt64.random(in: 1...UInt64.max), radix: 36)
        struct B: Encodable { let id: String; let code: String; let sec: String; let data: JSONValue; let ts: Int64; let st: String }
        let body = B(id: id, code: key, sec: sec.rawValue, data: data, ts: Stamp.ms(), st: visibility.rawValue)
        do {
            let _: OKResponse = try await APIClient.shared.json(.init(method: .put, path: "/posts", body: APIClient.body(body), community: community))
        } catch let e as APIError where e.code == "duplicate" {
            await reload()
            throw e
        }
        if fresh { await reload() }
        return posts.first { $0.id == id } ?? Post(id: id, uid: me, code: key, sec: sec, data: data, st: visibility.rawValue)
    }

    func delete(_ post: Post) async throws {
        let _: OKResponse = try await APIClient.shared.json(.init(method: .delete, path: "/posts", query: [.init(name: "id", value: post.id)], community: community))
        posts.removeAll { $0.id == post.id }
    }

    func comments(for post: Post) async throws -> [Comment] {
        let r: CommentsResponse = try await APIClient.shared.json(.init(path: "/comments", query: [.init(name: "pid", value: post.id)], community: community))
        return r.comments
    }
}

/// خزانة متاجر المواد — حتى لا تُجلب مادةٌ مرّتين في الجلسة
@MainActor
final class CourseStoreCache {
    static let shared = CourseStoreCache()
    private var stores: [String: CourseStore] = [:]
    func store(_ community: Community, _ key: String) -> CourseStore {
        let k = community.rawValue + "|" + key
        if let s = stores[k] { return s }
        let s = CourseStore(community: community, key: key)
        stores[k] = s
        return s
    }
}


/// مساهماتٌ وهميّة للتجربة (إسلامي 111): في التطبيق وحده — لا تُرسل للموقع ولا يراها أحد غيرك.
/// تُطفأ بـ‎UserDefaults "demo.posts" = false‎ أو بحذف الملف
enum DemoPosts {
    nonisolated(unsafe) private static var memo: [Post]?
    static func posts(_ key: String) -> [Post] {
        guard key == "IAS 111", UserDefaults.standard.object(forKey: "demo.posts") as? Bool ?? true else { return [] }
        if let memo { return memo }
        guard let u = Bundle.app.url(forResource: "demo-IAS111", withExtension: "json"),
              let d = try? Data(contentsOf: u),
              let r = try? JSONDecoder().decode(PostsResponse.self, from: d) else { memo = []; return [] }
        memo = r.posts
        return r.posts
    }
}
