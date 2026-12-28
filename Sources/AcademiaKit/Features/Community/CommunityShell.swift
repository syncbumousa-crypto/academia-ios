import SwiftUI

/// داخل المجتمع أربعةُ أبواب: حسابي (وفيه الركن والمساهمات والبستان) · استكشف · الرسائل · الأصدقاء.
/// الجلد كلّه من المجتمع، والرأس نفسه مبدّل المجتمعات والمخرج إلى «أكاديميا».
struct CommunityShell: View {
    @Environment(AppModel.self) private var model
    let community: Community
    @State private var tab: Tab_ = Rehearsal.page.flatMap { Tab_(rawValue: $0) } ?? .library
    @State private var showAccount = false
    @State private var find = FindState()

    enum Tab_: String, Hashable { case account, library, chats, friends }

    @Environment(\.horizontalSizeClass) private var hSize

    var body: some View {
        Group {
            if hSize == .regular {
                // الآيباد: قائمةٌ جانبيّة تنطوي عمودًا ضيّقًا
                CustomRailShell(community: community, tab: $tab, items: barItems) { t in page(t) }
            } else {
                BarShell(items: barItems, tab: $tab, find: find, prompt: L("ابحث عن مادة", "Find a course")) { t in page(t) }
            }
        }
        .sheet(isPresented: $showAccount) {
            AccountSheet().themed(.community(community))
        }
        .task { await model.catalog(community).refresh() }
        .task(id: model.session.uid) { await model.countUnread([community]) }
    }

    /// الأبوابُ واحدةٌ في الجوال (من اليمين) والآيباد (من فوق)
    private var barItems: [BarItem<Tab_>] { Self.doors(unread: model.unread[community] ?? 0) }
    static func doors(unread: Int) -> [BarItem<Tab_>] {
        [.init(value: .account, title: L("حسابي", "Me"), icon: "nav-me", isAccount: true),
         .init(value: .library, title: L("استكشف", "Explore"), icon: "nav-ex", finds: true),
         .init(value: .chats, title: L("الرسائل", "Messages"), icon: "nav-ms", badge: unread),
         .init(value: .friends, title: L("الأصدقاء", "Friends"), icon: "nav-hd")]
    }

    @ViewBuilder private func page(_ t: Tab_) -> some View {
        switch t {
        case .account: AccountTab(community: community, showAccount: $showAccount).modifier(ContentTint())
        case .library: LibraryView(community: community, find: find, showAccount: $showAccount).modifier(ContentTint())
        case .chats: ChatsView(communities: [community], home: community.brand.now, showAccount: $showAccount) { tab = .library }.modifier(ContentTint())
        case .friends: FriendsView(home: community.brand.now).modifier(ContentTint())
        }
    }
}

// MARK: - الشريط الجانبيّ للآيباد

/// الصفحات كلّها حيّةٌ في مكانها (فلا تضيع حالها بالتنقّل)، والشريط لوحٌ فوقها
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
    @Binding var tab: V
    let items: [BarItem<V>]
    @ViewBuilder let page: (V) -> Page

    var body: some View {
        // مفتوحةً: قائمةٌ عريضة · مطويّةً: عمودٌ ضيّقٌ كالموقع — يبدّلها زرٌّ يمين كبسولة البحث
        // لوحٌ مفصولٌ مدوَّر الزوايا بهامشٍ عن الحوافّ (كالموقع)، لا عمودٌ يأخذ الشاشة من أعلاها لأسفلها
        // الشريط لوحٌ فوق الصفحة، والصفحة تفسح له بهامشٍ من جهة البداية — فالنزول يُزيحه إلى خارج الشاشة
        // انزلاقًا (كالكبسولة إلى أعلى)، والهامش يذوب معه، فلا تغطّيه الصفحة
        let w: CGFloat = (sidebarOpen ? 230 : 70) + 12
        // الصفحة تفسح للعمود الضيّق وحده دائمًا — والقائمة العريضة تطفو فوق العناصر، لا تقتطع من مقاس الصفحة
        let pad: CGFloat = 70 + 12
        // الصفحة تتمدّد وتنساب إلى مكانها بلا ثقل: يُعاد رصّها مرّةً واحدةً فورًا (لا في كلّ إطار)، ثمّ تُزاح
        // رسوميًّا من موضعها القديم إلى الجديد — فالحركة إزاحةٌ رخيصة، والمساحة تتّسع
        pages
            .padding(.leading, model.railCollapsed ? 0 : pad)
            .offset(x: model.pageShift)
            .overlay(alignment: .leading) {
                rail.offset(x: model.railHidden ? -(w + 40) : 0)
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
    }

    private var pages: some View {
        ZStack {
            ForEach(items) { it in
                page(it.value)
                    .opacity(tab == it.value ? 1 : 0)
                    .allowsHitTesting(tab == it.value)
                    .accessibilityHidden(tab != it.value)
            }
        }
    }

    /// شريطٌ واحدٌ يتمدّد ويضيق — لا شريطان يتلاشى أحدهما في الآخر
    private var rail: some View {
        morphSidebar
            .modifier(KeepsAccountAvatar())
            .background(alignment: .topLeading) { lens }
            .coordinateSpace(name: "rail")
            .liquidGlass(RoundedRectangle(cornerRadius: 26, style: .continuous), interactive: false, tint: theme.floatTint) { $0.background { glassPanel } }
            .simultaneousGesture(liquidDrag)
            // أعلاه على خطّ الكبسولة والدائرتين بجانبه (نفس هامشها العلويّ)
            .padding(.leading, 12).padding(.top, Live.num("mast.top", 18)).padding(.bottom, 12)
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
                .frame(width: sidebarOpen ? 214 : 54, height: r.height)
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

    private func glyph(_ it: BarItem<V>, size: CGFloat, on: Bool) -> some View {
        face(it, size: size, on: on).modifier(CountBadge(n: on ? 0 : it.badge))
    }

    @ViewBuilder private func face(_ it: BarItem<V>, size: CGFloat, on: Bool) -> some View {
        if it.isAccount {
            // الحسابُ وجهٌ لا أيقونة: صورتُه أو شخصٌ في قرص، وحولَه طوقٌ إذا فُتح
            ZStack {
                if model.session.isSignedIn, let img = AccountAvatar.shared.image {
                    Image(uiImage: img).resizable().scaledToFill().frame(width: 27, height: 27)
                } else {
                    Circle().fill(theme.ink.opacity(on ? 0.3 : 0.2))
                    Image(systemName: "person.fill").font(.system(size: 13)).foregroundStyle(on ? theme.ink : theme.ink.opacity(0.8))
                }
            }
            .frame(width: 27, height: 27).clipShape(Circle())
            .overlay(Circle().inset(by: -2.5).stroke(theme.ink, lineWidth: 1.6).opacity(on ? 1 : 0))
            .frame(width: size + 4, height: size + 4)
        } else {
            GlyphIcon(on ? it.icon + "-on" : it.icon, size: size + 3)
                .frame(width: size + 4, height: size + 4)
        }
    }

    /// الشريط المتحوّل: الأيقونات ثابتةٌ في عمودها (مركزها على ٣٥ في الحالين)، والعرض ينساب بين ٧٠ و٢٣٠،
    /// والأسماء تذوب وتنكشف مع التمدّد — فهو نفس الشريط يتّسع ويضيق
    private var morphSidebar: some View {
        let open = sidebarOpen
        return VStack(alignment: .leading, spacing: 4) {
            SpaceSwitcher(title: community.brand.now, markSize: 26, titleSize: 18, titleShown: open)
                .frame(maxWidth: .infinity, alignment: open ? .leading : .center)
                .padding(.horizontal, open ? 14 : 0).padding(.top, 18).padding(.bottom, 14)
            ForEach(items) { it in morphRow(it, open: open) }
            Spacer()
        }
        .padding(.horizontal, 8)
        .frame(width: open ? 230 : 70, alignment: .leading)
        .sensoryFeedback(.selection, trigger: hover)
    }

    private func morphRow(_ it: BarItem<V>, open: Bool) -> some View {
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
}

/// الآيباد: القائمةُ العريضة تطفو فوق المكتبة ولا تقتطع منها — أمّا الحسابُ والرسائلُ فأوّلُ سطرهما من جهتها (الصورةُ والأسماءُ وزرُّ الرجوع)
/// فيتنحّيان عنها ولا يختفي منهما شيءٌ تحتها
struct ClearsSidebar: ViewModifier {
    /// في ورقةٍ لا قائمةَ تحتها
    var on = true
    @AppStorage("sidebarOpen") private var open = true
    @Environment(\.horizontalSizeClass) private var hSize
    @Environment(\.space) private var space
    func body(content: Content) -> some View {
        content.padding(.leading, on && open && hSize == .regular && space != .hub ? 160 : 0)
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
        .padding(.horizontal, 14).padding(.top, Live.num("mast.top", 18)).padding(.bottom, 8)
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
