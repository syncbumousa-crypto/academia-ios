import SwiftUI

/// «المكتبة»: البحث بعدّاده، والتصنيفات، وبكرة الكتب، وتحتها مباشرةً نافذة المادة المتمركزة —
/// تمركُز كتابٍ يحمّل مساهماته، ولا قسم مختار حتى يختاره المستخدم («اختر قسمًا من فوق…»).
struct LibraryView: View {
    @AppStorage("sidebarOpen") private var sidebarOpen = true
    @Environment(AppModel.self) private var model
    @Environment(\.horizontalSizeClass) private var hSize
    @Environment(\.theme) private var theme
    @Environment(\.layoutDirection) private var dir
    let community: Community
    @Binding var showAccount: Bool

    @State private var filter = CourseFilter()
    @State private var showFilter = false
    @State private var centered: String? = nil
    /// المختار من حزمة المحاضرة/المعمل لكلّ مادة (افتراضيًّا المحاضرة، كـ`labSel` في الموقع)
    @State private var labPicks: [String: Bool] = [:]
    @State private var path = NavigationPath()
    /// الترويسة (العلامة والاسم والبحث) وشريط الأزرار يختفيان بالنزول ويعودان بالصعود
    @State private var chromeHidden = false
    @State private var mastH: CGFloat = 120
    @State private var lastToggle = Date.distantPast
    @FocusState private var searching: Bool
    /// الشريطُ السفليّ مصغَّرٌ الآن (بحكم التمرير كما يحكم النظام)، ومركزُه ومركزُ زرّ «+» في النافذة
    @State private var barMinimized = false
    /// صعد القارئ منذ صغُر الشريط؟ (لا يكبر الشريط إلّا بصعود)
    @State private var upSinceMin = false
    /// كم صعد القارئ (نقاط) منذ صغُر الشريط — الشريط لا يكبر بلمسة صعودٍ صغيرة
    @State private var upRun: CGFloat = 0
    @State private var tabBarMid: CGFloat = 0
    @State private var fabMid: CGFloat = 0
    @State private var pillMid: CGFloat = 0
    /// خطُّ البيت وحده (حافّة الشاشة الآمنة بلا شريط)
    static var homeInset: CGFloat {
        (UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first?.keyWindow?.safeAreaInsets.bottom) ?? 0
    }
    @State private var fab: ContributeFab?
    @AppStorage("activeSkin") private var activeSkinRaw = ActiveSkin.tint.rawValue

    var body: some View {
        let store = model.catalog(community)
        let list = store.filtered(filter)
        NavigationStack(path: $path) {
            ZStack {
                ScreenBackground()
                ScrollView {
                    VStack(spacing: 0) {
                        Color.clear.frame(height: mastH + Live.num("page.top", 14))      // مكان الترويسة الطافية، وهامشٌ فوق المحتوى

                        if store.courses.isEmpty {
                            if store.loading || store.error == nil {
                                BookSkeletonReel().choreo(.shelf, 2)
                            } else {
                                EmptyHint(symbol: "wifi.exclamationmark", title: store.error ?? "",
                                          action: (L("أعد المحاولة", "Retry"), { Task { await store.refresh() } }))
                            }
                        } else if list.isEmpty {
                            EmptyHint(symbol: "magnifyingglass", title: L("لا مادة بهذا الاسم", "No course matches"),
                                      subtitle: L("جرّب رمز المادة مثل ACCT أو اسمها العربي", "Try a code like ACCT or the Arabic name"))
                        } else {
                            CoverFlowReel(courses: list, coverURL: { store.coverURL($0.code) }, labCoverURL: { store.labCoverURL($0.code) },
                                          centered: $centered, labPicks: $labPicks,
                                          coversPending: store.loading && store.covers.isEmpty)
                            .choreo(.shelf, 2)

                            if let code = centered ?? list.first?.code, let course = store.course(code) {
                                CourseSections(community: community, course: course, inline: true, showAccount: $showAccount,
                                               labChoice: Binding(get: { labPicks[code] ?? false }, set: { labPicks[code] = $0 }))
                                    // لا يُعاد بناؤه مع كلّ كتاب: الشريط صامدٌ في مكانه، والمحتوى وحده يتبدّل
                                    .choreo(.block, 4)
                            }
                        }
                        Color.clear.frame(height: 40)
                    }
                }
                .scrollDismissesKeyboard(.immediately)
                .scrollIndicators(.hidden)
                .refreshable { await store.refresh() }
                .onScrollGeometryChange(for: ScrollProbe.self) { g in
                    ScrollProbe(y: g.contentOffset.y + g.contentInsets.top,
                                room: g.contentSize.height - g.containerSize.height)
                } action: { old, new in
                    // حالُ الشريط السفليّ المصغَّر كما يحكم بها النظام: يصغر مع أوّل نزولٍ ويكبر مع أوّل صعود
                    // أو عند القمّة — بلا مهلةٍ ولا عتبةٍ كبيرة، فيتحرّك «+» في لحظة الشريط لا بعدها
                    if abs(new.room - old.room) < 1 {
                        let d = new.y - old.y
                        // النزولُ يصغّره فورًا (كالنظام). والصعودُ لا يكبّره من عندنا — الشريطُ يكبر حين يكبر،
                        // فيُقرأ حالُه هو (‎TabBarProbe.isMinimized‎) — إلّا إن تعذّرت قراءتُه
                        let real = TabBarProbe.isMinimized()
                        let m: Bool? = new.y < 8 || new.room < 1 ? false : (d > 1.5 ? true : (d < -1.5 && real == nil ? false : nil))
                        if let m, m != barMinimized {
                            if m { tabBarMid = TabBarProbe.minimizedMid() ?? tabBarMid; upSinceMin = false; upRun = 0 }
                            withAnimation(.spring(response: 0.36, dampingFraction: 0.9)) { barMinimized = m }
                        }
                        if barMinimized && d < -1.5 { upRun += -d; if upRun > 14 { upSinceMin = true } }
                        if barMinimized && d > 1.5 { upSinceMin = false; upRun = 0 }
                    }
                    // الصفحة القصيرة (لا قسمَ مفتوح) لا تُخفي شيئًا: كان الإخفاء يغيّر مساحتها فيردّها فيُظهر — فتتلقلق
                    guard new.room > 160 else { if chromeHidden { withAnimation(.smooth(duration: 0.3)) { chromeHidden = false; model.railHidden = false } }; return }
                    // وبعد كلّ تبدّلٍ مهلةٌ قصيرة: تغيّرُ المساحة نفسُه يحرّك الموضع، فلا يُحسب حركةً من المستخدم
                    guard !searching else { return }   // والكاتب في البحث لا تهرب منه كبسولته
                    // تغيّرُ طول المحتوى (توسيع الشريط الجانبي يعيد رصّ الصفحة) ليس تمريرًا من المستخدم — فلا يُخفي شيئًا
                    guard abs(new.room - old.room) < 1 else { lastToggle = .now; return }
                    guard Date.now.timeIntervalSince(lastToggle) > 0.45 else { return }
                    let d = new.y - old.y
                    let hide: Bool? = new.y < 60 ? false : (d > 6 ? true : (d < -6 ? false : nil))
                    if let hide, hide != chromeHidden {
                        lastToggle = .now
                        // بلا ‎withAnimation‎ عامّ (كان يحرّك كلّ ما يتعلّق بالحالة) — كلٌّ يحرّك إزاحته وحده
                        chromeHidden = hide; model.railHidden = hide
                    }
                }
            }
            .overlay(alignment: .top) {
                masthead(count: list.count, store: store)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { mastH = $0 }
                    .offset(y: chromeHidden ? -(mastH + 80) : 0)
                    .opacity(chromeHidden ? 0 : 1)
                    .animation(.smooth(duration: 0.3), value: chromeHidden)
            }
            // الشريط السفليّ (حسابي · المكتبة · …) يغيب ما دام قسمٌ مفتوحًا — فالمساهمات تأخذ الشاشة — ويعود بإغلاقه
            // التمرير لا يُخفي الشريط بل يصغّره (أيقوناتٌ بلا أسماء) — ويغيب ما دام قسمٌ مفتوحًا
            // الشريط باقٍ دائمًا (قسمٌ مفتوحٌ دائمًا الآن — فإخفاؤه معه كان يُغيّبه على الآيباد كليًّا)
            .animation(.smooth(duration: 0.3), value: fab != nil)
            // وما دام مصغَّرًا يُسأل الشريطُ عن حاله نحو ثلاثين مرّةً في الثانية: فيرتفع «+» في لحظة اتّساعه بالضبط،
            // ولا يرتفع وحده والشريطُ باقٍ صغيرًا
            .task(id: barMinimized) {
                guard barMinimized, hSize == .compact else { return }
                var calm = 0
                let since = Date.now
                while !Task.isCancelled {
                    try? await Task.sleep(nanoseconds: 33_000_000)
                    // لا يكبر الشريطُ إلّا بصعود: فقراءةٌ «كبير» بلا صعودٍ بعد التصغير خطأُ قراءة تُهمَل،
                    // ولا يُصدَّق إلّا ثلاثُ قراءاتٍ متتالية (~١٠٠ م.ث) — فلا يقفز «+» وحده والشريطُ صغير
                    if upSinceMin, TabBarProbe.isMinimized() == false { calm += 1 } else { calm = 0 }
                    if calm >= 3 { withAnimation(.spring(response: 0.36, dampingFraction: 0.9)) { barMinimized = false }; return }
                    // بعد استقرار الشريط المصغَّر يُتعلَّم موضعُه الحقيقيّ مرّةً (للمرّات القادمة، لا يحرّك الزرّ الآن)
                    if Date.now.timeIntervalSince(since) > 0.6 { TabBarProbe.learnMinimized() }
                }
            }
            // كبسولة الشريط المصغَّر (اكتشف) بثوب «+»: قرصُنا فوق كبسولة النظام تمامًا، لا يأخذ اللمس —
            // فاللمسةُ تصل الكبسولةَ تحتها فتكبّر الشريط كما يفعل النظام
            .overlay(alignment: (fab.map { !$0.disabled } == true || L10n.current != .ar) ? .bottomLeading : .bottomTrailing) {
                let shown = hSize == .compact && barMinimized
                let lift = (tabBarMid > 0 && pillMid > 0) ? tabBarMid - pillMid : 0
                let d = Live.num("pill.size", 48)
                FabGlassDisk(d: d, solid: true)
                    .overlay { FabGlassGlyph(systemName: "safari", size: d * 0.5, weight: .semibold) }
                    .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).midY } action: { pillMid = $0 }
                    .padding(.horizontal, Live.num("pill.edge", 7.5)).padding(.bottom, 16)
                    .offset(y: lift)
                    .opacity(shown ? 1 : 0)
                    .scaleEffect(shown ? 1 : 0.85)
                    .animation(shown ? .easeOut(duration: 0.18).delay(0.12) : .easeOut(duration: 0.08), value: shown)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            .onAppear {
                // لمسةٌ على الشريط (المصغَّر يكبر بها) تُعلَم فورًا: فيغيب قرصُنا ويرتفع «+» مع الشريط
                TabBarProbe.onTap = {
                    guard barMinimized else { return }
                    withAnimation(.spring(response: 0.36, dampingFraction: 0.9)) { barMinimized = false }
                }
                TabBarProbe.installTap()
            }
            .onPreferenceChange(ContributeFabKey.self) { fab = $0; model.fabShown = $0.map { !$0.disabled } ?? false }
            .overlay(alignment: .bottomTrailing) {     // جهة النهاية: يسارًا بالعربي، يمينًا بالإنجليزي
                if let fab, !fab.disabled {        // من ساهم في القسم لا يُعرض له الزرّ
                    // يُقاس من حافّة الشاشة لا من فوق الشريط: فوقه بمسافته عادةً، وإذا صغُر الشريطُ بالنزول (الآيفون)
                    // نزل إلى سطر الشريط المصغَّر في زاويته — ارتفاعُه فوق خطّ البيت كارتفاع الشريط المصغَّر
                    // الإزاحةُ = مركزُ الشريط السفليّ الفعليّ (يُقرأ من شريط النظام نفسه) − مركزُ الزرّ في مكانه
                    let minimized = hSize == .compact && barMinimized
                    let drop = (tabBarMid > 0 && fabMid > 0) ? max(0, tabBarMid - fabMid) : 0
                    ContributeFabButton(fab: fab)
                        .contextMenu {
                            Button("نسخ تشخيص الشريط") { UIPasteboard.general.string = TabBarProbe.dump() }
                        }
                        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).midY } action: { fabMid = $0 }
                        // بُعدُه عن حافّة النافذة كبُعد كبسولة الشريط المصغَّر عن الحافّة الأخرى
                        .padding(.trailing, Live.num("fab.edge", 9)).padding(.bottom, 16)
                        .offset(y: minimized ? drop : 0)
                        // بنابض شريط النظام (قريبٌ من منحناه): ينزل معه ويرتفع معه
                        .animation(.spring(response: 0.36, dampingFraction: 0.9), value: minimized)
                        .transition(.scale(scale: 0.5).combined(with: .opacity))
                }
            }
            .animation(.spring(response: 0.4, dampingFraction: 0.75), value: fab)
            .navigationDestination(for: CourseRoute.self) { r in
                if let c = store.course(r.code) {
                    CourseView(community: community, course: c, showAccount: $showAccount)
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $showFilter) {
                FilterSheet(store: store, filter: $filter)
                    .environment(\.usePostFont, true)      // نصوصها بخطّ المساهمات (IBM Plex)
                    .presentationDetents([.medium, .large])
                    .presentationBackground { FilterSheetGround() }
                    .themed(.community(community))
            }
            .onChange(of: filter) { _, _ in centered = store.filtered(filter).first?.code }
            .onAppear { if centered == nil { centered = list.first?.code } }
        }
    }

    /// ترويسة المكتبة: كبسولةٌ زجاجيّة واحدة — العلامة واسم المجتمع ثمّ البحث بعدّاده والتصنيفات.
    /// ضغطُ البحث يُخرج العلامة والاسم بحركةٍ فيتّسع الحقل كلَّه، والرجوع يعيدهما
    private func masthead(count: Int, store: CatalogStore) -> some View {
        VStack(spacing: 8) {
            HStack(spacing: 10) {
                if hSize == .regular { SidebarToggle() }   // جهة البداية (يمينًا بالعربي) — الآيباد
                searchCapsule(count: count)
                NotificationsButton()      // جهة النهاية (يسارًا بالعربي)
            }
            .padding(.horizontal, 14)
            // القائمة العريضة تطفو فوق الصفحة: فالزرّ والكبسولة يتنحّيان عنها إلى اليسار، والكبسولة تضيق
            // الكبسولة ثابتةٌ أفقيًّا مع انسحاب الشريط ورجوعه: تعوّض هامش الصفحة الذي يُرصّ فورًا، وتعاكس إزاحتها —
            // فلا تنزل مكان الشريط ثمّ تلتفّ يسارًا، بل تنزل في موضعها مباشرة
            .padding(.leading, hSize == .regular ? (sidebarOpen ? 230 - 70 : 0) + (model.railCollapsed ? 70 + 12 : 0) : 0)
            .offset(x: hSize == .regular ? -model.pageShift : 0)
            .animation(.spring(response: 0.4, dampingFraction: 0.86), value: sidebarOpen)
            .choreo(.field, 0)
            if !filter.isEmpty && filter.activeCount > 0 { activeFilters(store).choreo(.chips, 1) }
        }
        .padding(.top, Live.num("mast.top", 18))     // الكبسولة أنزل قليلًا عن حافّة الشاشة
        .padding(.bottom, 8)
    }

    private func searchCapsule(count: Int) -> some View {
        let results: String = L10n.current == .ar ? "\(count) نتيجة" : "\(count) results"
        let countText: String = filter.isEmpty ? ArabicPlural.courses(count) : results
        // بعد البحث (نصٌّ مكتوبٌ والحقل غير مركَّز): النصّ يمينًا محدودًا، ثمّ عدد النتائج، ثمّ الفلاتر، وأيقونة البحث آخرًا
        let settled = !searching && !filter.query.isEmpty
        return HStack(spacing: 10) {
            // على الآيباد العلامة والاسم ومبدّلهما في رأس القائمة الجانبيّة — فلا تتكرّر هنا
            // العلامة تعود بعد «تم» أيضًا (لا تختفي إلّا والكاتب يكتب)
            if !searching && hSize != .regular {
                SpaceSwitcher(title: community.brand.now, markSize: 22, titleSize: 17)
                    .transition(.asymmetric(
                        insertion: .scale(scale: 0.6, anchor: .leading).combined(with: .opacity).combined(with: .offset(x: dir == .rightToLeft ? 24 : -24)),
                        removal: .scale(scale: 0.5, anchor: .leading).combined(with: .opacity).combined(with: .offset(x: dir == .rightToLeft ? 30 : -30))))
                Capsule().fill(theme.border).frame(width: 1, height: 22)
                    .transition(.opacity)
            }
            if !searching && !settled {
                // أيقونة البحث وعدد المواد معًا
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
            TextField("", text: $filter.query)
                .font(.plex(size: 16, weight: .medium))
                .autocorrectionDisabled()
                .textInputAutocapitalization(.characters)
                .focused($searching)
                .submitLabel(.search)
                .lineLimit(1)
                .truncationMode(.tail)
                .fieldAlignment()
                .frame(maxWidth: .infinity)
                .accessibilityLabel(L("ابحث عن مادة", "Search courses"))
                .zIndex(0)
            if searching || settled {
                Text(countText)
                    .font(.plex(.caption, weight: .bold)).monospacedDigit().foregroundStyle(theme.inkSoft)
                    .lineLimit(1).fixedSize()
                    .transition(.opacity.combined(with: .move(edge: .trailing)))
            }
            if !searching {
                Button { showFilter = true } label: {
                    ZStack(alignment: .topTrailing) {
                        // أيقونة الموقع نفسها التي جنب عدد المساهمات (‎SORT_IC‎)، بلونها الخافت
                        Image("ic-sort", bundle: .app).renderingMode(.template).resizable().frame(width: 18, height: 18)
                            .foregroundStyle(theme.inkSoft)
                            .frame(width: 34, height: 34)
                        if filter.activeCount > 0 {
                            Text(verbatim: "\(filter.activeCount)").font(.plex(size: 10, weight: .bold)).foregroundStyle(theme.onAccent)
                                .frame(width: 16, height: 16).background(Circle().fill(theme.pill))
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                // فوق الحقل في اللمس: حقل النصّ (مقلوب الاتّجاه لمحاذاته) قد يمتدّ لمسُه فوق الزرّ على عرض الآيباد
                .zIndex(2)
                .transition(.scale.combined(with: .opacity))
                .accessibilityLabel(L("الفلاتر", "Filters"))
            }
            if settled {
                Button { searching = true } label: {
                    Image(systemName: "magnifyingglass").font(.system(size: 16, weight: .medium)).foregroundStyle(theme.inkSoft)
                        .frame(width: 30, height: 34)
                }
                .buttonStyle(.plain)
                .transition(.scale.combined(with: .opacity))
                .accessibilityLabel(L("عدّل البحث", "Edit search"))
            }
        }
        .padding(.leading, 16).padding(.trailing, 10)
        .frame(height: 54)
        // لمسُ أيّ موضعٍ في الكبسولة يعيد الكتابة (والأزرار داخلها تأخذ لمستها أوّلًا) — كان الحقلُ بعد «تم»
        // لا يُلمس: محاذاتُه المقلوبة تُزيح موضعَ لمسه عن نصّه
        .contentShape(Capsule())
        .onTapGesture { if !searching { searching = true } }
        .modifier(FloatingGlassCapsule())
        .animation(.spring(response: 0.42, dampingFraction: 0.82), value: searching)
        .animation(.spring(response: 0.42, dampingFraction: 0.82), value: filter.query.isEmpty)
    }

    /// الفلاتر المختارة تحت كبسولة البحث — بأحد أشكالٍ تُجرَّب من تحت الكتب
    private func activeItems(_ store: CatalogStore) -> [(label: String, kind: String, remove: () -> Void)] {
        var out: [(label: String, kind: String, remove: () -> Void)] = []
        for h in filter.hours.sorted() { out.append(("\(h) " + L("ساعات", "hours"), L("الساعات", "Hours"), { filter.hours.remove(h) })) }
        if let l = filter.level { out.append((l.label.now, L("البرنامج", "Programme"), { filter.level = nil; filter.major = nil })) }
        if let m = filter.major { out.append((store.tag(m)?.name ?? m, L("التخصص", "Major"), { filter.major = nil })) }
        for k in filter.kinds { out.append((k.label.now, L("النوعية", "Type"), { filter.kinds.remove(k) })) }
        if let a = filter.activity { out.append((a.label.now, L("النشاط", "Activity"), { filter.activity = nil })) }
        return out
    }

    private func clearAll() { let q = filter.query; withAnimation(Motion.micro) { filter = CourseFilter(); filter.query = q } }

    @ViewBuilder private func activeFilters(_ store: CatalogStore) -> some View {
        let items = activeItems(store)
        let skin: ActiveSkin = .glass      // مقرَّر: كبسولات زجاج بنصٍّ باهت
        switch skin {
        case .tint, .glass, .outline:
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(Array(items.enumerated()), id: \.offset) { _, it in pill(it.label, skin: skin, remove: it.remove) }
                }
                .padding(.horizontal, 18).padding(.vertical, 4)
            }
        case .labeled:
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(Array(items.enumerated()), id: \.offset) { _, it in
                        Button { withAnimation(Motion.micro) { it.remove() } } label: {
                            HStack(spacing: 5) {
                                Text(it.kind).font(.postText(size: 11, weight: .semibold)).opacity(0.7)
                                Text(it.label).font(.postText(size: 12, weight: .bold))
                                Image(systemName: "xmark").font(.system(size: 8, weight: .bold)).opacity(0.7)
                            }
                            .foregroundStyle(Color(hex: 0x14233f))
                            .padding(.horizontal, 10).frame(height: 28)
                            .background(Capsule().fill(Color(hex: 0xe1c172)))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 18)
            }
        case .inline:
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(Array(items.enumerated()), id: \.offset) { k, it in
                        if k > 0 { Text(verbatim: "·").foregroundStyle(theme.inkSoft) }
                        Button { withAnimation(Motion.micro) { it.remove() } } label: {
                            HStack(spacing: 3) {
                                Text(it.label).font(.postText(size: 13, weight: .bold)).foregroundStyle(theme.ink)
                                Image(systemName: "xmark.circle.fill").font(.system(size: 11)).foregroundStyle(theme.inkSoft)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                    Button(L("مسح الكل", "Clear all"), action: clearAll)
                        .font(.postText(size: 12, weight: .bold)).foregroundStyle(theme.isDark ? theme.accentA : theme.gold)
                        .padding(.leading, 6)
                }
                .padding(.horizontal, 22)
            }
        case .grouped:
            HStack(spacing: 0) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 0) {
                        ForEach(Array(items.enumerated()), id: \.offset) { k, it in
                            if k > 0 { Capsule().fill(theme.border).frame(width: 1, height: 16) }
                            Button { withAnimation(Motion.micro) { it.remove() } } label: {
                                HStack(spacing: 4) {
                                    Text(it.label).font(.postText(size: 12, weight: .bold))
                                    Image(systemName: "xmark").font(.system(size: 8, weight: .bold)).opacity(0.6)
                                }
                                .foregroundStyle(theme.ink).padding(.horizontal, 10).frame(height: 32)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                Button(action: clearAll) {
                    Image(systemName: "xmark.circle.fill").font(.system(size: 16)).foregroundStyle(theme.inkSoft).frame(width: 34, height: 32)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 6)
            .modifier(FloatingGlassCapsule())
            .padding(.horizontal, 22)
        case .summary:
            HStack(spacing: 8) {
                Button { showFilter = true } label: {
                    HStack(spacing: 6) {
                        Image("ic-sort", bundle: .app).renderingMode(.template).resizable().frame(width: 12, height: 12)
                        Text(L("\(items.count) فلاتر مفعّلة", "\(items.count) filters on")).font(.postText(size: 12, weight: .bold))
                    }
                    .foregroundStyle(theme.onAccent)
                    .padding(.horizontal, 12).frame(height: 28)
                    .background(Capsule().fill(theme.pill))
                }
                .buttonStyle(.plain)
                Text(items.map(\.label).joined(separator: " · ")).font(.postText(size: 12)).foregroundStyle(theme.inkSoft).lineLimit(1)
                Spacer(minLength: 0)
                Button(L("مسح", "Clear"), action: clearAll).font(.postText(size: 12, weight: .bold)).foregroundStyle(theme.inkSoft)
            }
            .padding(.horizontal, 22)
        }
    }

    private func pill(_ t: String, skin: ActiveSkin, remove: @escaping () -> Void) -> some View {
        Button { withAnimation(Motion.micro) { remove() } } label: {
            HStack(spacing: 4) { Text(t); Image(systemName: "xmark").font(.system(size: 9, weight: .bold)) }
                .font(.postText(size: 12, weight: .bold))
                .padding(.horizontal, 10).frame(height: 28)
                .foregroundStyle(skin == .outline ? (theme.isDark ? Color(hex: 0xe1c172) : theme.gold) : (skin == .glass ? theme.inkSoft.opacity(0.85) : theme.ink))
                .background {
                    switch skin {
                    case .glass: Capsule().fill(.ultraThinMaterial).overlay(Capsule().fill(theme.surface.opacity(0.4)))
                    case .outline: Capsule().fill(.clear)
                    default: Capsule().fill(theme.tint.opacity(0.18))
                    }
                }
                .overlay {
                    if skin == .outline { Capsule().strokeBorder(theme.isDark ? Color(hex: 0xe1c172) : theme.gold, lineWidth: 1.2) }
                    if skin == .glass { Capsule().strokeBorder(.white.opacity(0.18), lineWidth: 1) }
                }
                .shadow(color: skin == .glass ? .black.opacity(0.25) : .clear, radius: 6, y: 3)
        }
        .buttonStyle(.plain)
    }
}

struct CourseRoute: Hashable { let code: String }

/// ورقة «تصنيفات»: الساعات · البرنامج · التخصص · نوعية المواد · النشاط — وكل شريحة بعدّها الحيّ
struct FilterSheet: View {
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    let store: CatalogStore
    @Binding var filter: CourseFilter
    @State private var majorQuery = ""

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    // العنوان نصٌّ على الورقة مباشرةً (لا زرّ)، و«مسح» في الطرف الآخر
                    HStack {
                        Text(L("الفلاتر", "Filters")).font(.postText(size: 20, weight: .bold)).foregroundStyle(theme.ink)
                        Spacer()
                        ClearButton(skin: .rose, enabled: filter.activeCount > 0) {
                            let q = filter.query; filter = CourseFilter(); filter.query = q
                        }
                    }
                    .padding(.top, 6)
                    group(L("عدد الساعات", "Credit hours")) {
                        // كالنسخة الأولى بشرائحها، لكن على خطٍّ واحدٍ يُمرَّر
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(store.hourOptions, id: \.self) { h in
                                    Chip(title: L10n.current == .ar ? "\(h) ساعات" : "\(h) hours",
                                         count: store.facetCount(filter, .hours) { $0.hours = [h] },
                                         selected: filter.hours.contains(h)) {
                                        if filter.hours.contains(h) { filter.hours.remove(h) } else { filter.hours.insert(h) }
                                    }
                                }
                            }
                            .padding(.horizontal, 20)
                        }
                        .padding(.horizontal, -20)
                    }
                    group(L("البرنامج", "Programme")) {
                        // على خطٍّ واحدٍ يُمرَّر كالساعات
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(ProgramLevel.allCases, id: \.self) { l in
                                    Chip(title: l.label.now, count: store.facetCount(filter, .level) { $0.level = l; $0.major = nil },
                                         selected: filter.level == l) {
                                        filter.level = (filter.level == l ? nil : l); filter.major = nil
                                    }
                                }
                            }
                            .padding(.horizontal, 20)
                        }
                        .padding(.horizontal, -20)
                    }
                    if let level = filter.level, level != .pyp {
                        VStack(alignment: .leading, spacing: 10) {
                            // العنوان ومربّع البحث على سطرٍ واحد
                            HStack(spacing: 10) {
                                Text(L("التخصص", "Major")).font(.postText(size: 14, weight: .bold)).foregroundStyle(theme.inkSoft)
                                    .fixedSize()
                                HStack(spacing: 6) {
                                    Image(systemName: "magnifyingglass").font(.system(size: 12, weight: .semibold)).foregroundStyle(theme.inkSoft)
                                    TextField(L("ابحث…", "Search…"), text: $majorQuery).font(.postText(size: 14)).fieldAlignment()
                                }
                                .padding(.horizontal, 12).frame(height: 34).background(Capsule().fill(theme.ink.opacity(0.06)))
                            }
                            let majors = store.majors(for: level).filter { ArabicSearch.matches(majorQuery, in: $0.ar + " " + ($0.en ?? "")) }
                            if majors.isEmpty {
                                Text(L("لا تخصّص بهذا الاسم", "No major by that name")).font(.postText(size: 13)).foregroundStyle(theme.inkSoft)
                            }
                            // على خطٍّ واحدٍ يُمرَّر، والأعداد محسوبةٌ مرّةً واحدة
                            let counts = store.majorCounts(filter)
                            ScrollView(.horizontal, showsIndicators: false) {
                                LazyHStack(spacing: 8) {
                                    ForEach(majors, id: \.id) { t in
                                        Chip(title: t.name, count: counts[t.id] ?? 0, selected: filter.major == t.id) {
                                            filter.major = (filter.major == t.id ? nil : t.id)
                                        }
                                    }
                                }
                                .padding(.horizontal, 20)
                            }
                            .frame(height: 36)
                            .padding(.horizontal, -20)
                            group(L("نوعية المواد", "Course type")) {
                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 8) {
                                        ForEach(CourseKind.allCases, id: \.self) { k in
                                            Chip(title: k.label.now, count: store.facetCount(filter, .kind) { $0.kinds = [k] },
                                                 selected: filter.kinds.contains(k)) {
                                                if filter.kinds.contains(k) { filter.kinds.remove(k) } else { filter.kinds.insert(k) }
                                            }
                                        }
                                    }
                                    .padding(.horizontal, 20)
                                }
                                .padding(.horizontal, -20)
                            }
                        }
                    }
                    group(L("النشاط", "Activity")) {
                        FlowChips(CourseFilter.Activity.allCases.map { a -> FlowChips.Item in
                            (a.label.now, store.facetCount(filter, .activity) { $0.activity = a }, filter.activity == a,
                             { filter.activity = (filter.activity == a ? nil : a) })
                        })
                    }
                }
                .padding(20)
            }
            .scrollContentBackground(.hidden)
            .background(Color.clear)
            // حاوية التنقّل تفرش أرضًا معتمة فوق زجاج الورقة — تُنزع، ويشفّ شريطها، فيُرى ما خلف الورقة غائمًا
            .containerBackground(.clear, for: .navigation)
            .toolbarBackground(.hidden, for: .navigationBar)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(.hidden, for: .navigationBar)
        }
    }

    private func group<C: View>(_ title: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.postText(size: 14, weight: .bold)).foregroundStyle(theme.inkSoft)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// جلود ورقة التصنيفات — كلّها زجاجٌ مضبَّبٌ على صبغة المجتمع (بتروليّ المسلخ)، تُجرَّب من أعلى الورقة
enum FilterSkin: String, CaseIterable, Identifiable {
    case soft, deep, fade, frost, ink, inkDeep, inkDeepest, glow
    var id: String { rawValue }
    var title: L10n.Pair {
        switch self {
        case .soft: .init("بتروليّ خفيف", "Soft petrol")
        case .deep: .init("بتروليّ عميق", "Deep petrol")
        case .fade: .init("متدرّج", "Fading")
        case .frost: .init("ثلجيّ بتروليّ", "Petrol frost")
        case .ink: .init("ليليّ", "Night")
        case .inkDeep: .init("ليليّ أغمق", "Deeper night")
        case .inkDeepest: .init("ليليّ حالك", "Darkest night")
        case .glow: .init("بتوهّج ذهبي", "Gold glow")
        }
    }
}

/// أرض ورقة التصنيفات: زجاجٌ مضبَّب بصبغة المجتمع — يُرى ما خلفه غائمًا
struct FilterSheetGround: View {
    @Environment(\.theme) private var theme
    @AppStorage("filterSkin2") private var raw = FilterSkin.soft.rawValue
    var body: some View {
        let skin: FilterSkin = .inkDeepest     // مقرَّر: «ليليّ حالك»
        let t = theme.tint, dark = theme.isDark
        ZStack {
            switch skin {
            case .soft:
                Rectangle().fill(.ultraThinMaterial)
                LinearGradient(colors: [t.opacity(dark ? 0.42 : 0.16), t.opacity(dark ? 0.30 : 0.10)], startPoint: .top, endPoint: .bottom)
                theme.bg.opacity(dark ? 0.28 : 0.12)
            case .deep:
                Rectangle().fill(.thinMaterial)
                t.opacity(dark ? 0.62 : 0.28)
            case .fade:
                Rectangle().fill(.ultraThinMaterial)
                LinearGradient(colors: [t.opacity(dark ? 0.7 : 0.32), t.opacity(0.04)], startPoint: .top, endPoint: .bottom)
            case .frost:
                Rectangle().fill(.regularMaterial)
                t.opacity(dark ? 0.28 : 0.12)
                Color.white.opacity(dark ? 0.04 : 0.18)
            case .ink:
                Rectangle().fill(.ultraThinMaterial)
                Color(hex: 0x10242b).opacity(dark ? 0.38 : 0.0)
                t.opacity(dark ? 0.14 : 0.16)
            case .inkDeep:
                Rectangle().fill(.ultraThinMaterial)
                Color(hex: 0x10242b).opacity(dark ? 0.58 : 0.22)
                t.opacity(dark ? 0.12 : 0.14)
            case .inkDeepest:
                Rectangle().fill(.ultraThinMaterial)
                Color(hex: 0x0a1a1f).opacity(dark ? 0.74 : 0.36)
                t.opacity(dark ? 0.10 : 0.12)
            case .glow:
                Rectangle().fill(.ultraThinMaterial)
                t.opacity(dark ? 0.4 : 0.15)
                RadialGradient(colors: [theme.gold.opacity(dark ? 0.22 : 0.18), .clear], center: .top, startRadius: 10, endRadius: 360)
            }
        }
        .ignoresSafeArea()
    }
}

/// أزرار تجربة جلد الشريحة المختارة (أعلى الورقة)
private struct FilterSkinPicker: View {
    @AppStorage("chipSkin") private var raw = ChipSkin.gold.rawValue
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(L("ثيم الزرّ المختار — جرّب", "Selected chip theme — try one")).font(.postText(size: 12, weight: .bold)).opacity(0.7)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(ChipSkin.allCases) { k in
                        // كلّ زرٍّ يعرض جلده هو مختارًا — فيُرى الشكل قبل اختياره
                        ChipPreview(skin: k, on: raw == k.rawValue) { withAnimation(.smooth(duration: 0.3)) { raw = k.rawValue } }
                    }
                }
                .padding(.horizontal, 20)
            }
            .padding(.horizontal, -20)
        }
    }
}

private struct ChipPreview: View {
    @Environment(\.theme) private var theme
    let skin: ChipSkin
    let on: Bool
    let action: () -> Void
    var body: some View {
        Chip(title: skin.title.now, selected: true, action: action)
            .environment(\.chipSkinOverride, skin)
            .overlay(Capsule().strokeBorder(on ? theme.ink.opacity(0.7) : .clear, lineWidth: 1.5).padding(-3))
    }
}


/// شرائح تلتفّ على أسطر
struct FlowChips: View {
    typealias Item = (String, Int, Bool, () -> Void)
    let items: [Item]
    init(_ items: [Item]) { self.items = items }
    var body: some View {
        FlowLayout(spacing: 8) {
            ForEach(items.indices, id: \.self) { i in
                Chip(title: items[i].0, count: items[i].1, selected: items[i].2, action: items[i].3)
            }
        }
    }
}

struct FlowLayout: Layout {
    var spacing: CGFloat = 8
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let w = proposal.width ?? 360
        var x: CGFloat = 0, y: CGFloat = 0, row: CGFloat = 0
        for s in subviews {
            let z = s.sizeThatFits(.unspecified)
            if x + z.width > w, x > 0 { x = 0; y += row + spacing; row = 0 }
            x += z.width + spacing; row = max(row, z.height)
        }
        return CGSize(width: w, height: y + row)
    }
    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x: CGFloat = 0, y: CGFloat = 0, row: CGFloat = 0
        for s in subviews {
            let z = s.sizeThatFits(.unspecified)
            if x + z.width > b.width, x > 0 { x = 0; y += row + spacing; row = 0 }
            s.place(at: CGPoint(x: b.minX + x, y: b.minY + y), proposal: ProposedViewSize(z))
            x += z.width + spacing; row = max(row, z.height)
        }
    }
}

/// موضع التمرير وفُسحة الصفحة (كم تزيد على الشاشة)
struct ScrollProbe: Equatable {
    var y: CGFloat
    var room: CGFloat
}

// MARK: - جلد الكبسولة العلوية

/// «طافٍ زجاجيّ»: لون سطح المجتمع شفّافًا فوق زجاجٍ ضبابيّ يُري ما تحته، ولمعةٌ رقيقة في حافّته العليا،
/// وظلٌّ واسعٌ تحته كأنها طائرةٌ فوق الصفحة
struct FloatingGlassCapsule: ViewModifier {
    @Environment(\.theme) private var theme
    func body(content: Content) -> some View {
        // زجاج أبل مصبوغًا بلون «طافٍ» (سطح المجتمع) — لا شفّافًا بلون ما خلفه
        // غير تفاعليّ: الزجاج التفاعليّ يبتلع لمسات الأزرار داخله (زرّ الفلاتر) — كما كان مع زرّ الشريط
        content.liquidGlass(Capsule(), interactive: false, tint: theme.floatTint) { $0.modifier(DrawnGlassCapsule()) }
    }
}

extension Theme {
    /// لون «طافٍ» لصبغ زجاج أبل: سطح المجتمع بكثافة الكبسولة
    var floatTint: Color { surface.opacity(Live.dbl("capsule.surface", isDark ? 0.62 : 0.7)) }
}

/// البديل المرسوم لما قبل iOS 26
struct DrawnGlassCapsule: ViewModifier {
    @Environment(\.theme) private var theme
    func body(content: Content) -> some View {
        let shape = Capsule()
        return content
            .background {
                ZStack {
                    shape.fill(.ultraThinMaterial)
                    shape.fill(theme.surface.opacity(Live.dbl("capsule.surface", theme.isDark ? 0.62 : 0.7)))
                }
            }
            .overlay(shape.strokeBorder(LinearGradient(colors: [.white.opacity(theme.isDark ? 0.16 : 0.6), .white.opacity(0.02)],
                                                       startPoint: .top, endPoint: .bottom), lineWidth: 1))
            .shadow(color: .black.opacity(theme.isDark ? 0.5 : 0.16), radius: 18, y: 8)
    }
}


/// أشكال الفلاتر المختارة تحت كبسولة البحث — تُجرَّب من تحت الكتب
enum ActiveSkin: String, CaseIterable, Identifiable {
    case tint, glass, outline, labeled, inline, grouped, summary
    var id: String { rawValue }
    var title: L10n.Pair {
        switch self {
        case .tint: .init("كبسولات ملوّنة", "Tinted pills")
        case .glass: .init("كبسولات زجاج", "Glass pills")
        case .outline: .init("إطار ذهبي", "Gold outline")
        case .labeled: .init("بعناوينها", "Labeled")
        case .inline: .init("نصّ متّصل", "Inline text")
        case .grouped: .init("كبسولة واحدة", "One capsule")
        case .summary: .init("ملخّص", "Summary")
        }
    }
}

struct ActiveSkinPicker: View {
    @Environment(\.theme) private var theme
    @AppStorage("activeSkin") private var raw = ActiveSkin.tint.rawValue
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L("شكل الفلاتر المختارة تحت البحث — جرّب (اختر فلاتر أوّلًا)", "Active filters style — try one (pick filters first)"))
                .font(.plex(.caption, weight: .bold)).foregroundStyle(theme.inkSoft).padding(.horizontal, 20)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(ActiveSkin.allCases) { k in
                        Chip(title: k.title.now, selected: raw == k.rawValue) { withAnimation(.smooth(duration: 0.3)) { raw = k.rawValue } }
                    }
                }
                .padding(.horizontal, 16)
            }
        }
        .padding(.vertical, 6)
    }
}


/// أشكال زرّ «مسح» في ورقة الفلاتر — تُجرَّب من تحت العنوان
enum ClearSkin: String, CaseIterable, Identifiable {
    case goldText, softGold, glass, outline, iconText, rose, quiet
    var id: String { rawValue }
    var title: L10n.Pair {
        switch self {
        case .goldText: .init("نصّ ذهبي", "Gold text")
        case .softGold: .init("ذهبي ناعم", "Soft gold")
        case .glass: .init("زجاج", "Glass")
        case .outline: .init("إطار", "Outline")
        case .iconText: .init("بأيقونة", "With icon")
        case .rose: .init("ورديّ", "Rose")
        case .quiet: .init("هادئ", "Quiet")
        }
    }
}

struct ClearButton: View {
    @Environment(\.theme) private var theme
    let skin: ClearSkin
    let enabled: Bool
    let action: () -> Void
    var body: some View {
        let gold = theme.isDark ? Color(hex: 0xe1c172) : theme.gold
        let rose = Color(hex: 0xd9707f)
        Button(action: action) {
            HStack(spacing: 5) {
                if skin == .iconText { Image(systemName: "arrow.counterclockwise").font(.system(size: 11, weight: .bold)) }
                if skin == .rose { Image(systemName: "xmark").font(.system(size: 10, weight: .bold)) }
                Text(L("مسح", "Clear")).font(.postText(size: 14, weight: .semibold))
            }
            .foregroundStyle({
                switch skin {
                case .goldText, .softGold, .outline, .iconText: return gold
                case .glass: return theme.ink
                case .rose: return rose
                case .quiet: return theme.inkSoft
                }
            }())
            .padding(.horizontal, skin == .goldText || skin == .quiet ? 2 : 13)
            .frame(height: 30)
            .background {
                switch skin {
                case .softGold: Capsule().fill(gold.opacity(0.18))
                case .glass: Capsule().fill(.ultraThinMaterial).overlay(Capsule().strokeBorder(.white.opacity(0.2), lineWidth: 1))
                case .outline: Capsule().strokeBorder(gold.opacity(0.7), lineWidth: 1.2)
                case .iconText: Capsule().fill(gold.opacity(0.12))
                case .rose: Capsule().fill(rose.opacity(0.16))
                default: EmptyView()
                }
            }
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.4)
    }
}


// MARK: - الإشعارات

/// زرٌّ دائريّ زجاجيّ بجوار كبسولة البحث، يسحب صفحة الإشعارات فوق الحاليّة
struct NotificationsButton: View {
    @Environment(\.theme) private var theme
    @Environment(\.space) private var space
    @State private var open = false
    var body: some View {
        Button { open = true } label: {
            Image(systemName: "bell").font(.system(size: 17, weight: .semibold)).foregroundStyle(theme.ink)
                .frame(width: 54, height: 54)
                .modifier(FloatingGlassCircle())
        }
        .buttonStyle(.plain)
        .pressable()
        .accessibilityLabel(L("الإشعارات", "Notifications"))
        .sheet(isPresented: $open) {
            NotificationsPage()
                .environment(\.usePostFont, true)
                .presentationDetents([.large])
                .presentationBackground { FilterSheetGround() }
                .themed(space)
        }
    }
}

/// «طافٍ زجاجيّ» في دائرة — جلد الكبسولة نفسه
struct FloatingGlassCircle: ViewModifier {
    @Environment(\.theme) private var theme
    func body(content: Content) -> some View {
        // زجاجٌ غير «تفاعليّ»: الزجاج التفاعليّ في iOS 26 قد يبتلع لمسة الزرّ فلا يصل إليه الضغط — والضغطةُ يرسمها ‎PressScale‎
        content.contentShape(Circle())
            .liquidGlass(Circle(), interactive: false, tint: theme.floatTint) { $0.modifier(DrawnGlassCircle()) }
    }
}

struct DrawnGlassCircle: ViewModifier {
    @Environment(\.theme) private var theme
    func body(content: Content) -> some View {
        content
            .background {
                ZStack {
                    Circle().fill(.ultraThinMaterial)
                    Circle().fill(theme.surface.opacity(Live.dbl("capsule.surface", theme.isDark ? 0.62 : 0.7)))
                }
            }
            .overlay(Circle().strokeBorder(LinearGradient(colors: [.white.opacity(theme.isDark ? 0.16 : 0.6), .white.opacity(0.02)],
                                                          startPoint: .top, endPoint: .bottom), lineWidth: 1))
            .shadow(color: .black.opacity(theme.isDark ? 0.5 : 0.16), radius: 18, y: 8)
    }
}

/// صفحة الإشعارات — لا تصل الإشعارات من الخادم بعد، فتعرض حالتها الفارغة
struct NotificationsPage: View {
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(L("الإشعارات", "Notifications")).font(.postText(size: 20, weight: .bold)).foregroundStyle(theme.ink)
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark").font(.system(size: 13, weight: .bold)).foregroundStyle(theme.inkSoft)
                        .frame(width: 32, height: 32).background(Circle().fill(theme.ink.opacity(0.08)))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L("إغلاق", "Close"))
            }
            .padding(.horizontal, 20).padding(.top, 20)
            Spacer()
            VStack(spacing: 10) {
                Image(systemName: "bell.slash").font(.system(size: 34, weight: .light)).foregroundStyle(theme.inkSoft.opacity(0.7))
                Text(L("لا إشعارات بعد", "No notifications yet")).font(.postText(size: 16, weight: .bold)).foregroundStyle(theme.ink)
                Text(L("هنا ستصلك الردود والإعجابات بمساهماتك وجديد موادّك", "Replies, likes on your contributions and news from your courses will land here"))
                    .font(.postText(size: 13)).foregroundStyle(theme.inkSoft).multilineTextAlignment(.center).padding(.horizontal, 40)
            }
            Spacer()
        }
    }
}


/// مركزُ شريط التبويب السفليّ في النافذة: يُقرأ من شريط النظام (‎UITabBar‎) نفسه، فلا تخمينَ لارتفاعه
/// يرصد اللمس على شريط النظام دون أن يأخذه منه
final class TabBarTapWatcher: NSObject, UIGestureRecognizerDelegate {
    @MainActor static let shared = TabBarTapWatcher()
    @MainActor @objc func fired() { TabBarProbe.onTap?() }
    func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith o: UIGestureRecognizer) -> Bool { true }
}

enum TabBarProbe {
    @MainActor static var onTap: (() -> Void)?
    @MainActor static weak var tappedBar: UITabBar?
    @MainActor static func installTap() {
        // الشريط قد لا يكون في الشجرة بعدُ أوّلَ الظهور — فيُعاد بعد لحظة
        for delay in [0.0, 0.5, 1.5] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { MainActor.assumeIsolated {
                guard let w = window(), let bar = tabBar(w), bar !== tappedBar else { return }
                let t = UITapGestureRecognizer(target: TabBarTapWatcher.shared, action: #selector(TabBarTapWatcher.fired))
                t.cancelsTouchesInView = false
                t.delaysTouchesEnded = false
                t.delegate = TabBarTapWatcher.shared
                bar.addGestureRecognizer(t)
                tappedBar = bar
            } }
        }
    }
    /// بُعد مركز الشريط المصغَّر عن أسفل النافذة (نقاط) — يُقاس على الجهاز مرّةً ثم يُستعمل؛ وقبل ذلك تقديرٌ من التسجيل
    @MainActor static var minFromBottom: CGFloat = {
        let v = UserDefaults.standard.double(forKey: "tabbar.minFromBottom2")
        return v > 0 ? v : 31
    }()
    @MainActor static var learnedAt: Date = .distantPast

    @MainActor static func window() -> UIWindow? {
        UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows).first(where: \.isKeyWindow)
    }
    /// مركز الشريط المصغَّر في إحداثيات النافذة — ثابتٌ من أسفلها، فلا يتغيّر بلحظة القراءة
    @MainActor static func minimizedMid() -> CGFloat? {
        guard let w = window() else { return nil }
        return w.bounds.maxY - minFromBottom
    }
    /// يقرأ إطار الشريط وهو مصغَّرٌ مستقرّ، ويحفظ بُعده عن أسفل النافذة
    @MainActor static func learnMinimized() {
        // إطارُ ‎UITabBar‎ نفسه بعد استقرار التصغير هو ما طابق الكبسولةَ في التسجيل (لا لحظةَ بدئه)
        guard Date.now.timeIntervalSince(learnedAt) > 2, let w = window(), let mid = midY() else { return }
        learnedAt = .now
        let d = w.bounds.maxY - mid
        guard d > 10, d < 120, abs(d - minFromBottom) > 1 else { return }
        minFromBottom = d
        UserDefaults.standard.set(Double(d), forKey: "tabbar.minFromBottom2")
    }
    /// إطارُ الكبسولة الظاهرة فعلًا (أصغرُ طبقةٍ عريضة ظاهرة بارتفاع زرّ) — إن كان الشريط مصغَّرًا
    @MainActor static func pillFrame() -> CGRect? {
        guard isMinimized() == true, let w = window(), let bar = tabBar(w) else { return nil }
        var best: CGRect?
        func walk(_ v: UIView, _ depth: Int) {
            for s in v.subviews where !s.isHidden && s.alpha > 0.01 {
                let f = s.convert(s.bounds, to: nil)
                if f.height >= 36 && f.height <= 80 && f.width >= 36 && f.width < bar.bounds.width * 0.5 {
                    if best == nil || f.width > best!.width { best = f }
                }
                if depth < 4 { walk(s, depth + 1) }
            }
        }
        walk(bar, 0)
        return best
    }
    @MainActor static func tabBar(_ v: UIView) -> UITabBar? {
        if let t = v as? UITabBar, !t.isHidden, t.window != nil { return t }
        for s in v.subviews { if let t = tabBar(s) { return t } }
        return nil
    }
    /// الجزء الظاهر فعلًا من طبقةٍ: يُقصّ بكلّ أبٍ يقصّ أو له قناع، ويُضرب في شفافية الآباء
    @MainActor static func visible(_ v: UIView, in bar: UIView) -> (CGRect, CGFloat) {
        var r = v.convert(v.bounds, to: nil)
        var a: CGFloat = 1
        var p: UIView? = v
        while let c = p {
            a *= CGFloat(c.layer.presentation()?.opacity ?? c.layer.opacity)
            if c !== v, c.clipsToBounds || c.layer.masksToBounds || c.layer.mask != nil || c.mask != nil {
                var clip = c.convert(c.bounds, to: nil)
                if let m = c.layer.mask { clip = c.convert(m.frame, to: nil) }
                r = r.intersection(clip)
            }
            if c === bar.superview { break }
            p = c.superview
        }
        return (r.isNull ? .zero : r, a)
    }
    /// نصّ يصف شجرة الشريط بحالها الآن — يُنسخ ويُرسل لنعرف تركيبه الحقيقيّ
    @MainActor static func dump() -> String {
        guard let w = window(), let bar = tabBar(w) else { return "no tab bar" }
        var out = "bar \(bar.convert(bar.bounds, to: nil)) win \(w.bounds) safe \(w.safeAreaInsets) min=\(String(describing: isMinimized())) mfb=\(minFromBottom)\n"
        func walk(_ v: UIView, _ depth: Int) {
            for s in v.subviews {
                let (r, a) = visible(s, in: bar)
                out += String(repeating: "  ", count: depth) + "\(type(of: s)) f=\(s.convert(s.bounds, to: nil).integral) vis=\(r.integral) a=\(String(format: "%.2f", a))\(s.isHidden ? " H" : "")\(s.clipsToBounds ? " C" : "")\(s.layer.mask != nil ? " M" : "")\n"
                if depth < 7 { walk(s, depth + 1) }
            }
        }
        walk(bar, 0)
        return out
    }

    @MainActor static func midY() -> CGFloat? {
        guard let win = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene })
            .flatMap(\.windows).first(where: \.isKeyWindow) else { return nil }
        func find(_ v: UIView) -> UITabBar? {
            if let t = v as? UITabBar, !t.isHidden, t.window != nil { return t }
            for s in v.subviews { if let t = find(s) { return t } }
            return nil
        }
        guard let bar = find(win) else { return nil }
        let r = bar.convert(bar.bounds, to: nil)
        guard r.height > 0 else { return nil }
        return r.midY
    }

    /// الشريطُ مصغَّرٌ الآن؟ يُعرف من أعرض ما فيه من طبقاتٍ ظاهرة: كاملًا يمتدّ على عرضه، ومصغَّرًا كبسولةٌ صغيرة.
    /// ‎nil‎ إن لم يُعرف (لا شريط، أو لا طبقات تُقاس)
    @MainActor static func isMinimized() -> Bool? {
        guard let win = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene })
            .flatMap(\.windows).first(where: \.isKeyWindow) else { return nil }
        func find(_ v: UIView) -> UITabBar? {
            if let t = v as? UITabBar, !t.isHidden, t.window != nil { return t }
            for s in v.subviews { if let t = find(s) { return t } }
            return nil
        }
        guard let bar = find(win), bar.bounds.width > 100 else { return nil }
        // أوّلًا: كم زرَّ تبويبٍ ظاهرًا فيه؟ كاملًا أزرارُه كلُّها، ومصغَّرًا زرٌّ واحد
        var buttons = 0
        func count(_ v: UIView, _ depth: Int) {
            for s in v.subviews where !s.isHidden && s.alpha > 0.01 && s.bounds.width > 4 {
                let name = String(describing: type(of: s))
                if name.contains("TabBarButton") || name.contains("TabButton") {
                    // يُحسب الزرّ ظاهرًا فقط إن بقي منه بعد القصّ عرضٌ معتبر وشفافيّتُه الفعليّة عالية
                    let (r, a) = visible(s, in: bar)
                    if r.width > 20 && r.height > 20 && a > 0.5 { buttons += 1 }
                    continue
                }
                if depth < 5 { count(s, depth + 1) }
            }
        }
        count(bar, 0)
        if buttons >= 2 { return false }
        if buttons == 1 { return true }
        var widest: CGFloat = 0
        func walk(_ v: UIView, _ depth: Int) {
            for s in v.subviews where !s.isHidden && s.alpha > 0.01 {
                let f = s.convert(s.bounds, to: bar)
                if f.height >= 28 && f.width < bar.bounds.width * 1.05 { widest = max(widest, f.width) }
                if depth < 3 { walk(s, depth + 1) }
            }
        }
        walk(bar, 0)
        guard widest > 0 else { return nil }
        return widest < bar.bounds.width * 0.5
    }
}
