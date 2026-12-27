import SwiftUI
import UIKit

/// كبسولة «توزيع الدرجة»: عنوانها وشريطها
struct GradeChip: View {
    @Environment(\.theme) private var theme
    let items: [GradeItem]
    let rtl: Bool
    let width: CGFloat?
    private var cs: CalmChipStyle { CalmChipStyle(dark: theme.isDark) }

    var body: some View {
        HStack(spacing: 10) {
            Text(L("توزيع الدرجة", "Distribution")).font(.postText(size: 11, weight: .semibold))
                .foregroundStyle(cs.label.opacity(0.85)).fixedSize()
            if items.isEmpty {
                Text(verbatim: "—").font(.postText(size: 11, weight: .heavy)).foregroundStyle(cs.value)
            } else {
                GradeStrip(items: items, rtl: rtl, labelColor: cs.value, mutedColor: cs.label, dark: theme.isDark)
                    .frame(maxWidth: .infinity)
            }
        }
        .padding(.horizontal, 18).padding(.vertical, 7)
        .frame(width: width)
        .frame(maxWidth: width == nil ? .infinity : nil)
        .background(RoundedRectangle(cornerRadius: 28, style: .continuous).fill(cs.fill))
        .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(cs.line, lineWidth: 1))
        .contentShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
    }
}

/// شريط «توزيع الدرجة»: البنود من الأعلى نسبةً للأقلّ، وكلُّ اسمٍ على عمودٍ مستقيمٍ من منتصف شريحته، فوقُ أو تحتُ.
/// يُعرض منها ما تتّسع أسماؤه بلا تلامس، والباقي شرائحُ مطويّةٌ في الطرف تُسحب (أو تُضغط) صفحةً بعد صفحة
struct GradeStrip: View {
    let items: [GradeItem]
    let rtl: Bool
    let labelColor: Color
    let mutedColor: Color
    let dark: Bool

    var body: some View {
        let font = Typeface.current.display(.bold)
        let scale: CGFloat = Live.num("font.scale", 1) * Live.num("font.displayScale", 1)
        GeometryReader { g in
            let plan = GradePlan.make(items, width: g.size.width, font: font, scale: scale)
            GradePager(plan: plan, width: g.size.width, rtl: rtl, labelColor: labelColor, mutedColor: mutedColor, dark: dark)
                .id(plan.key)      // تغيّر العرض أو البنود يبدأ من الصفحة الأولى
        }
        .frame(height: GradePlan.height)
        .environment(\.layoutDirection, .leftToRight)
    }
}

/// الصفحات: كلّ سحبةٍ صفحة. ‎t‎ موضع القارئ بينها (٠ الأولى · ١ الثانية · …)
private struct GradePager: View {
    let plan: GradePlan
    let width: CGFloat
    let rtl: Bool
    let labelColor: Color
    let mutedColor: Color
    let dark: Bool
    @State private var t: Double = 0
    @State private var pos: ScrollPosition

    init(plan: GradePlan, width: CGFloat, rtl: Bool, labelColor: Color, mutedColor: Color, dark: Bool) {
        self.plan = plan; self.width = width; self.rtl = rtl
        self.labelColor = labelColor; self.mutedColor = mutedColor; self.dark = dark
        _pos = State(initialValue: ScrollPosition(edge: rtl ? .trailing : .leading))
    }

    private var count: Int { plan.pages.count }
    private var current: Int { min(count - 1, max(0, Int(t.rounded()))) }

    var body: some View {
        if count == 1 {
            pageView(0)
        } else {
            let stops = plan.stops
            let flip = rtl
            ScrollView(.horizontal) {
                HStack(spacing: 0) {
                    ForEach(rtl ? Array((0..<count).reversed()) : Array(0..<count), id: \.self) { j in
                        pageView(j).opacity(pageFade(j))
                    }
                }
            }
            .scrollIndicators(.hidden)
            .scrollPosition($pos)
            .defaultScrollAnchor(rtl ? .trailing : .leading)
            .scrollTargetBehavior(StopsSnap(stops: stops, rtl: rtl))
            .onScrollGeometryChange(for: Double.self) { g in
                let room = Double(g.contentSize.width) - Double(g.containerSize.width)
                guard room > 1.0 else { return 0.0 }
                let x = Double(g.contentOffset.x)
                return GradePlan.place(flip ? room - x : x, stops)
            } action: { _, new in t = new }
            .overlay(alignment: rtl ? .leading : .trailing) {
                ZStack { ForEach(0..<(count - 1), id: \.self) { j in fold(j) } }
            }
            .overlay(alignment: rtl ? .trailing : .leading) { back }
            .sensoryFeedback(.selection, trigger: current)
        }
    }

    private func pageView(_ j: Int) -> some View {
        GradePageView(page: plan.pages[j], rtl: rtl, labelColor: labelColor, mutedColor: mutedColor, dark: dark, labelOpacity: names(j))
    }

    /// الصفحةُ التالية خفيّةٌ حتّى تُسحب (مكانها الشرائح المطويّة)، والسابقةُ يبقى طرفُها بلونه كما كان — فيُرى الشريط متّصلًا
    private func pageFade(_ j: Int) -> Double {
        let d = Double(j) - t
        if d > 0.0 { return min(1.0, max(0.0, 1.0 - d) * 3.0) }
        return 1.0
    }

    private func names(_ j: Int) -> Double { max(0.0, 1.0 - abs(Double(j) - t) * 2.0) }

    private func go(_ j: Int) {
        guard j >= 0, j < count else { return }
        let stop = plan.stops[j]
        let room = plan.stops[count - 1]
        withAnimation(.smooth(duration: 0.4)) { pos.scrollTo(x: rtl ? room - stop : stop) }
    }

    /// ما بعد الصفحة ‎j‎: ألوانه مرصوصةً تصغر بالتدريج، وتحتها عدده
    private func fold(_ j: Int) -> some View {
        let rest: [GradeSeg] = plan.pages[(j + 1)...].flatMap(\.segs)
        let shown = min(rest.count, GradePlan.maxFolds)
        let e = GradePlan.edge(rest.count)
        let drop: CGFloat = min(CGFloat(2), CGFloat(8) / CGFloat(max(shown, 1)))
        return Button { go(j + 1) } label: {
            ZStack(alignment: .topLeading) {
                ForEach(0..<shown, id: \.self) { i in
                    let x: CGFloat = 5 + CGFloat(i) * 8
                    let tall: CGFloat = max(CGFloat(4), GradePlan.bar - CGFloat(i) * drop)
                    RoundedRectangle(cornerRadius: 2).fill(rest[i].color)
                        .frame(width: 6, height: tall)
                        .position(x: rtl ? e - x : x, y: GradePlan.mid)
                }
                Text(verbatim: "+\(rest.count)").font(.display(size: 12, weight: .bold)).foregroundStyle(mutedColor).fixedSize()
                    .position(x: e / 2, y: GradePlan.lowText)
            }
            .frame(width: e, height: GradePlan.height)
            .contentShape(Rectangle().inset(by: -8))
        }
        .buttonStyle(.plain)
        .opacity(names(j))
        .allowsHitTesting(current == j)
        .frame(width: GradePlan.edge(GradePlan.maxFolds), alignment: rtl ? .leading : .trailing)
        .accessibilityLabel(L("بقيّة البنود: \(rest.count)", "\(rest.count) more items"))
    }

    private var back: some View {
        Button { go(current - 1) } label: {
            Image(systemName: rtl ? "chevron.right" : "chevron.left").font(.system(size: 11, weight: .heavy)).foregroundStyle(Color(hex: 0x14233f))
                .position(x: GradePlan.peek / 2, y: GradePlan.mid)
                .frame(width: GradePlan.peek, height: GradePlan.height)
                .contentShape(Rectangle().inset(by: -8))
        }
        .buttonStyle(.plain)
        .opacity(min(1.0, max(0.0, t * 2.0 - 1.0)))
        .allowsHitTesting(current > 0)
        .accessibilityLabel(L("رجوع", "Back"))
    }
}

/// كلُّ سحبةٍ تقف على صفحة، ولا تتخطّى أكثر من واحدة
private struct StopsSnap: ScrollTargetBehavior {
    let stops: [CGFloat]
    let rtl: Bool

    func updateTarget(_ target: inout ScrollTarget, context: TargetContext) {
        let room = context.contentSize.width - context.containerSize.width
        guard room > 1, stops.count > 1 else { return }
        let from = nearest(rtl ? room - context.originalTarget.rect.minX : context.originalTarget.rect.minX)
        let want = nearest(rtl ? room - target.rect.minX : target.rect.minX)
        let j = min(from + 1, max(from - 1, want))
        target.rect.origin.x = rtl ? room - stops[j] : stops[j]
    }

    private func nearest(_ x: CGFloat) -> Int {
        stops.indices.min { abs(stops[$0] - x) < abs(stops[$1] - x) } ?? 0
    }
}

/// رسمُ صفحة. الإحداثيّات من بداية القراءة، وتُقلب عند الرسم
private struct GradePageView: View {
    let page: GradePage
    let rtl: Bool
    let labelColor: Color
    let mutedColor: Color
    let dark: Bool
    let labelOpacity: Double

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
                            Text(verbatim: s.pct).font(.display(size: 11, weight: .bold))
                                .foregroundStyle(Color(hex: 0x14233f)).fixedSize().opacity(labelOpacity)
                        }
                        .frame(width: s.w, height: bar)
                        .position(x: fx(s.x + s.w / 2), y: bar / 2)
                }
            }
            .frame(width: page.width, height: bar)
            .clipShape(corners)
            .offset(y: GradePlan.top)

            ForEach(page.segs) { s in
                // العمود: مستقيمٌ دائمًا، من منتصف الشريحة إلى الاسم
                RoundedRectangle(cornerRadius: 1).fill(s.color)
                    .frame(width: 2, height: 6)
                    .position(x: fx(s.x + s.w / 2), y: s.up ? GradePlan.top - 3 : GradePlan.top + bar + 3)
                    .opacity(labelOpacity)
                Text(verbatim: s.label).font(.display(size: 12, weight: .bold)).foregroundStyle(labelColor)
                    .environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight)
                    .fixedSize()
                    .position(x: fx(s.labelX), y: s.up ? GradePlan.highText : GradePlan.lowText)
                    .opacity(labelOpacity)
            }
        }
        .frame(width: page.width, height: GradePlan.height)
    }

    /// زوايا الطرفين المكشوفين وحدهما
    private var corners: UnevenRoundedRectangle {
        let start: CGFloat = page.first ? 5 : 0, end: CGFloat = page.last ? 5 : 0
        let l = rtl ? end : start, r = rtl ? start : end
        return UnevenRoundedRectangle(topLeadingRadius: l, bottomLeadingRadius: l, bottomTrailingRadius: r, topTrailingRadius: r)
    }
}

// MARK: الحساب

struct GradeSeg: Identifiable {
    var id: Int
    var label: String
    var pct: String
    var color: Color
    var x: CGFloat = 0
    var w: CGFloat = 0
    var labelX: CGFloat = 0
    var up = false
}

struct GradePage {
    var width: CGFloat
    var segs: [GradeSeg]
    var first = true
    var last = true
}

struct GradePlan {
    static let bar: CGFloat = 14
    static let top: CGFloat = 22
    static let height: CGFloat = 58
    static let mid: CGFloat = 29
    static let highText: CGFloat = 8
    static let lowText: CGFloat = 50
    /// ما يبقى ظاهرًا من الصفحة السابقة (وفيه سهم الرجوع)
    static let peek: CGFloat = 26
    static let maxFolds = 5
    private static let gap: CGFloat = 9

    /// عرضُ الطرف المطويّ لعددٍ من البنود
    static func edge(_ n: Int) -> CGFloat { n == 0 ? 0 : max(CGFloat(24), CGFloat(min(n, maxFolds)) * 8 + 4) }

    var key: String
    var pages: [GradePage]
    /// إزاحةُ التمرير التي تقف عندها كلّ صفحة (من بداية القراءة)
    var stops: [CGFloat]

    /// موضعُ إزاحةٍ بين الصفحات (‎1.5‎ = بين الثانية والثالثة)
    static func place(_ x: Double, _ stops: [CGFloat]) -> Double {
        guard stops.count > 1 else { return 0.0 }
        for j in 1..<stops.count {
            let a = Double(stops[j - 1]), b = Double(stops[j])
            if x < b { return Double(j - 1) + max(0.0, (x - a) / max(1.0, b - a)) }
        }
        return Double(stops.count - 1)
    }

    private final class Box { let plan: GradePlan; init(_ p: GradePlan) { plan = p } }
    nonisolated(unsafe) private static let cache = NSCache<NSString, Box>()

    static func make(_ raw: [GradeItem], width: CGFloat, font: String, scale: CGFloat) -> GradePlan {
        let w: CGFloat = min(CGFloat(1200), max(CGFloat(120), width.rounded(.down)))
        let key = "\(Int(w))|\(font)|\(scale)|" + raw.map { "\($0.id):\($0.name):\($0.pct)" }.joined(separator: "|")
        if let hit = cache.object(forKey: key as NSString) { return hit.plan }
        let plan = compute(raw, w, Ruler(font: font, scale: scale), key)
        cache.setObject(Box(plan), forKey: key as NSString)
        return plan
    }

    private static func compute(_ raw: [GradeItem], _ w: CGFloat, _ ruler: Ruler, _ key: String) -> GradePlan {
        // من الأعلى نسبةً للأقلّ، وكلُّ بندٍ يحتفظ بلونه كالموقع
        let items = raw.sorted { $0.pct != $1.pct ? $0.pct > $1.pct : $0.id < $1.id }
        // تكفيها صفحة؟ (والناقص من المئة يبقى فارغًا)
        let sum = items.reduce(0.0) { $0 + max(0.0, $1.pct) }
        if let one = page(items, w, filled: min(1.0, sum / 100.0), ruler) ?? page(items, w, filled: 1.0, ruler) {
            return GradePlan(key: key, pages: [one], stops: [0])
        }
        // وإلّا ففي كلّ صفحةٍ أكثرُ ما تتّسع أسماؤه، والباقي بعدها
        var pages: [GradePage] = []
        var stops: [CGFloat] = []
        var run: CGFloat = 0
        var i = 0
        while i < items.count {
            let lead: CGFloat = pages.isEmpty ? 0 : peek
            var made: GradePage?
            var n = items.count - i
            while made == nil {
                let part = Array(items[i..<(i + n)])
                let room: CGFloat = w - lead - edge(items.count - i - n)
                made = page(part, room, filled: 1.0, ruler, force: n == 1)
                if made == nil { n -= 1 }
            }
            guard var p = made else { break }
            p.first = pages.isEmpty
            p.last = i + n == items.count
            stops.append(run - lead)
            run += p.width
            pages.append(p)
            i += n
        }
        return GradePlan(key: key, pages: pages, stops: stops)
    }

    private struct Ruler {
        let name: UIFont, num: UIFont
        init(font: String, scale: CGFloat) {
            name = UIFont(name: font, size: 12 * scale) ?? .boldSystemFont(ofSize: 12 * scale)
            num = UIFont(name: font, size: 11 * scale) ?? .boldSystemFont(ofSize: 11 * scale)
        }
        func label(_ s: String) -> CGFloat { ceil((s as NSString).size(withAttributes: [.font: name]).width) + 2 }
        func pct(_ s: String) -> CGFloat { ceil((s as NSString).size(withAttributes: [.font: num]).width) + 6 }
    }

    /// صفحةٌ بهذه البنود، أو ‎nil‎ إن لم تتّسع نسبُها داخل شرائحها وأسماؤها على أعمدتها
    private static func page(_ items: [GradeItem], _ w: CGFloat, filled: Double, _ ruler: Ruler, force: Bool = false) -> GradePage? {
        var segs: [GradeSeg] = []
        var least: [CGFloat] = [], tw: [CGFloat] = []
        for it in items {
            let pct = it.pct.formatted(.number.precision(.fractionLength(0...1)).locale(Locale(identifier: "en_US_POSIX"))) + "%"
            var name = it.name.isEmpty ? "—" : it.name
            if ruler.label(name) > w {      // أطولُ من الصفحة كلّها
                while name.count > 1, ruler.label(name + "…") > w { name.removeLast() }
                name += "…"
            }
            segs.append(GradeSeg(id: it.id, label: name, pct: pct, color: Color(hex: GradePeek.colors[it.id % GradePeek.colors.count])))
            least.append(ruler.pct(pct))
            tw.append(ruler.label(name))
        }
        guard let widths = share(items.map { max(0.0, $0.pct) }, least, w * CGFloat(filled)) else {
            return force ? alone(segs, w) : nil
        }
        var x: CGFloat = 0
        for i in segs.indices { segs[i].x = x; segs[i].w = widths[i]; x += widths[i] }
        guard let spot = best(tw, segs.map { $0.x + $0.w / 2 }, w) else { return force ? alone(segs, w) : nil }
        for i in segs.indices { segs[i].labelX = spot.x[i]; segs[i].up = spot.up[i] }
        return GradePage(width: w, segs: segs)
    }

    private static func alone(_ segs: [GradeSeg], _ w: CGFloat) -> GradePage {
        var s = segs
        for i in s.indices { s[i].x = 0; s[i].w = w; s[i].labelX = w / 2 }
        return GradePage(width: w, segs: s)
    }

    /// العرضُ بالنسب، ولا تضيق شريحةٌ عن رقمها
    private static func share(_ v: [Double], _ least: [CGFloat], _ full: CGFloat) -> [CGFloat]? {
        guard least.reduce(0, +) <= full else { return nil }
        var fixed = Set<Int>()
        while true {
            var left = full
            var sum = 0.0
            for i in v.indices { if fixed.contains(i) { left -= least[i] } else { sum += v[i] } }
            var out: [CGFloat] = []
            for i in v.indices {
                if fixed.contains(i) { out.append(least[i]) } else { out.append(sum > 0 ? left * CGFloat(v[i] / sum) : 0) }
            }
            guard let low = v.indices.first(where: { !fixed.contains($0) && out[$0] < least[$0] - 0.01 }) else { return out }
            fixed.insert(low)
        }
    }

    private struct Spot { var x: [CGFloat]; var up: [Bool]; var cost: CGFloat }

    /// أفضل قسمةٍ للأسماء بين فوقُ وتحتُ: كلُّ اسمٍ فوق عموده ما أمكن، ولا يخرج العمودُ من تحته أبدًا
    private static func best(_ t: [CGFloat], _ c: [CGFloat], _ w: CGFloat) -> Spot? {
        let n = t.count
        guard n > 0, n <= 10 else { return nil }
        var out: Spot?
        for m in 0..<(1 << n) {
            var ups: [Int] = [], downs: [Int] = []
            for i in 0..<n { if (m >> i) & 1 == 1 { ups.append(i) } else { downs.append(i) } }
            guard let a = row(ups, t, c, w), let b = row(downs, t, c, w) else { continue }
            var x = [CGFloat](repeating: 0, count: n)
            for (k, i) in ups.enumerated() { x[i] = a[k] }
            for (k, i) in downs.enumerated() { x[i] = b[k] }
            var cost: CGFloat = 0
            var ok = true
            for i in 0..<n {
                let d: CGFloat = x[i] - c[i]
                let slack: CGFloat = max(CGFloat(1), t[i] * 0.28)
                if abs(d) > slack { ok = false; break }
                cost += d * d
                if ((m >> i) & 1) != i % 2 { cost += 3 }
            }
            guard ok else { continue }
            if let o = out, o.cost <= cost { continue }
            out = Spot(x: x, up: (0..<n).map { (m >> $0) & 1 == 1 }, cost: cost)
        }
        return out
    }

    /// أقربُ مواضعَ مرتّبةٍ لا تتلامس داخل العرض (انحدارٌ رتيب)، أو ‎nil‎ إن لم تسعها
    private static func row(_ ix: [Int], _ t: [CGFloat], _ c: [CGFloat], _ w: CGFloat) -> [CGFloat]? {
        guard let first = ix.first, let last = ix.last else { return [] }
        var off: [CGFloat] = [0]
        for k in 1..<max(1, ix.count) {
            let pair: CGFloat = (t[ix[k - 1]] + t[ix[k]]) / 2
            off.append(off[k - 1] + pair + gap)
        }
        let end: CGFloat = off[off.count - 1]
        let lo: CGFloat = t[first] / 2
        let hi: CGFloat = w - t[last] / 2 - end
        if hi < lo - 0.01 { return nil }
        var blocks: [(v: CGFloat, n: Int)] = []
        for (k, i) in ix.enumerated() {
            blocks.append((v: c[i] - off[k], n: 1))
            while blocks.count > 1, blocks[blocks.count - 2].v > blocks[blocks.count - 1].v {
                let b = blocks.removeLast(), a = blocks.removeLast()
                let both: CGFloat = a.v * CGFloat(a.n) + b.v * CGFloat(b.n)
                blocks.append((v: both / CGFloat(a.n + b.n), n: a.n + b.n))
            }
        }
        var out: [CGFloat] = []
        for b in blocks {
            let v: CGFloat = min(hi, max(lo, b.v))
            for _ in 0..<b.n { out.append(v + off[out.count]) }
        }
        return out
    }
}
