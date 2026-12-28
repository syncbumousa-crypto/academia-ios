import SwiftUI

struct CardWindow: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    @Environment(\.horizontalSizeClass) private var width
    @State var launch: CardLaunch
    let state: MaydanState
    let community: Community
    let course: Course
    @State private var talk = false
    @State private var zoom = CardRuler.kept

    private var ink: CardInk2 { CardInk2(dark: theme.isDark) }
    private var compact: Bool { width == .compact }

    var body: some View {
        let n = launch.siblings.indices.contains(launch.index) ? launch.siblings[launch.index] : nil
        VStack(spacing: 0) {
            header(n)
            ScrollView {
                VStack(spacing: 10) {
                    CardRuler(zoom: $zoom, color: ink.soft)
                    if let n { content(n) }
                }
                .padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 24)
                .frame(maxWidth: 760)
                .frame(maxWidth: .infinity)
                .id(launch.index)
                .transition(.opacity)
            }
            footer(n)
        }
        .background(ink.body.ignoresSafeArea())
        .sheet(isPresented: $talk) {
            if let s = state.talk, let n { CommentsSheet(store: s, nid: n.id, title: n.title).themed(.community(community)) }
        }
    }

    // MARK: الترويسة: ختمُ البطاقة وصاحبُها

    private func header(_ n: PackNode?) -> some View {
        ZStack {
            SealedBy(seal: seal(n), owner: owner).padding(.horizontal, 52)
            HStack {
                Button { dismiss() } label: { Image(systemName: "xmark").font(.system(size: 14, weight: .bold)).foregroundStyle(ink.soft).frame(width: 44, height: 44).contentShape(Rectangle()) }
                    .buttonStyle(.plain).accessibilityLabel(L("إغلاق", "Close"))
                Spacer()
                if let n, launch.area == .summary { DoneToggle(id: record(n)) }
            }
        }
        .padding(.horizontal, 8).frame(height: 54)
        .background(ink.bar)
        .overlay(alignment: .bottom) { ink.line.frame(height: 1) }
    }

    private var owner: String {
        let p = state.entry.post
        return p.uid != nil && p.uid == model.session.uid ? L("أنت", "You") : p.authorName
    }
    private func seal(_ n: PackNode?) -> PackNode.Seal {
        switch n { case .card(let c)?: return c.seal; case .question(let q)?: return q.seal; default: return PackNode.Seal() }
    }

    // MARK: الصناديق

    @ViewBuilder private func content(_ n: PackNode) -> some View {
        switch n {
        case .question(let q):
            box(q.stem, tall: true) { if q.type == .q { QuestionMark(on: false, tint: ink.edge) } else { GlyphIcon(q.type == .io ? "k-io" : "k-cloze", size: 18) } }
            if q.type == .q || !q.options.isEmpty {
                ForEach(Array(q.options.enumerated()), id: \.offset) { i, o in
                    box(o) { GlyphIcon("opt", size: 19).foregroundStyle(Color(hex: i == q.correct ? 0x4e9d57 : 0xc0455f)) }
                }
            } else if !q.optionsHTML.isEmpty { box(q.optionsHTML) { GlyphIcon("back", size: 18) } }
            linked(q)
        case .card(let c):
            box(c.front, tall: true) { GlyphIcon(c.type == .io ? "k-io" : c.type == .cloze ? "k-cloze" : "front", size: 18) }
            if !c.back.isEmpty { box(c.back, tall: true) { GlyphIcon("back", size: 18) } }
            pages(c.id)
        default: EmptyView()
        }
    }

    private func box<I: View>(_ html: String, tall: Bool = false, @ViewBuilder icon: () -> I) -> some View {
        ReadBox(ink: ink, tall: tall, icon: icon()) {
            RichHTML(html: html, size: 15.5 * CGFloat(zoom), weight: .regular, ink: ink.text, spacing: 8, hug: true)
        }
    }
    /// المفاهيمُ التي يختبرها السؤال: ضغطُها يفتح مجلدها في الملخّص
    @ViewBuilder private func linked(_ q: PackNode.Question) -> some View {
        let xs = q.links.compactMap { id in state.entry.pack.summary.leaves.first { $0.id == id } }
        if !xs.isEmpty {
            FlowLayout(spacing: 7) {
                ForEach(xs) { c in
                    Button { dismiss(); state.reveal(concept: c.id) } label: { chip("link", c.title, PackArea.summary) }.buttonStyle(PressScale())
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// تظليلاتُ المفهوم في المصدر: ضغطُها يفتح صفحتها
    @ViewBuilder private func pages(_ id: String) -> some View {
        let xs = state.entry.pack.marks.filter { $0.concepts.contains(id) }
        if !xs.isEmpty {
            FlowLayout(spacing: 7) {
                ForEach(xs) { m in
                    Button { dismiss(); state.openPage(m) } label: { chip("mark", L("صفحة \(m.page)", "Page \(m.page)"), PackArea.references) }.buttonStyle(PressScale())
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func chip(_ g: String, _ t: String, _ a: PackArea) -> some View {
        HStack(spacing: 6) { GlyphIcon(g, size: 14); Text(t).font(.postText(size: 12.5, weight: .bold)).lineLimit(1) }
            .foregroundStyle(a.tone(theme.isDark))
            .padding(.horizontal, 11).frame(height: 32)
            .background(Capsule().fill(ink.field).overlay(Capsule().fill(a.rgb.color.opacity(0.14))))
    }

    // MARK: الذيل: مسارُها وأخبارُها، والتنقّلُ بين أخواتها

    private func footer(_ n: PackNode?) -> some View {
        Group {
            if compact {
                VStack(spacing: 6) {
                    path
                    HStack(spacing: 0) { steps; Spacer(); news(n, flat: true) }
                }
            } else {
                HStack(spacing: 10) {
                    steps.frame(width: 118, alignment: .leading)
                    path.frame(maxWidth: .infinity)
                    news(n, flat: false).frame(width: 118, alignment: .trailing)
                }
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 7)
        .background(ink.bar.ignoresSafeArea(edges: .bottom))
        .overlay(alignment: .top) { ink.line.frame(height: 1) }
    }

    private var steps: some View {
        HStack(spacing: 0) {
            move(-1)
            Text(verbatim: "\(launch.index + 1)/\(launch.siblings.count)").font(.postText(size: 12.5, weight: .bold)).monospacedDigit().foregroundStyle(ink.soft)
                .environment(\.layoutDirection, .leftToRight).frame(minWidth: 34)
            move(1)
        }
    }

    private func news(_ n: PackNode?, flat: Bool) -> some View {
        let polled: PackNode.Polled? = { switch n { case .card(let c)?: return c.polled; case .question(let q)?: return q.polled; default: return nil } }()
        let r = n.map { model.study(community).record(record($0)) } ?? SRSRecord()
        return Button { talk = true } label: {
            FactCluster(comments: n.map { state.talk?.count($0.id) ?? 0 } ?? 0, right: (polled?.ok ?? 0) + r.ok, wrong: (polled?.no ?? 0) + r.no, flat: flat)
        }
        .buttonStyle(PressScale())
    }

    private var path: some View {
        CardPath(course: course, community: community, status: PostVisibility(rawValue: state.entry.post.st ?? "") ?? .pub,
                 names: launch.path, color: launch.color ?? launch.area.rgb.color, count: launch.siblings.count, brief: compact)
    }

    private func move(_ d: Int) -> some View {
        let to = launch.index + d
        let ok = launch.siblings.indices.contains(to)
        let left = (d > 0) == (L10n.current == .ar)
        return Button { withAnimation(.smooth(duration: 0.24)) { launch.index = to } } label: {
            Image(systemName: left ? "chevron.left" : "chevron.right").font(.system(size: 14, weight: .bold))
                .foregroundStyle(ink.soft.opacity(ok ? 1 : 0.25)).frame(width: 38, height: 38).contentShape(Rectangle())
        }
        .buttonStyle(PressScale()).disabled(!ok)
        .accessibilityLabel(d > 0 ? L("التالي", "Next") : L("السابق", "Previous"))
    }

    private func record(_ n: PackNode) -> String {
        switch n { case .card(let c): return c.recordID; case .question(let q): return q.recordID; default: return n.id }
    }
}

/// علامةُ «أكملته» في رأس نافذة المفهوم
private struct DoneToggle: View {
    @Environment(\.theme) private var theme
    let id: String
    var body: some View {
        let on = PackProgress.shared.isDone(id)
        Button { withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) { PackProgress.shared.toggleDone(id) } } label: {
            ZStack {
                Circle().fill(on ? Color(hex: 0x4e9d57) : .clear)
                Circle().strokeBorder(on ? .clear : theme.inkSoft.opacity(0.6), lineWidth: 1.6)
                CheckMark().stroke(on ? .white : theme.inkSoft.opacity(0.7), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round)).padding(3)
            }
            .frame(width: 26, height: 26).environment(\.layoutDirection, .leftToRight)
            .frame(width: 40, height: 40).contentShape(Rectangle())
        }
        .buttonStyle(PressScale())
        .sensoryFeedback(.success, trigger: on) { _, n in n }
        .accessibilityLabel(on ? L("أكملته", "Done") : L("علّمه مكتملًا", "Mark done"))
    }
}
