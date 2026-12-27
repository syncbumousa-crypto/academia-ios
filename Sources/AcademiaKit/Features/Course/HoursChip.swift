import SwiftUI

/// اقتراحاتُ تبديل الساعات المكتبيّة داخل كبسولتها — مؤقّتة حتّى يختار صاحب التطبيق واحدًا
enum HoursStyle: String, CaseIterable, Identifiable {
    case arrows, tap, sides, swipe, menu, all
    var id: String { rawValue }
    static let key = "try.hoursStyle"

    var title: String {
        switch self {
        case .arrows: L("١ سهمين (الحالي)", "1 Arrows (current)")
        case .tap: L("٢ لمسة ونقاط", "2 Tap + dots")
        case .sides: L("٣ سهم من كل طرف", "3 Side chevrons")
        case .swipe: L("٤ سحب", "4 Swipe")
        case .menu: L("٥ قائمة", "5 Menu")
        case .all: L("٦ كلها ظاهرة", "6 Show all")
        }
    }
}

/// شريطُ اقتراحاتٍ مؤقّت
struct TryBar: View {
    @Environment(\.theme) private var theme
    let title: String
    let options: [(String, String)]
    @Binding var selection: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.postText(size: 11, weight: .semibold)).foregroundStyle(theme.inkSoft)
                .padding(.horizontal, 16)
            ScrollView(.horizontal) {
                HStack(spacing: 6) {
                    ForEach(options, id: \.0) { id, name in
                        Button { selection = id } label: {
                            Text(name).font(.postText(size: 12, weight: .bold))
                                .foregroundStyle(selection == id ? Color(hex: 0x14233f) : theme.ink)
                                .padding(.horizontal, 12).frame(height: 32)
                                .background(Capsule().fill(selection == id ? Color(hex: 0xe1c172) : theme.ink.opacity(0.08)))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
            }
            .scrollIndicators(.hidden)
        }
        .padding(.vertical, 6)
    }
}

struct HoursStyleBar: View {
    @AppStorage(HoursStyle.key) private var raw = HoursStyle.arrows.rawValue

    var body: some View {
        TryBar(title: L("تبديل الساعات المكتبيّة — اختر ثم افتح قسم الدكاترة", "Office hours switching — pick, then open Instructors"),
               options: HoursStyle.allCases.map { ($0.rawValue, $0.title) }, selection: $raw)
    }
}

struct HoursChip: View {
    @Environment(\.theme) private var theme
    let hours: [OfficeHour]
    /// تفتح بطاقة الدكتور
    let open: () -> Void
    @AppStorage(HoursStyle.key) private var raw = HoursStyle.arrows.rawValue
    @State private var index = 0

    private var cs: CalmChipStyle { CalmChipStyle(dark: theme.isDark) }
    private var total: Int { hours.count }
    private var i: Int { index % max(total, 1) }
    private var many: Bool { total > 1 }

    private func step(_ d: Int) {
        withAnimation(.snappy(duration: 0.25)) { index = (i + d + total) % total }
    }

    var body: some View {
        switch HoursStyle(rawValue: raw) ?? .arrows {
        case .arrows:
            chip {
                label.onTapGesture(perform: open)
                if many {
                    HStack(spacing: 0) {
                        arrow("arrowtriangle.up.fill") { step(1) }
                        arrow("arrowtriangle.down.fill") { step(-1) }
                    }
                    counter
                }
                value(i).onTapGesture(perform: open)
            }
        case .tap:
            chip {
                label
                value(i)
                if many {
                    HStack(spacing: 3) {
                        ForEach(0..<total, id: \.self) { n in
                            Capsule().fill(n == i ? cs.value : cs.label.opacity(0.35))
                                .frame(width: n == i ? 11 : 5, height: 5)
                        }
                    }
                }
            }
            .contentShape(Capsule())
            .onTapGesture { if many { step(1) } else { open() } }
            .sensoryFeedback(.selection, trigger: index)
        case .sides:
            chip {
                if many { arrow("chevron.backward") { step(-1) } }
                label.onTapGesture(perform: open)
                value(i).onTapGesture(perform: open)
                if many { arrow("chevron.forward") { step(1) } }
            }
        case .swipe:
            chip {
                label
                value(i)
                if many {
                    Image(systemName: "arrow.left.and.right").font(.system(size: 9, weight: .bold)).foregroundStyle(cs.label)
                    counter
                }
            }
            .contentShape(Capsule())
            .onTapGesture(perform: open)
            .gesture(DragGesture(minimumDistance: 14).onEnded { g in
                guard many, abs(g.translation.width) > abs(g.translation.height) else { return }
                step(g.translation.width > 0 ? 1 : -1)
            })
            .sensoryFeedback(.selection, trigger: index)
        case .menu:
            if many {
                Menu {
                    ForEach(Array(hours.enumerated()), id: \.offset) { n, h in
                        Button { index = n } label: {
                            if n == i { Label(h.label, systemImage: "checkmark") } else { Text(verbatim: h.label) }
                        }
                    }
                } label: {
                    chip {
                        label
                        value(i)
                        Text(verbatim: "+\(total - 1)").font(.postText(size: 10, weight: .heavy)).foregroundStyle(cs.label)
                        Image(systemName: "chevron.up.chevron.down").font(.system(size: 8, weight: .bold)).foregroundStyle(cs.label)
                    }
                }
                .buttonStyle(.plain)
            } else {
                chip { label; value(i) }.onTapGesture(perform: open)
            }
        case .all:
            ForEach(Array(hours.enumerated()), id: \.offset) { n, _ in
                chip {
                    if n == 0 { label }
                    value(n)
                }
                .onTapGesture(perform: open)
            }
        }
    }

    private func chip<V: View>(@ViewBuilder _ content: () -> V) -> some View {
        HStack(spacing: 5) { content() }.calmChip(dark: theme.isDark)
    }

    private var label: some View {
        Text(L("الساعات المكتبيّة", "Office hours")).font(.postText(size: 11, weight: .semibold)).foregroundStyle(cs.label).lineLimit(1)
    }

    private func value(_ n: Int) -> some View {
        Text(verbatim: hours[n].label).font(.postText(size: 11, weight: .heavy)).foregroundStyle(cs.value)
            .lineLimit(1).contentTransition(.numericText())
    }

    private var counter: some View {
        HStack(spacing: 1) {
            Text(verbatim: "\(i + 1)")
            Text(verbatim: "/")
            Text(verbatim: "\(total)")
        }
        .font(.postText(size: 10, weight: .semibold)).monospacedDigit().foregroundStyle(cs.label)
    }

    private func arrow(_ symbol: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: symbol.hasPrefix("chevron") ? 10 : 7, weight: .bold)).foregroundStyle(cs.value)
                .frame(width: 18, height: 24).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
