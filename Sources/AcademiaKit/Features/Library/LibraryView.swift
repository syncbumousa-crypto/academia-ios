import SwiftUI

/// «المكتبة»: البحث بعدّاده، والتصنيفات، وبكرة الكتب، وتحتها مباشرةً نافذة المادة المتمركزة —
/// تمركُز كتابٍ يحمّل مساهماته، ولا قسم مختار حتى يختاره المستخدم («اختر قسمًا من فوق…»).
struct LibraryView: View {
    @Environment(AppModel.self) private var model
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
    @AppStorage("capsuleSkin") private var skinRaw = CapsuleSkin.glass.rawValue
    private var skin: Binding<CapsuleSkin> {
        Binding(get: { CapsuleSkin(rawValue: skinRaw) ?? .glass }, set: { skinRaw = $0.rawValue })
    }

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

                            if !Live.hidden("library.capsuleLab") { CapsuleSkinPicker(skin: skin).choreo(.chips, 3) }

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
                .scrollIndicators(.hidden)
                .refreshable { await store.refresh() }
                .onScrollGeometryChange(for: ScrollProbe.self) { g in
                    ScrollProbe(y: g.contentOffset.y + g.contentInsets.top,
                                room: g.contentSize.height - g.containerSize.height)
                } action: { old, new in
                    // الصفحة القصيرة (لا قسمَ مفتوح) لا تُخفي شيئًا: كان الإخفاء يغيّر مساحتها فيردّها فيُظهر — فتتلقلق
                    guard new.room > 160 else { if chromeHidden { withAnimation(.smooth(duration: 0.3)) { chromeHidden = false } }; return }
                    // وبعد كلّ تبدّلٍ مهلةٌ قصيرة: تغيّرُ المساحة نفسُه يحرّك الموضع، فلا يُحسب حركةً من المستخدم
                    guard !searching else { return }   // والكاتب في البحث لا تهرب منه كبسولته
                    guard Date.now.timeIntervalSince(lastToggle) > 0.45 else { return }
                    let d = new.y - old.y
                    let hide: Bool? = new.y < 60 ? false : (d > 6 ? true : (d < -6 ? false : nil))
                    if let hide, hide != chromeHidden {
                        lastToggle = .now
                        withAnimation(.smooth(duration: 0.32)) { chromeHidden = hide }
                    }
                }
            }
            .overlay(alignment: .top) {
                masthead(count: list.count, store: store)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { mastH = $0 }
                    .offset(y: chromeHidden ? -(mastH + 80) : 0)
                    .opacity(chromeHidden ? 0 : 1)
            }
            .toolbar(chromeHidden ? .hidden : .visible, for: .tabBar)
            .navigationDestination(for: CourseRoute.self) { r in
                if let c = store.course(r.code) {
                    CourseView(community: community, course: c, showAccount: $showAccount)
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $showFilter) {
                FilterSheet(store: store, filter: $filter)
                    .presentationDetents([.medium, .large])
                    .presentationBackground { FilterSheetGround() }
                    .presentationCornerRadius(28)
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
            searchCapsule(count: count)
                .padding(.horizontal, 14)
                .choreo(.field, 0)
            if !filter.isEmpty && filter.activeCount > 0 { activeFilters(store).choreo(.chips, 1) }
        }
        .padding(.top, Live.num("mast.top", 18))     // الكبسولة أنزل قليلًا عن حافّة الشاشة
        .padding(.bottom, 8)
    }

    private func searchCapsule(count: Int) -> some View {
        let results: String = L10n.current == .ar ? "\(count) نتيجة" : "\(count) results"
        let countText: String = filter.isEmpty ? ArabicPlural.courses(count) : results
        return HStack(spacing: 10) {
            if !searching {
                SpaceSwitcher(title: community.brand.now, markSize: 22, titleSize: 17)
                    .transition(.asymmetric(
                        insertion: .scale(scale: 0.6, anchor: .leading).combined(with: .opacity).combined(with: .offset(x: dir == .rightToLeft ? 24 : -24)),
                        removal: .scale(scale: 0.5, anchor: .leading).combined(with: .opacity).combined(with: .offset(x: dir == .rightToLeft ? 30 : -30))))
                Capsule().fill(theme.border).frame(width: 1, height: 22)
                    .transition(.opacity)
            }
            // أيقونة البحث وعدد المواد معًا، بلا عبارةٍ دالّة — والحقل بعدهما يملأ الباقي
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").font(.system(size: 16, weight: .medium)).foregroundStyle(theme.inkSoft)
                Text(countText)
                    .font(.plex(.caption, weight: .bold)).monospacedDigit().foregroundStyle(theme.inkSoft)
                    .lineLimit(1).fixedSize()
            }
            .contentShape(Rectangle())
            .onTapGesture { searching = true }
            TextField("", text: $filter.query)
                .font(.plex(size: 16, weight: .medium))
                .autocorrectionDisabled()
                .textInputAutocapitalization(.characters)
                .focused($searching)
                .submitLabel(.search)
                .fieldAlignment()
                .frame(maxWidth: .infinity)
                .accessibilityLabel(L("ابحث عن مادة", "Search courses"))
            if searching {
                Button { filter.query = ""; searching = false } label: {
                    Image(systemName: "xmark.circle.fill").font(.system(size: 17)).foregroundStyle(theme.inkSoft)
                }
                .buttonStyle(.plain)
                .transition(.scale.combined(with: .opacity))
                .accessibilityLabel(L("إلغاء البحث", "Cancel search"))
            } else {
                Button { showFilter = true } label: {
                    ZStack(alignment: .topTrailing) {
                        Image(systemName: "line.3.horizontal.decrease").font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(theme.isDark ? theme.accentA : theme.gold)
                            .frame(width: 34, height: 34)
                        if filter.activeCount > 0 {
                            Text(verbatim: "\(filter.activeCount)").font(.plex(size: 10, weight: .bold)).foregroundStyle(theme.onAccent)
                                .frame(width: 16, height: 16).background(Circle().fill(theme.pill))
                        }
                    }
                }
                .buttonStyle(.plain)
                .transition(.scale.combined(with: .opacity))
                .accessibilityLabel(L("تصنيفات", "Filters"))
            }
        }
        .padding(.leading, 16).padding(.trailing, 10)
        .frame(height: 54)
        .modifier(CapsuleSkinModifier(skin: skin.wrappedValue))
        .animation(.spring(response: 0.42, dampingFraction: 0.82), value: searching)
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
                        HourStrip(options: store.hourOptions,
                                  count: { h in store.facetCount(filter, .hours) { $0.hours = [h] } },
                                  isOn: { filter.hours.contains($0) },
                                  toggle: { h in if filter.hours.contains(h) { filter.hours.remove(h) } else { filter.hours.insert(h) } })
                    }
                    group(L("البرنامج", "Programme")) {
                        FlowChips(ProgramLevel.allCases.map { l -> FlowChips.Item in
                            (l.label.now, store.facetCount(filter, .level) { $0.level = l; $0.major = nil }, filter.level == l,
                             { filter.level = (filter.level == l ? nil : l); filter.major = nil })
                        })
                    }
                    if let level = filter.level, level != .pyp {
                        group(L("التخصص", "Major")) {
                            TextField(L("ابحث…", "Search…"), text: $majorQuery).fieldAlignment().font(.plex(.subheadline)).fieldAlignment()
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
            .scrollContentBackground(.hidden)
            .background(Color.clear)
            .navigationTitle(L("تصنيفات", "Filters"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.hidden, for: .navigationBar)
            .tint(theme.isDark ? theme.accentA : theme.tint)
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
            HStack(spacing: 7) {
                Capsule().fill(theme.pill).frame(width: 3, height: 14)
                Text(title).font(.plex(.subheadline, weight: .bold)).foregroundStyle(theme.ink)
            }
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// أرض ورقة التصنيفات بجلد المجتمع: سطحه، وفي أعلاها مسحةٌ من لون علامته
private struct FilterSheetGround: View {
    @Environment(\.theme) private var theme
    var body: some View {
        ZStack(alignment: .top) {
            theme.surface
            LinearGradient(colors: [theme.mark.opacity(theme.isDark ? 0.14 : 0.10), .clear], startPoint: .top, endPoint: .bottom)
                .frame(height: 160)
        }
        .ignoresSafeArea()
    }
}

/// الساعات على خطٍّ واحد: خاناتٌ متساوية، الرقم كبيرًا وعدد موادّه تحته
private struct HourStrip: View {
    @Environment(\.theme) private var theme
    let options: [Int]
    let count: (Int) -> Int
    let isOn: (Int) -> Bool
    let toggle: (Int) -> Void

    var body: some View {
        HStack(spacing: 6) {
            ForEach(options, id: \.self) { h in
                let n = count(h), on = isOn(h)
                Button { withAnimation(Motion.micro) { toggle(h) } } label: {
                    VStack(spacing: 1) {
                        Text("\(h)").font(.digits(size: 19)).monospacedDigit()
                        Text("\(n)").font(.plex(size: 9.5, weight: .semibold)).monospacedDigit().opacity(0.65)
                    }
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .foregroundStyle(on ? theme.onAccent : theme.ink)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(on ? AnyShapeStyle(theme.pill) : AnyShapeStyle(theme.ink.opacity(0.07))))
                }
                .buttonStyle(.plain)
                .disabled(n == 0 && !on)
                .opacity(n == 0 && !on ? 0.4 : 1)
                .accessibilityLabel(L("\(h) ساعات، \(n) مادة", "\(h) hours, \(n) courses"))
            }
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

/// موضع التمرير وفُسحة الصفحة (كم تزيد على الشاشة)
private struct ScrollProbe: Equatable {
    var y: CGFloat
    var room: CGFloat
}

// MARK: - تجربة جلد الكبسولة العلوية

/// اقتراحات لجلد كبسولة الترويسة — تُختار من تحت الكتب وتُحفظ
enum CapsuleSkin: String, CaseIterable, Identifiable {
    case glass, tinted, solid, outline, goldEdge, deep, floating
    var id: String { rawValue }
    var title: L10n.Pair {
        switch self {
        case .glass: .init("زجاج", "Glass")
        case .tinted: .init("زجاج ملوّن", "Tinted glass")
        case .solid: .init("صلب", "Solid")
        case .outline: .init("إطار", "Outline")
        case .goldEdge: .init("حافّة ذهبية", "Gold edge")
        case .deep: .init("عميق", "Deep")
        case .floating: .init("طافٍ", "Floating")
        }
    }
}

struct CapsuleSkinModifier: ViewModifier {
    @Environment(\.theme) private var theme
    let skin: CapsuleSkin
    func body(content: Content) -> some View {
        let shape = Capsule()
        switch skin {
        case .glass:
            content.glass(shape)
        case .tinted:
            content
                .background(shape.fill(.ultraThinMaterial))
                .background(shape.fill(theme.mark.opacity(theme.isDark ? 0.16 : 0.12)))
                .overlay(shape.strokeBorder(theme.mark.opacity(0.28), lineWidth: 1))
        case .solid:
            content
                .background(shape.fill(theme.surface))
                .overlay(shape.strokeBorder(theme.border, lineWidth: 1))
        case .outline:
            content
                .overlay(shape.strokeBorder(theme.ink.opacity(0.22), lineWidth: 1.5))
        case .goldEdge:
            content
                .background(shape.fill(.ultraThinMaterial))
                .overlay(shape.strokeBorder(theme.pill, lineWidth: 1.5))
        case .deep:
            content
                .background(shape.fill(Color.black.opacity(theme.isDark ? 0.35 : 0.06)))
                .overlay(shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.14), .clear], startPoint: .top, endPoint: .bottom), lineWidth: 1))
                .overlay(shape.inset(by: 1).stroke(Color.black.opacity(0.25), lineWidth: 1).blur(radius: 1).offset(y: 1).mask(shape))
        case .floating:
            content
                .background(shape.fill(theme.surface))
                .shadow(color: .black.opacity(theme.isDark ? 0.5 : 0.16), radius: 18, y: 8)
        }
    }
}

/// قائمة الاقتراحات تحت الكتب
struct CapsuleSkinPicker: View {
    @Environment(\.theme) private var theme
    @Binding var skin: CapsuleSkin
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L("جلد الكبسولة العلوية — جرّب", "Top capsule skin — try one"))
                .font(.plex(.caption, weight: .bold)).foregroundStyle(theme.inkSoft)
                .padding(.horizontal, 20)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(CapsuleSkin.allCases) { k in
                        Chip(title: k.title.now, selected: skin == k) { withAnimation(.smooth(duration: 0.3)) { skin = k } }
                    }
                }
                .padding(.horizontal, 16)
            }
        }
        .padding(.vertical, 6)
    }
}
