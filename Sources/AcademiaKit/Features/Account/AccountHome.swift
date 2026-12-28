import SwiftUI

/// أقسامُ الحساب: أيقوناتٌ تحت الاسم، والمختارُ يطلع اسمُه جنبها
enum AccountPart: String, CaseIterable, Identifiable {
    case nook, posts, exams, garden
    var id: String { rawValue }
    var title: String {
        switch self {
        case .nook: L("الركن", "Nook")
        case .posts: L("المساهمات", "Posts")
        case .exams: L("الاختبارات", "Exams")
        case .garden: L("البستان", "Garden")
        }
    }
    var icon: String {
        switch self {
        case .nook: "nav-nk"
        case .posts: "nav-gr"
        case .exams: "nav-past"
        case .garden: "nav-bs"
        }
    }
}

/// ما يُفتح من الحساب فوق صفحته
enum AccountStop: Hashable {
    case settings, edit, who
    case course(Community, String, CourseTab?, lab: Bool)
}

/// بابُ «حسابي»: للعضو صفحتُه، وللزائر الدخول
struct AccountTab: View {
    @Environment(AppModel.self) private var model
    /// ‎nil‎: أكاديميا، وفيها كلُّ المجتمعات
    let community: Community?
    @Binding var showAccount: Bool
    private var home: String { community?.brand.now ?? L("أكاديميا", "Academia") }

    var body: some View {
        if model.session.isSignedIn {
            AccountHome(community: community, home: home, showAccount: $showAccount)
        } else {
            AuthView(home: home)
        }
    }
}

/// «حسابي» للعضو: صورتُه واسمُه وأرقامُه، وتحتها أقسامُه — الركن · المساهمات · البستان (وفي أكاديميا: الاختبارات).
/// والصفُّ يثبت فوق والصفحةُ نازلة، فيُبدَّل من أيّ موضع
struct AccountHome: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    @Environment(\.horizontalSizeClass) private var hSize
    let community: Community?
    let home: String
    @Binding var showAccount: Bool
    @State var part: AccountPart = Rehearsal.part.flatMap { AccountPart(rawValue: $0) } ?? .nook
    @State private var path: [AccountStop] = []
    @State private var term: String?

    private var all: [Community] { community.map { [$0] } ?? Community.allCases }
    private var parts: [AccountPart] { community == nil ? AccountPart.allCases : [.nook, .posts, .garden] }

    var body: some View {
        NavigationStack(path: $path) {
            ZStack {
                ScreenBackground()
                ScrollView {
                    LazyVStack(spacing: 0, pinnedViews: .sectionHeaders) {
                        face
                        SwiftUI.Section { board } header: { tabs }
                    }
                    .padding(.bottom, PhoneBar.tail)
                    .returnsToTop()
                }
                .scrollIndicators(.hidden)
                .refreshable { await pull() }
            }
            .safeAreaInset(edge: .top, spacing: 0) { top }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: AccountStop.self) { stop($0) }
        }
        .modifier(ClearsSidebar())
        .task(id: model.session.uid) { await pull() }
    }

    private func pull() async {
        guard !Rehearsal.member else { return }
        let uid = model.session.uid
        for c in all {
            await model.mine(c).pull(uid)
            await model.nook(c).pull()
            if community == nil { await model.study(c).pullExams(); await model.catalog(c).refresh() }
        }
    }

    // MARK: الرأس

    @ViewBuilder private var top: some View {
        let gear = PhoneTopButton(icon: "nav-gear", label: L("الإعدادات", "Settings")) { path.append(.settings) }
        if hSize == .compact {
            PhoneTop(home, lead: { gear }, trail: { NotificationsButton(plain: true) })
        } else {
            PadTop { GearDisc { path.append(.settings) }; NotificationsButton() }
        }
    }

    private var face: some View {
        let mine = all.map { model.mine($0) }
        let known = mine.contains { $0.items != nil }
        let local = Activity.all().values.reduce(0) { $0 + ($1.count > 1 ? $1[1] : 0) }
        let hours = (mine.reduce(0) { $0 + $1.seconds } + local) / 3600
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 16) {
                AccountFace(size: 82)
                HStack(spacing: 0) {
                    AccountNumber(value: known ? "\(mine.reduce(0) { $0 + $1.out.count })" : "–", label: L("مساهمة", "posts"))
                    AccountNumber(value: "\(hours)", label: L("ساعة", "hours"))
                    AccountNumber(value: "0", label: L("صديق", "friends"))
                }
            }
            .padding(.horizontal, 2).padding(.bottom, 10)
            Text(model.session.user?.name ?? "").font(.postText(size: 16.5, weight: .bold)).foregroundStyle(theme.ink).lineLimit(1)
                .padding(.horizontal, 4)
            Text(place).font(.postText(size: 13, weight: .medium)).foregroundStyle(theme.inkSoft).lineLimit(1)
                .padding(.horizontal, 4).padding(.top, 2).padding(.bottom, 13)
            HStack(spacing: 8) {
                button(L("تعديل الملف", "Edit profile")) { path.append(.edit) }
                button(L("من يشوف وش", "Who sees what")) { path.append(.who) }
            }
        }
        .padding(.horizontal, 16).padding(.top, 14).padding(.bottom, 12)
        .modifier(AccountColumn())
    }

    /// الجامعةُ باسمها القصير، وفي أكاديميا بريدُه
    private var place: String {
        switch community {
        case .maslakh: L("جامعة الملك فهد", "KFUPM")
        case .mudarraj: L("جامعة الملك سعود", "King Saud University")
        case .hive: L("جامعة مانشستر", "The University of Manchester")
        case nil: model.session.user?.email ?? ""
        }
    }

    private func button(_ t: String, _ act: @escaping () -> Void) -> some View {
        Button(action: act) {
            Text(t).font(.postText(size: 14, weight: .bold)).foregroundStyle(theme.ink)
                .frame(maxWidth: .infinity).frame(height: 40)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(theme.ink.opacity(0.07)))
                .contentShape(Rectangle())
        }
        .buttonStyle(PressScale())
    }

    // MARK: الأقسام

    private var tabs: some View {
        let at = parts.firstIndex(of: part) ?? 0
        return HStack(spacing: 0) {
            ForEach(parts) { p in
                let on = p == part
                Button { withAnimation(PhoneBar.curve) { part = p } } label: {
                    HStack(spacing: 7) {
                        GlyphIcon(p.icon, size: 23).foregroundStyle(on ? lit : theme.inkSoft)
                        if on {
                            Text(p.title).font(.postText(size: 14, weight: .bold)).foregroundStyle(theme.ink).lineLimit(1).fixedSize()
                                .transition(.opacity)
                        }
                    }
                    .frame(maxWidth: .infinity).frame(height: 48)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(p.title)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .overlay(alignment: .bottom) { Rectangle().fill(theme.ink.opacity(0.09)).frame(height: 1) }
        .overlay(alignment: .bottomLeading) {
            GeometryReader { g in
                let w: CGFloat = g.size.width / CGFloat(parts.count)
                Rectangle().fill(theme.ink).frame(width: w, height: 2)
                    .padding(.leading, w * CGFloat(at)).padding(.top, max(0, g.size.height - 2))
            }
            .allowsHitTesting(false)
        }
        .modifier(AccountColumn())
        .background(theme.bg)
        .sensoryFeedback(.selection, trigger: part)
    }

    /// المختارُ بلون الشريط
    private var lit: Color { theme.isDark ? theme.accentA : community == .maslakh ? Color(hex: 0x8a6a1e) : theme.tintText }

    @ViewBuilder private var board: some View {
        switch part {
        case .nook:
            if let c = community {
                NookBoard(community: c, selectedTerm: $term) { path.append(.course(c, $0.code, nil, lab: false)) }.modifier(AccountColumn())
            } else { GlobalNookBoard().modifier(AccountColumn()) }
        // صفوفُها صفوفُ القائمة نفسها: شبكةٌ كسولةٌ داخل قائمةٍ كسولة تُخطئ في الطول فتنزاح الصفحةُ عن أوّلها
        case .posts: PostsGrid(communities: all) { c, it in path.append(.course(c, it.course, it.tab, lab: it.isLab)) }
        case .exams: ExamsBoard().modifier(AccountColumn())
        case .garden: GardenBoard(community: community).modifier(AccountColumn())
        }
    }

    @ViewBuilder private func stop(_ s: AccountStop) -> some View {
        switch s {
        case .settings: SettingsPage { path = [] }
        case .edit: ProfilePage()
        case .who: WhoSees()
        case .course(let c, let code, let tab, let lab):
            CourseView(community: c, course: model.catalog(c).course(code) ?? Course(code: code, ar: code), start: tab, lab: lab, showAccount: $showAccount)
                .themed(.community(c))
        }
    }
}

/// عمودُ الحساب: عرضُ الجوال كلُّه، وفي الآيباد عمودٌ في الوسط
private struct AccountColumn: ViewModifier {
    func body(content: Content) -> some View { content.frame(maxWidth: 720).frame(maxWidth: .infinity) }
}

/// صورةُ صاحب الحساب كبيرة
struct AccountFace: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    var size: CGFloat = 82
    var body: some View {
        let u = model.session.user
        ZStack {
            Circle().fill(theme.ink.opacity(0.07))
            if let url = APIClient.assetURL(u?.img), u?.img?.isEmpty == false {
                RemoteImage(url: url) { Color.clear }.frame(width: size, height: size).clipShape(Circle())
            } else {
                GlyphIcon("nav-me", size: size * 0.48).foregroundStyle(theme.inkSoft)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

// MARK: - المساهمات

/// شبكةُ مساهماته بأغلفة موادّها، وما لم يُنشر تحتها باهتًا (‎mobile-mk.js · tile‎)
struct PostsGrid: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    let communities: [Community]
    let open: (Community, MineStore.Item) -> Void

    private struct Tile: Identifiable { let c: Community; let it: MineStore.Item; var id: String { c.rawValue + it.id } }
    private struct Row: Identifiable { let tiles: [Tile]; var id: String { tiles[0].id } }

    var body: some View {
        let stores = communities.map { model.mine($0) }
        let out = stores.flatMap { s in s.out.map { Tile(c: s.community, it: $0) } }
        let kept = stores.flatMap { s in s.kept.map { Tile(c: s.community, it: $0) } }
        if stores.allSatisfy({ $0.items == nil }) {
            if stores.contains(where: \.failed) {
                EmptyHint(symbol: "wifi.exclamationmark", title: L("ما قدرنا نجيب مساهماتك", "Couldn't load your posts"),
                          action: (L("حاول مرة ثانية", "Try again"), { Task { for s in stores { await s.pull(model.session.uid) } } }))
            } else { waiting }
        } else if out.isEmpty && kept.isEmpty {
            EmptyHint(symbol: "book", title: L("ما عندك مساهمات بعد", "No posts yet"),
                      subtitle: L("ملخصاتك وبنوكك وشروحك تطلع هنا أول ما تنشرها", "Your summaries, banks and videos show here once published"))
        } else {
            grid(out, 1)
            if !kept.isEmpty {
                Text(L("غير منشور", "Unpublished")).font(.postText(size: 15.5, weight: .bold)).foregroundStyle(theme.ink)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 18).padding(.top, 20).padding(.bottom, 10)
                    .modifier(AccountColumn())
                grid(kept, 0.6)
            }
        }
    }

    private func grid(_ xs: [Tile], _ opacity: Double) -> some View {
        let rows = stride(from: 0, to: xs.count, by: 3).map { Row(tiles: Array(xs[$0..<min($0 + 3, xs.count)])) }
        return ForEach(rows) { r in
            HStack(spacing: 2) {
                ForEach(r.tiles) { x in Button { open(x.c, x.it) } label: { tile(x) }.buttonStyle(PressScale()) }
                ForEach(r.tiles.count..<3, id: \.self) { _ in Color.clear.aspectRatio(0.8, contentMode: .fit) }
            }
            .opacity(opacity)
            .padding(.bottom, 2)
            .modifier(AccountColumn())
        }
    }

    private func tile(_ x: Tile) -> some View {
        let cat = model.catalog(x.c), code = x.it.course
        let word = code.split(separator: " ")
        let url = (x.it.isLab ? cat.labCoverURL(code) : nil) ?? cat.coverURL(code)
        let name = (cat.course(code)?.displayName ?? code) + (x.it.isLab ? L(" معمل", " Lab") : "")
        return LinearGradient(colors: [theme.bookFrom, theme.bookTo], startPoint: .top, endPoint: .bottom)
            .aspectRatio(0.8, contentMode: .fit)
            .overlay {
                if let url {
                    RemoteImage(url: url) { Color.clear }
                } else {
                    VStack(spacing: 0) {
                        Text(verbatim: String(word.first ?? "")).font(.postText(size: 17, weight: .bold))
                        Text(verbatim: word.dropFirst().joined(separator: " ")).font(.postText(size: 13, weight: .medium))
                    }
                    .foregroundStyle(Color(hex: 0xd5e5e6)).padding(.bottom, 26)
                }
            }
            .overlay(alignment: .bottom) {
                HStack(alignment: .bottom, spacing: 4) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(x.it.title).font(.postText(size: 12.5, weight: .bold)).foregroundStyle(.white)
                        Text(name).font(.postText(size: 10.5, weight: .medium)).foregroundStyle(Color(hex: 0xcfd9dc))
                    }
                    .lineLimit(1)
                    Spacer(minLength: 0)
                    if let n = x.it.likes?.value, n > 0 {
                        HStack(spacing: 3) { Image(systemName: "heart.fill").font(.system(size: 9)); Text(verbatim: "\(n)").font(.postText(size: 11, weight: .semibold)).monospacedDigit() }
                            .foregroundStyle(.white)
                    }
                }
                .padding(.horizontal, 8).padding(.bottom, 7).padding(.top, 34)
                .background(LinearGradient(colors: [Color(hex: 0x060e11, alpha: 0), Color(hex: 0x060e11, alpha: 0.9)], startPoint: .top, endPoint: .init(x: 0.5, y: 0.75)))
            }
            .clipped()
            .contentShape(Rectangle())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(x.it.title)، \(name)")
    }

    private var waiting: some View {
        VStack(spacing: 2) {
            ForEach(0..<2, id: \.self) { _ in
                HStack(spacing: 2) { ForEach(0..<3, id: \.self) { _ in Rectangle().fill(theme.ink.opacity(0.06)).aspectRatio(0.8, contentMode: .fit) } }
            }
        }
        .modifier(AccountColumn())
    }
}
