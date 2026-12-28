import SwiftUI

// MARK: - الجوال: الاسمُ فوق

/// الشعارُ بلونيه كما في الموقع: النجمةُ، وذيلُ الثعلب فيها أغمقُ منها
struct SiteMark: View {
    @Environment(\.theme) private var theme
    @Environment(\.space) private var space
    var size: CGFloat = 24
    var body: some View {
        ZStack {
            GlyphIcon("logo", size: size)
            GlyphIcon("logo-tail", size: size)
                .foregroundStyle(theme.isDark && space == .community(.maslakh) ? Color(hex: 0xa87a2c) : Color.black.opacity(0.28))
        }
    }
}

/// سطرُ الاسم فوق الصفحة: الشعارُ والاسمُ في الوسط، وجنبهما دائرةُ التبديل، وتحته خطٌّ رفيع.
/// يغيب مع الشريط بالنزول ويعود معه. وعلى طرفيه أزرارُ الصفحة إن كان لها
struct PhoneTop<Lead: View, Trail: View>: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    @Environment(\.space) private var space
    private let title: String
    /// فوق صورةٍ تملأ الشاشة: أبيضُ بلا أرضٍ ولا خطّ
    private let over: Bool
    private let lead: Lead
    private let trail: Trail

    init(_ title: String, over: Bool = false, @ViewBuilder lead: () -> Lead, @ViewBuilder trail: () -> Trail) {
        self.title = title; self.over = over; self.lead = lead(); self.trail = trail()
    }

    var body: some View {
        ZStack {
            SpaceMenu { brand }
            HStack(spacing: 0) { lead; Spacer(minLength: 0); trail }.padding(.horizontal, 8).clearsWindowControls()
        }
        .frame(maxWidth: .infinity).frame(height: PhoneBar.top)
        .background { if !over { ground.ignoresSafeArea(edges: .top) } }
        .overlay(alignment: .bottom) { if !over { Rectangle().fill(theme.isDark ? Color.white.opacity(0.09) : theme.ink.opacity(0.12)).frame(height: 1) } }
        .offset(y: model.barsGone ? -(PhoneBar.top + 90) : 0)
        .animation(PhoneBar.curve, value: model.barsGone)
        .allowsHitTesting(!model.barsGone)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }

    /// ذهبُ الموقع في الجوال (‎--m2-mark‎)
    private var gold: Color { over ? .white : theme.isDark && space == .community(.maslakh) ? Color(hex: 0xdab96f) : theme.mark }

    private var brand: some View {
        HStack(spacing: 5) {
            SiteMark(size: 24)
            Text(title).font(.display(size: 16.5, weight: .bold)).lineLimit(1).fixedSize().choreo(.name)
        }
        // الشعارُ والاسمُ هما الوسط، والدائرةُ تتعلّق خارجهما
        .overlay(alignment: .leading) {
            ZStack { GlyphIcon("nav-up", size: 14); GlyphIcon("nav-dn", size: 14) }
                .frame(width: 22, height: 22)
                .background(Circle().fill(over ? Color.black.opacity(0.2) : theme.isDark ? Color.white.opacity(0.07) : theme.ink.opacity(0.06)))
                .alignmentGuide(.leading) { $0[.trailing] + 10 }
        }
        .foregroundStyle(gold)
        .shadow(color: .black.opacity(over ? 0.35 : 0), radius: 4, y: 1)
        .padding(.horizontal, 40).frame(height: 44)
        .contentShape(Rectangle())
    }

    /// أرضُه لونُ الصفحة: مصمتةٌ عند حافّة الشاشة ثمّ ترقّ ويُرى ما تحتها غائمًا
    private var ground: some View {
        ZStack {
            Rectangle().fill(.ultraThinMaterial)
            LinearGradient(stops: [.init(color: theme.bg, location: 0.3), .init(color: theme.bg.opacity(0.84), location: 0.65), .init(color: theme.bg.opacity(0.72), location: 1)],
                           startPoint: .top, endPoint: .bottom)
        }
    }
}

extension View {
    /// نافذةُ الآيباد: أزرارُ النظام (الإغلاق والتصغير) في ركنها فوق المحتوى، فيتنحّى الصفُّ عنها
    @ViewBuilder func clearsWindowControls() -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) { containerCornerOffset(.horizontal, sizeToFit: true) } else { self }
        #else
        self
        #endif
    }
}

extension PhoneTop where Lead == EmptyView, Trail == EmptyView {
    init(_ title: String, over: Bool = false) { self.init(title, over: over, lead: { EmptyView() }, trail: { EmptyView() }) }
}

/// زرٌّ في طرف سطر الاسم: أيقونةٌ بلا إطار
struct PhoneTopButton: View {
    @Environment(\.theme) private var theme
    let icon: String
    let label: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            GlyphIcon(icon, size: 23).foregroundStyle(theme.ink).frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

/// الاسمُ فوق الصفحة في الجوال وحدَه: يبدأ المحتوى (ودائرةُ التحديث) من تحته، ويمرّ من ورائه
private struct PhoneTopped: ViewModifier {
    @Environment(\.horizontalSizeClass) private var hSize
    let title: String
    func body(content: Content) -> some View { content.safeAreaInset(edge: .top, spacing: 0) { if hSize == .compact { PhoneTop(title) } } }
}
extension View { func phoneTop(_ title: String) -> some View { modifier(PhoneTopped(title: title)) } }

/// «أنت الآن في»: أكاديميا والمجتمعات — تفتحها علامةُ المكان واسمُه
struct SpaceMenu<Face: View>: View {
    @Environment(AppModel.self) private var model
    @Environment(\.space) private var space
    @ViewBuilder let face: () -> Face

    var body: some View {
        Menu {
            Section(L("أنت الآن في", "You're in")) {
                Button {
                    model.leaveToHub()
                } label: {
                    Label(L("أكاديميا — بلا مجتمع", "Academia — no community"), systemImage: space == .hub ? "checkmark" : "sparkles")
                }
                ForEach(Community.allCases) { c in
                    Button {
                        model.enter(c)
                    } label: {
                        Label(c.name.now, systemImage: space == .community(c) ? "checkmark" : "building.columns")
                    }
                }
            }
        } label: { face() }
        .accessibilityLabel(L("بدّل المجتمع", "Switch community"))
    }
}

/// العلامة واسم المكان، وهو نفسه مبدّل المجتمعات (سهمه على يمين العلامة)
struct SpaceSwitcher: View {
    @Environment(\.theme) private var theme
    var title: String
    var markSize: CGFloat = 26
    var titleSize: CGFloat = 20
    /// العلامة وحدها والسهم على يمينها (العمود الضيّق)
    var compact = false
    /// الاسم ظاهر — يذوب ويتقلّص عرضه حين يضيق الشريط (فالمبدّل نفسه يتحوّل، لا يُستبدل)
    var titleShown = true

    var body: some View {
        SpaceMenu {
            if compact {
                // السهم على يمين العلامة (جهة البداية بالعربي) — لا تحتها
                AcademiaMark(size: markSize).foregroundStyle(theme.mark)
                .contentShape(Rectangle())
            } else {
                HStack(spacing: titleShown ? 7 : 0) {
                    // الشريط الضيّق: العلامة وحدها — السهم يذوب مع الاسم
                    Image(systemName: "chevron.down").font(.system(size: 10, weight: .bold)).foregroundStyle(theme.inkSoft)
                        .opacity(titleShown ? 1 : 0)
                        .frame(width: titleShown ? nil : 0)
                        .clipped()
                    AcademiaMark(size: markSize).foregroundStyle(theme.mark)
                    Text(title).font(.display(size: titleSize, weight: .bold)).foregroundStyle(theme.ink).lineLimit(1).fixedSize()
                        .choreo(.name)
                        .opacity(titleShown ? 1 : 0)
                        .frame(width: titleShown ? nil : 0, alignment: .leading)
                        .clipped()
                }
                .contentShape(Rectangle())
            }
        }
    }
}


/// الشريط الأساسيّ بهويّةٍ محايدة كالموقع: المختار بحبر الصفحة لا بلون المجتمع
struct NeutralTabs: ViewModifier {
    @Environment(\.theme) private var theme
    func body(content: Content) -> some View { content.tint(theme.ink) }
}

/// ومحتوى كلّ تبويبٍ يستعيد لون مجتمعه (الشريط وحده محايد)
struct ContentTint: ViewModifier {
    @Environment(\.theme) private var theme
    func body(content: Content) -> some View { content.tint(theme.isDark ? theme.tintText : theme.tint) }
}
