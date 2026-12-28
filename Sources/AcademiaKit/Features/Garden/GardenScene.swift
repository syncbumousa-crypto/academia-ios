import SwiftUI

/// سجلُّ البستان كما يقرؤه الموقع: لصاحب الموقع سجلُّ تجربته كاملًا (‎app.js · bstDemo‎)، وغيرُه بلا أشجار إلى أن يُربط بالمذاكرة
struct GardenLog {
    /// أشجارُ الأيّام من أمس إلى أوّل يوم. ‎nil‎: يومٌ بلا زرع
    let days: [GardenTree?]

    /// له سجلٌّ يُعرض (‎demo‎ في الموقع)
    var kept: Bool { !days.isEmpty }
    /// ساعاتُ السجلّ كلِّه إلى أمس، لرأس «حسابي» (‎paint.hours‎). والتسعُ تكتمل عندها الشجرة (‎FULLH‎)
    var hours: Int { Int((Double(days.compactMap { $0?.stage }.reduce(0, +)) * 0.9).rounded()) }
    func latest(_ n: Int) -> [GardenTree] { Array(days.lazy.compactMap { $0 }.prefix(n)) }

    static let empty = GardenLog(days: [])
    private static let owner = "udbf4a46c9534b8183ddf8400"
    static func of(_ uid: String?) -> GardenLog { uid == owner ? demo() : .empty }

    private static let kinds = ["palm", "sidr", "ghaf", "talh", "zayt", "romman", "loz", "arar", "ward", "khuz"]
    /// ‎bustan.js · records‎: طالبٌ متحمّسٌ بدأ ‎1/1/2025‎
    static func demo(now: Date = .now) -> GardenLog {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = .current
        guard let start = cal.date(from: DateComponents(year: 2025, month: 1, day: 1)) else { return .empty }
        let n = max(1, (cal.dateComponents([.day], from: start, to: cal.startOfDay(for: now)).day ?? 0) + 1)
        func h(_ i: Int, _ k: Double) -> Double { let x = sin(Double(i) * 78.233 + k * 37.7) * 43758.5453; return x - x.rounded(.down) }
        guard n >= 2 else { return .empty }
        let days = (2...n).map { i -> GardenTree? in
            let d = n - i
            guard h(d, 1) < 0.93 else { return nil }
            let kind: Int = min(9, Int(h(d, 3) * 10)), stage: Int = 2 + Int(h(d, 2) * 8.99)
            return GardenTree(kind: kinds[kind], stage: stage)
        }
        return GardenLog(days: days)
    }
}

/// شجرةٌ في المشهد: تُرسم بعيدًا عن خيط الصفحة وتظهر بهدوء
struct GardenTreeView: View {
    let tree: GardenTree
    let tall: CGFloat
    @Environment(\.displayScale) private var scale
    @State private var image: UIImage?

    var body: some View {
        Group {
            if let image { Image(uiImage: image).transition(.opacity) } else { Color.clear.frame(width: 1, height: 1) }
        }
        .fixedSize()
        .task(id: tree) {
            let got = await Flora.shared.image(tree, tall: tall, scale: scale)
            withAnimation(.easeOut(duration: 0.3)) { image = got }
        }
        .accessibilityHidden(true)
    }
}

/// ألوانُ المشهد في ساعته بجدول الموقع نفسِه (‎bustan.js · SKY‎): السماءُ والجبالُ والعشبُ والنجومُ والتربة،
/// والساعةُ ممدودةٌ على مواقيت الرياض: فالغروبُ هنا وهناك في وقتٍ واحد
struct GardenSky {
    private static let night = "0d2329 16393f 2b5558 6f7f6c 8d8262 6d6a50 4d5540 5f7644 4e6039 7a9150 33462f 2c5355 cfe0dc f1f3ea ffd9a0 1 1 1 .0 0 0 .2"
    private static let table: [(h: Double, v: [Double])] = ([
        (4, night),
        (5.2, "14294a 35507a 8a7d9c e0a58f 7f7768 646356 48514a 566f4d 465a40 708a58 30442f 4d5f7c d9c3cf ffd9c0 ffb27a .45 1 .55 .35 .02 0 .5"),
        (6, "3b5f96 8b91b4 eab298 ffd09a a08a68 7c7556 58604a 6a8449 556b3b 8aa455 3a5232 8d8fa8 ffd9c4 ffd9a0 ffb45e .06 1.2 .9 .6 .05 .15 .62"),
        (6.7, "4f8dbf 9cc0d0 f6d3a4 ffe2ac c0a26c 91835a 64704a 7a9748 5f7a3b 9ab857 44603a 9fb0b8 fff0dc ffe3a6 ffd070 0 1.2 1.1 .5 .08 .5 .6"),
        (9, "3580bd 6aaed9 b0d6e8 e6eee4 d4b87e a1945f 6b8652 80a44c 648840 9fc45c 48703a 9dbccb ffffff fff2cc fff2c2 0 .7 .95 .22 .1 .9 .5"),
        (12, "2a74b6 5fa5d6 a6d1e8 dde9ea dbc08a aa9c65 6e8a54 86ab4e 688e42 a5ca60 4b763d 98bbd0 ffffff fff6dc fff5d2 0 .7 .75 .16 .11 .95 .46"),
        (15.4, "3a83ba 7db3d0 d3dcc6 f6dda8 d9b878 a7915a 6f854c 88a24a 6b8a3e aebf5a 4b713a a6b5b4 fffaf0 ffe7ac ffe59c 0 .8 1.05 .34 .1 .9 .55"),
        (17.5, "41609a b58599 f7a66c ffcf7c c2915c 927350 646a45 7d8c44 617238 a0a950 465a36 a07c86 ffd2ac ffc67c ffab4e 0 1.3 1.15 .6 .07 .75 .6"),
        (18.3, "2b3a70 82557f e27a5c ffb76a 9d7857 77604c 535841 687542 535f38 87904c 3b4a31 74566f ffb59b ffae74 ff8a3c .12 1.3 .7 .6 .04 .4 .62"),
        (19.1, "15264a 3a3e6b 86597a cf8f78 817259 646050 484f41 596c44 4a5a3a 73864f 31432f 46466a d0a8b8 ffd9b0 ff8a3c .6 1.1 .6 .35 .01 0 .5"),
        (20, night), (28, night),
    ] as [(Double, String)]).map { h, row in
        (h, row.split(separator: " ").enumerated().flatMap { i, w -> [Double] in
            guard i < 15 else { return [Double(w.hasPrefix(".") ? "0" + w : String(w)) ?? 0] }
            let n = UInt32(w, radix: 16) ?? 0
            return [Double(n >> 16 & 255), Double(n >> 8 & 255), Double(n & 255)]
        })
    }
    private static let sun: [(h: Double, v: [Double])] = [(5.5, [94, 84]), (6.3, [90, 66]), (7.5, [82, 46]), (9.5, [69, 27]), (12, [50, 18]), (14.5, [32, 25]), (16.6, [17, 44]), (18, [10, 62]), (18.7, [6, 84])]
    private static let moon: [(h: Double, v: [Double])] = [(18.4, [90, 84]), (19.4, [80, 50]), (20.5, [62, 27]), (22, [41, 17]), (23.5, [20, 16]), (25.5, [14, 24]), (27.5, [9, 44]), (29.4, [5, 84])]

    /// ساعةُ الجدول
    let hour: Double
    private let v: [Double]

    init(_ date: Date = .now) {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = .current
        let p = cal.dateComponents([.hour, .minute], from: date)
        hour = Self.stretch(Double(p.hour ?? 12) + Double(p.minute ?? 0) / 60, Self.prayers(Double(cal.ordinality(of: .day, in: .year, for: date) ?? 1)))
        v = Self.along(Self.table, hour)
    }

    /// ‎bustan.js · sunQ‎: الفجرُ والشروقُ والظهرُ والعصرُ والمغربُ والعشاء
    private static func prayers(_ n: Double) -> [Double] {
        let b = (n - 81) * 2 * .pi / 364
        let noon: Double = 12 - 1.7 / 15 - (9.87 * sin(2 * b) - 7.53 * cos(b) - 1.5 * sin(b)) / 60
        let tilt: Double = 0.4093 * sin((284 + n) * 2 * .pi / 365)
        let a: Double = acos(-tan(0.431) * tan(tilt)) * 12 / .pi + 0.06
        return [noon - a - 1.35, noon - a, noon, noon + 3.05, noon + a, noon + a + 1.5]
    }
    private static func stretch(_ h: Double, _ q: [Double]) -> Double {
        let k: [(Double, Double)] = [(0, 0), (q[0] - 1, 4), (q[0], 4.9), (q[1], 6.1), (q[2], 12), (q[3], 15.4), (q[4], 18), (q[5], 19.6), (24, 24)]
        var i = 1
        while i < 8 && h > k[i].0 { i += 1 }
        let (a, x) = k[i - 1], (b, y) = k[i]
        let z: Double = x + (y - x) * (h - a) / (b - a)
        return z < 4 ? z + 24 : z
    }
    private static func along(_ k: [(h: Double, v: [Double])], _ h: Double) -> [Double] {
        var i = 1
        while i < k.count - 1 && k[i].h < h { i += 1 }
        let a = k[i - 1], b = k[i], q = min(1, max(0, (h - a.h) / (b.h - a.h)))
        return zip(a.v, b.v).map { $0 + ($1 - $0) * q }
    }

    func color(_ i: Int) -> Color { Color(.sRGB, red: v[i * 3] / 255, green: v[i * 3 + 1] / 255, blue: v[i * 3 + 2] / 255, opacity: 1) }
    /// دفءُ الشمس على التربة
    var tone: Color { Color(hex: 0xffbe73).opacity(v[49]) }
    var stars: Double { min(1, max(0, v[45])) }
    /// ما في السماء الآن وأين: من مئةٍ من اليسار ومن أعلى السماء
    var orb: (moon: Bool, x: Double, y: Double)? {
        let day = hour >= 5.5 && hour <= 18.7
        let k = day ? Self.sun : Self.moon
        guard day || (hour >= 18.4 && hour <= 29.4) else { return nil }
        let at = Self.along(k, hour)
        return (!day, at[0] / 100, at[1] / 100)
    }
}

/// السماءُ والجبالُ والأرضُ بلا أشجار، في أماكنها من مشهد الموقع (‎bustan.js · poster‎)
struct GardenGround: View {
    let sky: GardenSky
    /// سماكةُ الأرض تحت خطّ العشب، وما يُترك تحتها من التربة
    let depth: CGFloat
    var body: some View {
        ZStack(alignment: .bottom) {
            LinearGradient(stops: [.init(color: sky.color(0), location: 0), .init(color: sky.color(1), location: 0.36), .init(color: sky.color(2), location: 0.62), .init(color: sky.color(3), location: 0.75)],
                           startPoint: .top, endPoint: .bottom)
            if sky.stars > 0.05 { GardenStars().opacity(sky.stars).padding(.bottom, depth + 40) }
            GardenRidge().fill(sky.color(11)).frame(height: 130).padding(.bottom, depth)
            LinearGradient(stops: [.init(color: Color(hex: 0x3a2c22), location: 0), .init(color: Color(hex: 0x3a2c22), location: 0.4), .init(color: Color(hex: 0x43342a), location: 1)], startPoint: .top, endPoint: .bottom)
                .overlay(sky.tone)
                .frame(height: depth)
            LinearGradient(colors: [sky.color(7), sky.color(8)], startPoint: .top, endPoint: .bottom)
                .frame(height: 8).padding(.bottom, max(0, depth - 6))
        }
        .environment(\.layoutDirection, .leftToRight)
        .allowsHitTesting(false)
    }
}

/// نجومٌ مبثوثةٌ في أماكنها كلَّ مرّة
private struct GardenStars: View {
    var body: some View {
        Canvas { c, s in
            for i in 0..<70 {
                func h(_ k: Double) -> Double { let x = sin(Double(i) * 12.9898 + k * 78.233) * 43758.5453; return x - x.rounded(.down) }
                let r = 0.5 + h(3) * 0.8
                c.fill(Path(ellipseIn: CGRect(x: h(1) * s.width, y: h(2) * s.height, width: r * 2, height: r * 2)), with: .color(.white.opacity(0.35 + h(4) * 0.6)))
            }
        }
    }
}

/// جبالُ الأفق بحدودها في الموقع (‎RIDGE‎): تتكرّر كلَّ ‎2200‎
private struct GardenRidge: Shape {
    private static let hills: [[(CGFloat, CGFloat)]] = [
        [(60, 130), (125, 103.4), (190.5, 96.6), (254.6, 58.2), (307.8, 61), (370.4, 43.5), (441.4, 66.3), (502.6, 72.5), (554.8, 113.3), (620, 130)],
        [(860, 130), (928.8, 90), (1000.3, 74.6), (1073.1, 38.7), (1139.7, 87.2), (1212, 95.7), (1280, 130)],
        [(1480, 130), (1540, 107.1), (1605.4, 100.1), (1676.6, 70), (1742.8, 83.3), (1805.8, 45.7), (1859.4, 67), (1934.5, 72.8), (1991.3, 93.4), (2054, 100.4), (2120, 130)],
    ]
    func path(in r: CGRect) -> Path {
        var p = Path()
        var x = r.minX
        while x < r.maxX {
            for hill in Self.hills {
                for (i, at) in hill.enumerated() {
                    let q = CGPoint(x: x + at.0, y: r.maxY - 130 + at.1)
                    if i == 0 { p.move(to: q) } else { p.addLine(to: q) }
                }
                p.closeSubpath()
            }
            x += 2200
        }
        return p
    }
}

/// بستانُك غلافًا: السماءُ بلون ساعتها وفيها شمسُها أو قمرُها، والأشجارُ على أرضها — أوّلُها يمينًا بالعربي
struct GardenScene: View {
    let trees: [GardenTree]
    var height: CGFloat = 236
    /// طولُ الشجرة المكتملة، وسماكةُ الأرض
    var tall: CGFloat = 122
    var depth: CGFloat = 46

    var body: some View {
        let sky = GardenSky()
        ZStack(alignment: .bottom) {
            GardenGround(sky: sky, depth: depth)
                .overlay { if let o = sky.orb { GeometryReader { g in GardenOrb(moon: o.moon).position(x: g.size.width * o.x, y: (g.size.height - depth) * o.y) }.environment(\.layoutDirection, .leftToRight) } }
            // تلالٌ قريبةٌ خلف الأشجار
            GeometryReader { g in
                let w = g.size.width, y = g.size.height - depth
                ForEach(0..<6, id: \.self) { i in
                    let wide: CGFloat = i % 2 == 0 ? 210 : 150, high: CGFloat = i % 3 == 0 ? 92 : 64
                    Ellipse().fill(sky.color(4 + i % 3)).opacity(0.75).frame(width: wide, height: high).position(x: w * (CGFloat(i) + 0.4) / 5.4, y: y)
                }
            }
            .mask(alignment: .top) { Rectangle().padding(.bottom, depth) }
            HStack(alignment: .bottom, spacing: 0) {
                ForEach(trees.indices, id: \.self) { i in
                    GardenTreeView(tree: trees[i], tall: tall).frame(minWidth: 0, maxWidth: .infinity, alignment: .bottom)
                }
            }
            .padding(.horizontal, 6).padding(.bottom, depth - 2)
        }
        .frame(height: height)
        .clipped()
        .accessibilityHidden(true)
    }
}

/// الشمسُ بهالتها، أو القمر
private struct GardenOrb: View {
    let moon: Bool
    var body: some View {
        let glow: UInt32 = moon ? 0xe8f0ee : 0xffeeb4
        Circle().fill(moon ? Color(hex: 0xeef2ee) : Color(hex: 0xfff4cf)).frame(width: 42, height: 42)
            .background {
                Circle().fill(RadialGradient(stops: [.init(color: Color(hex: glow, alpha: moon ? 0.25 : 0.55), location: 0.25), .init(color: Color(hex: glow, alpha: 0), location: 1)], center: .center, startRadius: 0, endRadius: 74))
                    .frame(width: 148, height: 148)
            }
    }
}
