import SwiftUI

// زاويتا اللوح كما في الموقع: في زاوية البداية أقواسُ طرق العرض، وفي زاوية النهاية حبّاتُ العدد والوقت.
// كلاهما يُرسم على حدّ اللوح نفسِه، ومساحةُ لمسه تمتدّ خارجَه

/// مسارُ الزاوية العليا اليمنى داخل اللوح: خطٌّ فقوسٌ فخطّ
private struct CornerLine: Shape {
    var inset: CGFloat
    var radius: CGFloat
    var arm: CGFloat
    func path(in r: CGRect) -> Path {
        let x = r.maxX - inset, y = r.minY + inset
        var p = Path()
        p.move(to: CGPoint(x: x - radius - arm, y: y))
        p.addLine(to: CGPoint(x: x - radius, y: y))
        p.addArc(center: CGPoint(x: x - radius, y: y + radius), radius: radius, startAngle: .degrees(-90), endAngle: .degrees(0), clockwise: false)
        p.addLine(to: CGPoint(x: x, y: y + radius + arm))
        return p
    }
    var length: CGFloat { 2 * arm + radius * .pi / 2 }
}

/// شكلُ اللمس: زاويةٌ قائمة تمتدّ خارج اللوح أكثر ممّا تدخله
struct CornerHit: Shape {
    var out: CGFloat = 13
    var into: CGFloat = 10
    var reach: CGFloat = 36
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.addRect(CGRect(x: r.maxX - reach, y: r.minY - out, width: reach + out, height: out + into))
        p.addRect(CGRect(x: r.maxX - into, y: r.minY - out, width: out + into, height: out + reach))
        return p
    }
}

/// قوسٌ صغيرٌ لكلّ طريقة عرض، والمختارةُ بلون المساحة
struct ViewArcs: View {
    @Environment(\.theme) private var theme
    let area: PackArea
    let count: Int
    let active: Int
    var action: () -> Void

    var body: some View {
        let dark = theme.isDark
        let line = CornerLine(inset: 3.5, radius: 12.5, arm: 6.5)
        let whole = line.length
        let gap: CGFloat = 4.6, from: CGFloat = 2.4
        let seg = (whole - 2 * from - gap * CGFloat(count - 1)) / CGFloat(max(1, count))
        ZStack {
            line.stroke(dark ? Color.white.opacity(0.075) : Color(hex: 0x14233f).opacity(0.075), style: StrokeStyle(lineWidth: 7, lineCap: .round))
            ForEach(0..<count, id: \.self) { i in
                let a = from + (seg + gap) * CGFloat(i)
                line.trim(from: a / whole, to: (a + seg) / whole)
                    .stroke(i == active ? area.tone(dark) : (dark ? Color.white.opacity(0.3) : Color(hex: 0x14233f).opacity(0.28)),
                            style: StrokeStyle(lineWidth: 3.3, lineCap: .round))
            }
        }
        .frame(width: 40, height: 40)
        .contentShape(CornerHit())
        .onTapGesture(perform: action)
        .accessibilityElement()
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(L("طريقة العرض", "View"))
        .accessibilityAction { action() }
    }
}

/// بتلةُ طرق العرض: شريطٌ زجاجيّ يعانق الزاوية، أيقونةٌ لكلّ طريقة
struct ViewPetal: View {
    @Environment(\.theme) private var theme
    struct Option: Identifiable { let id: String; let glyph: String; let title: String }
    let area: PackArea
    let options: [Option]
    let active: String
    var pick: (String) -> Void
    @State private var shown = false

    private let step: CGFloat = 44
    private let radius: CGFloat = 28
    private let inset: CGFloat = 11

    var body: some View {
        let dark = theme.isDark
        let half = step * CGFloat(options.count - 1) / 2
        let arc = radius * .pi / 2
        let arm = max(0, half - arc / 2)
        ZStack(alignment: .topTrailing) {
            CornerLine(inset: inset, radius: radius, arm: arm)
                .stroke(.ultraThinMaterial, style: StrokeStyle(lineWidth: 40, lineCap: .round))
                .overlay(CornerLine(inset: inset, radius: radius, arm: arm)
                    .stroke((dark ? Color(hex: 0x1d3f47) : .white).opacity(dark ? 0.72 : 0.78), style: StrokeStyle(lineWidth: 40, lineCap: .round)))
                .shadow(color: .black.opacity(dark ? 0.45 : 0.16), radius: 12, y: 6)
            ForEach(Array(options.enumerated()), id: \.element.id) { i, o in
                let p = spot(CGFloat(i) * step - half)
                Button { pick(o.id) } label: {
                    GlyphIcon(o.glyph, size: 20)
                        .foregroundStyle(o.id == active ? area.tone(dark) : (dark ? Color(hex: 0xcfe0e3) : Color(hex: 0x5d6b82)))
                        .frame(width: 42, height: 42).contentShape(Circle())
                }
                .buttonStyle(PressScale())
                .accessibilityLabel(o.title)
                .offset(x: p.x + 21, y: p.y - 21)
                .scaleEffect(shown ? 1 : 0.6).opacity(shown ? 1 : 0)
                .animation(.spring(response: 0.3, dampingFraction: 0.72).delay(0.03 * Double(i)), value: shown)
            }
        }
        .frame(width: 110, height: 110, alignment: .topTrailing)
        .scaleEffect(shown ? 1 : 0.55, anchor: .topTrailing)
        .opacity(shown ? 1 : 0)
        .onAppear { withAnimation(.spring(response: 0.32, dampingFraction: 0.78)) { shown = true } }
    }

    /// نقطةٌ على المسار يبعد وسطُه صفرًا — من الزاوية العليا اليمنى
    private func spot(_ d: CGFloat) -> CGPoint {
        let arc = radius * .pi / 2
        if abs(d) <= arc / 2 {
            let t = Double((d + arc / 2) / radius) - .pi / 2
            return CGPoint(x: -inset - radius + radius * CGFloat(cos(t)), y: inset + radius + radius * CGFloat(sin(t)))
        }
        let over = abs(d) - arc / 2
        return d < 0 ? CGPoint(x: -inset - radius - over, y: inset) : CGPoint(x: -inset, y: inset + radius + over)
    }
}

/// خمسُ حبّاتٍ على حدّ اللوح في زاويته العليا اليسرى: للعدد حبّات، وللوقت شرطاتٌ كإطار ساعة.
/// ‎`u`‎ من الحبّات إلى الشرطات، والوسطى تسبق أخواتِها
private struct BeadShape: Shape {
    var u: Double
    var only: Int?           // ‎nil‎: ما سوى الوسطى
    var grow: CGFloat = 0    // هالةٌ حولها بلون الصفحة
    var animatableData: Double { get { u } set { u = newValue } }

    func path(in r: CGRect) -> Path {
        var p = Path()
        let R: CGFloat = 16, arm: CGFloat = 6.6
        let arc = R * .pi / 2, whole = 2 * arm + arc
        for i in 0..<5 where only == nil ? i != 2 : i == only {
            let late: Double = 0.225 * abs(Double(i) - 2)
            let raw: Double = min(1, max(0, 1.45 * u - late))
            let e: Double
            if raw < 0.5 { e = 4 * raw * raw * raw } else { let k: Double = 2 - 2 * raw; e = 1 - k * k * k / 2 }
            let t: CGFloat = CGFloat(e), mid = i == 2
            let s: CGFloat = whole * CGFloat(i) / 4
            // الموضعُ والعموديُّ على الحدّ (إلى الخارج)
            var c = CGPoint.zero, nx: CGFloat = 0, ny: CGFloat = 0
            if s <= arm { c = CGPoint(x: r.minX, y: r.minY + R + arm - s); nx = -1 }
            else if s >= arm + arc { c = CGPoint(x: r.minX + R + (s - arm - arc), y: r.minY); ny = -1 }
            else {
                let a = Double.pi + Double((s - arm) / R)
                nx = CGFloat(cos(a)); ny = CGFloat(sin(a))
                c = CGPoint(x: r.minX + R + R * nx, y: r.minY + R + R * ny)
            }
            let shift: CGFloat = mid ? 1.2 * t : 0
            c.x += nx * shift; c.y += ny * shift
            let halo: CGFloat = 4.6 + grow + grow
            let tall: CGFloat = mid ? 4.58 : 0.78
            let w: CGFloat = halo - 2.6 * t
            let l: CGFloat = halo + tall * t
            let bar = Path(roundedRect: CGRect(x: -w / 2, y: -l / 2, width: w, height: l), cornerRadius: w / 2)
            // طولُ الشرطة مع العموديّ
            let ang = atan2(Double(ny), Double(nx)) + .pi / 2
            p.addPath(bar.applying(CGAffineTransform(rotationAngle: CGFloat(ang)).concatenating(CGAffineTransform(translationX: c.x, y: c.y))))
        }
        return p
    }
}

struct CountTimeBeads: View {
    @Environment(\.theme) private var theme
    let area: PackArea
    let timed: Bool
    var action: () -> Void
    @State private var word: String?
    @State private var turn = 0

    var body: some View {
        let dark = theme.isDark
        let u: Double = timed ? 1 : 0
        ZStack(alignment: .topLeading) {
            BeadShape(u: u, only: nil, grow: 1.5).fill(theme.bg)
            BeadShape(u: u, only: 2, grow: 1.5).fill(theme.bg)
            BeadShape(u: u, only: nil).fill(dark ? Color(hex: 0xc3ced3) : Color(hex: 0x3f565f))
            BeadShape(u: u, only: 2).fill(area.tone(dark))
        }
        .animation(.linear(duration: 0.62), value: timed)
        .frame(width: 40, height: 40)
        .overlay(alignment: .topLeading) {
            if let word {
                Text(word).font(.postText(size: 10.5, weight: .semibold))
                    .foregroundStyle(dark ? Color(hex: 0xd5dee2) : Color(hex: 0x3f565f))
                    .padding(.horizontal, 7).frame(height: 18)
                    .background(Capsule().fill(dark ? Color(hex: 0x3d494e) : Color(hex: 0xdde5e7)))
                    .fixedSize()
                    .offset(x: 30, y: -9)
                    .transition(.opacity.combined(with: .offset(x: -6)))
            }
        }
        // المساحةُ مرآةُ زاوية البداية
        .contentShape(CornerHit(out: 13, into: 14).scale(x: -1, anchor: .center))
        .onTapGesture {
            action()
            turn += 1
            let mine = turn
            withAnimation(.easeOut(duration: 0.18)) { word = timed ? L("بالعدد", "By count") : L("بالوقت", "By time") }
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 1_500_000_000)
                if mine == turn { withAnimation(.easeIn(duration: 0.2)) { word = nil } }
            }
        }
        .sensoryFeedback(.selection, trigger: timed)
        .accessibilityElement()
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(timed ? L("الأرقام بالوقت", "Numbers by time") : L("الأرقام بالعدد", "Numbers by count"))
        .accessibilityAction { action() }
    }
}
