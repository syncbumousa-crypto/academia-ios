import SwiftUI

/// داخل المجتمع: «المكتبة · الركن · الاختبارات» (+ «المحادثات» في المسلخ وحده) و«البستان».
/// الجلد كلّه من المجتمع، والرأس نفسه مبدّل المجتمعات والمخرج إلى «أكاديميا».
struct CommunityShell: View {
    @Environment(AppModel.self) private var model
    let community: Community
    @State private var tab: Tab_ = .library
    @State private var showAccount = false

    enum Tab_: Hashable { case library, nook, exams, chats, stats, account }

    @Environment(\.horizontalSizeClass) private var hSize
    @AppStorage("railStyle") private var railRaw = RailStyle.apple.rawValue

    var body: some View {
        let style: RailStyle = .wideSidebar      // مقرَّر للآيباد: قائمةٌ جانبيّة تنطوي عمودًا ضيّقًا
        Group {
            if hSize == .regular && style != .apple {
                CustomRailShell(community: community, style: style, tab: $tab, items: railItems) { t in page(t) }
            } else {
                appleTabs
            }
        }
        .sheet(isPresented: $showAccount) {
            AccountSheet().themed(.community(community))
        }
        .task { await model.catalog(community).refresh() }
    }

    private var railItems: [RailItem<Tab_>] {
        var xs: [RailItem<Tab_>] = [
            .init(value: .library, title: L("اكتشف", "Discover"), symbol: "safari"),
            .init(value: .nook, title: L("الركن", "Nook"), symbol: "bookmark"),
            .init(value: .stats, title: L("البستان", "The Garden"), symbol: "tree"),
        ]
        if community.hasChatsTab { xs.append(.init(value: .chats, title: L("المحادثات", "Chats"), symbol: "bubble.left")) }
        xs.append(.init(value: .account, title: L("حسابي", "Account"), symbol: "person.crop.circle", isAccount: true))
        return xs
    }

    @ViewBuilder private func page(_ t: Tab_) -> some View {
        switch t {
        case .library: LibraryView(community: community, showAccount: $showAccount).modifier(ContentTint())
        case .nook: NookView(community: community, showAccount: $showAccount).modifier(ContentTint())
        case .stats: StatsView(community: community, showAccount: $showAccount).modifier(ContentTint())
        case .chats: ChatsView(community: community, showAccount: $showAccount).modifier(ContentTint())
        case .account: AccountSheet().modifier(ContentTint())
        case .exams: EmptyView()
        }
    }

    private var appleTabs: some View {
        TabView(selection: $tab) {
            // الحساب تبويبٌ مع أخواته، أيقونةً مجرّدةً بلا إطار — أوّلها فيقع يمينًا بالعربي
            Tab(value: Tab_.account) {
                AccountSheet()
                    .modifier(ContentTint())
                    .modifier(PageDirection())
            } label: {
                AccountTabLabel()
            }
            Tab(value: Tab_.library) {
                LibraryView(community: community, showAccount: $showAccount)
                    .modifier(ContentTint())
                    .modifier(PageDirection())
            } label: {
                // مصغَّرًا: بوصلةٌ مفرَّغة (لا قرصَ أبيض) — كزرّ «+» رمزٌ فاتح على زجاجٍ داكن.
                // صورةُ ‎UIImage‎ لا يبدّلها النظام إلى ‎safari.fill‎ عند الاختيار
                Label {
                    Text(L("اكتشف", "Discover"))
                } icon: {
                    if model.railHidden, let ui = UIImage(systemName: "safari") {
                        Image(uiImage: ui.withRenderingMode(.alwaysTemplate))
                    } else {
                        Image(systemName: "safari")
                    }
                }
            }
            Tab(L("الركن", "Nook"), systemImage: "bookmark", value: Tab_.nook) {
                NookView(community: community, showAccount: $showAccount)
                    .modifier(ContentTint())
                    .modifier(PageDirection())
            }
            Tab(L("البستان", "The Garden"), systemImage: "tree", value: Tab_.stats) {
                StatsView(community: community, showAccount: $showAccount)
                    .modifier(ContentTint())
                    .modifier(PageDirection())
            }
            if community.hasChatsTab {
                Tab(L("المحادثات", "Chats"), systemImage: "bubble.left", value: Tab_.chats) {
                    ChatsView(community: community, showAccount: $showAccount)
                        .modifier(ContentTint())
                        .modifier(PageDirection())
                }
            }
        }
        .tabViewStyle(.sidebarAdaptable)
        .modifier(NeutralTabs())
        .modifier(MinimizingTabBar())
        // الشريطُ المصغَّر (أيقونةُ القسم وحدها) يقع في جهة البداية: يمينًا بالعربي. وبلا زرّ «+» يُراد يسارًا —
        // فإذا صغُر (والشريطُ الكاملُ غائب، فلا يُرى ترتيبُ الأقسام ينقلب) قُلب اتّجاهُ الشريط وحده، والصفحاتُ
        // داخله باتّجاهها هي (‎PageDirection‎)
        .environment(\.layoutDirection, model.railHidden && !model.fabShown && L10n.current == .ar ? .leftToRight : .rightToLeft.matching())
    }
}

// MARK: - الشريط الجانبيّ للآيباد (تجارب أقرب للموقع)

enum RailStyle: String, CaseIterable, Identifiable {
    case apple, siteRail, wideSidebar, floatingRail, bottomDock
    var id: String { rawValue }
    var title: L10n.Pair {
        switch self {
        case .apple: .init("شريط أبل", "Apple bar")
        case .siteRail: .init("عمود الموقع", "Site rail")
        case .wideSidebar: .init("قائمة جانبية", "Wide sidebar")
        case .floatingRail: .init("عمود طافٍ", "Floating rail")
        case .bottomDock: .init("رصيف سفلي", "Bottom dock")
        }
    }
}

struct RailItem<V: Hashable>: Identifiable {
    var value: V
    var title: String
    var symbol: String
    var isAccount = false
    var id: V { value }
}

/// الهيكل المخصّص: الصفحات كلّها حيّةٌ في مكانها (فلا تضيع حالها بالتنقّل)، والشريط بأحد الأشكال
struct CustomRailShell<V: Hashable, Page: View>: View {
    @Environment(AppModel.self) private var model
    @AppStorage("sidebarOpen") private var sidebarOpen = true
    @Environment(\.theme) private var theme
    /// العدسة السائلة: مواضع البنود، والبند تحت الإصبع، وموضع الإصبع (للمعة) وإزاحته (لتمدّد العدسة)
    @State private var frames: [V: CGRect] = [:]
    @State private var hover: V?
    @State private var touch: CGPoint?
    @State private var stretch: CGFloat = 0
    /// انسحاب الشريط: الصفحة تُرصّ مرّةً بعرضها الجديد، وإزاحتها تنساب من القديم إلى صفر
    let community: Community
    let style: RailStyle
    @Binding var tab: V
    let items: [RailItem<V>]
    @ViewBuilder let page: (V) -> Page

    var body: some View {
        let pages = ZStack {
            ForEach(items) { it in
                page(it.value)
                    .opacity(tab == it.value ? 1 : 0)
                    .allowsHitTesting(tab == it.value)
                    .accessibilityHidden(tab != it.value)
            }
        }
        switch style {
        case .siteRail:
            HStack(spacing: 0) {
                siteRail
                Rectangle().fill(theme.border).frame(width: 1).ignoresSafeArea()
                pages
            }
        case .wideSidebar:
            // مفتوحةً: قائمةٌ عريضة · مطويّةً: عمودٌ ضيّقٌ كالموقع — يبدّلها زرٌّ يمين كبسولة البحث
            // لوحٌ مفصولٌ مدوَّر الزوايا بهامشٍ عن الحوافّ (كالموقع)، لا عمودٌ يأخذ الشاشة من أعلاها لأسفلها
            // الشريط لوحٌ فوق الصفحة، والصفحة تفسح له بهامشٍ من جهة البداية — فالنزول يُزيحه إلى خارج الشاشة
            // انزلاقًا (كالكبسولة إلى أعلى)، والهامش يذوب معه، فلا تغطّيه الصفحة
            let w: CGFloat = (sidebarOpen ? 230 : 70) + 12
            // الصفحة تفسح للعمود الضيّق وحده دائمًا — والقائمة العريضة تطفو فوق العناصر، لا تقتطع من مقاس الصفحة
            let pad: CGFloat = 70 + 12
            // خفّة: الصفحة لا يُعاد ترتيبها مع الانسحاب (كان الهامش المتحرّك يعيد رصّ الصفحة كلّها في كلّ إطار) —
            // هامشها ثابت، والشريط وحده يُزاح بإزاحةٍ رسوميّةٍ رخيصة
            // الصفحة تتمدّد وتنساب إلى مكانها بلا ثقل: يُعاد رصّها مرّةً واحدةً فورًا (لا في كلّ إطار)، ثمّ تُزاح
            // رسوميًّا من موضعها القديم إلى الجديد — فالحركة إزاحةٌ رخيصة، والمساحة تتّسع
            pages
                .padding(.leading, model.railCollapsed ? 0 : pad)
                .offset(x: model.pageShift)
                .overlay(alignment: .leading) {
                    morphSidebar   // شريطٌ واحدٌ يتمدّد ويضيق — لا شريطان يتلاشى أحدهما في الآخر
                        .background(alignment: .topLeading) { lens }
                        .coordinateSpace(name: "rail")
                        .liquidGlass(RoundedRectangle(cornerRadius: 26, style: .continuous), interactive: false, tint: theme.floatTint) { $0.background { glassPanel } }
                        .simultaneousGesture(liquidDrag)
                        // أعلاه على خطّ الكبسولة والدائرتين بجانبه (نفس هامشها العلويّ)
                        .padding(.leading, 12).padding(.top, Live.num("mast.top", 18)).padding(.bottom, 12)
                        .offset(x: model.railHidden ? -(w + 40) : 0)
                        .animation(.smooth(duration: 0.3), value: model.railHidden)
                }
                .animation(.spring(response: 0.4, dampingFraction: 0.86), value: sidebarOpen)
                .onChange(of: tab) { _, _ in model.railHidden = false }
                .onChange(of: model.railHidden) { _, h in
                    var t = Transaction(); t.disablesAnimations = true
                    withTransaction(t) { model.railCollapsed = h; model.pageShift = h ? pad : -pad }
                    DispatchQueue.main.async { withAnimation(.smooth(duration: 0.3)) { model.pageShift = 0 } }
                }
                .onChange(of: sidebarOpen) { _, _ in model.railHidden = false }
        case .floatingRail:
            pages.overlay(alignment: .leading) { floatingRail.padding(.leading, 14) }
        case .bottomDock, .apple:
            pages.overlay(alignment: .bottom) { bottomDock.padding(.bottom, 14) }
        }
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
            let shape = RoundedRectangle(cornerRadius: sidebarOpen ? 13 : 15, style: .continuous)
            // العدسة صبغةٌ زجاجيّة داخل اللوح (لا زجاجٌ فوق زجاج)
            shape.fill(theme.ink.opacity(hover != nil ? 0.16 : 0.11))
                .overlay(shape.strokeBorder(LinearGradient(colors: [.white.opacity(theme.isDark ? 0.22 : 0.7), .white.opacity(0.03)], startPoint: .top, endPoint: .bottom), lineWidth: 1))
                .shadow(color: .black.opacity(hover != nil ? 0.2 : 0.06), radius: hover != nil ? 8 : 3, y: 2)
                // العرض والموضع الأفقيّ من الحالة نفسها لا من القياس (القياس يقفز إلى المقاس النهائيّ فورًا):
                // فالعدسة تتمدّد مع الشريط في نفس الحركة — البنود كلّها على بُعد ٨ من حافّتيه
                .frame(width: style == .wideSidebar ? (sidebarOpen ? 214 : 54) : r.width, height: r.height)
                .scaleEffect(x: k, y: hover != nil ? 1.06 : 1, anchor: .center)
                .offset(x: (style == .wideSidebar ? 8 : r.minX) + stretch * 0.08, y: r.minY)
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

    @ViewBuilder private func glyph(_ it: RailItem<V>, size: CGFloat, on: Bool) -> some View {
        if it.isAccount, model.session.isSignedIn, let img = AccountAvatar.shared.image {
            Image(uiImage: img).resizable().scaledToFill().frame(width: size + 4, height: size + 4).clipShape(Circle())
                .overlay(Circle().strokeBorder(on ? theme.ink : .clear, lineWidth: 1.5))
        } else {
            Image(systemName: on ? it.symbol + ".fill" : it.symbol).font(.system(size: size * 0.8, weight: .semibold))
                .frame(width: size + 4, height: size + 4)
        }
    }

    /// ١ · عمود الموقع: ضيّقٌ على البداية، العلامة فوق، أيقوناتٌ بأسمائها الصغيرة، والحساب في القاع
    private var siteRail: some View {
        VStack(spacing: 6) {
            SpaceSwitcher(title: community.brand.now, markSize: 28, compact: true).padding(.top, 14).padding(.bottom, 10)
            ForEach(items.filter { !$0.isAccount }) { it in railButton(it) }
            Spacer()
            ForEach(items.filter(\.isAccount)) { it in railButton(it) }.padding(.bottom, 12)
        }
        .frame(width: 70)
        .sensoryFeedback(.selection, trigger: hover)
    }

    private func railButton(_ it: RailItem<V>) -> some View {
        let on = tab == it.value
        return Button { pick(it.value) } label: {
            // مطويًّا: الأيقونة وحدها بلا اسم
            glyph(it, size: 20, on: on || hover == it.value)
            .foregroundStyle(on || hover == it.value ? theme.ink : theme.inkSoft)
            .scaleEffect(hover == it.value ? 1.12 : 1)
            .animation(.spring(response: 0.3, dampingFraction: 0.6), value: hover == it.value)
            .frame(width: 54, height: 48)
            .background(track(it.value))
            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .hoverEffect(.highlight)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(it.title)
    }

    /// ٢ · قائمةٌ جانبيّة عريضة: العلامة واسم المجتمع، وصفوفٌ بأيقونةٍ واسم، والحساب في القاع
    private var wideSidebar: some View {
        VStack(alignment: .leading, spacing: 4) {
            // مبدّل المجتمعات: السهم على يمين العلامة، ثمّ الاسم
            SpaceSwitcher(title: community.brand.now, markSize: 26, titleSize: 18)
                .padding(.horizontal, 14).padding(.top, 18).padding(.bottom, 14)
            ForEach(items.filter { !$0.isAccount }) { it in sideRow(it) }
            Spacer()
            ForEach(items.filter(\.isAccount)) { it in sideRow(it) }.padding(.bottom, 12)
        }
        .padding(.horizontal, 10)
        .frame(width: 230)
        .sensoryFeedback(.selection, trigger: hover)
    }

    /// الشريط المتحوّل: الأيقونات ثابتةٌ في عمودها (مركزها على ٣٥ في الحالين)، والعرض ينساب بين ٧٠ و٢٣٠،
    /// والأسماء تذوب وتنكشف مع التمدّد — فهو نفس الشريط يتّسع ويضيق
    private var morphSidebar: some View {
        let open = sidebarOpen
        return VStack(alignment: .leading, spacing: 4) {
            SpaceSwitcher(title: community.brand.now, markSize: 26, titleSize: 18, titleShown: open)
                .frame(maxWidth: .infinity, alignment: open ? .leading : .center)
                .padding(.horizontal, open ? 14 : 0).padding(.top, 18).padding(.bottom, 14)
            ForEach(items.filter { !$0.isAccount }) { it in morphRow(it, open: open) }
            Spacer()
            ForEach(items.filter(\.isAccount)) { it in morphRow(it, open: open) }.padding(.bottom, 12)
        }
        .padding(.horizontal, 8)
        .frame(width: open ? 230 : 70, alignment: .leading)
        .sensoryFeedback(.selection, trigger: hover)
    }

    private func morphRow(_ it: RailItem<V>, open: Bool) -> some View {
        let on = tab == it.value
        let lit = on || hover == it.value
        return Button { pick(it.value) } label: {
            HStack(spacing: 12) {
                glyph(it, size: 19, on: lit).frame(width: 26)
                    .scaleEffect(hover == it.value ? 1.1 : 1)
                    .animation(.spring(response: 0.3, dampingFraction: 0.6), value: hover == it.value)
                Text(it.title).font(.plex(size: 15, weight: on ? .bold : .medium)).lineLimit(1).fixedSize()
                    .opacity(open ? 1 : 0)
                Spacer(minLength: 0)
            }
            .foregroundStyle(lit ? theme.ink : theme.inkSoft)
            .padding(.leading, 14)
            .frame(width: open ? 214 : 54, height: 46, alignment: .leading)
            .clipped()
            .background(track(it.value))
            .contentShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
            .hoverEffect(.highlight)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(it.title)
    }

    private func sideRow(_ it: RailItem<V>) -> some View {
        let on = tab == it.value
        return Button { pick(it.value) } label: {
            HStack(spacing: 12) {
                glyph(it, size: 18, on: on).frame(width: 26)
                Text(it.title).font(.plex(size: 15, weight: on ? .bold : .medium))
                Spacer()
            }
            .foregroundStyle(on || hover == it.value ? theme.ink : theme.inkSoft)
            .padding(.horizontal, 12).frame(height: 44)
            .background(track(it.value))
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .hoverEffect(.highlight)
        }
        .buttonStyle(.plain)
    }

    /// ٣ · عمودٌ زجاجيٌّ طافٍ على حافّة البداية، في وسطها رأسيًّا، أيقوناتٌ وحدها
    private var floatingRail: some View {
        VStack(spacing: 8) {
            ForEach(items) { it in
                let on = tab == it.value
                Button { pick(it.value) } label: {
                    glyph(it, size: 20, on: on)
                        .foregroundStyle(on ? theme.ink : theme.inkSoft)
                        .frame(width: 46, height: 46)
                        .background(Circle().fill(on ? theme.ink.opacity(0.14) : .clear))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(it.title)
            }
        }
        .padding(7)
        .background(Capsule().fill(.ultraThinMaterial))
        .background(Capsule().fill(theme.surface.opacity(0.55)))
        .overlay(Capsule().strokeBorder(.white.opacity(theme.isDark ? 0.14 : 0.5), lineWidth: 1))
        .shadow(color: .black.opacity(0.35), radius: 18, y: 8)
    }

    /// ٤ · رصيفٌ زجاجيٌّ طافٍ أسفل الوسط، أيقوناتٌ بأسمائها
    private var bottomDock: some View {
        HStack(spacing: 6) {
            ForEach(items) { it in
                let on = tab == it.value
                Button { pick(it.value) } label: {
                    VStack(spacing: 3) {
                        glyph(it, size: 19, on: on)
                        Text(it.title).font(.plex(size: 10, weight: on ? .bold : .semibold)).lineLimit(1)
                    }
                    .foregroundStyle(on ? theme.ink : theme.inkSoft)
                    .frame(width: 76, height: 54)
                    .background(Capsule().fill(on ? theme.ink.opacity(0.12) : .clear))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(6)
        .background(Capsule().fill(.ultraThinMaterial))
        .background(Capsule().fill(theme.surface.opacity(0.55)))
        .overlay(Capsule().strokeBorder(.white.opacity(theme.isDark ? 0.14 : 0.5), lineWidth: 1))
        .shadow(color: .black.opacity(0.35), radius: 18, y: 8)
    }
}

/// اختيار شكل الشريط الجانبيّ (يظهر على الآيباد تحت الكتب)
struct RailStylePicker: View {
    @Environment(\.theme) private var theme
    @AppStorage("railStyle") private var raw = RailStyle.apple.rawValue
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L("شكل الشريط الجانبي للآيباد — جرّب", "iPad sidebar style — try one")).font(.plex(.caption, weight: .bold)).foregroundStyle(theme.inkSoft)
                .padding(.horizontal, 20)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(RailStyle.allCases) { k in
                        Chip(title: k.title.now, selected: raw == k.rawValue) { withAnimation(.smooth(duration: 0.3)) { raw = k.rawValue } }
                    }
                }
                .padding(.horizontal, 16)
            }
        }
        .padding(.vertical, 6)
    }
}


/// زرّ فتح القائمة الجانبيّة وطيّها (الآيباد): دائرةٌ زجاجيّة يمين كبسولة البحث
struct SidebarToggle: View {
    @Environment(\.theme) private var theme
    @Environment(AppModel.self) private var model
    @AppStorage("sidebarOpen") private var open = true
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


extension LayoutDirection {
    /// اتّجاه لغة التطبيق
    func matching() -> LayoutDirection { L10n.current == .ar ? .rightToLeft : .leftToRight }
}

/// الصفحة باتّجاه لغة التطبيق أيًّا كان اتّجاهُ الشريط الذي يحملها
struct PageDirection: ViewModifier {
    func body(content: Content) -> some View {
        content.environment(\.layoutDirection, L10n.current == .ar ? .rightToLeft : .leftToRight)
    }
}
