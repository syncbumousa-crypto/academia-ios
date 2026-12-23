import SwiftUI

/// الأساس «أكاديميا»: استكشاف المجتمعات والكتب، وركني عبر المجتمعات، والاختبارات، والإحصاءات.
struct HubView: View {
    @Environment(AppModel.self) private var model
    @State private var tab: HubTab = .explore
    @State private var showAccount = false

    enum HubTab: Hashable { case explore, nook, exams, stats }

    var body: some View {
        TabView(selection: $tab) {
            Tab(L("استكشاف", "Explore"), systemImage: "safari", value: HubTab.explore) {
                ExploreView(showAccount: $showAccount)
                    .modifier(ContentTint())
            }
            Tab(L("ركني", "My Nook"), systemImage: "bookmark", value: HubTab.nook) {
                GlobalNookView(showAccount: $showAccount)
                    .modifier(ContentTint())
            }
            Tab(L("الاختبارات", "Exams"), systemImage: "checkmark.rectangle.portrait", value: HubTab.exams) {
                AllExamsView(showAccount: $showAccount)
                    .modifier(ContentTint())
            }
            Tab(L("البستان", "The Garden"), systemImage: "tree", value: HubTab.stats) {
                StatsView(community: nil, showAccount: $showAccount)
                    .modifier(ContentTint())
            }
        }
        // نفس توجّه المجتمعات: شريطٌ جانبيّ على الآيباد، وشريطٌ سفليّ على الآيفون
        .tabViewStyle(.sidebarAdaptable)
        .modifier(NeutralTabs())
        .modifier(ProfileCorner(showAccount: $showAccount))
        .sheet(isPresented: $showAccount) {
            AccountSheet().themed(.hub)
        }
    }
}
