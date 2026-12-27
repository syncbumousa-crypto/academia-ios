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

    /// لا حالةَ فارغة: كلّ مادّةٍ تُفتح على «المادة»، وضغطُ القسم المختار لا يغلقه
    @State private var selected: CourseTab? = .info
    @AppStorage("hintSkin") private var hintSkinRaw = HintSkin.box.rawValue
    @State private var docQuery = ""
    @State private var docTerm: String? = nil
    @State private var docKey: String? = nil
    @State private var showDocFilters = false
    /// الشكل مقرَّر: الشريط الزجاجيّ للآيفون، والألسنة (كالموقع) للآيباد
    private var tabsStyle: TabsStyle { hSize == .regular ? .tongues : .glassBar }
    @State private var lab = false
    @State private var showGroups = false
    @State private var sort: CourseStore.Sort = .best
    /// مساهمتي وهي تُكتب: بطاقةٌ في أوّل القائمة
    @State private var draft: EditDraft? = nil
    @State private var pack: MaydanDraft? = nil
    @Namespace private var ns
    /// السائل: البند تحت الإصبع (العدسة تتبعه)، وتمدّد العدسة لحظة انتقالها، ومواضع البنود
    @State private var hover: CourseTab?
    @State private var stretch: CGFloat = 0
    @State private var tabFrames: [CourseTab: CGRect] = [:]
    /// اقتراحات «السائل» تُجرَّب من الشريط فوق الأقسام
    @AppStorage("liquidTabs") private var liquidRaw = LiquidTabs.glass.rawValue
    private var liquid: LiquidTabs { .magnify }   // المختار: عدسة مكبّرة
    /// اقتراحات إضاءة «الميدان» حين يُلمس
    private var maydanLit: MaydanLit { .lift }   // المختار: ارتفاعٌ بلا ضوء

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
            Group {
                switch tabsStyle {
                case .tongues:
                    VStack(spacing: 0) {
                        strip
                        Rectangle().fill(theme.border).frame(height: 1)
                    }
                case .pills: pillsStrip
                case .glassBar: glassBarStrip
                case .underline: underlineStrip
                case .grid: gridStrip
                case .orbs: orbsStrip
                }
            }
            .animation(.smooth(duration: 0.3), value: tabsStyle)
            content
        }
        // عرضُ الأقسام عرضُ الصفحة دائمًا: ما اتّسع في قسمٍ (اسمُه في الشريط أو مساهمةٌ فيه) لا يوسّع الصفحة ولا شريط البحث معها
        .frame(minWidth: 0, maxWidth: .infinity)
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

    /// على الآيباد (والشاشات العريضة): الأقسام تأخذ راحتها وتتوزّع على عرض الصفحة كلّه كالموقع على الحاسب؛
    /// وعلى الآيفون: شريطٌ يُمرَّر أفقيًّا بعرضٍ واحد لكلّ قسم
    private var strip: some View {
        Group {
            if wide {
                row(spread: true)
            } else {
                ScrollView(.horizontal, showsIndicators: false) { row(spread: false) }
            }
        }
    }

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

    // MARK: أشكالٌ أخرى للدخول إلى الأقسام (للتجربة)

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

    /// العدسة الزجاجيّة: صبغةٌ بحافّةٍ مضيئة من أعلاها وظلٍّ خفيف — تتمطّط مع الانتقال وتنتفخ تحت الإصبع
    @ViewBuilder private func lens(_ t: CourseTab) -> some View {
        let sx = 1 + stretch * 0.22, sy = (1 - stretch * 0.12) * (hover != nil ? 1.08 : 1)
        switch liquid {
        case .glass:
            // زجاج أبل الحقيقيّ (iOS 26): العدسة نفسها زجاجٌ يكسر ما خلفه
            Capsule().fill(Color.clear)
                .liquidGlass(Capsule(), interactive: false, tint: tabColor(t).opacity(0.3)) { $0.background(Capsule().fill(.ultraThinMaterial)).background(Capsule().fill(tabColor(t).opacity(0.22))) }
                .overlay(Capsule().strokeBorder(.white.opacity(theme.isDark ? 0.18 : 0.5), lineWidth: 0.8))
                .scaleEffect(x: sx, y: sy)
        case .shine:
            Capsule().fill(tabColor(t).opacity(0.2))
                .overlay(LiquidRim(shape: Capsule(), dark: theme.isDark, strong: true))
                .overlay(alignment: .top) { Specular().frame(height: 9).padding(.horizontal, 10).padding(.top, 2) }
                .shadow(color: .black.opacity(0.14), radius: 5, y: 2)
                .scaleEffect(x: sx, y: sy)
        case .magnify:
            Capsule().fill(.ultraThinMaterial)
                .overlay(Capsule().fill(tabColor(t).opacity(0.16)))
                .overlay(LiquidRim(shape: Capsule(), dark: theme.isDark, strong: false))
                .shadow(color: .black.opacity(0.25), radius: 10, y: 4)
                .scaleEffect(x: sx * 1.06, y: sy * 1.12)
        case .drops, .classic:
            classicLens(t)
        }
    }

    private func classicLens(_ t: CourseTab) -> some View {
        Capsule()
            .fill(tabColor(t).opacity(hover != nil ? 0.3 : 0.22))
            .overlay(Capsule().strokeBorder(LinearGradient(colors: [.white.opacity(theme.isDark ? 0.28 : 0.75), .white.opacity(0.04)],
                                                           startPoint: .top, endPoint: .bottom), lineWidth: 1))
            .shadow(color: .black.opacity(hover != nil ? 0.22 : 0.08), radius: hover != nil ? 8 : 3, y: 2)
            .scaleEffect(x: 1 + stretch * 0.22, y: (1 - stretch * 0.12) * (hover != nil ? 1.08 : 1))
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

    /// ١ · كبسولات: أيقونةٌ واسم، والمختار ممتلئٌ بلونه
    private var pillsStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                groupsDoor
                ForEach(tabs) { t in
                    let on = selected == t, n = store.faces(t, me: me).count
                    Button { pick(t) } label: {
                        HStack(spacing: 6) {
                            icon(t, on: on, size: 17)
                            Text(t.title(community).now).font(.plex(.footnote, weight: .bold)).foregroundStyle(on ? theme.ink : theme.inkSoft)
                            if n > 0 { Text(verbatim: "\(n)").font(.plex(size: 10, weight: .bold)).monospacedDigit()
                                .padding(.horizontal, 5).frame(height: 16).background(Capsule().fill(tabColor(t).opacity(0.25))) }
                        }
                        .padding(.horizontal, 14).frame(height: 40)
                        .background(Capsule().fill(on ? tabColor(t).opacity(0.22) : theme.ink.opacity(0.06)))
                        .overlay(Capsule().strokeBorder(on ? tabColor(t).opacity(0.6) : .clear, lineWidth: 1.2))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 4)
        }
    }

    /// ٢ · شريطٌ زجاجيّ: أيقوناتٌ في كبسولة، والمختار تنزلق خلفه حبّةٌ ويظهر اسمه. و«الميدان» رزمةُ بطاقاتٍ تنفرد حين يُختار،
    /// واسمُه وبطاقةُ «دورات» جزءٌ منها (‎MaydanMark‎)
    private var glassBarStrip: some View {
        HStack(spacing: 10) {
            groupsDoor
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

    /// ٣ · خطٌّ سفليّ: أسماءٌ بأيقوناتٍ صغيرة، وخطٌّ ملوّنٌ ينزلق تحت المختار
    private var underlineStrip: some View {
        VStack(spacing: 0) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 18) {
                    groupsDoor
                    ForEach(tabs) { t in
                        let on = selected == t
                        Button { pick(t) } label: {
                            VStack(spacing: 6) {
                                HStack(spacing: 5) {
                                    icon(t, on: on, size: 15)
                                    Text(t.title(community).now).font(.plex(.subheadline, weight: on ? .bold : .semibold))
                                        .foregroundStyle(on ? theme.ink : theme.inkSoft)
                                }
                                ZStack {
                                    Capsule().fill(.clear).frame(height: 3)
                                    if on { Capsule().fill(tabColor(t)).frame(height: 3).matchedGeometryEffect(id: "ul2", in: ns) }
                                }
                            }
                            .padding(.top, 8)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 18)
            }
            Rectangle().fill(theme.border).frame(height: 1)
        }
    }

    /// ٤ · شبكة: بطاقاتٌ ثلاثٌ في الصفّ، كلٌّ بأيقونته واسمه ووجوهه — كلّها ظاهرة بلا تمرير
    private var gridStrip: some View {
        VStack(spacing: 10) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                ForEach(tabs) { t in
                    let on = selected == t, faces = store.faces(t, me: me)
                    Button { pick(t) } label: {
                        VStack(spacing: 5) {
                            icon(t, on: on, size: 22)
                            Text(t.title(community).now).font(.plex(.caption, weight: .bold)).foregroundStyle(on ? theme.ink : theme.inkSoft).lineLimit(1).minimumScaleFactor(0.8)
                            Group { if faces.isEmpty { Color.clear } else { FacesStack(faces: faces, size: 16) } }.frame(height: 18)
                        }
                        .frame(maxWidth: .infinity).padding(.vertical, 10)
                        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(on ? tabColor(t).opacity(0.2) : theme.ink.opacity(0.05)))
                        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(on ? tabColor(t).opacity(0.55) : .clear, lineWidth: 1.2))
                    }
                    .buttonStyle(.plain)
                }
            }
            Button { showGroups = true } label: {
                HStack(spacing: 6) { SiteIcon(name: "groups", size: 15); Text(L("المجموعات", "Groups")).font(.plex(.caption, weight: .bold)) }
                    .foregroundStyle(theme.tintText).padding(.horizontal, 14).frame(height: 32).glassCapsule()
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
    }

    /// ٥ · دوائر: أيقوناتٌ في دوائر ملوّنة كقصص التطبيقات، والاسم تحتها، والمختار بحلقته
    private var orbsStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: 14) {
                ForEach(tabs) { t in
                    let on = selected == t, n = store.faces(t, me: me).count
                    Button { pick(t) } label: {
                        VStack(spacing: 6) {
                            ZStack(alignment: .topTrailing) {
                                icon(t, on: on, size: 22)
                                    .frame(width: 56, height: 56)
                                    .background(Circle().fill(tabColor(t).opacity(on ? 0.28 : 0.14)))
                                    .overlay(Circle().strokeBorder(tabColor(t).opacity(on ? 0.9 : 0), lineWidth: 2).padding(-4))
                                if n > 0 { Text(verbatim: "\(n)").font(.plex(size: 10, weight: .bold)).monospacedDigit().foregroundStyle(theme.onAccent)
                                    .padding(.horizontal, 5).frame(minWidth: 18, minHeight: 18).background(Capsule().fill(theme.pill)).offset(x: 4, y: -4) }
                            }
                            Text(t.title(community).now).font(.plex(.caption2, weight: .bold)).foregroundStyle(on ? theme.ink : theme.inkSoft)
                                .lineLimit(1).fixedSize()
                        }
                    }
                    .buttonStyle(.plain)
                }
                VStack(spacing: 6) {
                    groupsDoor.frame(width: 56, height: 56)
                    Text(L("المجموعات", "Groups")).font(.plex(.caption2, weight: .bold)).foregroundStyle(theme.inkSoft)
                }
            }
            .padding(.horizontal, 18).padding(.vertical, 8)
        }
    }

    private func row(spread: Bool) -> some View {
        HStack(alignment: .bottom, spacing: spread ? 12 : 8) {
            Button { showGroups = true } label: {
                SiteIcon(name: "groups", size: spread ? 22 : 19)
                    .foregroundStyle(theme.tintText)
                    .frame(width: spread ? 52 : 40, height: spread ? 52 : 40)
                    .glass(Circle())
            }
            .buttonStyle(.plain)
            .padding(.bottom, spread ? 22 : 24)
            .accessibilityLabel(L("المجموعات", "Groups"))

            ForEach(tabs) { t in tabButton(t, spread: spread) }
        }
        .coordinateSpace(name: "tongues")
        .onChange(of: selected) { _, _ in hover = nil }
        .simultaneousGesture(liquidDrag("tongues"))
        .sensoryFeedback(.selection, trigger: hover)
        .sensoryFeedback(.impact(weight: .light), trigger: selected)
        .padding(.horizontal, spread ? 24 : 16)
        .padding(.top, 10)
    }

    private func tabButton(_ t: CourseTab, spread: Bool = false) -> some View {
        let on = selected == t
        let lit = (hover ?? selected) == t       // اللسان المضيء: تحت الإصبع إن وُجد، وإلا المختار
        let faces = store.faces(t, me: me)
        let field = t == .maydan
        return Button {
            pick(t)
        } label: {
            // الأيقونة فوق الاسم والوجوه تحتهما (كأقسام الموقع)؛ و«الميدان» إطارُ ساحاته واسمه محفورٌ في حافّته
            VStack(spacing: 3) {
                if field {
                    MaydanGlyph(active: on)
                } else {
                    SiteIcon(name: t.siteIcon, filled: on, size: spread ? 24 : 22)
                        .foregroundStyle(tabColor(t))
                        .frame(height: 26)
                    Text(t.title(community).now).font(.plex(spread ? .footnote : .caption, weight: on ? .bold : .semibold))
                        .foregroundStyle(on ? theme.ink : theme.inkSoft).lineLimit(1).minimumScaleFactor(0.8)
                }
                // وجوه المساهمين تحت كلّ قسم (ومكانها محفوظٌ وإن خلت، فتصطفّ الأقسام)
                Group {
                    if faces.isEmpty { Color.clear } else { FacesStack(faces: faces, size: 20) }
                }
                .frame(height: 22)
            }
            .padding(.horizontal, field ? (spread ? 14 : 8) : 6)
            .frame(width: field || spread ? nil : Live.num("tabs.width", 92))
            .frame(maxWidth: spread && !field ? .infinity : nil)
            .frame(height: Live.num(spread ? "tabs.heightWide" : "tabs.height", spread ? 86 : 78))
            .background(trackTab(t, "tongues"))
            .background {
                // كلّ قسمٍ لسانٌ مدوَّر الأعلى نازلٌ إلى الخطّ، و«الميدان» أبرزُها لونًا
                tongue(t, lit: lit, field: field)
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

    /// اللسان بحسب اقتراح «السائل»
    @ViewBuilder private func tongue(_ t: CourseTab, lit: Bool, field: Bool) -> some View {
        let shape = UnevenRoundedRectangle(cornerRadii: .init(topLeading: 16, bottomLeading: 0, bottomTrailing: 0, topTrailing: 16), style: .continuous)
        let fill: Color = lit ? tabColor(t).opacity(theme.isDark ? (hover == t ? 0.24 : 0.18) : (hover == t ? 0.21 : 0.16))
                              : (field ? tabColor(t).opacity(theme.isDark ? 0.12 : 0.13) : theme.ink.opacity(0.05))
        if !field && wide {
            // الآيباد: الأقسام الخمسة على الخلفية مباشرةً بلا شكل — و«الميدان» وحده بلسانه
            Color.clear
        } else {
        switch liquid {
        case .classic:
            shape.fill(fill)
        case .glass:
            // كلّ لسانٍ زجاجٌ حقيقيّ، والمضيء مصبوغٌ بلونه
            shape.fill(Color.clear)
                .liquidGlass(shape, interactive: false, tint: lit ? tabColor(t).opacity(0.28) : (field ? tabColor(t).opacity(0.14) : nil)) {
                    $0.background(shape.fill(.ultraThinMaterial)).background(shape.fill(fill))
                }
                .overlay(LiquidRim(shape: shape, dark: theme.isDark, strong: lit))
        case .shine:
            // حوافّ لامعة: حافّةٌ مضيئة تنحدر من الزوايا العليا، ولمعةٌ على قمّة المضيء
            shape.fill(fill)
                .overlay(LiquidRim(shape: shape, dark: theme.isDark, strong: lit))
                .overlay(alignment: .top) { if lit { Specular().frame(height: 12).padding(.horizontal, 14).padding(.top, 3) } }
        case .magnify where field && maydanLit != .current:
            // «الميدان»: زواياه الزجاجيّة باقية، وإضاءته حين يُلمس بحسب الاقتراح
            let m = maydanLit
            shape.fill(tabColor(t).opacity(theme.isDark ? 0.12 : 0.13))
                .overlay(shape.fill(tabColor(t).opacity(lit && m == .calm ? 0.07 : 0)))
                .overlay(shape.fill(LinearGradient(colors: [.white.opacity(lit && m == .sheen ? (theme.isDark ? 0.07 : 0.16) : 0), .clear],
                                                   startPoint: .top, endPoint: .bottom)))
                .overlay(LiquidRim(shape: shape, dark: theme.isDark, strong: lit && (m == .rim || m == .calm)))
                .overlay(shape.strokeBorder(tabColor(t).opacity(lit && m == .rim ? 0.45 : 0), lineWidth: 1))
                .scaleEffect(lit && m == .lift ? 1.03 : 1, anchor: .bottom)
                .shadow(color: .black.opacity(lit && m == .lift ? 0.16 : 0), radius: 6, y: -1)
                .animation(.easeOut(duration: 0.25), value: lit)
        case .magnify:
            // عدسة مكبّرة: المضيء يرتفع ضبابًا زجاجيًّا بظلّ، وأيقونته تكبر
            // ويضيء: نورٌ ينبع من داخله (توهّجٌ من أعلاه يذوب نحو الخطّ) وهالةٌ خفيفة حوله
            shape.fill(lit ? AnyShapeStyle(.ultraThinMaterial) : AnyShapeStyle(fill))
                .overlay(shape.fill(lit ? tabColor(t).opacity(0.12) : .clear))
                .overlay(shape.fill(LinearGradient(colors: [.white.opacity(lit ? (theme.isDark ? 0.16 : 0.4) : 0), .clear],
                                                   startPoint: .top, endPoint: .bottom)))
                .overlay(LiquidRim(shape: shape, dark: theme.isDark, strong: lit))
                .shadow(color: (theme.isDark ? Color.white : tabColor(t)).opacity(lit ? 0.18 : 0), radius: 14)
                .shadow(color: .black.opacity(lit ? 0.22 : 0), radius: 10, y: -2)
                .scaleEffect(lit ? 1.04 : 1, anchor: .bottom)
                .animation(.easeOut(duration: 0.28), value: lit)
        case .drops:
            // قطرات: لسانٌ مدوّرٌ كلّه يطفو فوق الخطّ قليلًا
            RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.clear)
                .liquidGlass(RoundedRectangle(cornerRadius: 18, style: .continuous), interactive: false, tint: lit ? tabColor(t).opacity(0.3) : nil) {
                    $0.background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(.ultraThinMaterial))
                }
                .overlay(LiquidRim(shape: RoundedRectangle(cornerRadius: 18, style: .continuous), dark: theme.isDark, strong: lit))
                .padding(.bottom, 6)
                .scaleEffect(lit ? 1 + stretch * 0.06 : 0.96)
        }
        }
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
                    DoctorsList(store: store, course: course, sort: sort, query: $docQuery, term: $docTerm, doctor: $docKey,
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

    // MARK: ما يظهر قبل اختيار قسم — مفاهيم تُجرَّب من تحت الكتب

    @ViewBuilder private var idleState: some View {
        switch HintSkin.autoOpen {
        case .box:
            PickHint(text: L("اختر قسمًا من فوق لتظهر مساهماته", "Pick a section above to see its contributions"))
                .padding(.top, 8)
        case .text:
            HStack(spacing: 6) {
                Image(systemName: "arrow.up").font(.system(size: 11, weight: .bold))
                Text(L("اختر قسمًا لتظهر مساهماته", "Pick a section to see its contributions")).font(.postText(size: 13, weight: .medium))
            }
            .foregroundStyle(theme.inkSoft)
            .frame(maxWidth: .infinity).padding(.top, 28)
        case .arrow:
            BouncingArrow().frame(maxWidth: .infinity).padding(.top, 22)
        case .quiet:
            Color.clear.frame(height: 40)
        case .index:
            // فهرس: كلّ قسمٍ سطرٌ بأيقونته واسمه وعدد مساهماته — ضغطُه يفتحه
            VStack(spacing: 0) {
                ForEach(tabs) { t in
                    let n = t == .maydan ? 0 : store.posts(for: t, me: me).count
                    Button { pick(t) } label: {
                        HStack(spacing: 12) {
                            icon(t, on: false, size: 18).frame(width: 26)
                            Text(t.title(community).now).font(.postText(size: 15, weight: .semibold)).foregroundStyle(theme.ink)
                            Spacer()
                            if n > 0 { Text(ArabicPlural.contributions(n)).font(.postText(size: 12)).foregroundStyle(theme.inkSoft) }
                            Image(systemName: dir == .rightToLeft ? "chevron.left" : "chevron.right").font(.system(size: 11, weight: .bold)).foregroundStyle(theme.inkSoft)
                        }
                        .padding(.horizontal, 20).frame(height: 50).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    if t != tabs.last { Rectangle().fill(theme.border).frame(height: 1).padding(.horizontal, 20) }
                }
            }
            .padding(.top, 6)
        case .latest:
            // آخر ما أُضيف في المادة كلّها — وضغطُ أحدها يفتح قسمه
            let latest = store.posts.filter { $0.st == nil || $0.st == "pub" }.sorted { ($0.ts ?? 0) > ($1.ts ?? 0) }.prefix(4)
            VStack(alignment: .leading, spacing: 4) {
                Text(L("آخر ما أُضيف", "Latest added")).font(.postText(size: 13, weight: .bold)).foregroundStyle(theme.inkSoft)
                    .padding(.horizontal, 20).padding(.top, 10)
                ForEach(Array(latest), id: \.id) { p in
                    let t = tabs.first { tab in tab.sections.contains { $0.rawValue == p.sec } }
                    Button { if let t { pick(t) } } label: {
                        HStack(spacing: 10) {
                            PostAvatar(post: p, size: 32)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(p.authorName).font(.display(size: 14, weight: .bold)).foregroundStyle(theme.ink).lineLimit(1)
                                HStack(spacing: 4) {
                                    if let t { Text(t.title(community).now) }
                                    if let d = p.date { Text(verbatim: "·"); Text(verbatim: SiteDate.ago(d)) }
                                }
                                .font(.postText(size: 11)).foregroundStyle(theme.inkSoft)
                            }
                            Spacer()
                        }
                        .padding(.horizontal, 20).padding(.vertical, 6).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        case .autoOpen:
            Color.clear.frame(height: 1)
                .onAppear { if selected == nil { withAnimation(Motion.morph) { selected = .info } } }
        }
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
            let all = store.doctors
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
                        Text(a.title.now).font(.plex(size: 8.5, weight: .bold)).lineLimit(1).fixedSize()
                    }
                    .foregroundStyle(theme.isDark ? Theme.color(a) : Theme.color(a).mix(with: Color(hex: 0x14233f), by: 0.32))
                    .padding(.horizontal, a == .summary ? 8 : 3)
                    .frame(minWidth: 30)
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
            .holdsStill()
        }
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

/// جلود زرّ الإضافة — تُجرَّب من تحت الكتب
enum FabSkin: String, CaseIterable, Identifiable {
    case liquidGold, glass, glassGold, glassCommunity, glassSmoke, glassClear, glassFrost, ink, ring, community, soft
    var id: String { rawValue }
    var isGlass: Bool { [.glass, .glassGold, .glassCommunity, .glassSmoke, .glassClear, .glassFrost].contains(self) }
    var title: L10n.Pair {
        switch self {
        case .liquidGold: .init("ذهب سائل", "Liquid gold")
        case .glass: .init("زجاج", "Glass")
        case .glassGold: .init("زجاج ذهبي", "Gold glass")
        case .glassCommunity: .init("زجاج المجتمع", "Community glass")
        case .glassSmoke: .init("زجاج مدخّن", "Smoked glass")
        case .glassClear: .init("زجاج صافٍ", "Clear glass")
        case .glassFrost: .init("زجاج ثلجي", "Frosted glass")
        case .ink: .init("حبر", "Ink")
        case .ring: .init("حلقة", "Ring")
        case .community: .init("لون المجتمع", "Community")
        case .soft: .init("ناعم", "Soft")
        }
    }
}

/// دائرةٌ فيها «+» في الزاوية السفلى من جهة النهاية (يسارًا بالعربي، يمينًا بالإنجليزي)
struct ContributeFabButton: View {
    @Environment(\.theme) private var theme
    @AppStorage("fabSkin") private var raw = FabSkin.liquidGold.rawValue
    let fab: ContributeFab
    var body: some View {
        let d = Live.num("fab.size", 46)
        let skin: FabSkin = .glass      // مقرَّر: الزجاج، ورمزه زجاجٌ أيضًا
        let gold: AnyShapeStyle = theme.isDark ? AnyShapeStyle(theme.pill) : AnyShapeStyle(Theme.sunPlus)
        if skin == .glass {
            // مقرَّر: كثوب أيقونة «اكتشف» في شريط أبل — زجاج النظام نفسه بلا صبغة ولا حافّةٍ مرسومة،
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
        } else {
        Button(action: fab.action) {
            glyph(skin, d: d)
                .frame(width: d, height: d)
                .background {
                    switch skin {
                    case .liquidGold:
                        ZStack {
                            Circle().fill(gold)
                            Circle().fill(LinearGradient(colors: [.white.opacity(0.55), .clear], startPoint: .top, endPoint: .center))
                                .padding(d * 0.06).blendMode(.softLight)
                            Ellipse().fill(.white.opacity(0.35)).frame(width: d * 0.5, height: d * 0.18).blur(radius: 1.5).offset(y: -d * 0.3)
                        }
                    case .glass:
                        Color.clear.liquidGlass(Circle(), interactive: false, tint: theme.floatTint) { v in
                            v.background {
                                ZStack {
                                    Circle().fill(.ultraThinMaterial)
                                    Circle().fill(theme.surface.opacity(theme.isDark ? 0.55 : 0.65))
                                }
                            }
                        }
                    case .glassGold:
                        ZStack {
                            Circle().fill(.ultraThinMaterial)
                            Circle().fill(LinearGradient(colors: [Color(hex: 0xf3dfa6).opacity(0.55), Color(hex: 0xc9a25c).opacity(0.45)], startPoint: .top, endPoint: .bottom))
                        }
                    case .glassCommunity:
                        ZStack {
                            Circle().fill(.ultraThinMaterial)
                            Circle().fill(LinearGradient(colors: [theme.mark.opacity(0.5), theme.mark.opacity(0.22)], startPoint: .top, endPoint: .bottom))
                        }
                    case .glassSmoke:
                        ZStack {
                            Circle().fill(.ultraThinMaterial)
                            Circle().fill(Color.black.opacity(theme.isDark ? 0.45 : 0.3))
                        }
                    case .glassClear:
                        ZStack {
                            Circle().fill(.ultraThinMaterial).opacity(0.6)
                            Circle().fill(RadialGradient(colors: [.white.opacity(0.0), .white.opacity(0.18)], center: .center, startRadius: d * 0.2, endRadius: d * 0.55))
                        }
                    case .glassFrost:
                        ZStack {
                            Circle().fill(.thickMaterial)
                            Circle().fill(Color.white.opacity(theme.isDark ? 0.12 : 0.4))
                        }
                    case .ink:
                        Circle().fill(theme.ink)
                    case .ring:
                        Circle().fill(theme.bg).overlay(Circle().strokeBorder(gold, lineWidth: 2.5))
                    case .community:
                        Circle().fill(LinearGradient(colors: [theme.mark, theme.mark.mix(with: .black, by: 0.35)], startPoint: .top, endPoint: .bottom))
                    case .soft:
                        Circle().fill(theme.gold.opacity(theme.isDark ? 0.26 : 0.2))
                            .background(Circle().fill(theme.bg))
                    }
                }
                .overlay {
                    if skin == .liquidGold || skin.isGlass || skin == .community {
                        Circle().strokeBorder(LinearGradient(colors: [.white.opacity(0.75), .white.opacity(0.08), .white.opacity(0.3)],
                                                             startPoint: .top, endPoint: .bottom), lineWidth: 1)
                    }
                }
                .shadow(color: .black.opacity(skin == .soft ? 0.12 : 0.28), radius: 10, y: 5)
        }
        .pressable()
        .disabled(fab.disabled)
        .accessibilityLabel(L("ساهم", "Contribute"))
        .accessibilityHint(fab.disabled ? L("لديك مساهمة بالفعل", "You already have a contribution") : "")
        }
    }

    /// الرمز: وفي جلد الزجاج زجاجٌ هو أيضًا — بلّورٌ أبيض متدرّج، بحافّةٍ مضيئةٍ من أعلاه وظلٍّ رقيقٍ تحته
    @ViewBuilder private func glyph(_ skin: FabSkin, d: CGFloat) -> some View {
        let sym = Image(systemName: fab.disabled ? "checkmark" : "plus")
        if skin.isGlass {
            let tint: Color = skin == .glassGold ? Color(hex: 0xfff3cf) : (skin == .glassFrost && !theme.isDark ? Color(hex: 0x2c5e65) : .white)
            ZStack {
                sym.font(.system(size: d * 0.46, weight: .heavy))
                    .foregroundStyle(.black.opacity(theme.isDark ? 0.35 : 0.18))
                    .offset(y: 1).blur(radius: 1.2)
                sym.font(.system(size: d * 0.46, weight: .heavy))
                    .foregroundStyle(LinearGradient(colors: [tint.opacity(0.95), tint.opacity(0.5), tint.opacity(0.75)],
                                                    startPoint: .top, endPoint: .bottom))
                sym.font(.system(size: d * 0.46, weight: .heavy))
                    .foregroundStyle(.ultraThinMaterial)
                    .opacity(0.55)
                sym.font(.system(size: d * 0.46, weight: .heavy))
                    .foregroundStyle(LinearGradient(colors: [.white, .clear], startPoint: .top, endPoint: .center))
                    .blendMode(.overlay)
            }
            .compositingGroup()
        } else {
            sym.font(.system(size: d * 0.4, weight: .bold)).foregroundStyle(fg(skin))
        }
    }

    private func fg(_ s: FabSkin) -> Color {
        switch s {
        case .liquidGold: theme.onAccent
        case .glass, .glassGold, .glassCommunity, .glassSmoke, .glassClear, .glassFrost, .ring, .soft: theme.isDark ? theme.accentA : theme.gold
        case .ink: theme.bg
        case .community: .white
        }
    }
}

/// اختيار جلد زرّ الإضافة (تحت الكتب)
struct FabSkinPicker: View {
    @Environment(\.theme) private var theme
    @AppStorage("fabSkin") private var raw = FabSkin.liquidGold.rawValue
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L("جلد زرّ الإضافة — جرّب (اختر قسمًا ليظهر الزر)", "Add button skin — try one (pick a section to see it)"))
                .font(.plex(.caption, weight: .bold)).foregroundStyle(theme.inkSoft).padding(.horizontal, 20)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(FabSkin.allCases) { k in
                        Chip(title: k.title.now, selected: raw == k.rawValue) { withAnimation(.smooth(duration: 0.3)) { raw = k.rawValue } }
                    }
                }
                .padding(.horizontal, 16)
            }
        }
        .padding(.vertical, 6)
    }
}


/// أشكال الدخول إلى الأقسام — تُجرَّب من تحت الكتب
enum TabsStyle: String, CaseIterable, Identifiable {
    case tongues, pills, glassBar, underline, grid, orbs
    var id: String { rawValue }
    var title: L10n.Pair {
        switch self {
        case .tongues: .init("ألسنة (كالموقع)", "Tongues (site)")
        case .pills: .init("كبسولات", "Pills")
        case .glassBar: .init("شريط زجاجي", "Glass bar")
        case .underline: .init("خط سفلي", "Underline")
        case .grid: .init("شبكة", "Grid")
        case .orbs: .init("دوائر", "Orbs")
        }
    }
}

/// اختيار شكل الأقسام (تحت الكتب)
struct TabsStylePicker: View {
    @Environment(\.theme) private var theme
    @AppStorage("tabsStyle") private var raw = TabsStyle.tongues.rawValue
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L("شكل الأقسام — جرّب", "Sections style — try one")).font(.plex(.caption, weight: .bold)).foregroundStyle(theme.inkSoft)
                .padding(.horizontal, 20)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(TabsStyle.allCases) { k in
                        Chip(title: k.title.now, selected: raw == k.rawValue) { withAnimation(.smooth(duration: 0.3)) { raw = k.rawValue } }
                    }
                }
                .padding(.horizontal, 16)
            }
        }
        .padding(.vertical, 6)
    }
}


/// مفاهيم ما يظهر قبل اختيار قسم
enum HintSkin: String, CaseIterable, Identifiable {
    case box, text, arrow, quiet, index, latest, autoOpen
    var id: String { rawValue }
    var title: L10n.Pair {
        switch self {
        case .box: .init("المربع الحالي", "Current box")
        case .text: .init("نص هادئ", "Quiet text")
        case .arrow: .init("سهم يقفز", "Bouncing arrow")
        case .quiet: .init("لا شيء", "Nothing")
        case .index: .init("فهرس الأقسام", "Section index")
        case .latest: .init("آخر ما أُضيف", "Latest added")
        case .autoOpen: .init("يفتح المادة تلقائيًا", "Open «Course» automatically")
        }
    }
}

struct HintSkinPicker: View {
    @Environment(\.theme) private var theme
    @AppStorage("hintSkin") private var raw = HintSkin.box.rawValue
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L("قبل اختيار قسم — جرّب", "Before a section is picked — try one")).font(.plex(.caption, weight: .bold)).foregroundStyle(theme.inkSoft)
                .padding(.horizontal, 20)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(HintSkin.allCases) { k in
                        Chip(title: k.title.now, selected: raw == k.rawValue) { withAnimation(.smooth(duration: 0.3)) { raw = k.rawValue } }
                    }
                }
                .padding(.horizontal, 16)
            }
        }
        .padding(.vertical, 6)
    }
}

/// سهمٌ صغيرٌ يقفز نحو الأقسام، بلا كلام
struct BouncingArrow: View {
    @Environment(\.theme) private var theme
    @State private var up = false
    var body: some View {
        Image(systemName: "chevron.up").font(.system(size: 18, weight: .bold)).foregroundStyle(theme.inkSoft.opacity(0.7))
            .offset(y: up ? -8 : 0)
            .onAppear { withAnimation(.easeInOut(duration: 0.7).repeatForever(autoreverses: true)) { up = true } }
            .accessibilityLabel(L("اختر قسمًا من فوق", "Pick a section above"))
    }
}


// MARK: اقتراحات «السائل» للأقسام

enum LiquidTabs: String, CaseIterable, Identifiable {
    case classic, glass, shine, magnify, drops
    var id: String { rawValue }
    var label: String {
        switch self {
        case .classic: L("الحالي", "Current")
        case .glass: L("زجاج أبل", "Apple glass")
        case .shine: L("حوافّ لامعة", "Shiny rims")
        case .magnify: L("عدسة مكبّرة", "Magnifier")
        case .drops: L("قطرات", "Drops")
        }
    }
}

/// شريطٌ فوق الأقسام لتجربة الاقتراحات
struct LiquidTabsPicker: View {
    @Environment(\.theme) private var theme
    @Binding var raw: String
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                Text(L("السائل:", "Liquid:")).font(.plex(.caption, weight: .bold)).foregroundStyle(theme.inkSoft)
                ForEach(LiquidTabs.allCases) { o in
                    let on = raw == o.rawValue
                    Button { withAnimation(.spring(response: 0.4, dampingFraction: 0.75)) { raw = o.rawValue } } label: {
                        Text(o.label).font(.plex(.caption, weight: on ? .bold : .medium))
                            .foregroundStyle(on ? theme.ink : theme.inkSoft)
                            .padding(.horizontal, 11).frame(height: 28)
                            .background(Capsule().fill(theme.ink.opacity(on ? 0.14 : 0.05)))
                            .overlay(Capsule().strokeBorder(theme.ink.opacity(on ? 0.3 : 0.08), lineWidth: 0.8))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
        }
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

/// لمعةٌ منحنية على قمّة الزجاج (انعكاس الضوء)
struct Specular: View {
    var body: some View {
        Capsule()
            .fill(LinearGradient(colors: [.white.opacity(0.55), .white.opacity(0)], startPoint: .top, endPoint: .bottom))
            .blur(radius: 1.5)
            .blendMode(.plusLighter)
            .allowsHitTesting(false)
    }
}


// MARK: اقتراحات إضاءة «الميدان»

enum MaydanLit: String, CaseIterable, Identifiable {
    case current, calm, line, sheen, rim, lift
    var id: String { rawValue }
    var label: String {
        switch self {
        case .current: L("الحالي", "Current")
        case .calm: L("هادئ", "Calm")
        case .line: L("الخط فقط", "Line only")
        case .sheen: L("لمعة خفيفة", "Soft sheen")
        case .rim: L("حافّة ملوّنة", "Tinted rim")
        case .lift: L("ارتفاع بلا ضوء", "Lift, no glow")
        }
    }
}

struct MaydanLitPicker: View {
    @Environment(\.theme) private var theme
    @Binding var raw: String
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                Text(L("إضاءة الميدان:", "Maydan glow:")).font(.plex(.caption, weight: .bold)).foregroundStyle(theme.inkSoft)
                ForEach(MaydanLit.allCases) { o in
                    let on = raw == o.rawValue
                    Button { withAnimation(.easeOut(duration: 0.25)) { raw = o.rawValue } } label: {
                        Text(o.label).font(.plex(.caption, weight: on ? .bold : .medium))
                            .foregroundStyle(on ? theme.ink : theme.inkSoft)
                            .padding(.horizontal, 11).frame(height: 28)
                            .background(Capsule().fill(theme.ink.opacity(on ? 0.14 : 0.05)))
                            .overlay(Capsule().strokeBorder(theme.ink.opacity(on ? 0.3 : 0.08), lineWidth: 0.8))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
        }
    }
}
