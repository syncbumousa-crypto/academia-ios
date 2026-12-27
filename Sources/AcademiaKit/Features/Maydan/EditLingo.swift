import SwiftUI

/// التحريرُ بلغات كما في الموقع: ما في حقلَي البطاقة لغتُها الآن، وغيرُها محفوظٌ جانبًا في ‎`L`‎ — فالتبديلُ مقايضةٌ لا تُضيع شيئًا.
/// والفارغُ بلغةٍ جديدة يُملأ آليًّا (`tr: ai`)، وأوّلُ حرفٍ يُكتب فيه يجعله نسختَك (`me`) فلا يُمسّ بعدها
enum LingoSwap {
    typealias Node = [String: JSONValue]

    static func text(_ v: JSONValue?) -> String { v?.string ?? "" }
    static func bare(_ v: JSONValue?) -> String { text(v).trimmingCharacters(in: .whitespacesAndNewlines) }

    static func card(_ n: inout Node, from: String, to: String) {
        var l = n["L"]?.object ?? [:]
        let f = text(n["f"]), b = text(n["b"])
        l[from] = f.isEmpty && b.isEmpty ? nil : .object(["f": .string(f), "b": .string(b)])
        let g = l[to]?.object ?? [:]
        n["f"] = .string(text(g["f"])); n["b"] = .string(text(g["b"]))
        l[to] = nil
        n["L"] = l.isEmpty ? nil : .object(l)
    }

    private static func side(_ o: inout Node, _ key: String, _ others: String, from: String, to: String) {
        var k = o[others]?.object ?? [:]
        k[from] = o[key]
        o[key] = k[to]
        k[to] = nil
        o[others] = k.isEmpty ? nil : .object(k)
    }

    /// المجلدُ (أو الجذر): ترويساتُه ثمّ ما فيه
    static func holder(_ o: inout Node, _ kids: String, from base: String, to: String) {
        if base != to {
            if o["kth"] != nil || o["kthL"] != nil { side(&o, "kth", "kthL", from: base, to: to) }
            if let xs = o["kx"]?.array {
                o["kx"] = .array(xs.map { x in
                    guard var h = x.object else { return x }
                    side(&h, "c", "cL", from: base, to: to)
                    return .object(h)
                })
            }
        }
        guard let ns = o[kids]?.array else { return }
        o[kids] = .array(ns.map { n in
            guard var x = n.object else { return n }
            if x["t"]?.string == "c" {
                let was = x["ln"]?.string ?? base
                x["ln"] = nil
                if was != to { card(&x, from: was, to: to) }
            } else if x["ch"] != nil { holder(&x, "ch", from: base, to: to) }
            return .object(x)
        })
    }

    /// من أين تُترجم خانةٌ إلى لغتها الآن
    static func origin(_ n: Node, _ f: String, _ cur: String) -> String? {
        let l = n["L"]?.object ?? [:]
        if let s = n["tr"]?["\(cur).\(f)"]?["src"]?.string, !bare(l[s]?[f]).isEmpty { return s }
        return l.keys.sorted().first { $0 != cur && !bare(l[$0]?[f]).isEmpty }
    }

    /// كُتب في الخانة بيده
    static func touched(_ n: inout Node, _ f: String, _ cur: String) {
        let k = "\(cur).\(f)"
        var t = n["tr"]?.object ?? [:]
        if var m = t[k]?.object {
            guard m["s"]?.string == "ai" else { return }
            m["s"] = .string("me")
            t[k] = .object(m)
        } else {
            guard !bare(n[f]).isEmpty, let s = origin(n, f, cur) else { return }
            t[k] = .object(["s": .string("me"), "src": .string(s), "o": .string(bare(n["L"]?[s]?[f]))])
        }
        n["tr"] = .object(t)
    }
}

extension MaydanDraft {
    var written: String { DeckLingo.base(state.entry.pack) }

    /// يُحوَّل الملخّصُ كلُّه إلى هذه اللغة، أو صفٌّ وحدَه — ثمّ يُملأ ما لم يُكتب بها
    func speak(_ to: String, only: String? = nil) {
        let base = written
        var c = cards
        c["ln"] = .string(base)
        if let only {
            var changed = false
            c["deck"] = .array(NodeTree.update(only, nodes(.summary)) { n in
                let was = n["ln"]?.string ?? base
                guard n["t"]?.string == "c", was != to else { return }
                LingoSwap.card(&n, from: was, to: to)
                n["ln"] = to == base ? nil : .string(to)
                changed = true
            })
            guard changed else { return }
        } else {
            LingoSwap.holder(&c, "deck", from: base, to: to)
            c["ln"] = .string(to)
            guard c != cards else { return }
        }
        state.cell = nil
        commit(c, films, key: "")
        Task { await fillTongue() }
    }

    /// كلُّ خانةٍ فارغةٍ كُتبت بلغةٍ أخرى، وكلُّ آليّةٍ تغيّر أصلُها
    private func gaps() -> [(id: String, field: String, cur: String, src: String, text: String)] {
        let base = written
        var out: [(id: String, field: String, cur: String, src: String, text: String)] = []
        NodeTree.each(nodes(.summary)) { x in
            guard let n = x.object, n["t"]?.string == "c", let id = n["id"]?.string else { return }
            let cur = n["ln"]?.string ?? base
            for f in ["f", "b"] {
                guard let s = LingoSwap.origin(n, f, cur) else { continue }
                let text = LingoSwap.bare(n["L"]?[s]?[f]), m = n["tr"]?["\(cur).\(f)"]
                let old = m?["s"]?.string == "ai" && LingoSwap.bare(m?["o"]) != text
                if LingoSwap.bare(n[f]).isEmpty || old { out.append((id, f, cur, s, text)) }
            }
        }
        return out
    }

    func fillTongue() async {
        let xs = gaps()
        guard !xs.isEmpty, !translating else { return }
        translating = true
        defer { translating = false }
        var got: [String: [String: String]] = [:]
        for to in Set(xs.map(\.cur)) {
            // ما لا كلامَ فيه أو كُتب بها أصلًا يُنقل كما هو
            var words: [String: String] = [:], ask: [String] = []
            for x in xs where x.cur == to { if let l = Langs.detect(x.text), l != to { ask.append(x.text) } else { words[x.text] = x.text } }
            words.merge(await Translator.shared.all(ask, to: to, .draft(key), community)) { a, _ in a }
            got[to] = words
        }
        let base = written
        var ns = nodes(.summary), any = false
        for x in xs {
            guard let t = got[x.cur]?[x.text] else { continue }
            ns = NodeTree.update(x.id, ns) { n in
                // بدّل اللغةَ أو كتب بيده في الأثناء
                guard (n["ln"]?.string ?? base) == x.cur else { return }
                let k = "\(x.cur).\(x.field)"
                var m = n["tr"]?.object ?? [:]
                guard LingoSwap.bare(n[x.field]).isEmpty || m[k]?["s"]?.string == "ai" else { return }
                n[x.field] = .string(t)
                m[k] = .object(["s": .string("ai"), "src": .string(x.src), "o": .string(x.text)])
                n["tr"] = .object(m)
                any = true
            }
        }
        if any { withAnimation(Motion.morph) { put(.summary, ns, key: "tongue") } }
    }
}
