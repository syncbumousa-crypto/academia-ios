import SwiftUI
import UIKit

/// كبسولة «توزيع الدرجة»: عنوانها وشريطها. ولكلّ نسخةٍ (في المساهمة وفي المنبثقة) حالُها
struct GradeChip: View {
    @Environment(\.theme) private var theme
    let items: [GradeItem]
    let rtl: Bool
    let width: CGFloat?
    /// البنود الصغيرة مفتوحةٌ مكبّرة (سُحب الشريط)
    @State private var zoomed = false
    private var cs: CalmChipStyle { CalmChipStyle(dark: theme.isDark) }

    var body: some View {
        HStack(spacing: 10) {
            // العنوان يصير «مكبّرة» في المكان نفسه — فلا يتغيّر عرض الشريط تحت الإصبع
            ZStack {
                Text(L("توزيع الدرجة", "Distribution")).opacity(zoomed ? 0 : 1)
                Text(L("مكبّرة", "Zoomed")).opacity(zoomed ? 1 : 0)
            }
            .font(.postText(size: 11, weight: .semibold)).foregroundStyle(cs.label.opacity(0.85)).fixedSize()
            .animation(.easeOut(duration: 0.15), value: zoomed)
            if items.isEmpty {
                Text(verbatim: "—").font(.postText(size: 11, weight: .heavy)).foregroundStyle(cs.value)
            } else {
                GradeStrip(items: items, rtl: rtl, labelColor: cs.value, mutedColor: cs.label,
                           dark: theme.isDark, opened: $zoomed)
                    .frame(maxWidth: .infinity)
            }
        }
        .padding(.horizontal, 18).padding(.vertical, 8)
        .frame(width: width)
        .frame(maxWidth: width == nil ? .infinity : nil)
        .background(RoundedRectangle(cornerRadius: 28, style: .continuous).fill(cs.fill))
        .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(cs.line, lineWidth: 1))
        .contentShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
    }
}

/// شريط «توزيع الدرجة» بلا تداخل: البنود من الأعلى نسبةً للأقلّ، والأسماء فوقه وتحته تتباعد بخيوطٍ بلون شرائحها.
/// فإن زحمت، بقيت البنود الكبيرة ظاهرة وطُويت الصغيرة (دون ١٠٪) شرائحَ مرصوصةً في الطرف: تُسحب أو تُضغط فتنفتح مكبّرة
struct GradeStrip: View {
    let items: [GradeItem]
    let rtl: Bool
    let labelColor: Color
    let mutedColor: Color
    let dark: Bool
    /// البنود الصغيرة مفتوحةٌ الآن
    @Binding var opened: Bool

    var body: some View {
        let font = Typeface.current.display(.bold)
        let scale = CGFloat(Live.num("font.scale", 1) * Live.num("font.displayScale", 1))
        GradeStripFrame(items: items, font: font, scale: scale) {
            GeometryReader { g in
                let plan = GradePlan.make(items, width: g.size.width, font: font, scale: scale)
                if let small = plan.small {
                    GradeScroller(plan: plan, small: small, width: g.size.width, rtl: rtl, labelColor: labelColor,
                                  mutedColor: mutedColor, dark: dark, opened: $opened)
                } else {
                    GradePageView(page: plan.main, y: plan.y, height: plan.height, rtl: rtl, labelColor: labelColor,
                                  mutedColor: mutedColor, dark: dark)
                }
            }
        }
        .environment(\.layoutDirection, .leftToRight)
    }
}

/// ارتفاع الشريط من عرضه (الأسماء قد تصير سطرين)
private struct GradeStripFrame: Layout {
    let items: [GradeItem]
    let font: String
    let scale: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let w = proposal.width ?? 240
        let h = GradePlan.make(items, width: w.isFinite ? w : 600, font: font, scale: scale).height
        return CGSize(width: w, height: h)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for s in subviews { s.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size)) }
    }
}

/// صفحتان: الكبيرة ثمّ الصغيرة مكبّرة — والتمرير يستقرّ على إحداهما
private struct GradeScroller: View {
    let plan: GradePlan
    let small: GradePage
    let width: CGFloat
    let rtl: Bool
    let labelColor: Color
    let mutedColor: Color
    let dark: Bool
    @Binding var opened: Bool
    /// ٠ الكبيرة · ١ الصغيرة
    @State private var p: Double = 0
    // الشفافيّات ‎Double‎ صراحةً: خلطُ ‎CGFloat‎ بها داخل ‎.opacity‎ يُلبس على المترجم
    private var mainNames: Double { max(0.0, 1.0 - p * 1.6) }
    private var mainFade: Double { 1.0 - p * 0.6 }
    private var smallNames: Double { max(0.0, p * 2.0 - 1.0) }
    private var smallFade: Double { min(1.0, p * 3.0) }
    private var edgeFade: Double { max(0.0, 1.0 - p * 2.2) }
    @State private var pos: ScrollPosition

    init(plan: GradePlan, small: GradePage, width: CGFloat, rtl: Bool, labelColor: Color, mutedColor: Color,
         dark: Bool, opened: Binding<Bool>) {
        self.plan = plan; self.small = small; self.width = width; self.rtl = rtl
        self.labelColor = labelColor; self.mutedColor = mutedColor; self.dark = dark
        _opened = opened
        _pos = State(initialValue: ScrollPosition(edge: rtl ? .trailing : .leading))
    }

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 0) {
                if rtl { smallPage; mainPage } else { mainPage; smallPage }
            }
        }
        .scrollIndicators(.hidden)
        .scrollPosition($pos)
        .defaultScrollAnchor(rtl ? .trailing : .leading)
        .scrollTargetBehavior(EndsSnap())
        .onScrollGeometryChange(for: Double.self) { g in
            let room = Double(g.contentSize.width) - Double(g.containerSize.width)
            guard room > 1.0 else { return 0.0 }
            let x: Double = min(1.0, max(0.0, Double(g.contentOffset.x) / room))
            return rtl ? 1.0 - x : x
        } action: { _, new in
            p = new
            if opened != (new > 0.5) { opened = new > 0.5 }
        }
        .overlay(alignment: rtl ? .leading : .trailing) { foldedEdge }
        .overlay(alignment: rtl ? .trailing : .leading) { backButton }
        .frame(width: width, height: plan.height)
        .sensoryFeedback(.selection, trigger: opened)
    }

    private var mainPage: some View {
        GradePageView(page: plan.main, y: plan.y, height: plan.height, rtl: rtl, labelColor: labelColor,
                      mutedColor: mutedColor, dark: dark, labelOpacity: mainNames)
            .opacity(mainFade)
    }

    private var smallPage: some View {
        GradePageView(page: small, y: plan.y, height: plan.height, rtl: rtl, labelColor: labelColor,
                      mutedColor: mutedColor, dark: dark, labelOpacity: smallNames)
            .opacity(smallFade)
    }

    private func go(small open: Bool) {
        withAnimation(.smooth(duration: 0.4)) { pos.scrollTo(edge: open == rtl ? .leading : .trailing) }
    }

    /// الطرف: ألوان البنود الصغيرة مرصوصةً تصغر بالتدريج، وتحتها عددها
    private var foldedEdge: some View {
        let n = small.segs.count
        let e = plan.edge
        let drop: CGFloat = min(CGFloat(2), CGFloat(8) / CGFloat(max(n, 1)))
        return Button { go(small: true) } label: {
            ZStack(alignment: .topLeading) {
                ForEach(0..<n, id: \.self) { i in
                    let x: CGFloat = 5 + CGFloat(i) * 8
                    let tall: CGFloat = max(CGFloat(4), GradePlan.bar - CGFloat(i) * drop)
                    RoundedRectangle(cornerRadius: 2).fill(small.segs[i].color)
                        .frame(width: 6, height: tall)
                        .position(x: rtl ? e - x : x, y: plan.y + GradePlan.bar / 2)
                }
                Text(verbatim: "+\(n)").font(.display(size: 12, weight: .bold)).foregroundStyle(mutedColor).fixedSize()
                    .position(x: e / 2, y: plan.y + GradePlan.bar + 14)
            }
            .frame(width: e, height: plan.height)
            .contentShape(Rectangle().inset(by: -8))
        }
        .buttonStyle(.plain)
        .opacity(edgeFade)
        .allowsHitTesting(p < 0.5)
        .accessibilityLabel(L("افتح \(n) بنود صغيرة", "Open \(n) small items"))
    }

    private var backButton: some View {
        Button { go(small: false) } label: {
            Image(systemName: rtl ? "chevron.right" : "chevron.left").font(.system(size: 13, weight: .bold)).foregroundStyle(labelColor)
                .position(x: rtl ? 22 : 8, y: plan.y + GradePlan.bar / 2)
                .frame(width: 30, height: plan.height)
                .contentShape(Rectangle().inset(by: -8))
        }
        .buttonStyle(.plain)
        .opacity(smallNames)
        .allowsHitTesting(p >= 0.5)
        .accessibilityLabel(L("رجوع للبنود الكبيرة", "Back to main items"))
    }
}

/// يستقرّ التمرير على أحد الطرفين
private struct EndsSnap: ScrollTargetBehavior {
    func updateTarget(_ target: inout ScrollTarget, context: TargetContext) {
        let room = max(0, context.contentSize.width - context.containerSize.width)
        target.rect.origin.x = target.rect.minX > room / 2 ? room : 0
    }
}

/// رسمُ صفحة: الشرائح ونسبها، والأسماء وخيوطها. الإحداثيّات من بداية القراءة، وتُقلب عند الرسم
private struct GradePageView: View {
    let page: GradePage
    let y: CGFloat
    let height: CGFloat
    let rtl: Bool
    let labelColor: Color
    let mutedColor: Color
    let dark: Bool
    var labelOpacity: Double = 1

    private func fx(_ x: CGFloat) -> CGFloat { rtl ? page.width - x : x }

    var body: some View {
        let bar = GradePlan.bar
        ZStack(alignment: .topLeading) {
            ZStack(alignment: .topLeading) {
                Rectangle().fill((dark ? Color.white : Color(hex: 0x14233f)).opacity(0.1))
                    .frame(width: page.width, height: bar)
                ForEach(page.segs) { s in
                    Rectangle().fill(s.color)
                        .overlay {
                            if s.showsPct {
                                Text(verbatim: s.pct).font(.display(size: 11, weight: .bold))
                                    .foregroundStyle(Color(hex: 0x14233f)).fixedSize().opacity(labelOpacity)
                            }
                        }
                        .frame(width: max(0, s.w), height: bar)
                        .position(x: fx(s.x + s.w / 2), y: bar / 2)
                }
            }
            .frame(width: page.width, height: bar)
            .clipShape(corners)
            .offset(y: y)

            ForEach(page.segs) { s in
                thread(s).stroke(s.color, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                    .opacity(labelOpacity)
                ForEach(s.lines.indices, id: \.self) { n in
                    line(s, n)
                        .environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight)
                        .fixedSize()
                        .position(x: fx(s.labelX), y: lineY(s, n))
                        .opacity(labelOpacity)
                }
            }
        }
        .frame(width: page.width, height: height)
    }

    /// زوايا الطرفين المكشوفين وحدهما
    private var corners: UnevenRoundedRectangle {
        let start: CGFloat = page.roundStart ? 5 : 0, end: CGFloat = page.roundEnd ? 5 : 0
        let l = rtl ? end : start, r = rtl ? start : end
        return UnevenRoundedRectangle(topLeadingRadius: l, bottomLeadingRadius: l, bottomTrailingRadius: r, topTrailingRadius: r)
    }

    private func line(_ s: GradeSeg, _ n: Int) -> Text {
        let name = Text(verbatim: s.lines[n]).foregroundStyle(labelColor)
        let pct = Text(verbatim: "\u{2066}\(s.pct)\u{2069}").foregroundStyle(mutedColor)
        let full: Text
        if n == s.lines.count - 1, !s.showsPct {
            full = s.lines[n].isEmpty ? pct : name + Text(verbatim: " ") + pct
        } else {
            full = name
        }
        return full.font(.display(size: 12, weight: .bold))
    }

    private func lineY(_ s: GradeSeg, _ n: Int) -> CGFloat {
        let h = GradePlan.line
        let block: CGFloat = CGFloat(s.lines.count) * h
        let top: CGFloat = s.up ? (y - page.thread - block) : (y + GradePlan.bar + page.thread)
        return top + (CGFloat(n) + 0.5) * h
    }

    private func thread(_ s: GradeSeg) -> Path {
        let a = fx(s.x + s.w / 2), b = fx(s.labelX)
        let y0 = s.up ? y : y + GradePlan.bar
        let d: CGFloat = s.up ? -1 : 1
        return Path { q in
            q.move(to: CGPoint(x: a, y: y0))
            q.addLine(to: CGPoint(x: a, y: y0 + 2 * d))
            let near: CGFloat = page.thread - 3, tip: CGFloat = page.thread - 1
            q.addLine(to: CGPoint(x: b, y: y0 + near * d))
            q.addLine(to: CGPoint(x: b, y: y0 + tip * d))
        }
    }
}

// MARK: الحساب

struct GradeSeg: Identifiable {
    var id: Int
    var name: String
    var pct: String
    var color: Color
    var x: CGFloat
    var w: CGFloat
    /// النسبة تسعها الشريحة؟ وإلّا لحقت الاسم
    var showsPct: Bool
    var lines: [String] = []
    var labelW: CGFloat = 0
    var labelX: CGFloat = 0
    var up = false
}

struct GradePage {
    var width: CGFloat
    var segs: [GradeSeg]
    /// طول الخيط بين الشريط والاسم
    var thread: CGFloat = 7
    /// أبعدُ اسمٍ عن منتصف شريحته
    var far: CGFloat = 0
    var roundStart = true
    var roundEnd = true

    var above: CGFloat { side(true) }
    var below: CGFloat { side(false) }
    private func side(_ up: Bool) -> CGFloat {
        let n = segs.filter { $0.up == up }.map(\.lines.count).max() ?? 0
        return n == 0 ? 0 : CGFloat(n) * GradePlan.line + thread
    }
}

struct GradePlan {
    static let bar: CGFloat = 14
    static let line: CGFloat = 14
    private static let gap: CGFloat = 9

    var main: GradePage
    var small: GradePage?
    var edge: CGFloat = 0
    var y: CGFloat
    var height: CGFloat

    private final class Box { let plan: GradePlan; init(_ p: GradePlan) { plan = p } }
    nonisolated(unsafe) private static let cache = NSCache<NSString, Box>()

    static func make(_ raw: [GradeItem], width: CGFloat, font: String, scale: CGFloat) -> GradePlan {
        let w = min(1200, max(120, width.rounded(.down)))
        let key = "\(Int(w))|\(font)|\(scale)|" + raw.map { "\($0.id):\($0.name):\($0.pct)" }.joined(separator: "|")
        if let hit = cache.object(forKey: key as NSString) { return hit.plan }
        let plan = compute(raw, w, Ruler(font: font, scale: scale))
        cache.setObject(Box(plan), forKey: key as NSString)
        return plan
    }

    private static func compute(_ raw: [GradeItem], _ w: CGFloat, _ ruler: Ruler) -> GradePlan {
        // من الأعلى نسبةً للأقلّ، وكلُّ بندٍ يحتفظ بلونه كالموقع
        let items = raw.sorted { $0.pct != $1.pct ? $0.pct > $1.pct : $0.id < $1.id }
        let total = max(100, items.reduce(0) { $0 + max(0, $1.pct) })
        let one = page(items, w, total, ruler)
        let little = items.filter { $0.pct < 10 }
        let sum = little.reduce(0) { $0 + max(0, $1.pct) }
        guard little.count >= 2, little.count < items.count, sum > 0, one.far >= 10 else {
            return GradePlan(main: one, small: nil, y: one.above, height: one.above + bar + one.below)
        }
        let edge = min(w * 0.4, CGFloat(little.count) * 8 + 4)
        var a = page(items.filter { $0.pct >= 10 }, w - edge, total - sum, ruler)
        var b = page(little, w - 32, sum, ruler)
        a.roundEnd = false
        b.roundStart = false
        let y = max(a.above, b.above), low = max(a.below, b.below, 21)
        return GradePlan(main: a, small: b, edge: edge, y: y, height: y + bar + low)
    }

    private struct Ruler {
        let name12: UIFont, name11: UIFont
        init(font: String, scale: CGFloat) {
            name12 = UIFont(name: font, size: 12 * scale) ?? .boldSystemFont(ofSize: 12 * scale)
            name11 = UIFont(name: font, size: 11 * scale) ?? .boldSystemFont(ofSize: 11 * scale)
        }
        func label(_ s: String) -> CGFloat { ceil((s as NSString).size(withAttributes: [.font: name12]).width) + 2 }
        func pct(_ s: String) -> CGFloat { ceil((s as NSString).size(withAttributes: [.font: name11]).width) + 4 }
    }

    private static func page(_ items: [GradeItem], _ w: CGFloat, _ total: Double, _ ruler: Ruler) -> GradePage {
        var x: CGFloat = 0
        var segs: [GradeSeg] = []
        for it in items {
            let sw = w * CGFloat(max(0, it.pct) / max(total, 0.001))
            let pct = it.pct.formatted(.number.precision(.fractionLength(0...1)).locale(Locale(identifier: "en_US_POSIX"))) + "%"
            segs.append(GradeSeg(id: it.id, name: it.name.isEmpty ? "—" : it.name, pct: pct,
                                 color: Color(hex: GradePeek.colors[it.id % GradePeek.colors.count]),
                                 x: x, w: sw, showsPct: sw >= ruler.pct(pct)))
            x += sw
        }
        // سطرٌ واحد، فإن بعُدت الأسماء جُرّب السطران، فإن ضاقت حتّى عنهما قُصّ الأطول
        var pick = segs.map { lines($0, wrap: false, limit: nil, ruler) }
        var spot = best(pick.map(\.1), segs, w)
        if spot == nil || spot!.far > 34 {
            let two = segs.map { lines($0, wrap: true, limit: nil, ruler) }
            if let s2 = best(two.map(\.1), segs, w), spot == nil || s2.far < spot!.far * 0.7 { pick = two; spot = s2 }
        }
        var limit: CGFloat = 110
        while spot == nil, limit > 14 {
            pick = segs.map { lines($0, wrap: true, limit: limit, ruler) }
            spot = best(pick.map(\.1), segs, w)
            limit -= 6
        }
        for i in segs.indices {
            segs[i].lines = pick[i].0
            segs[i].labelW = pick[i].1
            segs[i].labelX = spot?.x[i] ?? (segs[i].x + segs[i].w / 2)
            segs[i].up = spot?.up[i] ?? (i % 2 == 1)
        }
        let far = spot?.far ?? 0
        return GradePage(width: w, segs: segs, thread: far > 3 ? 13 : 7, far: far)
    }

    /// أسطر الاسم وعرضها. والنسبة (إن لم تسعها شريحتها) في آخر السطر الأخير، تُضاف عند الرسم
    private static func lines(_ s: GradeSeg, wrap: Bool, limit: CGFloat?, _ ruler: Ruler) -> ([String], CGFloat) {
        let tail = s.showsPct ? "" : s.pct
        func full(_ t: String, last: Bool) -> String { last && !tail.isEmpty ? (t.isEmpty ? tail : t + " " + tail) : t }
        var out = [s.name]
        if wrap {
            let words = s.name.split(separator: " ").map(String.init)
            var bestW = CGFloat.infinity
            let top = tail.isEmpty ? words.count - 1 : words.count
            if top >= 1 {
                for i in 1...top {
                    let a = words[..<i].joined(separator: " "), b = words[i...].joined(separator: " ")
                    let m = max(ruler.label(a), ruler.label(full(b, last: true)))
                    if m < bestW { bestW = m; out = [a, b] }
                }
            }
        }
        if let limit {
            out = out.enumerated().map { n, t in
                let last = n == out.count - 1
                guard ruler.label(full(t, last: last)) > limit else { return t }
                var c = t
                while c.count > 1, ruler.label(full(c + "…", last: last)) > limit { c = String(c.dropLast()).trimmingCharacters(in: .whitespaces) }
                return c + "…"
            }
        }
        let width = out.enumerated().map { ruler.label(full($1, last: $0 == out.count - 1)) }.max() ?? 0
        return (out, width)
    }

    private struct Spot { var x: [CGFloat]; var up: [Bool]; var far: CGFloat; var cost: CGFloat }

    /// أفضل قسمةٍ للأسماء بين فوقُ وتحتُ: أقلّها إزاحةً، بلا تلامس
    private static func best(_ t: [CGFloat], _ segs: [GradeSeg], _ w: CGFloat) -> Spot? {
        let n = t.count
        guard n > 0 else { return nil }
        let c = segs.map { $0.x + $0.w / 2 }
        var out: Spot?
        // فوق عشرة بنودٍ يُكتفى بالتناوب (القسمات تتضاعف مع كلّ بند)
        let masks: [Int] = n <= 10 ? Array(0..<(1 << n)) : [(0..<n).reduce(0) { $1 % 2 == 1 ? $0 | (1 << $1) : $0 }]
        for m in masks {
            var ups: [Int] = [], downs: [Int] = []
            for i in 0..<n { if (m >> i) & 1 == 1 { ups.append(i) } else { downs.append(i) } }
            guard let a = row(ups, t, c, w), let b = row(downs, t, c, w) else { continue }
            var x = [CGFloat](repeating: 0, count: n)
            for (k, i) in ups.enumerated() { x[i] = a[k] }
            for (k, i) in downs.enumerated() { x[i] = b[k] }
            var cost: CGFloat = 0, far: CGFloat = 0
            for i in 0..<n {
                let d = x[i] - c[i]
                cost += d * d
                if ((m >> i) & 1) != i % 2 { cost += 3 }
                far = max(far, abs(d))
            }
            if out == nil || cost < out!.cost {
                out = Spot(x: x, up: (0..<n).map { (m >> $0) & 1 == 1 }, far: far, cost: cost)
            }
        }
        return out
    }

    /// أقربُ مواضعَ مرتّبةٍ لا تتلامس داخل العرض (انحدارٌ رتيب)، أو ‎nil‎ إن لم تسعها
    private static func row(_ ix: [Int], _ t: [CGFloat], _ c: [CGFloat], _ w: CGFloat) -> [CGFloat]? {
        guard let first = ix.first, let last = ix.last else { return [] }
        var off: [CGFloat] = [0]
        for k in 1..<max(1, ix.count) { off.append(off[k - 1] + (t[ix[k - 1]] + t[ix[k]]) / 2 + gap) }
        let end: CGFloat = off[off.count - 1]
        let lo: CGFloat = t[first] / 2
        let hi: CGFloat = w - t[last] / 2 - end
        if hi < lo - 0.01 { return nil }
        var blocks: [(v: CGFloat, n: CGFloat)] = []
        for (k, i) in ix.enumerated() {
            blocks.append((c[i] - off[k], 1))
            while blocks.count > 1, blocks[blocks.count - 2].v > blocks[blocks.count - 1].v {
                let b = blocks.removeLast(), a = blocks.removeLast()
                blocks.append(((a.v * a.n + b.v * b.n) / (a.n + b.n), a.n + b.n))
            }
        }
        var out: [CGFloat] = []
        for b in blocks {
            for _ in 0..<Int(b.n) { out.append(min(hi, max(lo, b.v)) + off[out.count]) }
        }
        return out
    }
}
