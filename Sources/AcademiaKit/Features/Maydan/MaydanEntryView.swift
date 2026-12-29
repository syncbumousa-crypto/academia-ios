import SwiftUI

/// مساهمةٌ في «الميدان»: صفٌّ مطويٌّ على أرض الصفحة، ينفتح في مكانه لوحًا بعد لوح
struct MaydanEntryView: View {
    @Environment(\.theme) private var theme
    @Environment(\.horizontalSizeClass) private var hSize
    let entry: MaydanEntry
    let store: CourseStore
    let course: Course
    let community: Community
    @Binding var showAccount: Bool
    var onEdit: (() -> Void)? = nil

    @State private var width: CGFloat = 0

    var body: some View {
        let state = MaydanStates.shared.state(entry)
        let compact = hSize == .compact
        VStack(spacing: 0) {
            if width > 0 {
                MaydanSheet(entry: entry, state: state, store: store, course: course, community: community, width: width, compact: compact,
                            showAccount: $showAccount, onEdit: onEdit)
            } else {
                Color.clear.frame(height: 200)
            }
        }
        .frame(maxWidth: .infinity, alignment: .top)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .padding(.vertical, compact ? 10 : 20)
        .task { await state.loadComments(community) }
        .fullScreenCover(isPresented: Binding(get: { state.maximized }, set: { state.maximized = $0 })) {
            MaydanFull(entry: entry, state: state, store: store, course: course, community: community, showAccount: $showAccount, onEdit: onEdit)
                .themed(.community(community))
        }
    }
}

/// مساهمتي وهي تُكتب، في مكانها من القائمة: الصفُّ نفسُه بألواحه نفسِها، والأربعُ مساحاتٍ ظاهرةٌ ولو كانت خالية
struct MaydanEditor: View {
    @Environment(\.horizontalSizeClass) private var hSize
    let draft: MaydanDraft
    let store: CourseStore
    let course: Course
    let community: Community
    @Binding var showAccount: Bool
    @State private var width: CGFloat = 0

    var body: some View {
        let state = draft.state
        let compact = hSize == .compact
        VStack(spacing: 0) {
            if width > 0 {
                MaydanSheet(entry: state.entry, state: state, store: store, course: course, community: community, width: width, compact: compact, showAccount: $showAccount)
            } else { Color.clear.frame(height: 200) }
        }
        .frame(maxWidth: .infinity, alignment: .top)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .padding(.vertical, compact ? 10 : 20)
        .background { ScrollIntoView() }
        .fullScreenCover(isPresented: Binding(get: { state.maximized }, set: { state.maximized = $0 })) {
            MaydanFull(entry: state.entry, state: state, store: store, course: course, community: community, showAccount: $showAccount)
                .themed(.community(community))
        }
    }
}

/// ما يُسأل عنه في التحرير: من يرى المساهمة، والخروجُ بلا حفظ، ونافذةُ البطاقة
struct EditAsks: ViewModifier {
    let draft: MaydanDraft?
    let store: CourseStore
    let community: Community
    let course: Course
    /// النافذةُ الظاهرة الآن (الصفحةُ أو التكبير) هي وحدَها التي تَسأل
    let live: Bool

    /// ميدانُ الركن يُعلَّق عليه هذا قبل أن يصل ما فيه: فلا يُبنى ما تحته من جديدٍ حين يصل، ولا تنقطع حركةُ فتحه
    var steady = false

    @ViewBuilder func body(content: Content) -> some View {
        if steady || draft != nil { asking(content) } else { content }
    }

    private func asking(_ content: Content) -> some View {
        content
            .disabled(draft?.sending == true)
            .fullScreenCover(item: Binding(get: { live ? draft?.asking : nil }, set: { if live { draft?.asking = $0 } })) { kind in
                if let d = draft {
                    VisibilityAsk(title: kind == .finish ? L("من يرى مساهمتك؟", "Who sees your contribution?") : L("وضع المساهمة", "Contribution status"), current: d.status) { v in
                        d.setStatus(v)
                        if kind == .finish { d.send(store) }
                    }
                    .presentationBackground(Color.black.opacity(0.45))
                    .themed(.community(community))
                }
            }
            .confirmationDialog(L("إلغاء التعديل؟", "Discard your changes?"), isPresented: Binding(get: { live && draft?.discarding == true }, set: { draft?.discarding = $0 }), titleVisibility: .visible) {
                Button(L("تجاهل ما كتبته", "Discard changes"), role: .destructive) { draft?.drop() }
                Button(L("متابعة الكتابة", "Keep editing"), role: .cancel) {}
            }
            .sheet(item: Binding(get: { live ? draft?.editor : nil }, set: { if live, let d = draft { let was = d.editor; d.editor = $0; if $0 == nil, let was, was.area == .summary { d.sweep(was.id) } } })) { e in
                if let d = draft { CardEditorView(edit: e, draft: d, community: community, course: course).themed(.community(community)) }
            }
    }
}

/// الرأسُ فالخطُّ فالألواحُ فالتذييل — هي هي في الصفحة وفي التكبير
struct MaydanSheet: View {
    @Environment(\.theme) private var theme
    let entry: MaydanEntry
    let state: MaydanState
    let store: CourseStore
    let course: Course
    let community: Community
    let width: CGFloat
    let compact: Bool
    /// ارتفاعُ الشاشة في التكبير: تملؤه الألواح
    var full = false
    @Binding var showAccount: Bool
    var onEdit: (() -> Void)?
    @State private var error: String?
    @State private var confirmDelete = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !(state.isOpen && state.headFolded) {
                VStack(alignment: .leading, spacing: 0) {
                    MaydanHead(entry: entry, state: state, store: store, community: community, width: width, compact: compact,
                               showAccount: $showAccount, error: $error, onEdit: onEdit, onDelete: { confirmDelete = true }, onOpen: open)
                    if compact { PhoneFrames(entry: entry, state: state, width: width, onOpen: open).padding(.top, 14) }
                }
                .overlay(alignment: .topLeading) { if state.isOpen { MaximizeArc(on: full, size: compact ? 40 : 46, action: toggleFull).transition(.opacity) } }
                .padding(.bottom, state.isOpen ? (compact ? 6 : 8) : 0)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
            if state.isOpen {
                GripLine(label: state.headFolded ? L("إظهار الرأس", "Show header") : L("طيّ الرأس", "Fold header")) {
                    withAnimation(Motion.morph) { state.headFolded.toggle() }
                }
                .overlay(alignment: .leading) {
                    if state.headFolded { MaximizeChip(on: full, action: toggleFull).transition(.opacity) }
                }
                .transition(.opacity)
                .padding(.bottom, compact ? 0 : 3)
                if full {
                    GeometryReader { g in
                        ScrollView(.vertical, showsIndicators: false) { board(fill: g.size.height) }
                            .scrollBounceBehavior(.basedOnSize)
                            .holdsStill()
                    }
                } else if state.maximized {
                    // المساهمةُ في النافذة المكبَّرة: لا مشغّلٌ ثانٍ ولا كتابٌ ثانٍ تحتها
                    Color.clear.frame(height: 320)
                } else {
                    board(fill: nil)
                }
                if let d = state.draft { EditFoot(draft: d, community: community, compact: compact) }
                else { MaydanFoot(entry: entry, state: state, code: store.key, community: community, course: course, compact: compact, showAccount: $showAccount) }
            }
            if let error = state.draft?.error ?? error { Text(error).font(.plex(.caption)).foregroundStyle(Theme.danger).padding(.top, 6) }
        }
        .confirmationDialog(L("حذف مشاركتي؟", "Delete my contribution?"), isPresented: $confirmDelete, titleVisibility: .visible) {
            Button(L("حذف", "Delete"), role: .destructive) { Task { do { try await store.delete(entry.post) } catch { self.error = error.localizedDescription } } }
        }
        .modifier(EditAsks(draft: state.draft, store: store, community: community, course: course, live: full == state.maximized))
    }

    private func board(fill: CGFloat?) -> some View {
        MaydanBoard(entry: entry, state: state, store: store, community: community, course: course, width: width, compact: compact, fill: fill, showAccount: $showAccount)
    }

    private func open(_ a: PackArea) { withAnimation(Motion.pane) { state.toggle(a) } }
    private func toggleFull() {
        if !state.maximized && compact { state.headFolded = true }
        if state.maximized { state.headFolded = false }
        state.maximized.toggle()
    }
}

/// قوسٌ صغيرٌ على كتف الصورة: يملأ النافذة بالمساهمة وحدَها، وضغطُه ثانيةً يعيدها إلى صفّها
struct MaximizeArc: View {
    @Environment(\.theme) private var theme
    let on: Bool
    let size: CGFloat
    var action: () -> Void
    var body: some View {
        let r = size / 2 + 10.5
        let dark = theme.isDark
        ZStack {
            ArcPiece(radius: r, from: -57, to: -31).stroke(dark ? Color(hex: 0x2f3a3d) : Color(hex: 0xdce3e5), style: StrokeStyle(lineWidth: 8, lineCap: .round))
            ForEach([-48.0, -40.0], id: \.self) { a in
                let t = a * .pi / 180
                Circle().fill(dark ? Color(hex: 0xaeb9bc) : Color(hex: 0x5d6b82)).frame(width: 2.8, height: 2.8)
                    .offset(x: r * CGFloat(cos(t)), y: r * CGFloat(sin(t)))
            }
        }
        .frame(width: size, height: size)
        .contentShape(Circle().inset(by: size / 2 - 20).offset(x: size / 2 + 2, y: -size / 2 - 2))
        .onTapGesture(perform: action)
        .accessibilityElement()
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(on ? L("تصغير", "Shrink") : L("تكبير", "Maximise"))
        .accessibilityAction { action() }
        // الكتفُ البعيد عن الاسم: اليمينُ بالعربيّة
        .scaleEffect(x: L10n.current == .ar ? 1 : -1)
        .environment(\.layoutDirection, .leftToRight)
    }
}

private struct ArcPiece: Shape {
    let radius: CGFloat
    let from: Double
    let to: Double
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.addArc(center: CGPoint(x: r.midX, y: r.midY), radius: radius, startAngle: .degrees(from), endAngle: .degrees(to), clockwise: false)
        return p
    }
}

/// والرأسُ مطويّ: القوسُ نفسُه على طرف الخطّ
struct MaximizeChip: View {
    @Environment(\.theme) private var theme
    let on: Bool
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            Group { if on { Image(systemName: "arrow.down.forward.and.arrow.up.backward").font(.system(size: 13, weight: .semibold)) } else { GlyphIcon("full", size: 16) } }
                .foregroundStyle(theme.pack.soft)
                .frame(width: 44, height: 30)
                .background(theme.bg)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(on ? L("تصغير", "Shrink") : L("تكبير", "Maximise"))
    }
}

/// التكبير: النافذةُ للمساهمة وحدَها، بالرأس نفسِه والألواح نفسِها
struct MaydanFull: View {
    @Environment(\.theme) private var theme
    @Environment(\.horizontalSizeClass) private var hSize
    let entry: MaydanEntry
    let state: MaydanState
    let store: CourseStore
    let course: Course
    let community: Community
    @Binding var showAccount: Bool
    var onEdit: (() -> Void)?
    var body: some View {
        let compact = hSize == .compact
        let side: CGFloat = compact ? 14 : 24
        GeometryReader { g in
            MaydanSheet(entry: entry, state: state, store: store, course: course, community: community, width: max(200, g.size.width - 2 * side), compact: compact,
                        full: true, showAccount: $showAccount, onEdit: onEdit)
                .padding(.horizontal, side)
                .padding(.top, compact ? 8 : 18).padding(.bottom, compact ? 4 : 14)
                .frame(width: g.size.width, height: g.size.height, alignment: .top)
        }
        .background(theme.bg.ignoresSafeArea())
        // أُغلقت آخرُ مساحة: يعود الصفُّ إلى مكانه
        .onChange(of: state.isOpen) { _, open in if !open { state.maximized = false } }
    }
}

/// تذييلُ اللوحة: أدواتُ المساحة الملموسة وحدَها (البنكُ: ما حُدِّد واختبارُه · المراجعُ: المصدرُ المفتوح)
struct MaydanFoot: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    let entry: MaydanEntry
    let state: MaydanState
    /// مفتاحُ المادة كما في الموقع (وللمعمل مفتاحُه)
    let code: String
    let community: Community
    let course: Course
    let compact: Bool
    @Binding var showAccount: Bool
    @State private var exam: ExamLaunch?

    var body: some View {
        let area = state.focus.flatMap { state.isOpen($0) ? $0 : nil }
        Group {
            if area == .bank || (area == .references && !entry.pack.references.isEmpty) || (area == .summary && !entry.pack.summary.isEmpty) {
                VStack(spacing: 0) {
                    GripLine(label: state.footFolded ? L("إظهار الأدوات", "Show tools") : L("طيّ الأدوات", "Fold tools")) {
                        withAnimation(Motion.morph) { state.footFolded.toggle() }
                    }
                    if !state.footFolded {
                        Group { if area == .bank { bank } else if area == .summary { summary.frame(maxWidth: .infinity) } else { sources } }
                            .padding(.top, 2)
                            .transition(.opacity.combined(with: .offset(y: -6)))
                    }
                }
                .transition(.opacity)
            }
        }
        .animation(Motion.morph, value: area)
        .sheet(item: $exam) { l in
            ExamWindow(launch: l, community: community)
                .presentationDetents([.large])
                .themed(.community(community))
        }
    }

    /// أدواتُ طريقة العرض، ومعها كبسولةُ اللغة — وإن انبسطت في الضيق أخذت السطرَ وحدَها
    private var summary: some View {
        VStack(spacing: 6) {
            ViewThatFits(in: .horizontal) {
                summaryRow
                ScrollView(.horizontal, showsIndicators: false) { summaryRow.padding(.horizontal, 2) }
            }
            if let l = state.machineFrom { MachineMark(from: l) }
        }
    }
    private var summaryRow: some View {
        HStack(spacing: 7) {
            if !(compact && state.tongueOpen) {
                if board { BoardZoom(state: state) } else if papers { PaperMap(state: state) } else if hides { HideAll(state: state) }
            }
            LangSeg(state: state)
        }
        .padding(.vertical, 2).fixedSize()
    }

    /// «إخفاء الكل» للجدول وحدَه
    private var hides: Bool { state.summaryView == .table && state.folder != nil && !state.concepts.isEmpty }

    /// وللّوحة كبسولةُ التكبير
    private var board: Bool { state.summaryView == .tree && state.boardFrame != nil }
    /// وللأوراق خريطةُ مربّعاتها
    private var papers: Bool { state.summaryView == .cards && state.folder != nil && !state.concepts.isEmpty }

    // MARK: البنك

    /// رؤوسُ التحديد: المجلدُ المحدَّد كلُّه يُذكر وحدَه لا بأوراقه
    private var roots: [PackNode] {
        func walk(_ ns: [PackNode]) -> [PackNode] {
            ns.flatMap { n -> [PackNode] in
                switch state.pickState(n) {
                case true?: return [n]
                case nil: return walk(n.children)
                default: return []
                }
            }
        }
        return walk(entry.pack.bank)
    }

    private var bank: some View {
        let xs = roots
        let leaves = state.readable(xs.leaves).count
        let folders = xs.reduce(0) { $0 + $1.folderCount }
        let none = leaves == 0
        return HStack(spacing: 0) {
            HStack(spacing: compact ? 9 : 14) {
                count("folder", folders); count("cards", leaves)
            }
            .padding(.horizontal, compact ? 11 : 16)
            split
            if none {
                Text(L("لم يتم تحديد أسئلة بعد", "No questions selected yet")).font(.postText(size: 12.5, weight: .semibold)).foregroundStyle(theme.pack.count.opacity(0.75))
                    .lineLimit(1).minimumScaleFactor(0.75).padding(.horizontal, compact ? 8 : 14)
            } else {
                button(L("إلغاء التحديد", "Clear"), nil, theme.pack.soft) { withAnimation(Motion.micro) { state.clearPicks(.bank) } }
            }
            split
            button(L("اختبر نفسك", "Test yourself"), "test", theme.pack.gold) {
                let title = xs.count == 1 ? xs[0].title : (entry.pack.title ?? L("بنك الأسئلة", "Question bank"))
                exam = ExamLaunch(entry, code: code, title: title, items: state.readable(xs.leaves).compactMap(ExamItem.init))
            }
            .disabled(none).opacity(none ? 0.35 : 1)
            split
            if let u = share(xs), !none {
                ShareLink(item: u) { label(compact ? nil : L("شارك الرابط", "Share link"), "link").foregroundStyle(theme.pack.count) }
                    .buttonStyle(PressScale()).accessibilityLabel(L("شارك الرابط", "Share link"))
            } else {
                label(compact ? nil : L("شارك الرابط", "Share link"), "link").foregroundStyle(theme.pack.count).opacity(0.35)
            }
        }
        .frame(height: 40)
        .background(Capsule().fill(theme.isDark ? Color(hex: 0x20292d) : .white).shadow(color: .black.opacity(theme.isDark ? 0.3 : 0.08), radius: 8, y: 4))
        .overlay(Capsule().strokeBorder(theme.pack.line, lineWidth: 1))
        .frame(maxWidth: .infinity)
    }

    private var split: some View { Rectangle().fill(theme.pack.line).frame(width: 1, height: 18) }

    private func count(_ g: String, _ n: Int) -> some View {
        HStack(spacing: 5) {
            GlyphIcon(g, size: 16).scaleEffect(x: g == "folder" && L10n.current == .ar ? -1 : 1)
            Text(verbatim: "\(n)").font(.postText(size: 13.5, weight: .bold)).monospacedDigit()
        }
        .foregroundStyle(theme.pack.count)
    }

    private func label(_ t: String?, _ g: String?) -> some View {
        HStack(spacing: 7) {
            if let g { GlyphIcon(g, size: 17) }
            if let t { Text(t).font(.postText(size: 13, weight: .bold)).lineLimit(1) }
        }
        .padding(.horizontal, compact ? 10 : 15).frame(height: 40).contentShape(Rectangle())
    }

    private func button(_ t: String, _ g: String?, _ c: Color, _ act: @escaping () -> Void) -> some View {
        Button(action: act) { label(t, g).foregroundStyle(c) }.buttonStyle(PressScale())
    }

    /// رابطُ الموقع نفسُه: يحمل المادّةَ والمساهمةَ ورؤوسَ التحديد (‎#exam=‎)
    private func share(_ xs: [PackNode]) -> URL? {
        let o: [String: JSONValue] = ["v": .number(1), "c": .string(course.code), "p": .string(entry.post.id), "s": .array(xs.map { .string($0.id) }),
                                      "t": .string(""), "d": .string(""), "n": .string(model.session.isSignedIn ? (entry.post.uid == model.session.uid ? entry.post.authorName : "") : "")]
        guard let d = try? JSONEncoder().encode(JSONValue.object(o)), let t = String(data: d, encoding: .utf8) else { return nil }
        let safe = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_.!~*'()"))
        guard let q = t.addingPercentEncoding(withAllowedCharacters: safe) else { return nil }
        let place = community == .maslakh ? "Almaslakh" : community == .mudarraj ? "Almudarraj" : "TheHive"
        return URL(string: "https://acdemia.com/\(place)/#exam=\(q)")
    }

    // MARK: المصدر

    private var source: some View {
        let files = entry.pack.references
        return HStack(spacing: 0) {
            if files.count > 1 {
                Menu {
                    ForEach(Array(files.enumerated()), id: \.element.id) { i, f in
                        Button { withAnimation(Motion.morph) { state.source = i; state.page = 0 } } label: {
                            Label(f.title, systemImage: i == state.source ? "checkmark" : "doc.text")
                        }
                    }
                } label: { name(menu: true) }
            } else { name(menu: false) }
            if state.bookOpen {
                split
                if runs, compact {
                    Button { withAnimation(Motion.pane) { state.bookOpen = false } } label: {
                        Image(systemName: "xmark").font(.system(size: 12, weight: .bold)).foregroundStyle(theme.pack.soft).frame(width: 40, height: 40).contentShape(Rectangle())
                    }
                    .buttonStyle(PressScale()).accessibilityLabel(L("أغلق الكتاب", "Close book"))
                } else {
                    button(L("أغلق الكتاب", "Close book"), nil, theme.pack.soft) { withAnimation(Motion.pane) { state.bookOpen = false } }
                }
            }
        }
        .frame(height: 40)
        .background(Capsule().fill(theme.isDark ? Color(hex: 0x20292d) : .white).shadow(color: .black.opacity(theme.isDark ? 0.3 : 0.08), radius: 8, y: 4))
        .overlay(Capsule().strokeBorder(theme.pack.line, lineWidth: 1))
    }

    /// الصفحاتُ المتتالية: المصدرُ يمينًا وكبسولةُ التكبير يسارًا
    private var runs: Bool { state.bookOpen && state.bookMode == .scroll && state.file.flatMap { BookShelf.shared.document($0) } != nil }

    private var sources: some View {
        HStack(spacing: 8) {
            source
            if runs { Spacer(minLength: 0); SheetZoom(state: state) }
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, runs ? 14 : 0)
    }

    @ViewBuilder private func name(menu: Bool) -> some View {
        if let f = state.file {
            HStack(spacing: 8) {
                GlyphIcon(f.isProtected ? "lock" : "page", size: 16).foregroundStyle(PackArea.references.tone(theme.isDark))
                Text(f.title).font(.postText(size: 13, weight: .bold)).foregroundStyle(theme.pack.name).lineLimit(1).truncationMode(.middle).hug(compact ? (runs ? 116 : 170) : 300)
                if menu { Image(systemName: "chevron.down").font(.system(size: 9, weight: .bold)).foregroundStyle(theme.pack.soft) }
            }
            .padding(.horizontal, 15).frame(height: 40).contentShape(Rectangle())
        }
    }
}
