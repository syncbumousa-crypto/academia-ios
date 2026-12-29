import Foundation

/// كلامُ المساهمة بتنسيقه (وصفُ المادة، والانطباعُ عن الدكتور، وملاحظةُ الدرجات، ووصفُ المصادر) كما يعرضه الموقع:
/// وسومُ ‎sanitizeRich‎ وحدَها (عريضٌ ومائلٌ وتحته خطّ، وقائمةٌ وسطر)، وما لم يُنسَّق فعلاماتُه باليد: ‎**عريض**‎ و‎_مائل_‎ (‎mdLite‎)
struct PeekText: Hashable, Sendable {
    struct Run: Hashable, Sendable {
        var text: String
        var bold = false
        var italic = false
        var underline = false
        func same(_ r: Run) -> Bool { bold == r.bold && italic == r.italic && underline == r.underline }
    }
    /// أسطرٌ متتابعةٌ، أو بندٌ في قائمة
    struct Para: Hashable, Sendable {
        var runs: [Run]
        var marker: String? = nil
        var level = 0
        var plain: String { runs.map(\.text).joined() }
    }
    var paras: [Para] = []
    /// سؤالُ المنقول من محادثة: كلامُ غير الكاتب، فيُرسم اقتباسًا فوق كلامه (‎impQ‎)
    var quote: String? = nil

    var isEmpty: Bool { paras.isEmpty }
    var plain: String { paras.map { ($0.marker.map { $0 + " " } ?? "") + $0.plain }.joined(separator: "\n") }
    var count: Int { paras.reduce(0) { $0 + $1.runs.reduce(0) { $0 + $1.text.count } } }
    /// يميّز ما اتّفق كلامُه واختلف تنسيقُه
    var key: String {
        paras.map { p in "\(p.marker ?? "")\u{1}\(p.level)" + p.runs.map { "\u{2}\($0.bold ? 1 : 0)\($0.italic ? 1 : 0)\($0.underline ? 1 : 0)" + $0.text }.joined() }.joined(separator: "\u{3}")
    }

    init() {}
    init(plain: String) { if !plain.isEmpty { paras = [Para(runs: [Run(text: plain)])] } }

    // MARK: القراءة

    private final class Box { let t: PeekText; init(_ t: PeekText) { self.t = t } }
    private nonisolated(unsafe) static let cache: NSCache<NSString, Box> = { let c = NSCache<NSString, Box>(); c.countLimit = 600; return c }()

    /// المنسَّقُ إن كُتب، وإلّا المجرّدُ بعلاماته
    static func of(html: String?, plain: String?) -> PeekText {
        let rich = html.flatMap { $0.isEmpty ? nil : $0 }
        guard let src = rich ?? plain, !src.isEmpty else { return PeekText() }
        let k = ((rich == nil ? "p" : "h") + src) as NSString
        if let hit = cache.object(forKey: k) { return hit.t }
        var p = Parser(rich ?? marked(src))
        let t = p.run()
        cache.setObject(Box(t), forKey: k)
        return t
    }

    /// ‎mdLite‎: تُحوَّل العلاماتُ المكتملةُ وحدَها، وما بقي منها مفردًا يُمحى
    private static func marked(_ t: String) -> String {
        var h = t.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;")
        if h.contains("**") {
            h = h.replacingOccurrences(of: #"\*\*([^*\n]+?)\*\*"#, with: "<b>$1</b>", options: .regularExpression).replacingOccurrences(of: "**", with: "")
        }
        if h.contains("_") {
            h = h.replacingOccurrences(of: #"(^|[\s(])_([^_\n]+?)_(?=[\s.,؛،!?)]|$)"#, with: "$1<i>$2</i>", options: .regularExpression)
        }
        return h
    }

    private struct Parser {
        let s: [Character]
        var i = 0
        var out: [Para] = []
        var runs: [Run] = []
        var buf = ""
        var bold = 0, italic = 0, under = 0
        var lists: [(ordered: Bool, n: Int)] = []
        var marker: String?
        var quote: String?

        init(_ html: String) { s = Array(html) }

        mutating func run() -> PeekText {
            while i < s.count {
                let c = s[i]
                if c == "<" { tag() }
                else if c == "&" { entity() }
                else if c == "\u{2063}" { quoted() }
                else if c == "\u{200B}" || c == "\r" { i += 1 }
                // المتصفّحُ يضمّ المسافاتِ المتتابعة (وما بقي منها حيث نُزع ملفّ)
                else if c == " ", (buf.last ?? runs.last?.text.last) == " " { i += 1 }
                else { buf.append(c); i += 1 }
            }
            block()
            var t = PeekText()
            t.paras = out
            t.quote = quote
            return t
        }

        /// «↩ السؤال» بين علامتين لا تُرَيان، وقد تقطع الثانيةَ نهايةُ النصّ
        mutating func quoted() {
            var j = i + 1
            var q = ""
            while j < s.count, s[j] != "\u{2063}", s[j] != "<" { q.append(s[j]); j += 1 }
            if j < s.count, s[j] == "\u{2063}" { j += 1 }
            if j < s.count, s[j] == "\n" { j += 1 }
            else if j + 3 < s.count, String(s[j...(j + 3)]).lowercased() == "<br>" { j += 4 }
            i = j
            if q.hasPrefix("↩") { q.removeFirst() }
            q = q.trimmingCharacters(in: .whitespacesAndNewlines)
            if !q.isEmpty { quote = quote.map { $0 + "\n" + q } ?? q }
        }

        mutating func flush() {
            guard !buf.isEmpty else { return }
            let r = Run(text: buf, bold: bold > 0, italic: italic > 0, underline: under > 0)
            if let l = runs.last, l.same(r) { runs[runs.count - 1].text += buf } else { runs.append(r) }
            buf = ""
        }

        /// تُختم الفقرة: بندُ القائمة بعلامته، وما سواه سطرٌ يلي ما قبله
        mutating func block() {
            flush()
            while let l = runs.last, l.text.allSatisfy(\.isWhitespace) { runs.removeLast() }
            while let f = runs.first, f.text.allSatisfy(\.isWhitespace) { runs.removeFirst() }
            defer { runs = [] }
            guard !runs.isEmpty else { return }
            runs[0].text = String(runs[0].text.drop(while: \.isWhitespace))
            while let l = runs[runs.count - 1].text.last, l.isWhitespace { runs[runs.count - 1].text.removeLast() }
            if marker == nil, lists.isEmpty, var p = out.last, p.marker == nil {
                p.runs[p.runs.count - 1].text += "\n"
                p.runs += runs
                out[out.count - 1] = p
            } else {
                out.append(Para(runs: runs, marker: marker, level: max(0, lists.count - 1)))
            }
            marker = nil
        }

        /// سطرٌ فارغٌ مكتوبٌ (‎<div><br></div>‎) يبقى سطرًا
        mutating func breakLine() {
            flush()
            if runs.isEmpty {
                guard marker == nil, let p = out.last, p.marker == nil else { return }
                out[out.count - 1].runs[p.runs.count - 1].text += "\n"
            } else { buf.append("\n") }
        }

        mutating func tag() {
            var j = i + 1
            var q: Character?
            while j < s.count {
                let c = s[j]
                if let k = q { if c == k { q = nil } } else if c == "\"" || c == "'" { q = c } else if c == ">" { break }
                j += 1
            }
            guard j < s.count else { buf.append(s[i]); i += 1; return }
            let raw = String(s[(i + 1)..<j]), close = raw.hasPrefix("/")
            guard close || raw.first?.isLetter == true || raw.first == "!" else { buf.append(s[i]); i += 1; return }
            i = j + 1
            let name = (close ? String(raw.dropFirst()) : raw).prefix { $0.isLetter }.lowercased()
            let by = close ? -1 : 1
            switch name {
            case "b", "strong": flush(); bold = max(0, bold + by)
            case "i", "em": flush(); italic = max(0, italic + by)
            case "u": flush(); under = max(0, under + by)
            case "br": breakLine()
            case "div", "p": block()
            case "ul", "ol":
                block()
                if close { _ = lists.popLast() } else { lists.append((name == "ol", 0)) }
            case "li":
                block()
                marker = nil
                if !close {
                    if lists.isEmpty { lists.append((false, 0)) }
                    lists[lists.count - 1].n += 1
                    marker = lists[lists.count - 1].ordered ? "\(lists[lists.count - 1].n)." : "•"
                }
            // شريحةُ ملفّ: مكانُه الكبسولةُ لا الكلام
            case "span" where !close && raw.contains("data-fid"): skipSpan()
            default: break
            }
        }

        mutating func skipSpan() {
            var depth = 1
            while i < s.count, depth > 0 {
                guard s[i] == "<" else { i += 1; continue }
                var j = i + 1
                while j < s.count, s[j] != ">" { j += 1 }
                let raw = String(s[(i + 1)..<min(j, s.count)]).lowercased()
                if raw.hasPrefix("/span") { depth -= 1 } else if raw.hasPrefix("span") { depth += 1 }
                i = min(j + 1, s.count)
            }
        }

        mutating func entity() {
            let known: [String: Character] = ["nbsp": "\u{00A0}", "amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'"]
            var j = i + 1
            var name = ""
            while j < s.count, name.count < 10, s[j].isLetter || s[j].isNumber || s[j] == "#" { name.append(s[j]); j += 1 }
            guard j < s.count, s[j] == ";" else { buf.append("&"); i += 1; return }
            if let c = known[name] { buf.append(c) }
            else if name.hasPrefix("#") {
                let d = name.dropFirst().lowercased()
                if let v = d.hasPrefix("x") ? UInt32(d.dropFirst(), radix: 16) : UInt32(d), let u = Unicode.Scalar(v) { buf.unicodeScalars.append(u) }
            } else { buf += "&" + name + ";" }
            i = j + 1
        }
    }

    // MARK: القصّ

    /// في المطويّ وحده: الأسطرُ الفارغةُ لا تأكل السطرين، والأسطرُ المكتوبةُ تبقى أسطرًا
    var squeezed: PeekText {
        var t = self
        t.paras = paras.compactMap { p in
            guard p.plain.contains("\n") else { return p }
            var q = p
            var line = 0, blank = true      // الموضعُ في السطر، وهل ما مضى منه فراغ
            for k in q.runs.indices {
                var out = ""
                for c in q.runs[k].text {
                    if c == "\n" {
                        if line > 0 && !blank { out.append(c) }
                        line = 0; blank = true
                    } else {
                        if blank && c.isWhitespace { continue }
                        blank = false; line += 1; out.append(c)
                    }
                }
                q.runs[k].text = out
            }
            q.runs.removeAll { $0.text.isEmpty }
            return q.runs.isEmpty ? nil : q
        }
        return t
    }

    /// أوّلُه بعددٍ من الحروف، بلا فراغٍ في آخره
    func prefix(_ n: Int) -> PeekText {
        var t = self, left = n
        t.paras = []
        for p in paras where left > 0 {
            var q = p
            q.runs = []
            for r in p.runs where left > 0 {
                var x = r
                x.text = String(r.text.prefix(left))
                left -= r.text.count
                q.runs.append(x)
            }
            t.paras.append(q)
        }
        guard var last = t.paras.last else { return t }
        while let r = last.runs.last {
            let cut = String(r.text.reversed().drop(while: \.isWhitespace).reversed())
            if cut.isEmpty { last.runs.removeLast(); continue }
            last.runs[last.runs.count - 1].text = cut
            break
        }
        if last.runs.isEmpty { t.paras.removeLast() } else { t.paras[t.paras.count - 1] = last }
        return t
    }

    /// يُلصق بآخره («…»)، وعلامةُ الوقف قبلها تسقط
    func ending(_ s: String) -> PeekText {
        var t = self
        if let p = t.paras.indices.last, let r = t.paras[p].runs.indices.last {
            while t.paras[p].runs[r].text.count > 1, let c = t.paras[p].runs[r].text.last, ".،,؛;:".contains(c) { t.paras[p].runs[r].text.removeLast() }
        }
        guard let p = t.paras.indices.last, let r = t.paras[p].runs.indices.last else { return t }
        if t.paras[p].runs[r].underline || t.paras[p].runs[r].italic || t.paras[p].runs[r].bold { t.paras[p].runs.append(Run(text: s)) } else { t.paras[p].runs[r].text += s }
        return t
    }

    /// نهاياتُ كلماته: عددُ الحروف حتّى آخر كلّ كلمةٍ وما بعدها من فراغ
    var wordEnds: [Int] {
        var out: [Int] = [], n = 0
        for p in paras {
            var gap = false
            for c in p.plain {
                let ws = c.isWhitespace
                if gap && !ws { out.append(n) }
                gap = ws
                n += 1
            }
            out.append(n)
        }
        return out
    }
}
