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
            .init(value: .library, title: L("المكتبة", "Library"), symbol: "book"),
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
            } label: {
                AccountTabLabel()
            }
            Tab(L("المكتبة", "Library"), systemImage: "book", value: Tab_.library) {
                LibraryView(community: community, showAccount: $showAccount)
                    .modifier(ContentTint())
            }
            Tab(L("الركن", "Nook"), systemImage: "bookmark", value: Tab_.nook) {
                NookView(community: community, showAccount: $showAccount)
                    .modifier(ContentTint())
            }
            Tab(L("البستان", "The Garden"), systemImage: "tree", value: Tab_.stats) {
                StatsView(community: community, showAccount: $showAccount)
                    .modifier(ContentTint())
            }
            if community.hasChatsTab {
                Tab(L("المحادثات", "Chats"), systemImage: "bubble.left", value: Tab_.chats) {
                    ChatsView(community: community, showAccount: $showAccount)
                        .modifier(ContentTint())
                }
            }
        }
        .tabViewStyle(.sidebarAdaptable)
        .modifier(NeutralTabs())
        .modifier(MinimizingTabBar())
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
            HStack(spacing: 0) {
                Group { if sidebarOpen { wideSidebar.transition(.opacity) } else { siteRail.transition(.opacity) } }
                    .background {
                        RoundedRectangle(cornerRadius: 24, style: .continuous).fill(theme.surface.opacity(theme.isDark ? 0.75 : 0.9))
                            .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(theme.border, lineWidth: 1))
                            .shadow(color: .black.opacity(theme.isDark ? 0.3 : 0.08), radius: 12, y: 4)
                    }
                    .padding(.leading, 12).padding(.vertical, 12)
                pages
            }
            .animation(.spring(response: 0.4, dampingFraction: 0.86), value: sidebarOpen)
        case .floatingRail:
            pages.overlay(alignment: .leading) { floatingRail.padding(.leading, 14) }
        case .bottomDock, .apple:
            pages.overlay(alignment: .bottom) { bottomDock.padding(.bottom, 14) }
        }
    }

    private func pick(_ v: V) { withAnimation(.smooth(duration: 0.25)) { tab = v } }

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
        .frame(width: 78)
    }

    private func railButton(_ it: RailItem<V>) -> some View {
        let on = tab == it.value
        return Button { pick(it.value) } label: {
            VStack(spacing: 4) {
                glyph(it, size: 20, on: on).frame(height: 28)
                Text(it.title).font(.plex(size: 10.5, weight: on ? .bold : .semibold)).lineLimit(1).minimumScaleFactor(0.8)
            }
            .foregroundStyle(on ? theme.ink : theme.inkSoft)
            // التظليل يشمل الأيقونة واسمها معًا
            .frame(width: 64).padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(on ? theme.ink.opacity(0.12) : .clear))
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
    }

    private func sideRow(_ it: RailItem<V>) -> some View {
        let on = tab == it.value
        return Button { pick(it.value) } label: {
            HStack(spacing: 12) {
                glyph(it, size: 18, on: on).frame(width: 26)
                Text(it.title).font(.plex(size: 15, weight: on ? .bold : .medium))
                Spacer()
            }
            .foregroundStyle(on ? theme.ink : theme.inkSoft)
            .padding(.horizontal, 12).frame(height: 44)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(on ? theme.ink.opacity(0.1) : .clear))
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
    @AppStorage("sidebarOpen") private var open = true
    var body: some View {
        Button { open.toggle() } label: {
            Image(systemName: "sidebar.right").font(.system(size: 17, weight: .semibold)).foregroundStyle(theme.ink)
                .frame(width: 54, height: 54)
                .modifier(FloatingGlassCircle())
        }
        .buttonStyle(.plain)
        .pressable()
        .accessibilityLabel(open ? L("اطوِ القائمة الجانبية", "Collapse sidebar") : L("افتح القائمة الجانبية", "Expand sidebar"))
    }
}
