import SwiftUI

/// ما يُفتح من الحساب فوق صفحته
enum AccountStop: Hashable {
    case settings, edit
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

/// «حسابي»: هويتُك ومساهماتُك. في الجوال الصورةُ والأرقامُ وتحتها شبكةُ مساهماتك وما لم يُنشر، وفي الآيباد بستانُك غلافٌ فوق
struct AccountHome: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    @Environment(\.horizontalSizeClass) private var hSize
    @Environment(\.pageShown) private var shown
    let community: Community?
    let home: String
    @Binding var showAccount: Bool
    /// متى سُئل الخادم: يُسأل ثانيةً إذا رجع إلى صفحته بعد نصف دقيقة
    @State private var asked = Date.distantPast
    @State private var path: [AccountStop] = Rehearsal.part == "all" ? [.settings] : Rehearsal.part == "edit" ? [.edit] : []
    /// «غير منشور»
    @State private var kept = Rehearsal.part == "kept"
    /// لوحةُ الترس (الجوال)
    @State private var gear = Rehearsal.part == "settings"
    @State private var faceTall: CGFloat = 280
    @State private var over: CGFloat = 0
    /// الآيباد: كم نزلت الصفحة، وعرضُها وما فوقها من ساعة النظام
    @State private var slide = CoverSlide()
    @State private var sheet = CGSize.zero
    @AppStorage("sidebarOpen") private var wideRail = false

    private var all: [Community] { community.map { [$0] } ?? Community.allCases }
    private var mine: [MineStore] { all.map { model.mine($0) } }

    var body: some View {
        NavigationStack(path: $path) {
            ZStack {
                ScreenBackground()
                if hSize == .compact { phone } else { desk }
            }
            .phoneTop(home, icon: "nav-gear", label: L("الإعدادات", "Settings"), open: $gear) { SettingsCard { gear = false; path.append(.settings) } }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: AccountStop.self) { stop($0) }
        }
        .modifier(ClearsSidebar())
        // الغلافُ يمتدّ تحت الشريط الجانبيّ إلى حافّة النافذة
        .background(alignment: .topLeading) {
            if hSize != .compact, community != nil, path.isEmpty, sheet.width > 0 {
                CoverUnderRail(slide: slide, cover: picture(sheet.height, sheet.width, skip: 0), wide: under).offset(x: -Rail.page).transition(.opacity)
            }
        }
        .task(id: model.session.uid) { await pull() }
        .onChange(of: shown) { _, s in if s, Date.now.timeIntervalSince(asked) > 30 { Task { await pull() } } }
    }

    private func pull() async {
        guard !Rehearsal.member else { return }
        asked = .now
        let uid = model.session.uid
        for c in all {
            await model.mine(c).pull(uid)
            await model.nook(c).pull()
            if community == nil { await model.catalog(c).refresh() }
        }
    }

    @ViewBuilder private func stop(_ s: AccountStop) -> some View {
        switch s {
        case .settings: SettingsPage { path = [] }
        case .edit: ProfilePage()
        case .course(let c, let code, let tab, let lab):
            CourseView(community: c, course: model.catalog(c).course(code) ?? Course(code: code, ar: code), start: tab, lab: lab, showAccount: $showAccount)
                .themed(.community(c))
        }
    }

    private func open(_ x: PostTile) { path.append(.course(x.community, x.item.course, x.item.tab, lab: x.item.isLab)) }

    // MARK: الأرقام

    /// ‎nil‎ ما لم يصل من الخادم
    private var posts: Int? { mine.contains { $0.items != nil } ? mine.reduce(0) { $0 + $1.out.count } : nil }
    private var likes: Int? { mine.contains { $0.items != nil } ? mine.reduce(0) { $0 + $1.likes } : nil }
    /// موادُّ أترامه كلِّها
    private var books: Int { all.reduce(0) { $0 + model.nook($1).terms.reduce(0) { $0 + $1.codes.count } } }
    /// ساعاتُ مذاكرته، ولصاحب سجلّ البستان ساعاتُ سجلّه (‎app.js · meNums‎)
    private var hours: Int {
        let log = GardenLog.of(model.session.uid)
        if log.kept { return log.hours }
        return (mine.reduce(0) { $0 + $1.seconds } + Activity.all().values.reduce(0) { $0 + ($1.count > 1 ? $1[1] : 0) }) / 3600
    }
    private func shown(_ n: Int?) -> String { n.map { $0.formatted(.number.locale(Locale(identifier: "en_US"))) } ?? "–" }

    /// الجامعةُ باسمها القصير، وفي أكاديميا بريدُه
    private var place: String {
        switch community {
        case .maslakh: L("جامعة الملك فهد", "KFUPM")
        case .mudarraj: L("جامعة الملك سعود", "King Saud University")
        case .hive: L("جامعة مانشستر", "The University of Manchester")
        case nil: model.session.user?.email ?? ""
        }
    }

    // MARK: الجوال

    private var phone: some View {
        ScrollView {
            LazyVStack(spacing: 0, pinnedViews: .sectionHeaders) {
                face.onGeometryChange(for: CGFloat.self) { $0.size.height } action: { faceTall = $0 }
                // صفوفُها صفوفُ القائمة نفسها: شبكةٌ كسولةٌ داخل قائمةٍ كسولة تُخطئ في الطول فتنزاح الصفحةُ عن أوّلها
                // وإذا لم يكن شيءٌ غيرَ منشورٍ فلا حاجةَ للسطرين
                let both = mine.contains { $0.items == nil || !$0.kept.isEmpty }
                SwiftUI.Section { PostsGrid(stores: mine, kept: kept && both, open: open) } header: { if both { tabs } }
            }
            .padding(.bottom, PhoneBar.tail)
            .returnsToTop()
        }
        .scrollIndicators(.hidden)
        .refreshable { await pull() }
        .barsFollowScroll()
        // كم مرّ من مكان السطرين تحت الاسم، ولا يزيد على ارتفاعه
        .onScrollGeometryChange(for: CGFloat.self) { [faceTall] g in min(PhoneBar.top, max(0, g.contentOffset.y + g.contentInsets.top - faceTall)) } action: { _, v in over = v }
    }

    private var face: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 14) {
                AccountFace(size: 84, ring: 4)
                HStack(spacing: 0) {
                    AccountNumber(value: shown(posts), label: L("مساهمة", "posts"))
                    AccountNumber(value: shown(likes), label: L("إعجاب", "likes"))
                    AccountNumber(value: shown(books), label: L("في الركن", "in nook"))
                }
            }
            .padding(.bottom, 13)
            Text(model.session.user?.name ?? "").font(.postText(size: 17, weight: .bold)).foregroundStyle(theme.ink).lineLimit(1)
            Text(place).font(.postText(size: 14, weight: .medium)).foregroundStyle(theme.inkSoft).lineLimit(1).padding(.top, 2)
            Button { path.append(.edit) } label: {
                Text(L("تعديل الملف", "Edit profile")).font(.postText(size: 14.5, weight: .bold)).foregroundStyle(theme.ink)
                    .frame(maxWidth: .infinity).frame(height: 40)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(theme.ink.opacity(0.07)))
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressScale())
            .padding(.horizontal, -4).padding(.top, 14)
        }
        .padding(.horizontal, 20).padding(.top, 20).padding(.bottom, 10)
        .modifier(AccountColumn())
    }

    /// «مساهماتي» و«غير منشور» تحتهما خطٌّ ينزلق. ويثبتان تحت الاسم والصفحةُ نازلة، فإذا غاب الاسمُ صعدا مكانَه (‎.m2-gone .m2-it‎)
    private var tabs: some View {
        let n = mine.reduce(0) { $0 + $1.kept.count }
        return HStack(spacing: 0) {
            tab(L("مساهماتي", "My posts"), nil, false)
            tab(L("غير منشور", "Unpublished"), n > 0 ? n : nil, true)
        }
        .overlay(alignment: .bottom) { Rectangle().fill(theme.ink.opacity(0.09)).frame(height: 1) }
        .overlay(alignment: .bottomLeading) {
            GeometryReader { g in
                Rectangle().fill(theme.ink).frame(width: g.size.width / 2, height: 2)
                    .padding(.leading, kept ? g.size.width / 2 : 0).padding(.top, max(0, g.size.height - 2))
            }
            .allowsHitTesting(false)
        }
        .modifier(AccountColumn())
        .background { theme.bg.padding(.top, model.barsGone && over >= PhoneBar.top ? -80 : 0) }
        .offset(y: model.barsGone ? -over : 0)
        .animation(PhoneBar.curve, value: model.barsGone)
        .sensoryFeedback(.selection, trigger: kept)
    }

    private func tab(_ title: String, _ count: Int?, _ mark: Bool) -> some View {
        let on = kept == mark
        return Button { withAnimation(PhoneBar.curve) { kept = mark } } label: {
            HStack(spacing: 7) {
                Text(title).font(.postText(size: 15, weight: .bold))
                if let count { Text(verbatim: "\(count)").font(.postText(size: 14, weight: .semibold)).monospacedDigit().opacity(0.8) }
            }
            .foregroundStyle(on ? theme.ink : theme.inkSoft)
            .frame(maxWidth: .infinity).frame(height: 46)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    // MARK: الآيباد

    /// أوّلُ المحتوى بعد دائرة القائمة الجانبيّة، وفي أكاديميا لا دائرةَ هناك
    private var start: CGFloat { community == nil ? 28 : 82 }
    /// ما تحت الشريط الجانبيّ من النافذة، ضيّقًا أو عريضًا
    private var under: CGFloat { community == nil ? 0 : Rail.page + (wideRail ? Rail.grow : 0) }

    private var desk: some View {
        GeometryReader { g in
            let up = g.safeAreaInsets.top
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    cover(up, g.size.width)
                    VStack(alignment: .leading, spacing: 30) {
                        shelf(L("منشور", "Published"), false)
                        if mine.contains(where: { !$0.kept.isEmpty }) { shelf(L("غير منشور", "Unpublished"), true) }
                    }
                    .padding(.leading, start).padding(.trailing, 24).padding(.top, 24).padding(.bottom, 40)
                }
                .returnsToTop()
            }
            .scrollIndicators(.hidden)
            .refreshable { await pull() }
            .onScrollGeometryChange(for: CGFloat.self) { min($0.contentOffset.y + $0.contentInsets.top, 400) } action: { _, y in slide.y = y }
            .ignoresSafeArea(edges: .top)
            .onChange(of: CGSize(width: g.size.width, height: up), initial: true) { _, v in sheet = v }
        }
        .overlay(alignment: .top) { PadTop { if community == nil { GearDisc { path.append(.settings) }; NotificationsButton() } } }
    }

    /// قطعةٌ من الغلاف: عرضُ النافذة كلُّه وما يبعد أوّلُها عن حافّته
    private func picture(_ up: CGFloat, _ width: CGFloat, skip: CGFloat) -> AccountCover {
        let tall = AccountCover.tall + up, total = width + under
        return AccountCover(trees: GardenLog.of(model.session.uid).latest(AccountCover.room(total, tall)), total: total, skip: skip, height: tall, shade: under + (community == nil ? 60 : 80))
    }

    /// بستانُك غلافًا وقتَ الغروب، وصورتُك واسمُك وأرقامُك على ظلّه. والكلامُ فاتحٌ في الجلدين: أرضُه داكنةٌ دائمًا
    private func cover(_ up: CGFloat, _ width: CGFloat) -> some View {
        picture(up, width, skip: under)
            .overlay(alignment: .top) { TopVeil(height: up + 6) }
            .overlay(alignment: .bottomLeading) {
                HStack(spacing: 20) {
                    AccountFace(size: 108, ring: 3.75, over: true)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(model.session.user?.name ?? "").font(.display(size: 27, weight: .bold)).lineLimit(1)
                        HStack(spacing: 18) {
                            fact(shown(posts), L("مساهمة", "posts"))
                            fact(shown(hours), L("ساعة", "hours"))
                            fact(shown(likes), L("إعجاب", "likes"))
                        }
                        .padding(.top, 4)
                        Button { path.append(.edit) } label: {
                            Text(L("تعديل الملف", "Edit profile")).font(.postText(size: 13, weight: .semibold))
                                .padding(.horizontal, 16).frame(height: 32)
                                .background(Capsule().fill(Color(hex: 0x112127).opacity(0.82)))
                                .overlay(Capsule().strokeBorder(.white.opacity(0.16), lineWidth: 1))
                                .contentShape(Capsule())
                        }
                        .buttonStyle(PressScale())
                        .padding(.top, 9)
                    }
                    .foregroundStyle(Color(hex: 0xf3f8f9))
                    .shadow(color: .black.opacity(0.55), radius: 5, y: 1)
                }
                .padding(.leading, start + 5).padding(.bottom, 58)
            }
    }

    private func fact(_ v: String, _ t: String) -> some View {
        HStack(spacing: 5) {
            Text(verbatim: v).font(.postText(size: 14.5, weight: .bold)).monospacedDigit()
            Text(t).font(.postText(size: 14.5, weight: .medium))
        }
        .lineLimit(1).fixedSize()
        .accessibilityElement(children: .combine)
    }

    private func shelf(_ title: String, _ hidden: Bool) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Text(title).font(.postText(size: 15.5, weight: .bold)).foregroundStyle(theme.ink)
                Text(verbatim: hidden ? "\(mine.reduce(0) { $0 + $1.kept.count })" : shown(posts)).font(.postText(size: 15.5, weight: .semibold)).monospacedDigit().foregroundStyle(theme.inkSoft)
            }
            PostsShelf(stores: mine, kept: hidden, open: open)
        }
    }
}

/// عمودُ الحساب: عرضُ الجوال كلُّه، وفي النافذة العريضة عمودٌ في الوسط
struct AccountColumn: ViewModifier {
    func body(content: Content) -> some View { content.frame(maxWidth: 720).frame(maxWidth: .infinity) }
}

/// رقمٌ وتحته اسمُه (‎.st‎)
struct AccountNumber: View {
    @Environment(\.theme) private var theme
    let value: String
    let label: String
    var body: some View {
        VStack(spacing: 2) {
            Text(verbatim: value).font(.postText(size: 20, weight: .bold)).monospacedDigit().foregroundStyle(theme.ink).lineLimit(1)
            Text(label).font(.postText(size: 14, weight: .medium)).foregroundStyle(theme.inkSoft).lineLimit(1).minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

/// صورةُ صاحب الحساب كبيرةً، وحولَها طوقٌ رفيعٌ من ذهب
struct AccountFace: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    var size: CGFloat = 84
    /// كم يبعد الطوقُ عنها
    var ring: CGFloat = 4
    /// فوق الغلاف: بينها وبين الطوق داكن
    var over = false
    var body: some View {
        let u = model.session.user
        ZStack {
            if over { Circle().inset(by: -3).fill(Color(hex: 0x0e181c).opacity(0.8)) }
            Circle().fill(over ? Color(hex: 0x24404a) : theme.isDark ? theme.surface : theme.glass)
            if let url = APIClient.assetURL(u?.img), u?.img?.isEmpty == false {
                RemoteImage(url: url) { Color.clear }.frame(width: size, height: size).clipShape(Circle())
            } else {
                GlyphIcon("nav-me", size: size * 0.52).foregroundStyle(over ? Color(hex: 0xf3f8f9).opacity(0.7) : theme.inkSoft)
            }
        }
        .frame(width: size, height: size)
        .overlay(Circle().inset(by: -ring).stroke(over ? Color(hex: 0xe1c172) : theme.gold, lineWidth: 1.5))
        .accessibilityHidden(true)
    }
}

// MARK: - المساهمات

/// مساهمةٌ في الشبكة: مجتمعُها وسطرُها
struct PostTile: Identifiable {
    let community: Community
    let item: MineStore.Item
    var id: String { community.rawValue + item.id }

    @MainActor static func of(_ stores: [MineStore], kept: Bool) -> [PostTile] {
        stores.flatMap { s in (kept ? s.kept : s.out).map { PostTile(community: s.community, item: $0) } }
    }
    @MainActor func name(_ model: AppModel) -> String {
        (model.catalog(community).course(item.course)?.displayName ?? item.course) + (item.isLab ? L(" معمل", " Lab") : "")
    }
}

/// غلافُ مادة المساهمة، وإلّا فرمزُها على لون الكتب
private struct PostCover: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    let tile: PostTile
    let aspect: CGFloat
    var lift: CGFloat = 0
    var body: some View {
        let cat = model.catalog(tile.community), code = tile.item.course
        let word = code.split(separator: " ")
        let url = (tile.item.isLab ? cat.labCoverURL(code) : nil) ?? cat.coverURL(code)
        LinearGradient(colors: [theme.bookFrom, theme.bookTo], startPoint: .top, endPoint: .bottom)
            .aspectRatio(aspect, contentMode: .fit)
            .overlay {
                if let url {
                    RemoteImage(url: url) { Color.clear }
                } else {
                    VStack(spacing: 1) {
                        Text(verbatim: String(word.first ?? "")).font(.postText(size: 18, weight: .bold))
                        Text(verbatim: word.dropFirst().joined(separator: " ")).font(.postText(size: 14, weight: .semibold))
                    }
                    .foregroundStyle(Color(hex: 0xe6f0f1)).padding(.bottom, lift)
                }
            }
            .clipped()
    }
}

/// ما يُقال بدل الشبكة إذا خلت أو لم تصل
private struct PostsHint: View {
    @Environment(AppModel.self) private var model
    let stores: [MineStore]
    let kept: Bool
    var body: some View {
        if stores.contains(where: \.failed) && stores.allSatisfy({ $0.items == nil }) {
            EmptyHint(symbol: "wifi.exclamationmark", title: L("ما قدرنا نجيب مساهماتك", "Couldn't load your posts"),
                      action: (L("حاول مرة ثانية", "Try again"), { Task { for s in stores { await s.pull(model.session.uid) } } }))
        } else if kept {
            EmptyHint(symbol: "lock", title: L("ما عندك شي غير منشور", "Nothing unpublished"),
                      subtitle: L("المساهمة الخاصة أو غير المدرجة تطلع هنا، وما يشوفها غيرك في مادتها.", "Private or unlisted posts show here, and nobody else sees them in the course."))
        } else {
            EmptyHint(symbol: "book", title: L("ما عندك مساهمات بعد", "No posts yet"),
                      subtitle: L("ملخصاتك وبنوكك وشروحك تطلع هنا أول ما تنشرها", "Your summaries, banks and videos show here once published"))
        }
    }
}

/// الجوال: أغلفةٌ متلاصقةٌ ثلاثةً في الصفّ، وعلى كلٍّ قسمُه ومادّتُه (‎mobile-mk.js · tile‎)
struct PostsGrid: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    let stores: [MineStore]
    let kept: Bool
    let open: (PostTile) -> Void

    private struct Row: Identifiable { let tiles: [PostTile]; var id: String { tiles[0].id } }
    private let aspect: CGFloat = 0.79

    var body: some View {
        let xs = PostTile.of(stores, kept: kept)
        if xs.isEmpty {
            if stores.allSatisfy({ $0.items == nil }) && !stores.contains(where: \.failed) { waiting } else { PostsHint(stores: stores, kept: kept) }
        } else {
            let rows = stride(from: 0, to: xs.count, by: 3).map { Row(tiles: Array(xs[$0..<min($0 + 3, xs.count)])) }
            ForEach(rows) { r in
                HStack(spacing: 2) {
                    ForEach(r.tiles) { x in Button { open(x) } label: { tile(x) }.buttonStyle(PressScale()) }
                    ForEach(r.tiles.count..<3, id: \.self) { _ in Color.clear.aspectRatio(aspect, contentMode: .fit) }
                }
                .padding(.bottom, 2)
                .modifier(AccountColumn())
            }
        }
    }

    private func tile(_ x: PostTile) -> some View {
        let name = x.name(model)
        return PostCover(tile: x, aspect: aspect, lift: 26)
            .opacity(kept ? 0.55 : 1)
            .overlay(alignment: .bottom) {
                HStack(alignment: .bottom, spacing: 4) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(x.item.title).font(.postText(size: 13, weight: .bold)).foregroundStyle(.white)
                        Text(name).font(.postText(size: 11, weight: .medium)).foregroundStyle(Color(hex: 0xcfd9dc))
                    }
                    .lineLimit(1).minimumScaleFactor(0.85)
                    Spacer(minLength: 0)
                    if kept {
                        GlyphIcon("nav-lock", size: 13).foregroundStyle(.white.opacity(0.85))
                    } else if let n = x.item.likes?.value, n > 0 {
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
            .accessibilityLabel("\(x.item.title)، \(name)")
    }

    private var waiting: some View {
        VStack(spacing: 2) {
            ForEach(0..<2, id: \.self) { _ in
                HStack(spacing: 2) { ForEach(0..<3, id: \.self) { _ in Rectangle().fill(theme.ink.opacity(0.06)).aspectRatio(aspect, contentMode: .fit) } }
            }
        }
        .modifier(AccountColumn())
    }
}

/// الآيباد: أغلفةٌ مدوّرةُ الزوايا، في ركن كلٍّ أيقونةُ قسمه، وتحته اسمُ مادّته
struct PostsShelf: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    let stores: [MineStore]
    let kept: Bool
    let open: (PostTile) -> Void

    var body: some View {
        let xs = PostTile.of(stores, kept: kept)
        if xs.isEmpty {
            if stores.allSatisfy({ $0.items == nil }) && !stores.contains(where: \.failed) { grid { waiting } } else { PostsHint(stores: stores, kept: kept) }
        } else {
            grid { ForEach(xs) { x in Button { open(x) } label: { tile(x) }.buttonStyle(PressScale()) } }
        }
    }

    private func grid<C: View>(@ViewBuilder _ content: () -> C) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: 16, alignment: .top)], alignment: .leading, spacing: 18, content: content)
    }

    private func tile(_ x: PostTile) -> some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        let name = x.name(model)
        return VStack(alignment: .leading, spacing: 7) {
            PostCover(tile: x, aspect: 0.75)
                .clipShape(shape)
                .overlay(alignment: .bottomTrailing) {
                    section(x.item).frame(width: 27, height: 27)
                        .background(Circle().fill(Color(hex: 0x0e181c).opacity(0.82)))
                        .overlay(Circle().strokeBorder(.white.opacity(0.16), lineWidth: 1))
                        .padding(7)
                }
                .compositingGroup()
                .opacity(kept ? 0.62 : 1)
                .shadow(color: .black.opacity(kept ? 0 : 0.3), radius: 7, y: 6)
            Text(name).font(.postText(size: 13.5, weight: .semibold)).foregroundStyle(theme.ink).lineLimit(1)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(x.item.title)، \(name)")
    }

    /// أيقونةُ القسم: الميدانُ مربّعاتُه الأربعة، والمصادرُ مجلّدٌ ذهبيّ، والشروحُ ورديّة، والباقي أبيض
    @ViewBuilder private func section(_ it: MineStore.Item) -> some View {
        if it.sec == "cards" {
            VStack(spacing: 1.5) {
                HStack(spacing: 1.5) { dot(.videos); dot(.references) }
                HStack(spacing: 1.5) { dot(.summary); dot(.bank) }
            }
            .environment(\.layoutDirection, .leftToRight)
        } else {
            let video = it.sec == "videos", icon = video ? "vid" : (it.tab ?? .info).siteIcon
            SiteIcon(name: icon, filled: true, size: 15).foregroundStyle(Color(hex: video ? 0xec6a78 : it.tab == .src ? 0xe1c172 : 0xf3f8f9))
        }
    }
    private func dot(_ a: PackArea) -> some View { RoundedRectangle(cornerRadius: 1.5).fill(Theme.color(a)).frame(width: 6, height: 6) }

    private var waiting: some View {
        ForEach(0..<8, id: \.self) { _ in RoundedRectangle(cornerRadius: 12, style: .continuous).fill(theme.ink.opacity(0.06)).aspectRatio(0.75, contentMode: .fit) }
    }
}
