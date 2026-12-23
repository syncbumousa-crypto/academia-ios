import SwiftUI

/// «ركني» في الأساس: أترامك في كل المجتمعات. تضغط المادة فتنفتح في موقعها (داخل مجتمعها).
/// قراءةٌ فقط — التحرير داخل ركن المجتمع.
struct GlobalNookView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    @Binding var showAccount: Bool
    @State private var filter: Community? = nil

    var body: some View {
        ZStack {
            ScreenBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    SpaceHeader(title: L("أكاديميا", "Academia"), showAccount: $showAccount)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(L("ركني", "My Nook")).font(.plex(.largeTitle)).foregroundStyle(theme.ink)
                        Text(L("ترماتك في كل المجتمعات. تضغط المادة فتنفتح في موقعها.", "Your terms across communities. Tap a course to open it where it lives."))
                            .font(.plex(.subheadline, weight: .medium)).foregroundStyle(theme.inkSoft)
                    }
                    .padding(.horizontal, 20)

                    if !model.session.isSignedIn {
                        EmptyHint(symbol: "bookmark", title: L("ركنك للأعضاء", "Your nook is for members"),
                                  subtitle: L("سجل دخولك ويطلع لك ركنك من كل المجتمعات.", "Sign in and your nook appears from every community."),
                                  action: (L("تسجيل الدخول", "Sign in"), { showAccount = true }))
                    } else {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                Chip(title: L("الكل", "All"), selected: filter == nil) { filter = nil }
                                ForEach(Community.allCases) { c in Chip(title: c.name.now, selected: filter == c) { filter = c } }
                            }
                            .padding(.horizontal, 16)
                        }
                        ForEach(Community.allCases.filter { filter == nil || filter == $0 }) { c in
                            communityBlock(c)
                        }
                    }
                }
                .padding(.bottom, 30)
            }
            .refreshable { for c in Community.allCases { await model.nook(c).pull() } }
        }
        .task { if model.session.isSignedIn { for c in Community.allCases { await model.nook(c).pull(); await model.catalog(c).refresh() } } }
    }

    @ViewBuilder private func communityBlock(_ c: Community) -> some View {
        let nook = model.nook(c)
        let cat = model.catalog(c)
        if let term = nook.currentTerm, !term.codes.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Circle().fill(LinearGradient(colors: [c.gradientB, c.gradientA], startPoint: .top, endPoint: .bottom)).frame(width: 12, height: 12)
                    Text(c.name.now).font(.plex(.headline)).foregroundStyle(theme.ink)
                    Text("· \(L("الترم الحالي", "Current term")): \(term.name)").font(.plex(.footnote, weight: .medium)).foregroundStyle(theme.inkSoft)
                }
                .padding(.horizontal, 20)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: 14) {
                        ForEach(term.codes, id: \.self) { code in
                            let course = cat.course(code) ?? Course(code: code, ar: code)
                            Button { model.enter(c) } label: {
                                VStack(spacing: 6) {
                                    BookCover(course: course, imageURL: cat.coverURL(code), width: 84, tilt: 0)
                                    Text(course.displayName).font(.plex(.caption, weight: .bold)).foregroundStyle(theme.ink).lineLimit(1)
                                }
                                .frame(width: 90)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 20)
                }
                let past = nook.terms.filter { $0 != term && !$0.codes.isEmpty }
                if !past.isEmpty {
                    Text(L("الترمات السابقة", "Past terms")).font(.plex(.subheadline, weight: .bold)).foregroundStyle(theme.inkSoft).padding(.horizontal, 20)
                    ForEach(past) { t in
                        HStack {
                            Text(t.name).font(.plex(.subheadline, weight: .bold)).foregroundStyle(theme.ink)
                            Text(t.codes.prefix(4).joined(separator: " · ")).font(.plex(.caption)).foregroundStyle(theme.inkSoft).lineLimit(1)
                            Spacer()
                            Text(ArabicPlural.courses(t.codes.count)).font(.plex(.caption, weight: .semibold)).foregroundStyle(theme.inkSoft)
                        }
                        .padding(.horizontal, 16).frame(height: 48)
                        .surfaceCard(14)
                        .padding(.horizontal, 16)
                    }
                }
            }
        } else if let e = nook.error {
            Text(L("تعذر الوصول إلى ", "Couldn't reach ") + c.name.now + " — " + e).font(.plex(.footnote)).foregroundStyle(Theme.danger).padding(.horizontal, 20)
        }
    }
}
