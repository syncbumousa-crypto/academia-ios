import SwiftUI

/// «المكتبة»: البحث بعدّاده، والتصنيفات، وبكرة الكتب، وتحتها مباشرةً نافذة المادة المتمركزة —
/// تمركُز كتابٍ يحمّل مساهماته، ولا قسم مختار حتى يختاره المستخدم («اختر قسمًا من فوق…»).
struct LibraryView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    let community: Community
    @Binding var showAccount: Bool

    @State private var filter = CourseFilter()
    @State private var showFilter = false
    @State private var centered: String? = nil
    /// المختار من حزمة المحاضرة/المعمل لكلّ مادة (افتراضيًّا المحاضرة، كـ`labSel` في الموقع)
    @State private var labPicks: [String: Bool] = [:]
    @State private var path = NavigationPath()

    var body: some View {
        let store = model.catalog(community)
        let list = store.filtered(filter)
        NavigationStack(path: $path) {
            ZStack {
                ScreenBackground()
                ScrollView {
                    VStack(spacing: 0) {
                        SpaceHeader(title: community.brand.now, showAccount: $showAccount)
                        searchLine(count: list.count, store: store)
                            .padding(.horizontal, 18)
                            .choreo(.field, 0)
                        if !filter.isEmpty && filter.activeCount > 0 { activeFilters(store).padding(.top, 8).choreo(.chips, 1) }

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
                                    .id(code)
                                    .transition(.opacity)
                                    .choreo(.block, 4)
                            }
                        }
                        Color.clear.frame(height: 40)
                    }
                }
                .scrollDismissesKeyboard(.immediately)
                .refreshable { await store.refresh() }
            }
            .navigationDestination(for: CourseRoute.self) { r in
                if let c = store.course(r.code) {
                    CourseView(community: community, course: c, showAccount: $showAccount)
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $showFilter) {
                FilterSheet(store: store, filter: $filter)
                    .presentationDetents([.medium, .large])
                    .presentationBackground(.ultraThinMaterial)
                    .themed(.community(community))
            }
            .onChange(of: filter) { _, _ in centered = store.filtered(filter).first?.code }
            .onAppear { if centered == nil { centered = list.first?.code } }
        }
    }

    private func searchLine(count: Int, store: CatalogStore) -> some View {
        let results: String = L10n.current == .ar ? "\(count) نتيجة" : "\(count) results"
        let countText: String = filter.isEmpty ? ArabicPlural.courses(count) : results
        return HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").font(.system(size: 17, weight: .medium)).foregroundStyle(theme.inkSoft)
            TextField(L("ابحث عن مادة…", "Search courses…"), text: $filter.query)
                .font(.plex(size: 17, weight: .medium))
                .multilineTextAlignment(.leading)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.characters)
            Text(countText)
                .font(.plex(.footnote, weight: .bold)).monospacedDigit().foregroundStyle(theme.inkSoft)
            Button { showFilter = true } label: {
                ZStack(alignment: .topTrailing) {
                    Image(systemName: "line.3.horizontal.decrease").font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(theme.isDark ? theme.accentA : theme.gold)
                        .frame(width: 40, height: 40)
                    if filter.activeCount > 0 {
                        Text("\(filter.activeCount)").font(.plex(size: 10, weight: .bold)).foregroundStyle(theme.onAccent)
                            .frame(width: 16, height: 16).background(Circle().fill(theme.pill))
                    }
                }
            }
            .accessibilityLabel(L("تصنيفات", "Filters"))
        }
        .frame(height: 48)
        .overlay(alignment: .bottom) { Rectangle().fill(theme.border).frame(height: 1) }
    }

    private func activeFilters(_ store: CatalogStore) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(Array(filter.hours).sorted(), id: \.self) { h in pill("\(h) " + L("ساعات", "hours")) { filter.hours.remove(h) } }
                if let l = filter.level { pill(l.label.now) { filter.level = nil; filter.major = nil } }
                if let m = filter.major { pill(store.tag(m)?.name ?? m) { filter.major = nil } }
                ForEach(Array(filter.kinds), id: \.self) { k in pill(k.label.now) { filter.kinds.remove(k) } }
                if let a = filter.activity { pill(a.label.now) { filter.activity = nil } }
            }
            .padding(.horizontal, 18)
        }
    }

    private func pill(_ t: String, remove: @escaping () -> Void) -> some View {
        Button(action: remove) {
            HStack(spacing: 4) { Text(t); Image(systemName: "xmark").font(.system(size: 9, weight: .bold)) }
                .font(.plex(.caption, weight: .bold))
                .padding(.horizontal, 10).frame(height: 28)
                .background(Capsule().fill(theme.tint.opacity(0.18)))
                .foregroundStyle(theme.ink)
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
                    group(L("عدد الساعات", "Credit hours")) {
                        FlowChips(store.hourOptions.map { h -> FlowChips.Item in
                            (L10n.current == .ar ? "\(h) ساعات" : "\(h) hours",
                             store.facetCount(filter, .hours) { $0.hours = [h] },
                             filter.hours.contains(h),
                             { if filter.hours.contains(h) { filter.hours.remove(h) } else { filter.hours.insert(h) } })
                        })
                    }
                    group(L("البرنامج", "Programme")) {
                        FlowChips(ProgramLevel.allCases.map { l -> FlowChips.Item in
                            (l.label.now, store.facetCount(filter, .level) { $0.level = l; $0.major = nil }, filter.level == l,
                             { filter.level = (filter.level == l ? nil : l); filter.major = nil })
                        })
                    }
                    if let level = filter.level, level != .pyp {
                        group(L("التخصص", "Major")) {
                            TextField(L("ابحث…", "Search…"), text: $majorQuery).font(.plex(.subheadline))
                                .padding(.horizontal, 12).frame(height: 38).background(Capsule().fill(theme.ink.opacity(0.06)))
                            let majors = store.majors(for: level).filter { ArabicSearch.matches(majorQuery, in: $0.ar + " " + ($0.en ?? "")) }
                            if majors.isEmpty {
                                Text(L("لا تخصّص بهذا الاسم", "No major by that name")).font(.plex(.footnote)).foregroundStyle(theme.inkSoft)
                            }
                            FlowChips(majors.map { t -> FlowChips.Item in
                                (t.name, store.facetCount(filter, .major) { $0.major = t.id }, filter.major == t.id,
                                 { filter.major = (filter.major == t.id ? nil : t.id) })
                            })
                            group(L("نوعية المواد", "Course type")) {
                                FlowChips(CourseKind.allCases.map { k -> FlowChips.Item in
                                    (k.label.now, store.facetCount(filter, .kind) { $0.kinds = [k] }, filter.kinds.contains(k),
                                     { if filter.kinds.contains(k) { filter.kinds.remove(k) } else { filter.kinds.insert(k) } })
                                })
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
            .navigationTitle(L("تصنيفات", "Filters"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L("مسح", "Clear")) { let q = filter.query; filter = CourseFilter(); filter.query = q }.disabled(filter.activeCount == 0)
                }
                ToolbarItem(placement: .confirmationAction) { Button(L("تم", "Done")) { dismiss() }.bold() }
            }
        }
    }

    private func group<C: View>(_ title: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.plex(.subheadline, weight: .bold)).foregroundStyle(theme.inkSoft)
            content()
        }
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
