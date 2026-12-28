import SwiftUI

/// جلدٌ واحد بقيمٍ تختلف: الأساس «أكاديميا» رماديّ محايد (الجلد المسطّح)،
/// وكل مجتمع يعيد صبغ الواجهة نفسها — المسلخ بترولي، المدرج سماويّ، الخلية بنفسجيّ وأصفر.
/// القاعدة من الموقع: **الصبغة في الزجاج لا في الحبر** — النص حبرٌ صلبٌ بتباين ≥ ٤٫٥:١.
struct Theme: Equatable {
    var ink: Color            // --c-ink
    var inkSoft: Color        // --c-ink-soft
    var tint: Color           // --c-kfupm
    var tintSoft: Color       // --c-kfupm-soft
    var tintText: Color       // --brand-tx (التيل نصًّا على الداكن)
    var gold: Color           // --c-gold / الذهبي الفاتح #e1c172 في الداكن
    var bg: Color             // --bg
    var surface: Color        // --surface
    var border: Color
    var placeholder: Color
    var glass: Color          // --glass
    var glassMix: Double      // --glass-mix
    var bookFrom: Color       // غلاف الكتاب المرسوم
    var bookTo: Color
    var bookBand: Color
    var glowA: Color          // توهّج الرأس
    var glowB: Color
    var isDark: Bool
    /// رقم مراجعة الطبقة الحيّة — يتبدّل فيُعاد الرسم
    var rev: Int = 0
    /// لون «المختار» (الكبسولة، الزرّ الرئيسيّ، قرص الحساب) ونصّه:
    /// المجتمعات ذهبٌ بحبرٍ كحليّ؛ والأساس «أكاديميا» **أبيض وأسود** — الحبر خلفيةً والخلفية حبرًا (الجلد المسطّح)
    var accentA: Color = Color(hex: 0xf3dfa6)
    var accentB: Color = Color(hex: 0xd8b56a)
    var onAccent: Color = Color(hex: 0x14233f)
    /// لون العلامة (النجمة والثعلب): ذهبيّ في داكن المجتمعات، وأبيض/أسود في الأساس
    var markColor: Color? = nil
    /// أعلى زجاج الشريط والنوافذ في الداكن (‎.ba8‎)، وأسفلُه سطحُ المكان
    var barHigh: Color = Color(hex: 0x466c73)

    var pill: LinearGradient { LinearGradient(colors: [accentA, accentB], startPoint: .top, endPoint: .bottom) }
    var mark: Color { markColor ?? (isDark ? Color(hex: 0xe1c172) : tint) }

    // ثوابت مشتركة
    static let pillGold = LinearGradient(colors: [Color(hex: 0xf3dfa6), Color(hex: 0xd8b56a)], startPoint: .top, endPoint: .bottom)
    static let avatarGold = LinearGradient(colors: [Color(hex: 0xf0d999), Color(hex: 0xc9a25c)], startPoint: .topLeading, endPoint: .bottomTrailing)
    static let pillInk = Color(hex: 0x14233f)
    static let ok = Color(hex: 0x4e9d57)
    static let warn = Color(hex: 0xd1791f)
    static let danger = Color(hex: 0xc0455f)
    static let sunPlus = Color(hex: 0xf2c94c)

    static func make(_ space: Space, dark: Bool) -> Theme {
        let base: Theme
        switch space {
        case .hub: base = dark ? .hubDark : .hubLight
        case .community(.maslakh): base = dark ? .maslakhDark : .maslakhLight
        case .community(.mudarraj): base = dark ? .mudarrajDark : .mudarrajLight
        case .community(.hive): base = dark ? .hiveDark : .hiveLight
        }
        let name: String
        switch space {
        case .hub: name = "hub"
        case .community(let c): name = c.rawValue
        }
        return base.live(name, dark: dark)
    }

    func revised(_ r: Int) -> Theme { var t = self; t.rev = r; return t }

    /// يطبّق ألوان `live.json`: "maslakh.dark.gold" ثم "all.dark.gold" ثم "all.gold"
    func live(_ space: String, dark: Bool) -> Theme {
        let scheme = dark ? "dark" : "light"
        func c(_ field: String, _ v: Color) -> Color {
            Live.color(["\(space).\(scheme).\(field)", "\(space).\(field)", "all.\(scheme).\(field)", "all.\(field)"], v)
        }
        var t = self
        t.ink = c("ink", ink); t.inkSoft = c("inkSoft", inkSoft); t.tint = c("tint", tint); t.tintSoft = c("tintSoft", tintSoft)
        t.tintText = c("tintText", tintText); t.gold = c("gold", gold); t.bg = c("bg", bg); t.surface = c("surface", surface)
        t.border = c("border", border); t.placeholder = c("placeholder", placeholder); t.glass = c("glass", glass)
        t.bookFrom = c("bookFrom", bookFrom); t.bookTo = c("bookTo", bookTo); t.bookBand = c("bookBand", bookBand)
        t.glowA = c("glowA", glowA); t.glowB = c("glowB", glowB)
        t.accentA = c("accentA", accentA); t.accentB = c("accentB", accentB); t.onAccent = c("onAccent", onAccent)
        if markColor != nil || Live.t.colors?.keys.contains(where: { $0.hasSuffix(".mark") }) == true { t.markColor = c("mark", mark) }
        t.glassMix = Live.dbl("\(space).\(scheme).glassMix", Live.dbl("all.glassMix", glassMix))
        return t
    }

    // MARK: الأساس (skin-flat)
    static let hubLight = Theme(ink: Color(hex: 0x37352f), inkSoft: Color(hex: 0x787774), tint: Color(hex: 0x37352f), tintSoft: Color(hex: 0xf1f0ee),
                                tintText: Color(hex: 0x37352f), gold: Color(hex: 0x9b8d74), bg: .white, surface: .white, border: Color(hex: 0xe9e9e7),
                                placeholder: Color(hex: 0xa5a29c), glass: Color(hex: 0xf1f0ee), glassMix: 0.54,
                                bookFrom: Color(hex: 0x3a6f76), bookTo: Color(hex: 0x22454b), bookBand: Color(hex: 0x1c3f45),
                                glowA: Color(hex: 0x37352f, alpha: 0.08), glowB: Color(hex: 0x37352f, alpha: 0.04), isDark: false,
                                accentA: Color(hex: 0x37352f), accentB: Color(hex: 0x37352f), onAccent: .white, markColor: Color(hex: 0x37352f))
    static let hubDark = Theme(ink: Color(hex: 0xe6e6e4), inkSoft: Color(hex: 0x9b9a97), tint: Color(hex: 0xe6e6e4), tintSoft: Color(hex: 0x252525),
                               tintText: Color(hex: 0xe6e6e4), gold: Color(hex: 0xb9ab8e), bg: Color(hex: 0x191919), surface: Color(hex: 0x202020), border: Color(hex: 0x2f2f2f),
                               placeholder: Color(hex: 0x6f6f6c), glass: Color(hex: 0x252525), glassMix: 0.63,
                               bookFrom: Color(hex: 0x3a6f76), bookTo: Color(hex: 0x22454b), bookBand: Color(hex: 0x1c3f45),
                               glowA: Color(hex: 0x3a3a38, alpha: 0.7), glowB: Color(hex: 0xffffff, alpha: 0.04), isDark: true,
                               accentA: Color(hex: 0xe6e6e4), accentB: Color(hex: 0xe6e6e4), onAccent: Color(hex: 0x191919), markColor: .white, barHigh: Color(hex: 0x5a5a58))

    // MARK: المسلخ (بترولي KFUPM)
    static let maslakhLight = Theme(ink: Color(hex: 0x14233f), inkSoft: Color(hex: 0x5d6b82), tint: Color(hex: 0x2c5e65), tintSoft: Color(hex: 0xe7eff0),
                                    tintText: Color(hex: 0x2c5e65), gold: Color(hex: 0xc9a25c), bg: .white, surface: .white, border: Color(hex: 0xd7dee8),
                                    placeholder: Color(hex: 0x9fb2cc), glass: Color(hex: 0xe7eff0), glassMix: 0.58,
                                    bookFrom: Color(hex: 0x3a6f76), bookTo: Color(hex: 0x22454b), bookBand: Color(hex: 0x1c3f45),
                                    glowA: Color(hex: 0x2c5e65, alpha: 0.28), glowB: Color(hex: 0xc9a25c, alpha: 0.24), isDark: false)
    static let maslakhDark = Theme(ink: Color(hex: 0xe6edf1), inkSoft: Color(hex: 0x93a7b6), tint: Color(hex: 0x2c5e65), tintSoft: Color(hex: 0x17313a),
                                   tintText: Color(hex: 0x7fb3bb), gold: Color(hex: 0xe1c172), bg: Color(hex: 0x0e181c), surface: Color(hex: 0x16252b), border: Color(hex: 0x2a4249),
                                   placeholder: Color(hex: 0x62808d), glass: Color(hex: 0x17313a), glassMix: 0.65,
                                   bookFrom: Color(hex: 0x3a6f76), bookTo: Color(hex: 0x22454b), bookBand: Color(hex: 0x1c3f45),
                                   glowA: Color(hex: 0x347078, alpha: 0.95), glowB: Color(hex: 0xe1c172, alpha: 0.20), isDark: true)

    // MARK: المدرج (سماويّ KSU — «بلا كحليّ»)
    static let mudarrajLight = Theme(ink: Color(hex: 0x10303f), inkSoft: Color(hex: 0x34505f), tint: Color(hex: 0x1a8abe), tintSoft: Color(hex: 0xe8f3f9),
                                     tintText: Color(hex: 0x1070a0), gold: Color(hex: 0xc9a25c), bg: .white, surface: .white, border: Color(hex: 0xc6d9e3),
                                     placeholder: Color(hex: 0x8fb0c2), glass: Color(hex: 0xe8f3f9), glassMix: 0.58,
                                     bookFrom: Color(hex: 0x2a9ad0), bookTo: Color(hex: 0x136f9f), bookBand: Color(hex: 0x0f6290),
                                     glowA: Color(hex: 0x1a8abe, alpha: 0.26), glowB: Color(hex: 0x82c3d8, alpha: 0.24), isDark: false)
    static let mudarrajDark = Theme(ink: Color(hex: 0xe6f0f5), inkSoft: Color(hex: 0x93b3c3), tint: Color(hex: 0x1a8abe), tintSoft: Color(hex: 0x0c3448),
                                    tintText: Color(hex: 0x82c3d8), gold: Color(hex: 0x82c3d8), bg: Color(hex: 0x0b1a22), surface: Color(hex: 0x10252f), border: Color(hex: 0x23414f),
                                    placeholder: Color(hex: 0x5f8496), glass: Color(hex: 0x0c3448), glassMix: 0.65,
                                    bookFrom: Color(hex: 0x2a9ad0), bookTo: Color(hex: 0x136f9f), bookBand: Color(hex: 0x0f6290),
                                    glowA: Color(hex: 0x1a6d96, alpha: 0.9), glowB: Color(hex: 0x82c3d8, alpha: 0.18), isDark: true, barHigh: Color(hex: 0x3f6f88))

    // MARK: الخلية (بنفسجيّ مانشستر وأصفره)
    static let hiveLight = Theme(ink: Color(hex: 0x2b1d38), inkSoft: Color(hex: 0x6c5a7c), tint: Color(hex: 0x660099), tintSoft: Color(hex: 0xf3ecf9),
                                 tintText: Color(hex: 0x660099), gold: Color(hex: 0xc99a00), bg: .white, surface: .white, border: Color(hex: 0xe3d8ec),
                                 placeholder: Color(hex: 0xa898b6), glass: Color(hex: 0xf3ecf9), glassMix: 0.58,
                                 bookFrom: Color(hex: 0x6e1ca6), bookTo: Color(hex: 0x3f0566), bookBand: Color(hex: 0xffcc33),
                                 glowA: Color(hex: 0x660099, alpha: 0.22), glowB: Color(hex: 0xffcc33, alpha: 0.24), isDark: false)
    static let hiveDark = Theme(ink: Color(hex: 0xede6f3), inkSoft: Color(hex: 0xa898b6), tint: Color(hex: 0x660099), tintSoft: Color(hex: 0x24172f),
                                tintText: Color(hex: 0xcbb0e6), gold: Color(hex: 0xffcc33), bg: Color(hex: 0x120c17), surface: Color(hex: 0x1b1322), border: Color(hex: 0x33263e),
                                placeholder: Color(hex: 0x8a7a99), glass: Color(hex: 0x2a1838), glassMix: 0.65,
                                bookFrom: Color(hex: 0x6e1ca6), bookTo: Color(hex: 0x3f0566), bookBand: Color(hex: 0xffcc33),
                                glowA: Color(hex: 0x5a1a80, alpha: 0.9), glowB: Color(hex: 0xffcc33, alpha: 0.14), isDark: true, barHigh: Color(hex: 0x624a78))

    /// ألوان أقسام المادة (`TAB_C`)
    static func color(_ tab: CourseTab) -> Color {
        switch tab {
        case .info: Color(hex: 0xa9bfd0)
        case .doc: Color(hex: 0xe7c66f)
        case .abs: Color(hex: 0x2fdcbf)
        case .grade: Color(hex: 0xe57fc4)
        case .src: Color(hex: 0x5cc08a)
        case .maydan: Color(hex: 0x7fb3bb)
        }
    }

    static func color(_ area: PackArea) -> Color {
        switch area {
        case .videos: Color(hex: 0xee6a7b)
        case .references: Color(hex: 0xb5d46a)
        case .summary: Color(hex: 0x5b9cf0)
        case .bank: Color(hex: 0xa98bf5)
        }
    }

    /// ألوان المجلدات الثمانية (`ci`) ولوحة صور المجموعات
    static let folderColors: [Color] = ([0x2f8f80, 0xb85a78, 0x3f7fbf, 0xc08a2e, 0x7a62b8, 0x4f8a3c, 0xc0644a, 0x3a8aa8] as [UInt32]).map { Color(hex: $0) }

    /// مراحل الذاكرة (`--stg-*`)
    func stage(_ s: MemoryStage) -> Color {
        switch s {
        case .new: isDark ? Color(hex: 0x4d5459) : Color(hex: 0xc3cacd)
        case .forgot: isDark ? Color(hex: 0x9c7055) : Color(hex: 0xc98a68)
        case .learning: isDark ? Color(hex: 0xb85d55) : Color(hex: 0xd26a60)
        case .short(let i):
            Color(hex: (isDark ? Self.shortDark : Self.shortLight)[min(3, max(0, i))])
        case .long: isDark ? Color(hex: 0x8a9499) : Color(hex: 0x9aa3a8)
        }
    }

    private static let shortLight: [UInt32] = [0x86b8aa, 0x64a58b, 0x4b8f73, 0x357459]
    private static let shortDark: [UInt32] = [0x81c29d, 0x5fa986, 0x4a9078, 0x3d6f66]

    /// خريطة السنة الذهبية (`--sx-l0…4`)
    func heat(_ level: Int) -> Color {
        let light: [UInt32] = [0xe7edf1, 0xecd9ab, 0xdcbb72, 0xc39c45, 0x96742a]
        let dark: [UInt32] = [0x1d2a2f, 0x4a3c1c, 0x7a6229, 0xab8838, 0xe0b660]
        return Color(hex: (isDark ? dark : light)[min(4, max(0, level))])
    }
}

private struct ThemeKey: EnvironmentKey { static let defaultValue = Theme.maslakhDark }
private struct SpaceKey: EnvironmentKey { static let defaultValue = Space.hub }

extension EnvironmentValues {
    var theme: Theme {
        get { self[ThemeKey.self] }
        set { self[ThemeKey.self] = newValue }
    }
    var space: Space {
        get { self[SpaceKey.self] }
        set { self[SpaceKey.self] = newValue }
    }
}

/// يحقن الجلد حسب المكان ونظام الألوان الحالي
struct ThemeProvider: ViewModifier {
    let space: Space
    @Environment(\.colorScheme) private var scheme
    func body(content: Content) -> some View {
        // الطبقة الحيّة: رقم المراجعة جزءٌ من الجلد — كل تبدّلٍ يعيد الرسم
        let t = Theme.make(space, dark: scheme == .dark).revised(LiveDesign.shared.revision)
        content
            .environment(\.theme, t)
            .environment(\.space, space)
            // الأوراق المنبثقة نوافذُ جديدة لا ترث اتّجاه الجذر دائمًا — فالجلد يحمل اتّجاه اللغة معه
            .environment(\.layoutDirection, L10n.current == .ar ? .rightToLeft : .leftToRight)
            .environment(\.locale, L10n.current.locale)
            .tint(t.isDark ? t.tintText : t.tint)
    }
}

extension View {
    func themed(_ space: Space) -> some View { modifier(ThemeProvider(space: space)) }
}

/// ألوانُ الألواح كما في الموقع: ‎#252f32‎ والملموسُ ‎#323d40‎ في الداكن، و‎#f1f4f5‎ والأبيض في الفاتح
struct PaneInk {
    let dark: Bool
    var pane: Color { dark ? Color(hex: 0x252f32) : Color(hex: 0xf1f4f5) }
    var paneOn: Color { dark ? Color(hex: 0x323d40) : .white }
    var name: Color { dark ? .white : Color(hex: 0x14233f) }
    var count: Color { dark ? Color(hex: 0xbcd3d8) : Color(hex: 0x5d6b82) }
    var tri: Color { dark ? Color(hex: 0xcfe0e3) : Color(hex: 0x5d6b82) }
    var rail: Color { dark ? Color(hex: 0x444c4f) : Color(hex: 0xced9db) }
    var line: Color { dark ? Color.white.opacity(0.14) : Color(hex: 0x14233f).opacity(0.14) }
    var soft: Color { dark ? Color.white.opacity(0.62) : Color(hex: 0x5d6b82) }
    var gold: Color { dark ? Color(hex: 0xe1c172) : Color(hex: 0xa8842e) }
}

extension Theme { var pack: PaneInk { PaneInk(dark: isDark) } }

extension Theme {
    /// لون «طافٍ» لصبغ زجاج أبل: سطح المجتمع بكثافة الكبسولة
    var floatTint: Color { surface.opacity(Live.dbl("capsule.surface", isDark ? 0.62 : 0.7)) }
}

extension Theme {
    /// لونُ المجلد كما في الموقع: المختار، وإلّا فمن معرّفه
    static func folder(_ n: PackNode) -> Color {
        guard case .folder(let f) = n else { return Color(hex: SourcesData.folderColors[0]) }
        return folder(f)
    }
    static func folder(_ f: PackNode.Folder) -> Color { Color(hex: folderHex(f)) }
    static func folderHex(_ f: PackNode.Folder) -> UInt32 {
        let xs = SourcesData.folderColors
        if let c = f.colorIndex { return xs[((c % xs.count) + xs.count) % xs.count] }
        var h: UInt32 = 0
        for u in f.id.utf16 { h = h &* 31 &+ UInt32(u) }
        return xs[Int(h % UInt32(xs.count))]
    }
}
