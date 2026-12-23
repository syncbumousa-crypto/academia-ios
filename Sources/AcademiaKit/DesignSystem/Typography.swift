import SwiftUI

/// الخطوط كما في الموقع، بإذن صاحبه:
///  · الأساس «أكاديميا» (الجلد المسطّح): **HT Heliopolis** لكل شيء، بزخرفة `swsh` كما في `skin-flat.css`.
///  · المجتمعات: **IBM Plex Sans Arabic** للمتن، و**KFUPM Display** للعناوين والعلامة وأرقام الكتب.
///  · **Caffie Lofie** للأرقام وحدها (عدّادات كبسولات المجلدات).
/// الأسماء هنا أسماء PostScript داخل الملفات بعينها (`IBMPlexSansArabic-Medm` لا `-Medium`) — وإلا سقط النظام إلى خطّه بصمت.
/// السلّم مرفوعٌ عن كثافة سطح المكتب (١١–١٣) إلى حدود iOS، ويتبع Dynamic Type.
enum AppFont {
    case largeTitle, title, title2, headline, body, callout, subheadline, footnote, caption, caption2

    /// المقاس من الطبقة الحيّة: "font.<الاسم>" ثم يُضرب في "font.scale"
    var size: CGFloat { Live.num("font.\(self)", baseSize) * Live.num("font.scale", 1) }

    var baseSize: CGFloat {
        switch self {
        case .largeTitle: 30
        case .title: 22
        case .title2: 20
        case .headline: 17
        case .body: 16
        case .callout: 15
        case .subheadline: 14
        case .footnote: 13
        case .caption: 12
        case .caption2: 11
        }
    }

    var relative: Font.TextStyle {
        switch self {
        case .largeTitle: .largeTitle
        case .title: .title
        case .title2: .title2
        case .headline: .headline
        case .body: .body
        case .callout: .callout
        case .subheadline: .subheadline
        case .footnote: .footnote
        case .caption: .caption
        case .caption2: .caption2
        }
    }

    var uiStyle: UIFont.TextStyle {
        switch self {
        case .largeTitle: .largeTitle
        case .title: .title1
        case .title2: .title2
        case .headline: .headline
        case .body: .body
        case .callout: .callout
        case .subheadline: .subheadline
        case .footnote: .footnote
        case .caption: .caption1
        case .caption2: .caption2
        }
    }

    var defaultWeight: Font.Weight {
        switch self {
        case .largeTitle, .title, .title2, .headline: .bold
        case .body, .caption, .caption2: .medium
        case .callout, .subheadline, .footnote: .semibold
        }
    }

    /// العناوين الكبيرة بالخطّ العرضيّ (KFUPM Display في المجتمعات)
    var isDisplay: Bool { self == .largeTitle || self == .title }
}

/// عائلة الخطّ الحالية — تُضبط من `AppModel` حين يتبدّل المكان (الأساس أو مجتمع)
enum Typeface: Sendable {
    case heliopolis, plex, kfupm

    nonisolated(unsafe) static var current: Typeface = .plex

    /// الأساس Heliopolis · المسلخ KFUPM Display كلّه (أسماءً وعناوين ومتنًا، كهويّة جامعته) · سائر المجتمعات Plex
    static func forSpace(_ s: Space) -> Typeface {
        switch s {
        case .hub: return .heliopolis
        case .community(.maslakh): return .kfupm
        default: return .plex
        }
    }

    func body(_ w: Font.Weight) -> String {
        switch self {
        case .heliopolis:
            switch w {
            case .heavy, .black: return "HTHeliopolis-Heavy"
            case .bold: return "HTHeliopolis-Bold"
            case .semibold: return "HTHeliopolis-SemiBold"
            case .medium: return "HTHeliopolis-Medium"
            case .thin, .ultraLight: return "HTHeliopolis-Thin"
            default: return "HTHeliopolis-Regular"
            }
        case .kfupm:
            // للخطّ وزنان: العاديّ للمتن والعريض لما ثقل
            switch w {
            case .semibold, .bold, .heavy, .black: return "KFUPM-Bold"
            default: return "KFUPM-Regular"
            }
        case .plex:
            switch w {
            case .bold, .heavy, .black: return "IBMPlexSansArabic-Bold"
            case .semibold: return "IBMPlexSansArabic-SmBld"
            case .medium: return "IBMPlexSansArabic-Medm"
            default: return "IBMPlexSansArabic"
            }
        }
    }

    /// العرضيّ: Heliopolis نفسه في الأساس، وKFUPM Display في المجتمعات
    func display(_ w: Font.Weight) -> String {
        switch self {
        case .heliopolis: return body(w == .regular ? .regular : .bold)
        case .plex, .kfupm: return w == .regular || w == .medium ? "KFUPM-Regular" : "KFUPM-Bold"
        }
    }

    /// زخرفة Heliopolis (`font-feature-settings: 'swsh' 1`)
    var swash: Bool { self == .heliopolis }
}

enum FontFactory {
    /// خطٌّ مخصّص بميزة OpenType اختيارية، يتّسع مع Dynamic Type
    static func make(_ name: String, size: CGFloat, style: UIFont.TextStyle?, swash: Bool) -> Font {
        guard swash, let base = UIFont(name: name, size: size) else {
            if let style { return .custom(name, size: size, relativeTo: Font.TextStyle(style)) }
            return .custom(name, size: size)
        }
        let feature: [UIFontDescriptor.FeatureKey: Any] = [
            UIFontDescriptor.FeatureKey(rawValue: "CTFeatureOpenTypeTag"): "swsh",
            UIFontDescriptor.FeatureKey(rawValue: "CTFeatureOpenTypeValue"): 1
        ]
        let desc = base.fontDescriptor.addingAttributes([.featureSettings: [feature]])
        var font = UIFont(descriptor: desc, size: size)
        if let style { font = UIFontMetrics(forTextStyle: style).scaledFont(for: font) }
        return Font(font as CTFont)
    }
}

extension Font.TextStyle {
    init(_ s: UIFont.TextStyle) {
        switch s {
        case .largeTitle: self = .largeTitle
        case .title1: self = .title
        case .title2: self = .title2
        case .title3: self = .title3
        case .headline: self = .headline
        case .callout: self = .callout
        case .subheadline: self = .subheadline
        case .footnote: self = .footnote
        case .caption1: self = .caption
        case .caption2: self = .caption2
        default: self = .body
        }
    }
}

extension Font {
    /// خطّ المتن (اسمه التاريخيّ «plex» — يتبع عائلة المكان الحالية)
    static func plex(_ style: AppFont, weight: Font.Weight? = nil) -> Font {
        let w = weight ?? style.defaultWeight
        let tf = Typeface.current
        let name = style.isDisplay ? tf.display(w) : tf.body(w)
        return FontFactory.make(name, size: style.size, style: style.uiStyle, swash: tf.swash)
    }

    /// متن المساهمات كالموقع: IBM Plex Sans Arabic دائمًا، أيًّا كانت عائلة المكان (`body` في الموقع)
    static func postText(size: CGFloat, weight: Font.Weight = .regular) -> Font {
        FontFactory.make(Typeface.plex.body(weight), size: size * Live.num("font.scale", 1), style: nil, swash: false)
    }

    static func plex(size: CGFloat, weight: Font.Weight = .medium) -> Font {
        let size = size * Live.num("font.scale", 1)
        let tf = Typeface.current
        return FontFactory.make(tf.body(weight), size: size, style: nil, swash: tf.swash)
    }

    /// العرضيّ: العلامة في الرأس، وأرقام الكتب المرسومة، وعناوين الشاشات
    static func display(size: CGFloat, weight: Font.Weight = .bold) -> Font {
        let size = size * Live.num("font.scale", 1) * Live.num("font.displayScale", 1)
        let tf = Typeface.current
        return FontFactory.make(tf.display(weight), size: size, style: nil, swash: tf.swash)
    }

    /// Caffie Lofie — للأرقام وحدها (٠–٩ و: وd وm)
    static func digits(size: CGFloat) -> Font { .custom("CaffieLofie", size: size) }
}

/// سلّم المسافات (شبكة الموقع الكثيفة بخطوة ٢) والأنصاف
enum Space_ {
    static let xxs: CGFloat = 2, xs: CGFloat = 4, s: CGFloat = 6, m: CGFloat = 8, l: CGFloat = 12, xl: CGFloat = 16, xxl: CGFloat = 24, xxxl: CGFloat = 32
}

enum Radius {
    static var chip: CGFloat { Live.num("radius.chip", 8) }
    static var row: CGFloat { Live.num("radius.row", 14) }
    static var card: CGFloat { Live.num("radius.card", 18) }
    static var community: CGFloat { Live.num("radius.community", 22) }
    static var panel: CGFloat { Live.num("radius.panel", 26) }
}

/// منحنيات الحركة من الموقع: (.32,.72,0,1) للتحوّل — منحنى أوراق Apple
enum Motion {
    static let morph = Animation.smooth(duration: 0.32)
    static let micro = Animation.easeOut(duration: 0.15)
    static let settle = Animation.spring(response: 0.42, dampingFraction: 0.86)
    static let pane = Animation.smooth(duration: 0.44)
}
