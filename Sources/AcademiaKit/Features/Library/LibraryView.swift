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
    /// البحثُ وفلاترُه: في الجوال يكتبها الشريطُ السفليّ، وفي الآيباد كبسولةُ البحث فوق
    @Bindable var find: FindState
    @Binding var showAccount: Bool

    @State private var centered: String? = Rehearsal.course
    /// المختار من حزمة المحاضرة/المعمل لكلّ مادة (افتراضيًّا المحاضرة، كـ`labSel` في الموقع)
    @State private var labPicks: [String: Bool] = [:]
    @State private var path = NavigationPath()
    /// الترويسة (العلامة والاسم والبحث) وشريط الأزرار يختفيان بالنزول ويعودان بالصعود
    @State private var chromeHidden = false
    @State private var mastH: CGFloat = 120
    @State private var lastToggle = Date.distantPast
    @FocusState private var searching: Bool
    @State private var fab: ContributeFab?
    /// كم تغيّر البحثُ في الجوال: تُرى نتائجُه من أوّل الصفحة
    @State private var asks = 0
    private var phone: Bool { hSize == .compact }

    var body: some View {
        let store = model.catalog(community)
        let list = store.filtered(find.filter)
        NavigationStack(path: $path) {
            ZStack {
                ScreenBackground()
                ScrollView {
                    VStack(spacing: 0) {
                        Color.clear.frame(height: (phone ? 0 : mastH) + Live.num("page.top", 14))      // مكان الترويسة الطافية، وهامشٌ فوق المحتوى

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
                        // ذيلٌ يرفع آخرَ مساهمةٍ فوق الشريط و«+» — فلا تُقرأ تحتهما ولا يُحتاج شدُّ القاع لرؤيتها
                        Color.clear.frame(height: 110)
                    }
                    .stopsAtBottom()
                    .returnsToTop(also: asks)
                }
                .scrollDismissesKeyboard(.immediately)
                .scrollIndicators(.hidden)
                .holdsStill()
                .refreshable { await store.refresh() }
                .barsFollowScroll(held: find.on)
                .onScrollGeometryChange(for: ScrollProbe.self) { g in
                    ScrollProbe(y: g.contentOffset.y + g.contentInsets.top,
                                room: g.contentSize.height - g.containerSize.height)
                } action: { old, new in
                    guard !phone else { return }      // الجوال: ‎barsFollowScroll‎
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
            .phoneTop(community.brand.now)
            .overlay(alignment: .top) {
                if !phone {
                    masthead(count: list.count, store: store)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { mastH = $0 }
                        .offset(y: chromeHidden ? -(mastH + 80) : 0)
                        .opacity(chromeHidden ? 0 : 1)
                        .animation(.smooth(duration: 0.3), value: chromeHidden)
                }
            }
            .animation(.smooth(duration: 0.3), value: fab != nil)
            .onPreferenceChange(ContributeFabKey.self) { fab = $0 }
            .overlay(alignment: .bottomTrailing) {     // جهة النهاية: يسارًا بالعربي، يمينًا بالإنجليزي
                if let fab, !fab.disabled, !find.typing {        // من ساهم في القسم لا يُعرض له الزرّ
                    // الجوال: فوق الشريط السفليّ، ويهبط إلى سطره إذا غاب بالنزول ويرتفع معه (‎glass.css · .cm-fab‎)
                    let up: CGFloat = phone ? model.barLift + PhoneBar.height + 12 : 16
                    ContributeFabButton(fab: fab)
                        .padding(.trailing, phone ? PhoneBar.side : Live.num("fab.edge", 9)).padding(.bottom, up)
                        .offset(y: phone && model.barsGone ? PhoneBar.height + 9 : 0)
                        .animation(PhoneBar.curve, value: model.barsGone)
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
            .sheet(isPresented: $find.showFilter) {
                FilterSheet(store: store, filter: $find.filter)
                    .environment(\.usePostFont, true)      // نصوصها بخطّ المساهمات (IBM Plex)
                    .presentationDetents([.medium, .large])
                    .presentationBackground { FilterSheetGround() }
                    .themed(.community(community))
            }
            .onChange(of: find.filter) { _, f in centered = store.filtered(f).first?.code; if phone { asks += 1 } }
            .onChange(of: list.count, initial: true) { _, n in find.count = n }
            .onAppear { if centered == nil { centered = list.first?.code } }
        }
    }

    /// ترويسة المكتبة في الآيباد: كبسولةٌ زجاجيّة واحدة — البحث بعدّاده والتصنيفات (والعلامة والاسم في رأس القائمة الجانبيّة)
    private func masthead(count: Int, store: CatalogStore) -> some View {
        let open: CGFloat = sidebarOpen ? 160 : 0
        let gone: CGFloat = model.railCollapsed ? 82 : 0
        let lead: CGFloat = open + gone
        let shift: CGFloat = -model.pageShift
        return VStack(spacing: 8) {
            HStack(spacing: 10) {
                SidebarToggle()            // جهة البداية (يمينًا بالعربي)
                searchCapsule(count: count)
                NotificationsButton()      // جهة النهاية (يسارًا بالعربي)
            }
            .padding(.horizontal, 14)
            // القائمة العريضة تطفو فوق الصفحة: فالزرّ والكبسولة يتنحّيان عنها إلى اليسار، والكبسولة تضيق
            // الكبسولة ثابتةٌ أفقيًّا مع انسحاب الشريط ورجوعه: تعوّض هامش الصفحة الذي يُرصّ فورًا، وتعاكس إزاحتها —
            // فلا تنزل مكان الشريط ثمّ تلتفّ يسارًا، بل تنزل في موضعها مباشرة
            .padding(.leading, lead)
            .offset(x: shift)
            .animation(.spring(response: 0.4, dampingFraction: 0.86), value: sidebarOpen)
            .choreo(.field, 0)
            if !find.filter.isEmpty && find.filter.activeCount > 0 { activeFilters(store).choreo(.chips, 1) }
        }
        .padding(.top, Live.num("mast.top", 18))     // الكبسولة أنزل قليلًا عن حافّة الشاشة
        .padding(.bottom, 8)
    }

    private func searchCapsule(count: Int) -> some View {
        let results: String = L10n.current == .ar ? "\(count) نتيجة" : "\(count) results"
        let countText: String = find.filter.isEmpty ? ArabicPlural.courses(count) : results
        // بعد البحث (نصٌّ مكتوبٌ والحقل غير مركَّز): النصّ يمينًا محدودًا، ثمّ عدد النتائج، ثمّ الفلاتر، وأيقونة البحث آخرًا
        let settled = !searching && !find.filter.query.isEmpty
        return HStack(spacing: 10) {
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
            TextField("", text: $find.filter.query)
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
                Button { find.showFilter = true } label: {
                    ZStack(alignment: .topTrailing) {
                        // أيقونة الموقع نفسها التي جنب عدد المساهمات (‎SORT_IC‎)، بلونها الخافت
                        Image("ic-sort", bundle: .app).renderingMode(.template).resizable().frame(width: 18, height: 18)
                            .foregroundStyle(theme.inkSoft)
                            .frame(width: 34, height: 34)
                        if find.filter.activeCount > 0 {
                            Text(verbatim: "\(find.filter.activeCount)").font(.plex(size: 10, weight: .bold)).foregroundStyle(theme.onAccent)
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
        .animation(.spring(response: 0.42, dampingFraction: 0.82), value: find.filter.query.isEmpty)
    }

    /// الفلاتر المختارة تحت كبسولة البحث
    private func activeItems(_ store: CatalogStore) -> [(label: String, remove: () -> Void)] {
        var out: [(label: String, remove: () -> Void)] = []
        for h in find.filter.hours.sorted() { out.append(("\(h) " + L("ساعات", "hours"), { find.filter.hours.remove(h) })) }
        if let l = find.filter.level { out.append((l.label.now, { find.filter.level = nil; find.filter.major = nil })) }
        if let m = find.filter.major { out.append((store.tag(m)?.name ?? m, { find.filter.major = nil })) }
        for k in find.filter.kinds { out.append((k.label.now, { find.filter.kinds.remove(k) })) }
        if let a = find.filter.activity { out.append((a.label.now, { find.filter.activity = nil })) }
        return out
    }

    /// كبسولات زجاجٍ بنصٍّ باهت
    private func activeFilters(_ store: CatalogStore) -> some View {
        let items = activeItems(store)
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(items.indices, id: \.self) { i in pill(items[i].label, remove: items[i].remove) }
            }
            .padding(.horizontal, 18).padding(.vertical, 4)
        }
    }

    private func pill(_ t: String, remove: @escaping () -> Void) -> some View {
        Button { withAnimation(Motion.micro) { remove() } } label: {
            HStack(spacing: 4) { Text(t); Image(systemName: "xmark").font(.system(size: 9, weight: .bold)) }
                .font(.postText(size: 12, weight: .bold))
                .padding(.horizontal, 10).frame(height: 28)
                .foregroundStyle(theme.inkSoft.opacity(0.85))
                .background(Capsule().fill(.ultraThinMaterial).overlay(Capsule().fill(theme.surface.opacity(0.4))))
                .overlay(Capsule().strokeBorder(.white.opacity(0.18), lineWidth: 1))
                .shadow(color: .black.opacity(0.25), radius: 6, y: 3)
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
                        ClearButton(enabled: filter.activeCount > 0) {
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

/// أرض ورقة التصنيفات: زجاجٌ مضبَّب بصبغة المجتمع («ليليّ حالك») — يُرى ما خلفه غائمًا
struct FilterSheetGround: View {
    @Environment(\.theme) private var theme
    var body: some View {
        let dark = theme.isDark
        ZStack {
            Rectangle().fill(.ultraThinMaterial)
            Color(hex: 0x0a1a1f).opacity(dark ? 0.74 : 0.36)
            theme.tint.opacity(dark ? 0.10 : 0.12)
        }
        .ignoresSafeArea()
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


// MARK: - الإشعارات

/// زرٌّ دائريّ زجاجيّ بجوار كبسولة البحث، يسحب صفحة الإشعارات فوق الحاليّة. وفي الجوال أيقونةٌ في طرف سطر الاسم
struct NotificationsButton: View {
    @Environment(\.theme) private var theme
    @Environment(\.space) private var space
    var plain = false
    @State private var open = false
    var body: some View {
        Group {
            if plain {
                PhoneTopButton(icon: "nav-bell", label: L("الإشعارات", "Notifications")) { open = true }
            } else {
                Button { open = true } label: {
                    Image(systemName: "bell").font(.system(size: 17, weight: .semibold)).foregroundStyle(theme.ink)
                        .frame(width: 54, height: 54)
                        .modifier(FloatingGlassCircle())
                }
                .buttonStyle(.plain)
                .pressable()
                .accessibilityLabel(L("الإشعارات", "Notifications"))
            }
        }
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
