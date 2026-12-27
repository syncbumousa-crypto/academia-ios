import SwiftUI

/// اقتراحاتُ كبسولة المصادر وهي مطويّة — مؤقّتة حتّى يختار صاحب التطبيق واحدًا (والنافذة المفتوحة واحدة)
enum SourcesStyle: String, CaseIterable, Identifiable {
    case chip, bare, icons, words, outline, gray
    var id: String { rawValue }
    static let key = "try.sourcesStyle"

    var title: String {
        switch self {
        case .chip: L("١ كبسولة صغيرة", "1 Small chip")
        case .bare: L("٢ بدون خلفية", "2 No background")
        case .icons: L("٣ أيقونات ورقم", "3 Icons + count")
        case .words: L("٤ نص هادئ", "4 Quiet text")
        case .outline: L("٥ إطار رفيع", "5 Thin outline")
        case .gray: L("٦ بدون ألوان", "6 No colors")
        }
    }

    var filled: Bool { self == .chip || self == .gray }
    var lined: Bool { self == .chip || self == .outline || self == .gray }
    var height: CGFloat { lined ? 30 : 26 }
    var pad: CGFloat { lined ? 11 : 0 }
}

/// الشريط تحت الكتب
struct SourcesStyleBar: View {
    @Environment(\.theme) private var theme
    @AppStorage(SourcesStyle.key) private var raw = SourcesStyle.chip.rawValue

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(L("كبسولة المصادر — اختر ثم افتح قسم المصادر", "Sources capsule — pick, then open Sources"))
                .font(.postText(size: 11, weight: .semibold)).foregroundStyle(theme.inkSoft)
                .padding(.horizontal, 16)
            ScrollView(.horizontal) {
                HStack(spacing: 6) {
                    ForEach(SourcesStyle.allCases) { s in
                        let on = raw == s.rawValue
                        Button { raw = s.rawValue } label: {
                            Text(s.title).font(.postText(size: 12, weight: .bold))
                                .foregroundStyle(on ? Color(hex: 0x14233f) : theme.ink)
                                .padding(.horizontal, 12).frame(height: 32)
                                .background(Capsule().fill(on ? Color(hex: 0xe1c172) : theme.ink.opacity(0.08)))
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
