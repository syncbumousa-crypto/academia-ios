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

/// سطرُ الاسم فوق الصفحة: الشعارُ والاسمُ في الوسط دائمًا، وجنبهما دائرةُ التبديل، وتحته خطٌّ رفيع (‎.tb‎).
/// يغيب مع الشريط بالنزول ويعود معه. وعلى طرفيه أزرارُ الباب المفتوح إن كان له، تدخل بهدوء
struct PhoneTop<Lead: View, Trail: View>: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    @Environment(\.space) private var space
    @Environment(\.pageShown) private var shown
    @Environment(\.topShared) private var shared
    private let title: String
    private let lead: Lead
    private let trail: Trail

    init(_ title: String, @ViewBuilder lead: () -> Lead, @ViewBuilder trail: () -> Trail) {
        self.title = title; self.lead = lead(); self.trail = trail()
    }

    var body: some View {
        let sides = shown && !shared
        ZStack {
            SpaceMenu { brand }
            // الدائرةُ ٣٨ وحافّتُها على ١٠ من الشاشة
            HStack(spacing: 0) { lead; Spacer(minLength: 0); trail }.padding(.horizontal, 7)
                .opacity(sides ? 1 : 0).animation(.easeOut(duration: 0.24), value: sides)
                .clearsWindowControls()
        }
        .frame(maxWidth: .infinity).frame(height: PhoneBar.top)
        .background { ground.ignoresSafeArea(edges: .top) }
        .overlay(alignment: .bottom) { Rectangle().fill(theme.isDark ? Color.white.opacity(0.08) : theme.ink.opacity(0.12)).frame(height: 1) }
        .opacity(shared ? 0 : 1)
        .offset(y: model.barsGone ? -(PhoneBar.top + 90) : 0)
        .animation(PhoneBar.curve, value: model.barsGone)
        .allowsHitTesting(!model.barsGone)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }

    /// ذهبُ الموقع في الجوال (‎--m2-mark‎)
    private var gold: Color { theme.isDark && space == .community(.maslakh) ? Color(hex: 0xdab96f) : theme.mark }

    private var brand: some View {
        HStack(spacing: 6) {
            SiteMark(size: 25)
            Text(title).font(.display(size: 17, weight: .bold)).lineLimit(1).fixedSize().choreo(.name)
        }
        // الشعارُ والاسمُ هما الوسط، والدائرةُ تتعلّق خارجهما
        .overlay(alignment: .leading) {
            ZStack { GlyphIcon("nav-up", size: 15); GlyphIcon("nav-dn", size: 15) }
                .frame(width: 23, height: 23)
                .background(Circle().fill(theme.isDark ? Color.white.opacity(0.09) : theme.ink.opacity(0.06)))
                .alignmentGuide(.leading) { $0[.trailing] + 8 }
        }
        .foregroundStyle(gold)
        .padding(.horizontal, 40).frame(height: 44)
        .contentShape(Rectangle())
    }

    /// أرضُه لونُ الصفحة: مصمتةٌ عند حافّة الشاشة ثمّ ترقّ ويُرى ما تحتها غائمًا
    private var ground: some View {
        ZStack {
            Rectangle().fill(.ultraThinMaterial)
            LinearGradient(stops: [.init(color: theme.bg, location: 0.3), .init(color: theme.bg.opacity(0.9), location: 0.65), .init(color: theme.bg.opacity(0.84), location: 1)],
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
    init(_ title: String) { self.init(title, lead: { EmptyView() }, trail: { EmptyView() }) }
}

/// زرٌّ في طرف سطر الاسم: أيقونةٌ بلا إطار، وإذا انفتحت نافذتُه صار ذهبيًّا في دائرة (‎.tb .on‎)
struct PhoneTopButton: View {
    @Environment(\.theme) private var theme
    @Environment(\.space) private var space
    let icon: String
    let label: String
    /// أيقونتُه ونافذتُه مفتوحة. ‎nil‎: هي نفسُها
    var full: String?
    var on = false
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            GlyphIcon(on ? full ?? icon : icon, size: 23).foregroundStyle(on ? theme.lit(space) : theme.ink)
                .frame(width: 38, height: 38)
                .background(Circle().fill(theme.isDark ? Color.white.opacity(0.14) : theme.ink.opacity(0.08)).opacity(on ? 1 : 0))
                .frame(width: 44, height: PhoneBar.top).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .animation(.easeOut(duration: 0.2), value: on)
        .accessibilityLabel(label)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// الاسمُ فوق الصفحة في الجوال وحدَه: يبدأ المحتوى (ودائرةُ التحديث) من تحته، ويمرّ من ورائه
private struct PhoneTopped: ViewModifier {
    @Environment(\.horizontalSizeClass) private var hSize
    let title: String
    func body(content: Content) -> some View { content.safeAreaInset(edge: .top, spacing: 0) { if hSize == .compact { PhoneTop(title) } } }
}

/// ومعه في أوّل السطر زرٌّ تنزل منه لوحتُه بعرض الشاشة: الترسُ في «حسابي» والجرسُ في «استكشف»
private struct PhoneTopCard<Card: View>: ViewModifier {
    @Environment(\.horizontalSizeClass) private var hSize
    let title: String
    let icon: String
    let label: String
    let shown: Bool
    @Binding var open: Bool
    @ViewBuilder let card: () -> Card
    func body(content: Content) -> some View {
        content
            .overlay(alignment: .top) {
                if hSize == .compact {
                    PopLayer(card: open ? icon : nil, close: { open = false }) { _ in
                        PopCard(corner: 24) { card() }.padding(.horizontal, 8).padding(.top, 2)
                    }
                }
            }
            .safeAreaInset(edge: .top, spacing: 0) {
                if hSize == .compact { PhoneTop(title, lead: { if shown { PhoneTopButton(icon: icon, label: label, on: open) { open.toggle() } } }, trail: { EmptyView() }) }
            }
    }
}

extension View {
    func phoneTop(_ title: String) -> some View { modifier(PhoneTopped(title: title)) }
    func phoneTop<C: View>(_ title: String, icon: String, label: String, shown: Bool = true, open: Binding<Bool>, @ViewBuilder card: @escaping () -> C) -> some View {
        modifier(PhoneTopCard(title: title, icon: icon, label: label, shown: shown, open: open, card: card))
    }
}

// MARK: - النوافذ الصغيرة

/// نافذةُ زجاجٍ تطلع من زرّها وترجع إليه (‎.pz9‎)
struct PopCard<Content: View>: View {
    /// ‎nil‎: عرضُ ما هي فيه
    var width: CGFloat?
    /// زرُّها في أوّل السطر أم في آخره
    var side: HorizontalEdge = .leading
    var corner: CGFloat = 26
    /// من أين تكبر. ‎nil‎: من زرّها فوق
    var anchor: UnitPoint?
    @ViewBuilder let content: () -> Content
    var body: some View {
        content()
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(8)
            .frame(width: width)
            .modifier(BarGlass(shape: RoundedRectangle(cornerRadius: corner, style: .continuous), deep: true))
            .shadow(color: .black.opacity(0.28), radius: 24, y: 14)
            .transition(.scale(scale: 0.25, anchor: anchor ?? UnitPoint(x: side == .leading ? 0.07 : 0.93, y: -0.1)).combined(with: .opacity))
    }
}

/// مكانُ النافذة فوق الصفحة: ‎card‎ أيُّ نافذةٍ مفتوحة (‎nil‎ لا شيء). تُغلق باللمس في أيّ مكانٍ غيرها، وببدء التمرير، وبالانتقال إلى بابٍ آخر
struct PopLayer<Card: Hashable, Content: View>: View {
    @Environment(\.pageShown) private var shown
    let card: Card?
    var align: Alignment = .top
    let close: () -> Void
    @ViewBuilder let content: (Card) -> Content
    var body: some View {
        ZStack(alignment: align) {
            if let card {
                Color.black.opacity(0.001).contentShape(Rectangle()).ignoresSafeArea()
                    .onTapGesture(perform: close)
                    .gesture(DragGesture(minimumDistance: 4).onChanged { _ in close() })
                    .accessibilityHidden(true)
                content(card).id(card)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: align)
        .animation(card != nil ? .timingCurve(0.3, 1.25, 0.5, 1, duration: 0.36) : .easeIn(duration: 0.18), value: card)
        .onChange(of: shown) { _, s in if !s, card != nil { close() } }
    }
}

/// عنوانُ النافذة بخطّ المكان، وعددُه إن كان
struct PopTitle: View {
    @Environment(\.theme) private var theme
    let text: String
    var size: CGFloat = 17
    init(_ text: String, size: CGFloat = 17) { self.text = text; self.size = size }
    var body: some View {
        Text(text).font(.display(size: size, weight: .bold)).foregroundStyle(theme.ink).lineLimit(1)
            .padding(.horizontal, 10).padding(.top, 10).padding(.bottom, 8)
            .accessibilityAddTraits(.isHeader)
    }
}

/// ما يُقال في النافذة وليس فيها شيءٌ بعد (‎.lp-0‎)
struct PopEmpty: View {
    @Environment(\.theme) private var theme
    let icon: String
    let title: String
    let text: String
    var body: some View {
        VStack(spacing: 5) {
            GlyphIcon(icon, size: 34).foregroundStyle(theme.ink.opacity(0.5))
            Text(title).font(.postText(size: 15.5, weight: .bold)).foregroundStyle(theme.ink)
            Text(text).font(.postText(size: 13.5, weight: .medium)).lineSpacing(4).foregroundStyle(theme.ink.opacity(0.7)).multilineTextAlignment(.center)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 12).padding(.top, 12).padding(.bottom, 18)
        .accessibilityElement(children: .combine)
    }
}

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

/// العلامةُ والاسمُ وسهمُهما في كبسولة البحث (أكاديميا في الآيباد): وهو نفسه مبدّل المجتمعات
struct SpaceSwitcher: View {
    @Environment(\.theme) private var theme
    var title: String
    var markSize: CGFloat = 22
    var titleSize: CGFloat = 17

    var body: some View {
        SpaceMenu {
            HStack(spacing: 7) {
                Image(systemName: "chevron.down").font(.system(size: 10, weight: .bold)).foregroundStyle(theme.inkSoft)
                AcademiaMark(size: markSize).foregroundStyle(theme.mark)
                Text(title).font(.display(size: titleSize, weight: .bold)).foregroundStyle(theme.ink).lineLimit(1).fixedSize().choreo(.name)
            }
            .contentShape(Rectangle())
        }
    }
}

/// رأسُ الشريط الجانبيّ: العلامةُ ثابتةٌ في عمود الأيقونات، والاسمُ وسهمُ التبديل يذوبان إذا ضاق — فهو نفسُه يتّسع ويضيق
struct RailBrand: View {
    @Environment(\.theme) private var theme
    let title: String
    let open: Bool

    var body: some View {
        SpaceMenu {
            HStack(spacing: 0) {
                SiteMark(size: 30).foregroundStyle(theme.mark).frame(width: Rail.row)
                HStack(spacing: 7) {
                    Text(title).font(.display(size: 19, weight: .bold)).foregroundStyle(theme.mark).lineLimit(1).fixedSize().choreo(.name)
                    Image(systemName: "chevron.down").font(.system(size: 10, weight: .bold)).foregroundStyle(theme.inkSoft)
                }
                .opacity(open ? 1 : 0)
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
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
