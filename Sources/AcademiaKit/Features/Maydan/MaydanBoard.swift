import SwiftUI

/// ارتفاعُ نافذة التطبيق (لا الشاشة: فالآيباد يقسمها)
@MainActor
enum AppWindow {
    static var size: CGSize {
        let w = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first?.keyWindow?.bounds.size
        return w ?? CGSize(width: 390, height: 844)
    }
}

/// لوحةُ المساهمة المفتوحة: الألواحُ جنبًا إلى جنب بقاعدة الكمبيوتر نفسِها، والمغلقةُ أيقوناتٌ في الشقوق.
/// كلُّ شيءٍ هنا من اليسار بإحداثيّاتٍ صريحة، والمحتوى داخل لوحه يعود إلى اتّجاه اللغة
struct MaydanBoard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    let entry: MaydanEntry
    let state: MaydanState
    let store: CourseStore
    let community: Community
    let course: Course
    let width: CGFloat
    let compact: Bool
    /// ارتفاعٌ تملؤه الألواح (وضع التكبير)
    var fill: CGFloat? = nil
    /// ميدانُ الركن: مقفلةً كلُّها خاناتٌ في إطارها، والمضغوطةُ تصير لوحَها في مكانها وأخواتُها ينكمشن أيقوناتٍ في الشقّين — وإقفالُ آخرها يعيدها
    var tiles = false
    /// خانةٌ ضُغطت وما فيها لم يصل بعد
    var going: PackArea? = nil
    var onTile: (PackArea) -> Void = { _ in }
    @Binding var showAccount: Bool

    /// بتلةُ طرق العرض المفتوحة
    @State private var petal: PackArea?
    @State private var dragFrom: CGFloat?

    private var rtl: Bool { L10n.current == .ar }
    private var areas: [PackArea] { tiles ? PackArea.ordered : state.areas }
    private var resting: Bool { tiles && state.open.isEmpty }

    private var layout: BoardLayout {
        let h = AppWindow.size.height
        let limit = min(560, max(400, h * (compact ? 0.6 : 0.64)))
        let rest = tiles ? BoardLayout.Tiles(height: compact ? 128 : 230, gap: compact ? 9 : 14, main: compact ? 1.4 : 1.9, lift: compact ? 12 : 17) : nil
        return BoardLayout(areas: areas, state: state, width: width, rtl: rtl, limit: limit, fill: fill, tiles: rest) { a in
            state.treeHeight(a)
        }
    }

    var body: some View {
        let lay = layout
        ZStack(alignment: .topLeading) {
            ForEach(areas) { a in pane(a, lay) }
            ForEach(areas) { a in
                if state.isOpen(a), let p = lay.panes[a] { content(a, p, lay) }
            }
            ForEach(lay.grips) { g in splitter(g, lay) }
            ForEach(areas) { a in
                if state.isOpen(a), let p = lay.panes[a] { corners(a, p) }
            }
            if resting { names(lay) }
            ForEach(areas) { a in icon(a, lay) }
            if resting { ForEach(areas) { a in door(a, lay) } }
            if let a = petal, let p = lay.panes[a] { petalLayer(a, p, lay) }
        }
        .frame(width: width, height: lay.height, alignment: .topLeading)
        .environment(\.layoutDirection, .leftToRight)
        .onChange(of: state.open) { _, _ in petal = nil }
    }

    // MARK: الخاناتُ وهي مقفلة

    /// أسماؤها والمقابضُ بينها: تذوب أوّلَ الفتح، وتعود في آخر الإغلاق
    private func names(_ lay: BoardLayout) -> some View {
        ZStack(alignment: .topLeading) {
            ForEach(areas) { a in
                if let b = lay.panes[a]?.box {
                    Text(a.title.now).font(.display(size: compact ? 15 : 21, weight: .bold)).foregroundStyle(a.tone(theme.isDark)).lineLimit(1).minimumScaleFactor(0.7)
                        .frame(width: max(0, b.width - 8), height: 30).offset(x: b.minX + 4, y: b.midY + (compact ? 7 : 12))
                }
            }
            ForEach(lay.marks, id: \.self) { x in
                Capsule().fill(theme.ink.opacity(theme.isDark ? 0.13 : 0.1)).frame(width: compact ? 2.5 : 3, height: compact ? 40 : 54)
                    .offset(x: x - 1.5, y: lay.height / 2 - (compact ? 20 : 27))
            }
        }
        .frame(width: lay.width, height: lay.height, alignment: .topLeading)
        .allowsHitTesting(false).accessibilityHidden(true)
        .transition(.asymmetric(insertion: .opacity.animation(.easeOut(duration: 0.22).delay(0.24)), removal: .opacity.animation(.easeIn(duration: 0.1))))
    }

    private func door(_ a: PackArea, _ lay: BoardLayout) -> some View {
        let b = lay.panes[a]?.box ?? .zero
        return Button { onTile(a) } label: { Color.clear.contentShape(Rectangle()) }
            .buttonStyle(TilePress(tint: a.tone(theme.isDark)))
            .frame(width: b.width, height: b.height).offset(x: b.minX, y: b.minY)
            .accessibilityLabel(L("فتح \(a.name)", "Open \(a.name)"))
            .transition(.identity)
    }

    // MARK: الألواح

    private func ground(_ a: PackArea) -> Color {
        if resting { return a.tone(theme.isDark).opacity(theme.isDark ? 0.14 : 0.12) }
        if tiles, !state.isOpen(a) { return theme.pack.pane.opacity(0) }
        return state.focus == a && state.open.count > 1 ? theme.pack.paneOn : theme.pack.pane
    }

    private func pane(_ a: PackArea, _ lay: BoardLayout) -> some View {
        let vec = lay.panes[a]?.vec ?? .zero
        let on = state.focus == a && state.open.count > 1
        return PaneShape(vec: vec)
            .fill(ground(a))
            .overlay { if !theme.isDark { PaneShape(vec: vec).stroke(theme.pack.line.opacity(on ? 1 : 0), lineWidth: 1) } }
            .animation(.easeOut(duration: 0.22), value: on)
            .frame(width: lay.width, height: max(1, lay.height))
            .contentShape(PaneShape(vec: vec))
            .onTapGesture { state.focus = a }
    }

    private func content(_ a: PackArea, _ p: BoardLayout.Pane, _ lay: BoardLayout) -> some View {
        ZStack(alignment: .topLeading) {
            PaneBody(area: a, entry: entry, state: state, store: store, community: community, course: course,
                     size: p.box.size, notchStart: p.notchStart, notchEnd: p.notchEnd, compact: compact, showAccount: $showAccount)
                .environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight)
                .frame(width: p.box.width, height: p.box.height)
                .offset(x: p.box.minX, y: p.box.minY)
            if !p.band.isNull {
                FolderStrip(entry: entry, state: state, community: community, width: p.band.width)
                    .environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight)
                    .frame(width: p.band.width, height: p.band.height)
                    .offset(x: p.band.minX, y: p.band.minY)
            }
        }
        .frame(width: lay.width, height: max(1, lay.height), alignment: .topLeading)
        .clipShape(PaneShape(vec: p.vec))
        .contentShape(PaneShape(vec: p.vec))
        .simultaneousGesture(TapGesture().onEnded { if state.focus != a { state.focus = a } })
        // المحتوى يظهر بعد أن يأخذ لوحُه مكانه (والخانةُ التي تصير لوحًا طريقُها أطول)، ويخفت قبل أن ينطوي
        .transition(.asymmetric(insertion: .opacity.animation(.easeOut(duration: 0.24).delay(tiles && state.open.count == 1 ? 0.32 : 0.2)), removal: .opacity.animation(.easeIn(duration: 0.12))))
    }

    // MARK: الزوايا

    @ViewBuilder private func corners(_ a: PackArea, _ p: BoardLayout.Pane) -> some View {
        let b = p.band.isNull ? p.box : p.band
        let start = rtl ? b.maxX - 40 : b.minX
        let end = rtl ? b.minX : b.maxX - 40
        Group {
            if let o = options(a) {
                ViewArcs(area: a, count: o.count, active: o.firstIndex { $0.id == activeOption(a) } ?? 0) {
                    withAnimation(Motion.micro) { petal = petal == a ? nil : a }
                }
                .scaleEffect(x: rtl ? 1 : -1)
                .offset(x: start, y: b.minY)
            }
            if state.countsTime(a) {
                CountTimeBeads(area: a, timed: state.timed.contains(a)) { state.toggleTime(a) }
                    .scaleEffect(x: rtl ? 1 : -1)
                    .offset(x: end, y: b.minY)
            }
        }
        .transition(.opacity.animation(.easeOut(duration: 0.2).delay(tiles && state.open.count == 1 ? 0.32 : 0.16)))
    }

    private func options(_ a: PackArea) -> [ViewPetal.Option]? {
        switch a {
        case .videos: return nil
        case .references: return MaydanState.BookMode.allCases.map { .init(id: $0.rawValue, glyph: $0.glyph, title: $0.title.now) }
        case .summary: return MaydanState.SummaryView.allCases.map { .init(id: $0.rawValue, glyph: $0.glyph, title: $0.title.now) }
        case .bank: return [.init(id: "bank", glyph: "test", title: L("بنك الأسئلة", "Question bank")), .init(id: "log", glyph: "log", title: L("سجل الاختبارات", "Test log"))]
        }
    }

    private func activeOption(_ a: PackArea) -> String {
        switch a {
        case .videos: return ""
        case .references: return state.bookMode.rawValue
        case .summary: return state.summaryView.rawValue
        case .bank: return state.bankTab.rawValue
        }
    }

    private func petalLayer(_ a: PackArea, _ p: BoardLayout.Pane, _ lay: BoardLayout) -> some View {
        let b = p.band.isNull ? p.box : p.band
        return ZStack(alignment: .topLeading) {
            Color.black.opacity(0.001).frame(width: lay.width + 60, height: lay.height + 60).offset(x: -30, y: -30)
                .onTapGesture { withAnimation(.easeOut(duration: 0.16)) { petal = nil } }
            ViewPetal(area: a, options: options(a) ?? [], active: activeOption(a)) { id in
                state.choose(a, id)
                withAnimation(.easeOut(duration: 0.18)) { petal = nil }
            }
            .scaleEffect(x: rtl ? 1 : -1)
            .offset(x: rtl ? b.maxX - 110 : b.minX, y: b.minY)
        }
        .transition(.opacity)
    }

    // MARK: الأيقونات

    /// أيقونةُ المساحة واحدةٌ أينما كانت: في شقّها وهي مغلقة (ضغطُها يفتح)، وفي رأس لوحها وهي مفتوحة (ضغطُها يغلق) —
    /// فتطير بينهما
    private func icon(_ a: PackArea, _ lay: BoardLayout) -> some View {
        let at = lay.icons[a] ?? .zero
        let open = state.isOpen(a), rest = resting
        let dark = theme.isDark
        return Button {
            withAnimation(Motion.pane) { state.toggle(a) }
        } label: {
            ZStack {
                if open { headGlyph(a).transition(.opacity) }
                else if rest, going == a { ProgressView().tint(a.tone(dark)).transition(.opacity) }
                else { SiteIcon(name: a.site, filled: true, size: 18).scaleEffect(rest ? (compact ? 1.5 : 1.9) : 1).transition(.opacity) }
            }
            .foregroundStyle(a.tone(dark))
            .frame(width: open ? 34 : 40, height: open ? 32 : 36)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressScale())
        .offset(x: at.x - (open ? 17 : 20), y: at.y - (open ? 16 : 18))
        .allowsHitTesting(!rest).accessibilityHidden(rest)
        .accessibilityLabel(open ? L("إغلاق \(a.name)", "Close \(a.name)") : L("فتح \(a.name)", "Open \(a.name)"))
        .sensoryFeedback(.impact(weight: .light), trigger: open)
    }

    @ViewBuilder private func headGlyph(_ a: PackArea) -> some View {
        switch a {
        case .videos: SiteIcon(name: "vid", filled: true, size: 19)
        case .references: GlyphIcon(state.bookMode.glyph, size: 15)
        case .summary: GlyphIcon(state.summaryView.glyph, size: 15)
        case .bank: if state.bankTab == .log { GlyphIcon("log", size: 16) } else { SiteIcon(name: "bank", filled: true, size: 18) }
        }
    }

    // MARK: المقابض

    private func splitter(_ g: BoardLayout.Grip, _ lay: BoardLayout) -> some View {
        let row: Bool = { if case .row = g.kind { return true }; return false }()
        let dots = Group {
            if row {
                HStack(spacing: 3.5) { ForEach(0..<3, id: \.self) { _ in Circle().frame(width: 3, height: 3) } }
            } else {
                VStack(spacing: 3.5) { ForEach(0..<3, id: \.self) { _ in Circle().frame(width: 3, height: 3) } }
            }
        }
        let w: CGFloat = row ? min(120, g.length) : 30
        let h: CGFloat = row ? 30 : min(140, g.length)
        return dots
            .foregroundStyle(theme.isDark ? Color(hex: 0x8a989c) : Color(hex: 0x8d9aa0))
            .frame(width: w, height: h)
            .contentShape(Rectangle())
            .offset(x: g.center.x - w / 2, y: g.center.y - h / 2)
            .highPriorityGesture(DragGesture(minimumDistance: 2, coordinateSpace: .global)
                .onChanged { v in drag(g, row ? v.translation.height : (rtl ? -v.translation.width : v.translation.width), lay) }
                .onEnded { _ in dragFrom = nil })
            .accessibilityHidden(true)
    }

    /// ‎`d`‎ من البداية إلى النهاية (وإلى أسفل بين الصفوف)
    private func drag(_ g: BoardLayout.Grip, _ d: CGFloat, _ lay: BoardLayout) {
        switch g.kind {
        case .row(let f):
            guard let row = lay.rows.first(where: { $0.first == f }) else { return }
            if dragFrom == nil {
                var tall: CGFloat = 0
                for a in row { if let p = lay.panes[a] { tall = max(tall, p.band.isNull ? p.box.height : p.band.union(p.box).height) } }
                dragFrom = tall > 0 ? tall : 300
            }
            let to: CGFloat = (dragFrom ?? 300) + d
            state.rowHeights[f] = max(170, min(900, to))
        case .column(let a, let b):
            guard let row = lay.rows.first(where: { $0.contains(a) }) else { return }
            if a == .videos {
                if dragFrom == nil { dragFrom = lay.panes[a]?.box.width ?? 240 }
                state.videosTouched = true
                let to: CGFloat = (dragFrom ?? 240) + d
                state.videosWidth = max(200, min(lay.width * 0.6, to))
                return
            }
            let rest = row.filter { $0 != .videos }
            var free: CGFloat = 0
            for a in rest { free += lay.panes[a]?.box.width ?? 0 }
            guard free > 0 else { return }
            // المقبضُ بين المراجع والملخّص يغيّر المراجع، وبين الملخّص (أو المراجع) والبنك يغيّر البنك
            let target: PackArea = b == .bank && rest.contains(.summary) ? .bank : .references
            if dragFrom == nil { dragFrom = lay.panes[target]?.box.width ?? 240 }
            let sign: CGFloat = target == .bank ? -1 : 1
            let to: CGFloat = (dragFrom ?? 240) + sign * d
            state.shares[target] = max(0.12, min(0.76, to / free))
        }
    }
}

/// الخانةُ تحت الإصبع: لونُها يقوى
private struct TilePress: ButtonStyle {
    let tint: Color
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(tint.opacity(configuration.isPressed ? 0.14 : 0)))
            .animation(.easeOut(duration: 0.14), value: configuration.isPressed)
    }
}

// MARK: - محتوى اللوح

struct PaneBody: View {
    @Environment(AppModel.self) private var model
    let area: PackArea
    let entry: MaydanEntry
    let state: MaydanState
    let store: CourseStore
    let community: Community
    let course: Course
    let size: CGSize
    let notchStart: CGFloat
    let notchEnd: CGFloat
    let compact: Bool
    @Binding var showAccount: Bool

    /// نافذةُ البطاقة المفتوحة
    @State private var card: CardLaunch?
    /// إعادةُ اختبارٍ من السجلّ
    @State private var exam: ExamLaunch?

    /// ما يُترك في القاع كي لا تختفي آخرُ الصفوف خلف الشقوق
    private var foot: CGFloat { notchStart + notchEnd > 0 ? 44 : 14 }

    var body: some View {
        pane
            .environment(\.paneNotch, L10n.current == .ar ? PaneNotch(left: notchEnd, right: notchStart) : PaneNotch(left: notchStart, right: notchEnd))
            .sheet(item: $card) { l in
                CardWindow(launch: l, state: state, community: community, course: course).themed(.community(community))
            }
            .sheet(item: $exam) { l in
                ExamWindow(launch: l, community: community).presentationDetents([.large]).themed(.community(community))
            }
            .onChange(of: state.ask) { _, a in
                guard area == .summary, let a else { return }
                state.ask = nil
                // بعد أن تُغلق القائمةُ الصغيرة: لا تُفتح نافذةٌ وأخرى تُغلق
                Task {
                    try? await Task.sleep(for: .milliseconds(380))
                    switch a {
                    case .card(let id): card = state.launch(id, .bank)
                    case .exam(let t, let ids):
                        let xs = entry.pack.bank.leaves.filter { ids.contains($0.id) }.compactMap(ExamItem.init)
                        exam = ExamLaunch(entry, code: store.key, title: t, items: xs)
                    }
                }
            }
    }

    @ViewBuilder private var pane: some View {
        switch area {
        case .videos where state.playing == nil && state.draft != nil:
            if let d = state.draft {
                if entry.pack.videos.isEmpty { EmptyPane(area: .videos, state: state, size: size) }
                else {
                    // في الركن تُشغَّل من صفّها وهي تُكتب
                    EditTree(area: .videos, draft: d, community: community, size: size, touch: compact, foot: foot) { n in
                        if d.keeps != nil, case .video(let v) = n { withAnimation(Motion.pane) { state.playing = v.id } }
                    }
                }
            }
        case .videos:
            VideoPane(entry: entry, state: state, community: community, size: size, foot: foot, touch: compact)
        case .references where state.editing && entry.pack.references.isEmpty:
            EmptyPane(area: .references, state: state, size: size)
        case .references:
            BookPane(entry: entry, state: state, size: size, foot: foot, touch: compact)
        case .summary:
            SummaryPane(entry: entry, state: state, community: community, code: store.key, size: size, foot: foot, touch: compact, showAccount: $showAccount) { c in card = state.launch(c.id, .summary) }
        case .bank where state.bankTab == .log:
            ExamLog(entry: entry, community: community, size: size, foot: foot) { e in
                Task {
                    guard let r = await model.study(community).full(e.id) else { return }
                    exam = ExamLaunch(entry, code: store.key, title: r.title, items: [], start: .review(r))
                }
            }
            .transition(.opacity)
        case .bank where state.draft != nil:
            if let d = state.draft {
                if entry.pack.bank.isEmpty { EmptyPane(area: .bank, state: state, size: size) }
                else { EditTree(area: .bank, draft: d, community: community, size: size, touch: compact, foot: foot) { n in d.edit(n.id, .bank) } }
            }
        case .bank:
            PackTree(area: .bank, nodes: entry.pack.bank, state: state, community: community, size: size, touch: compact, foot: foot, head: 14) { n in card = state.launch(n.id, .bank) }
        }
    }
}
