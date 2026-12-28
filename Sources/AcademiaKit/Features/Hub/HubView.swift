import SwiftUI

/// الأساس «أكاديميا» بالأبواب الأربعة نفسِها: حسابي (وفيه الركن والمساهمات والاختبارات والبستان) · استكشف · الرسائل · الأصدقاء.
struct HubView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.horizontalSizeClass) private var hSize
    @State private var tab: HubTab = Rehearsal.page.flatMap { HubTab(rawValue: $0) } ?? .explore
    @State private var showAccount = false
    @State private var find = FindState()

    enum HubTab: String, Hashable { case account, explore, chats, friends }
    private var home: String { L("أكاديميا", "Academia") }
    private var unread: Int { model.unread.values.reduce(0, +) }

    var body: some View {
        Group {
            if hSize == .compact {
                BarShell(items: barItems, tab: $tab, find: find, prompt: L("ابحث عن مجتمع", "Find a community"), filters: false) { t in page(t) }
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
    private var barItems: [BarItem<HubTab>] { Self.doors(unread: unread) }
    static func doors(unread: Int) -> [BarItem<HubTab>] {
        [.init(value: .account, title: L("حسابي", "Me"), icon: "nav-me", isAccount: true),
         .init(value: .explore, title: L("استكشف", "Explore"), icon: "nav-ex", finds: true),
         .init(value: .chats, title: L("الرسائل", "Messages"), icon: "nav-ms", badge: unread),
         .init(value: .friends, title: L("الأصدقاء", "Friends"), icon: "nav-hd")]
    }

    @ViewBuilder private func page(_ t: HubTab) -> some View {
        switch t {
        case .account: AccountTab(community: nil, showAccount: $showAccount).modifier(ContentTint())
        case .explore: ExploreView(find: find, showAccount: $showAccount).modifier(ContentTint())
        case .chats: ChatsView(communities: Community.allCases, home: home, showAccount: $showAccount) { tab = .explore }.modifier(ContentTint())
        case .friends: FriendsView(home: home).modifier(ContentTint())
        }
    }

    /// الآيباد: شريطُ النظام أعلى الشاشة أو جانبها
    private var appleTabs: some View {
        TabView(selection: $tab) {
            // الحساب تبويبٌ مع أخواته، أيقونةً مجرّدةً بلا إطار — أوّلها فيقع يمينًا بالعربي
            Tab(value: HubTab.account) { page(.account) } label: { AccountTabLabel() }
            Tab(L("استكشف", "Explore"), systemImage: "safari", value: HubTab.explore) { page(.explore) }
            Tab(L("الرسائل", "Messages"), systemImage: "bubble.left", value: HubTab.chats) { page(.chats) }.badge(unread)
            Tab(L("الأصدقاء", "Friends"), systemImage: "person.2", value: HubTab.friends) { page(.friends) }
        }
        .tabViewStyle(.sidebarAdaptable)
        .modifier(NeutralTabs())
    }
}
