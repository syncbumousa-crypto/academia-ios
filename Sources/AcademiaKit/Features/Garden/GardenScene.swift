import SwiftUI

/// سجلُّ البستان كما يقرؤه الموقع: لصاحب الموقع سجلُّ تجربته كاملًا (‎app.js · bstDemo‎)، وغيرُه بلا أشجار إلى أن يُربط بالمذاكرة
struct GardenLog {
    /// أشجارُ الأيّام من أمس إلى أوّل يوم. ‎nil‎: يومٌ بلا زرع
    let days: [GardenTree?]
    /// كم منها في هذه السنة: عدّادُ الموقع سنتُه «حتى الآن»
    let year: Int

    var planted: Int { days.prefix(year).compactMap { $0 }.count }
    /// التسعُ ساعاتٍ تكتمل عندها الشجرة (‎FULLH‎)
    var hours: Int { Int((Double(days.prefix(year).compactMap { $0?.stage }.reduce(0, +)) * 0.9).rounded()) }
    var streak: Int { days.prefix { $0 != nil }.count }
    var latest: [GardenTree] { Array(days.lazy.compactMap { $0 }.prefix(5)) }

    static let empty = GardenLog(days: [], year: 0)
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
        return GardenLog(days: days, year: (cal.ordinality(of: .day, in: .year, for: now) ?? 1) - 1)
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

/// مشهدُ البستان: سماءٌ وجبالٌ وشمسٌ، وأرضٌ تقف عليها الأشجار — أوّلُها يمينًا بالعربي
struct GardenScene: View {
    let trees: [GardenTree]
    var height: CGFloat = 318
    /// طولُ الشجرة المكتملة
    var tall: CGFloat = 178

    var body: some View {
        ZStack(alignment: .bottom) {
            LinearGradient(stops: [.init(color: Color(hex: 0x3f86c0), location: 0), .init(color: Color(hex: 0x8fbdd0), location: 0.52), .init(color: Color(hex: 0xdfe3c4), location: 0.84)],
                           startPoint: .top, endPoint: .bottom)
            GardenHills().fill(Color(hex: 0x9fb3b3)).opacity(0.75).frame(height: height * 0.36).padding(.bottom, 24)
            GardenSun(top: height * 0.26)
            HStack(alignment: .bottom, spacing: 0) {
                ForEach(trees.indices, id: \.self) { i in
                    GardenTreeView(tree: trees[i], tall: tall).frame(minWidth: 0, maxWidth: .infinity, alignment: .bottom)
                }
            }
            .padding(.horizontal, 6).padding(.bottom, 22)
            LinearGradient(stops: [.init(color: Color(hex: 0x6d9a45), location: 0), .init(color: Color(hex: 0x547a38), location: 0.22),
                                   .init(color: Color(hex: 0x4a3324), location: 0.23), .init(color: Color(hex: 0x3b291e), location: 1)], startPoint: .top, endPoint: .bottom)
                .frame(height: 24)
        }
        .frame(height: height)
        .clipped()
    }
}

/// الشمسُ وهالتُها: يمينَ السماء في اللغتين
struct GardenSun: View {
    let top: CGFloat
    /// بُعدُها عن اليمين من عرض المشهد
    var right: CGFloat = 0.22
    var body: some View {
        GeometryReader { g in
            let at = CGPoint(x: g.size.width * (1 - right) - 23, y: top + 23)
            Circle().fill(RadialGradient(stops: [.init(color: Color(hex: 0xffeeb4, alpha: 0.55), location: 0.3), .init(color: Color(hex: 0xffeeb4, alpha: 0.27), location: 0.64),
                                                 .init(color: Color(hex: 0xffeeb4, alpha: 0), location: 1)], center: .center, startRadius: 0, endRadius: 76))
                .frame(width: 152, height: 152).position(at)
            Circle().fill(Color(hex: 0xfff4cf)).frame(width: 46, height: 46).position(at)
        }
        .environment(\.layoutDirection, .leftToRight)
        .allowsHitTesting(false)
    }
}

/// جبالُ المشهد
private struct GardenHills: Shape {
    func path(in r: CGRect) -> Path {
        let xs: [CGFloat] = [0, 60, 130, 210, 300, 360, 400, 400, 0], ys: [CGFloat] = [62, 32, 66, 14, 64, 38, 58, 100, 100]
        var p = Path()
        for i in xs.indices {
            let at = CGPoint(x: r.minX + xs[i] / 400 * r.width, y: r.minY + ys[i] / 100 * r.height)
            if i == 0 { p.move(to: at) } else { p.addLine(to: at) }
        }
        p.closeSubpath()
        return p
    }
}
