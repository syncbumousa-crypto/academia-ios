import SwiftUI

/// كبسولة «الساعات المكتبيّة» — «لمسة ونقاط» (اختيار صاحب التطبيق):
/// اللمسة تنتقل للفترة التالية، والنقاط تبيّن أيّها المعروضة. وذات الفترة الواحدة تفتح بطاقة الدكتور
struct HoursChip: View {
    @Environment(\.theme) private var theme
    let hours: [OfficeHour]
    /// تفتح بطاقة الدكتور
    let open: () -> Void
    @State private var index = 0

    var body: some View {
        let cs = CalmChipStyle(dark: theme.isDark)
        let total = hours.count
        let i = index % max(total, 1)
        return HStack(spacing: 5) {
            Text(L("الساعات المكتبيّة", "Office hours")).font(.postText(size: 11, weight: .semibold)).foregroundStyle(cs.label).lineLimit(1)
            Text(verbatim: hours[i].label).font(.postText(size: 11, weight: .heavy)).foregroundStyle(cs.value)
                .lineLimit(1).contentTransition(.numericText())
            if total > 1 {
                HStack(spacing: 3) {
                    ForEach(0..<total, id: \.self) { n in
                        Capsule().fill(n == i ? cs.value : cs.label.opacity(0.35))
                            .frame(width: n == i ? 11 : 5, height: 5)
                    }
                }
            }
        }
        .calmChip(dark: theme.isDark)
        .contentShape(Capsule())
        .onTapGesture {
            if total > 1 { withAnimation(.snappy(duration: 0.25)) { index = (i + 1) % total } } else { open() }
        }
        .sensoryFeedback(.selection, trigger: index)
    }
}
