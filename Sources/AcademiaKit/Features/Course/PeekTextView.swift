import SwiftUI

/// كلامٌ منسَّقٌ مرسوم: الأسطرُ نصٌّ واحد، وبنودُ القائمة بعلاماتها وما التفّ منها تحت أوّله، والاقتباسُ فوقها
struct PeekProse: View {
    @Environment(\.theme) private var theme
    @Environment(\.layoutDirection) private var dir
    let text: PeekText
    let size: CGFloat
    let lineSpacing: CGFloat
    var limit: Int? = nil
    /// ما يُلصق بآخر كلمة (سهمُ التوسيع)
    var tail: Text? = nil
    /// جهتُه من كلامه لا من الصفحة (ملاحظةُ الدرجات: ‎dir="auto"‎)
    var auto = false

    private var rtl: Bool { (auto ? RichDoc.isRTL(text.plain) : nil) ?? (dir == .rightToLeft) }

    static func indent(_ size: CGFloat) -> CGFloat { size * 1.25 }

    var body: some View {
        VStack(alignment: .leading, spacing: lineSpacing * 0.7) {
            if let q = text.quote {
                Text(verbatim: bidi(q)).font(.postText(size: size * 0.92, weight: .regular)).foregroundStyle(theme.ink.opacity(0.72)).lineSpacing(3)
                    .padding(.leading, 11)
                    .overlay(alignment: .leading) { Capsule().fill((theme.isDark ? Color(hex: 0x83c5be) : Color(hex: 0x006d77)).opacity(0.5)).frame(width: 3) }
                    .fixedSize(horizontal: false, vertical: true)
            }
            ForEach(Array(text.paras.enumerated()), id: \.offset) { i, p in
                let last = i == text.paras.count - 1
                if let m = p.marker {
                    HStack(alignment: .firstTextBaseline, spacing: 0) {
                        Text(verbatim: m).font(.postText(size: m == "•" ? size : size * 0.92, weight: .semibold)).foregroundStyle(theme.inkSoft)
                            .frame(width: Self.indent(size), alignment: .leading)
                        words(p, last)
                    }
                    .padding(.leading, CGFloat(p.level) * Self.indent(size))
                } else { words(p, last) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight)
    }

    private func words(_ p: PeekText.Para, _ last: Bool) -> some View {
        var t = Text(verbatim: rtl ? "\u{200F}" : "")
        for r in p.runs { t = t + piece(r) }
        if last, let tail { t = t + tail }
        return t.font(.postText(size: size, weight: .regular)).foregroundStyle(theme.ink)
            .lineSpacing(lineSpacing)
            .lineLimit(limit)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func piece(_ r: PeekText.Run) -> Text {
        var t = Text(verbatim: bidi(r.text))
        if r.bold { t = t.font(.postText(size: size, weight: .bold)) }
        if r.italic { t = t.italic() }
        if r.underline { t = t.underline() }
        return t
    }

    /// كلّ سطرٍ يبدأ بعلامة اتّجاهٍ يمينيّة في العربيّة: السطرُ الذي يبدأ بحرفٍ إنجليزيّ («Term 132») كان يُعدّ سطرًا
    /// يساريًّا فيقع «…» والسهم في أوّله لا في آخره
    private func bidi(_ s: String) -> String {
        rtl ? s.replacingOccurrences(of: "\n", with: "\n\u{200F}") : s
    }
}

/// نصٌّ يُقصّ عند عددٍ من الأسطر على عرضه الفعليّ، فيُختم بـ«…» وسهمٍ لصقه يوسّعه (ويطويه) — وتنسيقُه باقٍ مطويًّا ومفتوحًا
struct ClampedText: View {
    @Environment(\.theme) private var theme
    @Environment(\.layoutDirection) private var dir
    let text: PeekText
    let lines: Int
    let size: CGFloat
    let lineSpacing: CGFloat
    @Binding var expanded: Bool
    @State private var width: CGFloat = 0

    /// خطوطُ القياس هي خطوطُ الرسم: العريضُ أعرض
    private struct Fonts: @unchecked Sendable {
        let regular: UIFont, bold: UIFont, indent: CGFloat
        init(_ size: CGFloat) {
            regular = UIFont(name: Typeface.plex.body(.regular), size: size) ?? .systemFont(ofSize: size)
            bold = UIFont(name: Typeface.plex.body(.bold), size: size) ?? .boldSystemFont(ofSize: size)
            indent = PeekProse.indent(size)
        }
    }

    /// عدد الأسطر كما يرصّها النصّ فعلًا (‎TextKit‎) — لا بالارتفاع: سطرٌ عربيّ بحروفٍ إنجليزيّة أو إيموجي أطولُ من
    /// ‎lineHeight‎ فكان القياسُ بالارتفاع يظنّ السطرين ثلاثةً فيقصّ مبكّرًا («Term 132…» وحدها)
    nonisolated private static func lineCount(_ t: PeekText, _ w: CGFloat, _ f: Fonts, rtl: Bool, stop: Int = .max) -> Int {
        var n = 0
        for p in t.paras {
            n += lineCount(p, p.marker == nil ? w : w - f.indent * CGFloat(p.level + 1), f, rtl: rtl)
            if n > stop { break }
        }
        return n
    }

    nonisolated private static func lineCount(_ para: PeekText.Para, _ w: CGFloat, _ f: Fonts, rtl: Bool) -> Int {
        let p = NSMutableParagraphStyle()
        p.baseWritingDirection = rtl ? .rightToLeft : .leftToRight
        var whole = rtl ? "\u{200F}" : "", heavy: [NSRange] = []
        for r in para.runs {
            let s = rtl ? r.text.replacingOccurrences(of: "\n", with: "\n\u{200F}") : r.text
            if r.bold { heavy.append(NSRange(location: whole.utf16.count, length: s.utf16.count)) }
            whole += s
        }
        let storage = NSTextStorage(string: whole, attributes: [.font: f.regular, .paragraphStyle: p])
        for h in heavy { storage.addAttribute(.font, value: f.bold, range: h) }
        let lm = NSLayoutManager()
        let tc = NSTextContainer(size: CGSize(width: max(40, w), height: .greatestFiniteMagnitude))
        tc.lineFragmentPadding = 0
        lm.addTextContainer(tc)
        storage.addLayoutManager(lm)
        lm.ensureLayout(for: tc)
        var n = 0, idx = 0
        let g = lm.numberOfGlyphs
        while idx < g {
            var r = NSRange()
            lm.lineFragmentRect(forGlyphAt: idx, effectiveRange: &r)
            idx = max(idx + 1, NSMaxRange(r)); n += 1
        }
        return n
    }

    private final class Fit { let cut: PeekText?; init(_ c: PeekText?) { cut = c } }
    nonisolated(unsafe) private static let fitCache: NSCache<NSString, Fit> = { let c = NSCache<NSString, Fit>(); c.countLimit = 900; return c }()

    private var fitKey: String { "\(lines)|\(Int(width))|\(size)|\(dir == .rightToLeft)|\(text.key)" }

    /// أطول بدايةٍ (على حدّ كلمة) تتّسع مع «… ⌄» في الأسطر المسموحة — أو nil إن اتّسع النصّ كلّه.
    /// يُحسب خارج الخيط الرئيسيّ: كان قياسُه (عدّةُ رصّاتٍ كاملة لكلّ مساهمة) في رسم الصفحة نفسه، فيعلق فتحُ القسم
    nonisolated private static func fitCompute(_ text: PeekText, _ w: CGFloat, lines: Int, fonts f: Fonts, rtl: Bool) -> PeekText? {
        // لا يُقاس من الطويل إلّا ما قد يسعه السطران (مع سعة): فالنصّ الطويل جدًّا لا يُرصّ كلّه مرّاتٍ
        let cap = max(40, Int(w / max(1, f.regular.pointSize * 0.3))) * (lines + 2)
        let all = text.count, src = text.squeezed
        if all <= cap, lineCount(text, w, f, rtl: rtl, stop: lines) <= lines { return nil }
        let head = src.count > cap ? src.prefix(cap) : src
        let ends = head.wordEnds
        guard !ends.isEmpty else { return nil }
        var lo = 1, hi = ends.count, best = 1
        while lo <= hi {
            let mid = (lo + hi) / 2
            if lineCount(head.prefix(ends[mid - 1]).ending("… oo"), w, f, rtl: rtl, stop: lines) <= lines { best = mid; lo = mid + 1 } else { hi = mid - 1 }
        }
        return head.prefix(ends[best - 1]).ending("… ")
    }

    @State private var computed = ""

    var body: some View {
        // سطران على عرض الجهاز نفسه — فكلُّ مساهمةٍ مطويّةٍ بالقدر نفسه، والسهمُ آخرَ السطر الثاني دائمًا
        // قبل أن يُحسب القصّ: سطران بحدّ النظام (نفس الارتفاع تقريبًا) — فلا يعلق شيءٌ ولا تقفز الصفحة
        let _ = computed            // يُقرأ ليُعاد الرسم حين يصل القصّ المحسوب
        let fit = Self.fitCache.object(forKey: fitKey as NSString)
        let pending = !expanded && fit == nil
        let cut = expanded ? nil : fit?.cut
        let long = expanded || cut != nil
        Button { if long { withAnimation(Motion.morph) { expanded.toggle() } } } label: {
            PeekProse(text: shown(cut, pending), size: size, lineSpacing: lineSpacing, limit: pending ? lines : nil, tail: long ? arrow : nil)
        }
        .buttonStyle(.plain)
        .background { Color.clear.onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 } }
        .task(id: fitKey) {
            guard width > 0, Self.fitCache.object(forKey: fitKey as NSString) == nil else { return }
            let key = fitKey, t = text, w = width, n = lines, f = Fonts(size), rtl = dir == .rightToLeft
            let r = await Task.detached(priority: .userInitiated) { Self.fitCompute(t, w, lines: n, fonts: f, rtl: rtl) }.value
            Self.fitCache.setObject(Fit(r), forKey: key as NSString)
            if !Task.isCancelled { computed = key }
        }
    }

    /// قبل القياس: أوّلُ فقرةٍ وحدَها بسطريها، فلا تُرسم قائمةٌ طويلةٌ ثمّ تُقصّ
    private func shown(_ cut: PeekText?, _ pending: Bool) -> PeekText {
        guard pending else { return cut ?? text }
        var t = text.squeezed
        if t.paras.count > 1 { t.paras = [t.paras[0]] }
        return t
    }

    private var arrow: Text {
        Text(verbatim: expanded ? " " : "")
            + Text(Image(systemName: expanded ? "chevron.up" : "chevron.down")).font(.system(size: 11, weight: .bold)).foregroundStyle(theme.inkSoft)
    }
}
