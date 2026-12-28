import SwiftUI

/// «الركن» في حساب أكاديميا: أترامك في كل المجتمعات. تضغط المادة فتنفتح في موقعها (داخل مجتمعها).
/// قراءةٌ فقط — التحرير داخل ركن المجتمع.
struct GlobalNookBoard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    @State private var filter: Community? = nil

    var body: some View {
        let empty = Community.allCases.allSatisfy { (model.nook($0).currentTerm?.codes ?? []).isEmpty && model.nook($0).error == nil }
        VStack(alignment: .leading, spacing: 16) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    Chip(title: L("الكل", "All"), selected: filter == nil) { filter = nil }
                    ForEach(Community.allCases) { c in Chip(title: c.name.now, selected: filter == c) { filter = c } }
                }
                .padding(.horizontal, 16)
            }
            .scrollClipDisabled()
            if empty {
                EmptyHint(symbol: "bookmark", title: L("ما عندك ترم للحين", "No terms yet"),
                          subtitle: L("ادخل مجتمعك وأضف موادك من ركنه، وتطلع لك هنا.", "Enter your community and add your courses in its nook. They'll show here."))
            }
            ForEach(Community.allCases.filter { filter == nil || filter == $0 }) { c in communityBlock(c) }
        }
        .padding(.top, 16)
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
                .scrollClipDisabled()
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
