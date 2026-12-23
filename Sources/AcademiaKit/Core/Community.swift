import SwiftUI

/// المجتمعات المفتوحة. الثلاثة صدفةٌ واحدة بإعدادٍ مختلف (كما في الموقع: نفس `index.html`
/// بفروقٍ في العنوان والألوان والكتالوج وجدول الخادم). فكل ما يميّز مجتمعًا يسكن هنا وحده.
enum Community: String, Codable, CaseIterable, Identifiable, Sendable {
    case maslakh, mudarraj, hive

    var id: String { rawValue }

    /// قيمة `?com=` — المسلخ هو الافتراضيّ في الخادم فلا يُرسل له شيء
    var queryValue: String? { self == .maslakh ? nil : rawValue }

    /// ما يردّه الخادم في ترويسة `x-com` — يُطابق قبل قبول أي بيانات
    var serverTag: String { rawValue }

    var name: L10n.Pair {
        switch self {
        case .maslakh: return .init("المسلخ", "Almaslakh")
        case .mudarraj: return .init("المدرج", "Almudarraj")
        case .hive: return .init("الخلية", "The Hive")
        }
    }

    /// اسم العلامة في رأس الصفحة (المسلخ يُكتب «مسلخ54» على موقعه)
    var brand: L10n.Pair {
        switch self {
        case .maslakh: return .init("مسلخ54", "Mslakh54")
        case .mudarraj: return .init("المدرج", "Almudarraj")
        case .hive: return .init("الخلية", "The Hive")
        }
    }

    var org: L10n.Pair {
        switch self {
        case .maslakh: return .init("جامعة الملك فهد للبترول والمعادن", "King Fahd University of Petroleum & Minerals")
        case .mudarraj: return .init("جامعة الملك سعود", "King Saud University")
        case .hive: return .init("جامعة مانشستر", "The University of Manchester")
        }
    }

    var city: L10n.Pair {
        switch self {
        case .maslakh: return .init("الظهران", "Dhahran")
        case .mudarraj: return .init("الرياض", "Riyadh")
        case .hive: return .init("مانشستر", "Manchester")
        }
    }

    /// طرفا التدرّج ولون الإبراز من `shared/communities.js`
    var gradientA: Color {
        switch self {
        case .maslakh: Color(hex: 0x0e3b41)
        case .mudarraj: Color(hex: 0x0a4a6c)
        case .hive: Color(hex: 0x3d0a5c)
        }
    }
    var gradientB: Color {
        switch self {
        case .maslakh: Color(hex: 0x1f7a85)
        case .mudarraj: Color(hex: 0x1a8abe)
        case .hive: Color(hex: 0x660099)
        }
    }
    var accent: Color {
        switch self {
        case .maslakh: Color(hex: 0xd0aa68)
        case .mudarraj: Color(hex: 0x82c3d8)
        case .hive: Color(hex: 0xffcc33)
        }
    }

    /// شعار الجامعة الأبيض (للورقة في «استكشاف» والعلامة المائية) — اسم الأصل في الكتالوج
    var logoAsset: String {
        switch self {
        case .maslakh: "uni-kfupm"
        case .mudarraj: "uni-ksu"
        case .hive: "uni-uom"
        }
    }

    /// المسلخ وحده عنده صفحة «المحادثات»
    var hasChatsTab: Bool { self == .maslakh }
    /// الخلية تُخفي «الغياب والتأخير» (`AC_CFG.hide.abs`)
    var hidesAbsence: Bool { self == .hive }

    /// الأيقونة البديلة الموافقة للمجتمع (تُقترح عند الدخول أول مرة)
    var suggestedIcon: AppIconChoice {
        switch self {
        case .maslakh: .maslakh
        case .mudarraj: .mudarraj
        case .hive: .hive
        }
    }
}

/// أين يقف المستخدم: في «أكاديميا» الأساس، أو داخل مجتمع
enum Space: Hashable, Codable, Sendable {
    case hub
    case community(Community)

    var community: Community? { if case .community(let c) = self { return c }; return nil }
}

/// مجتمعات «قريبًا» تُعرض في «استكشاف» مطفأةً (عيّنة من السجلّ؛ القائمة الكاملة ٩٥)
struct SoonCommunity: Identifiable, Hashable {
    let id: String
    let name: L10n.Pair
    let kind: Kind
    let a: Color, b: Color
    enum Kind: String, CaseIterable { case uni, stage, admit, license, intl
        var label: L10n.Pair {
            switch self {
            case .uni: .init("جامعات", "Universities")
            case .stage: .init("مراحل دراسية", "School stages")
            case .admit: .init("اختبارات قبول", "Admission tests")
            case .license: .init("رخص مهنية", "Professional licences")
            case .intl: .init("شهادات دولية", "International certificates")
            }
        }
    }

    static let samples: [SoonCommunity] = [
        .init(id: "ksu-kku", name: .init("جامعة الملك خالد", "King Khalid University"), kind: .uni, a: Color(hex: 0x1d3b2a), b: Color(hex: 0x3f7a55)),
        .init(id: "qudurat", name: .init("القدرات", "Qudurat"), kind: .admit, a: Color(hex: 0x2b2a4c), b: Color(hex: 0x5a56a8)),
        .init(id: "tahsili", name: .init("التحصيلي", "Tahsili"), kind: .admit, a: Color(hex: 0x3b2a1d), b: Color(hex: 0x8a5e3c)),
        .init(id: "step", name: .init("ستيب", "STEP"), kind: .admit, a: Color(hex: 0x1f2f3b), b: Color(hex: 0x466a8d)),
        .init(id: "smle", name: .init("الهيئة الطبية", "SMLE"), kind: .license, a: Color(hex: 0x3b1f1f), b: Color(hex: 0x8d2e2e)),
        .init(id: "ielts", name: .init("الآيلتس", "IELTS"), kind: .intl, a: Color(hex: 0x3b0f2a), b: Color(hex: 0x9a2e6a)),
        .init(id: "sat", name: .init("سات", "SAT"), kind: .intl, a: Color(hex: 0x1f2f3b), b: Color(hex: 0x466a8d)),
        .init(id: "thanawi", name: .init("الثانوي", "High school"), kind: .stage, a: Color(hex: 0x2c4a1d), b: Color(hex: 0x5e8a3c)),
    ]
}
