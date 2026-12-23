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
            }
            Tab(L("ركني", "My Nook"), systemImage: "bookmark", value: HubTab.nook) {
                GlobalNookView(showAccount: $showAccount)
            }
            Tab(L("الاختبارات", "Exams"), systemImage: "checkmark.rectangle.portrait", value: HubTab.exams) {
                AllExamsView(showAccount: $showAccount)
            }
            Tab(L("البستان", "The Garden"), systemImage: "tree", value: HubTab.stats) {
                StatsView(community: nil, showAccount: $showAccount)
            }
        }
        // نفس توجّه المجتمعات: شريطٌ جانبيّ على الآيباد، وشريطٌ سفليّ على الآيفون
        .tabViewStyle(.sidebarAdaptable)
        .modifier(ProfileCorner(showAccount: $showAccount))
        .sheet(isPresented: $showAccount) {
            AccountSheet().themed(.hub)
        }
    }
}
