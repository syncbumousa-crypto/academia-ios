import SwiftUI

/// نافذة المادة: شريط الأقسام (باب «المجموعات» ثم المادة · الدكاترة · الغياب · الدرجات · المصادر · «الميدان»)
/// وتحته مساهمات القسم المختار. كلّ الأزرار موسّعة من البداية (أيقونة واسم ووجوه)، والمختار بلونه وخطّه.
struct CourseSections: View {
    @Environment(AppModel.self) private var model
    @Environment(\.layoutDirection) private var dir
    @Environment(\.theme) private var theme
    let community: Community
    let course: Course
    var inline: Bool
    @Binding var showAccount: Bool
    /// النشاط المختار من الخارج (حزمة الكتابين في البكرة) — حينها لا شريطَ اختيار هنا
    var labChoice: Binding<Bool>? = nil

    @State private var selected: CourseTab? = nil
    @State private var lab = false
    @State private var showGroups = false
    @State private var sort: CourseStore.Sort = .best
    @State private var composing: CourseTab? = nil
    @State private var editingPack = false
    @Namespace private var ns

    private var isLab: Bool { labChoice?.wrappedValue ?? lab }
    private var store: CourseStore { CourseStoreCache.shared.store(community, course.key(lab: isLab)) }
    private var tabs: [CourseTab] { CourseTab.allCases.filter { !(community.hidesAbsence && $0 == .abs) && !Live.hidden("tab.\($0.rawValue)") } }
    private var me: String? { model.session.uid }

    var body: some View {
        VStack(spacing: 12) {
            if course.lab && labChoice == nil {
                Picker("", selection: $lab) {
                    Text(L("محاضرة", "Lecture")).tag(false)
                    Text(L("معمل", "Lab")).tag(true)
                }
                .pickerStyle(.segmented)
                .frame(width: 200)
            }
            // الشريط والخطّ تحته قطعةٌ واحدة: «الميدان» يقف على الخطّ متّصلًا به
            VStack(spacing: 0) {
                strip
                Rectangle().fill(theme.border).frame(height: 1)
            }
            content
        }
        .task(id: course.key(lab: isLab)) { await store.load() }
        .sheet(isPresented: $showGroups) {
            GroupsSheet(community: community, course: course, showAccount: $showAccount)
                .presentationDetents([.medium, .large])
                .themed(.community(community))
        }
        .fullScreenCover(isPresented: $editingPack) {
            PackEditorView(community: community, course: course, store: store, me: me)
                .themed(.community(community))
        }
        .sheet(item: $composing) { tab in
            ContributeSheet(community: community, course: course, tab: tab, store: store)
                .themed(.community(community))
        }
    }

    // MARK: الشريط

    private var strip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .bottom, spacing: 8) {
                Button { showGroups = true } label: {
                    SiteIcon(name: "groups", size: 19)
                        .foregroundStyle(theme.tintText)
                        .frame(width: 40, height: 40)
                        .glass(Circle())
                }
                .buttonStyle(.plain)
                .padding(.bottom, 24)
                .accessibilityLabel(L("المجموعات", "Groups"))

                ForEach(tabs) { t in tabButton(t) }
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
        }
    }

    private func tabButton(_ t: CourseTab) -> some View {
        let on = selected == t
        let faces = store.faces(t, me: me)
        return Button {
            withAnimation(Motion.morph) { selected = on ? nil : t }
        } label: {
            // الأيقونة فوق الاسم والوجوه تحتهما (كأقسام الموقع)
            VStack(spacing: 4) {
                if t == .maydan {
                    MaydanGlyph(active: on)
                } else {
                    SiteIcon(name: t.siteIcon, filled: on, size: 20)
                        .foregroundStyle(Theme.color(t))
                }
                Text(t.title(community).now).font(.plex(.caption, weight: on ? .bold : .semibold))
                    .foregroundStyle(on ? theme.ink : theme.inkSoft).lineLimit(1)
                // وجوه المساهمين تحت الأيقونة والاسم في كلّ قسم (ومكانها محفوظٌ وإن خلت، فتصطفّ الأسماء)
                if faces.isEmpty { Color.clear.frame(height: 14) } else { FacesStack(faces: faces, size: 14) }
            }
            .padding(.horizontal, 12)
            .frame(minWidth: 64)
            .frame(height: t == .maydan ? 92 : 84)
            .padding(.bottom, 2)
            .background {
                // «الميدان» لسانٌ مدوَّر الأعلى نازلٌ إلى الخطّ (كالموقع)، وسائر الأقسام بطاقاتٌ فوقه
                // كلّ قسمٍ لسانٌ مدوَّر الأعلى نازلٌ إلى الخطّ، و«الميدان» أبرزُها لونًا
                UnevenRoundedRectangle(cornerRadii: .init(topLeading: 16, bottomLeading: 0, bottomTrailing: 0, topTrailing: 16),
                                       style: .continuous)
                    .fill(on ? Theme.color(t).opacity(theme.isDark ? 0.18 : 0.16)
                             : (t == .maydan ? Theme.color(t).opacity(theme.isDark ? 0.12 : 0.13) : theme.ink.opacity(0.05)))
                    .overlay(alignment: .bottom) {
                        if on { Capsule().fill(Theme.color(t)).frame(height: 3).padding(.horizontal, 12).matchedGeometryEffect(id: "ul", in: ns) }
                    }
            }
        }
        .buttonStyle(.plain)
        .overlay(alignment: dir == .rightToLeft ? .topTrailing : .topLeading) {
            // شارة «دورات» على زاوية «الميدان» العليا اليسرى
            if t == .maydan {
                Text(L("دورات", "Courses")).font(.plex(size: 9, weight: .bold)).foregroundStyle(theme.onAccent)
                    .padding(.horizontal, 6).frame(height: 15).background(Capsule().fill(theme.pill))
                    .shadow(color: .black.opacity(0.25), radius: 2, y: 1)
                    .rotationEffect(.degrees(-12))
                    .offset(x: -8, y: -7)
                    .allowsHitTesting(false)
            }
        }
        .accessibilityLabel(t.title(community).now)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    static func symbol(_ t: CourseTab, filled: Bool) -> String {
        let base: String = switch t {
        case .info: "book"
        case .doc: "person.crop.rectangle"
        case .abs: "door.left.hand.closed"
        case .grade: "chart.bar"
        case .src: "folder"
        case .maydan: "square.stack"
        }
        if t == .abs { return filled ? "door.left.hand.open" : base }
        return filled ? base + ".fill" : base
    }

    // MARK: المحتوى

    @ViewBuilder private var content: some View {
        if let tab = selected {
            let posts = store.posts(for: tab, me: me, sort: sort)
            VStack(spacing: 12) {
                sortBar(tab, count: posts.count)
                if !store.loaded && store.loading {
                    SkeletonRows(count: 3).padding(.horizontal, 20)
                } else if tab == .doc {
                    DoctorsList(store: store, course: course, sort: sort)
                } else if posts.isEmpty {
                    EmptyHint(symbol: "sparkles", title: L("لا مشاركات بعد — كن أول من يشارك علمه", "No contributions yet — be the first to share"),
                              action: (L("ساهم", "Contribute"), { contribute(tab) }))
                } else {
                    LazyVStack(spacing: 12) {
                        ForEach(posts) { p in
                            PostCard(post: p, store: store, course: course, community: community, showAccount: $showAccount)
                        }
                    }
                    .padding(.horizontal, 14)
                }
                if let e = store.error, !store.loaded {
                    Text(e).font(.plex(.footnote)).foregroundStyle(Theme.danger)
                }
            }
        } else {
            PickHint(text: L("اختر قسمًا من فوق لتظهر مساهماته", "Pick a section above to see its contributions"))
                .padding(.top, 8)
        }
    }

    private func sortBar(_ tab: CourseTab, count: Int) -> some View {
        HStack(spacing: 10) {
            Text(ArabicPlural.contributions(tab == .doc ? store.doctors.count : count))
                .font(.plex(.footnote, weight: .bold)).foregroundStyle(theme.inkSoft)
            Menu {
                Picker("", selection: $sort) { ForEach(CourseStore.Sort.allCases) { Text($0.label.now).tag($0) } }
            } label: {
                HStack(spacing: 4) { Image(systemName: "line.3.horizontal"); Text(sort.label.now) }
                    .font(.plex(.caption, weight: .bold)).foregroundStyle(theme.ink)
                    .padding(.horizontal, 10).frame(height: 30).background(Capsule().fill(theme.ink.opacity(0.06)))
            }
            Spacer()
            let mine = tab != .maydan && tab.sections.contains { store.mine($0, me: me) != nil }
            Button { contribute(tab) } label: {
                HStack(spacing: 4) { Image(systemName: "plus"); Text(L("ساهم", "Contribute")) }
                    .font(.plex(.caption, weight: .bold))
                    .padding(.horizontal, 12).frame(height: 32)
                    .background(Capsule().fill(theme.isDark ? AnyShapeStyle(theme.pill) : AnyShapeStyle(Theme.sunPlus)))
                    .foregroundStyle(theme.onAccent)
            }
            .buttonStyle(.plain)
            .disabled(mine)
            .opacity(mine ? 0.45 : 1)
            .accessibilityHint(mine ? L("لديك مساهمة بالفعل", "You already have a contribution") : "")
        }
        .padding(.horizontal, 16)
    }

    private func contribute(_ tab: CourseTab) {
        guard model.session.isSignedIn else { showAccount = true; return }
        if tab == .maydan { editingPack = true } else { composing = tab }
    }
}

/// كبسولة «الميدان»: أربع خلايا صغيرة (شروح · مراجع · ملخصات · بنوك)
struct MaydanGlyph: View {
    @Environment(\.theme) private var theme
    var active: Bool
    var body: some View {
        HStack(spacing: 3) {
            ForEach(PackArea.allCases.reversed()) { a in
                SiteIcon(name: a.siteIcon, filled: active, size: 12)
                    .foregroundStyle(Theme.color(a))
                    .frame(width: 20, height: 22)
                    .background(RoundedRectangle(cornerRadius: 5).fill(Theme.color(a).opacity(0.16)))
            }
        }
        .accessibilityHidden(true)
    }
}

/// المادة بشاشةٍ كاملة: الكتاب بطلًا في الأعلى ثم الأقسام
struct CourseView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    let community: Community
    let course: Course
    @Binding var showAccount: Bool

    var body: some View {
        let cat = model.catalog(community)
        ZStack {
            ScreenBackground()
            ScrollView {
                VStack(spacing: 16) {
                    HStack {
                        Button { dismiss() } label: {
                            Image(systemName: "chevron.backward").font(.system(size: 16, weight: .bold)).foregroundStyle(theme.ink)
                                .frame(width: 40, height: 40).glass(Circle())
                        }
                        .accessibilityLabel(L("رجوع", "Back"))
                        Spacer()
                    }
                    .padding(.horizontal, 16)
                    HStack(alignment: .center, spacing: 18) {
                        BookCover(course: course, imageURL: cat.coverURL(course.code), width: 110, tilt: 18)
                        VStack(alignment: .leading, spacing: 6) {
                            Text(course.displayName).font(.plex(.title)).foregroundStyle(theme.ink)
                            Text(course.code).font(.plex(.subheadline, weight: .semibold)).foregroundStyle(theme.inkSoft)
                            if let f = course.full { Text(f).font(.plex(.footnote, weight: .medium)).foregroundStyle(theme.inkSoft).lineLimit(3) }
                            Text("\(course.h) " + L("ساعات", "credit hours")).font(.plex(.caption, weight: .bold))
                                .padding(.horizontal, 10).frame(height: 24).background(Capsule().fill(theme.tint.opacity(0.18))).foregroundStyle(theme.ink)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 20)
                    CourseSections(community: community, course: course, inline: false, showAccount: $showAccount)
                }
                .padding(.bottom, 40)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
    }
}
