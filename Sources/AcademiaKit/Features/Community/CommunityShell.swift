import SwiftUI

/// داخل المجتمع خمسةُ أبواب: حسابي · الركن · استكشف · البستان · الرسائل.
/// الجلد كلّه من المجتمع، والرأس نفسه مبدّل المجتمعات والمخرج إلى «أكاديميا».
struct CommunityShell: View {
    @Environment(AppModel.self) private var model
    let community: Community
    @State private var tab: Tab_ = Rehearsal.page.flatMap { Tab_(rawValue: $0) } ?? .library
    @State private var showAccount = false
    @State private var showSettings = false
    @State private var find = FindState()

    enum Tab_: String, Hashable { case account, nook, library, garden, chats }

    @Environment(\.horizontalSizeClass) private var hSize

    var body: some View {
        Group {
            if hSize == .regular {
                // الآيباد كالكمبيوتر: شريطٌ جانبيٌّ ينطوي عمودًا ضيّقًا
                CustomRailShell(community: community, tab: $tab, items: Self.doors(unread: unread, rail: true), settings: { showSettings = true }) { t in page(t) }
            } else {
                BarShell(home: community.brand.now, items: Self.doors(unread: unread), tab: $tab, find: find, prompt: L("ابحث عن مادة", "Find a course")) { t in page(t) }
            }
        }
        .sheet(isPresented: $showAccount) {
            AccountSheet().themed(.community(community))
        }
        .sheet(isPresented: $showSettings) {
            SettingsView().themed(.community(community))
        }
        .task { await model.catalog(community).refresh() }
        .task(id: model.session.uid) { await model.countUnread([community]) }
    }

    private var unread: Int { model.unread[community] ?? 0 }

    /// الأبوابُ واحدة، وترتيبُها ترتيبُ الموقع: في الجوال من اليمين و«استكشف» في الوسط، وفي الآيباد من فوق
    static func doors(unread: Int, rail: Bool = false) -> [BarItem<Tab_>] {
        let me = BarItem(value: Tab_.account, title: L("حسابي", "Me"), icon: "nav-me", isAccount: true)
        let nook = BarItem(value: Tab_.nook, title: L("الركن", "Nook"), icon: "nav-nk")
        let explore = BarItem(value: Tab_.library, title: L("استكشف", "Explore"), icon: "nav-ex", finds: true)
        let garden = BarItem(value: Tab_.garden, title: L("البستان", "Garden"), icon: "nav-bs")
        let chats = BarItem(value: Tab_.chats, title: L("الرسائل", "Messages"), icon: "nav-ms", badge: unread, aside: true)
        return rail ? [me, nook, garden, explore, chats] : [me, nook, explore, garden, chats]
    }

    @ViewBuilder private func page(_ t: Tab_) -> some View {
        switch t {
        case .account: AccountTab(community: community, showAccount: $showAccount).modifier(ContentTint())
        case .nook: NookTab(community: community, showAccount: $showAccount).modifier(ContentTint())
        case .library: LibraryView(community: community, find: find, showAccount: $showAccount).modifier(ContentTint())
        case .garden: GardenTab(home: community.brand.now)
        case .chats: ChatsView(communities: [community], home: community.brand.now, showAccount: $showAccount).modifier(ContentTint())
        }
    }
}

// MARK: - الشريط الجانبيّ للآيباد

/// مقاساتُه (‎.rl‎): ضيّقًا وعريضًا، وبُعدُه عن الحافّة
enum Rail {
    static let narrow: CGFloat = 64, wide: CGFloat = 224, edge: CGFloat = 14
    /// ما تفسحه الصفحةُ له وهو ضيّق — والعريضُ يطفو فوقها بما زاد
    static let page: CGFloat = narrow + edge
    static let grow: CGFloat = wide - narrow
    /// عرضُ البند وهو ضيّق، وهو عمودُ الأيقونات
    static let row: CGFloat = narrow - 16
    static var top: CGFloat { Live.num("mast.top", 18) }
}

/// الصفحات كلّها حيّةٌ في مكانها (فلا تضيع حالها بالتنقّل)، والشريط لوحٌ فوقها: الأبوابُ من فوق، ومن تحت الإعداداتُ والجرسُ واللغة
struct CustomRailShell<V: Hashable, Page: View>: View {
    @Environment(AppModel.self) private var model
    @AppStorage("sidebarOpen") private var sidebarOpen = false
    @Environment(\.theme) private var theme
    /// العدسة السائلة: مواضع البنود، والبند تحت الإصبع، وموضع الإصبع (للمعة) وإزاحته (لتمدّد العدسة)
    @State private var frames: [V: CGRect] = [:]
    @State private var hover: V?
    @State private var touch: CGPoint?
    @State private var stretch: CGFloat = 0
    /// اللوحةُ المفتوحة جنب الشريط
    private enum Card: String { case settings, bell }
    @State private var card: Card? = Rehearsal.part.flatMap { Card(rawValue: $0) }
    @State private var seen: Set<V> = []
    @State private var stands = PageStands<V>()
    /// ارتفاعُ الشريط: في النافذة القصيرة تتقارب بنودُه
    @State private var tall: CGFloat = 800
    let community: Community
    @Binding var tab: V
    let items: [BarItem<V>]
    /// الإعداداتُ كلُّها
    let settings: () -> Void
    @ViewBuilder let page: (V) -> Page

    var body: some View {
        // مفتوحةً: قائمةٌ عريضة · مطويّةً: عمودٌ ضيّقٌ كالموقع — يبدّلها زرٌّ يمين كبسولة البحث
        // لوحٌ مفصولٌ مدوَّر الزوايا بهامشٍ عن الحوافّ (كالموقع)، لا عمودٌ يأخذ الشاشة من أعلاها لأسفلها
        // الشريط لوحٌ فوق الصفحة، والصفحة تفسح له بهامشٍ من جهة البداية — فالنزول يُزيحه إلى خارج الشاشة
        // انزلاقًا (كالكبسولة إلى أعلى)، والهامش يذوب معه، فلا تغطّيه الصفحة
        let w: CGFloat = (sidebarOpen ? Rail.wide : Rail.narrow) + Rail.edge
        // الصفحة تفسح للعمود الضيّق وحده دائمًا — والقائمة العريضة تطفو فوق العناصر، لا تقتطع من مقاس الصفحة
        let pad: CGFloat = Rail.page
        // الصفحة تتمدّد وتنساب إلى مكانها بلا ثقل: يُعاد رصّها مرّةً واحدةً فورًا (لا في كلّ إطار)، ثمّ تُزاح
        // رسوميًّا من موضعها القديم إلى الجديد — فالحركة إزاحةٌ رخيصة، والمساحة تتّسع
        pages
            .padding(.leading, model.railCollapsed ? 0 : pad)
            .offset(x: model.pageShift)
            .overlay {
                PopLayer(card: card, align: .bottomLeading, close: { card = nil }) { c in panel(c).padding(.leading, w + 14) }
            }
            .overlay(alignment: .leading) {
                rail.offset(x: model.railHidden ? -(w + 40) : 0)
                    .animation(.smooth(duration: 0.3), value: model.railHidden)
            }
            .animation(.spring(response: 0.4, dampingFraction: 0.86), value: sidebarOpen)
            .onChange(of: tab, initial: true) { _, t in seen.insert(t); stands.show(t); model.railHidden = false; if Rehearsal.part == nil { card = nil } }
            .onChange(of: model.railHidden) { _, h in
                if h { card = nil }
                var t = Transaction(); t.disablesAnimations = true
                withTransaction(t) { model.railCollapsed = h; model.pageShift = h ? pad : -pad }
                DispatchQueue.main.async { withAnimation(.smooth(duration: 0.3)) { model.pageShift = 0 } }
            }
            .onChange(of: sidebarOpen) { _, _ in model.railHidden = false }
    }

    private var pages: some View {
        ZStack {
            ForEach(items) { it in
                // تُبنى أوّل ما تُفتح
                if tab == it.value || seen.contains(it.value) {
                    page(it.value)
                        .environment(\.page, stands.of(it.value, shown: tab == it.value))
                        .opacity(tab == it.value ? 1 : 0)
                        .allowsHitTesting(tab == it.value)
                        .accessibilityHidden(tab != it.value)
                }
            }
        }
    }

    /// لوحةُ الإعدادات ولوحةُ الجرس: تطلعان جنب زرّيهما
    private func panel(_ c: Card) -> some View {
        let bell = c == .bell
        return PopCard(width: bell ? 392 : 300, corner: 24, anchor: UnitPoint(x: -0.05, y: 0.86)) {
            if bell { BellCard() } else { SettingsCard { card = nil; settings() } }
        }
        .padding(.bottom, bell ? 34 : 84)
    }

    /// شريطٌ واحدٌ يتمدّد ويضيق — لا شريطان يتلاشى أحدهما في الآخر
    private var rail: some View {
        morphSidebar
            .modifier(KeepsAccountAvatar())
            .background(alignment: .topLeading) { lens }
            .coordinateSpace(name: "rail")
            .liquidGlass(RoundedRectangle(cornerRadius: 26, style: .continuous), interactive: false, tint: theme.floatTint) { $0.background { glassPanel } }
            .simultaneousGesture(liquidDrag)
            // أعلاه على خطّ الكبسولة والدائرة بجانبه (نفس هامشها العلويّ)
            .padding(.leading, Rail.edge).padding(.top, Rail.top).padding(.bottom, 12)
    }

    private func pick(_ v: V) { withAnimation(.spring(response: 0.38, dampingFraction: 0.72)) { tab = v } }

    // MARK: الزجاج السائل

    /// لوحٌ زجاجيّ: ضبابٌ يُري ما خلفه، وصبغة السطح، ولمعةٌ تتبع الإصبع، وحافّةٌ مضيئةٌ من أعلاها
    private var glassPanel: some View {
        let shape = RoundedRectangle(cornerRadius: 26, style: .continuous)
        return ZStack {
            shape.fill(.ultraThinMaterial)
            shape.fill(theme.surface.opacity(theme.isDark ? 0.42 : 0.5))
            if let touch {
                RadialGradient(colors: [.white.opacity(theme.isDark ? 0.14 : 0.35), .clear], center: .zero, startRadius: 0, endRadius: 140)
                    .offset(x: touch.x, y: touch.y)
                    .clipShape(shape)
                    .blendMode(.plusLighter)
                    .transition(.opacity)
            }
        }
        .overlay(shape.strokeBorder(LinearGradient(colors: [.white.opacity(theme.isDark ? 0.22 : 0.7), .white.opacity(0.03), .white.opacity(theme.isDark ? 0.08 : 0.25)],
                                                   startPoint: .top, endPoint: .bottom), lineWidth: 1))
        .shadow(color: .black.opacity(theme.isDark ? 0.35 : 0.12), radius: 18, y: 6)
    }

    /// العدسة: قطرةٌ زجاجيّة تنزلق إلى البند تحت الإصبع (أو المختار)، وتتمدّد مع سحبه وتنكمش حين تُترك
    @ViewBuilder private var lens: some View {
        if let r = frames[hover ?? tab] {
            let k = 1 + min(abs(stretch) / 260, 0.12)
            let shape = RoundedRectangle(cornerRadius: 15, style: .continuous)
            // العدسة صبغةٌ زجاجيّة داخل اللوح (لا زجاجٌ فوق زجاج)
            shape.fill(theme.ink.opacity(hover != nil ? 0.16 : 0.11))
                .overlay(shape.strokeBorder(LinearGradient(colors: [.white.opacity(theme.isDark ? 0.22 : 0.7), .white.opacity(0.03)], startPoint: .top, endPoint: .bottom), lineWidth: 1))
                .shadow(color: .black.opacity(hover != nil ? 0.2 : 0.06), radius: hover != nil ? 8 : 3, y: 2)
                // العرض والموضع الأفقيّ من الحالة نفسها لا من القياس (القياس يقفز إلى المقاس النهائيّ فورًا):
                // فالعدسة تتمدّد مع الشريط في نفس الحركة — البنود كلّها على بُعد ٨ من حافّتيه
                .frame(width: row, height: r.height)
                .scaleEffect(x: k, y: hover != nil ? 1.06 : 1, anchor: .center)
                .offset(x: 8 + stretch * 0.08, y: r.minY)
                .animation(.spring(response: 0.4, dampingFraction: 0.86), value: sidebarOpen)
                .animation(.spring(response: 0.32, dampingFraction: 0.66), value: hover)
                .animation(.spring(response: 0.38, dampingFraction: 0.72), value: tab)
                .animation(.interactiveSpring(response: 0.25, dampingFraction: 0.7), value: stretch)
                .allowsHitTesting(false)
        }
    }

    /// السحب داخل اللوح: العدسة تتبع البند تحت الإصبع بلمسةٍ لمسة (ومع كلّ بندٍ نبضةٌ خفيفة)، والإفلات يختاره
    private var liquidDrag: some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .named("rail"))
            .onChanged { v in
                touch = v.location
                stretch = v.translation.width
                let under = frames.first { $0.value.insetBy(dx: -8, dy: -3).contains(v.location) }?.key
                if under != hover { hover = under }
            }
            .onEnded { _ in
                if let h = hover { pick(h) }
                withAnimation(.spring(response: 0.4, dampingFraction: 0.6)) { hover = nil; stretch = 0 }
                withAnimation(.easeOut(duration: 0.35)) { touch = nil }
            }
    }

    private func track(_ v: V) -> some View {
        Color.clear.onGeometryChange(for: CGRect.self) { $0.frame(in: .named("rail")) } action: { frames[v] = $0 }
    }

    // MARK: البنود

    private var row: CGFloat { (sidebarOpen ? Rail.wide : Rail.narrow) - 16 }
    /// سبعةُ بنودٍ وما فوقها وتحتها: ٤٦ لكلٍّ ما وسعها الشريط
    private var rowTall: CGFloat { min(46, max(34, (tall - 204) / 7 - 4)) }

    @ViewBuilder private func face(_ it: BarItem<V>, on: Bool) -> some View {
        if it.isAccount, model.session.isSignedIn, let img = AccountAvatar.shared.image {
            // الحسابُ وجهُ صاحبه، وحولَه طوقٌ إذا فُتح
            Image(uiImage: img).resizable().scaledToFill().frame(width: 26, height: 26).clipShape(Circle())
                .overlay(Circle().inset(by: -2.5).stroke(theme.ink, lineWidth: 1.6).opacity(on ? 1 : 0))
        } else {
            GlyphIcon(on && !it.isAccount ? it.icon + "-on" : it.icon, size: 21)
        }
    }

    /// الشريط المتحوّل: الأيقونات ثابتةٌ في عمودها في الحالين، والعرض ينساب بين الضيّق والعريض،
    /// والأسماء تذوب وتنكشف مع التمدّد — فهو نفس الشريط يتّسع ويضيق
    private var morphSidebar: some View {
        let open = sidebarOpen
        return VStack(alignment: .leading, spacing: 4) {
            RailBrand(title: community.brand.now, open: open)
                .frame(width: row, height: 44, alignment: .leading).clipped()
                .padding(.vertical, 10)
            ForEach(items) { it in
                let lit = tab == it.value || hover == it.value
                line(it.title, lit: lit, bold: tab == it.value, badge: it.badge, act: { pick(it.value) }) {
                    face(it, on: lit)
                        .scaleEffect(hover == it.value ? 1.1 : 1)
                        .animation(.spring(response: 0.3, dampingFraction: 0.6), value: hover == it.value)
                }
                .background(track(it.value))
            }
            Spacer(minLength: 8)
            foot(.settings, L("الإعدادات", "Settings"), "nav-gear")
            foot(.bell, L("الإشعارات", "Notifications"), "nav-bell")
            LanguagePill().frame(width: row).padding(.top, 6).padding(.bottom, 6)
        }
        .padding(8)
        .frame(width: open ? Rail.wide : Rail.narrow, alignment: .leading)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { tall = $0 }
        .sensoryFeedback(.selection, trigger: hover)
    }

    private func foot(_ c: Card, _ title: String, _ icon: String) -> some View {
        let on = card == c
        return line(title, lit: on, bold: on, badge: 0, act: { card = on ? nil : c }) { GlyphIcon(icon, size: 21) }
            .background(RoundedRectangle(cornerRadius: 15, style: .continuous).fill(theme.ink.opacity(on ? 0.11 : 0)))
            .animation(.easeOut(duration: 0.18), value: on)
    }

    private func line<I: View>(_ title: String, lit: Bool, bold: Bool, badge: Int, act: @escaping () -> Void, @ViewBuilder icon: () -> I) -> some View {
        let open = sidebarOpen
        return Button(action: act) {
            HStack(spacing: 10) {
                icon().frame(width: 26, height: 26).modifier(CountBadge(n: open ? 0 : badge, far: true))
                Text(title).font(.display(size: 15, weight: bold ? .bold : .medium)).lineLimit(1).fixedSize()
                    .opacity(open ? 1 : 0)
                Spacer(minLength: 0)
                // عريضًا: العددُ في آخر السطر
                if open, badge > 0 { CountPill(n: badge).padding(.trailing, 14).transition(.opacity) }
            }
            .foregroundStyle(lit ? theme.ink : theme.inkSoft)
            .padding(.leading, 11)
            .frame(width: row, height: rowTall, alignment: .leading)
            .contentShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
            .hoverEffect(.highlight)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityValue(badge > 0 ? L("\(badge) ما قريتها", "\(badge) unread") : "")
        .accessibilityAddTraits(bold ? .isSelected : [])
    }
}

/// لغةُ التطبيق في آخر الشريط: كبسولةٌ قائمةٌ فيها اللغتان، والمختارةُ مضاءة
private struct LanguagePill: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    var body: some View {
        VStack(spacing: 0) {
            cell(.en) { Text(verbatim: "EN").font(.postText(size: 11.5, weight: .bold)) }
            cell(.ar) { Text(verbatim: "ع").font(.postText(size: 17, weight: .bold)).padding(.bottom, 4) }
        }
        .padding(3)
        .background(Capsule().fill(theme.ink.opacity(0.06)))
        .overlay(Capsule().strokeBorder(theme.ink.opacity(0.1), lineWidth: 1))
    }

    private func cell<T: View>(_ l: AppLanguage, @ViewBuilder _ text: () -> T) -> some View {
        let on = model.language == l
        return Button { model.language = l } label: {
            text().foregroundStyle(on ? theme.ink : theme.inkSoft)
                .frame(width: 32, height: 33)
                .background(Capsule().fill(theme.ink.opacity(on ? 0.15 : 0)))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(l.label)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// الآيباد: القائمةُ العريضة تطفو فوق المكتبة ولا تقتطع منها — أمّا الحسابُ والرسائلُ فأوّلُ سطرهما من جهتها (الصورةُ والأسماءُ وزرُّ الرجوع)
/// فيتنحّيان عنها ولا يختفي منهما شيءٌ تحتها
struct ClearsSidebar: ViewModifier {
    /// في ورقةٍ لا قائمةَ تحتها
    var on = true
    @AppStorage("sidebarOpen") private var open = false
    @Environment(\.horizontalSizeClass) private var hSize
    @Environment(\.space) private var space
    func body(content: Content) -> some View {
        content.padding(.leading, on && open && hSize == .regular && space != .hub ? Rail.grow : 0)
            .animation(.spring(response: 0.4, dampingFraction: 0.86), value: open)
    }
}

/// أعلى الأبواب في الآيباد: زرُّ القائمة الجانبيّة حيث هو في المكتبة، وأزرارُ الباب في الطرف
struct PadTop<Trail: View>: View {
    @Environment(\.space) private var space
    @ViewBuilder let trail: () -> Trail
    var body: some View {
        HStack(spacing: 10) {
            if space != .hub { SidebarToggle() }
            Spacer(minLength: 0)
            trail()
        }
        .frame(height: 54)
        .padding(.horizontal, 14).padding(.top, Rail.top).padding(.bottom, 8)
        .clearsWindowControls()
    }
}

/// زرُّ الإعدادات في الآيباد: دائرةٌ زجاجيّةٌ كأختيها
struct GearDisc: View {
    @Environment(\.theme) private var theme
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            GlyphIcon("nav-gear", size: 22).foregroundStyle(theme.ink).frame(width: 54, height: 54).modifier(FloatingGlassCircle()).contentShape(Circle())
        }
        .pressable()
        .accessibilityLabel(L("الإعدادات", "Settings"))
    }
}

/// زرّ فتح القائمة الجانبيّة وطيّها (الآيباد): دائرةٌ زجاجيّة يمين كبسولة البحث
struct SidebarToggle: View {
    @Environment(\.theme) private var theme
    @Environment(AppModel.self) private var model
    @AppStorage("sidebarOpen") private var open = false
    var body: some View {
        Button {
            model.railHidden = false
            withAnimation(.spring(response: 0.4, dampingFraction: 0.86)) { open.toggle() }
        } label: {
            Image(systemName: "sidebar.right").font(.system(size: 17, weight: .semibold)).foregroundStyle(theme.ink)
                .frame(width: 54, height: 54)
                .modifier(FloatingGlassCircle())
                .contentShape(Circle())
        }
        .pressable()
        .accessibilityLabel(open ? L("اطوِ القائمة الجانبية", "Collapse sidebar") : L("افتح القائمة الجانبية", "Expand sidebar"))
    }
}
