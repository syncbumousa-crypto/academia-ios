import SwiftUI

/// الأساس «أكاديميا» بالأبواب الخمسة نفسِها، وفيها ما في المجتمعات كلِّها: حسابي · الركن · استكشف · البستان · الرسائل.
struct HubView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.horizontalSizeClass) private var hSize
    @State private var tab: HubTab = Rehearsal.page.flatMap { HubTab(rawValue: $0) } ?? .explore
    @State private var showAccount = false
    @State private var find = FindState()
    @State private var stands = PageStands<HubTab>()

    enum HubTab: String, Hashable { case account, nook, explore, garden, chats }
    private var home: String { L("أكاديميا", "Academia") }
    private var unread: Int { model.unread.values.reduce(0, +) }

    var body: some View {
        Group {
            if hSize == .compact {
                BarShell(home: home, items: Self.doors(unread: unread), tab: $tab, find: find, prompt: L("ابحث عن مجتمع", "Find a community"), filters: false) { t in page(t) }
            } else {
                appleTabs
            }
        }
        .sheet(isPresented: $showAccount) {
            AccountSheet().themed(.hub)
        }
        .task(id: model.session.uid) { await model.countUnread(Community.allCases) }
    }

    /// شريطُ الجوال نفسُه الذي في المجتمعات
    static func doors(unread: Int) -> [BarItem<HubTab>] {
        [.init(value: .account, title: L("حسابي", "Me"), icon: "nav-me", isAccount: true),
         .init(value: .nook, title: L("الركن", "Nook"), icon: "nav-nk"),
         .init(value: .explore, title: L("استكشف", "Explore"), icon: "nav-ex", finds: true),
         .init(value: .garden, title: L("البستان", "Garden"), icon: "nav-bs"),
         .init(value: .chats, title: L("الرسائل", "Messages"), icon: "nav-ms", badge: unread, aside: true)]
    }

    @ViewBuilder private func page(_ t: HubTab) -> some View {
        switch t {
        case .account: AccountTab(community: nil, showAccount: $showAccount).modifier(ContentTint())
        case .nook: NookTab(community: nil, showAccount: $showAccount).modifier(ContentTint())
        case .garden: GardenTab(home: home)
        case .explore: ExploreView(find: find, showAccount: $showAccount).modifier(ContentTint())
        case .chats: ChatsView(communities: Community.allCases, home: home, showAccount: $showAccount).modifier(ContentTint())
        }
    }

    /// الآيباد: شريطُ النظام أعلى الشاشة أو جانبها
    private var appleTabs: some View {
        TabView(selection: $tab) {
            // الحساب تبويبٌ مع أخواته، أيقونةً مجرّدةً بلا إطار — أوّلها فيقع يمينًا بالعربي
            Tab(value: HubTab.account) { page(.account) } label: { AccountTabLabel() }
            Tab(L("الركن", "Nook"), systemImage: "bookmark", value: HubTab.nook) { page(.nook) }
            Tab(L("البستان", "Garden"), systemImage: "tree", value: HubTab.garden) { page(.garden).environment(\.page, stands.of(.garden, shown: tab == .garden)) }
            Tab(L("استكشف", "Explore"), systemImage: "safari", value: HubTab.explore) { page(.explore) }
            Tab(L("الرسائل", "Messages"), systemImage: "bubble.left", value: HubTab.chats) { page(.chats).environment(\.page, stands.of(.chats, shown: tab == .chats)) }.badge(unread)
        }
        .onChange(of: tab) { _, t in stands.show(t) }
        .tabViewStyle(.sidebarAdaptable)
        .modifier(NeutralTabs())
    }
}
