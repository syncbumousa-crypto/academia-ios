import Foundation

/// عيّناتُ التجربة (إسلامي 111 ومحاسبة 301): ملفٌّ داخل التطبيق بصيغة رد الخادم. لا تُكتب في القاعدة ولا يراها أحد غيرك،
/// وما يُفعل بها (إعجابٌ وتعليقٌ ومذاكرة) يبقى على الجهاز.
/// تُطفأ بـ‎UserDefaults "demo.posts" = false‎ أو بحذف الملف
@MainActor
enum DemoPosts {
    private struct File: Decodable, Sendable { var base: Int64?; var posts: [Post]; var tr: [String: [String: String]]? }
    private static let files = ["IAS 111": "demo-IAS111", "ACCT 301": "demo-ACCT301"]
    private static var memo: [String: [Post]] = [:]
    private static var reading: [String: Task<File?, Never>] = [:]
    /// ترجماتُ العيّنات (اللغة ⇐ النصّ ⇐ ترجمتُه): الخادمُ لا يترجم إلّا ما عنده. وما لا ترجمةَ له هنا تتعذّر ترجمتُه
    private static var translations: [String: [String: String]] = [:]
    static func translate(_ text: String, to: String) -> String? { translations[to]?[text] }

    nonisolated static func owns(_ id: String?) -> Bool { id?.hasPrefix("demo-") == true }

    /// ما قُرئ منها، بلا انتظار
    static func ready(_ key: String) -> [Post] { memo[key] ?? [] }

    static func load(_ key: String) async -> [Post] {
        guard let name = files[key], UserDefaults.standard.object(forKey: "demo.posts") as? Bool ?? true else { return [] }
        if let hit = memo[key] { return hit }
        let job = reading[key] ?? Task.detached(priority: .userInitiated) { read(name) }
        reading[key] = job
        let f = await job.value
        if memo[key] == nil {
            memo[key] = f?.posts ?? []
            translations.merge(f?.tr ?? [:]) { $0.merging($1) { _, b in b } }
        }
        return memo[key] ?? []
    }

    static func keep(_ post: Post, _ key: String) {
        guard let i = memo[key]?.firstIndex(where: { $0.id == post.id }) else { return }
        memo[key]?[i] = post
    }

    nonisolated private static func read(_ name: String) -> File? {
        guard let u = Bundle.app.url(forResource: name, withExtension: "json"), let d = try? Data(contentsOf: u),
              var f = try? JSONDecoder().decode(File.self, from: d) else { return nil }
        // كُتبت في يومٍ بعينه: تُزاح تواريخُها معه فيبقى «اليوم» و«أمس» كما هما
        guard let base = f.base else { return f }
        let by = Stamp.ms() - base
        for i in f.posts.indices {
            f.posts[i].ts = f.posts[i].ts.map { $0 + by }
            f.posts[i].data = f.posts[i].data.map { moved($0, Double(by)) }
        }
        return f
    }

    /// تواريخُ المتن (تعليقٌ ونسخةٌ وتنبيه) تتحرّك معه، إلّا تاريخَ كتابة المنقول في أصله
    nonisolated private static func moved(_ v: JSONValue, _ by: Double) -> JSONValue {
        switch v {
        case .array(let xs): return .array(xs.map { moved($0, by) })
        case .object(let o):
            var out = o
            for (k, x) in o where k != "imp" {
                if case .number(let n) = x, n > 1e12, ["ts", "at", "pt", "dt"].contains(k) { out[k] = .number(n + by) } else { out[k] = moved(x, by) }
            }
            return .object(out)
        default: return v
        }
    }

    /// تعليقاتُ العيّنة مكتوبةٌ في متنها (‎cm‎) كما في الموقع
    static func comments(_ postID: String) -> [Comment] {
        guard let p = memo.values.joined().first(where: { $0.id == postID }) else { return [] }
        var out: [Comment] = []
        func add(_ c: JSONValue, _ nid: String, _ parent: String?) {
            guard let id = c["id"]?.string, let text = c["x"]?.string else { return }
            out.append(Comment(id: id, nid: nid, parent: parent, txt: text, ts: c["ts"]?.double.map { FlexInt(Int64($0)) },
                               name: c["u"]?["name"]?.string, img: c["u"]?["img"]?.string, lk: c["lk"], mine: c["liked"]))
            for r in c["rp"]?.array ?? [] { add(r, nid, id) }
        }
        func walk(_ xs: JSONValue?) {
            for n in xs?.array ?? [] {
                if let id = n["id"]?.string { for c in n["cm"]?.array ?? [] { add(c, id, nil) } }
                walk(n["ch"])
            }
        }
        walk(p.data?["deck"]); walk(p.data?["qb"])
        return out
    }
}
