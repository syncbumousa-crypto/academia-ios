import SwiftUI

/// داخل المجتمع: «المكتبة · الركن · الاختبارات» (+ «المحادثات» في المسلخ وحده) و«البستان».
/// الجلد كلّه من المجتمع، والرأس نفسه مبدّل المجتمعات والمخرج إلى «أكاديميا».
struct CommunityShell: View {
    @Environment(AppModel.self) private var model
    let community: Community
    @State private var tab: Tab_ = .library
    @State private var showAccount = false

    enum Tab_: Hashable { case library, nook, exams, chats, stats, account }

    var body: some View {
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
        .sheet(isPresented: $showAccount) {
            AccountSheet().themed(.community(community))
        }
        .task { await model.catalog(community).refresh() }
    }
}
