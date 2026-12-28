import SwiftUI

/// متنُ البطاقة (HTML الموقع: فقراتٌ وقوائمُ وغامقٌ وصورٌ وفراغات) مفكوكًا إلى قطعٍ تُرسم رسمًا أصيلًا —
/// فجدولٌ من مئة مفهومٍ أو لوحةٌ منها لا تحمل مئةَ صفحة ويب
struct RichDoc: Hashable, Sendable {
    struct Run: Hashable, Sendable {
        var text: String
        var bold = false
        var italic = false
        var underline = false
        var link: String? = nil
        /// رقمُ الفراغ إن كان جوابًا مخفيًّا (`{{c1::…}}`)، وتلميحُه إن كُتب
        var cloze: Int? = nil
        var hint: String? = nil
        /// لونٌ كُتب في المتن
        var ink: UInt32? = nil
        var mark: UInt32? = nil
        /// لونٌ من لوحة الموقع باسمه (‎cdi-red‎ حبرًا و‎cdh-red‎ تظليلًا): قيمتُه تتبع الجلد
        var inkName: String? = nil
        var markName: String? = nil
        var small = false
    }
    struct Box: Hashable, Sendable {
        var index: Int; var left: Double; var top: Double; var width: Double; var height: Double
        var oval = false
        /// ثابتٌ يبقى ساترًا بعد الجواب
        var fixed = false
        var fill: UInt32? = nil
    }
    enum Block: Hashable, Sendable {
        case text([Run], marker: String?, level: Int)
        case image(String, [Box])
        case rule
    }
    var blocks: [Block] = []

    var isEmpty: Bool { blocks.isEmpty }
    var hasImage: Bool { blocks.contains { if case .image = $0 { return true }; return false } }

    /// أرقامُ فراغاته، وأرقامُ أقنعته التي يُسأل عنها: ما اشترك في رقمٍ وجهٌ واحد
    var clozes: Set<Int> { Set(blocks.flatMap { b -> [Int] in if case .text(let xs, _, _) = b { return xs.compactMap(\.cloze) }; return [] }) }
    var masks: Set<Int> { Set(blocks.flatMap { b -> [Int] in if case .image(_, let xs) = b { return xs.filter { !$0.fixed }.map(\.index) }; return [] }) }

    // MARK: الفكّ

    private nonisolated(unsafe) static let cache: NSCache<NSString, Holder> = { let c = NSCache<NSString, Holder>(); c.countLimit = 1200; return c }()
    private final class Holder { let doc: RichDoc; init(_ d: RichDoc) { doc = d } }

    static func of(_ html: String) -> RichDoc {
        if let h = cache.object(forKey: html as NSString) { return h.doc }
        var p = Parser(html)
        let d = p.run()
        cache.setObject(Holder(d), forKey: html as NSString)
        return d
    }

    private struct Parser {
        let s: [Character]
        var i = 0
        var out: [Block] = []
        var runs: [Run] = []
        var bold = 0, italic = 0, under = 0, small = 0
        var cloze: Int? = nil
        var hint: String? = nil
        var links: [String] = []
        var inks: [(tag: String, ink: UInt32?, mark: UInt32?, inkName: String?, markName: String?)] = []
        var lists: [(ordered: Bool, n: Int)] = []
        var marker: String? = nil
        var buf = ""
        /// نصٌّ مجرّد (خانةُ جدول): سطرُه سطر
        let bare: Bool

        init(_ html: String) { s = Array(html); bare = !HTMLText.isRich(html) }

        mutating func run() -> RichDoc {
            while i < s.count {
                let c = s[i]
                if c == "<" { tag() }
                else if c == "&" { entity() }
                else if c == "{", at("{{") { openCloze() }
                else if c == "i", cloze == nil, at("image-occlusion:") { bareBox() }
                else if c == "}", cloze != nil, at("}}") { i += 2; flushRun(); cloze = nil; hint = nil }
                else if cloze != nil, c == ":", at("::") { skipHint() }
                else if bare, c.isNewline { flushRun(); if runs.isEmpty { i += 1; continue }; breakLine(); i += 1 }
                else if c == "\n" || c == "\r" || c == "\t" { if !buf.hasSuffix(" ") { buf.append(" ") }; i += 1 }
                else { buf.append(c); i += 1 }
            }
            flushBlock()
            return RichDoc(blocks: out)
        }

        func at(_ t: String) -> Bool {
            let k = Array(t)
            guard i + k.count <= s.count else { return false }
            for j in 0..<k.count where s[i + j] != k[j] { return false }
            return true
        }

        mutating func flushRun() {
            guard !buf.isEmpty else { return }
            var r = Run(text: buf, bold: bold > 0, italic: italic > 0, underline: under > 0, link: links.last, cloze: cloze)
            r.small = small > 0
            r.ink = inks.last(where: { $0.ink != nil })?.ink
            r.mark = inks.last(where: { $0.mark != nil })?.mark
            r.inkName = inks.last(where: { $0.inkName != nil })?.inkName
            r.markName = inks.last(where: { $0.markName != nil })?.markName
            if cloze != nil { r.hint = hint }
            runs.append(r)
            buf = ""
        }

        mutating func flushBlock() {
            flushRun()
            // الفراغُ في الطرفين لا يُرسم
            while let f = runs.first, f.text.allSatisfy(\.isWhitespace) { runs.removeFirst(); _ = f }
            while let l = runs.last, l.text.allSatisfy(\.isWhitespace) { runs.removeLast(); _ = l }
            if !runs.isEmpty {
                runs[0].text = String(runs[0].text.drop(while: \.isWhitespace))
                while let l = runs[runs.count - 1].text.last, l.isWhitespace { runs[runs.count - 1].text.removeLast() }
                out.append(.text(runs, marker: marker, level: max(0, lists.count - 1)))
                marker = nil
            }
            runs = []
        }

        mutating func openCloze() {
            // {{c12::نصّ::تلميح}} (و«بط» و«Ca» مثلُها، والرقمُ بأيّ أرقام) — وصناديقُ «إخفاء الصورة» بالصيغة نفسها
            var j = i + 2
            while j < s.count, s[j] == " " { j += 1 }
            if j + 1 < s.count, (s[j] == "ب" && s[j + 1] == "ط") || (s[j] == "C" && s[j + 1] == "a") { j += 2 }
            else if j < s.count, s[j] == "c" { j += 1 }
            else { buf.append(s[i]); i += 1; return }
            while j < s.count, s[j] == " " { j += 1 }
            var num: Int?
            while j < s.count, let d = s[j].wholeNumberValue, d >= 0, d < 10 { num = (num ?? 0) * 10 + d; j += 1 }
            while j < s.count, s[j] == " " { j += 1 }
            guard let num, j + 1 < s.count, s[j] == ":", s[j + 1] == ":" else { buf.append(s[i]); i += 1; return }
            let start = i
            i = j + 2
            if at("image-occlusion:") {
                var body = ""
                while i < s.count, !at("}}") { body.append(s[i]); i += 1 }
                if i < s.count { i += 2 }
                if let b = Parser.box(body, max(1, num)) { attach(b) }
                return
            }
            _ = start
            flushRun()
            cloze = max(1, num)
            hint = nil
        }

        /// قناعٌ ثابت: سطرُه بلا قوسين
        mutating func bareBox() {
            var body = ""
            while i < s.count, s[i] != "<", !s[i].isNewline { body.append(s[i]); i += 1 }
            if var b = Parser.box(body, 0) { b.fixed = true; attach(b) }
        }

        mutating func skipHint() {
            // تلميحُ الفراغ بعد ‎::‎ لا يُقرأ مع الجواب
            var j = i + 2
            while j < s.count { if s[j] == "}", j + 1 < s.count, s[j + 1] == "}" { break }; j += 1 }
            if j < s.count { hint = String(s[(i + 2)..<j]).trimmingCharacters(in: .whitespaces); i = j } else { buf.append(s[i]); i += 1 }
        }

        static func box(_ t: String, _ n: Int) -> Box? {
            var v: [String: Double] = [:]
            var fill: UInt32?
            for p in t.split(separator: ":") {
                let kv = p.split(separator: "=")
                guard kv.count == 2 else { continue }
                if kv[0] == "fill" { fill = hex(String(kv[1])) }
                // ‎`.12`‎ بلا صفرٍ قبل النقطة: هكذا يكتبها أنكي
                else if let d = Double(kv[1].hasPrefix(".") ? "0" + kv[1] : String(kv[1])) { v[String(kv[0])] = d }
            }
            guard let l = v["left"], let tp = v["top"] else { return nil }
            if let rx = v["rx"], let ry = v["ry"] { return Box(index: n, left: l, top: tp, width: rx * 2, height: ry * 2, oval: true, fill: fill) }
            guard let w = v["width"], let h = v["height"] else { return nil }
            return Box(index: n, left: l, top: tp, width: w, height: h, fill: fill)
        }

        mutating func attach(_ b: Box) {
            for k in out.indices.reversed() {
                if case .image(let src, var xs) = out[k] { xs.append(b); out[k] = .image(src, xs); return }
            }
        }

        mutating func entity() {
            var j = i + 1
            var name = ""
            while j < s.count, j - i < 12, s[j] != ";" , s[j] != "<", s[j] != "&", !s[j].isWhitespace { name.append(s[j]); j += 1 }
            guard j < s.count, s[j] == ";" else { buf.append("&"); i += 1; return }
            i = j + 1
            switch name {
            case "nbsp": buf.append("\u{00A0}")
            case "amp": buf.append("&")
            case "lt": buf.append("<")
            case "gt": buf.append(">")
            case "quot": buf.append("\"")
            case "apos": buf.append("'")
            case "ndash": buf.append("–")
            case "mdash": buf.append("—")
            case "hellip": buf.append("…")
            case "laquo": buf.append("«")
            case "raquo": buf.append("»")
            case "rarr": buf.append("→")
            case "larr": buf.append("←")
            case "times": buf.append("×")
            default:
                if name.hasPrefix("#") {
                    let d = name.dropFirst()
                    let v = d.hasPrefix("x") || d.hasPrefix("X") ? UInt32(d.dropFirst(), radix: 16) : UInt32(d)
                    if let v, let u = Unicode.Scalar(v) { buf.unicodeScalars.append(u) }
                }
            }
        }

        mutating func tag() {
            var j = i + 1
            var q: Character? = nil
            while j < s.count { let c = s[j]; if let k = q { if c == k { q = nil } } else if c == "\"" || c == "'" { q = c } else if c == ">" { break }; j += 1 }
            guard j < s.count else { buf.append(s[i]); i += 1; return }
            let raw = String(s[(i + 1)..<j])
            let first = raw.first
            // ‎a < b‎ ليست وسمًا
            guard first == "/" || first == "!" || (first?.isLetter ?? false) else { buf.append(s[i]); i += 1; return }
            i = j + 1
            let close = raw.hasPrefix("/")
            let body = close ? String(raw.dropFirst()) : raw
            let name = String(body.prefix { $0.isLetter || $0.isNumber }).lowercased()
            switch name {
            case "b", "strong", "h1", "h2", "h3", "h4", "th":
                if name.hasPrefix("h") || name == "th" { flushBlock() } else { flushRun() }
                bold = max(0, bold + (close ? -1 : 1))
            case "i", "em": flushRun(); italic = max(0, italic + (close ? -1 : 1))
            case "u", "ins": flushRun(); under = max(0, under + (close ? -1 : 1))
            case "sub", "sup", "small": flushRun(); small = max(0, small + (close ? -1 : 1))
            case "br": flushRun(); breakLine()
            case "div", "p", "tr", "table", "section", "blockquote": flushBlock()
            case "td": flushRun(); if close { buf.append("  ") }
            case "hr": flushBlock(); out.append(.rule)
            case "ul", "ol":
                flushBlock()
                if close { if !lists.isEmpty { lists.removeLast() } } else { lists.append((name == "ol", 0)) }
            case "li":
                flushBlock()
                if !close {
                    if lists.isEmpty { lists.append((false, 0)) }
                    lists[lists.count - 1].n += 1
                    marker = lists[lists.count - 1].ordered ? "\(lists[lists.count - 1].n)." : "•"
                } else { marker = nil }
            case "img":
                flushBlock()
                if let src = Parser.attr(body, "src") { out.append(.image(src, [])) }
            case "a": flushRun(); if close { if !links.isEmpty { links.removeLast() } } else { links.append(Parser.attr(body, "href") ?? "") }
            case "span", "font", "mark":
                flushRun()
                if close { if let k = inks.lastIndex(where: { $0.tag == name }) { inks.remove(at: k) } }
                else {
                    let st = Parser.attr(body, "style") ?? ""
                    let cls = (Parser.attr(body, "class") ?? "").split(separator: " ").map(String.init)
                    let mark = Parser.color(st, "background") ?? Parser.color(st, "background-color") ?? (name == "mark" ? 0xf6d678 : nil)
                    inks.append((name, Parser.color(st, "color") ?? Parser.hex(Parser.attr(body, "color")), mark,
                                 cls.first { $0.hasPrefix("cdi-") }.map { String($0.dropFirst(4)) }, cls.first { $0.hasPrefix("cdh-") }.map { String($0.dropFirst(4)) }))
                }
            default: break
            }
        }

        /// سطرٌ جديد داخل الفقرة نفسِها
        mutating func breakLine() {
            if runs.isEmpty { return }
            runs[runs.count - 1].text += "\n"
        }

        static func attr(_ body: String, _ name: String) -> String? {
            for q in ["\"", "'"] {
                guard let a = body.range(of: name + "=" + q) else { continue }
                guard let b = body[a.upperBound...].firstIndex(of: Character(q)) else { continue }
                return String(body[a.upperBound..<b]).replacingOccurrences(of: "&amp;", with: "&")
            }
            return nil
        }

        static func color(_ style: String, _ key: String) -> UInt32? {
            for part in style.split(separator: ";") {
                let kv = part.split(separator: ":", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
                if kv.count == 2, kv[0].lowercased() == key { return hex(kv[1]) }
            }
            return nil
        }

        static func hex(_ v: String?) -> UInt32? {
            guard let v = v?.trimmingCharacters(in: .whitespaces) else { return nil }
            if v.hasPrefix("#") {
                var h = String(v.dropFirst())
                if h.count == 3 { h = h.map { "\($0)\($0)" }.joined() }
                return h.count >= 6 ? UInt32(h.prefix(6), radix: 16) : nil
            }
            if v.hasPrefix("rgb") {
                let ns = v.split(whereSeparator: { !($0.isNumber || $0 == ".") }).compactMap { Double($0) }
                guard ns.count >= 3 else { return nil }
                if ns.count >= 4, ns[3] == 0 { return nil }
                let r = UInt32(min(255, ns[0])), g = UInt32(min(255, ns[1])), b = UInt32(min(255, ns[2]))
                var out: UInt32 = r << 16
                out |= g << 8
                out |= b
                return out
            }
            return nil
        }
    }

    static func color(_ v: String) -> UInt32? { Parser.hex(v) }

    /// جهةُ الفقرة من أوّل حرفٍ ذي جهة
    static func isRTL(_ t: String) -> Bool? {
        for u in t.unicodeScalars {
            switch u.value {
            case 0x0590...0x08FF, 0xFB1D...0xFDFF, 0xFE70...0xFEFF: return true
            case 0x41...0x5A, 0x61...0x7A, 0xC0...0x24F, 0x370...0x3FF, 0x400...0x4FF: return false
            default: continue
            }
        }
        return nil
    }
}

/// يرسم المتن: كلُّ فقرةٍ بجهتها، والقوائمُ بعلاماتها، والصورُ بنسختها للداكن أو الفاتح
struct RichHTML: View {
    @Environment(\.theme) private var theme
    enum ClozeMode: Hashable { case shown, hidden(Set<Int>), plain
        /// سؤالٌ عن وجهٍ برقمه: هو وحدَه يُخفى أو يُبرَز، وما سواه نصٌّ كغيره
        case ask(Int, open: Bool)
    }

    let html: String
    var size: CGFloat = 14
    var weight: Font.Weight = .regular
    var ink: Color? = nil
    var cloze: ClozeMode = .shown
    var spacing: CGFloat = 6
    var center = false
    /// عرضُه عرضُ نصّه: يلاصق ما قبله ولو خالفت لغتُه جهةَ الصفحة
    var hug = false
    var lineLimit: Int? = nil
    var maxImage: CGFloat? = nil

    var body: some View {
        if html == Translator.pending { PendingLines(size: size) } else { text }
    }

    private var text: some View {
        let doc = RichDoc.of(html)
        return VStack(alignment: center ? .center : .leading, spacing: spacing) {
            ForEach(Array(doc.blocks.enumerated()), id: \.offset) { _, b in
                switch b {
                case .text(let runs, let marker, let level): paragraph(runs, marker, level)
                case .image(let src, let boxes):
                    CardImage(src: src, boxes: seen(boxes), hidden: hiddenBoxes(boxes)).frame(maxHeight: maxImage)
                case .rule: Rectangle().fill(theme.pack.line).frame(height: 1).padding(.vertical, 3)
                }
            }
        }
    }

    /// في السؤال عن وجهٍ برقمه لا يُرى من الأقنعة إلّا قناعُه (والثابتُ أبدًا)
    private func seen(_ b: [RichDoc.Box]) -> [RichDoc.Box] {
        guard case .ask(let k, let open) = cloze else { return b }
        return b.filter { $0.fixed || (!open && $0.index == k) }
    }

    private func hiddenBoxes(_ b: [RichDoc.Box]) -> Set<Int> {
        switch cloze {
        case .hidden(let s): return s.isEmpty ? Set(b.filter { !$0.fixed }.map(\.index)) : s
        case .ask(let k, let open): return open ? [] : [k]
        default: return []
        }
    }

    private func paragraph(_ runs: [RichDoc.Run], _ marker: String?, _ level: Int) -> some View {
        let plain = runs.map(\.text).joined()
        let rtl = RichDoc.isRTL(plain) ?? (L10n.current == .ar)
        return HStack(alignment: .firstTextBaseline, spacing: 7) {
            if let marker { Text(verbatim: marker).font(.postText(size: size, weight: .semibold)).foregroundStyle((ink ?? theme.pack.name).opacity(0.6)) }
            runs.reduce(Text(verbatim: "")) { $0 + piece($1) }
                .multilineTextAlignment(center ? .center : .leading)
                .lineSpacing(size * 0.28)
                .lineLimit(lineLimit)
                .fixedSize(horizontal: false, vertical: lineLimit == nil)
        }
        .padding(.leading, CGFloat(level) * 14)
        .frame(maxWidth: center || hug ? nil : .infinity, alignment: .leading)
        .environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight)
    }

    private func piece(_ r: RichDoc.Run) -> Text {
        let base = ink ?? theme.pack.name
        var other = false
        if let n = r.cloze {
            let hide: Bool = {
                if case .hidden(let s) = cloze { return s.isEmpty || s.contains(n) }
                if case .ask(let k, let open) = cloze { return k == n && !open }
                return false
            }()
            if case .ask(let k, _) = cloze, k != n { other = true }
            if hide { return Text(verbatim: " [" + (r.hint.flatMap { $0.isEmpty ? nil : $0 } ?? "…") + "] ").font(.postText(size: size, weight: .bold)).foregroundStyle(theme.pack.gold) }
            if cloze != .plain, !other {
                return Text(verbatim: r.text).font(.postText(size: size, weight: .bold)).foregroundStyle(ink == nil ? theme.pack.gold : base).underline(true, color: theme.pack.gold.opacity(0.7))
            }
        }
        var t = Text(verbatim: r.text).font(.postText(size: r.small ? size * 0.78 : size, weight: r.bold ? .bold : weight))
        if r.italic { t = t.italic() }
        if r.underline || r.link != nil { t = t.underline() }
        if let m = r.markName.flatMap(CardInk.of) {
            // تظليلٌ من لوحة الموقع: خلفيّتُه واحدةٌ في الجلدين وحبرُه الداكن معه
            var a = AttributedString(r.text)
            a.backgroundColor = Color(hex: m.mark)
            t = Text(a).font(.postText(size: r.small ? size * 0.78 : size, weight: r.bold ? .bold : weight))
            if r.italic { t = t.italic() }
            if r.underline { t = t.underline() }
            return t.foregroundStyle(r.inkName.flatMap(CardInk.of).map { Color(hex: $0.light) } ?? Color(hex: m.on))
        }
        if let k = r.inkName.flatMap(CardInk.of) { return t.foregroundStyle(Color(hex: theme.isDark ? k.dark : k.light)) }
        // لونٌ كُتب للخلفيّة البيضاء يُقرأ على الداكنة: يُترك الأسودُ والأبيض للجلد
        if let c = r.ink, !(c < 0x303030 || c > 0xe8e8e8) { return t.foregroundStyle(Color(hex: c)) }
        return t.foregroundStyle(base)
    }
}

/// لوحةُ ألوان المتن في الموقع: لكلّ لونٍ حبرُه في الجلدين، وتظليلُه وما يُكتب عليه
struct CardInk: Hashable, Sendable {
    let key: String
    let dark: UInt32, light: UInt32, mark: UInt32, on: UInt32
    static let all: [CardInk] = [
        .init(key: "red", dark: 0xff748b, light: 0xc30048, mark: 0xff8d9d, on: 0x3a171d), .init(key: "orn", dark: 0xff7c46, light: 0xaf4000, mark: 0xff9369, on: 0x3a1a0d),
        .init(key: "amb", dark: 0xe39500, light: 0x905c00, mark: 0xf4a000, on: 0x341f00), .init(key: "gold", dark: 0xbbaa00, light: 0x766a00, mark: 0xc9b700, on: 0x292500),
        .init(key: "grn", dark: 0x75c000, light: 0x477900, mark: 0x7ece00, on: 0x1a290b), .init(key: "emr", dark: 0x00c688, light: 0x007d54, mark: 0x00d492, on: 0x022c1c),
        .init(key: "teal", dark: 0x00c0bc, light: 0x007976, mark: 0x00ceca, on: 0x002b2a), .init(key: "pet", dark: 0x00bae4, light: 0x007590, mark: 0x00c7f5, on: 0x002935),
        .init(key: "blu", dark: 0x5eacff, light: 0x0069bf, mark: 0x79b9ff, on: 0x0e253e), .init(key: "ind", dark: 0x9a9bff, light: 0x5e48e1, mark: 0xa8aaff, on: 0x20203e),
        .init(key: "viol", dark: 0xd07dff, light: 0x922ec1, mark: 0xd793ff, on: 0x2d1b37), .init(key: "pnk", dark: 0xff63ce, light: 0xb4098b, mark: 0xff81d4, on: 0x36182b)
    ]
    /// مفاتيحُ اللوحة الأولى باقيةٌ في متونٍ قديمة: تُقرأ بأقرب لون
    private static let old = ["y": "gold", "s": "pet", "o": "orn", "p": "pnk", "r": "red"]
    static func of(_ k: String) -> CardInk? {
        if k == "gry" { return .init(key: "gry", dark: 0xa9bcc9, light: 0x4a5c6e, mark: 0xa9bcc9, on: 0x14233f) }
        let n = old[k] ?? k
        return all.first { $0.key == n }
    }
}

/// صورةُ بطاقة: نسختُها للجلد ثمّ أصلُها، ومعها صناديقُ «إخفاء الصورة»
struct CardImage: View {
    @Environment(\.theme) private var theme
    let src: String
    var boxes: [RichDoc.Box] = []
    var hidden: Set<Int> = []
    @State private var ratio: CGFloat?

    static func url(_ src: String, variant: String?) -> URL? {
        if src.hasPrefix("http") { return URL(string: src) }
        guard let r = src.range(of: "assets/cards/original/") else { return APIClient.assetURL(src) }
        let file = src[r.upperBound...]
        return URL(string: "https://acdemia.com/assets/cards/\(variant ?? "original")/\(file)")
    }

    var body: some View {
        RemoteImage(url: Self.url(src, variant: theme.isDark ? "dark" : "light"), fallback: Self.url(src, variant: nil), contentMode: .fit) {
            RoundedRectangle(cornerRadius: 10, style: .continuous).fill(theme.pack.line.opacity(0.5))
                .frame(height: 90)
                .overlay(ProgressView().controlSize(.small))
        }
        .overlay {
            GeometryReader { g in
                ForEach(Array(boxes.enumerated()), id: \.offset) { _, b in
                    let on = b.fixed || hidden.contains(b.index)
                    let c = b.fill.map { Color(hex: $0) } ?? theme.pack.gold
                    let shape = b.oval ? AnyShape(Ellipse()) : AnyShape(RoundedRectangle(cornerRadius: 3))
                    shape.fill(on ? c : .clear)
                        .overlay(shape.stroke(c, lineWidth: on ? 0 : 1.2))
                        .frame(width: g.size.width * CGFloat(b.width), height: g.size.height * CGFloat(b.height))
                        .offset(x: g.size.width * CGFloat(b.left), y: g.size.height * CGFloat(b.top))
                }
            }
            .environment(\.layoutDirection, .leftToRight)
        }
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

/// مكانَ نصٍّ تُنتظر ترجمتُه: سطران يلمعان
struct PendingLines: View {
    @Environment(\.accessibilityReduceMotion) private var still
    var size: CGFloat = 14
    @State private var on = false
    var body: some View {
        VStack(alignment: .leading, spacing: size * 0.62) {
            bar(0.88)
            bar(0.7)
        }
        .padding(.vertical, 4)
        .frame(minWidth: 80, maxWidth: .infinity, alignment: .leading)
        .opacity(on ? 1 : 0.45)
        .onAppear { if !still { withAnimation(.easeInOut(duration: 0.75).repeatForever(autoreverses: true)) { on = true } } }
        .accessibilityLabel(L("يترجم…", "Translating…"))
    }
    private func bar(_ w: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: 5).fill(Color(hex: 0x7f8c96).opacity(0.3)).frame(height: size * 0.72)
            .scaleEffect(x: w, y: 1, anchor: L10n.current == .ar ? .trailing : .leading)
    }
}
