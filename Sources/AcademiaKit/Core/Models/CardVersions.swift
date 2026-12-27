import Foundation

/// نسخُ البطاقة كما يحفظها الموقع: لكلّ نسخةٍ سجلٌّ بنصّها في `hist`، و`v` رقمُ ما في يد صاحبها،
/// و`pend` أنّ ما في يده لم يُنزل بعد، و`pv` ما عند الناس
enum CardVersions {
    typealias Node = [String: JSONValue]

    struct Row: Identifiable, Hashable, Sendable {
        var version: Int
        var front = ""
        var back = ""
        /// بالمللي ثانية (٠: لا يُعرف)
        var at: Double = 0
        var published = true
        /// سقط نصُّها من السجلّ وبقي رقمُها
        var gone = false
        var id: Int { version }
    }

    /// السجلُّ لا ينمو أبدًا: ما فوق هذا يسقط نصُّ أقدمه
    private static let most = 15

    static func current(_ n: Node) -> Int { max(1, n["v"]?.int ?? 1) }
    static func isDraft(_ n: Node) -> Bool { n["pend"]?.bool == true }
    /// ما عند الناس — صفرٌ إن لم تصلهم بعد
    static func live(_ n: Node) -> Int { isDraft(n) ? n["pv"]?.int ?? 0 : n["v"]?.int ?? 0 }

    private static func records(_ n: Node) -> [JSONValue] { n["hist"]?.array ?? [] }
    private static func record(_ n: Node, _ v: Int) -> JSONValue? { records(n).first { $0["v"]?.int == v } }
    static func top(_ n: Node) -> Int { records(n).reduce(n["v"]?.int ?? 0) { max($0, $1["v"]?.int ?? 0) } }

    private static func push(_ n: inout Node, _ r: Node) {
        var h = records(n)
        h.append(.object(r))
        let full = h.indices.filter { h[$0]["gone"]?.bool != true }
        if full.count > most {
            for i in full.prefix(full.count - most) {
                guard var o = h[i].object else { continue }
                o["f"] = nil; o["b"] = nil; o["gone"] = .bool(true)
                h[i] = .object(o)
            }
        }
        n["hist"] = .array(h)
    }

    /// نصُّ ما في اليد يُودَع في سجلّ نسخته
    private static func stow(_ n: inout Node) {
        let cur = n["v"]?.int ?? 1
        guard cur >= 1 else { return }
        let draft = isDraft(n)
        var h = records(n)
        if let i = h.firstIndex(where: { $0["v"]?.int == cur }), var r = h[i].object {
            r["f"] = n["f"]; r["b"] = n["b"]
            if !draft { r["pub"] = .bool(true) }
            h[i] = .object(r)
            n["hist"] = .array(h)
        } else {
            push(&n, ["v": .number(Double(cur)), "f": n["f"] ?? .string(""), "b": n["b"] ?? .string(""), "ts": .number(time(n)), "pub": .bool(!draft)])
        }
    }
    private static func time(_ n: Node) -> Double {
        for k in [isDraft(n) ? "dt" : "pt", "ct"] { if let t = n[k]?.double, t > 0 { return t } }
        return 0
    }

    /// يُنزل ما كُتب: تُقطع له نسخةٌ جديدة من القائمة ثمّ تُنشر — ومسوّدةٌ في يده من قبلُ تُنزل بعينها
    static func land(_ old: Node, _ new: Node, at now: Double) -> Node {
        var n = new
        if !isDraft(old) {
            n["f"] = old["f"]; n["b"] = old["b"]
            stow(&n)
            let v = top(n) + 1
            n["pv"] = .number(Double(live(old)))
            n["v"] = .number(Double(v))
            n["pend"] = .bool(true)
            n["dt"] = .number(now)
            push(&n, ["v": .number(Double(v)), "f": new["f"] ?? .string(""), "b": new["b"] ?? .string(""), "ts": .number(now), "pub": .bool(false)])
            n["f"] = new["f"]; n["b"] = new["b"]
        }
        n["v"] = .number(Double(current(n)))
        n["pend"] = .bool(false)
        n["pt"] = .number(now)
        stow(&n)
        var h = records(n)
        if let i = h.firstIndex(where: { $0["v"]?.int == current(n) }), var r = h[i].object {
            r["ts"] = .number(now)
            h[i] = .object(r)
            n["hist"] = .array(h)
        }
        return n
    }

    /// الرجوعُ إلى نسخةٍ مضت: تعود هي بعينها ورقمِها وتاريخِها، ويبقى ما بعدها في السجلّ
    static func back(_ n: Node, to v: Int) -> Node? {
        guard let r = record(n, v), r["gone"]?.bool != true else { return nil }
        var o = n
        stow(&o)
        o["f"] = r["f"] ?? .string("")
        o["b"] = r["b"] ?? .string("")
        o["v"] = .number(Double(v))
        let draft = r["pub"]?.bool == false
        o["pend"] = .bool(draft)
        if !draft, let t = r["ts"]?.double, t > 0 { o["pt"] = .number(t) }
        return o
    }

    /// نسخُها كما وقعت، أحدثُها أوّلًا
    static func rows(_ n: Node) -> [Row] {
        var by: [Int: Row] = [:]
        for r in records(n) {
            guard let v = r["v"]?.int else { continue }
            by[v] = Row(version: v, front: r["f"]?.string ?? "", back: r["b"]?.string ?? "", at: r["ts"]?.double ?? 0, published: r["pub"]?.bool != false, gone: r["gone"]?.bool == true)
        }
        let cur = current(n)
        if by[cur] == nil { by[cur] = Row(version: cur, front: n["f"]?.string ?? "", back: n["b"]?.string ?? "", at: time(n), published: !isDraft(n)) }
        return by.values.sorted { $0.version > $1.version }
    }

    /// ما يقرؤه الناسُ من البنك: نصُّ المنشورة من سجلّها لا المسوّدة، وما لم يُنشر قطُّ لا يُعرض
    static func published(_ j: JSONValue?) -> JSONValue? {
        guard let a = j?.array, drafted(a) else { return j }
        return .array(a.compactMap(shown))
    }
    private static func drafted(_ a: [JSONValue]) -> Bool {
        a.contains { x in
            if let ch = x["ch"]?.array { return drafted(ch) }
            return x["pend"]?.bool == true
        }
    }
    private static func shown(_ x: JSONValue) -> JSONValue? {
        guard var o = x.object else { return x }
        if let ch = o["ch"]?.array { o["ch"] = .array(ch.compactMap(shown)); return .object(o) }
        guard isDraft(o), o["t"]?.string != "f" else { return x }
        let v = live(o)
        guard v > 0 else { return nil }
        let r = record(o, v)
        o["f"] = r?["f"] ?? .string("")
        o["b"] = r?["b"] ?? .string("")
        return .object(o)
    }

    /// متنُ البطاقة وهيئتُها بلا هويّتها وسجلّها وكلام الناس فيها: هو ما يُنسخ ويُكرَّر
    static let body = ["t", "ctype", "f", "b", "ok", "lang"]
}
