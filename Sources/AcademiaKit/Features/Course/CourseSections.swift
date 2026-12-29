import SwiftUI

/// نافذة المادة: شريط الأقسام (باب «المجموعات» ثم المادة · الدكاترة · الغياب · الدرجات · المصادر · «الميدان»)
/// وتحته مساهمات القسم المختار. كلّ الأزرار موسّعة من البداية (أيقونة واسم ووجوه)، والمختار بلونه وخطّه.
struct CourseSections: View {
    @Environment(AppModel.self) private var model
    @Environment(\.horizontalSizeClass) private var hSize
    @Environment(\.layoutDirection) private var dir
    @Environment(\.theme) private var theme
    let community: Community
    let course: Course
    var inline: Bool
    @Binding var showAccount: Bool
    /// النشاط المختار من الخارج (حزمة الكتابين في البكرة) — حينها لا شريطَ اختيار هنا
    var labChoice: Binding<Bool>? = nil
    /// القسمُ الذي تُفتح عليه (من «مساهماتك» في الحساب)
    var start: CourseTab? = nil

    /// لا حالةَ فارغة: كلّ مادّةٍ تُفتح على «المادة»، وضغطُ القسم المختار لا يغلقه
    @State private var selected: CourseTab? = Rehearsal.tab ?? .info
    @State private var docQuery = ""
    @State private var docTerm: String? = nil
    @State private var docKey: String? = nil
    @State private var showDocFilters = false
    @State private var lab = false
    @State private var showGroups = false
    @State private var sort: CourseStore.Sort = .newest   // كالموقع (‎cmSort‎)
    /// مساهمتي وهي تُكتب: بطاقةٌ في أوّل القائمة
    @State private var draft: EditDraft? = nil
    @State private var pack: MaydanDraft? = nil
    @Namespace private var ns
    /// السائل: البند تحت الإصبع (العدسة تتبعه)، وتمدّد العدسة لحظة انتقالها، ومواضع البنود
    @State private var hover: CourseTab?
    @State private var stretch: CGFloat = 0
    @State private var tabFrames: [CourseTab: CGRect] = [:]
    @State private var started = false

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
            // الآيباد: ألسنةٌ كالموقع، والشريطُ والخطّ تحته قطعةٌ واحدة («الميدان» يقف على الخطّ متّصلًا به). والآيفون: شريطٌ زجاجيّ
            Group {
                if wide {
                    VStack(spacing: 0) {
                        row
                        Rectangle().fill(theme.border).frame(height: 1)
                    }
                } else { glassBarStrip }
            }
            .animation(.smooth(duration: 0.3), value: wide)
            content
        }
        // عرضُ الأقسام عرضُ الصفحة دائمًا: ما اتّسع في قسمٍ (اسمُه في الشريط أو مساهمةٌ فيه) لا يوسّع الصفحة ولا شريط البحث معها
        .frame(minWidth: 0, maxWidth: .infinity)
        .onAppear { if !started { started = true; if let start { selected = start } } }
        .task(id: course.key(lab: isLab)) { await store.load() }
        // زرّ «ساهم» دائرةٌ طافية في زاوية الشاشة — يُعلَن للصفحة التي تحمل هذه الأقسام
        .preference(key: ContributeFabKey.self, value: selected.map { tab in
            // الدكاترة: مساهمةٌ لكلّ دكتور — فلا تخفت إلّا والمحرّرُ مفتوح
            let has = tab.sections.contains { store.mine($0, me: me) != nil }
            let mine = tab == .maydan ? pack != nil : draft != nil || (tab != .doc && has)
            return ContributeFab(id: "\(course.code)|\(tab.rawValue)|\(isLab)", disabled: mine) { contribute(tab) }
        })
        .sheet(isPresented: $showGroups) {
            GroupsSheet(community: community, course: course, showAccount: $showAccount)
                .presentationDetents([.medium, .large])
                .themed(.community(community))
        }
        .sheet(isPresented: $showDocFilters) {
            DoctorFiltersSheet(store: store, sort: $sort, query: $docQuery, term: $docTerm, doctor: $docKey)
                .environment(\.usePostFont, true)
                .presentationDetents([.medium, .large])
                .presentationBackground { FilterSheetGround() }
                .themed(.community(community))
        }
        // تبديل القسم أو المادة يطوي المحرّر، والمسوّدةُ محفوظةٌ في الجهاز ترجع بـ«ساهم»
        .onChange(of: selected) { _, _ in putAway() }
        .onChange(of: course.key(lab: isLab)) { _, _ in putAway() }
    }

    // MARK: الشريط

    private var wide: Bool { hSize == .regular }

    /// زرّ الترتيب: أيقونةٌ وحدها في دائرة، لصق عدد المساهمات
    private var sortGlyph: some View {
        // أيقونة الموقع نفسها (‎SORT_IC‎): سهمٌ نازل وثلاثة أسطرٍ تقصر — ١٨ بلون النصّ الخافت
        Image("ic-sort", bundle: .app).renderingMode(.template).resizable().frame(width: 18, height: 18).foregroundStyle(theme.inkSoft)
            // على الخلفية مباشرةً: بلا دائرةٍ ولا إضاءةِ مرور
            .frame(width: 32, height: 32).contentShape(Rectangle())
    }

    /// الأقسام من «المادة» إلى «المصادر» بهويّةٍ محايدة (حبر الصفحة) كالموقع — و«الميدان» وحده بألوان ساحاته
    private func tabColor(_ t: CourseTab) -> Color { t == .maydan ? Theme.color(t) : theme.ink }

    /// الانتقال السائل: العدسة تتمطّط لحظة انطلاقها ثمّ تنكمش في مكانها الجديد بارتدادةٍ خفيفة
    private func pick(_ t: CourseTab) {
        guard t != selected else { return }
        withAnimation(.spring(response: 0.16, dampingFraction: 0.9)) { stretch = 1 }
        withAnimation(.spring(response: 0.42, dampingFraction: 0.7)) { selected = t }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) {
            withAnimation(.spring(response: 0.38, dampingFraction: 0.5)) { stretch = 0 }
        }
    }

    /// السحب السائل: ضغطةٌ قصيرة ثمّ انزلاقٌ على الأقسام — العدسة تتبع الإصبع، ومع كلّ قسمٍ نبضة، والإفلات يختار.
    /// (ضغطٌ أوّلًا لا سحبٌ فوريّ: فتمرير الصفحة رأسيًّا لا يُختطف)
    private func liquidDrag(_ space: String) -> some Gesture {
        LongPressGesture(minimumDuration: 0.12)
            .sequenced(before: DragGesture(minimumDistance: 0, coordinateSpace: .named(space)))
            .onChanged { v in
                switch v {
                // (لا يُعلَّق شيءٌ بمجرّد الضغط: كان يثبّت الخطّ على القسم القديم إن لم يتبعه سحب)
                case .second(true, let d?):
                    let under = tabFrames.first { $0.value.insetBy(dx: -4, dy: -30).contains(d.location) }?.key
                    if let under, under != hover { withAnimation(.spring(response: 0.3, dampingFraction: 0.68)) { hover = under } }
                default: break
                }
            }
            .onEnded { _ in
                if let h = hover { pick(h) }
                withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) { hover = nil }
            }
    }

    private func trackTab(_ t: CourseTab, _ space: String) -> some View {
        Color.clear.onGeometryChange(for: CGRect.self) { $0.frame(in: .named(space)) } action: { tabFrames[t] = $0 }
    }

    private func icon(_ t: CourseTab, on: Bool, size: CGFloat) -> some View {
        Group {
            if t == .maydan { Image(systemName: on ? "square.grid.2x2.fill" : "square.grid.2x2").font(.system(size: size * 0.85, weight: .semibold)) }
            else { SiteIcon(name: t.siteIcon, filled: on, size: size) }
        }
        .foregroundStyle(tabColor(t))
    }
    private var groupsDoor: some View {
        Button { showGroups = true } label: {
            SiteIcon(name: "groups", size: 18).foregroundStyle(theme.tintText)
                .frame(width: 40, height: 40).glass(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(L("المجموعات", "Groups"))
    }

    /// الآيفون: شريطٌ زجاجيّ: أيقوناتٌ في كبسولة، والمختار تنزلق خلفه حبّةٌ ويظهر اسمه. و«الميدان» رزمةُ بطاقاتٍ تنفرد حين يُختار،
    /// واسمُه وبطاقةُ «دورات» جزءٌ منها (‎MaydanMark‎)
    private var glassBarStrip: some View {
        HStack(spacing: 10) {
            if GroupsSheet.shown { groupsDoor }
            HStack(spacing: 2) {
                ForEach(tabs) { t in
                    let on = selected == t, field = t == .maydan
                    let pad: CGFloat = field ? MaydanMark.pad(on) : (on ? 12 : 3)
                    Button { glassPick(t) } label: {
                        HStack(spacing: 5) {
                            if field {
                                MaydanMark(on: on)
                            } else {
                                icon(t, on: on, size: 18)
                                if on { Text(t.title(community).now).font(.plex(.caption, weight: .bold)).foregroundStyle(theme.ink).lineLimit(1).minimumScaleFactor(0.75)
                                    .transition(.opacity.combined(with: .scale(scale: 0.8))) }
                            }
                        }
                        .padding(.horizontal, pad).frame(height: 38)
                        // غيرُ المختار يتقاسم ما بقي، فيضيق قليلًا إذا طال اسمُ المختار («الغياب والتأخير») بدل أن يخرج الشريط عن الشاشة
                        .frame(maxWidth: on || field ? nil : .infinity)
                        .contentShape(Rectangle())
                        .background {
                            if on { Capsule().fill(tabColor(t).opacity(0.24)).matchedGeometryEffect(id: "gb", in: ns) }
                        }
                    }
                    .buttonStyle(.plain)
                    .layoutPriority(on || field ? 1 : 0)
                    .accessibilityLabel(field ? L("الميدان، وفيه دورات", "Maydan, with courses") : t.title(community).now)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            .padding(4)
            .modifier(FloatingGlassCapsule())
        }
        .padding(.horizontal, 14).padding(.vertical, 4)
    }

    /// تحوّلُ «الميدان» أكبرُ من تبديل أيقونة، فيأخذ مهلةً أطول قليلًا
    private func glassPick(_ t: CourseTab) {
        let a: Animation = t == .maydan || selected == .maydan ? .smooth(duration: 0.42) : Motion.morph
        withAnimation(a) { selected = t }
    }

    /// الآيباد: الأقسام تأخذ راحتها وتتوزّع على عرض الصفحة كلّه كالموقع على الحاسب
    private var row: some View {
        HStack(alignment: .bottom, spacing: 12) {
            if GroupsSheet.shown {
                Button { showGroups = true } label: {
                    SiteIcon(name: "groups", size: 22)
                        .foregroundStyle(theme.tintText)
                        .frame(width: 52, height: 52)
                        .glass(Circle())
                }
                .buttonStyle(.plain)
                .padding(.bottom, 22)
                .accessibilityLabel(L("المجموعات", "Groups"))
            }

            ForEach(tabs) { t in tabButton(t) }
        }
        .coordinateSpace(name: "tongues")
        .onChange(of: selected) { _, _ in hover = nil }
        .simultaneousGesture(liquidDrag("tongues"))
        .sensoryFeedback(.selection, trigger: hover)
        .sensoryFeedback(.impact(weight: .light), trigger: selected)
        .padding(.horizontal, 24)
        .padding(.top, 10)
    }

    private func tabButton(_ t: CourseTab) -> some View {
        let on = selected == t
        let lit = (hover ?? selected) == t       // المضيء: تحت الإصبع إن وُجد، وإلا المختار
        let field = t == .maydan
        return Button { pick(t) } label: {
            tabFace(t, on: on)
                .padding(.horizontal, field ? 14 : 6)
                .frame(maxWidth: field ? nil : .infinity)
                .frame(height: Live.num("tabs.heightWide", 86))
                .background(trackTab(t, "tongues"))
                .background {
                    tongue(t, lit: lit)
                        .overlay(alignment: .bottom) {
                            // الخطّ ينزلق تحت المختار (ويتبع الإصبع حين يُسحب على الأقسام)
                            if lit { Capsule().fill(tabColor(t)).frame(height: 3).padding(.horizontal, 12)
                                .scaleEffect(x: 1 + stretch * 0.4, y: 1 + stretch * 0.3)
                                .matchedGeometryEffect(id: "ul", in: ns) }
                        }
                }
        }
        .buttonStyle(.plain)
        .overlay(alignment: dir == .rightToLeft ? .topTrailing : .topLeading) {
            // بطاقة «دورات» معلّقةٌ على زاوية «الميدان» العليا اليسرى بصريًّا، مائلةً إلى اليسار (كـ`.cm-mf__bdg`)
            if field {
                CoursesTag().offset(x: -14, y: -8)
                    .environment(\.layoutDirection, .leftToRight)   // الإزاحة يسارًا في اللغتين
                    .allowsHitTesting(false)
            }
        }
        .accessibilityLabel(t.title(community).now)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    /// الأيقونة فوق الاسم والوجوه تحتهما (كأقسام الموقع)؛ و«الميدان» إطارُ ساحاته واسمه محفورٌ في حافّته
    private func tabFace(_ t: CourseTab, on: Bool) -> some View {
        let faces = store.faces(t, me: me)
        return VStack(spacing: 3) {
            if t == .maydan {
                MaydanGlyph(active: on)
            } else {
                SiteIcon(name: t.siteIcon, filled: on, size: 24)
                    .foregroundStyle(tabColor(t))
                    .frame(height: 26)
                Text(t.title(community).now).font(.plex(.footnote, weight: on ? .bold : .semibold))
                    .foregroundStyle(on ? theme.ink : theme.inkSoft).lineLimit(1).minimumScaleFactor(0.8)
            }
            // وجوه المساهمين تحت كلّ قسم (ومكانها محفوظٌ وإن خلت، فتصطفّ الأقسام)
            Group {
                if faces.isEmpty { Color.clear } else { FacesStack(faces: faces, size: 20) }
            }
            .frame(height: 22)
        }
    }

    /// الأقسام الخمسة على الخلفية مباشرةً بلا شكل، و«الميدان» وحده بلسانه: زواياه زجاجيّة، ويرتفع حين يُلمس بلا ضوء
    @ViewBuilder private func tongue(_ t: CourseTab, lit: Bool) -> some View {
        if t == .maydan {
            let shape = UnevenRoundedRectangle(cornerRadii: .init(topLeading: 16, bottomLeading: 0, bottomTrailing: 0, topTrailing: 16), style: .continuous)
            shape.fill(tabColor(t).opacity(theme.isDark ? 0.12 : 0.13))
                .overlay(LiquidRim(shape: shape, dark: theme.isDark, strong: false))
                .scaleEffect(lit ? 1.03 : 1, anchor: .bottom)
                .shadow(color: .black.opacity(lit ? 0.16 : 0), radius: 6, y: -1)
                .animation(.easeOut(duration: 0.25), value: lit)
        } else { Color.clear }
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
        if selected == .maydan {
            maydan
        } else if let tab = selected {
            let posts = store.posts(for: tab, me: me, sort: sort)
            VStack(spacing: 12) {
                sortBar(tab, count: posts.count)
                if !store.loaded && store.loading {
                    SkeletonRows(count: 3).padding(.horizontal, 20)
                } else if tab == .doc {
                    editor(tab)
                    DoctorsList(store: store, course: course, sort: sort, query: $docQuery, term: $docTerm, doctor: $docKey, showAccount: $showAccount,
                                editing: draft.map { DoctorEntry.key($0.text("n")) }, onEdit: { edit(.doc, doctor: $0) })
                } else if posts.isEmpty && draft == nil {
                    EmptyHint(symbol: "sparkles", title: L("لا مشاركات بعد — كن أول من يشارك علمه", "No contributions yet — be the first to share"),
                              action: (L("ساهم", "Contribute"), { contribute(tab) }))
                } else {
                    editor(tab)
                    LazyVStack(spacing: 12) {
                        ForEach(posts.filter { $0.id != draft?.postID }) { p in
                            PostCard(post: p, store: store, course: course, community: community, showAccount: $showAccount, onEdit: { edit(tab, post: p) })
                        }
                    }
                    .padding(.horizontal, 14)
                }
                if let e = store.error, !store.loaded {
                    Text(e).font(.plex(.footnote)).foregroundStyle(Theme.danger)
                }
            }
        } else {
            idleState
        }
    }

    // MARK: «الميدان» — مساهمةٌ لكلّ كاتب، تنفتح في مكانها ألواحًا كالكمبيوتر

    private var maydan: some View {
        let all = store.maydan(me: me, sort: sort)
        let xs = pack == nil ? all : all.filter { $0.post.uid != me }
        return VStack(spacing: 12) {
            sortBar(.maydan, count: all.count)
            if let pack {
                MaydanEditor(draft: pack, store: store, course: course, community: community, showAccount: $showAccount)
                    .id(ObjectIdentifier(pack))
                    .padding(.horizontal, 14)
                    .transition(.opacity)
            }
            if !store.loaded && store.loading && xs.isEmpty {
                SkeletonRows(count: 3).padding(.horizontal, 20)
            } else if xs.isEmpty {
                if pack == nil {
                    EmptyHint(symbol: "sparkles", title: L("لا مشاركات بعد — كن أول من يشارك علمه", "No contributions yet — be the first to share"),
                              action: (L("ساهم", "Contribute"), { contribute(.maydan) }))
                }
            } else {
                LazyVStack(spacing: hSize == .compact ? 14 : 8) {
                    ForEach(xs) { e in
                        MaydanEntryView(entry: e, store: store, course: course, community: community, showAccount: $showAccount, onEdit: { contribute(.maydan) })
                    }
                }
                .padding(.horizontal, 14)
            }
            if let e = store.error, !store.loaded {
                Text(e).font(.plex(.footnote)).foregroundStyle(Theme.danger)
            }
        }
    }

    /// قبل اختيار قسم: تُفتح «المادة» وحدَها
    private var idleState: some View {
        Color.clear.frame(height: 1)
            .onAppear { if selected == nil { withAnimation(Motion.morph) { selected = .info } } }
    }

    private func sortBar(_ tab: CourseTab, count: Int) -> some View {
        HStack(spacing: 10) {
            // كالموقع (‎cmSortBar‎): «العدد + مساهمة» دائمًا — العددُ أعرض بحبرٍ أقوى، والكلمةُ خافتة
            let n = tab == .doc ? DoctorsList.entries(store, sort: sort, query: docQuery, term: docTerm, doctor: docKey).count : count
            (Text(verbatim: "\(n)").font(.plex(.footnote, weight: .heavy)).foregroundStyle(theme.ink)
             + Text(verbatim: " " + L("مساهمة", "contributions")).font(.plex(.footnote, weight: .semibold)).foregroundStyle(theme.inkSoft))
            if tab == .doc {
                // الدكاترة: الترتيب والترم والبحث كلّها في ورقة فلاترٍ من تحت (كفلاتر المواد)
                let on = (docTerm != nil ? 1 : 0) + (docQuery.isEmpty ? 0 : 1) + (docKey != nil ? 1 : 0)
                Button { showDocFilters = true } label: {
                    sortGlyph
                        .overlay(alignment: .topTrailing) {
                            if on > 0 {
                                Text(verbatim: "\(on)").font(.plex(size: 9, weight: .bold)).foregroundStyle(theme.onAccent)
                                    .frame(width: 15, height: 15).background(Circle().fill(theme.pill)).offset(x: 4, y: -4)
                            }
                        }
                }
                .buttonStyle(.plain)
                .hoverEffectDisabled()
                .accessibilityLabel(L("الترتيب والفلاتر", "Sort & filters"))
            } else {
                Menu {
                    Picker("", selection: $sort) { ForEach(CourseStore.Sort.allCases) { Text($0.label.now).tag($0) } }
                } label: {
                    sortGlyph
                }
                .menuStyle(.button)
                .buttonStyle(.plain)
                .hoverEffectDisabled()
                .accessibilityLabel(L("الترتيب: \(sort.label.now)", "Sort: \(sort.label.now)"))
            }
            Spacer()
        }
        .padding(.horizontal, 16)
    }

    private func contribute(_ tab: CourseTab) {
        guard model.session.isSignedIn else { showAccount = true; return }
        if tab == .maydan { compose() } else { edit(tab) }
    }

    /// يفتح مساهمتي في «الميدان» للكتابة في مكانها — القائمةَ أو جديدة
    private func compose() {
        guard pack == nil, let user = model.session.user else { return }
        let mine = store.maydan(me: me, sort: sort).first { $0.post.uid != nil && $0.post.uid == me }
        let d = MaydanDraft(entry: mine, user: user, code: course.code, key: course.key(lab: isLab), community: community)
        d.close = { [weak d] in
            // والجديدةُ بمعرّفها بعد أن نُشرت
            if let d, let id = mine?.id ?? store.mine(.cards, me: me)?.id ?? store.mine(.videos, me: me)?.id { MaydanStates.shared.hand(d.state, to: id) }
            withAnimation(Motion.morph) { pack = nil }
        }
        withAnimation(Motion.morph) { pack = d }
    }

    @ViewBuilder private func editor(_ tab: CourseTab) -> some View {
        if let draft, draft.tab == tab {
            EditCard(draft: draft, store: store) { withAnimation(Motion.morph) { self.draft = nil } }
                .id(ObjectIdentifier(draft))
                .padding(.horizontal, 14)
                .zIndex(20)
                .transition(.opacity)
        }
    }

    /// يفتح المحرّر: مساهمتي إن كانت، وإلّا جديدة. وفي الدكاترة: عن الدكتور المطلوب، أو المُصفّى، أو أوّلِ من لم أكتب عنه
    private func edit(_ tab: CourseTab, post: Post? = nil, doctor: DoctorGroup? = nil) {
        guard tab != .maydan, let me else { return }
        let mine = post ?? tab.sections.compactMap { store.mine($0, me: me) }.first
        let d = EditDraft(tab: tab, sec: mine?.section ?? tab.sections.first ?? .info, post: mine, course: course.key(lab: isLab), community: community)
        if tab == .doc {
            let wrote = Set((mine?.data?["docs"]?.array ?? []).compactMap { $0["n"]?.string ?? $0["name"]?.string })
            d.rememberSaved(Array(wrote))
            let keys = Set(wrote.map { DoctorEntry.key($0) })
            let all = store.teachers
            if let g = doctor ?? all.first(where: { $0.key == docKey }) ?? all.first(where: { !keys.contains($0.key) }) ?? all.first {
                if doctor != nil || docKey != nil || d.text("n").isEmpty || keys.contains(DoctorEntry.key(d.text("n"))) { d.pick(g) }
            }
        }
        withAnimation(Motion.morph) { draft = d }
    }

    private func putAway() {
        if let p = pack { if !p.canFinish { p.forget() }; pack = nil }
        guard let d = draft else { return }
        if !d.canFinish { d.forget() }
        draft = nil
    }
}

/// كبسولة «الميدان»: أربع خلايا صغيرة (شروح · مراجع · ملخصات · بنوك)
struct MaydanGlyph: View {
    @Environment(\.theme) private var theme
    var active: Bool
    @State private var nameW: CGFloat = 50

    private static let order: [PackArea] = [.videos, .references, .summary, .bank]

    var body: some View {
        let line = theme.ink.opacity(0.16)
        VStack(spacing: 0) {
            // الساحات الأربع بينها فواصل رفيعة
            HStack(spacing: 0) {
                ForEach(Array(Self.order.enumerated()), id: \.offset) { k, a in
                    if k > 0 { Capsule().fill(theme.ink.opacity(0.22)).frame(width: 2, height: 14).frame(width: 5) }
                    VStack(spacing: 2) {
                        SiteIcon(name: a.siteIcon, filled: active, size: 14)
                        // الإنجليزيّةُ أطول: تصغر حتّى تسعها خانتُها ولا تركب على جارتها
                        Text(a.title.now).font(.plex(size: 8.5, weight: .bold)).lineLimit(1).minimumScaleFactor(0.6).fixedSize(horizontal: L10n.current == .ar, vertical: false)
                    }
                    .foregroundStyle(theme.isDark ? Theme.color(a) : Theme.color(a).mix(with: Color(hex: 0x14233f), by: 0.32))
                    .padding(.horizontal, a == .summary && L10n.current == .ar ? 8 : 3)
                    .frame(minWidth: 26)
                    .frame(height: 36)
                    .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Theme.color(a).opacity(0.15)))
                }
            }
            .padding(.horizontal, 3).padding(.top, 3).padding(.bottom, 2)
            // والاسم محفورٌ في الحافّة السفلى: الإطار مقفلٌ من فوق، ومفتوحٌ من تحت حيث الاسم
            Text(L("الميدان", "Maydan")).font(.display(size: 14, weight: .bold)).foregroundStyle(theme.ink)
                .fixedSize()
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { nameW = $0 }
                .frame(height: 16)
                .padding(.top, -8)
        }
        .overlay {
            GeometryReader { g in
                let r: CGFloat = 9, y = g.size.height - 8
                Path { p in
                    let gap = (nameW + 10) / 2, mid = g.size.width / 2
                    p.move(to: CGPoint(x: mid - gap, y: y))
                    p.addLine(to: CGPoint(x: r, y: y))
                    p.addQuadCurve(to: CGPoint(x: 0, y: y - r), control: CGPoint(x: 0, y: y))
                    p.addLine(to: CGPoint(x: 0, y: r))
                    p.addQuadCurve(to: CGPoint(x: r, y: 0), control: .zero)
                    p.addLine(to: CGPoint(x: g.size.width - r, y: 0))
                    p.addQuadCurve(to: CGPoint(x: g.size.width, y: r), control: CGPoint(x: g.size.width, y: 0))
                    p.addLine(to: CGPoint(x: g.size.width, y: y - r))
                    p.addQuadCurve(to: CGPoint(x: g.size.width - r, y: y), control: CGPoint(x: g.size.width, y: y))
                    p.addLine(to: CGPoint(x: mid + gap, y: y))
                }
                .stroke(line, style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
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
    var start: CourseTab? = nil
    @State var lab = false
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
                    if course.lab {
                        Picker("", selection: $lab) {
                            Text(L("محاضرة", "Lecture")).tag(false)
                            Text(L("معمل", "Lab")).tag(true)
                        }
                        .pickerStyle(.segmented).frame(width: 200)
                    }
                    CourseSections(community: community, course: course, inline: false, showAccount: $showAccount, labChoice: $lab, start: start)
                }
                .padding(.bottom, PhoneBar.tail)
            }
            .holdsStill()
            .barsFollowScroll()
        }
        .onAppear { model.barsGone = false }
        // رجع منها وهي نازلة: يعود الاسمُ والشريطُ في التي قبلها
        .onDisappear { model.barsGone = false }
        .toolbar(.hidden, for: .navigationBar)
    }
}


/// زرّ «ساهم» الطافي: يعلنه القسم المختار، وترسمه الصفحة في زاويتها
struct ContributeFab: Equatable {
    let id: String
    let disabled: Bool
    let action: () -> Void
    static func == (a: Self, b: Self) -> Bool { a.id == b.id && a.disabled == b.disabled }
}

struct ContributeFabKey: PreferenceKey {
    static var defaultValue: ContributeFab? { nil }
    static func reduce(value: inout ContributeFab?, nextValue: () -> ContributeFab?) { value = nextValue() ?? value }
}

/// دائرةٌ فيها «+» في الزاوية السفلى من جهة النهاية (يسارًا بالعربي، يمينًا بالإنجليزي)
struct ContributeFabButton: View {
    @Environment(\.theme) private var theme
    let fab: ContributeFab
    var body: some View {
        let d = Live.num("fab.size", 46)
        // كثوب أيقونة «اكتشف» في شريط أبل — زجاج النظام نفسه بلا صبغة ولا حافّةٍ مرسومة،
        // ورمزٌ أبيضُ معبّأ (دائرةٌ بيضاء يُقصّ منها «+») كرمز القسم المختار
        Button(action: fab.action) {
            Image(systemName: fab.disabled ? "checkmark.circle.fill" : "plus.circle.fill")
                .font(.system(size: d * Live.dbl("fab.glyph", 0.48), weight: .medium))
                .foregroundStyle(theme.isDark ? Color.white : theme.ink)
                .frame(width: d, height: d)
                .background {
                    Color.clear.liquidGlass(Circle(), interactive: false) { v in
                        v.background(Circle().fill(.regularMaterial))
                    }
                }
                .contentShape(Circle())
        }
        .pressable()
        .disabled(fab.disabled)
        .accessibilityLabel(L("ساهم", "Contribute"))
        .accessibilityHint(fab.disabled ? L("لديك مساهمة بالفعل", "You already have a contribution") : "")
    }
}

/// حافّةٌ زجاجيّة مضيئة: بيضاء من أعلى تذوب نحو الأسفل، وومضةٌ على الزوايا العليا
struct LiquidRim<S: InsettableShape>: View {
    let shape: S
    let dark: Bool
    var strong: Bool
    var body: some View {
        shape.strokeBorder(
            LinearGradient(stops: [
                .init(color: .white.opacity(strong ? (dark ? 0.5 : 0.95) : (dark ? 0.22 : 0.6)), location: 0),
                .init(color: .white.opacity(dark ? 0.06 : 0.15), location: 0.45),
                .init(color: .white.opacity(0.02), location: 0.75),
                .init(color: .white.opacity(strong ? (dark ? 0.16 : 0.35) : 0.06), location: 1)
            ], startPoint: .top, endPoint: .bottom),
            lineWidth: strong ? 1.2 : 0.8)
        .allowsHitTesting(false)
    }
}
