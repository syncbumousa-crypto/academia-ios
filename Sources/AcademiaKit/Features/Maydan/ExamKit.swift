import SwiftUI

/// ألوانُ نافذة الاختبار كما في الموقع: الجوفُ ورقُ البطائق، والرأسُ والذيلُ درجةٌ دونه
struct ExamInk {
    let dark: Bool
    init(_ d: Bool) { dark = d }
    private func pick(_ d: UInt32, _ l: UInt32) -> Color { Color(hex: dark ? d : l) }
    private func veil(_ d: Double, _ l: Double) -> Color { dark ? Color.white.opacity(d) : Color(hex: 0x2c5e65).opacity(l) }
    var bar: Color { pick(0x132226, 0xf7fafa) }
    var field: Color { pick(0x1a2e34, 0xffffff) }
    var text: Color { pick(0xeef5f6, 0x35455c) }
    var strong: Color { pick(0xffffff, 0x14233f) }
    var lab: Color { pick(0xbcd3d8, 0x5d6b82) }
    var line: Color { veil(0.14, 0.18) }
    var soft: Color { veil(0.1, 0.09) }
    var edge: Color { veil(0.22, 0.3) }
    var fill: Color { dark ? Color.white.opacity(0.09) : .white }
    var gold: Color { pick(0xe1c172, 0xa8842e) }
    var onGold: Color { pick(0x14233f, 0xffffff) }
    /// لونُ النوع: أبيضُ خافت، وفي الورق حبرٌ بالشدّة نفسها
    var kind: Color { dark ? Color.white.opacity(0.86) : Color(hex: 0x14233f).opacity(0.84) }
    var ok: Color { pick(0x4e9d57, 0x3f8a52) }
    var no: Color { pick(0xc0455f, 0xb03a52) }
    // السجلُّ و«سويّة»
    var good: Color { pick(0x5cc08a, 0x2f9a63) }
    var bad: Color { pick(0xe5625e, 0xd0453f) }
    var box: Color { dark ? Color.white.opacity(0.06) : Color(hex: 0x14233f).opacity(0.055) }
    // القبّعةُ والمؤقّت
    var capEdge: Color { dark ? Color.black.opacity(0.32) : Color(hex: 0x2c5e65).opacity(0.28) }
    var capTop: Color { dark ? Color(hex: 0xefeae0).opacity(0.07) : Color.white.opacity(0.9) }
    var capDeep: Color { dark ? Color.black.opacity(0.42) : Color(hex: 0x2c5e65).opacity(0.3) }
    var dial: Color { pick(0x233135, 0xe8efef) }
    var dialInk: Color { pick(0xc3d3d8, 0x5d6b82) }

    /// أعلامُ السؤال الستّة
    static let flags = 6
    func flag(_ i: Int) -> Color {
        switch i {
        case 1: return no
        case 2: return Color(hex: 0xd1791f)
        case 3: return gold
        case 4: return ok
        case 5: return pick(0x7fb3bb, 0x2c5e65)
        default: return pick(0xe88f8f, 0xb8564f)
        }
    }
    /// ‎1‎ سؤال · ‎2–10‎ أسئلة · ‎11‎ فأكثرُ سؤال
    static func questions(_ n: Int) -> String { L10n.current == .ar ? (n >= 2 && n <= 10 ? "أسئلة" : "سؤال") : (n == 1 ? "question" : "questions") }
    static func flagName(_ i: Int) -> String {
        [L("أحمر", "Red"), L("كهرماني", "Amber"), L("ذهبي", "Gold"), L("أخضر", "Green"), L("بترولي", "Teal"), L("وردي", "Pink")][max(0, min(5, i - 1))]
    }
}

/// مفتاحٌ صغيرٌ كما في الموقع
struct MiniSwitch: View {
    @Environment(\.theme) private var theme
    @Binding var on: Bool
    var body: some View {
        let ink = ExamInk(theme.isDark)
        Capsule().fill(on ? ink.gold : ink.soft)
            .overlay(Capsule().strokeBorder(on ? .clear : ink.edge, lineWidth: 1))
            .frame(width: 32, height: 18)
            .overlay(alignment: on ? .leading : .trailing) { Circle().fill(on ? ink.onGold : ink.lab).frame(width: 12, height: 12).padding(3) }
            .contentShape(Rectangle().inset(by: -10))
            .onTapGesture { withAnimation(Motion.micro) { on.toggle() } }
            .accessibilityElement().accessibilityAddTraits(.isButton).accessibilityValue(on ? L("مفعّل", "On") : L("مطفأ", "Off"))
    }
}

/// مقسومٌ بعنوانه: المختارُ ذهبيّ — ويلتفّ على سطرين إن ضاق العرض
struct Segments<V: Hashable, Tail: View>: View {
    @Environment(\.theme) private var theme
    /// أيقونةُ النوع بين كلمتي العنوان أو قبلهما
    let head: [Head]
    let options: [(V, String)]
    let pick: V?
    var off = false
    let set: (V) -> Void
    @ViewBuilder var tail: Tail
    enum Head: Hashable { case glyph(String), text(String) }

    var body: some View {
        let ink = ExamInk(theme.isDark)
        FlowLayout(spacing: 3, hug: true) {
            if !head.isEmpty {
                HStack(spacing: 6) {
                    ForEach(head, id: \.self) { h in
                        switch h {
                        case .glyph(let g): GlyphIcon(g, size: 17).foregroundStyle(ink.kind)
                        case .text(let t): Text(t).font(.postText(size: 12.5, weight: .bold)).foregroundStyle(ink.lab)
                        }
                    }
                }
                .padding(.leading, 9).padding(.trailing, 11).frame(height: 33)
                .overlay(alignment: .trailing) { ink.line.frame(width: 1, height: 22) }
                .padding(.trailing, 3)
            }
            ForEach(options, id: \.0) { v, t in
                let on = v == pick
                Button { withAnimation(Motion.micro) { set(v) } } label: {
                    Text(t).font(.postText(size: 13, weight: .semibold)).foregroundStyle(on ? ink.onGold : ink.lab)
                        .padding(.horizontal, 12).frame(height: 33)
                        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(on ? ink.gold : .clear))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
            tail
        }
        .padding(3)
        .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(ink.soft))
        .opacity(off ? 0.45 : 1)
        .allowsHitTesting(!off)
    }
}

extension Segments where Tail == EmptyView {
    init(_ head: [Head] = [], _ options: [(V, String)], _ pick: Binding<V>, off: Bool = false) {
        self.init(head: head, options: options, pick: pick.wrappedValue, off: off, set: { pick.wrappedValue = $0 }) { EmptyView() }
    }
}

/// عددٌ يُكتب بين الخيارات: «[٢٥] دقيقة»
struct NumberBox: View {
    @Environment(\.theme) private var theme
    let unit: String
    let range: ClosedRange<Int>
    @Binding var value: Int
    @State private var text = ""
    @FocusState private var on: Bool
    var body: some View {
        let ink = ExamInk(theme.isDark)
        HStack(spacing: 6) {
            TextField("", text: $text)
                .keyboardType(.numberPad).multilineTextAlignment(.center).focused($on)
                .font(.postText(size: 13, weight: .bold)).monospacedDigit().foregroundStyle(ink.text)
                .frame(width: 50, height: 27)
                .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(ink.fill))
                .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(on ? ink.gold : ink.edge, lineWidth: 1))
            Text(unit).font(.postText(size: 12.5, weight: .semibold)).foregroundStyle(ink.lab)
        }
        .padding(.horizontal, 8).frame(height: 33)
        .onAppear { text = "\(value)" }
        .onChange(of: value) { _, v in if !on { text = "\(v)" } }
        .onChange(of: on) { _, now in if !now { done() } }
    }
    private func done() {
        let n = text.compactMap(\.wholeNumberValue).reduce(0) { min(99_999, $0 * 10 + $1) }
        if n > 0 { value = min(range.upperBound, max(range.lowerBound, n)) }
        text = "\(value)"
    }
}

/// قبّعةُ مفتاحٍ وقولُها: زرُّ الاختبار في كلّ أطواره. تنغرز حين تُضغط
struct KeyCap: View {
    @Environment(\.theme) private var theme
    let sign: String
    var word: String? = nil
    let title: String
    var tint: Color? = nil
    let act: () -> Void
    var body: some View {
        Button(action: act) {
            Text(title).font(.system(size: 14.5, weight: .medium, design: .monospaced)).foregroundStyle(tint ?? ExamInk(theme.isDark).lab).lineLimit(1).fixedSize()
        }
        .buttonStyle(Cap(sign: sign, word: word, ink: ExamInk(theme.isDark)))
        .accessibilityLabel(title)
    }

    private struct Cap: ButtonStyle {
        let sign: String
        let word: String?
        let ink: ExamInk
        func makeBody(configuration c: Configuration) -> some View {
            let r: CGFloat = word == nil ? 12 : 20
            let shape = RoundedRectangle(cornerRadius: r, style: .continuous)
            return HStack(spacing: 11) {
                VStack(spacing: 1) {
                    if let word { Text(verbatim: word).font(.system(size: 11, weight: .medium, design: .monospaced)).kerning(0.5) }
                    Text(verbatim: sign).font(.system(size: word == nil ? 20 : 17, weight: .regular, design: .monospaced))
                }
                .foregroundStyle(c.isPressed ? ink.strong : ink.lab)
                .frame(width: word == nil ? 42 : 64, height: 40)
                .background(shape.fill(ink.bar).overlay(shape.fill(ink.soft)))
                .overlay(shape.strokeBorder(ink.capEdge, lineWidth: 1))
                .overlay(alignment: .top) { Capsule().fill(ink.capTop).frame(height: 1).padding(.horizontal, r * 0.8).padding(.top, 1) }
                .background(shape.fill(ink.bar).overlay(shape.fill(ink.capDeep)).offset(y: c.isPressed ? 1 : 3.5))
                .offset(y: c.isPressed ? 2.5 : 0)
                c.label
            }
            .padding(.vertical, 5)
            .contentShape(Rectangle())
            .animation(.easeOut(duration: 0.1), value: c.isPressed)
        }
    }
}

/// المؤقّت: غَورٌ في سطح الذيل، وأرقامُه تنقلب
struct ExamDial: View {
    @Environment(\.theme) private var theme
    let left: Int
    var body: some View {
        let ink = ExamInk(theme.isDark), warn = left <= 10
        let s = String(format: "%02d:%02d", left / 60, left % 60)
        HStack(spacing: 3) {
            ForEach(Array(s.enumerated()), id: \.offset) { _, c in
                if c == ":" { Text(verbatim: ":").font(.postText(size: 15, weight: .bold)).foregroundStyle((warn ? ink.no : ink.dialInk).opacity(0.7)) }
                else {
                    Text(verbatim: String(c)).font(.postText(size: 16, weight: .bold)).monospacedDigit().foregroundStyle(warn ? ink.no : ink.dialInk)
                        .contentTransition(.numericText(countsDown: true))
                        .frame(width: 18, height: 25)
                        .background(RoundedRectangle(cornerRadius: 4, style: .continuous).fill(ink.dial))
                        .overlay { Rectangle().fill((theme.isDark ? Color.white : Color(hex: 0x2c5e65)).opacity(0.1)).frame(height: 1) }
                }
            }
        }
        .environment(\.layoutDirection, .leftToRight)
        .animation(.smooth(duration: 0.35), value: left)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L("بقي \(s)", "\(s) left"))
    }
}

/// مربّعُ النسبة: يمتلئ أخضرَ بقدر الصحّ ثمّ أحمرَ بقدر الخطأ، وما بقي أرضيّتُه
struct ScoreFill: View {
    @Environment(\.theme) private var theme
    let score: ExamRecord.Score
    var body: some View {
        let ink = ExamInk(theme.isDark)
        let n = CGFloat(max(1, score.n)), a = CGFloat(score.ok) / n, b = CGFloat(score.no) / n
        HStack(alignment: .firstTextBaseline, spacing: 1) {
            Text(verbatim: "\(score.percent)").font(.postText(size: 13.5, weight: .heavy)).monospacedDigit()
            Text(verbatim: "%").font(.postText(size: 10, weight: .heavy))
        }
        .environment(\.layoutDirection, .leftToRight)
        .foregroundStyle(ink.strong)
        .frame(minWidth: 62).frame(height: 28)
        .background {
            GeometryReader { g in
                HStack(spacing: 0) {
                    ink.good.opacity(0.26).frame(width: g.size.width * a)
                    ink.bad.opacity(0.26).frame(width: g.size.width * b)
                    ink.box
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

struct ScoreBox: View {
    @Environment(\.theme) private var theme
    let text: String
    var strong = false
    var body: some View {
        let ink = ExamInk(theme.isDark)
        Text(text).font(.postText(size: 12.5, weight: strong ? .semibold : .medium)).monospacedDigit().lineLimit(1)
            .foregroundStyle(strong ? ink.strong : ink.lab)
            .padding(.horizontal, 10).frame(height: 28)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(ink.box))
            .fixedSize()
    }
}

/// أخبارُ البطاقة كما في ذيل نافذتها: من حفظها ومن رآها وما قيل فيها، ثمّ من أصابها ومن أخطأها
struct FactCluster: View {
    @Environment(\.theme) private var theme
    let comments: Int
    let right: Int
    let wrong: Int
    /// في الضيق سطرٌ واحد
    var flat = false
    var body: some View {
        Group {
            if flat { HStack(spacing: 9) { news; people } }
            else { VStack(spacing: 1) { HStack(spacing: 12) { news }; HStack(spacing: 12) { people } } }
        }
        .frame(minHeight: 36).contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L("التعليقات \(comments)، أصابها \(right)، أخطأها \(wrong)", "\(comments) comments, \(right) right, \(wrong) wrong"))
    }
    @ViewBuilder private var news: some View { one("save", 0); one("eye", 0); one("talk", comments) }
    @ViewBuilder private var people: some View { one("ans-ok", right, ExamInk(theme.isDark).ok); one("ans-no", wrong, ExamInk(theme.isDark).no) }
    private func one(_ g: String, _ n: Int, _ c: Color? = nil) -> some View {
        let ink = ExamInk(theme.isDark)
        return HStack(spacing: 3) {
            GlyphIcon(g, size: 15).foregroundStyle(c ?? ink.lab)
            Text(verbatim: "\(n)").font(.postText(size: 12, weight: .bold)).monospacedDigit().foregroundStyle(ink.strong)
        }
        .frame(height: 18)
    }
}

extension ExamRecord.Score { var text: String { L("\(ok) من \(n)", "\(ok) of \(n)") } }

extension SiteDate {
    private static func parts(_ d: Date) -> DateComponents { Calendar(identifier: .gregorian).dateComponents([.month, .day, .hour, .minute], from: d) }
    static func month(_ m: Int) -> String {
        let ar = ["يناير", "فبراير", "مارس", "أبريل", "مايو", "يونيو", "يوليو", "أغسطس", "سبتمبر", "أكتوبر", "نوفمبر", "ديسمبر"]
        let en = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]
        let i = max(0, min(11, m - 1))
        return L(ar[i], en[i])
    }
    /// «27 ديسمبر · 19:25»
    static func moment(_ d: Date) -> String {
        let p = parts(d)
        return "\(p.day ?? 1) \(month(p.month ?? 1)) · " + String(format: "%02d:%02d", p.hour ?? 0, p.minute ?? 0)
    }
    /// اليوم · أمس · قبل يومين · قبل ن أيام · الأسبوع الماضي · قبل أسبوعين · قبل ن أسابيع · ثمّ التاريخ
    static func when(_ d: Date, now: Date = .now) -> String {
        let cal = Calendar.current
        let n = cal.dateComponents([.day], from: cal.startOfDay(for: d), to: cal.startOfDay(for: now)).day ?? 0
        if n <= 0 { return L("اليوم", "Today") }
        if n == 1 { return L("أمس", "Yesterday") }
        if n == 2 { return L("قبل يومين", "2 days ago") }
        if n < 7 { return L("قبل \(n) أيام", "\(n) days ago") }
        if n < 14 { return L("الأسبوع الماضي", "Last week") }
        if n < 21 { return L("قبل أسبوعين", "2 weeks ago") }
        if n < 60 { return L("قبل \(n / 7) أسابيع", "\(n / 7) weeks ago") }
        let p = parts(d)
        return "\(p.day ?? 1) \(month(p.month ?? 1))"
    }
    /// ‎mm:ss‎ ما دون الساعة، و‎h:mm:ss‎ فوقها
    static func length(_ ms: Int) -> String {
        let t = max(0, Int((Double(ms) / 1000).rounded())), h = t / 3600, m = (t % 3600) / 60, s = t % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%02d:%02d", m, s)
    }
}
