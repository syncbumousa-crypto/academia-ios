import SwiftUI

/// بابُ «الأصدقاء»: بستانُك على تلّته، وبساتينُ أصدقائك تطلع حوله.
/// والخادمُ بلا صداقاتٍ بعد: فيُقال ذلك كما هو، ولا يُعرض زرٌّ لا يعمل ولا ناسٌ ليسوا هنا
struct FriendsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    @Environment(\.horizontalSizeClass) private var hSize
    let home: String

    var body: some View {
        // السماءُ والتلّةُ ملءَ الشاشة من حافّتها إلى حافّتها، والبطاقةُ فوق الشريط
        Color.clear
            .overlay(alignment: .bottom) { card.modifier(ClearsSidebar()) }
            .safeAreaInset(edge: .top, spacing: 0) { if hSize == .compact { PhoneTop(home, over: true) } else { PadTop { EmptyView() }.modifier(ClearsSidebar()) } }
            .background {
                GeometryReader { g in
                    let h = g.size.height
                    ZStack(alignment: .top) {
                        LinearGradient(stops: [.init(color: Color(hex: 0x3f86c0), location: 0), .init(color: Color(hex: 0x93c0d1), location: 0.34), .init(color: Color(hex: 0xdfe3c4), location: 0.5)],
                                       startPoint: .top, endPoint: .bottom)
                        GardenSun(top: h * 0.19, right: 0.36)
                        hill(h).padding(.top, h * 0.4)
                    }
                    .frame(width: g.size.width, height: h, alignment: .top)
                    .clipped()
                }
                // الآيباد: ويمتدّ المشهدُ من وراء الشريط الجانبيّ
                .padding(.leading, hSize == .compact ? 0 : -82)
                .ignoresSafeArea()
            }
    }

    /// التلّةُ وعليها شجرةُ صاحبها ولوحُه
    private func hill(_ h: CGFloat) -> some View {
        ZStack(alignment: .top) {
            Hill().fill(LinearGradient(colors: [Color(hex: 0x7fa552), Color(hex: 0x5d8439)], startPoint: .top, endPoint: .bottom))
                .frame(height: h * 0.7)
            VStack(spacing: -5) {
                GardenTreeView(tree: GardenTree(kind: "palm", stage: 8), tall: 130)
                Text(L("بستانك", "Your garden")).font(.postText(size: 13, weight: .bold)).foregroundStyle(Color(hex: 0xfff3dc))
                    .padding(.horizontal, 13).padding(.vertical, 5)
                    .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color(hex: 0x6b472d)))
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(.white.opacity(0.14), lineWidth: 1))
            }
            .frame(height: 130, alignment: .bottom)
            .offset(y: -72)
            .modifier(ClearsSidebar())
        }
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(L("هنا بساتين أصدقائك", "Your friends' gardens live here")).font(.postText(size: 16, weight: .bold)).foregroundStyle(Color(hex: 0xe6edf1))
            Text(L("إضافة الأصدقاء لسى ما فتحت. أول ما تفتح تضيفهم من هنا، وتطلع بساتينهم حول بستانك.", "Adding friends isn't open yet. Once it is, you'll add them here and their gardens will grow around yours."))
                .font(.postText(size: 13.5, weight: .medium)).foregroundStyle(Color(hex: 0xb9c7ce)).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 18).padding(.vertical, 16)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Color(hex: 0x0e181c, alpha: 0.93)))
        .frame(maxWidth: 520)
        .padding(.horizontal, 12)
        .padding(.bottom, hSize == .compact ? model.barLift + PhoneBar.height + 14 : 24)
    }
}

/// (‎.h1‎) حافّةُ التلّة تموج
private struct Hill: Shape {
    func path(in r: CGRect) -> Path {
        func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: r.minX + x / 400 * r.width, y: r.minY + y) }
        var p = Path()
        p.move(to: at(0, 20))
        p.addCurve(to: at(210, 24), control1: at(80, 52), control2: at(130, 45))
        p.addCurve(to: at(400, 42), control1: at(290, 3), control2: at(340, 11))
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX, y: r.maxY))
        p.closeSubpath()
        return p
    }
}
