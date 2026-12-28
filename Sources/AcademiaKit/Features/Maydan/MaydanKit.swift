import SwiftUI

/// لونٌ يُخلط كما يخلطه الموقع (‎color-mix in srgb‎) — فتخرج الدرجاتُ نفسُها
struct RGB: Hashable, Sendable {
    var r: Double, g: Double, b: Double
    init(_ r: Double, _ g: Double, _ b: Double) { self.r = r; self.g = g; self.b = b }
    init(_ hex: UInt32) {
        r = Double((hex >> 16) & 0xFF) / 255; g = Double((hex >> 8) & 0xFF) / 255; b = Double(hex & 0xFF) / 255
    }
    func mix(_ o: RGB, _ t: Double) -> RGB { RGB(r + (o.r - r) * t, g + (o.g - g) * t, b + (o.b - b) * t) }
    var color: Color { Color(.sRGB, red: r, green: g, blue: b, opacity: 1) }
    static let navy = RGB(0x14233f), white = RGB(0xffffff), mist = RGB(0xcfe0e3)
}

extension PackArea {
    var rgb: RGB {
        switch self {
        case .videos: return RGB(0xee6a7b)
        case .references: return RGB(0xb5d46a)
        case .summary: return RGB(0x5b9cf0)
        case .bank: return RGB(0xa98bf5)
        }
    }
    /// أيقونتُه ورقمُه البطل
    func tone(_ dark: Bool) -> Color { dark ? rgb.color : rgb.mix(.navy, 0.28).color }
    /// الكلمةُ بجانب الرقم
    func word(_ dark: Bool) -> Color { dark ? rgb.mix(.white, 0.45).color : rgb.mix(.navy, 0.45).color }
    /// سطورُ التفاصيل
    func detail(_ dark: Bool) -> Color { dark ? RGB.mist.mix(rgb, 0.35).color : rgb.mix(.navy, 0.58).color }
    /// عمودُ التفاعل
    func faint(_ dark: Bool) -> Color { dark ? rgb.mix(RGB(0x5f8086), 0.4).color : rgb.mix(RGB(0x5d6b82), 0.4).color }

    /// كلمةُ وحدته: شرح · مصدر · مفهوم · سؤال
    var unit: String {
        switch self {
        case .videos: return L("شرح", "videos")
        case .references: return L("مصدر", "sources")
        case .summary: return L("مفهوم", "concepts")
        case .bank: return L("سؤال", "questions")
        }
    }
    var name: String {
        switch self {
        case .videos: return L("مسار الشرح", "Explanations")
        case .references: return L("المراجع", "References")
        case .summary: return L("الملخص", "Summary")
        case .bank: return L("بنك الأسئلة", "Question bank")
        }
    }
}

/// بعرض ما فيه ولا يتعدّى حدًّا: وما زاد يُقصّ عنده
private struct HugWidth: Layout {
    let limit: CGFloat
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let s = subviews.first else { return .zero }
        let w = min(limit, ceil(s.sizeThatFits(.unspecified).width))
        return CGSize(width: w, height: s.sizeThatFits(ProposedViewSize(width: w, height: nil)).height)
    }
    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: b.origin, proposal: ProposedViewSize(width: b.width, height: b.height))
    }
}
/// بقامة ما فيه ولا يتعدّى حدًّا: وما زاد يُمرَّر داخله
private struct HugHeight: Layout {
    let limit: CGFloat
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let s = subviews.first else { return .zero }
        let full = s.sizeThatFits(ProposedViewSize(width: proposal.width, height: nil))
        return CGSize(width: full.width, height: min(limit, ceil(full.height)))
    }
    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: b.origin, proposal: ProposedViewSize(width: b.width, height: b.height))
    }
}
extension View {
    func hug(_ limit: CGFloat) -> some View { HugWidth(limit: limit) { self } }
    func hugHeight(_ limit: CGFloat) -> some View { HugHeight(limit: limit) { self } }
}

// MARK: - الدائرة: الكرةُ للإكمال والحلقةُ للمراحل (`cfSVG`)

/// قوسُ مرحلةٍ في الحلقة: من كسرٍ إلى كسرٍ من الدورة، وفاصلٌ ثابتُ العرض بين الأقواس
private struct StageArc: Shape {
    var from: Double
    var to: Double
    var gap: CGFloat
    var animatableData: AnimatablePair<Double, Double> {
        get { AnimatablePair(from, to) }
        set { from = newValue.first; to = newValue.second }
    }
    func path(in r: CGRect) -> Path {
        let rad: CGFloat = min(r.width, r.height) / 2
        guard rad > 0, to > from else { return Path() }
        let turn: Double = 2 * Double.pi, quarter: Double = Double.pi / 2
        let g: Double = Double(gap / 2 / rad)
        var a: Double = from * turn - quarter + g
        var b: Double = to * turn - quarter - g
        if b <= a { let m: Double = (a + b) / 2; a = m - 0.01; b = m + 0.01 }
        var p = Path()
        p.addArc(center: CGPoint(x: r.midX, y: r.midY), radius: rad, startAngle: .radians(a), endAngle: .radians(b), clockwise: false)
        return p
    }
}

/// ماءُ الإكمال: قطعةُ دائرةٍ تحت سطحه
private struct WaterShape: Shape {
    var level: Double
    var animatableData: Double { get { level } set { level = newValue } }
    func path(in r: CGRect) -> Path {
        let rad = min(r.width, r.height) / 2
        guard level > 0 else { return Path() }
        if level >= 0.999 { return Path(ellipseIn: r) }
        let y = 1 - 2 * level                       // من مركز الدائرة، نصفُ القطر واحد
        let x = (max(0, 1 - y * y)).squareRoot()
        var p = Path()
        let a = atan2(y, -x), b = atan2(y, x)
        p.move(to: CGPoint(x: r.midX - CGFloat(x) * rad, y: r.midY + CGFloat(y) * rad))
        p.addArc(center: CGPoint(x: r.midX, y: r.midY), radius: rad, startAngle: .radians(a), endAngle: .radians(b), clockwise: true)
        p.closeSubpath()
        return p
    }
}

struct StageBall: View {
    @Environment(\.theme) private var theme
    let stat: FolderStat
    var timed = false
    /// قطرُ الكرة — والحلقةُ تخرج عنها إلى ‎١٫٣٧‎ منه
    var size: CGFloat = 22
    /// الشروحُ كرةٌ بلا حلقة
    var ring = true
    /// عددٌ يُكتب بدل عدد الأوراق
    var count: Int? = nil

    private var label: (String, String) {
        if timed { return Self.time(stat.seconds) }
        return Self.number(count ?? stat.leaves)
    }

    static func number(_ n: Int) -> (String, String) {
        if n < 1000 { return ("\(n)", "") }
        let k = Double(n) / 1000
        let s = n < 10000 ? String(format: "%.1f", k).replacingOccurrences(of: ".0", with: "") : "\(Int(k.rounded()))"
        return (s, L("أ", "k"))
    }

    static func time(_ secs: Double) -> (String, String) {
        if secs <= 0 { return ("—", "") }
        if secs < 60 { return ("\(Int(secs.rounded()))", L("ث", "s")) }
        let m = secs / 60
        if m < 60 { return ("\(Int(m.rounded()))", L("د", "m")) }
        let h = m / 60
        return (h < 10 ? String(format: "%.1f", h).replacingOccurrences(of: ".0", with: "") : "\(Int(h.rounded()))", L("س", "h"))
    }

    private var arcs: [(Int, Double, Double)] {
        let v: [Double] = timed ? stat.stageSeconds : stat.stages.map(Double.init)
        let total = v.reduce(0, +)
        guard total > 0 else { return [] }
        var u = 0.0
        var out: [(Int, Double, Double)] = []
        for i in 0..<8 where v[i] > 0 { let f = v[i] / total; out.append((i, u, u + f)); u += f }
        return out
    }

    var body: some View {
        let k = size / 22
        let dark = theme.isDark
        let xs = ring ? arcs : []
        let t = label
        ZStack {
            if ring {
                if xs.isEmpty {
                    Circle().stroke((dark ? Color.white : Color(hex: 0x14233f)).opacity(0.14), lineWidth: 2.6 * k)
                        .frame(width: 25.7 * k, height: 25.7 * k)
                } else {
                    ForEach(xs, id: \.0) { x in
                        StageArc(from: x.1, to: x.2, gap: xs.count > 1 ? 1.5 * k : 0)
                            .stroke(theme.stage(PackCounter.stage(x.0)), style: StrokeStyle(lineWidth: 3 * k))
                            .frame(width: 27.2 * k, height: 27.2 * k)
                    }
                }
            }
            Circle().fill(LinearGradient(colors: dark ? [Color(hex: 0x3d484c), Color(hex: 0x252e31)] : [Color(hex: 0xc7d0d3), Color(hex: 0xa9b5b9)],
                                         startPoint: .top, endPoint: .bottom))
            WaterShape(level: timed ? stat.timeFraction : stat.fraction)
                .fill((dark ? Color(hex: 0x8a9499) : Color(hex: 0x8d989d)).opacity(dark ? 0.55 : 0.62))
            Text(verbatim: t.0)
                .font(.digits(size: (t.0.count <= 2 ? 13.5 : t.0.count == 3 ? 11.5 : 10) * k))
                .tracking(0.3 * k)
                .offset(y: t.1.isEmpty ? 0 : -2.4 * k)
            if !t.1.isEmpty {
                Text(verbatim: t.1).font(.custom("KFUPM-Bold", size: 6.6 * k)).offset(y: 6.2 * k)
            }
        }
        .foregroundStyle(dark ? Color(hex: 0x8a97a1) : .white)
        .shadow(color: dark ? .clear : Color(hex: 0x4b5f6e).opacity(0.25), radius: 0.8, y: 0.8)
        .frame(width: size, height: size)
        .environment(\.layoutDirection, .leftToRight)
    }
}

// MARK: - غلافُ المساهمة: اثنتا عشرة رسمةً بخمس لوحات (`pcScene`)

struct PackCoverView: View {
    @Environment(AppModel.self) private var model
    let entry: MaydanEntry
    let community: Community
    var width: CGFloat = 168

    /// بلا اختيار: رسمةٌ ثابتةٌ من معرّف المساهمة
    static func auto(_ id: String) -> (Int, String) {
        var h: UInt32 = 0
        for u in id.utf16 { h = h &* 31 &+ UInt32(u) }
        let names = ["teal", "navy", "gold", "paper", "slate"]
        return (Int(h % 12) + 1, names[Int((h >> 4) % 5)])
    }

    var body: some View {
        let h = width * 2 / 3
        Group {
            switch entry.pack.art {
            case .image(let s)?:
                RemoteImage(url: APIClient.assetURL(s)) { scene }.scaledToFill()
            case .scene(let n, let c)?:
                PackScene(n: n, palette: c)
            case .book(let y)?:
                if let u = book { BookSlice(url: u, width: width, y: y ?? 50) } else { scene }
            default:
                scene
            }
        }
        .frame(width: width, height: h)
        .clipShape(RoundedRectangle(cornerRadius: width * 0.107, style: .continuous))
        .accessibilityHidden(true)
    }

    private var scene: some View { let a = Self.auto(entry.id); return PackScene(n: a.0, palette: a.1) }
    private var book: URL? { entry.post.code.flatMap { model.catalog(community).coverURL($0) } }
}

/// شريحةٌ من غلاف كتاب المادة بعرضه كلِّه: ‎`y`‎ موضعُها من الأعلى (‎٠‎) إلى الأسفل (‎١٠٠‎)
struct BookSlice: View {
    let url: URL
    let width: CGFloat
    let y: Double
    @State private var tall: CGFloat = 0
    var body: some View {
        let h = width * 2 / 3
        RemoteImage(url: url, contentMode: .fit) { Rectangle().fill(Color.gray.opacity(0.2)).frame(height: h) }
            .frame(width: width)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { tall = $0 }
            .offset(y: -max(0, tall - h) * CGFloat(y / 100))
            .frame(width: width, height: h, alignment: .top)
            .clipped()
    }
}

struct PackScene: View {
    let n: Int
    let palette: String

    private static let palettes: [String: [UInt32]] = [
        "teal": [0x2c5e65, 0x3d7880, 0xd4b36a, 0xe9f1f1], "navy": [0x14233f, 0x26395c, 0xd4b36a, 0xe9eef6],
        "gold": [0xa8842e, 0xc29c48, 0xfbfaf6, 0x14233f], "paper": [0xefe9dc, 0xddd4c1, 0x2c5e65, 0x14233f],
        "slate": [0x46626b, 0x5c7a83, 0xe8d3a0, 0xeef3f4]
    ]

    var body: some View {
        let p = (Self.palettes[palette] ?? Self.palettes["teal"]!).map { Color(hex: $0) }
        Canvas { ctx, sz in
            var c = ctx
            c.scaleBy(x: sz.width / 300, y: sz.height / 200)
            c.fill(Path(CGRect(x: 0, y: 0, width: 300, height: 200)), with: .color(p[0]))
            Pen(c: c, bg: p[0], md: p[1], ac: p[2], ink: p[3]).draw(n)
        }
        .environment(\.layoutDirection, .leftToRight)
    }

    /// رسمُ الموقع بعينه: مستطيلاتٌ ومساراتٌ على لوحة ‎٣٠٠×٢٠٠‎
    private struct Pen {
        let c: GraphicsContext
        let bg: Color, md: Color, ac: Color, ink: Color

        func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ f: Color, _ r: CGFloat = 3, _ op: Double = 1) {
            c.fill(Path(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerRadius: r), with: .color(f.opacity(op)))
        }
        func path(_ d: String, _ f: Color, _ op: Double = 1) { c.fill(Glyph.path(d[...]), with: .color(f.opacity(op))) }
        func line(_ d: String, _ f: Color, _ w: CGFloat, round: Bool = true) {
            c.stroke(Glyph.path(d[...]), with: .color(f), style: StrokeStyle(lineWidth: w, lineCap: round ? .round : .butt, lineJoin: round ? .round : .miter))
        }
        func dot(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ f: Color) { c.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)), with: .color(f)) }
        func turned(_ deg: Double, _ x: CGFloat, _ y: CGFloat, _ body: (Pen) -> Void) {
            var k = c
            k.translateBy(x: x, y: y); k.rotate(by: .degrees(deg)); k.translateBy(x: -x, y: -y)
            body(Pen(c: k, bg: bg, md: md, ac: ac, ink: ink))
        }

        func draw(_ n: Int) {
            switch n {
            case 1: shelf()
            case 2: stack()
            case 3: openBook()
            case 4: lamp()
            case 5: sheet()
            case 6: box()
            case 7: calculator()
            case 8: ribbons()
            case 9: twoShelves()
            case 10: window()
            case 11: marker()
            default: cap()
            }
        }

        func shelf() {
            let xs: [CGFloat] = [30, 52, 70, 96, 112, 140, 160, 186, 204, 232, 252]
            for (i, x) in xs.enumerated() {
                let yi: Int = 40 + (i * 13) % 30, wi: Int = 16 + (i * 5) % 10
                let gold: Bool = i == 3 || i == 8
                rect(x, CGFloat(yi), CGFloat(wi), CGFloat(160 - yi), gold ? ac : md)
            }
            rect(20, 160, 260, 6, ac)
        }
        func stack() {
            let ws: [CGFloat] = [150, 128, 160, 138, 118]
            for (i, w) in ws.enumerated() {
                let yi: Int = 160 - (i + 1) * 20, xi: Int = 70 + (i * 7) % 18
                let y = CGFloat(yi), x = CGFloat(xi)
                rect(x, y, w, 17, i == 2 ? ac : md)
                rect(x + 8, y + 7, 30, 3, bg, 1.5)
            }
            rect(232, 118, 34, 42, md, 6)
            line("M266,128L272,128C276.4,128,280,131.6,280,136C280,140.4,276.4,144,272,144L266,144", md, 5, round: false)
            rect(30, 160, 250, 6, ac)
        }
        func openBook() {
            path("M150,52C120,40,80,40,50,48L50,158C80,150,120,150,150,162Z", md)
            path("M150,52C180,40,220,40,250,48L250,158C220,150,180,150,150,162Z", md)
            for i in 0..<6 {
                let y: Int = 64 + i * 14, one: Int = 72 - (i * 9) % 26, two: Int = 72 - (i * 13) % 26
                rect(64, CGFloat(y), CGFloat(one), 4, bg, 2)
                rect(164, CGFloat(y), CGFloat(two), 4, bg, 2)
            }
            rect(162, 90, 60, 8, ac, 2, 0.9)
            path("M196,40L196,100L203,93L210,100L210,40Z", ac)
        }
        func lamp() {
            rect(30, 162, 240, 6, ac)
            path("M90,162L90,152L130,152L130,162Z", md)
            line("M110,152L138,92L182,70", md, 7)
            path("M168,56L212,74L196,96Z", md)
            path("M200,92L250,160L150,160Z", ac, 0.18)
            rect(196, 130, 70, 14, md); rect(204, 116, 56, 14, ac); rect(198, 102, 62, 14, md)
        }
        func sheet() {
            rect(70, 26, 150, 160, md, 8)
            for r in 0..<6 {
                let yi: Int = 44 + r * 22, y = CGFloat(yi)
                rect(84, y, 16, 5, bg, 2)
                for k in 0..<4 {
                    let xi: Int = 120 + k * 22, n: Int = r * 3 + k
                    let o = CGRect(x: CGFloat(xi) - 6.5, y: y - 4.5, width: 13, height: 13)
                    if n % 5 == 1 { c.fill(Path(ellipseIn: o), with: .color(ac)) }
                    c.stroke(Path(ellipseIn: o), with: .color(bg), lineWidth: 2)
                }
            }
            turned(-38, 240, 120) { p in
                p.rect(228, 40, 14, 110, ac, 2)
                p.path("M228,150L242,150L235,166Z", ink)
            }
        }
        func box() {
            var k = c
            let slant: Double = tan(-8 * Double.pi / 180)
            k.concatenate(CGAffineTransform(a: 1, b: 0, c: CGFloat(slant), d: 1, tx: 0, ty: 0))
            let s = Pen(c: k, bg: bg, md: md, ac: ac, ink: ink)
            for i in 0..<6 {
                let x: Int = 76 + i * 22, y: Int = 70 - (i % 3) * 8
                s.rect(CGFloat(x), CGFloat(y), 120, 80, i == 3 ? ac : md, 6)
            }
            rect(56, 112, 190, 62, bg, 8); rect(56, 112, 190, 62, md, 8, 0.55); rect(132, 132, 38, 8, bg, 4)
        }
        func calculator() {
            rect(170, 34, 96, 134, md, 12); rect(182, 46, 72, 26, bg, 5)
            for n in 0..<9 {
                let x: Int = 182 + (n % 3) * 25, y: Int = 82 + (n / 3) * 26
                rect(CGFloat(x), CGFloat(y), 20, 20, n == 8 ? ac : bg, 5)
            }
            for i in 0..<7 {
                let y = CGFloat(i * 18)
                rect(34, y + 44, 110, 4, md, 2)
                rect(124, y + 42, 20, 8, i == 5 ? ac : md, 2)
            }
        }
        func ribbons() {
            let xs: [(CGFloat, CGFloat)] = [(40, 90), (78, 130), (116, 70), (154, 150), (192, 100), (230, 120)]
            for (i, q) in xs.enumerated() {
                var p = Path()
                let l: CGFloat = q.0, r: CGFloat = q.0 + 26, y: CGFloat = q.1
                p.move(to: CGPoint(x: l, y: 0)); p.addLine(to: CGPoint(x: r, y: 0)); p.addLine(to: CGPoint(x: r, y: y))
                p.addLine(to: CGPoint(x: l + 13, y: y - 12)); p.addLine(to: CGPoint(x: l, y: y)); p.closeSubpath()
                c.fill(p, with: .color(i == 3 ? ac : md))
            }
        }
        func twoShelves() {
            for sy: Int in [88, 168] {
                let floor = CGFloat(sy)
                rect(24, floor, 252, 5, ac)
                var x: CGFloat = 36
                for j: Int in 0..<8 {
                    let a: Int = j * 7 + sy, b: Int = j * 11 + sy, g: Int = j + sy
                    let w = CGFloat(13 + a % 9), h = CGFloat(44 + b % 22)
                    rect(x, floor - h, w, h, g % 7 == 3 ? ac : md, 2)
                    x += w + 4
                }
            }
            path("M232,84C224,62,238,50,246,50C254,50,268,62,260,84Z", md)
            rect(236, 68, 22, 16, ac, 3)
        }
        func window() {
            path("M95,170L95,90C95,59.6,119.6,35,150,35C180.4,35,205,59.6,205,90L205,170Z", md)
            line("M150,36L150,170M95,110L205,110", bg, 5, round: false)
            dot(222, 58, 14, ac)
            for sd in [28, 216] {
                for j in 0..<4 {
                    let hi: Int = 46 + (j * 9) % 20, xi: Int = sd + j * 15
                    let h = CGFloat(hi), gold: Bool = sd == 216 && j == 2
                    rect(CGFloat(xi), 170 - h, 11, h, gold ? ac : md, 2)
                }
            }
            rect(20, 170, 260, 6, ac)
        }
        func marker() {
            for i in 0..<7 {
                let y: Int = 40 + i * 18, w: Int = 220 - (i * 31) % 70
                rect(40, CGFloat(y), CGFloat(w), 5, md, 2.5)
            }
            rect(36, 74, 150, 14, ac, 3, 0.75); rect(36, 128, 96, 14, ac, 3, 0.75)
            turned(32, 210, 120) { p in
                p.rect(196, 70, 26, 80, ac, 5); p.rect(196, 70, 26, 22, ink, 5, 0.25)
                p.path("M199,150L219,150L215,164L203,164Z", ink, 0.6)
            }
        }
        func cap() {
            rect(80, 132, 140, 22, md, 4); rect(88, 140, 100, 4, bg, 2); rect(30, 154, 240, 6, ac)
            path("M150,50L236,82L150,114L64,82Z", md)
            path("M110,98L110,120C130,132,170,132,190,120L190,98L150,114Z", md, 0.8)
            line("M150,82L214,106L214,136", ac, 4)
            dot(214, 140, 6, ac)
        }
    }
}

// MARK: - خطٌّ بمقبض: ثلاثُ نقاطٍ في وسطه، ضغطُه يطوي ما فوقه أو ما تحته

struct GripLine: View {
    @Environment(\.theme) private var theme
    let label: String
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            ZStack {
                Rectangle().fill(theme.pack.line).frame(height: 1)
                HStack(spacing: 3.5) {
                    ForEach(0..<3, id: \.self) { _ in Circle().fill(theme.isDark ? Color(hex: 0xcfd8da) : Color(hex: 0x5d6b82)).frame(width: 3, height: 3) }
                }
                .frame(width: 37, height: 7)
                .background(Capsule().fill(theme.isDark ? Color(hex: 0x495457) : Color(hex: 0xd5dee0)))
            }
            .frame(height: 26)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

extension View {
    /// ثوبُ أدوات التذييل: كبسولةٌ على أرض الصفحة
    func toolCapsule() -> some View { modifier(ToolCapsule()) }
}

struct ToolCapsule: ViewModifier {
    @Environment(\.theme) private var theme
    func body(content: Content) -> some View {
        content
            .background(Capsule().fill(theme.isDark ? Color(hex: 0x20292d) : .white).shadow(color: .black.opacity(theme.isDark ? 0.3 : 0.08), radius: 8, y: 4))
            .overlay(Capsule().strokeBorder(theme.pack.line, lineWidth: 1).allowsHitTesting(false))
            .contentShape(Capsule())
    }
}

struct ToolButton: View {
    @Environment(\.theme) private var theme
    let glyph: String
    let title: String
    var color: Color? = nil
    var on = false
    var off = false
    var word: String? = nil
    var act: () -> Void
    var body: some View {
        Button(action: act) {
            HStack(spacing: 6) {
                GlyphIcon(glyph, size: 18)
                if let word { Text(word).font(.postText(size: 12.5, weight: .bold)) }
            }
            .foregroundStyle(color ?? theme.pack.name)
            .padding(.horizontal, word == nil ? 0 : 10)
            .frame(minWidth: 36).frame(height: 36)
            .background { if on { Capsule().fill(theme.pack.name.opacity(theme.isDark ? 0.16 : 0.1)).overlay(Capsule().strokeBorder(theme.pack.name.opacity(theme.isDark ? 0.4 : 0.3), lineWidth: 1.3)) } }
            .contentShape(Rectangle())
        }
        .buttonStyle(PressScale())
        .disabled(off).opacity(off ? 0.3 : 1)
        .accessibilityLabel(title)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// «إضافة أول …»: زرٌّ واحدٌ حين تكون المساحةُ خالية
struct FirstPill: View {
    @Environment(\.theme) private var theme
    let title: String
    let act: () -> Void
    var body: some View {
        Button(action: act) {
            HStack(spacing: 10) {
                Image(systemName: "plus").font(.system(size: 13, weight: .bold)).foregroundStyle(theme.pack.gold)
                Text(title).font(.postText(size: 13.5, weight: .bold)).foregroundStyle(theme.pack.name)
            }
            .padding(.horizontal, 20).frame(height: 42).toolCapsule()
        }
        .buttonStyle(PressScale())
    }
}
