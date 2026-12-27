import SwiftUI

/// اقتراحاتُ ثيم نافذة «مواضيع المادة» — مؤقّتة حتّى يختار صاحب التطبيق واحدًا
enum TopicsTheme: String, CaseIterable, Identifiable {
    case glass, navy, teal, tiles, paper, capsules
    var id: String { rawValue }
    static let key = "try.topicsTheme"

    var title: String {
        switch self {
        case .glass: L("١ زجاج أبل", "1 Apple glass")
        case .navy: L("٢ كحلي وذهبي", "2 Navy & gold")
        case .teal: L("٣ أخضر بحري", "3 Teal")
        case .tiles: L("٤ بطاقات", "4 Tiles")
        case .paper: L("٥ ورق", "5 Paper")
        case .capsules: L("٦ كبسولات", "6 Capsules")
        }
    }
}

/// الشريط تحت الكتب
struct TopicsThemeBar: View {
    @AppStorage(TopicsTheme.key) private var raw = TopicsTheme.glass.rawValue

    var body: some View {
        TryBar(title: L("ثيم نافذة المواضيع — اختر ثم افتح «مواضيع المادة»", "Topics window theme — pick, then open Course topics"),
               options: TopicsTheme.allCases.map { ($0.rawValue, $0.title) }, selection: $raw)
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

/// ألوان كلّ اقتراح
private struct TopicsStyle {
    var ink: Color
    var title: Color
    var accent: Color          // قرص الرقم
    var onAccent: Color
    var pill: Color            // رقاقة العدد
    var onPill: Color
    var edge: Color
}

struct TopicsCard: View {
    @Environment(\.theme) private var theme
    let list: [(num: String, name: String)]
    @AppStorage(TopicsTheme.key) private var raw = TopicsTheme.glass.rawValue
    /// طول الصفوف الفعليّ: اللوح بقدرها، ولا يزيد على أكثر من نصف النافذة
    @State private var rowsHeight: CGFloat = 0

    private var kind: TopicsTheme { TopicsTheme(rawValue: raw) ?? .glass }
    private var k: CGFloat { Live.dbl("topics.scale", 1.15) }

    private var st: TopicsStyle {
        let navy = Color(hex: 0x14233f), gold = Color(hex: 0xe1c172)
        switch kind {
        case .glass:
            return .init(ink: theme.ink, title: theme.ink, accent: theme.ink.opacity(0.12), onAccent: theme.ink,
                         pill: theme.ink.opacity(0.12), onPill: theme.ink, edge: .white.opacity(0.14))
        case .navy:
            return .init(ink: Color(hex: 0xf1ead8), title: gold, accent: gold, onAccent: navy,
                         pill: gold, onPill: navy, edge: gold.opacity(0.45))
        case .teal:
            return .init(ink: .white, title: .white, accent: .white.opacity(0.92), onAccent: Color(hex: 0x1f4850),
                         pill: .white.opacity(0.18), onPill: .white, edge: .white.opacity(0.18))
        case .tiles, .capsules:
            return .init(ink: theme.ink, title: theme.ink, accent: gold, onAccent: navy,
                         pill: theme.ink.opacity(0.1), onPill: theme.ink, edge: theme.ink.opacity(0.1))
        case .paper:
            return .init(ink: navy, title: navy, accent: navy, onAccent: Color(hex: 0xf7f2e6),
                         pill: navy.opacity(0.08), onPill: navy, edge: navy.opacity(0.14))
        }
    }

    var body: some View {
        let s = st
        let shape = RoundedRectangle(cornerRadius: kind == .paper ? 16 : 28, style: .continuous)
        let content = VStack(spacing: 0) {
            HStack(spacing: 10) {
                Text(L("مواضيع المادة", "Course topics")).font(.display(size: 15 * k, weight: .bold)).foregroundStyle(s.title)
                Spacer(minLength: 0)
                Text(verbatim: "\(list.count)").font(.postText(size: 12 * k, weight: .bold)).foregroundStyle(s.onPill)
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .background(Capsule().fill(s.pill))
            }
            .padding(.horizontal, 18).padding(.top, 16).padding(.bottom, 12)
            ScrollView {
                rows(s).onGeometryChange(for: CGFloat.self) { $0.size.height } action: { rowsHeight = $0 }
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(height: min(rowsHeight, min(520, UIScreen.main.bounds.height * 0.55)))
        }
        .padding(.bottom, 10)

        return surface(content, shape)
            .overlay(shape.strokeBorder(s.edge, lineWidth: 1))
            .shadow(color: .black.opacity(0.35), radius: 24, y: 16)
            .frame(maxWidth: 440)
            .padding(.horizontal, 20)
    }

    @ViewBuilder
    private func surface<V: View>(_ v: V, _ shape: RoundedRectangle) -> some View {
        switch kind {
        case .glass:
            v.clipShape(shape)
                .liquidGlass(shape, interactive: false) { x in x.background(shape.fill(.ultraThinMaterial)) }
        case .navy:
            v.background(Color(hex: 0x14233f)).clipShape(shape)
        case .teal:
            v.background(LinearGradient(colors: [Color(hex: 0x2c5e65), Color(hex: 0x163a41)], startPoint: .top, endPoint: .bottom))
                .clipShape(shape)
        case .tiles, .capsules:
            v.background(theme.surface).clipShape(shape)
        case .paper:
            v.background(Color(hex: 0xf7f2e6)).clipShape(shape)
        }
    }

    private func rows(_ s: TopicsStyle) -> some View {
        VStack(spacing: kind == .tiles || kind == .capsules ? 6 : 0) {
            if list.isEmpty {
                Text(L("لا توجد معلومات", "No data")).font(.postText(size: 12.5 * k)).foregroundStyle(s.ink.opacity(0.6))
                    .frame(maxWidth: .infinity, alignment: .leading).padding(8)
            }
            ForEach(Array(list.enumerated()), id: \.offset) { i, x in
                row(i, x.num, x.name, s)
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 2)
    }

    @ViewBuilder
    private func row(_ i: Int, _ num: String, _ name: String, _ s: TopicsStyle) -> some View {
        let line = HStack(spacing: 10) {
            Text(verbatim: "\(i + 1)").font(.postText(size: 10 * k, weight: .heavy)).foregroundStyle(s.onAccent)
                .frame(width: 19 * k, height: 19 * k).background(Circle().fill(s.accent))
            Text(name.isEmpty ? "—" : name).font(.postText(size: 13 * k, weight: .bold)).foregroundStyle(s.ink)
                .lineLimit(2)
            Spacer(minLength: 0)
            if !num.isEmpty {
                Text(verbatim: L("فـ ", "Ch ") + num).font(.postText(size: 11 * k, weight: .semibold))
                    .foregroundStyle(s.ink.opacity(0.6)).fixedSize()
            }
            if !name.isEmpty { TopicCopy(text: name, side: 30, ink: s.ink) }
        }
        .padding(.horizontal, 8).padding(.vertical, 6)

        switch kind {
        case .tiles:
            line.background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(s.ink.opacity(0.07)))
        case .capsules:
            line.overlay(Capsule().strokeBorder(s.ink.opacity(0.14), lineWidth: 1))
        case .glass, .navy, .teal, .paper:
            line.overlay(alignment: .top) { if i > 0 { Rectangle().fill(s.ink.opacity(0.1)).frame(height: 1) } }
        }
    }
}
