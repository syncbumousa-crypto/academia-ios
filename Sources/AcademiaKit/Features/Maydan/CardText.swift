import SwiftUI
import UIKit

/// متنُ البطاقة وهو يُكتب: عريضٌ ومائلٌ وتحته خطّ، وحبرٌ وتظليلٌ من لوحة الموقع بأسمائها، وقوائمُ بنقاطٍ وأرقام، وصورٌ وفراغات.
/// وما لا يعرفه المحرّرُ من وسومٍ في المتن يحمله النصُّ معه كما هو ويعيده في موضعه
struct CardStyle {
    static let bold = NSAttributedString.Key("cd.b"), italic = NSAttributedString.Key("cd.i"), under = NSAttributedString.Key("cd.u")
    static let ink = NSAttributedString.Key("cd.ink"), mark = NSAttributedString.Key("cd.mark")
    /// علامةُ البند (نقطةٌ أو رقم): ليست من المتن
    static let item = NSAttributedString.Key("cd.item")
    /// وسمُ الصورة كما كُتب
    static let raw = NSAttributedString.Key("cd.raw")
    /// وسومٌ محيطةٌ لا نعرفها، من الخارج إلى الداخل
    static let wrap = NSAttributedString.Key("cd.wrap")

    var size: CGFloat = 16
    var strong = false
    var color: UIColor = .label
    var dark = true
    var gold: UIColor = .systemYellow

    /// ما فيه جدولٌ أو نحوُه لا يُكتب هنا: يُعرض كما هو ولا يُمسّ
    static func writable(_ html: String) -> Bool {
        html.range(of: #"<(table|tr|td|th|hr|video|audio|iframe|svg|pre|code|h[1-6]|blockquote)\b"#, options: [.regularExpression, .caseInsensitive]) == nil
    }

    /// الخطُّ واللون من علاماته
    func fill(_ a: [NSAttributedString.Key: Any]) -> [NSAttributedString.Key: Any] {
        var out: [NSAttributedString.Key: Any] = [:]
        for k in [Self.bold, Self.italic, Self.under, Self.ink, Self.mark, Self.item, Self.raw, Self.wrap, .attachment] { if let v = a[k] { out[k] = v } }
        let b = (a[Self.bold] as? Bool) == true || strong
        out[.font] = UIFont(name: Typeface.plex.body(b ? .bold : .medium), size: size) ?? .systemFont(ofSize: size, weight: b ? .bold : .medium)
        out[.foregroundColor] = color
        if (a[Self.italic] as? Bool) == true { out[.obliqueness] = 0.2 }
        if (a[Self.under] as? Bool) == true { out[.underlineStyle] = NSUnderlineStyle.single.rawValue }
        if let m = (a[Self.mark] as? String).flatMap(CardInk.of) {
            out[.backgroundColor] = UIColor(Color(hex: m.mark))
            out[.foregroundColor] = UIColor(Color(hex: m.on))
        }
        if let k = (a[Self.ink] as? String).flatMap(CardInk.of) { out[.foregroundColor] = UIColor(Color(hex: a[Self.mark] != nil ? k.light : dark ? k.dark : k.light)) }
        if a[Self.item] != nil { out[.foregroundColor] = color.withAlphaComponent(0.6) }
        return out
    }

    // MARK: من المتن وإليه

    func read(_ html: String) -> NSMutableAttributedString {
        let out = NSMutableAttributedString()
        let bare = !HTMLText.isRich(html)
        var b = 0, i = 0, u = 0
        var spans: [(tag: String, ink: String?, mark: String?, raw: String?)] = []
        var lists: [(kind: String, n: Int)] = []
        var buf = ""
        func attrs() -> [NSAttributedString.Key: Any] {
            var a: [NSAttributedString.Key: Any] = [:]
            if b > 0 { a[Self.bold] = true }
            if i > 0 { a[Self.italic] = true }
            if u > 0 { a[Self.under] = true }
            if let k = spans.last(where: { $0.ink != nil })?.ink { a[Self.ink] = k }
            if let m = spans.last(where: { $0.mark != nil })?.mark { a[Self.mark] = m }
            let w = spans.compactMap(\.raw)
            if !w.isEmpty { a[Self.wrap] = w }
            return a
        }
        func flush() {
            guard !buf.isEmpty else { return }
            out.append(NSAttributedString(string: Self.decode(buf), attributes: fill(attrs())))
            buf = ""
        }
        func line() { flush(); if out.length > 0, !out.string.hasSuffix("\n") { out.append(NSAttributedString(string: "\n", attributes: fill([:]))) } }
        var rest = html.replacingOccurrences(of: "\u{200B}", with: "").replacingOccurrences(of: "\r", with: "")[...]
        while let c = rest.first {
            guard c == "<", let end = rest.firstIndex(of: ">"), let after = rest.dropFirst().first, after == "/" || after.isLetter else {
                // السطرُ في ‎HTML‎ فراغ، وفي النصّ المجرّد سطر
                buf.append(c.isNewline && !bare ? " " : c)
                rest = rest.dropFirst()
                continue
            }
            let whole = String(rest[rest.startIndex...end])
            let body = rest[rest.index(after: rest.startIndex)..<end]
            rest = rest[rest.index(after: end)...]
            let shut = body.hasPrefix("/")
            let name = String(body.drop { $0 == "/" }.prefix { $0.isLetter || $0.isNumber }).lowercased()
            switch name {
            case "b", "strong": flush(); b = max(0, b + (shut ? -1 : 1))
            case "i", "em": flush(); i = max(0, i + (shut ? -1 : 1))
            case "u", "ins": flush(); u = max(0, u + (shut ? -1 : 1))
            case "span", "mark", "font", "sub", "sup", "small", "a":
                flush()
                if shut { if let k = spans.lastIndex(where: { $0.tag == name }) { spans.remove(at: k) } }
                else {
                    let cls = Self.attr(whole, "class").split(separator: " ").map(String.init)
                    let ink = cls.first { $0.hasPrefix("cdi-") }.map { String($0.dropFirst(4)) }
                    let mark = cls.first { $0.hasPrefix("cdh-") }.map { String($0.dropFirst(4)) } ?? (name == "mark" ? "gold" : nil)
                    let known = ink != nil || mark != nil
                    // ‎span‎ بلا صفةٍ لا معنى له
                    spans.append((name, ink, mark, known || whole == "<span>" ? nil : whole))
                }
            case "br": flush(); buf = "\n"; flush()
            case "ul", "ol": line(); if shut { if !lists.isEmpty { lists.removeLast() } } else { lists.append((name, 0)) }
            case "li":
                line()
                if !shut {
                    if lists.isEmpty { lists.append(("ul", 0)) }
                    lists[lists.count - 1].n += 1
                    let l = lists[lists.count - 1]
                    out.append(marker(l.kind, l.n))
                }
            case "p", "div": line()
            case "img":
                flush()
                var a = attrs()
                a[Self.raw] = whole
                a[.attachment] = Self.placeholder()
                let s = NSMutableAttributedString(string: "\u{FFFC}", attributes: fill(a))
                out.append(s)
            default: break
            }
        }
        flush()
        while out.string.hasSuffix("\n") { out.deleteCharacters(in: NSRange(location: out.length - 1, length: 1)) }
        return out
    }

    func marker(_ kind: String, _ n: Int) -> NSAttributedString {
        NSAttributedString(string: kind == "ol" ? "\(n). " : "• ", attributes: fill([Self.item: kind]))
    }

    private struct Sem: Hashable { var b = false, i = false, u = false; var ink: String?; var mark: String?; var wrap: [String] = [] }

    static func html(_ s: NSAttributedString) -> String {
        let all = s.string as NSString
        var out = "", list: String?, first = true
        var at = 0
        while at <= all.length {
            var end = all.range(of: "\n", range: NSRange(location: at, length: all.length - at)).location
            if end == NSNotFound { end = all.length }
            var kind: String?
            // القطعُ المتجاورةُ بصفةٍ واحدة قطعةٌ واحدة: فالفراغُ لا يُشقّ قوساه بوسمَين
            var parts: [(Sem, String)] = []
            if end > at {
                s.enumerateAttributes(in: NSRange(location: at, length: end - at)) { a, r, _ in
                    if let k = a[item] as? String { if r.location == at { kind = k }; return }
                    var m = Sem()
                    m.b = (a[bold] as? Bool) == true; m.i = (a[italic] as? Bool) == true; m.u = (a[under] as? Bool) == true
                    m.ink = a[ink] as? String; m.mark = a[mark] as? String; m.wrap = a[wrap] as? [String] ?? []
                    let t = (a[raw] as? String) ?? encode(all.substring(with: r))
                    if let l = parts.last, l.0 == m { parts[parts.count - 1].1 += t } else { parts.append((m, t)) }
                }
            }
            let line = parts.map(tagged).joined()
            if let kind {
                if list != kind { if let l = list { out += "</\(l)>" }; out += "<\(kind)>"; list = kind }
                out += "<li>\(line)</li>"
            } else {
                if let l = list { out += "</\(l)>"; list = nil } else if !first { out += "<br>" }
                out += line
            }
            first = false
            at = end + 1
        }
        if let l = list { out += "</\(l)>" }
        return out
    }

    private static func tagged(_ p: (Sem, String)) -> String {
        var t = p.1
        let m = p.0
        guard !t.isEmpty else { return "" }
        if let k = m.mark { t = "<span class=\"cdh-\(k)\">\(t)</span>" }
        if let k = m.ink { t = "<span class=\"cdi-\(k)\">\(t)</span>" }
        if m.u { t = "<u>\(t)</u>" }
        if m.i { t = "<i>\(t)</i>" }
        if m.b { t = "<b>\(t)</b>" }
        for w in m.wrap.reversed() {
            let name = w.dropFirst().prefix { $0.isLetter || $0.isNumber }
            t = "\(w)\(t)</\(name)>"
        }
        return t
    }

    static func attr(_ tag: String, _ name: String) -> String {
        for q in ["\"", "'"] {
            guard let a = tag.range(of: " " + name + "=" + q), let b = tag[a.upperBound...].firstIndex(of: Character(q)) else { continue }
            return String(tag[a.upperBound..<b])
        }
        return ""
    }

    static func encode(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;")
    }
    private static func decode(_ s: String) -> String {
        guard s.contains("&") else { return s }
        return s.replacingOccurrences(of: "&nbsp;", with: " ").replacingOccurrences(of: "&lt;", with: "<").replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&quot;", with: "\"").replacingOccurrences(of: "&#39;", with: "'").replacingOccurrences(of: "&amp;", with: "&")
    }

    static func placeholder() -> NSTextAttachment {
        let a = NSTextAttachment()
        a.bounds = CGRect(x: 0, y: 0, width: 60, height: 44)
        return a
    }
    static func picture(_ img: UIImage, wide: CGFloat) -> NSTextAttachment {
        let a = NSTextAttachment()
        a.image = img
        let w = min(max(60, wide), 260, max(40, img.size.width))
        a.bounds = CGRect(x: 0, y: 0, width: w, height: w * img.size.height / max(1, img.size.width))
        return a
    }

    // MARK: الثوب

    static let cloze = try? NSRegularExpression(pattern: #"\{\{c\d+::(.*?)\}\}"#, options: [.dotMatchesLineSeparators])

    /// جهةُ كلّ فقرةٍ من كلامها، والفراغُ يُلوَّن ليُرى — ولا يُحفظ من ذلك شيء
    func dress(_ s: NSTextStorage) {
        let all = s.string as NSString
        s.beginEditing()
        var at = 0
        while at < all.length {
            let r = all.paragraphRange(for: NSRange(location: at, length: 0))
            let rtl = RichDoc.isRTL(all.substring(with: r)) ?? (L10n.current == .ar)
            let p = NSMutableParagraphStyle()
            p.alignment = rtl ? .right : .left
            p.baseWritingDirection = rtl ? .rightToLeft : .leftToRight
            p.lineSpacing = size * 0.28
            s.addAttribute(.paragraphStyle, value: p, range: r)
            at = max(NSMaxRange(r), at + 1)
        }
        if all.contains("{{c"), let re = Self.cloze {
            for m in re.matches(in: all as String, range: NSRange(location: 0, length: all.length)) {
                s.addAttribute(.foregroundColor, value: gold.withAlphaComponent(0.55), range: m.range)
                if m.numberOfRanges > 1, m.range(at: 1).length > 0 { s.addAttribute(.foregroundColor, value: gold, range: m.range(at: 1)) }
            }
        }
        s.endEditing()
    }
}

/// أدواتُ الكتابة تتبع الصندوقَ الذي فيه المؤشّر
@MainActor @Observable
final class CardTyping {
    enum Mark { case bold, italic, under
        var key: NSAttributedString.Key { switch self { case .bold: CardStyle.bold; case .italic: CardStyle.italic; case .under: CardStyle.under } }
    }
    fileprivate(set) var on: Set<NSAttributedString.Key> = []
    fileprivate(set) var ink: String?
    fileprivate(set) var mark: String?
    fileprivate(set) var item: String?
    /// الصندوقُ الذي يُكتب فيه الآن
    fileprivate(set) var box: String?
    @ObservationIgnored fileprivate weak var pen: CardTextView.Pen?
    /// صندوقٌ يُطلب إليه المؤشّر
    var wanted: String?

    func toggle(_ m: Mark) { pen?.flip(m.key, on.contains(m.key) ? nil : true) }
    func paint(_ k: NSAttributedString.Key, _ v: String?) { pen?.flip(k, v) }
    func list(_ kind: String) { pen?.list(kind) }
    func cloze(new: Bool) { pen?.cloze(new: new) }
    func insert(tag: String, _ img: UIImage) { pen?.insert(tag: tag, img) }
    func leave() { pen?.view?.resignFirstResponder() }
}

struct CardTextView: UIViewRepresentable {
    let id: String
    let typing: CardTyping
    let html: String
    var size: CGFloat = 16
    var strong = false
    let ink: Color
    let gold: Color
    let dark: Bool
    let change: (String) -> Void

    @MainActor
    final class Pen: NSObject, UITextViewDelegate {
        let id: String
        let typing: CardTyping
        var style: CardStyle
        var change: (String) -> Void
        /// آخرُ ما خرج منه: إن جاء غيرُه من خارجٍ أُعيد البناء
        var last: String
        weak var view: UITextView?
        init(id: String, typing: CardTyping, style: CardStyle, html: String, change: @escaping (String) -> Void) {
            self.id = id; self.typing = typing; self.style = style; last = html; self.change = change
        }

        func textViewDidBeginEditing(_ v: UITextView) { typing.pen = self; typing.box = id; if typing.wanted == id { typing.wanted = nil }; sync() }
        func textViewDidEndEditing(_ v: UITextView) { if typing.box == id { typing.box = nil } }
        func textViewDidChangeSelection(_ v: UITextView) { if typing.box == id { sync() } }
        func textViewDidChange(_ v: UITextView) { number(); emit() }

        /// سطرٌ جديدٌ في قائمة يبدأ بعلامته، وعلى بندٍ فارغٍ يُنهيها. والحذفُ عند أوّل البند يرفع علامتَه كلَّها
        func textView(_ v: UITextView, shouldChangeTextIn range: NSRange, replacementText text: String) -> Bool {
            let s = v.textStorage
            let all = s.string as NSString
            if text.isEmpty, range.length == 1, range.location < s.length, s.attribute(CardStyle.item, at: range.location, effectiveRange: nil) != nil {
                let r = mark(at: all.paragraphRange(for: range).location)
                s.deleteCharacters(in: r)
                v.selectedRange = NSRange(location: r.location, length: 0)
                number(); emit(); sync()
                return false
            }
            guard text == "\n" else { return true }
            let p = all.paragraphRange(for: NSRange(location: range.location, length: 0))
            let m = mark(at: p.location)
            guard m.length > 0, let kind = s.attribute(CardStyle.item, at: p.location, effectiveRange: nil) as? String else { return true }
            let line = all.substring(with: p).trimmingCharacters(in: .newlines)
            if (line as NSString).length == m.length {
                s.deleteCharacters(in: m)
                v.selectedRange = NSRange(location: p.location, length: 0)
            } else {
                let t = NSMutableAttributedString(string: "\n", attributes: style.fill([:]))
                t.append(style.marker(kind, 1))
                s.replaceCharacters(in: range, with: t)
                v.selectedRange = NSRange(location: range.location + t.length, length: 0)
            }
            v.typingAttributes = style.fill([:])
            number(); emit(); sync()
            return false
        }

        /// علامةُ البند في أوّل الفقرة
        private func mark(at p: Int) -> NSRange {
            guard let s = view?.textStorage, p < s.length else { return NSRange(location: p, length: 0) }
            var r = NSRange(location: p, length: 0)
            return s.attribute(CardStyle.item, at: p, longestEffectiveRange: &r, in: NSRange(location: p, length: s.length - p)) == nil ? NSRange(location: p, length: 0) : r
        }

        private func paragraphs(_ r: NSRange) -> [Int] {
            guard let s = view?.textStorage else { return [] }
            let all = s.string as NSString
            let p = all.paragraphRange(for: r)
            var out: [Int] = []
            var i = p.location
            repeat {
                let q = all.paragraphRange(for: NSRange(location: i, length: 0))
                out.append(q.location)
                if NSMaxRange(q) == i { break }
                i = NSMaxRange(q)
            } while i < NSMaxRange(p)
            return out
        }

        /// أرقامُ البنود بعد كلّ تغيير: من واحدٍ في كلّ قائمة
        private func number() {
            guard let v = view else { return }
            let s = v.textStorage
            guard s.length > 0 else { return }
            var n = 0
            var caret = v.selectedRange
            var i = 0
            while i < s.length {
                let q = (s.string as NSString).paragraphRange(for: NSRange(location: i, length: 0))
                if q.location < s.length, (s.attribute(CardStyle.item, at: q.location, effectiveRange: nil) as? String) == "ol" {
                    n += 1
                    let m = mark(at: q.location)
                    let want = style.marker("ol", n)
                    if (s.string as NSString).substring(with: m) != want.string {
                        s.replaceCharacters(in: m, with: want)
                        let d = want.length - m.length
                        if caret.location > m.location { caret.location = max(m.location, caret.location + d) }
                        v.selectedRange = caret
                        i = NSMaxRange(q) + d
                        continue
                    }
                } else { n = 0 }
                if NSMaxRange(q) <= i { break }
                i = NSMaxRange(q)
            }
        }

        func emit() {
            guard let v = view else { return }
            if v.markedTextRange == nil { style.dress(v.textStorage) }
            v.invalidateIntrinsicContentSize()
            let blank = v.textStorage.string.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            last = blank ? "" : CardStyle.html(v.textStorage)
            change(last)
        }

        func sync() {
            guard let v = view else { return }
            var a = v.typingAttributes
            let r = v.selectedRange
            if r.length > 0, r.location < v.textStorage.length { a = v.textStorage.attributes(at: r.location, effectiveRange: nil) }
            var on = Set<NSAttributedString.Key>()
            for k in [CardStyle.bold, CardStyle.italic, CardStyle.under] { if (a[k] as? Bool) == true { on.insert(k) } }
            if typing.on != on { typing.on = on }
            let ink = a[CardStyle.ink] as? String, mk = a[CardStyle.mark] as? String
            if typing.ink != ink { typing.ink = ink }
            if typing.mark != mk { typing.mark = mk }
            let p = (v.textStorage.string as NSString).paragraphRange(for: NSRange(location: min(r.location, v.textStorage.length), length: 0)).location
            let it = p < v.textStorage.length ? v.textStorage.attribute(CardStyle.item, at: p, effectiveRange: nil) as? String : nil
            if typing.item != it { typing.item = it }
        }

        /// ‎nil‎ يرفع الصفة
        func flip(_ k: NSAttributedString.Key, _ value: Any?) {
            guard let v = view else { return }
            let r = v.selectedRange
            if r.length == 0 {
                var t = v.typingAttributes
                t[k] = value
                v.typingAttributes = style.fill(t)
            } else {
                let s = v.textStorage
                s.beginEditing()
                s.enumerateAttributes(in: r) { a, sub, _ in
                    guard a[CardStyle.item] == nil else { return }
                    var b = a
                    b[k] = value
                    s.setAttributes(style.fill(b), range: sub)
                }
                s.endEditing()
                emit()
                v.selectedRange = r
            }
            sync()
        }

        func list(_ kind: String) {
            guard let v = view else { return }
            let s = v.textStorage
            let ps = paragraphs(v.selectedRange)
            let on = ps.allSatisfy { $0 < s.length && (s.attribute(CardStyle.item, at: $0, effectiveRange: nil) as? String) == kind }
            var caret = v.selectedRange.location
            s.beginEditing()
            for p in ps.reversed() {
                let m = mark(at: p)
                let new = on ? NSAttributedString() : style.marker(kind, 1)
                s.replaceCharacters(in: m, with: new)
                if caret >= m.location { caret = max(m.location, caret + new.length - m.length) }
            }
            s.endEditing()
            v.selectedRange = NSRange(location: min(max(0, caret), s.length), length: 0)
            v.typingAttributes = style.fill([:])
            number(); emit(); sync()
        }

        /// فراغٌ حول المحدَّد: برقم الأخير أو برقمٍ جديد. وداخلَ فراغٍ قائم: يُرفع
        func cloze(new: Bool) {
            guard let v = view, let re = CardStyle.cloze else { return }
            let s = v.textStorage
            let all = s.string
            let whole = NSRange(location: 0, length: s.length)
            let r = v.selectedRange
            let hits = re.matches(in: all, range: whole)
            if let h = hits.first(where: { NSIntersectionRange($0.range, r).length > 0 || (r.length == 0 && r.location > $0.range.location && r.location < NSMaxRange($0.range)) }), !new {
                let inner = h.range(at: 1)
                s.beginEditing()
                s.deleteCharacters(in: NSRange(location: NSMaxRange(h.range) - 2, length: 2))
                s.deleteCharacters(in: NSRange(location: h.range.location, length: inner.location - h.range.location))
                refill(NSRange(location: h.range.location, length: inner.length))
                s.endEditing()
                v.selectedRange = NSRange(location: h.range.location, length: inner.length)
                emit()
                return
            }
            let top = hits.compactMap { Int((all as NSString).substring(with: $0.range).drop { !$0.isNumber }.prefix { $0.isNumber }) }.max() ?? 0
            let n = new ? top + 1 : max(1, top)
            var base = v.typingAttributes
            if r.length > 0 { base = s.attributes(at: r.location, effectiveRange: nil) }
            base[CardStyle.item] = nil; base[CardStyle.raw] = nil; base[.attachment] = nil
            let a = style.fill(base)
            let open = NSAttributedString(string: "{{c\(n)::", attributes: a), close = NSAttributedString(string: "}}", attributes: a)
            s.beginEditing()
            s.insert(close, at: NSMaxRange(r))
            s.insert(open, at: r.location)
            s.endEditing()
            v.selectedRange = r.length > 0 ? NSRange(location: r.location + open.length + r.length + close.length, length: 0) : NSRange(location: r.location + open.length, length: 0)
            emit(); sync()
        }

        private func refill(_ r: NSRange) {
            guard let s = view?.textStorage, r.length > 0 else { return }
            s.enumerateAttributes(in: r) { a, sub, _ in s.setAttributes(style.fill(a), range: sub) }
        }

        func insert(tag: String, _ img: UIImage) {
            guard let v = view else { return }
            var a = v.typingAttributes
            a[CardStyle.raw] = tag; a[CardStyle.item] = nil
            a[.attachment] = CardStyle.picture(img, wide: v.bounds.width - 8)
            let t = NSMutableAttributedString(string: "\u{FFFC}", attributes: style.fill(a))
            t.append(NSAttributedString(string: "\n", attributes: style.fill([:])))
            v.textStorage.replaceCharacters(in: v.selectedRange, with: t)
            v.selectedRange = NSRange(location: v.selectedRange.location + t.length, length: 0)
            v.typingAttributes = style.fill([:])
            number(); emit(); sync()
        }

        /// صورُ المتن تصل بعده
        func pictures() {
            guard let s = view?.textStorage, s.length > 0 else { return }
            var tags: [String] = []
            s.enumerateAttribute(CardStyle.raw, in: NSRange(location: 0, length: s.length)) { x, _, _ in if let t = x as? String { tags.append(t) } }
            for t in Set(tags) {
                let src = CardStyle.attr(t, "src").replacingOccurrences(of: "&amp;", with: "&")
                guard let u = CardImage.url(src, variant: nil) else { continue }
                Task { @MainActor [weak self] in
                    guard let img = await ImageLoader.load(u), let self, let v = self.view else { return }
                    let s = v.textStorage
                    s.beginEditing()
                    s.enumerateAttribute(CardStyle.raw, in: NSRange(location: 0, length: s.length)) { x, r, _ in
                        if (x as? String) == t { s.addAttribute(.attachment, value: CardStyle.picture(img, wide: v.bounds.width - 8), range: r) }
                    }
                    s.endEditing()
                    v.invalidateIntrinsicContentSize()
                }
            }
        }
    }

    private var style: CardStyle { CardStyle(size: size, strong: strong, color: UIColor(ink), dark: dark, gold: UIColor(gold)) }

    func makeCoordinator() -> Pen { Pen(id: id, typing: typing, style: style, html: html, change: change) }

    func makeUIView(context: Context) -> UITextView {
        let v = UITextView()
        v.backgroundColor = .clear
        v.isScrollEnabled = false
        v.textContainerInset = UIEdgeInsets(top: 3, left: 0, bottom: 3, right: 0)
        v.textContainer.lineFragmentPadding = 0
        v.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        v.tintColor = UIColor(gold)
        let c = context.coordinator
        c.view = v
        load(v, c)
        v.delegate = c
        return v
    }

    private func load(_ v: UITextView, _ c: Pen) {
        v.attributedText = c.style.read(html)
        v.typingAttributes = c.style.fill([:])
        c.style.dress(v.textStorage)
        c.pictures()
    }

    func updateUIView(_ v: UITextView, context: Context) {
        let c = context.coordinator
        c.change = change
        if c.style.dark != dark || c.style.size != size { c.style = style; c.last = "\u{0}" }
        if html != c.last { c.last = html; load(v, c); v.invalidateIntrinsicContentSize() }
        if typing.wanted == id, !v.isFirstResponder { DispatchQueue.main.async { if typing.wanted == id { v.becomeFirstResponder() } } }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UITextView, context: Context) -> CGSize? {
        guard let w = proposal.width, w.isFinite, w > 0 else { return nil }
        return CGSize(width: w, height: max(30, uiView.sizeThatFits(CGSize(width: w, height: .greatestFiniteMagnitude)).height))
    }
}
