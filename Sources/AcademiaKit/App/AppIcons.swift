import SwiftUI
import Observation

/// الأيقونات البديلة. كلها من علامة أكاديميا (النجمة وفي فراغها الثعلب) على ألوان الموقع،
/// ونسخُ المجتمعات بألوانها — لا بشعارات الجامعات (علاماتٌ تجارية تحتاج إذنًا).
/// الأسماء هنا = أسماء مجموعات الأيقونات في `Assets.xcassets` (تُبنى بـ`ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES`).
enum AppIconChoice: String, CaseIterable, Identifiable, Codable {
    case primary            // ذهبيّة على بترولي — أيقونة الموقع اليوم (star-tile)
    case academiaDark
    case academiaLight
    case classic            // رزمة البطائق «؟/≡» — الأيقونة الأولى للموقع
    case maslakh
    case mudarraj
    case hive
    case fox                // الثعلب وحده

    var id: String { rawValue }

    /// `nil` = الأيقونة الأساسية
    var assetName: String? {
        switch self {
        case .primary: nil
        case .academiaDark: "AppIcon-Dark"
        case .academiaLight: "AppIcon-Light"
        case .classic: "AppIcon-Classic"
        case .maslakh: "AppIcon-Maslakh"
        case .mudarraj: "AppIcon-Mudarraj"
        case .hive: "AppIcon-Hive"
        case .fox: "AppIcon-Fox"
        }
    }

    /// صورة المعاينة داخل التطبيق (أصلٌ عاديّ — أيقونات التطبيق لا تُقرأ بـ`Image`)
    var previewAsset: String { "icon-preview-\(rawValue)" }

    var title: L10n.Pair {
        switch self {
        case .primary: .init("أكاديميا", "Academia")
        case .academiaDark: .init("الليل", "Night")
        case .academiaLight: .init("النهار", "Day")
        case .classic: .init("الكلاسيكية", "Classic")
        case .maslakh: .init("المسلخ", "Almaslakh")
        case .mudarraj: .init("المدرج", "Almudarraj")
        case .hive: .init("الخلية", "The Hive")
        case .fox: .init("الثعلب", "The Fox")
        }
    }

    var group: L10n.Pair {
        switch self {
        case .maslakh, .mudarraj, .hive: .init("المجتمعات", "Communities")
        default: .init("أكاديميا", "Academia")
        }
    }
}

@MainActor
@Observable
final class AppIconManager {
    private(set) var current: AppIconChoice = .primary
    private(set) var error: String?

    /// لا يُلمس `UIApplication.shared` هنا: يُبنى المدير مع `AppModel` داخل `App.init` قبل أن يقوم كائن التطبيق
    init() {}

    /// يُنادى من `AppModel.boot()` — والتطبيق قائم
    func refresh() {
        let name = UIApplication.shared.alternateIconName
        current = AppIconChoice.allCases.first { $0.assetName == name } ?? .primary
    }

    var supported: Bool { UIApplication.shared.supportsAlternateIcons }

    func set(_ choice: AppIconChoice) async {
        guard choice != current, supported else { return }
        do {
            try await UIApplication.shared.setAlternateIconName(choice.assetName)
            current = choice
            error = nil
        } catch {
            self.error = error.localizedDescription
        }
    }
}
