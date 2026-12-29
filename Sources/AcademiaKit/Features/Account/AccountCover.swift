import SwiftUI

/// غلافُ «حسابي» في الآيباد: أرضُ البستان وسماؤه وقتَ الغروب (صورةُ الموقع ‎assets/me/cover.webp‎، تتكرّر عرضًا)، وعليها آخرُ شجراتك من
/// سجلّك (‎app.js · meTrees‎)، وظلٌّ وراء الاسم. يُرسم قطعتين — الصفحةُ وما تحت الشريط الجانبيّ — فتكمل كلٌّ أختَها
struct AccountCover: View {
    let trees: [GardenTree]
    /// عرضُ الغلاف كلِّه من حافّة النافذة إلى حافّتها، وكم يبعد أوّلُ هذه القطعة عن حافّته التي عندها الاسم
    let total: CGFloat
    let skip: CGFloat
    let height: CGFloat
    /// إلى أين يبقى الظلُّ كاملًا قبل أن يرقّ
    let shade: CGFloat

    static let tall: CGFloat = 236
    private var rtl: Bool { L10n.current == .ar }

    var body: some View {
        GeometryReader { g in
            let k = height / Self.tall, tile = 1440 * k
            // من يسار الغلاف إلى يسار القطعة: الاسمُ يمينًا بالعربي فالبعدُ يُحسب من هناك
            let from: CGFloat = rtl ? total - skip - g.size.width : skip
            let first: CGFloat = (total - tile) / 2 - from
            let start: CGFloat = first - (first / tile).rounded(.up) * tile
            let n = max(1, Int(((g.size.width - start) / tile).rounded(.up)))
            ZStack(alignment: .topLeading) {
                HStack(spacing: 0) {
                    ForEach(0..<n, id: \.self) { _ in Image("me-cover", bundle: .app).resizable().frame(width: tile, height: height) }
                }
                .offset(x: start)
                ForEach(trees.indices, id: \.self) { i in
                    GardenTreeView(tree: trees[i], tall: 140 * k)
                        .frame(width: 2, height: 2, alignment: .bottom)
                        .position(x: ((CGFloat(i) + 0.5) * 172 + CGFloat(i * 37 % 5 - 2) * 9) * k - from, y: 199 * k - 1)
                }
                // الظلُّ يبدأ من حافّة النافذة التي عندها الاسم
                LinearGradient(stops: [.init(color: ink.opacity(0.86), location: 0), .init(color: ink.opacity(0.86), location: shade / span),
                                       .init(color: ink.opacity(0.5), location: (shade + 302) / span), .init(color: ink.opacity(0), location: 1)],
                               startPoint: rtl ? .trailing : .leading, endPoint: rtl ? .leading : .trailing)
                    .frame(width: span, height: height)
                    .position(x: rtl ? total - from - span / 2 : span / 2 - from, y: height / 2)
            }
            .frame(width: g.size.width, height: height, alignment: .topLeading)
            .clipped()
        }
        .frame(height: height)
        .environment(\.layoutDirection, .leftToRight)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var span: CGFloat { shade + 622 }
    private var ink: Color { Color(hex: 0x0e181c) }

    /// كم شجرةً تسع
    static func room(_ total: CGFloat, _ height: CGFloat) -> Int { Int((total / (172 * height / tall)).rounded(.up)) }
}

/// كم نزلت صفحةُ «حسابي»: يقرؤه ما تحت الشريط الجانبيّ وحدَه فلا يُعاد رسمُ الصفحة مع التمرير
@MainActor
@Observable
final class CoverSlide { var y: CGFloat = 0 }

/// ما تحت الشريط الجانبيّ من الغلاف: يمشي مع الصفحة
struct CoverUnderRail: View {
    let slide: CoverSlide
    let cover: AccountCover
    let wide: CGFloat
    var body: some View {
        cover.overlay(alignment: .top) { TopVeil(height: cover.height - AccountCover.tall + 6) }
            .frame(width: wide).offset(y: -slide.y)
            .frame(maxHeight: .infinity, alignment: .top)
            .ignoresSafeArea(edges: .top)
    }
}
