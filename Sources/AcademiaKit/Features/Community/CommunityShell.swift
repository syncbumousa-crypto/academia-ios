import SwiftUI

/// داخل المجتمع: «المكتبة · الركن · الاختبارات» (+ «المحادثات» في المسلخ وحده) و«إحصائياتي».
/// الجلد كلّه من المجتمع، والرأس نفسه مبدّل المجتمعات والمخرج إلى «أكاديميا».
struct CommunityShell: View {
    @Environment(AppModel.self) private var model
    let community: Community
    @State private var tab: Tab_ = .library
    @State private var showAccount = false

    enum Tab_: Hashable { case library, nook, exams, chats, stats }

    var body: some View {
        TabView(selection: $tab) {
            Tab(L("المكتبة", "Library"), systemImage: "book", value: Tab_.library) {
                LibraryView(community: community, showAccount: $showAccount)
            }
            Tab(L("الركن", "Nook"), systemImage: "bookmark", value: Tab_.nook) {
                NookView(community: community, showAccount: $showAccount)
            }
            Tab(L("الاختبارات", "Exams"), systemImage: "checkmark.rectangle.portrait", value: Tab_.exams) {
                PastExamsView(community: community, showAccount: $showAccount)
            }
            if community.hasChatsTab {
                Tab(L("المحادثات", "Chats"), systemImage: "bubble.left", value: Tab_.chats) {
                    ChatsView(community: community, showAccount: $showAccount)
                }
            }
            Tab(L("إحصائياتي", "My stats"), systemImage: "chart.bar.xaxis", value: Tab_.stats) {
                StatsView(community: community, showAccount: $showAccount)
            }
        }
        .tabViewStyle(.sidebarAdaptable)
        .sheet(isPresented: $showAccount) {
            AccountSheet().themed(.community(community))
        }
        .task { await model.catalog(community).refresh() }
    }
}
