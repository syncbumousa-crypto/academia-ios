import SwiftUI

/// بابُ «الركن»: موادُّ ترمك. في مجتمعه ترمُه كاملًا، وفي أكاديميا (‎nil‎) أركانُ المجتمعات كلِّها. وللزائر دعوةٌ إلى الدخول
struct NookTab: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    @Environment(\.horizontalSizeClass) private var hSize
    let community: Community?
    @Binding var showAccount: Bool
    /// سُحبت الصفحةُ لتتجدّد: والمادةُ المعروضة معها
    @State private var tick = 0

    private var all: [Community] { community.map { [$0] } ?? Community.allCases }
    /// جنبه الشريطُ الجانبيّ ودائرتُه
    private var desk: Bool { hSize != .compact && community != nil }

    var body: some View {
        NavigationStack {
            ZStack {
                ScreenBackground()
                ScrollView {
                    Group {
                        if !model.session.isSignedIn { members }
                        else if let c = community { NookBoard(community: c, showAccount: $showAccount, tick: tick) }
                        else { GlobalNookBoard() }
                    }
                    // الآيباد كالكمبيوتر: الأترامُ على سطر دائرة القائمة وبعدها، والموادُّ بعرض الصفحة تحتها
                    .padding(.leading, desk ? 66 : 0).padding(.trailing, desk ? 8 : 0).padding(.top, desk ? Rail.top + 2 : 0)
                    .padding(.bottom, hSize == .compact ? PhoneBar.tail : 40)
                    .stopsAtBottom()
                    .returnsToTop()
                }
                .scrollDismissesKeyboard(.immediately)
                .scrollIndicators(.hidden)
                // ما دام في اليد ورقةٌ أو بطاقةٌ من ميدانه لا تُمرَّر الصفحةُ تحتها
                .holdsStill()
                .refreshable { await pull(); tick += 1 }
                .barsFollowScroll()
            }
            .phoneTop(community?.brand.now ?? L("أكاديميا", "Academia"))
            .overlay(alignment: .top) { if desk { PadTop { EmptyView() } } }
            .toolbar(.hidden, for: .navigationBar)
        }
        .modifier(ClearsSidebar())
        .task(id: model.session.uid) { await pull() }
    }

    private func pull() async {
        guard model.session.isSignedIn, !Rehearsal.member else { return }
        for c in all {
            await model.nook(c).pull()
            if community == nil { await model.catalog(c).refresh() }
        }
    }

    private var members: some View {
        VStack(spacing: 12) {
            GlyphIcon("nav-nk", size: 34).foregroundStyle(theme.gold)
            Text(L("الركن للأعضاء", "The nook is for members")).font(.postText(size: 18, weight: .bold)).foregroundStyle(theme.ink)
            Text(L("هنا تبني ترمك: تضيف موادك وتتابع غيابك ودرجاتك وتقدّمك. ويحتاج حساب عشان يبقى لك.",
                   "Here you build your term: add your courses and follow your absences, grades and progress. It needs an account to stay yours."))
                .font(.postText(size: 14, weight: .medium)).lineSpacing(4).foregroundStyle(theme.inkSoft).multilineTextAlignment(.center)
            Button { showAccount = true } label: {
                Text(L("تسجيل الدخول", "Sign in")).font(.postText(size: 15, weight: .bold)).foregroundStyle(theme.onAccent)
                    .padding(.horizontal, 22).frame(height: 44).background(Capsule().fill(theme.pill))
            }
            .buttonStyle(PressScale())
            .padding(.top, 6)
        }
        .padding(.horizontal, 36).padding(.top, 90)
        .frame(maxWidth: 460).frame(maxWidth: .infinity)
    }
}

/// «الركن» في مجتمعه كما في الموقع: كبسولاتُ الأترام، ورفُّ كتب الترم، ومربّعاتُ الكتاب المتوسّط، ثمّ «الميدان» الذي فيه
struct NookBoard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    @Environment(\.horizontalSizeClass) private var hSize
    @Environment(\.scenePhase) private var phase
    let community: Community
    @Binding var showAccount: Bool
    var tick = 0

    @State private var selected: String?
    /// الكتابُ المتوسّط، وما اختير من حزمة المحاضرة والمعمل
    @State private var centered: String?
    @State private var labs: [String: Bool] = [:]
    @State private var addingTerm = false
    @State private var newName = ""
    @State private var market = false
    @State private var settings: NookStore.Term?
    @State private var editing: NookEdit?
    /// خرج من التطبيق ولم يعد بعد
    @State private var away = false

    private var phone: Bool { hSize == .compact }

    var body: some View {
        let nook = model.nook(community), cat = model.catalog(community)
        let term = nook.terms.first { $0.name == selected } ?? home(nook)
        VStack(spacing: 0) {
            NookTerms(terms: nook.terms, current: term?.name, pick: { pick($0, nook) }, settings: { settings = $0 }, addCourse: { market = true }, addTerm: { addingTerm = true })
                .padding(.horizontal, 16)
            if let term {
                if term.codes.isEmpty { bare } else { shelf(term, nook, cat) }
            } else if nook.loading {
                BookSkeletonReel().padding(.top, 18)
            } else {
                EmptyHint(symbol: "calendar.badge.plus", title: L("ابدأ بإضافة ترم", "Start by adding a term"), action: (L("+ إضافة ترم", "+ Add term"), { addingTerm = true })).padding(.top, 50)
            }
            if let e = nook.error { Text(e).font(.postText(size: 12.5, weight: .medium)).foregroundStyle(Theme.danger).padding(.horizontal, 18).padding(.top, 14) }
        }
        .padding(.top, phone ? 16 : 0)
        .alert(L("ترم جديد", "New term"), isPresented: $addingTerm) {
            TextField(L("اسم الترم…", "Term name…"), text: $newName).fieldAlignment()
            Button(L("أضف", "Add")) {
                let n = newName.trimmingCharacters(in: .whitespaces), name = n.isEmpty ? L("ترم جديد", "New term") : n
                newName = ""
                pick(name, nook)
                Task { await nook.apply(.addTerm(name)) }
            }
            Button(L("إلغاء", "Cancel"), role: .cancel) {}
        }
        .sheet(isPresented: $market) {
            if let t = term { AddCourseSheet(community: community, term: t.name, existing: Set(t.codes)).themed(.community(community)) }
        }
        .sheet(item: $settings) { t in
            TermSettingsSheet(community: community, term: t).themed(.community(community)).presentationDetents([.medium, .large])
        }
        .onChange(of: tick) { Task { await again(term, nook) } }
        // ما سُجّل من غيابٍ ودرجةٍ يبلغ الخادمَ وإن خرج من التطبيق، وما كتبه من جهازٍ آخر يظهر إذا عاد
        .onChange(of: phase) { _, p in
            if p == .background { away = true }
            if p == .active, away {
                away = false
                Task { if model.session.isSignedIn, !Rehearsal.member { await nook.pull(); await again(term, nook) } }
            } else if p != .active, !nook.waiting.isEmpty { Finishing.run { await nook.flush() } }
        }
    }

    private func again(_ term: NookStore.Term?, _ nook: NookStore) async {
        guard model.session.isSignedIn, !Rehearsal.member else { return }
        if let term, let code = centered ?? book(term, nook), let c = model.catalog(community).course(code) {
            await CourseStoreCache.shared.store(community, c.key(lab: labs[code] ?? false)).reload()
        }
    }

    // MARK: الترم

    /// آخرُ ما كان فيه: من هذا الجهاز، وإلّا من حسابه (‎lastNook‎)، وإلّا الترمُ الجاري
    private func home(_ nook: NookStore) -> NookStore.Term? {
        let last = LocalPrefs.get("nook.last.\(community.rawValue)", as: [String].self)?.first ?? nook.raw["lastNook"]?["term"]?.string
        return nook.terms.first { $0.name == last } ?? nook.currentTerm
    }
    private func book(_ t: NookStore.Term, _ nook: NookStore) -> String? {
        let here = LocalPrefs.get("nook.last.\(community.rawValue)", as: [String].self)
        let code = here?.first == t.name ? here?.dropFirst().first : nook.raw["lastNook"]?["term"]?.string == t.name ? nook.raw["lastNook"]?["code"]?.string : nil
        return Rehearsal.course ?? code.flatMap { t.codes.contains($0) ? $0 : nil } ?? t.codes.first
    }
    private func pick(_ name: String, _ nook: NookStore) {
        withAnimation(Motion.morph) { selected = name; centered = nil }
        LocalPrefs.set("nook.last.\(community.rawValue)", [name])
    }

    private var bare: some View {
        VStack(spacing: 14) {
            Text(L("أضف مواد إلى ترمك من + بالأعلى.", "Add courses to your term from + above.")).font(.postText(size: 14, weight: .medium)).foregroundStyle(theme.inkSoft).multilineTextAlignment(.center)
            Button { market = true } label: {
                Text(L("إضافة مادة", "Add course")).font(.postText(size: 14.5, weight: .bold)).foregroundStyle(theme.onAccent).padding(.horizontal, 20).frame(height: 42).background(Capsule().fill(theme.pill))
            }
            .buttonStyle(PressScale())
        }
        .frame(maxWidth: .infinity).padding(.vertical, 46)
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [5, 5])).foregroundStyle(theme.border))
        .padding(.horizontal, 16).padding(.top, 20)
    }

    // MARK: الرفُّ وما تحته

    @ViewBuilder private func shelf(_ term: NookStore.Term, _ nook: NookStore, _ cat: CatalogStore) -> some View {
        let list = term.codes.map { cat.course($0) ?? Course(code: $0, ar: $0) }
        let code = centered ?? book(term, nook)
        CoverFlowReel(courses: list, coverURL: { cat.coverURL($0.code) }, labCoverURL: { cat.labCoverURL($0.code) },
                      centered: Binding(get: { code }, set: { hold($0, term) }), labPicks: $labs, coversPending: cat.loading && cat.covers.isEmpty)
            // قامتُه تسع كتابه الأكبر واسمَه، وما بعدهما فراغٌ لا يُحتاج هنا
            .padding(.top, phone ? 10 : 8).padding(.bottom, phone ? -22 : -28)
            .id(term.name)
        if let course = list.first(where: { $0.code == code }) ?? list.first {
            let lab = labs[course.code] ?? false, key = course.key(lab: lab)
            let facts = NookFacts(community: community, term: term.name, course: course, lab: lab, store: CourseStoreCache.shared.store(community, key), nook: nook, me: model.session.uid)
            VStack(spacing: phone ? 16 : 18) {
                NookSquares(facts: facts) { edit($0, facts) }
                NookField(community: community, course: course, key: key, showAccount: $showAccount)
            }
            .padding(.horizontal, 16).padding(.top, 6)
            .task(id: key) { await facts.store.load() }
            .sheet(item: $editing) { e in NookEditor(edit: e, facts: facts).themed(.community(community)).environment(\.usePostFont, true) }
        }
    }

    private func hold(_ code: String?, _ term: NookStore.Term) {
        guard code != centered else { return }
        withAnimation(Motion.settle) { centered = code }
        if let code { LocalPrefs.set("nook.last.\(community.rawValue)", [term.name, code]) }
    }

    /// تُفتح مساهمتي في القسم لأكتبها: القائمةُ أو جديدة. وفي الدكتور: دكتورُ ترمي، وإلّا أوّلُ من يُختار
    private func edit(_ c: NookCell, _ f: NookFacts) {
        guard let me = f.me else { showAccount = true; return }
        let tab = c.tab, mine = tab.sections.compactMap { f.store.mine($0, me: me) }.first
        let d = EditDraft(tab: tab, sec: mine?.section ?? tab.sections.first ?? .info, post: mine, course: f.course.key(lab: f.lab), community: community)
        if tab == .doc {
            let names = (mine?.data?["docs"]?.array ?? []).compactMap { $0["n"]?.string ?? $0["name"]?.string }
            d.rememberSaved(names)
            let want = f.doctor.map { DoctorEntry.key($0.entry.name) } ?? names.first.map { DoctorEntry.key($0) }
            if let g = f.store.teachers.first(where: { $0.key == want }) ?? (want == nil ? f.store.teachers.first : nil) { d.pick(g) }
        }
        editing = NookEdit(cell: c, draft: d)
    }
}

/// كبسولاتُ الأترام: المفتوحُ يتّسع لتاريخه وما مضى من أيّامه، والباقي أسماء. سطرٌ واحدٌ إن وسعها العرض، وإلّا أسطر
struct NookTerms: View {
    @Environment(\.theme) private var theme
    @Environment(\.horizontalSizeClass) private var hSize
    let terms: [NookStore.Term]
    let current: String?
    let pick: (String) -> Void
    let settings: (NookStore.Term) -> Void
    let addCourse: () -> Void
    let addTerm: () -> Void

    private var tall: CGFloat { hSize == .compact ? 44 : 48 }

    var body: some View {
        if hSize == .compact { flow } else {
            ViewThatFits(in: .horizontal) {
                row(dates: true)
                row(dates: false)
                flow
            }
        }
    }

    private func row(dates: Bool) -> some View {
        HStack(spacing: 7) {
            ForEach(terms) { t in if t.name == current { open(t, long: true, dates: dates) } else { slim(t) } }
            add
        }
    }

    private var flow: some View {
        FlowLayout(spacing: 7) {
            ForEach(terms) { t in if t.name == current { open(t, long: false) } else { slim(t) } }
            add
        }
    }

    private func slim(_ t: NookStore.Term) -> some View {
        Button { pick(t.name) } label: {
            Text(verbatim: t.name).font(.display(size: 15, weight: .bold)).foregroundStyle(theme.tintText).lineLimit(1).hug(150)
                .padding(.horizontal, 18).frame(height: tall).contentShape(Capsule())
        }
        .buttonStyle(PressScale())
        .modifier(FloatingGlassCapsule())
    }

    private func open(_ t: NookStore.Term, long: Bool, dates: Bool = false) -> some View {
        HStack(spacing: 8) {
            Button { settings(t) } label: {
                HStack(spacing: 8) {
                    GlyphIcon("nav-gear", size: 18)
                    Text(verbatim: t.name).font(.display(size: 15, weight: .bold)).lineLimit(1).hug(150)
                }
                .foregroundStyle(theme.tintText).frame(height: tall).contentShape(Rectangle())
            }
            .buttonStyle(PressScale()).accessibilityLabel(t.name + " · " + L("إعدادات الترم", "Term settings"))
            if let d = t.days, let a = t.start, let b = t.end {
                if dates {
                    Text(verbatim: "\(Self.date(a)) – \(Self.date(b))").font(.postText(size: 11, weight: .semibold)).monospacedDigit().foregroundStyle(theme.tintText).lineLimit(1).fixedSize()
                        .padding(.horizontal, 10).frame(height: 22).background(Capsule().fill(.black.opacity(theme.isDark ? 0.22 : 0.05)))
                }
                bar(d).frame(minWidth: dates ? 90 : 62, idealWidth: dates ? 160 : 62, maxWidth: long ? .infinity : 62)
                if d.until > 0, dates { Text(L("يبدأ بعد \(d.until) يوم", "starts in \(d.until) days")).font(.postText(size: 11, weight: .semibold)).foregroundStyle(theme.inkSoft).lineLimit(1).fixedSize() }
            } else {
                Button { settings(t) } label: { Image(systemName: "calendar").font(.system(size: 15, weight: .medium)).foregroundStyle(theme.inkSoft).frame(width: 26, height: tall).contentShape(Rectangle()) }
                    .buttonStyle(PressScale()).accessibilityLabel(L("تواريخ الترم", "Term dates"))
                if long { Spacer(minLength: 40) }
            }
            Button(action: addCourse) { Image(systemName: "plus").font(.system(size: 15, weight: .bold)).foregroundStyle(theme.ink.opacity(0.9)).frame(width: 30, height: tall).contentShape(Rectangle()) }
                .buttonStyle(PressScale()).accessibilityLabel(L("إضافة مادة", "Add course"))
        }
        .padding(.leading, 14).padding(.trailing, 8)
        .frame(height: tall)
        .modifier(FloatingGlassCapsule())
    }

    /// كم مضى من أيّامه من كم
    private func bar(_ d: (done: Int, total: Int, until: Int)) -> some View {
        ZStack {
            Capsule().fill(.black.opacity(theme.isDark ? 0.24 : 0.07))
            GeometryReader { g in
                Capsule().fill(theme.isDark ? Color(hex: 0x9cc7c9).opacity(0.42) : theme.tint.opacity(0.3)).frame(width: d.total > 0 && d.done > 0 ? max(16, g.size.width * CGFloat(d.done) / CGFloat(d.total)) : 0)
            }
            HStack(spacing: 2) { Text(verbatim: "\(d.done)"); Text(verbatim: "/").opacity(0.7); Text(verbatim: "\(d.total)") }
                .font(.postText(size: 10.5, weight: .bold)).monospacedDigit().foregroundStyle(theme.ink.opacity(0.85))
        }
        .frame(height: 17).clipShape(Capsule())
        .accessibilityElement(children: .ignore).accessibilityLabel(L("مضى \(d.done) من \(d.total) يومًا", "\(d.done) of \(d.total) days"))
    }

    private var add: some View {
        Button(action: addTerm) {
            Text(L("+ إضافة ترم", "+ Add term")).font(.postText(size: 13.5, weight: .bold)).foregroundStyle(theme.ink.opacity(0.95)).lineLimit(1).fixedSize()
                .padding(.horizontal, 20).frame(height: tall)
                .overlay(Capsule().inset(by: 3.5).strokeBorder(theme.inkSoft.opacity(0.7), style: StrokeStyle(lineWidth: 1, dash: [3.5, 3])))
                .contentShape(Capsule())
        }
        .buttonStyle(PressScale())
        .modifier(FloatingGlassCapsule())
    }

    /// «30/8/2026»
    static func date(_ d: Date) -> String {
        let p = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: d)
        return "\(p.day ?? 1)/\(p.month ?? 1)/\(p.year ?? 2026)"
    }
}

/// «سوق المواد»: البحث نفسه، ونقرةٌ على مادة تضيفها للترم
struct AddCourseSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    let community: Community
    let term: String
    let existing: Set<String>
    @State private var query = ""
    @State private var added: Set<String> = []

    var body: some View {
        let cat = model.catalog(community)
        var f = CourseFilter(); f.query = query
        let list = Array(cat.filtered(f).prefix(200))
        return NavigationStack {
            List(list) { c in
                let has = existing.contains(c.code) || added.contains(c.code)
                Button {
                    guard !has else { return }
                    added.insert(c.code)
                    Task { await model.nook(community).apply(.addCourse(term, c.code)) }
                } label: {
                    HStack(spacing: 12) {
                        BookCover(course: c, imageURL: cat.coverURL(c.code), width: 38, tilt: 0)
                        VStack(alignment: .leading) {
                            Text(c.displayName).font(.plex(.subheadline, weight: .bold)).foregroundStyle(theme.ink)
                            Text(c.full ?? c.code).font(.plex(.caption)).foregroundStyle(theme.inkSoft).lineLimit(1)
                        }
                        Spacer()
                        Image(systemName: has ? "checkmark.circle.fill" : "plus.circle").foregroundStyle(has ? Theme.ok : theme.tintText).font(.title3)
                    }
                }
                .listRowBackground(theme.surface)
            }
            .scrollContentBackground(.hidden)
            .background(theme.bg)
            .searchable(text: $query, prompt: L("ابحث عن مادة…", "Search courses…"))
            .navigationTitle(L("سوق المواد", "Course market"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(L("تم", "Done")) { dismiss() }.bold() } }
        }
    }
}

/// «إعدادات الترم»: الاسم والتاريخان وموادّه وحذفه — بلا زرّ حفظ، كلّ تغييرٍ يُطبَّق فورًا
struct TermSettingsSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let community: Community
    let term: NookStore.Term
    @State private var name = ""
    @State private var start = Date()
    @State private var end = Date().addingTimeInterval(86400 * 110)
    @State private var confirm = false

    var body: some View {
        let nook = model.nook(community)
        NavigationStack {
            Form {
                SwiftUI.Section(L("اسم الترم", "Term name")) {
                    TextField(L("اسم الترم", "Term name"), text: $name).fieldAlignment()

                }
                SwiftUI.Section(L("التاريخ", "Dates")) {
                    DatePicker(L("تاريخ البداية", "Start date"), selection: $start, displayedComponents: .date)
                    DatePicker(L("تاريخ النهاية", "End date"), selection: $end, in: start..., displayedComponents: .date)
                }
                SwiftUI.Section(L("مواد الترم", "Term courses") + " (\(term.codes.count))") {
                    ForEach(term.codes, id: \.self) { c in Text(model.catalog(community).course(c)?.displayName ?? c) }
                        .onDelete { idx in for i in idx { let c = term.codes[i]; Task { await nook.apply(.removeCourse(term.name, c)) } } }
                }
                SwiftUI.Section {
                    Button(L("حذف الترم", "Delete term"), role: .destructive) { confirm = true }
                }
            }
            .navigationTitle(L("إعدادات الترم", "Term settings"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(L("تم", "Done")) { commitDates(nook); dismiss() }.bold() } }
            .confirmationDialog(L("حذف الترم؟ لا يمكن التراجع.", "Delete the term? This can't be undone."), isPresented: $confirm, titleVisibility: .visible) {
                Button(L("حذف", "Delete"), role: .destructive) { Task { await nook.apply(.deleteTerm(term.name)) }; dismiss() }
            }
        }
        .onAppear {
            name = term.name
            if let s = term.start { start = s }
            if let e = term.end { end = e }
        }
    }

    private func commitDates(_ nook: NookStore) {
        let rename = name != term.name && !name.isEmpty
        let oldS: String? = term.start.map { NookStore.dayString($0) }
        let oldE: String? = term.end.map { NookStore.dayString($0) }
        let datesChanged = oldS != NookStore.dayString(start) || oldE != NookStore.dayString(end)
        let (old, new, s, e) = (term.name, name, start, end)
        Task {
            if rename { await nook.apply(.renameTerm(old, new)) }
            if datesChanged { await nook.apply(.setDates(rename ? new : old, s, e)) }
        }
    }
}
