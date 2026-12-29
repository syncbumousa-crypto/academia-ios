import SwiftUI

/// شكلُ اللوح أرقامًا تتحرّك معًا: شريطُه (لوحُ الملخّص وحدَه يمتدّ شريطُه فوق جارَيه) وساقُه وشقّاه.
/// والإحداثيّاتُ إحداثيّاتُ اللوحة كلِّها، من اليسار
struct PaneVec: VectorArithmetic, Sendable {
    var v = SIMD16<Double>(repeating: 0)

    /// (‎`sharp`‎: كم تنقص الزاويةُ عن المعتاد)
    enum I { static let bl = 0, br = 1, top = 2, bb = 3, sl = 4, sr = 5, bottom = 6, nl = 7, nr = 8, sharp = 9 }
    static let notchHeight = 36.0

    static var zero: PaneVec { PaneVec() }
    static func + (a: PaneVec, b: PaneVec) -> PaneVec { PaneVec(v: a.v + b.v) }
    static func - (a: PaneVec, b: PaneVec) -> PaneVec { PaneVec(v: a.v - b.v) }
    static func += (a: inout PaneVec, b: PaneVec) { a.v += b.v }
    static func -= (a: inout PaneVec, b: PaneVec) { a.v -= b.v }
    mutating func scale(by k: Double) { v *= k }
    var magnitudeSquared: Double { (v * v).sum() }

    /// لوحٌ عاديّ: مستطيلٌ بشقّيه
    init(rect r: CGRect, left: CGFloat = 0, right: CGFloat = 0) {
        self.init(band: r, bandBottom: r.minY + min(40, r.height / 2), stem: r.minX...max(r.minX, r.maxX), left: left, right: right)
    }

    /// لوحُ الملخّص: شريطٌ بعرض الأخوات وساقٌ تحته
    init(band r: CGRect, bandBottom: CGFloat, stem: ClosedRange<CGFloat>, left: CGFloat = 0, right: CGFloat = 0) {
        v[I.bl] = Double(r.minX); v[I.br] = Double(r.maxX); v[I.top] = Double(r.minY); v[I.bb] = Double(bandBottom)
        v[I.sl] = Double(stem.lowerBound); v[I.sr] = Double(stem.upperBound); v[I.bottom] = Double(r.maxY)
        v[I.nl] = Double(left); v[I.nr] = Double(right)
    }
    init(v: SIMD16<Double> = .init(repeating: 0)) { self.v = v }

    var path: Path {
        let bl = v[I.bl], br = v[I.br], top = v[I.top], bb = v[I.bb], sl = v[I.sl], sr = v[I.sr], bot = v[I.bottom]
        let nl = max(0, v[I.nl]), nr = max(0, v[I.nr])
        guard br - bl > 0.5, bot - top > 0.5 else { return Path() }
        // قامةُ الشقّ تنمو مع عرضه حتى أيقونةٍ واحدة — فيخرج من الزاوية لا من الحافّة
        let half: Double = (bot - top) / 2
        let hl: Double = min(Self.notchHeight * min(1, nl / 40), half), hr: Double = min(Self.notchHeight * min(1, nr / 40), half)
        let c: Double = max(0, 16 - v[I.sharp])
        let q: [(Double, Double, Double)] = [
            (bl, top, c), (br, top, c), (br, bb, c), (sr, bb, 14),
            (sr, bot - hr, c), (sr - nr, bot - hr, 12), (sr - nr, bot, c),
            (sl + nl, bot, c), (sl + nl, bot - hl, 12), (sl, bot - hl, c),
            (sl, bb, 14), (bl, bb, c)
        ]
        return Self.rounded(q)
    }

    /// زاوية: موضعُها ونصفُ قطرها
    typealias Corner = (Double, Double, Double)
    private static func span(_ a: Corner, _ b: Corner) -> Double {
        let dx: Double = abs(a.0 - b.0), dy: Double = abs(a.1 - b.1)
        return dx + dy
    }

    /// مضلّعٌ بزوايا مدوّرة، محدّبةً كانت أو مقعّرة؛ ونصفُ القطر ينكمش بقدر ما يتّسع له ضلعاه
    static func rounded(_ q: [Corner]) -> Path {
        // النقاطُ المتطابقة تُطوى: لا زاويةَ بين ضلعين أحدُهما بلا طول
        var pts: [Corner] = []
        for p in q {
            if let l = pts.last, span(l, p) < 0.05 { continue }
            pts.append(p)
        }
        if pts.count > 1, span(pts[0], pts[pts.count - 1]) < 0.05 { pts.removeLast() }
        let n = pts.count
        guard n >= 3 else { return Path() }
        var len = [Double](repeating: 0, count: n), want = len
        for i in 0..<n {
            let a = pts[(i + n - 1) % n], b = pts[i], c = pts[(i + 1) % n]
            len[i] = span(b, c)
            // زاويةٌ على استقامة: بلا قوس
            let one: Double = (b.0 - a.0) * (c.1 - b.1)
            let two: Double = (b.1 - a.1) * (c.0 - b.0)
            want[i] = abs(one - two) < 0.01 ? 0 : b.2
        }
        var rad = want
        for i in 0..<n {
            let h = (i + n - 1) % n, j = (i + 1) % n
            let before: Double = want[h] + want[i], after: Double = want[i] + want[j]
            let fa: Double = before > 0 ? min(1, len[h] / before) : 1
            let fb: Double = after > 0 ? min(1, len[i] / after) : 1
            rad[i] = want[i] * min(fa, fb)
        }
        var p = Path()
        let last = pts[n - 1], first = pts[0]
        p.move(to: CGPoint(x: (last.0 + first.0) / 2, y: (last.1 + first.1) / 2))
        for i in 0..<n {
            let a = pts[i], b = pts[(i + 1) % n]
            let c = CGPoint(x: a.0, y: a.1)
            if rad[i] < 0.05 { p.addLine(to: c) } else {
                p.addArc(tangent1End: c, tangent2End: CGPoint(x: b.0, y: b.1), radius: CGFloat(rad[i]))
            }
        }
        p.closeSubpath()
        return p
    }
}

/// عرضُ شقّي اللوح في قاعه، يسارًا ويمينًا: لما يحبّ أن يعانقهما من محتواه
struct PaneNotch: Equatable {
    var left: CGFloat = 0
    var right: CGFloat = 0
    var any: Bool { left + right > 0 }
    static let height = CGFloat(PaneVec.notchHeight)
}
private struct PaneNotchKey: EnvironmentKey { static let defaultValue = PaneNotch() }
extension EnvironmentValues { var paneNotch: PaneNotch { get { self[PaneNotchKey.self] } set { self[PaneNotchKey.self] = newValue } } }

struct PaneShape: Shape {
    var vec: PaneVec
    var animatableData: PaneVec { get { vec } set { vec = newValue } }
    func path(in r: CGRect) -> Path { vec.path }
}

/// قسمةُ اللوحة: من المفتوح والعرض تخرج مواضعُ الألواح والشقوق والأيقونات والمقابض — قاعدةٌ واحدة للكمبيوتر والآيباد والآيفون
struct BoardLayout {
    static let gap: CGFloat = 14
    /// ما تحت الشريط يبدأ بعده باثني عشر
    static let bandGap: CGFloat = 12
    static let slot: CGFloat = 40

    struct Pane {
        var vec: PaneVec
        /// ما يُرسم فيه محتوى اللوح (ساقُ الملخّص تحت شريطه)
        var box: CGRect
        /// شريطُ مجلدات الملخّص
        var band: CGRect = .null
        var notchStart: CGFloat = 0
        var notchEnd: CGFloat = 0
    }
    struct Grip: Identifiable {
        enum Kind: Hashable { case column(PackArea, PackArea), row(PackArea) }
        let kind: Kind
        let center: CGPoint
        let length: CGFloat
        var id: Kind { kind }
    }

    /// الخاناتُ وهي مقفلةٌ كلُّها في إطار الركن: قامتُها والفرجةُ بينها ونصيبُ الملخّص من واحدٍ لأخواته، وكم ترتفع الأيقونةُ عن وسطها لاسمها
    struct Tiles {
        var height: CGFloat
        var gap: CGFloat
        var main: CGFloat
        var lift: CGFloat
    }

    var panes: [PackArea: Pane] = [:]
    var icons: [PackArea: CGPoint] = [:]
    /// مواضعُ المقابض الساكنة بين الخانات
    var marks: [CGFloat] = []
    var grips: [Grip] = []
    var rows: [[PackArea]] = []
    var height: CGFloat = 0
    var width: CGFloat = 0

    static func minWidth(_ a: PackArea) -> CGFloat { a == .videos ? 240 : 220 }

    /// تُرصّ الألواحُ من آخرها: وما لا يتّسع له الصفُّ بأقلّ عرضه يبدأ صفًّا فوقه
    static func pack(_ open: [PackArea], width: CGFloat) -> [[PackArea]] {
        var out: [[PackArea]] = [], cur: [PackArea] = []
        var w: CGFloat = 0
        for a in open.reversed() {
            let m = minWidth(a)
            if cur.isEmpty { cur = [a]; w = m }
            else {
                let more: CGFloat = w + gap + m
                if more <= width + 0.5 { cur.insert(a, at: 0); w = more } else { out.insert(cur, at: 0); cur = [a]; w = m }
            }
        }
        if !cur.isEmpty { out.insert(cur, at: 0) }
        return out
    }

    /// `natural`: طولُ المحتوى لوحِ شجرةٍ (بلا شقّ) · `limit`: أعلى ارتفاعٍ للصفّ · `fill`: ارتفاعٌ تملؤه الصفوف كلُّه (التكبير)
    @MainActor init(areas: [PackArea], state: MaydanState, width: CGFloat, rtl: Bool, limit: CGFloat, fill: CGFloat? = nil, tiles: Tiles? = nil, natural: (PackArea) -> CGFloat?) {
        let open = state.open.filter { areas.contains($0) }
        let gap = Self.gap
        self.width = width
        // يطول الشريطُ بما انفتح من صواني المجلدات، فينزل ما تحته معه
        let bandHeight = state.stripHeight
        rows = Self.pack(open, width: width)

        // الشقوق: المغلقةُ في زاوية البداية من أوّل مفتوحةٍ بعدها، وما ليس بعده مفتوحٌ ففي زاوية النهاية من آخرها
        var starts: [PackArea: [PackArea]] = [:], ends: [PackArea: [PackArea]] = [:]
        for c in areas where !open.contains(c) {
            if let o = open.first(where: { $0.order > c.order }) { starts[o, default: []].append(c) }
            else if let l = open.last { ends[l, default: []].insert(c, at: 0) }
        }

        // ارتفاعُ كلّ صفّ
        var hs: [CGFloat] = []
        for r in rows {
            if let f = r.first, let own = state.rowHeights[f] { hs.append(min(max(own, 170), 900)); continue }
            let ns: [CGFloat] = r.compactMap { natural($0) }
            guard ns.count == r.count else { hs.append(r.contains(.summary) ? limit + bandHeight - 57 : limit); continue }
            let notch: Bool = r.contains { starts[$0] != nil || ends[$0] != nil }
            let own: CGFloat = (ns.max() ?? limit) + (notch ? 30 : 0)
            hs.append(min(limit, max(170, own)))
        }
        if let fill, !hs.isEmpty {
            let free: CGFloat = fill - gap * CGFloat(hs.count - 1)
            let sum: CGFloat = hs.reduce(0, +)
            // الصفوفُ تتقاسم الشاشة، ولا يقلّ صفٌّ عن ٢٦٠ — فتُمرَّر اللوحةُ حينها
            let least: CGFloat = hs.count > 1 ? 260 : 0
            hs = hs.map { h -> CGFloat in max(least, h / sum * free) }
        }

        // من البداية إلى النهاية: ‎s‎ بُعدٌ عن حافّة البداية
        func rect(_ s0: CGFloat, _ s1: CGFloat, _ y0: CGFloat, _ y1: CGFloat) -> CGRect {
            let x: CGFloat = rtl ? width - s1 : s0, w: CGFloat = s1 - s0, h: CGFloat = y1 - y0
            return CGRect(x: x, y: y0, width: max(0, w), height: max(0, h))
        }
        func spot(_ s: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rtl ? width - s : s, y: y) }
        func flat(_ r: CGRect) -> Pane { Pane(vec: PaneVec(rect: r), box: r) }
        func notches(_ a: PackArea) -> (CGFloat, CGFloat) { (CGFloat(starts[a]?.count ?? 0) * Self.slot, CGFloat(ends[a]?.count ?? 0) * Self.slot) }

        if let t = tiles, open.isEmpty {
            let room: CGFloat = width - t.gap * CGFloat(areas.count - 1)
            let sum: CGFloat = areas.reduce(0) { $0 + ($1 == .summary ? t.main : 1) }
            var s: CGFloat = 0
            for a in areas {
                if s > 0 { marks.append(spot(s - t.gap / 2, 0).x) }
                let w: CGFloat = room * (a == .summary ? t.main : 1) / sum
                let b = rect(s, s + w, 0, t.height)
                var p = flat(b)
                p.vec.v[PaneVec.I.sharp] = 4
                panes[a] = p
                icons[a] = CGPoint(x: b.midX, y: b.midY - t.lift)
                s += w + t.gap
            }
            height = t.height
            return
        }

        var y: CGFloat = 0
        for (i, row) in rows.enumerated() {
            let bot: CGFloat = y + hs[i], low: CGFloat = bot - 19.5
            let under: CGFloat = y + bandHeight
            let xs = Self.columns(row, width: width, state: state)
            var s: CGFloat = 0
            let tee = row.contains(.summary) && row.contains { $0 == .references || $0 == .bank }
            let sibs0: CGFloat = row.first == .videos ? xs[0] + gap : 0
            for (j, a) in row.enumerated() {
                let e: CGFloat = s + xs[j]
                let n = notches(a)
                let l: CGFloat = rtl ? n.1 : n.0, r: CGFloat = rtl ? n.0 : n.1
                if a == .summary {
                    let band: CGRect = rect(tee ? sibs0 : s, tee ? width : e, y, bot), stem: CGRect = rect(s, e, under, bot)
                    let vec = PaneVec(band: band, bandBottom: under, stem: stem.minX...stem.maxX, left: l, right: r)
                    let strip = CGRect(x: band.minX, y: y, width: band.width, height: bandHeight)
                    panes[a] = Pane(vec: vec, box: stem, band: strip, notchStart: n.0, notchEnd: n.1)
                } else {
                    let top: CGFloat = tee && a != .videos ? under + Self.bandGap : y
                    let b: CGRect = rect(s, e, top, bot)
                    panes[a] = Pane(vec: PaneVec(rect: b, left: l, right: r), box: b, notchStart: n.0, notchEnd: n.1)
                }
                // أيقوناتُ الشقّين
                for (k, c) in (starts[a] ?? []).enumerated() {
                    let step: CGFloat = CGFloat(k) * Self.slot
                    icons[c] = spot(s + 21 + step, low)
                }
                for (k, c) in (ends[a] ?? []).enumerated() {
                    let step: CGFloat = CGFloat(k) * Self.slot
                    icons[c] = spot(e - 19 - step, low)
                }
                if j > 0 {
                    let t: CGFloat = tee && row[j - 1] != .videos ? under + Self.bandGap : y
                    let mid: CGFloat = (t + bot) / 2
                    grips.append(Grip(kind: .column(row[j - 1], a), center: spot(s - gap / 2, mid), length: bot - t))
                }
                s = e + gap
            }
            if i < rows.count - 1, let f = row.first {
                grips.append(Grip(kind: .row(f), center: CGPoint(x: width / 2, y: bot + gap / 2), length: width))
            }
            y = bot + gap
        }
        height = max(0, y - gap)

        // المغلقةُ لوحٌ بلا عرضٍ حيث ستدخل: فتنزلق منه حين تُفتح وتنطوي إليه حين تُغلق
        for c in areas where !open.contains(c) {
            // وفي إطار الركن تخرج الخانةُ من أيقونتها وتعود إليها
            if tiles != nil, let at = icons[c] { panes[c] = flat(CGRect(x: at.x - 15, y: at.y - 13, width: 30, height: 26)); continue }
            let next = open.first { $0.order > c.order }, prev = open.last { $0.order < c.order }
            if let n = next ?? prev, let p = panes[n] {
                let whole: CGRect = p.band.isNull ? p.box : p.band.union(p.box)
                var alone: Bool = rows.first { $0.contains(n) }?.count == 1
                if alone {
                    let more: [PackArea] = (open + [c]).sorted { $0.order < $1.order }
                    alone = Self.pack(more, width: width).count > rows.count
                }
                if alone {
                    panes[c] = flat(CGRect(x: 0, y: next != nil ? whole.minY : whole.maxY, width: width, height: 0))
                } else {
                    let atStart: Bool = next != nil
                    let x: CGFloat = atStart == rtl ? whole.maxX : whole.minX
                    panes[c] = flat(CGRect(x: x, y: whole.minY, width: 0, height: whole.height))
                }
            } else {
                panes[c] = flat(CGRect(x: 0, y: 0, width: width, height: 0))
                icons[c] = CGPoint(x: width / 2, y: 0)
            }
        }
        // وأيقونةُ المفتوحة في رأس لوحها
        for a in open {
            guard let p = panes[a] else { continue }
            let b = p.band.isNull ? p.box : p.band
            let d: CGFloat = a == .videos ? 18 : a == .references ? 21 : 18.5
            icons[a] = CGPoint(x: rtl ? b.maxX - d : b.minX + d, y: b.minY + (a == .videos ? 15.5 : 18.5))
        }
    }

    /// عروضُ ألواح الصفّ: الشروحُ بعرضها، والمراجعُ والبنكُ ثلثٌ ثلثٌ بجانب الملخّص ونصفٌ بدونه — إلّا ما سحبه القارئ
    @MainActor static func columns(_ row: [PackArea], width: CGFloat, state: MaydanState) -> [CGFloat] {
        guard row.count > 1 else { return [width] }
        var out = [CGFloat](repeating: 0, count: row.count)
        var free = width - gap * CGFloat(row.count - 1)
        if let v = row.firstIndex(of: .videos) {
            let others = row.filter { $0 != .videos }.reduce(CGFloat(0)) { $0 + minWidth($1) }
            // والمشغّلُ مفتوح: يتّسع له لوحُه
            let want = state.playing != nil && !state.videosTouched ? max(state.videosWidth, min(width * 0.42, 420)) : state.videosWidth
            let w = min(max(200, want), max(200, free - others))
            out[v] = w; free -= w
        }
        let rest = row.filter { $0 != .videos }
        guard !rest.isEmpty else { return out }
        if rest.contains(.summary) {
            var used: CGFloat = 0
            for (i, a) in row.enumerated() where a == .references || a == .bank {
                let share = state.shares[a] ?? 1 / 3
                let other = CGFloat(rest.count - 2) * 180
                let w = min(max(180, free * share), max(180, free - 200 - other))
                out[i] = w; used += w
            }
            if let m = row.firstIndex(of: .summary) { out[m] = free - used }
        } else if rest.count == 1, let i = row.firstIndex(of: rest[0]) {
            out[i] = free
        } else if let r = row.firstIndex(of: .references), let b = row.firstIndex(of: .bank) {
            let w = min(max(200, free * (state.shares[.references] ?? 0.5)), free - 200)
            out[r] = w; out[b] = free - w
        }
        return out
    }
}
