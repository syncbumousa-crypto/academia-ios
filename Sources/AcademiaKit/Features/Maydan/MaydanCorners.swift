import SwiftUI

// زاويتا اللوح كما في الموقع: في زاوية البداية أقواسُ طرق العرض، وفي زاوية النهاية حبّاتُ العدد والوقت.
// كلاهما يُرسم على حدّ اللوح نفسِه، ومساحةُ لمسه تمتدّ خارجَه

/// مسارُ الزاوية العليا اليمنى داخل اللوح: خطٌّ فقوسٌ فخطّ
private struct CornerLine: Shape {
    var inset: CGFloat
    var radius: CGFloat
    var arm: CGFloat
    func path(in r: CGRect) -> Path {
        let x: CGFloat = r.maxX - inset, y: CGFloat = r.minY + inset
        let bx: CGFloat = x - radius, by: CGFloat = y + radius
        var p = Path()
        p.move(to: CGPoint(x: bx - arm, y: y))
        p.addLine(to: CGPoint(x: bx, y: y))
        p.addArc(center: CGPoint(x: bx, y: by), radius: radius, startAngle: .degrees(-90), endAngle: .degrees(0), clockwise: false)
        p.addLine(to: CGPoint(x: x, y: by + arm))
        return p
    }
    var length: CGFloat {
        let bend: CGFloat = radius * CGFloat.pi / 2
        return arm + arm + bend
    }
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
        let gaps: CGFloat = gap * CGFloat(count - 1)
        let room: CGFloat = whole - from - from - gaps
        let seg: CGFloat = room / CGFloat(max(1, count))
        let quiet: Color = dark ? Color.white.opacity(0.3) : Color(hex: 0x14233f).opacity(0.28)
        ZStack {
            line.stroke(dark ? Color.white.opacity(0.075) : Color(hex: 0x14233f).opacity(0.075), style: StrokeStyle(lineWidth: 7, lineCap: .round))
            ForEach(0..<count, id: \.self) { i in
                let a: CGFloat = from + (seg + gap) * CGFloat(i), b: CGFloat = a + seg
                line.trim(from: a / whole, to: b / whole)
                    .stroke(i == active ? area.tone(dark) : quiet, style: StrokeStyle(lineWidth: 3.3, lineCap: .round))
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
        let half: CGFloat = radius * CGFloat.pi / 4, side: CGFloat = inset + radius
        if abs(d) <= half {
            let turn: CGFloat = (d + half) / radius
            let t: Double = Double(turn) - Double.pi / 2
            let x: CGFloat = radius * CGFloat(cos(t)), y: CGFloat = radius * CGFloat(sin(t))
            return CGPoint(x: x - side, y: y + side)
        }
        let over: CGFloat = abs(d) - half
        return d < 0 ? CGPoint(x: -side - over, y: inset) : CGPoint(x: -inset, y: side + over)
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
        let arc: CGFloat = R * CGFloat.pi / 2, whole: CGFloat = arm + arm + arc
        let bx: CGFloat = r.minX + R, by: CGFloat = r.minY + R
        for i: Int in 0..<5 {
            let mid: Bool = i == 2
            if let only { if i != only { continue } } else if mid { continue }
            let late: Double = 0.225 * Double(abs(i - 2))
            let raw: Double = min(1, max(0, 1.45 * u - late))
            let k: Double = raw < 0.5 ? 2 * raw : 2 - 2 * raw, cube: Double = k * k * k / 2
            let t: CGFloat = CGFloat(raw < 0.5 ? cube : 1 - cube)
            let s: CGFloat = whole * CGFloat(i) / 4
            // الموضعُ والعموديُّ على الحدّ (إلى الخارج)
            var c = CGPoint.zero, nx: CGFloat = 0, ny: CGFloat = 0
            if s <= arm {
                let rest: CGFloat = arm - s
                c = CGPoint(x: r.minX, y: by + rest); nx = -1
            } else if s >= arm + arc {
                let past: CGFloat = s - arm - arc
                c = CGPoint(x: bx + past, y: r.minY); ny = -1
            } else {
                let bend: CGFloat = (s - arm) / R
                let a: Double = Double.pi + Double(bend)
                nx = CGFloat(cos(a)); ny = CGFloat(sin(a))
                c = CGPoint(x: bx + R * nx, y: by + R * ny)
            }
            let shift: CGFloat = mid ? 1.2 * t : 0
            c.x += nx * shift; c.y += ny * shift
            let halo: CGFloat = 4.6 + grow + grow
            let tall: CGFloat = mid ? 4.58 : 0.78
            let w: CGFloat = halo - 2.6 * t
            let l: CGFloat = halo + tall * t
            let bar = Path(roundedRect: CGRect(x: -w / 2, y: -l / 2, width: w, height: l), cornerRadius: w / 2)
            // طولُ الشرطة مع العموديّ
            let ang: Double = atan2(Double(ny), Double(nx)) + Double.pi / 2
            let spin = CGAffineTransform(rotationAngle: CGFloat(ang)), move = CGAffineTransform(translationX: c.x, y: c.y)
            p.addPath(bar.applying(spin.concatenating(move)))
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
