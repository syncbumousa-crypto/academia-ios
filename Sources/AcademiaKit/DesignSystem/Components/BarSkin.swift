import SwiftUI

/// ألوانُ الشريط السفليّ: القديمُ (زجاجُ أبل المحايد، والمختارُ أبيضُ على رماديّ) واقتراحاتٌ قريبةٌ منه، تُبدَّل من شريطٍ تحت الكتب.
/// مؤقّتٌ حتّى يختار صاحبُ التطبيق واحدًا: يبقى ثوبُه في ‎FloatingBar‎ ويُحذف هذا الملفّ
enum BarSkin: String, CaseIterable, Identifiable {
    case old, dark, clear, petrol, petrolPick, goldPick, tealPick, now
    static let key = "try.barSkin"
    var id: String { rawValue }

    var title: String {
        switch self {
        case .old: L("١ القديم", "1 The old one")
        case .dark: L("٢ أغمق", "2 Darker")
        case .clear: L("٣ شفاف", "3 Clear")
        case .petrol: L("٤ بترولي", "4 Petrol")
        case .petrolPick: L("٥ المختار بترولي", "5 Petrol pick")
        case .goldPick: L("٦ المختار ذهبي", "6 Gold pick")
        case .tealPick: L("٧ المختار تركوازي", "7 Teal pick")
        case .now: L("٨ الحالي", "8 Today’s")
        }
    }

    func paint(_ t: Theme, _ space: Space) -> BarPaint {
        let d = t.isDark
        // القديم كما قيس من تسجيل الشاشة: الشريط ‎#182125‎ فوق صفحةٍ ‎#0f1619‎، والمختارُ لوحٌ ‎#323d43‎، وحرفُه ‎#2c3b42‎، والأيقوناتُ كلُّها بيضاء.
        // والصبغةُ تُبقيه داكنًا إذا مرّ من ورائه غلافٌ فاتح
        let veil = Color.white.opacity(d ? 0.015 : 0)
        var p = BarPaint(tint: t.surface.opacity(d ? 0.35 : 0.5), high: veil, low: veil, base: t.surface,
                         edge: d ? t.border : Color.white.opacity(0.9), rim: d ? t.border.opacity(0.85) : t.ink.opacity(0.09),
                         plate: t.ink.opacity(d ? 0.14 : 0.08), field: t.ink.opacity(d ? 0.08 : 0.05),
                         lit: d ? Color.white : t.ink, rest: t.ink.opacity(d ? 1 : 0.8), lens: t.ink,
                         well: Color.black.opacity(d ? 0.28 : 0.07))
        switch self {
        case .old: break
        case .dark:
            p.tint = d ? Color.black.opacity(0.6) : t.ink.opacity(0.1)
            if d { p.high = Color.black.opacity(0.35); p.low = p.high }
            p.base = d ? Color(hex: 0x080c0f) : t.glass
            p.plate = t.ink.opacity(d ? 0.17 : 0.12)
        case .clear:
            p.clear = true; p.tint = nil
            p.high = d ? t.surface.opacity(0.5) : Color.white.opacity(0.4); p.low = p.high
            p.edge = Color.white.opacity(d ? 0.2 : 0.9); p.rim = d ? Color.white.opacity(0.13) : t.ink.opacity(0.12)
            p.plate = t.ink.opacity(d ? 0.18 : 0.1)
        case .petrol:
            p.tint = t.glass.opacity(0.85); p.base = t.glass
            p.lit = d ? Color.white : t.tintText
        case .petrolPick:
            // «أكاديميا» بلا لون: لوحُها أبيضُ وكلامُه أسود
            p.plate = t.tint; p.lit = space == .hub ? t.onAccent : Color.white
            p.lens = p.lit; p.mark = t.tintText
        case .goldPick: p.lit = d ? t.gold : t.lit(space)
        case .tealPick: p.lit = t.tintText
        case .now:
            p.clear = true; p.tint = nil
            p.high = d ? t.barHigh.opacity(0.5) : Color.white.opacity(0.55); p.low = d ? t.surface.opacity(0.62) : t.glass.opacity(0.7)
            p.edge = Color.white.opacity(d ? 0.26 : 0.9); p.rim = d ? Color(hex: 0xaad7dc).opacity(0.2) : t.ink.opacity(0.1)
            p.plate = d ? Color.white.opacity(0.15) : t.ink.opacity(0.09); p.field = p.plate
            p.lit = t.lit(space); p.rest = t.ink.opacity(d ? 0.76 : 0.7)
            p.well = d ? Color(hex: 0x091115).opacity(0.5) : Color.black.opacity(0.07)
        }
        return p
    }
}

/// ثوبٌ واحدٌ للشريط
struct BarPaint {
    /// زجاجُ أبل: صبغتُه، وصافٍ تُرى الصفحةُ من ورائه أم لا
    var tint: Color?
    var clear = false
    /// ما فوق الزجاج: أعلاه وأسفلُه
    var high = Color.clear, low = Color.clear
    /// لونُه مصمتًا: طوقُ العدد، وصورتُه الصغيرةُ في الشريط تحت الكتب
    var base: Color
    /// الحرفُ الرفيع حولَه: أعلاه وما بقي منه
    var edge: Color, rim: Color
    /// لوحُ المختار، ولوحُ البحث وهو بعرض الشريط
    var plate: Color, field: Color
    var lit: Color, rest: Color
    /// العدسةُ وجوفُها (و✕)
    var lens: Color, well: Color
    /// أيقونةُ البحث والفلترُ وفيه شيء. ‎nil‎: لونُ المختار
    var mark: Color?
}

private struct BarSkinKey: EnvironmentKey { static let defaultValue: BarSkin? = nil }
extension EnvironmentValues {
    /// ثوبٌ بعينه، لا الذي اختاره صاحبُ الجهاز (لوحُ الفحص)
    var barSkin: BarSkin? {
        get { self[BarSkinKey.self] }
        set { self[BarSkinKey.self] = newValue }
    }
}

/// الشريطُ تحت الكتب: ضغطةٌ على الاسم تُلبس الشريطَ السفليَّ ثوبَه
struct BarSkinStrip: View {
    @Environment(\.theme) private var theme
    @Environment(\.space) private var space
    @AppStorage(BarSkin.key) private var skin = BarSkin.old

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L("ألوان الشريط السفلي", "Bottom bar colours")).font(.postText(size: 12, weight: .semibold)).foregroundStyle(theme.inkSoft)
                .padding(.horizontal, 16)
            ScrollView(.horizontal) {
                HStack(spacing: 8) { ForEach(BarSkin.allCases) { s in chip(s) } }.padding(.horizontal, 16)
            }
            .scrollIndicators(.hidden)
        }
        .padding(.top, 2).padding(.bottom, 12)
        .sensoryFeedback(.selection, trigger: skin)
    }

    private func chip(_ s: BarSkin) -> some View {
        let on = s == skin
        return Button { withAnimation(.smooth(duration: 0.3)) { skin = s } } label: {
            HStack(spacing: 8) {
                thumb(s.paint(theme, space))
                Text(s.title).font(.postText(size: 13, weight: .semibold)).foregroundStyle(theme.ink).lineLimit(1).fixedSize()
            }
            .padding(.leading, 6).padding(.trailing, 13).frame(height: 36)
            .background(Capsule().fill(theme.ink.opacity(on ? 0.16 : 0.05)))
            .overlay(Capsule().strokeBorder(theme.ink.opacity(on ? 0.5 : 0.1), lineWidth: 1))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    /// الشريطُ مصغّرًا: زجاجُه ولوحُ المختار فيه، وبابان
    private func thumb(_ p: BarPaint) -> some View {
        HStack(spacing: 4) {
            Capsule().fill(p.lit).frame(width: 12, height: 5).frame(width: 20, height: 16).background(Capsule().fill(p.plate))
            Circle().fill(p.rest).frame(width: 5, height: 5)
            Circle().fill(p.rest).frame(width: 5, height: 5).padding(.trailing, 5)
        }
        .padding(4).frame(height: 24)
        .background(Capsule().fill(LinearGradient(colors: [p.high, p.low], startPoint: .top, endPoint: .bottom)))
        .background(Capsule().fill(p.clear ? Color.clear : p.base))
        .overlay(Capsule().strokeBorder(theme.ink.opacity(0.14), lineWidth: 1))
    }
}

/// للفحص على جهاز أبل الافتراضيّ (‎maslakh@library.skins‎): الأثوابُ كلُّها فوق صفحةٍ واحدة، فتُقاس من صورةٍ واحدة
struct BarSkinBoard: View {
    @State private var find = FindState()
    @State private var tab = 2
    @FocusState private var typing: Bool

    var body: some View {
        let items = [BarItem(value: 0, title: "حسابي", icon: "nav-me", isAccount: true), BarItem(value: 1, title: "الركن", icon: "nav-nk"),
                     BarItem(value: 2, title: "استكشف", icon: "nav-ex", finds: true), BarItem(value: 3, title: "البستان", icon: "nav-bs"),
                     BarItem(value: 4, title: "الرسائل", icon: "nav-ms", badge: 3)]
        VStack(spacing: 11) {
            ForEach(BarSkin.allCases) { s in
                FloatingBar(items: items, tab: $tab, find: find, prompt: "", typing: $typing).environment(\.barSkin, s)
            }
        }
        .padding(.horizontal, PhoneBar.side)
    }
}
