import SwiftUI

/// أيقونة «الميدان» في شريط الآيفون (المعتمد: ‎16ب‎): رسمٌ صغيرٌ لزرّ الموقع — إطارُه، وألوانُ ساحاته الأربع، وشرطةٌ مكان الاسم.
/// وحين يُختار يكبر فيصير الزرَّ نفسه: الألوانُ أيقونات، والشرطةُ اسمُ «الميدان» محفورًا في الحافّة السفلى.
/// كلُّ أجزائه باقيةٌ في الحالين وتتبدّل مقاساتُها وحدها، فيتحوّل بانسياب بلا قفزة
struct MaydanMark: View {
    @Environment(\.theme) private var theme
    let on: Bool
    @State private var nameW: CGFloat = 33

    /// قدُّه، وفسحتُه من جانبيه داخل الشريط
    static func size(_ on: Bool) -> CGSize { on ? CGSize(width: 60.8, height: 30.2) : CGSize(width: 34.7, height: 17.3) }
    static func pad(_ on: Bool) -> CGFloat { on ? 9 : 10 }

    /// الساحات بترتيب الموقع، وعرضُ خليّة كلٍّ بقدر أيقونتها
    private static let areas: [(area: PackArea, width: CGFloat)] = [(.videos, 13), (.references, 9.6), (.summary, 15.7), (.bank, 12)]

    var body: some View {
        let size = Self.size(on)
        let line: CGFloat = on ? 1 : 1.4
        let edge: CGFloat = on ? 24.7 : 15.6        // وسطُ الحافّة السفلى: عليه الاسم
        let gap: CGFloat = on ? nameW + 6 : 15.2
        ZStack(alignment: .top) {
            MaydanFrame(gap: gap, radius: on ? 5.5 : 4.8)
                .stroke(theme.ink.opacity(on ? 0.26 : 1), style: StrokeStyle(lineWidth: line, lineCap: .round))
                .frame(width: size.width - line, height: edge - line / 2)
                .offset(y: line / 2)
            HStack(spacing: 1.5) {
                ForEach(Array(Self.areas.enumerated()), id: \.offset) { _, a in cell(a.area, a.width) }
            }
            .offset(y: on ? 3 : 3.9)
            name.offset(y: edge - 6)
        }
        .frame(width: size.width, height: size.height, alignment: .top)
        .accessibilityHidden(true)
    }

    private func cell(_ a: PackArea, _ width: CGFloat) -> some View {
        let c: Color = theme.isDark ? Theme.color(a) : Theme.color(a).mix(with: Color(hex: 0x14233f), by: 0.32)
        return SiteIcon(name: a.siteIcon, filled: true, size: 13.1)
            .foregroundStyle(c)
            .scaleEffect(on ? 1 : 0.4)
            .opacity(on ? 1 : 0)
            .frame(width: on ? width : 5.4, height: on ? 15 : 9)
            .background(RoundedRectangle(cornerRadius: on ? 3.5 : 1.7, style: .continuous).fill(c.opacity(on ? 0.26 : 1)))
    }

    /// الشرطةُ تتّسع وتذوب في الاسم وهو يكبر مكانها
    private var name: some View {
        ZStack {
            Capsule().fill(theme.ink)
                .frame(width: on ? nameW : 10, height: on ? 7 : 2.8)
                .opacity(on ? 0 : 1)
            Text(L("الميدان", "Maydan")).font(.display(size: 10.5, weight: .bold)).foregroundStyle(theme.ink)
                .lineLimit(1).fixedSize()
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { nameW = $0 }
                .scaleEffect(on ? 1 : 0.3)
                .opacity(on ? 1 : 0)
        }
        .frame(height: 12)
    }
}

/// إطارٌ بزوايا مدوّرة، مفتوحٌ من وسط حافّته السفلى حيث الاسم
private struct MaydanFrame: Shape {
    var gap: CGFloat
    var radius: CGFloat

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(gap, radius) }
        set { gap = newValue.first; radius = newValue.second }
    }

    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.midX + gap / 2, y: r.maxY))
        p.addArc(tangent1End: CGPoint(x: r.maxX, y: r.maxY), tangent2End: CGPoint(x: r.maxX, y: r.minY), radius: radius)
        p.addArc(tangent1End: CGPoint(x: r.maxX, y: r.minY), tangent2End: CGPoint(x: r.minX, y: r.minY), radius: radius)
        p.addArc(tangent1End: CGPoint(x: r.minX, y: r.minY), tangent2End: CGPoint(x: r.minX, y: r.maxY), radius: radius)
        p.addArc(tangent1End: CGPoint(x: r.minX, y: r.maxY), tangent2End: CGPoint(x: r.maxX, y: r.maxY), radius: radius)
        p.addLine(to: CGPoint(x: r.midX - gap / 2, y: r.maxY))
        return p
    }
}

/// بطاقة السعر «دورات» على زاوية أيقونة «الميدان» في شريط الآيفون: صغيرةٌ بلا كلام،
/// وحين يُختار تكبر وتطلع كلمتُها وتتعلّق على طرف الشريط كشارة الموقع.
/// تُرسم فوق الشريط كلِّه لا داخله (تطلع عن حافّته العليا)، وموضعُها من ركنه عند آخر الأقسام: يسارًا بالعربي ويمينًا بالإنجليزي
struct MaydanTag: View {
    @Environment(\.layoutDirection) private var dir
    let open: Bool
    /// ارتفاع الشريط وحشوتُه حول الأقسام
    let bar: CGFloat
    let inset: CGFloat
    @State private var word: CGFloat = 23

    private var origin: CGPoint {
        let mark = MaydanMark.size(open), side = inset + MaydanMark.pad(open)
        // ركنُ الأيقونة الأعلى الأيسر من ركن الشريط، ثمّ بُعدُ البطاقة عنه
        let left: CGFloat = dir == .rightToLeft ? side : 1 - side - mark.width
        let top: CGFloat = (bar - mark.height) / 2
        return open ? CGPoint(x: left - 21, y: top - 14) : CGPoint(x: left - 7, y: top - 5)
    }

    var body: some View {
        let o = origin
        Text(L("دورات", "Courses"))
            .font(.display(size: 8.5, weight: .bold)).foregroundStyle(Color(hex: 0x1b2427))
            .lineLimit(1).fixedSize()
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { word = $0 }
            .scaleEffect(open ? 1 : 0.4)
            .opacity(open ? 1 : 0)
            .padding(.leading, open ? 6 : 0)
            .frame(width: open ? word + 20 : 12, height: open ? 16.5 : 8.4)
            .background(TagShape(open: open ? 1 : 0).fill(Color(hex: 0xd4b36a), style: FillStyle(eoFill: true)))
            .rotationEffect(.degrees(-16))
            .frame(width: 1, height: 1, alignment: .topLeading)
            .offset(x: o.x, y: o.y)
            .environment(\.layoutDirection, .leftToRight)      // الطرفُ المدبّب والميل والإزاحة يسارًا في اللغتين
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// بطاقة السعر الذهبيّة «دورات»: طرفٌ مدبّبٌ وثقب، مائلةٌ ‎16°‎ (كـ`.cm-mf__bdg`)
struct CoursesTag: View {
    var body: some View {
        Text(L("دورات", "Courses"))
            .font(.display(size: 9.5, weight: .bold))
            .foregroundStyle(Color(hex: 0x1b2427))
            .padding(.leading, 15).padding(.trailing, 8).padding(.vertical, 4)
            .background(TagShape().fill(Color(hex: 0xd4b36a), style: FillStyle(eoFill: true)))
            .shadow(color: .black.opacity(0.3), radius: 2, y: 1)
            .rotationEffect(.degrees(-16))
    }
}

private struct TagShape: Shape {
    /// ‎1‎ بطاقةُ الموقع كاملة، ‎0‎ نسختُها الصغيرة: الطرفُ والزوايا والثقب على قدّها
    var open: CGFloat = 1
    var animatableData: CGFloat {
        get { open }
        set { open = newValue }
    }

    func path(in r: CGRect) -> Path {
        let tip: CGFloat = 4.2 + 3.8 * open
        let c: CGFloat = 2 + 2 * open
        let hole: CGFloat = 1.3 + open               // نصف قطر الثقب
        let hx: CGFloat = 4.7 + 3.8 * open
        var p = Path()
        p.move(to: CGPoint(x: r.minX + tip, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX - c, y: r.minY))
        p.addQuadCurve(to: CGPoint(x: r.maxX, y: r.minY + c), control: CGPoint(x: r.maxX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY - c))
        p.addQuadCurve(to: CGPoint(x: r.maxX - c, y: r.maxY), control: CGPoint(x: r.maxX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX + tip, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX, y: r.midY))
        p.closeSubpath()
        p.addEllipse(in: CGRect(x: r.minX + hx - hole, y: r.midY - hole, width: hole * 2, height: hole * 2))
        return p
    }
}
