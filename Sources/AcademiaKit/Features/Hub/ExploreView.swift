import SwiftUI

/// «استكشاف»: «مجتمعات — لكل مجتمع أهله ومكتبته.» ثم رزمة أوراق المجتمعات، ثم رفوف الكتب.
struct ExploreView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    @Environment(\.horizontalSizeClass) private var hSize
    /// في الجوال يكتب البحثَ الشريطُ السفليّ، وفي الآيباد كبسولةُ البحث فوق
    @Bindable var find: FindState
    @Binding var showAccount: Bool
    @State private var kind: SoonCommunity.Kind? = nil
    @State private var mineOnly = false
    @State private var focused: String? = Community.maslakh.id
    /// الكبسولة العلوية وشريط الأزرار يختفيان بالنزول ويعودان بالصعود (كالمكتبة)
    @State private var chromeHidden = false
    @State private var mastH: CGFloat = 80
    @State private var lastToggle = Date.distantPast
    @FocusState private var searching: Bool
    @State private var bell = Rehearsal.part == "bell"
    @Environment(\.layoutDirection) private var dir
    private var phone: Bool { hSize == .compact }
    private var query: String { find.filter.query }

    var body: some View {
        ZStack {
            ScreenBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Color.clear.frame(height: phone ? 0 : mastH + Live.num("page.top", 14) - 18)   // مكان الكبسولة الطافية
                    UpdateBanner().choreo(.block, 0)
                    if let n = Live.t.notice, !n.isEmpty {
                        Text(n).font(.plex(.subheadline, weight: .semibold)).foregroundStyle(theme.ink)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(14).glassRounded(16).padding(.horizontal, 16)
                            .choreo(.block, 0)
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text(L("مجتمعات", "Communities")).font(.plex(.largeTitle)).foregroundStyle(theme.ink)
                            .choreo(.heading, 0)
                        Text(L("لكل مجتمع أهله ومكتبته.", "Every community has its people and its library."))
                            .font(.plex(.subheadline, weight: .medium)).foregroundStyle(theme.inkSoft)
                            .choreo(.heading, 1)
                    }
                    .padding(.horizontal, 20)

                    kindChips.choreo(.chips, 3)

                    if !Live.hidden("explore.transitionLab") { TransitionLab().choreo(.block, 4) }

                    CommunityDeck(open: openCards, soon: Live.hidden("explore.soon") ? [] : soonCards, focused: $focused)

                    if !model.myCommunities.isEmpty {
                        Text(L("مجتمعاتي", "My communities")).font(.plex(.title2)).foregroundStyle(theme.ink).padding(.horizontal, 20)
                            .choreo(.heading, 6)
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 10) {
                                ForEach(model.myCommunities) { c in
                                    Button { model.enter(c) } label: {
                                        HStack(spacing: 8) {
                                            Circle().fill(LinearGradient(colors: [c.gradientB, c.gradientA], startPoint: .top, endPoint: .bottom)).frame(width: 14, height: 14)
                                            Text(c.name.now).font(.plex(.subheadline, weight: .bold))
                                        }
                                        .padding(.horizontal, 14).frame(height: 40)
                                        .glassCapsule()
                                    }
                                    .buttonStyle(.plain)
                                    .foregroundStyle(theme.ink)
                                }
                            }
                            .padding(.horizontal, 16)
                        }
                        .choreo(.chips, 7)
                    }

                    if !Live.hidden("explore.academicShelf") { AcademicShelf() }
                    if !Live.hidden("explore.soonShelves") { ForEach(Array(soonShelves.enumerated()), id: \.element) { k, s in comingShelf(s).choreo(.block, 10 + k) } }
                    VStack(spacing: 8) {
                        Text(L("النسخة \(BuildInfo.stamp)", "Version \(BuildInfo.stamp)"))
                            .font(.plex(.caption2)).foregroundStyle(theme.inkSoft)
                        UpdateButton(compact: true)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 10)
                    .choreo(.block, 12)
                    Color.clear.frame(height: phone ? PhoneBar.tail : 30)
                }
                .stopsAtBottom()
                .returnsToTop()
            }
            .scrollIndicators(.hidden)
            .barsFollowScroll(held: find.on)
            .onScrollGeometryChange(for: ScrollProbe.self) { g in
                ScrollProbe(y: g.contentOffset.y + g.contentInsets.top, room: g.contentSize.height - g.containerSize.height)
            } action: { old, new in
                guard !phone else { return }      // الجوال: ‎barsFollowScroll‎
                guard new.room > 160 else { if chromeHidden { withAnimation(.smooth(duration: 0.3)) { chromeHidden = false } }; return }
                guard !searching, Date.now.timeIntervalSince(lastToggle) > 0.45 else { return }
                let d = new.y - old.y
                let hide: Bool? = new.y < 60 ? false : (d > 6 ? true : (d < -6 ? false : nil))
                if let hide, hide != chromeHidden {
                    lastToggle = .now
                    withAnimation(.smooth(duration: 0.32)) { chromeHidden = hide }
                }
            }
        }
        .phoneTop(L("أكاديميا", "Academia"), icon: "nav-bell", label: L("الإشعارات", "Notifications"), shown: model.session.isSignedIn, open: $bell) { BellCard() }
        .overlay(alignment: .top) {
            if !phone {
                HStack(spacing: 10) {
                    searchCapsule
                    NotificationsButton()
                }
                .padding(.horizontal, 14)
                .padding(.top, Live.num("mast.top", 18))
                .padding(.bottom, 8)
                .choreo(.field, 2)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { mastH = $0 }
                .offset(y: chromeHidden ? -(mastH + 80) : 0)
                .opacity(chromeHidden ? 0 : 1)
            }
        }
        .onChange(of: openCards.count + soonCards.count, initial: true) { _, n in find.count = n }
        .onChange(of: find.sent) { _, _ in enterFirst() }
    }

    /// «بحث» في لوحة المفاتيح: يدخل أوّلَ مجتمعٍ خرج
    private func enterFirst() { if let c = openCards.first { model.enter(c) } }

    /// كبسولة الترويسة كالمسلخ: العلامة واسم «أكاديميا» ثمّ البحث بعدد المجتمعات؛ ضغطُ البحث يُخرج العلامة
    private var searchCapsule: some View {
        let n = Community.allCases.count
        let countText = L10n.current == .ar ? "\(n) مجتمعات" : "\(n) communities"
        return HStack(spacing: 10) {
            if !searching {
                SpaceSwitcher(title: L("أكاديميا", "Academia"))
                    .transition(.asymmetric(
                        insertion: .scale(scale: 0.6, anchor: .leading).combined(with: .opacity).combined(with: .offset(x: dir == .rightToLeft ? 24 : -24)),
                        removal: .scale(scale: 0.5, anchor: .leading).combined(with: .opacity).combined(with: .offset(x: dir == .rightToLeft ? 30 : -30))))
                Capsule().fill(theme.border).frame(width: 1, height: 22).transition(.opacity)
            }
            // أيقونة البحث وعدد المجتمعات معًا — والبحث يُخفي الأيقونة وينقل العدد إلى الطرف
            if !searching {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass").font(.system(size: 16, weight: .medium)).foregroundStyle(theme.inkSoft)
                    Text(countText)
                        .font(.plex(.caption, weight: .bold)).monospacedDigit().foregroundStyle(theme.inkSoft)
                        .lineLimit(1).fixedSize()
                }
                .contentShape(Rectangle())
                .onTapGesture { searching = true }
                .transition(.opacity.combined(with: .scale(scale: 0.8)))
            }
            TextField("", text: $find.filter.query)
                .font(.plex(size: 16, weight: .medium))
                .focused($searching)
                .submitLabel(.go)
                .onSubmit { enterFirst() }
                .fieldAlignment()
                .frame(maxWidth: .infinity)
                .accessibilityLabel(L("ابحث عن مجتمع", "Search communities"))
            if searching {
                Text(countText)
                    .font(.plex(.caption, weight: .bold)).monospacedDigit().foregroundStyle(theme.inkSoft)
                    .lineLimit(1).fixedSize()
                    .transition(.opacity.combined(with: .move(edge: .trailing)))
            }
        }
        .padding(.leading, 16).padding(.trailing, 12)
        .frame(height: 54)
        .modifier(FloatingGlassCapsule())
        .animation(.spring(response: 0.42, dampingFraction: 0.82), value: searching)
    }


    private var kindChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Chip(title: L("الكل", "All"), selected: kind == nil && !mineOnly) { kind = nil; mineOnly = false }
                ForEach(SoonCommunity.Kind.allCases, id: \.self) { k in
                    Chip(title: k.label.now, selected: kind == k) { kind = (kind == k ? nil : k); mineOnly = false }
                }
                Chip(title: L("مجتمعاتي", "Mine"), count: model.myCommunities.count, selected: mineOnly) { mineOnly.toggle(); kind = nil }
            }
            .padding(.horizontal, 16)
        }
    }

    private var openCards: [Community] {
        Community.allCases.filter { c in
            guard kind == nil || kind == .uni else { return false }
            guard !mineOnly || model.myCommunities.contains(c) else { return false }
            let alias: String
            switch c {
            case .maslakh: alias = "KFUPM البترول"
            case .mudarraj: alias = "KSU"
            case .hive: alias = "UoM Manchester"
            }
            let words: [String] = [c.name.ar, c.name.en, c.org.ar, c.org.en, c.city.ar, c.city.en, c.brand.ar, c.brand.en, alias]
            return ArabicSearch.matches(query, in: words.joined(separator: " "))
        }
    }

    private var soonCards: [SoonCommunity] {
        guard !mineOnly else { return [] }
        return SoonCommunity.samples.filter { s in (kind == nil || kind == s.kind) && ArabicSearch.matches(query, in: s.name.ar + " " + s.name.en) }
    }

    private var soonShelves: [String] { ["culture", "novels", "islamic"] }

    private func comingShelf(_ id: String) -> some View {
        let title: String = switch id {
        case "culture": L("كتب ثقافية", "Culture")
        case "novels": L("روايات", "Novels")
        default: L("كتب إسلامية", "Islamic books")
        }
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text(title).font(.plex(.title2)).foregroundStyle(theme.ink)
                Text(L("قريبًا", "Soon")).font(.plex(.caption, weight: .bold)).padding(.horizontal, 8).frame(height: 22)
                    .background(Capsule().fill(theme.ink.opacity(0.08))).foregroundStyle(theme.inkSoft)
                Spacer()
            }
            Text(L("لم يفتح هذا الرف بعد.", "This shelf isn't open yet.")).font(.plex(.footnote, weight: .medium)).foregroundStyle(theme.inkSoft)
            HStack(spacing: 12) {
                ForEach(0..<4, id: \.self) { _ in
                    RoundedRectangle(cornerRadius: 6).strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                        .foregroundStyle(theme.border).frame(width: 72, height: 102)
                }
            }
        }
        .padding(.horizontal, 20)
        .opacity(0.8)
    }
}

/// رزمة أوراق المجتمعات: الأمامية واسعة، والنقرة الأولى تُقدِّم، والثانية تُدخل
struct CommunityDeck: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    let open: [Community]
    let soon: [SoonCommunity]
    @Binding var focused: String?

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(spacing: 12) {
                ForEach(Array(open.enumerated()), id: \.element.id) { k, c in
                    CommunityCard(community: c, isMine: model.myCommunities.contains(c),
                                  onEnter: { model.enter(c) }, onToggleMine: { model.toggleMine(c) })
                        .id(c.id)
                        .onTapGesture {
                            if focused == c.id { model.enter(c) } else { withAnimation(Motion.settle) { focused = c.id } }
                        }
                        .scrollTransition(.interactive, axis: .horizontal) { v, p in
                            v.scaleEffect(p.isIdentity ? 1 : 0.92).opacity(p.isIdentity ? 1 : 0.75)
                        }
                        .choreo(.card(target: model.choreoTarget == c), k)
                }
                ForEach(Array(soon.enumerated()), id: \.element.id) { k, s in
                    SoonCard(item: s)
                        .id(s.id)
                        .scrollTransition(.interactive, axis: .horizontal) { v, p in
                            v.scaleEffect(p.isIdentity ? 1 : 0.92).opacity(p.isIdentity ? 0.85 : 0.6)
                        }
                        .choreo(.card(target: false), open.count + k)
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.viewAligned)
        .scrollPosition(id: $focused, anchor: .center)
        .safeAreaPadding(.horizontal, 28)
        .frame(height: 210)
    }
}

struct CommunityCard: View {
    let community: Community
    var isMine: Bool
    var onEnter: () -> Void
    var onToggleMine: () -> Void

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            LinearGradient(colors: [community.gradientB, community.gradientA], startPoint: .topLeading, endPoint: .bottomTrailing)
            // العلامة المائية الكبيرة
            Image(community.logoAsset, bundle: .app).resizable().scaledToFit().frame(width: 220)
                .opacity(0.12).offset(x: -60, y: 20).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(community.name.now).font(.plex(size: 30, weight: .bold)).foregroundStyle(.white)
                        Text("\(community.org.now)، \(community.city.now)").font(.plex(.footnote, weight: .medium))
                            .foregroundStyle(.white.opacity(0.85)).lineLimit(2)
                    }
                    Spacer()
                    Image(community.logoAsset, bundle: .app).resizable().scaledToFit().frame(width: 54, height: 54)
                        .padding(8).background(Circle().fill(.white.opacity(0.14)))
                }
                Spacer()
                HStack(spacing: 10) {
                    Button(action: onEnter) {
                        Text(L("ادخل", "Enter")).font(.plex(.subheadline, weight: .bold))
                            .foregroundStyle(community.gradientA)
                            .padding(.horizontal, 22).frame(height: 38)
                            .background(Capsule().fill(.white))
                    }
                    .pressable()
                    Button(action: onToggleMine) {
                        Image(systemName: isMine ? "checkmark" : "plus").font(.system(size: 14, weight: .bold))
                            .foregroundStyle(.white).frame(width: 38, height: 38)
                            .background(Circle().strokeBorder(.white.opacity(0.7), lineWidth: 1.2))
                    }
                    .pressable()
                    .accessibilityLabel(isMine ? L("مضاف إلى مجتمعاتي", "Added to my communities") : L("أضف إلى مجتمعاتي", "Add to my communities"))
                }
            }
            .padding(20)
        }
        .frame(width: 310, height: 196)
        .clipShape(RoundedRectangle(cornerRadius: Radius.community, style: .continuous))
        .shadow(color: .black.opacity(0.45), radius: 16, y: 10)
        .sensoryFeedback(.success, trigger: isMine)
    }
}

struct SoonCard: View {
    let item: SoonCommunity
    var body: some View {
        ZStack(alignment: .topLeading) {
            LinearGradient(colors: [item.b, item.a], startPoint: .topLeading, endPoint: .bottomTrailing)
                .saturation(0.35).brightness(-0.1)
            VStack(alignment: .leading, spacing: 6) {
                Text(item.name.now).font(.plex(size: 22, weight: .bold)).foregroundStyle(.white)
                Text(item.kind.label.now).font(.plex(.caption, weight: .semibold)).foregroundStyle(.white.opacity(0.7))
                Spacer()
                Text(L("قريبًا", "Soon")).font(.plex(.caption, weight: .bold)).padding(.horizontal, 10).frame(height: 24)
                    .background(Capsule().fill(.white.opacity(0.18))).foregroundStyle(.white)
            }
            .padding(18)
        }
        .frame(width: 200, height: 196)
        .clipShape(RoundedRectangle(cornerRadius: Radius.community, style: .continuous))
    }
}

/// رفّ «كتب أكاديمية»: كل مادةٍ لها غلاف في المسلخ، وتحتها شريحة مالكها
struct AcademicShelf: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme

    var body: some View {
        let store = model.catalog(.maslakh)
        let withCovers = store.courses.filter { store.coverURL($0.code) != nil }
        VStack(alignment: .leading, spacing: 10) {
            Text(L("كتب أكاديمية", "Academic books")).font(.plex(.title2)).foregroundStyle(theme.ink).padding(.horizontal, 20)
                .choreo(.heading, 8)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: 16) {
                    if withCovers.isEmpty {
                        ForEach(0..<5, id: \.self) { k in
                            VStack(alignment: .leading, spacing: 6) {
                                BookSkeleton(width: 88)
                            }
                            .frame(width: 104)
                            .choreo(.book, k)
                        }
                    }
                    ForEach(Array(withCovers.prefix(40).enumerated()), id: \.element.id) { k, c in
                        Button { model.enter(.maslakh) } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                Group {
                                    if c.lab {
                                        BookBundle(course: c, lectureURL: store.coverURL(c.code), labURL: store.labCoverURL(c.code) ?? store.coverURL(c.code), width: 80)
                                    } else {
                                        BookCover(course: c, imageURL: store.coverURL(c.code), width: 88)
                                    }
                                }
                                .frame(height: 136, alignment: .bottom)
                                Text(c.displayName).font(.plex(.footnote, weight: .bold)).foregroundStyle(theme.ink).lineLimit(1)
                                HStack(spacing: 4) {
                                    Circle().fill(Community.maslakh.gradientB).frame(width: 8, height: 8)
                                    Text(Community.maslakh.name.now).font(.plex(.caption2)).foregroundStyle(theme.inkSoft)
                                }
                            }
                            .frame(width: 112)
                        }
                        .buttonStyle(.plain)
                        .choreo(.book, k)
                    }
                }
                .padding(.horizontal, 20)
            }
        }
        .task { if store.catalog == nil || store.covers.isEmpty { await store.refresh() } }
    }
}
