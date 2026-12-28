import SwiftUI

/// بابُ «الركن»: موادُّ ترمك. في مجتمعه ترمُه كاملًا، وفي أكاديميا (‎nil‎) أركانُ المجتمعات كلِّها. وللزائر دعوةٌ إلى الدخول
struct NookTab: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    @Environment(\.horizontalSizeClass) private var hSize
    let community: Community?
    @Binding var showAccount: Bool
    @State private var path: [Course] = []
    @State private var term: String?

    private var all: [Community] { community.map { [$0] } ?? Community.allCases }
    /// جنبه الشريطُ الجانبيّ ودائرتُه
    private var desk: Bool { hSize != .compact && community != nil }

    var body: some View {
        NavigationStack(path: $path) {
            ZStack {
                ScreenBackground()
                ScrollView {
                    Group {
                        if !model.session.isSignedIn { members }
                        else if let c = community { NookBoard(community: c, selectedTerm: $term) { path.append($0) } }
                        else { GlobalNookBoard() }
                    }
                    // الآيباد كالكمبيوتر: الأترامُ على سطر دائرة القائمة وبعدها، والموادُّ بعرض الصفحة تحتها
                    .padding(.leading, desk ? 66 : 0).padding(.trailing, desk ? 8 : 0).padding(.top, desk ? Rail.top + 2 : 0)
                    .padding(.bottom, hSize == .compact ? PhoneBar.tail : 40)
                    .returnsToTop()
                }
                .scrollIndicators(.hidden)
                .refreshable { await pull() }
                .barsFollowScroll()
            }
            .phoneTop(community?.brand.now ?? L("أكاديميا", "Academia"))
            .overlay(alignment: .top) { if desk { PadTop { EmptyView() } } }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: Course.self) { c in
                if let community { CourseView(community: community, course: c, showAccount: $showAccount) }
            }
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

/// «الركن» في مجتمعه: هنا تبني ترمك — تضيف موادك وتتابع غيابك ودرجاتك وتقدّمك
struct NookBoard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    @Environment(\.horizontalSizeClass) private var hSize
    let community: Community
    @Binding var selectedTerm: String?
    let open: (Course) -> Void

    @State private var addingTerm = false
    @State private var newTermName = ""
    @State private var showMarket = false
    @State private var termSettings: NookStore.Term? = nil

    var body: some View {
        let nook = model.nook(community)
        let cat = model.catalog(community)
        VStack(alignment: .leading, spacing: 16) {
            termBar(nook)
            if let term = nook.terms.first(where: { $0.name == selectedTerm }) ?? nook.currentTerm {
                termFrame(term, nook: nook, cat: cat)
            } else {
                EmptyHint(symbol: "calendar.badge.plus", title: L("ابدأ بإضافة ترم", "Start by adding a term"),
                          action: (L("+ إضافة ترم", "+ Add term"), { addingTerm = true }))
            }
        }
        .padding(.top, hSize == .compact ? 16 : 0)
        .alert(L("ترم جديد", "New term"), isPresented: $addingTerm) {
            TextField(L("اسم الترم…", "Term name…"), text: $newTermName).fieldAlignment()
            Button(L("أضف", "Add")) {
                let n = newTermName.trimmingCharacters(in: .whitespaces)
                let name = n.isEmpty ? L("ترم جديد", "New term") : n
                newTermName = ""
                selectedTerm = name
                Task { await nook.apply(.addTerm(name)) }
            }
            Button(L("إلغاء", "Cancel"), role: .cancel) {}
        }
        .sheet(isPresented: $showMarket) {
            if let t = selectedTerm ?? nook.currentTerm?.name {
                AddCourseSheet(community: community, term: t, existing: Set(nook.terms.first { $0.name == t }?.codes ?? []))
                    .themed(.community(community))
            }
        }
        .sheet(item: $termSettings) { t in
            TermSettingsSheet(community: community, term: t).themed(.community(community))
                .presentationDetents([.medium, .large])
        }
    }

    private func termBar(_ nook: NookStore) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(nook.terms) { t in
                    let on = (selectedTerm ?? nook.currentTerm?.name) == t.name
                    Button {
                        if on { termSettings = t } else { withAnimation(Motion.morph) { selectedTerm = t.name } }
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 6) {
                                Text(t.name).font(.plex(.subheadline, weight: .bold))
                                if on {
                                    Image(systemName: "gearshape.fill").font(.system(size: 12))
                                        .accessibilityLabel(L("إعدادات الترم", "Term settings"))
                                }
                            }
                            if on, let p = t.progress {
                                ProgressView(value: p).tint(theme.onAccent.opacity(0.7)).frame(width: 90)
                            }
                        }
                        .padding(.horizontal, 14).frame(height: on ? 50 : 40)
                        .foregroundStyle(on ? theme.onAccent : theme.ink)
                        .background {
                            if on { Capsule().fill(theme.pill) } else { Capsule().fill(.clear) }
                        }
                        .glassCapsule()
                    }
                    .buttonStyle(.plain)
                }
                Button { addingTerm = true } label: {
                    Label(L("إضافة ترم", "Add term"), systemImage: "plus").font(.plex(.footnote, weight: .bold))
                        .padding(.horizontal, 14).frame(height: 40)
                        .overlay(Capsule().strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [4, 4])).foregroundStyle(theme.inkSoft))
                        .foregroundStyle(theme.ink)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 16)
        }
        .scrollClipDisabled()       // ظلُّ الكبسولات يكتمل ولا يُقصّ مستطيلًا
    }

    private func termFrame(_ term: NookStore.Term, nook: NookStore, cat: CatalogStore) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                // سطرٌ واحد: فيقرأ التاريخان مع الكلام من اليمين (من ثمّ إلى)
                Group {
                    if let s = term.start, let e = term.end {
                        Text(ArabicPlural.courses(term.codes.count)).font(.plex(.footnote, weight: .bold)) + Text(verbatim: " · \(ChatTime.day(s)) – \(ChatTime.day(e))").font(.plex(.footnote))
                    } else {
                        Text(ArabicPlural.courses(term.codes.count)).font(.plex(.footnote, weight: .bold))
                    }
                }
                .foregroundStyle(theme.inkSoft)
                Spacer()
                Button { selectedTerm = term.name; showMarket = true } label: {
                    Label(L("إضافة مادة", "Add course"), systemImage: "plus")
                        .font(.plex(.footnote, weight: .bold)).padding(.horizontal, 12).frame(height: 34)
                        .background(Capsule().fill(Theme.sunPlus)).foregroundStyle(theme.onAccent)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 18)

            if term.codes.isEmpty {
                Text(L("أضف مواد إلى ترمك من + بالأعلى.", "Add courses to your term from + above."))
                    .font(.plex(.subheadline)).foregroundStyle(theme.inkSoft)
                    .frame(maxWidth: .infinity).padding(30)
                    .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [5, 5])).foregroundStyle(theme.border))
                    .padding(.horizontal, 16)
            } else {
                // واحدةٌ في الصفّ في الجوال، وفي الآيباد ما وسع
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 340), spacing: 14, alignment: .top)], spacing: 14) {
                    ForEach(term.codes, id: \.self) { code in
                        let course = cat.course(code) ?? Course(code: code, ar: code)
                        CockpitCard(community: community, course: course, coverURL: cat.coverURL(code)) { open(course) }
                            .contextMenu {
                                Button(role: .destructive) { Task { await nook.apply(.removeCourse(term.name, code)) } } label: {
                                    Label(L("أزل من الترم", "Remove from term"), systemImage: "minus.circle")
                                }
                            }
                    }
                }
                .padding(.horizontal, 16)
            }
            if let e = nook.error { Text(e).font(.plex(.footnote)).foregroundStyle(Theme.danger).padding(.horizontal, 18) }
        }
    }
}

/// «قُمرة المادة» مصغّرةً: الكتاب، والدكتور المختار، وحاسبة الغياب، وأقرب بند درجات
struct CockpitCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    let community: Community
    let course: Course
    let coverURL: URL?
    var open: () -> Void
    @State private var abs = 0
    @State private var late = 0

    var body: some View {
        let store = CourseStoreCache.shared.store(community, course.code)
        let policyPost = store.posts(for: .abs, me: model.session.uid).first
        let policy = policyPost.map { AbsencePolicy($0.data) }
        VStack(alignment: .leading, spacing: 12) {
            Button(action: open) {
                HStack(spacing: 14) {
                    BookCover(course: course, imageURL: coverURL, width: 60, tilt: 0)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(course.displayName).font(.plex(.headline)).foregroundStyle(theme.ink)
                        Text(course.full ?? course.code).font(.plex(.caption)).foregroundStyle(theme.inkSoft).lineLimit(1)
                        if let d = store.doctors.first { Label(d.name, systemImage: "person.crop.rectangle").font(.plex(.caption, weight: .semibold)).foregroundStyle(theme.gold) }
                    }
                    Spacer()
                    Image(systemName: "chevron.forward").foregroundStyle(theme.inkSoft)
                }
            }
            .buttonStyle(.plain)

            if let policy, !community.hidesAbsence {
                let st = AbsenceState(policy: policy, absences: abs, lates: late)
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(st.sentence).font(.plex(.footnote, weight: .bold))
                            .foregroundStyle(st.status == .dn || st.status == .edge ? Theme.danger : st.status == .ded ? Theme.warn : theme.ink)
                        Spacer()
                        counter(L("غياب", "Abs"), $abs)
                        counter(L("تأخير", "Late"), $late)
                    }
                    AbsenceBeads(policy: policy, used: st.effective)
                }
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 12).fill(Color(hex: 0x2fdcbf).opacity(0.08)))
                .onChange(of: abs) { _, _ in model.nook(community).setMyAbsence(course.code, abs: abs, late: late) }
                .onChange(of: late) { _, _ in model.nook(community).setMyAbsence(course.code, abs: abs, late: late) }
            }
        }
        .padding(14)
        .surfaceCard()
        .task {
            let v = model.nook(community).myAbsence(course.code); abs = v.abs; late = v.late
            await store.load()
        }
    }

    private func counter(_ title: String, _ v: Binding<Int>) -> some View {
        HStack(spacing: 4) {
            Button { v.wrappedValue = max(0, v.wrappedValue - 1) } label: { Image(systemName: "chevron.down") }
            Text("\(title) \(v.wrappedValue)").font(.plex(.caption, weight: .bold)).monospacedDigit().lineLimit(1).fixedSize()
            Button { v.wrappedValue += 1 } label: { Image(systemName: "chevron.up") }
        }
        .font(.system(size: 11, weight: .bold))
        .padding(.horizontal, 8).frame(height: 28)
        .background(Capsule().fill(theme.ink.opacity(0.06)))
        .foregroundStyle(theme.ink)
        .buttonStyle(.plain)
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
