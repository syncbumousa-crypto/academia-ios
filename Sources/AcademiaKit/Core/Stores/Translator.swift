import Foundation
import Observation

/// محرّكُ الترجمة كما في الموقع: يُطلب النصُّ بمرجعه (مساهمتُه أو مسوّدتُه)، والطلباتُ تُجمع دفعةً، والمترجَمُ يبقى على الجهاز
@MainActor
@Observable
final class Translator {
    static let shared = Translator()
    /// يُكتب مكانَ ما ينتظر ترجمتَه: يُرسم سطرين لامعين
    nonisolated static let pending = "\u{2063}\u{29D7}\u{2063}"

    enum Answer: Equatable { case text(String), waiting, none }
    /// أين النصّ: في مساهمةٍ منشورة، أو في مسوّدة صاحبها
    enum Source: Hashable { case post(String), draft(String)
        var json: JSONValue {
            switch self {
            case .post(let id): return .object(["k": .string("p"), "id": .string(id)])
            case .draft(let code): return .object(["k": .string("d"), "code": .string(code)])
            }
        }
    }
    private struct Item { let key: String, text: String, to: String; let source: Source; let community: Community }

    /// يزيد كلّما وصلت ترجمة: من سأل وانتظر يُرسم من جديد
    private(set) var rev = 0
    @ObservationIgnored private var done: [String: String]
    @ObservationIgnored private var order: [String]
    @ObservationIgnored private var failed: Set<String> = []
    @ObservationIgnored private var waiting: Set<String> = []
    @ObservationIgnored private var queue: [Item] = []
    @ObservationIgnored private var timer: Task<Void, Never>?
    private struct Saved: Codable, Sendable { var k: [String]; var v: [String] }

    private init() {
        let s = DiskCache.load(Saved.self, key: "trc") ?? Saved(k: [], v: [])
        order = s.k
        done = Dictionary(zip(s.k, s.v), uniquingKeysWith: { _, b in b })
    }

    private static func key(_ t: String, _ to: String) -> String { to + "|" + t }

    /// جوابٌ حاضرٌ من الذاكرة، أو يُطلب ويُنتظر، أو لا ترجمةَ له فيبقى أصلُه
    func ask(_ text: String, to: String, _ source: Source, _ community: Community) -> Answer {
        _ = rev
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines), k = Self.key(t, to)
        if let d = done[k] { return .text(d) }
        if t.isEmpty || failed.contains(k) { return .none }
        if waiting.insert(k).inserted {
            queue.append(Item(key: k, text: t, to: to, source: source, community: community))
            if timer == nil {
                timer = Task {
                    try? await Task.sleep(for: .milliseconds(60))
                    timer = nil
                    await flush()
                }
            }
        }
        return .waiting
    }

    /// دفعةٌ تُنتظر كلُّها: النصُّ وترجمتُه — وما تعذّر لا يُذكر
    func all(_ texts: [String], to: String, _ source: Source, _ community: Community) async -> [String: String] {
        let xs = Set(texts).filter { done[Self.key($0, to)] == nil }.map { Item(key: Self.key($0, to), text: $0, to: to, source: source, community: community) }
        var i = 0
        while i < xs.count { await send(Array(xs[i..<min(xs.count, i + 60)])); i += 60 }
        if !xs.isEmpty { keep() }
        var out: [String: String] = [:]
        for t in texts { if let d = done[Self.key(t, to)] { out[t] = d } }
        return out
    }

    /// ما تعذّر يُطلب من جديد متى اختيرت اللغةُ ثانيةً
    func retry() { failed = [] }

    private func flush() async {
        let xs = queue
        queue = []
        var groups: [String: [Item]] = [:]
        for x in xs { groups[x.to + "|" + x.community.rawValue, default: []].append(x) }
        for g in groups.values {
            var i = 0
            while i < g.count {
                await send(Array(g[i..<min(g.count, i + 60)]))
                i += 60
            }
        }
        keep()
    }

    private func send(_ all: [Item]) async {
        // العيّناتُ ليست عند الخادم: ترجمتُها معها
        var xs: [Item] = []
        for x in all {
            guard case .post(let id) = x.source, DemoPosts.owns(id) else { xs.append(x); continue }
            waiting.remove(x.key)
            if let t = DemoPosts.translate(x.text, to: x.to) { if done[x.key] == nil { order.append(x.key) }; done[x.key] = t } else { failed.insert(x.key) }
        }
        guard !xs.isEmpty else { rev += 1; return }
        struct Out: Decodable { let t: String?; let st: String? }
        struct Reply: Decodable { let out: [Out]? }
        let items: [JSONValue] = xs.map { .object(["t": .string($0.text), "ref": $0.source.json]) }
        let body: JSONValue = .object(["tgt": .string(xs[0].to), "items": .array(items)])
        let r: Reply? = try? await APIClient.shared.json(.init(method: .post, path: "/tr", body: APIClient.body(body), community: xs[0].community))
        let out = r?.out ?? []
        for (i, x) in xs.enumerated() {
            waiting.remove(x.key)
            if out.indices.contains(i), out[i].st == "ai", let t = out[i].t, !t.isEmpty { done[x.key] = t; order.append(x.key) }
            else { failed.insert(x.key) }
        }
        rev += 1
    }

    private func keep() {
        if order.count > 3000 {
            for k in order.prefix(order.count - 3000) { done[k] = nil }
            order.removeFirst(order.count - 3000)
        }
        let s = Saved(k: order, v: order.map { done[$0] ?? "" })
        Task.detached(priority: .utility) { DiskCache.save(s, key: "trc") }
    }
}
