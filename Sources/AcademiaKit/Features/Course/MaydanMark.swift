import SwiftUI

/// أيقونة «الميدان» في شريط الآيفون (المعتمد: ‎32ب‎).
/// غيرَ مختار: رزمةُ بطاقاتٍ أربع بالخطّ وحده — حبرُ باقي الأيقونات وسماكتُها — وعلى كتفها بطاقةُ سعرٍ صغيرةٌ بيضاء بلا كلام.
/// ومختارًا: تنفرد البطاقات بألوان الساحات وأيقوناتها، وتكبر بطاقةُ السعر وتستقيم ذهبيّةً وعليها «دورات»، وتحتها «الميدان».
/// كلُّ جزءٍ باقٍ في الحالين يتبدّل قدُّه وموضعُه ولونُه وحدها، فيتحوّل بانسيابٍ بلا قفزة
struct MaydanMark: View {
    @Environment(\.theme) private var theme
    @Environment(\.layoutDirection) private var dir
    let on: Bool
    /// عرضا الكلمتين كما رُسمتا («دورات» · «الميدان»)
    @State private var word: CGFloat = 23.6
    @State private var name: CGFloat = 39.5

    private static let areas: [PackArea] = [.videos, .references, .summary, .bank]
    private static let fade: [Double] = [1, 0.88, 0.72, 0.56]        // البطاقاتُ تخفت نحو الخلف
    /// فسحتُه من جانبيه داخل الشريط
    static func pad(_ on: Bool) -> CGFloat { on ? 11 : 8 }

    var body: some View {
        let rtl = dir == .rightToLeft
        let tagW: CGFloat = on ? word + 18 : 12
        let column: CGFloat = max(43, name + 3.5, word + 19.4)       // عمودُ الكلمتين
        let width: CGFloat = on ? column + 79 : 32.3
        let cardW: CGFloat = on ? 17 : 15
        let step: CGFloat = on ? 19 : 4.3                            // من بطاقةٍ إلى التي خلفها
        let deck: CGFloat = on ? column + 5 : 4.4
        // المواضعُ من يسار الأيقونة بالعربي، ومعكوسُها بالإنجليزي
        func at(_ x: CGFloat, _ w: CGFloat) -> CGFloat { rtl ? x : width - x - w }
        let tagX: CGFloat = at(on ? (column - tagW) / 2 : 0, tagW)
        return ZStack(alignment: .leading) {
            ForEach(Array(Self.areas.enumerated()), id: \.offset) { i, a in
                card(a, i, width: cardW, step: rtl ? step : -step)
                    .offset(x: at(deck + CGFloat(3 - i) * step, cardW))
            }
            title.frame(width: column).offset(x: at(0, column), y: on ? 8.2 : 2)
            courses(width: tagW, rtl: rtl).offset(x: tagX, y: on ? -7.9 : -9)
        }
        .frame(width: width, height: 21, alignment: .leading)
        .environment(\.layoutDirection, .leftToRight)        // المواضعُ محسوبةٌ أعلاه للّغتين، فلا يُعكس شيءٌ مرّتين
        .accessibilityHidden(true)
    }

    private var title: some View {
        Text(L("الميدان", "Maydan")).font(.display(size: 12.5, weight: .bold)).foregroundStyle(theme.ink)
            .lineLimit(1).fixedSize()
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { name = $0 }
            .scaleEffect(on ? 1 : 0.5)
            .opacity(on ? 1 : 0)
    }

    /// بطاقة السعر: صغيرةً بيضاء مائلةً على كتف الرزمة ⇐ ذهبيّةً مستقيمةً فوق الاسم
    private func courses(width: CGFloat, rtl: Bool) -> some View {
        let fill: Color = on ? Color(hex: 0xd4b36a) : theme.ink
        let tilt: Double = on ? 0 : (rtl ? -16 : 16)
        return Text(L("دورات", "Courses")).font(.display(size: 8.5, weight: .bold)).foregroundStyle(Color(hex: 0x1b2427))
            .lineLimit(1).fixedSize()
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { word = $0 }
            .scaleEffect(on ? 1 : 0.4)
            .opacity(on ? 1 : 0)
            .padding(rtl ? .leading : .trailing, on ? 6 : 0)
            .frame(width: width, height: on ? 14 : 8.4)
            .background {
                TagShape(open: on ? 1 : 0).fill(fill, style: FillStyle(eoFill: true))
                    .scaleEffect(x: rtl ? 1 : -1)        // الطرفُ المدبّب إلى الخارج في اللغتين
            }
            .rotationEffect(.degrees(tilt))
    }

    private func card(_ a: PackArea, _ i: Int, width: CGFloat, step: CGFloat) -> some View {
        let c: Color = theme.isDark ? Theme.color(a) : Theme.color(a).mix(with: Color(hex: 0x14233f), by: 0.32)
        let shape = RoundedRectangle(cornerRadius: radius(i), style: .continuous)
        // ما تحت البطاقة التي أمامها لا يُرسم (الأماميّة بلا أمام)
        let front = OutsideCard(x: i == 0 ? 1000 : step, radius: radius(i - 1), size: CGSize(width: width, height: height(i - 1)))
        return ZStack {
            shape.fill(theme.surface.opacity(on ? 0.7 : 0))        // أرضُ الشريط تحت الصبغة: فلا تذوب البطاقة في حبّة المختار
            shape.fill(c.opacity(on ? 0.24 : 0))
            shape.strokeBorder(on ? c.opacity(0.78) : theme.ink.opacity(Self.fade[i]), lineWidth: on ? 1.2 : 1.35)
            ZStack {
                SiteIcon(name: a.siteIcon, filled: true, size: 13.6).foregroundStyle(c).opacity(on ? 1 : 0)
                SiteIcon(name: a.siteIcon, size: 13.6).foregroundStyle(theme.ink).opacity(on || i > 0 ? 0 : 1)
            }
            .scaleEffect(on ? 1 : 0.864)
        }
        .frame(width: width, height: height(i))
        .clipShape(front, style: FillStyle(eoFill: true))
    }

    private func height(_ i: Int) -> CGFloat {
        if on { return 21 }
        let less: CGFloat = 0.095 * CGFloat(max(0, i))
        return 18.4 * (1 - less)
    }
    private func radius(_ i: Int) -> CGFloat { on ? 4.5 : (i > 0 ? 3.2 : 3.9) }
}

/// كلُّ البطاقة إلّا ما غطّته التي أمامها: فتُرى أطرافُ الخلفيّات وحدها، بلا لونٍ يُدهن فوق زجاج الشريط
private struct OutsideCard: Shape {
    /// يسارُ التي أمامها من يسار هذه
    var x: CGFloat
    var radius: CGFloat
    var size: CGSize

    var animatableData: AnimatablePair<AnimatablePair<CGFloat, CGFloat>, AnimatablePair<CGFloat, CGFloat>> {
        get { AnimatablePair(AnimatablePair(x, radius), AnimatablePair(size.width, size.height)) }
        set {
            x = newValue.first.first
            radius = newValue.first.second
            size = CGSize(width: newValue.second.first, height: newValue.second.second)
        }
    }

    func path(in r: CGRect) -> Path {
        var p = Path(r.insetBy(dx: -3, dy: -3))
        p.addRoundedRect(in: CGRect(x: r.minX + x, y: r.midY - size.height / 2, width: size.width, height: size.height),
                         cornerSize: CGSize(width: radius, height: radius), style: .continuous)
        return p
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
