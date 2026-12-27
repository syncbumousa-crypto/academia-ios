import SwiftUI

/// نافذة «مواضيع المادة» — ثيم «الكبسولات» (اختيار صاحب التطبيق):
/// كلّ موضوعٍ كبسولة: قرص ترتيبه الذهبيّ · رقاقة الفصل «فـ١» لصقه · الاسم · زرّ النسخ في الطرف
struct TopicsCard: View {
    @Environment(\.theme) private var theme
    let list: [(num: String, name: String)]
    /// طول الصفوف الفعليّ: اللوح بقدرها، ولا يزيد على أكثر من نصف النافذة
    @State private var rowsHeight: CGFloat = 0

    private var k: CGFloat { Live.dbl("topics.scale", 1.15) }

    var body: some View {
        let ink = theme.ink
        let shape = RoundedRectangle(cornerRadius: 28, style: .continuous)
        return VStack(spacing: 0) {
            HStack(spacing: 10) {
                Text(L("مواضيع المادة", "Course topics")).font(.display(size: 15 * k, weight: .bold)).foregroundStyle(ink)
                Spacer(minLength: 0)
                Text(verbatim: "\(list.count)").font(.postText(size: 12 * k, weight: .bold)).foregroundStyle(ink)
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .background(Capsule().fill(ink.opacity(0.1)))
            }
            .padding(.horizontal, 18).padding(.top, 16).padding(.bottom, 12)
            ScrollView {
                rows(ink).onGeometryChange(for: CGFloat.self) { $0.size.height } action: { rowsHeight = $0 }
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(height: min(rowsHeight, min(520, UIScreen.main.bounds.height * 0.55)))
        }
        .padding(.bottom, 10)
        .background(theme.surface)
        .clipShape(shape)
        .overlay(shape.strokeBorder(ink.opacity(0.1), lineWidth: 1))
        .shadow(color: .black.opacity(0.35), radius: 24, y: 16)
        .frame(maxWidth: 440)
        .padding(.horizontal, 20)
    }

    private func rows(_ ink: Color) -> some View {
        VStack(spacing: 6) {
            if list.isEmpty {
                Text(L("لا توجد معلومات", "No data")).font(.postText(size: 12.5 * k)).foregroundStyle(ink.opacity(0.6))
                    .frame(maxWidth: .infinity, alignment: .leading).padding(8)
            }
            ForEach(Array(list.enumerated()), id: \.offset) { i, x in
                HStack(spacing: 8) {
                    Text(verbatim: "\(i + 1)").font(.postText(size: 10 * k, weight: .heavy)).foregroundStyle(Color(hex: 0x14233f))
                        .frame(width: 19 * k, height: 19 * k).background(Circle().fill(Color(hex: 0xe1c172)))
                    if !x.num.isEmpty {
                        Text(verbatim: L("فـ ", "Ch ") + x.num).font(.postText(size: 11 * k, weight: .heavy)).foregroundStyle(ink)
                            .padding(.horizontal, 9).frame(height: 19 * k)
                            .background(Capsule().fill(ink.opacity(0.1)))
                            .fixedSize()
                    }
                    Text(x.name.isEmpty ? "—" : x.name).font(.postText(size: 13 * k, weight: .bold)).foregroundStyle(ink)
                        .lineLimit(2)
                    Spacer(minLength: 0)
                    if !x.name.isEmpty { TopicCopy(text: x.name, side: 30, ink: ink) }
                }
                .padding(.horizontal, 8).padding(.vertical, 6)
                .overlay(Capsule().strokeBorder(ink.opacity(0.14), lineWidth: 1))
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 2)
    }
}
