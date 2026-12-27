import SwiftUI
import UIKit

/// متحكّم الحقل المنسَّق: عريض · مائل · قائمة — كأدوات الموقع (‎.md-fmt‎)
@MainActor @Observable
final class RichController: NSObject, UITextViewDelegate {
    fileprivate(set) var bold = false
    fileprivate(set) var italic = false
    fileprivate(set) var list = false
    fileprivate(set) var empty = true
    @ObservationIgnored fileprivate weak var view: UITextView?
    @ObservationIgnored fileprivate var style = RichStyle()
    @ObservationIgnored fileprivate var changed: (String, String) -> Void = { _, _ in }

    func focus() { view?.becomeFirstResponder() }

    func toggleBold() { flip(RichStyle.boldKey) }
    func toggleItalic() { flip(RichStyle.italicKey) }

    private func flip(_ key: NSAttributedString.Key) {
        guard let v = view else { return }
        if !v.isFirstResponder { v.becomeFirstResponder() }
        let r = v.selectedRange
        if r.length == 0 {
            var t = v.typingAttributes
            t[key] = (t[key] as? Bool) != true
            v.typingAttributes = style.fill(t)
        } else {
            var all = true
            v.textStorage.enumerateAttribute(key, in: r) { x, _, stop in if (x as? Bool) != true { all = false; stop.pointee = true } }
            v.textStorage.beginEditing()
            v.textStorage.enumerateAttributes(in: r) { a, sub, _ in
                var a = a
                a[key] = !all
                v.textStorage.setAttributes(style.fill(a), range: sub)
            }
            v.textStorage.endEditing()
            emit()
        }
        sync()
    }

    /// يجعل أسطر التحديد بنودًا بنقطة، أو يرفع النقطة عنها
    func toggleList() {
        guard let v = view else { return }
        if !v.isFirstResponder { v.becomeFirstResponder() }
        let s = v.textStorage.string as NSString
        let para = s.paragraphRange(for: v.selectedRange)
        var starts: [Int] = []
        var i = para.location
        repeat {
            let p = s.paragraphRange(for: NSRange(location: i, length: 0))
            starts.append(p.location)
            i = NSMaxRange(p)
        } while i < NSMaxRange(para)
        let on = starts.allSatisfy { s.substring(from: $0).hasPrefix(RichStyle.bullet) }
        let mark = NSAttributedString(string: RichStyle.bullet, attributes: style.fill([:]))
        var caret = v.selectedRange.location
        v.textStorage.beginEditing()
        for at in starts.reversed() {
            let has = s.substring(from: at).hasPrefix(RichStyle.bullet)
            if on {
                v.textStorage.deleteCharacters(in: NSRange(location: at, length: 2))
                if at < caret { caret = max(at, caret - 2) }
            } else if !has {
                v.textStorage.insert(mark, at: at)
                if at <= caret { caret += 2 }
            }
        }
        v.textStorage.endEditing()
        v.selectedRange = NSRange(location: min(caret, v.textStorage.length), length: 0)
        emit()
        sync()
    }

    fileprivate func sync() {
        guard let v = view else { return }
        let t = v.typingAttributes
        bold = (t[RichStyle.boldKey] as? Bool) == true
        italic = (t[RichStyle.italicKey] as? Bool) == true
        let s = v.textStorage.string as NSString
        let p = s.paragraphRange(for: NSRange(location: min(v.selectedRange.location, s.length), length: 0))
        list = s.substring(with: p).hasPrefix(RichStyle.bullet)
        empty = s.length == 0
    }

    fileprivate func emit() {
        guard let v = view else { return }
        empty = v.textStorage.length == 0
        v.invalidateIntrinsicContentSize()
        let plain = v.textStorage.string
        if plain.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { changed("", "") }
        else { changed(RichStyle.html(v.textStorage), plain) }
    }

    func textViewDidChange(_ textView: UITextView) { emit() }
    func textViewDidChangeSelection(_ textView: UITextView) { sync() }

    /// سطرٌ جديد في قائمة: يبدأ بنقطة، وعلى بندٍ فارغ يُنهيها
    func textView(_ textView: UITextView, shouldChangeTextIn range: NSRange, replacementText text: String) -> Bool {
        guard text == "\n" else { return true }
        let s = textView.textStorage.string as NSString
        let p = s.paragraphRange(for: NSRange(location: range.location, length: 0))
        let line = s.substring(with: p).trimmingCharacters(in: .newlines)
        guard line.hasPrefix(RichStyle.bullet) else { return true }
        if line == RichStyle.bullet {
            textView.textStorage.deleteCharacters(in: NSRange(location: p.location, length: 2))
            textView.selectedRange = NSRange(location: p.location, length: 0)
        } else {
            textView.textStorage.replaceCharacters(in: range, with: NSAttributedString(string: "\n" + RichStyle.bullet, attributes: textView.typingAttributes))
            textView.selectedRange = NSRange(location: range.location + 3, length: 0)
        }
        emit()
        sync()
        return false
    }
}

struct RichStyle {
    static let boldKey = NSAttributedString.Key("ac.bold")
    static let italicKey = NSAttributedString.Key("ac.italic")
    static let bullet = "• "
    var size: CGFloat = 15
    var color: UIColor = .label
    var rtl = true

    /// يكمل السمات: الخطّ واللون والمحاذاة من علامتَي العريض والمائل
    func fill(_ a: [NSAttributedString.Key: Any]) -> [NSAttributedString.Key: Any] {
        let b = (a[Self.boldKey] as? Bool) == true, i = (a[Self.italicKey] as? Bool) == true
        let p = NSMutableParagraphStyle()
        p.alignment = rtl ? .right : .left
        p.baseWritingDirection = .natural
        p.lineSpacing = 5
        var out: [NSAttributedString.Key: Any] = [.paragraphStyle: p, .foregroundColor: color, Self.boldKey: b, Self.italicKey: i]
        out[.font] = UIFont(name: Typeface.plex.body(b ? .bold : .medium), size: size) ?? .systemFont(ofSize: size, weight: b ? .bold : .medium)
        if i { out[.obliqueness] = 0.2 }
        return out
    }

    // MARK: من HTML وإليه (وسوم الموقع وحدها: ‎b i ul li br‎)

    func read(_ html: String) -> NSAttributedString {
        let out = NSMutableAttributedString()
        var b = 0, i = 0
        var buf = ""
        func flush() {
            guard !buf.isEmpty else { return }
            out.append(NSAttributedString(string: Self.decode(buf), attributes: fill([Self.boldKey: b > 0, Self.italicKey: i > 0])))
            buf = ""
        }
        func line() { flush(); if out.length > 0, !out.string.hasSuffix("\n") { buf = "\n"; flush() } }
        var rest = html.replacingOccurrences(of: "\u{200B}", with: "")[...]
        while let c = rest.first {
            guard c == "<", let end = rest.firstIndex(of: ">") else { buf.append(c); rest = rest.dropFirst(); continue }
            let raw = rest[rest.index(after: rest.startIndex)..<end].lowercased()
            rest = rest[rest.index(after: end)...]
            let shut = raw.hasPrefix("/")
            let name = String(raw.drop { $0 == "/" }.prefix { $0.isLetter || $0.isNumber })
            switch name {
            case "b", "strong": flush(); b = max(0, b + (shut ? -1 : 1))
            case "i", "em": flush(); i = max(0, i + (shut ? -1 : 1))
            case "br": buf += "\n"
            case "li": line(); if !shut { buf = Self.bullet }
            case "p", "div", "ul", "ol": line()
            default: break
            }
        }
        flush()
        while out.string.hasSuffix("\n") { out.deleteCharacters(in: NSRange(location: out.length - 1, length: 1)) }
        return out
    }

    static func html(_ s: NSAttributedString) -> String {
        let all = s.string as NSString
        var out = "", inList = false, first = true
        var at = 0
        while at <= all.length {
            var end = all.range(of: "\n", range: NSRange(location: at, length: all.length - at)).location
            if end == NSNotFound { end = all.length }
            var r = NSRange(location: at, length: end - at)
            let item = all.substring(with: r).hasPrefix(bullet)
            if item { r = NSRange(location: r.location + 2, length: r.length - 2) }
            var line = ""
            if r.length > 0 {
                s.enumerateAttributes(in: r) { a, sub, _ in
                    var t = encode(all.substring(with: sub))
                    if (a[italicKey] as? Bool) == true { t = "<i>\(t)</i>" }
                    if (a[boldKey] as? Bool) == true { t = "<b>\(t)</b>" }
                    line += t
                }
            }
            if item {
                if !inList { out += "<ul>"; inList = true }
                out += "<li>\(line)</li>"
            } else {
                if inList { out += "</ul>"; inList = false } else if !first { out += "<br>" }
                out += line
            }
            first = false
            at = end + 1
        }
        if inList { out += "</ul>" }
        return out
    }

    private static func encode(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;")
    }
    private static func decode(_ s: String) -> String {
        guard s.contains("&") else { return s }
        return s.replacingOccurrences(of: "&nbsp;", with: " ").replacingOccurrences(of: "&lt;", with: "<").replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&quot;", with: "\"").replacingOccurrences(of: "&#39;", with: "'").replacingOccurrences(of: "&amp;", with: "&")
    }
}

/// حقلٌ يُكتب فيه على أرض الصفحة وينمو مع النصّ. لا يمسّ المحفوظ حتّى يُكتب فيه
struct RichField: View {
    @Environment(\.theme) private var theme
    let controller: RichController
    let html: String
    let plain: String
    let placeholder: String
    var size: CGFloat = 15
    /// (‎html‎، النصّ)
    let onChange: (String, String) -> Void

    var body: some View {
        RichTextView(controller: controller, html: html, plain: plain, size: size, color: UIColor(theme.ink), onChange: onChange)
            .overlay(alignment: .topLeading) {
                if controller.empty {
                    Text(placeholder).font(.postText(size: size, weight: .medium)).foregroundStyle(theme.ink.opacity(0.35))
                        .padding(.top, 6).allowsHitTesting(false)
                }
            }
            .accessibilityLabel(placeholder)
    }
}

private struct RichTextView: UIViewRepresentable {
    let controller: RichController
    let html: String
    let plain: String
    let size: CGFloat
    let color: UIColor
    let onChange: (String, String) -> Void

    func makeUIView(context: Context) -> UITextView {
        let v = UITextView()
        v.backgroundColor = .clear
        v.isScrollEnabled = false
        v.textContainerInset = UIEdgeInsets(top: 6, left: 0, bottom: 6, right: 0)
        v.textContainer.lineFragmentPadding = 0
        v.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        v.tintColor = UIColor(Color(hex: 0xe1c172))
        let st = RichStyle(size: size, color: color, rtl: L10n.current == .ar)
        controller.style = st
        controller.view = v
        v.attributedText = html.isEmpty ? NSAttributedString(string: plain, attributes: st.fill([:])) : st.read(html)
        v.typingAttributes = st.fill([:])
        v.delegate = controller
        let blank = v.textStorage.length == 0
        DispatchQueue.main.async { controller.empty = blank }
        return v
    }

    func updateUIView(_ v: UITextView, context: Context) {
        controller.changed = onChange
        guard controller.style.color != color else { return }
        controller.style.color = color
        v.textStorage.addAttribute(.foregroundColor, value: color, range: NSRange(location: 0, length: v.textStorage.length))
        v.typingAttributes = controller.style.fill(v.typingAttributes)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UITextView, context: Context) -> CGSize? {
        guard let w = proposal.width, w.isFinite, w > 0 else { return nil }
        return CGSize(width: w, height: max(34, uiView.sizeThatFits(CGSize(width: w, height: .greatestFiniteMagnitude)).height))
    }
}
