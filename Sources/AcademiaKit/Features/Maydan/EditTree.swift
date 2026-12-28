import SwiftUI

/// اسمٌ يُكتب في مكانه: يأخذ المؤشّرَ حين يظهر، ويُحفظ حين يتركه. والاسمُ المولَّد («مجلد ٣») تلميحٌ يُكتب فوقه
struct NameField: View {
    @Environment(\.theme) private var theme
    let value: String
    var hint = ""
    let font: Font
    var color: Color? = nil
    let done: (String) -> Void
    @State private var text = ""
    @State private var left = false
    @FocusState private var typing: Bool

    private var auto: Bool { value.range(of: #"^(مجلد|Folder) \d+$"#, options: .regularExpression) != nil }

    var body: some View {
        TextField("", text: $text, prompt: Text(auto ? value : hint).foregroundStyle(theme.pack.soft.opacity(0.75)))
            .font(font).foregroundStyle(color ?? theme.pack.name)
            .textFieldStyle(.plain).submitLabel(.done).autocorrectionDisabled()
            .focused($typing).fieldAlignment()
            .onAppear {
                text = auto ? "" : value
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { typing = true }
            }
            .onSubmit { typing = false }
            .onChange(of: typing) { was, on in if was && !on { finish() } }
            .onDisappear { finish() }
    }
    private func finish() {
        guard !left else { return }
        left = true
        done(text)
    }
}

/// مقبضُ الصفّ في التحرير: ستُّ نقاط — لمسُه يحدّد، وسحبُه ينقل
struct GripDots: View {
    @Environment(\.theme) private var theme
    let on: Bool
    var body: some View {
        let c = on ? theme.pack.gold : theme.pack.soft.opacity(0.62)
        HStack(spacing: 3.4) {
            ForEach(0..<2, id: \.self) { _ in
                VStack(spacing: 3.4) { ForEach(0..<3, id: \.self) { _ in Circle().fill(c).frame(width: 2.7, height: 2.7) } }
            }
        }
        .padding(5)
        .background { if on { RoundedRectangle(cornerRadius: 6, style: .continuous).fill(theme.pack.gold.opacity(0.18)) } }
    }
}

/// شجرةُ البنك والشروح وهي تُكتب: كشجرة القراءة بعينها، واسمُ المجلد يُكتب في مكانه، وأيقونتُه تفتح قائمتَه،
/// والصفُّ يُسحب من مقبضه إلى أيّ مكانٍ أو داخلَ أيّ مجلد
struct EditTree: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    let area: PackArea
    let draft: MaydanDraft
    let community: Community
    let size: CGSize
    let touch: Bool
    var foot: CGFloat = 14
    var onLeaf: (PackNode) -> Void

    private struct Lift { var ids: [String]; var node: PackNode; var at: CGPoint }
    private struct Drop: Equatable { var spot: NodeTree.Spot; var line: CGFloat?; var depth: Int; var into: String? }

    @State private var lift: Lift?
    @State private var drop: Drop?
    @State private var offset: CGFloat = 0
    @State private var pos = ScrollPosition(edge: .top)
    @State private var pull: Task<Void, Never>?
    @State private var hover: Task<Void, Never>?

    private let head: CGFloat = 14
    private var state: MaydanState { draft.state }
    private var rtl: Bool { L10n.current == .ar }

    var body: some View {
        let m = TreeMetrics(width: size.width, touch: touch)
        let study = model.study(community)
        let stats = state.stats(area, study: study)
        let rows = TreeRow.build(state.nodes(area), metrics: m) { state.isFolded(area, $0) }
        let covered = cover(rows)
        let lifted = Set(lift?.ids ?? [])
        let rails = area == .videos ? state.entry.pack.videoJourney : state.entry.pack.journey
        ScrollView(.vertical, showsIndicators: false) {
            LazyVStack(spacing: 0) {
                ForEach(rows) { r in
                    EditTreeRow(area: area, row: r, m: m, draft: draft, study: study, stats: stats, rails: rails, marked: covered.contains(r.id),
                                into: drop?.into == r.id, onLeaf: { onLeaf(r.node) }, onDrag: { drag($0, r, rows, m) }, onDrop: { land(rows) })
                        .opacity(lifted.contains(r.id) ? 0.35 : 1)
                        .transition(.opacity)
                }
            }
            .padding(.top, head).padding(.bottom, foot + 20)
            .overlay(alignment: .topLeading) {
                if let d = drop, let y = d.line { insertion(m, d.depth).offset(y: y - 4).allowsHitTesting(false) }
            }
        }
        .scrollPosition($pos)
        .scrollBounceBehavior(.basedOnSize)
        .scrollDisabled(lift != nil)
        .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.y } action: { _, y in offset = y }
        .coordinateSpace(.named("tree"))
        .overlay(alignment: .topLeading) {
            if let l = lift { ghost(l).position(x: l.at.x, y: l.at.y - 30).allowsHitTesting(false) }
        }
        .environment(\.layoutDirection, .leftToRight)
        .sensoryFeedback(.selection, trigger: drop)
        .onDisappear { pull?.cancel(); hover?.cancel() }
    }

    /// ما حُدِّد وما تحته
    private func cover(_ rows: [TreeRow]) -> Set<String> {
        guard !state.marks.isEmpty else { return [] }
        var out = Set<String>()
        var under: Int?
        for r in rows {
            if let u = under, r.depth > u { out.insert(r.id); continue }
            under = nil
            if state.marks.contains(r.id) { out.insert(r.id); under = r.depth }
        }
        return out
    }

    // MARK: السحب

    private func drag(_ p: CGPoint, _ r: TreeRow, _ rows: [TreeRow], _ m: TreeMetrics) {
        if lift == nil {
            // المحدَّدُ يُسحب كلُّه معًا، وغيرُه وحدَه
            let group = state.marks.contains(r.id) ? state.marked(area).map(\.id) : [r.id]
            lift = Lift(ids: group, node: r.node, at: p)
            state.naming = nil
            state.focus = area
            follow(rows, m)
        } else { lift?.at = p }
        aim(rows, m)
    }

    private func aim(_ rows: [TreeRow], _ m: TreeMetrics) {
        guard let l = lift else { return }
        let next = target(l.at.y + offset, rows, m, Set(l.ids))
        guard next != drop else { return }
        drop = next
        hover?.cancel()
        // وقف على مجلدٍ مطويّ: ينفتح بعد لحظة
        if let f = next?.into, state.isFolded(area, f) {
            hover = Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(650))
                if Task.isCancelled || lift == nil { return }
                withAnimation(.smooth(duration: 0.25)) { state.unfold(area, [f]) }
            }
        }
    }

    private func target(_ y: CGFloat, _ rows: [TreeRow], _ m: TreeMetrics, _ lifted: Set<String>) -> Drop? {
        var top = head
        var under: Int?
        for (i, r) in rows.enumerated() {
            let h = r.top + r.bottom, c = top + r.top
            if let u = under, r.depth > u {} else { under = lifted.contains(r.id) ? r.depth : nil }
            if y < top + h || i == rows.count - 1 {
                if under != nil { return nil }
                if y > top + h + 8 { return Drop(spot: .end(nil), line: top + h, depth: 0, into: nil) }
                let open = r.node.isFolder && !state.isFolded(area, r.id) && !r.node.children.isEmpty
                if r.node.isFolder {
                    if y < c - 8 { return Drop(spot: .before(r.id), line: top, depth: r.depth, into: nil) }
                    if y > c + 9 {
                        return open ? Drop(spot: .start(r.id), line: top + h, depth: r.depth + 1, into: nil) : Drop(spot: .after(r.id), line: top + h, depth: r.depth, into: nil)
                    }
                    return Drop(spot: .end(r.id), line: nil, depth: r.depth, into: r.id)
                }
                return y < c ? Drop(spot: .before(r.id), line: top, depth: r.depth, into: nil) : Drop(spot: .after(r.id), line: top + h, depth: r.depth, into: nil)
            }
            top += h
        }
        return nil
    }

    private func land(_ rows: [TreeRow]) {
        pull?.cancel(); hover?.cancel()
        let l = lift, d = drop
        withAnimation(Motion.morph) {
            lift = nil; drop = nil
            if let l, let d {
                draft.move(l.ids, area, to: d.spot)
                if let f = d.into { state.unfold(area, [f]) }
            }
        }
    }

    /// عند طرفَي اللوح تُمرَّر الشجرةُ تحت الإصبع
    private func follow(_ rows: [TreeRow], _ m: TreeMetrics) {
        pull?.cancel()
        var total: CGFloat = head + foot + 20
        for r in rows { total += r.top + r.bottom }
        pull = Task { @MainActor in
            while !Task.isCancelled, let l = lift {
                let edge: CGFloat = 40
                let y: CGFloat = l.at.y, low: CGFloat = size.height - edge
                var past: CGFloat = 0
                if y < edge { past = y - edge } else if y > low { past = y - low }
                let most: CGFloat = max(0, total - size.height)
                let to: CGFloat = max(0, min(most, offset + past * 0.3))
                if abs(to - offset) > 0.4 { pos.scrollTo(y: to); offset = to; aim(rows, m) }
                try? await Task.sleep(for: .milliseconds(16))
            }
        }
    }

    private func insertion(_ m: TreeMetrics, _ depth: Int) -> some View {
        let start = m.tri(depth) - 6
        return HStack(spacing: 0) {
            Circle().strokeBorder(theme.pack.gold, lineWidth: 2).frame(width: 8, height: 8)
            Capsule().fill(theme.pack.gold).frame(height: 2)
        }
        .frame(width: max(40, size.width - start - 14), height: 8)
        .environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight)
        .offset(x: rtl ? 14 : start)
    }

    private func ghost(_ l: Lift) -> some View {
        HStack(spacing: 7) {
            if l.node.isFolder { FolderMark(color: Theme.folder(l.node), size: 16) } else { GlyphIcon(area == .videos ? "video" : "k-q", size: 15).foregroundStyle(theme.pack.gold) }
            Text(l.node.title).font(.postText(size: 13, weight: .bold)).foregroundStyle(theme.pack.name).lineLimit(1).hug(180)
            if l.ids.count > 1 { Text(verbatim: "\(l.ids.count)").font(.postText(size: 11, weight: .bold)).foregroundStyle(theme.isDark ? .black : .white).padding(.horizontal, 6).frame(height: 18).background(Capsule().fill(theme.pack.gold)) }
        }
        .padding(.horizontal, 13).frame(height: 36)
        .background(Capsule().fill(theme.isDark ? Color(hex: 0x3a474b) : .white).shadow(color: .black.opacity(0.3), radius: 10, y: 6))
        .environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight)
        .fixedSize()
    }
}

struct EditTreeRow: View {
    @Environment(\.theme) private var theme
    let area: PackArea
    let row: TreeRow
    let m: TreeMetrics
    let draft: MaydanDraft
    let study: StudyStore
    let stats: AreaStats
    let rails: Bool
    let marked: Bool
    /// ستنزل فيه البطاقةُ المسحوبة
    let into: Bool
    var onLeaf: () -> Void
    var onDrag: (CGPoint) -> Void
    var onDrop: () -> Void
    @State private var menu = false

    private var state: MaydanState { draft.state }
    private var rtl: Bool { L10n.current == .ar }
    private func x(_ s: CGFloat) -> CGFloat { rtl ? m.width - s : s }

    var body: some View {
        let d = row.depth
        let h = row.top + row.bottom
        let folder = row.node.isFolder
        let start = folder || row.ringed ? m.label(d) : m.label(d - 1) + 6
        let grip = folder || row.ringed ? m.grip(d) : m.tri(d - 1)
        ZStack(alignment: .topLeading) {
            if rails { TreeRails(row: row, m: m, rtl: rtl).stroke(theme.pack.rail, style: StrokeStyle(lineWidth: 2)) }
            if row.ringed {
                StageBall(stat: stat, timed: state.timed.contains(area), size: m.ball(d), ring: area != .videos)
                    .frame(width: 34, height: 34).offset(x: x(m.ring(d)) - 17, y: row.top - 17)
            }
            GripDots(on: marked)
                .frame(width: 34, height: min(h, 40)).contentShape(Rectangle())
                .onTapGesture { withAnimation(Motion.micro) { state.toggleMark(row.node, area) }; state.focus = area }
                .highPriorityGesture(DragGesture(minimumDistance: 4, coordinateSpace: .named("tree")).onChanged { onDrag($0.location) }.onEnded { _ in onDrop() })
                .offset(x: x(grip) - 17, y: row.top - min(h, 40) / 2)
                .accessibilityElement().accessibilityAddTraits(.isButton)
                .accessibilityLabel(L("تحديد \(row.node.title)", "Select \(row.node.title)"))
            if folder {
                TreeTriangle(open: !state.isFolded(area, row.id), rtl: rtl).fill(theme.pack.tri)
                    .frame(width: 18, height: 18)
                    .frame(width: 26, height: min(h, 40)).contentShape(Rectangle())
                    .onTapGesture { withAnimation(.smooth(duration: 0.3)) { state.toggleFold(area, row.id) }; touchFolder() }
                    .offset(x: x(m.tri(d)) - 13, y: row.top - min(h, 40) / 2)
                    .accessibilityElement().accessibilityAddTraits(.isButton)
                    .accessibilityLabel(L("طيّ أو بسط", "Fold or unfold"))
            }
            Group { if folder { folderLabel } else if area == .videos { videoLabel } else { leafLabel } }
                .frame(width: max(40, m.width - start - 12), alignment: .leading)
                .environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight)
                .offset(x: rtl ? 12 : start, y: row.top - 16)
        }
        .frame(width: m.width, height: h, alignment: .topLeading)
        .environment(\.layoutDirection, .leftToRight)
    }

    private var stat: FolderStat {
        if case .folder(let f) = row.node { return stats.of(f.id) }
        return PackCounter.build([row.node], area: area, study: study).root
    }

    private var naming: Bool { state.naming == row.id }
    private func touchFolder() { draft.lastFolder[area] = row.id; state.focus = area }
    private func name() { state.focus = area; state.naming = row.id; if row.node.isFolder { touchFolder() } }
    private func finished() { if state.naming == row.id { state.naming = nil } }

    @ViewBuilder private var tint: some View {
        if marked || into {
            RoundedRectangle(cornerRadius: 9, style: .continuous).fill(into ? theme.pack.gold.opacity(0.16) : theme.isDark ? Color.white.opacity(0.1) : Color(hex: 0x14233f).opacity(0.07))
                .overlay { if into { RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(theme.pack.gold, lineWidth: 1.5) } }
                .padding(.leading, -5)
        }
    }

    // MARK: المجلد

    private var folderLabel: some View {
        let last = draft.lastFolder[area] == row.id
        return HStack(spacing: 5) {
            Button { menu = true; touchFolder() } label: {
                Group {
                    if case .folder(let f) = row.node, let e = f.emoji.flatMap(FolderFace.emoji) { Text(verbatim: e).font(.system(size: 14)) }
                    else { FolderMark(color: Theme.folder(row.node), size: 17) }
                }
                .frame(width: 26, height: 32).contentShape(Rectangle())
            }
            .buttonStyle(PressScale())
            .accessibilityLabel(L("خيارات \(row.node.title)", "\(row.node.title) options"))
            .popover(isPresented: $menu) {
                if case .folder(let f) = row.node { FolderMenu(folder: f, area: area, draft: draft).presentationCompactAdaptation(.popover) }
            }
            .padding(.leading, -5)
            if naming {
                NameField(value: row.node.title, font: .display(size: m.nameSize + 1, weight: .bold)) { t in draft.rename(row.id, area, to: t); finished() }
                    .frame(maxWidth: 420).frame(height: 28)
                    .overlay(alignment: .bottom) { Rectangle().fill(theme.pack.gold).frame(height: 1.4) }
            } else {
                // الأعدادُ تنزل واحدًا واحدًا كلّما ضاق اللوح، والاسمُ يبقى
                ViewThatFits(in: .horizontal) {
                    named(counts: 3, full: true)
                    named(counts: 1, full: true)
                    named(counts: 3, full: false)
                    named(counts: 1, full: false)
                    named(counts: 0, full: false)
                }
            }
        }
        .padding(.trailing, 6)
        .frame(height: 32)
        .overlay(alignment: .bottom) { if !naming { Rectangle().fill(last ? theme.pack.gold.opacity(0.6) : theme.pack.line).frame(height: 1).padding(.bottom, 3) } }
        .background { tint }
    }

    private func named(counts n: Int, full: Bool) -> some View {
        HStack(spacing: 5) {
            Text(row.node.title.trimmingCharacters(in: .whitespaces)).font(.display(size: m.nameSize, weight: .bold)).foregroundStyle(theme.pack.name)
                .lineLimit(1)
                .frame(minWidth: full ? nil : 60, idealWidth: full ? nil : (n > 0 ? 88 : 60), alignment: .leading)
                .frame(height: 32).contentShape(Rectangle().inset(by: -5))
                .onTapGesture(perform: name)
                .accessibilityAddTraits(.isButton)
                .accessibilityHint(L("تعديل الاسم", "Rename"))
            if n > 0 { counts(all: n > 1).padding(.leading, 5).fixedSize().allowsHitTesting(false) }
        }
    }

    @ViewBuilder private func counts(all: Bool) -> some View {
        let s = stat
        HStack(spacing: 8.5) {
            if all { count("fold", "\(s.folders)", zero: s.folders == 0) }
            if area == .videos {
                count("video", "\(s.leaves)", zero: s.leaves == 0)
                if all, s.seconds > 0 { count("clock", Clock.text(s.seconds), zero: false) }
            } else { count("cards", "\(s.leaves)", zero: s.leaves == 0) }
        }
    }

    private func count(_ g: String, _ t: String, zero: Bool) -> some View {
        HStack(spacing: 2) {
            GlyphIcon(g, size: 11).scaleEffect(x: g == "fold" && rtl ? -1 : 1)
            Text(verbatim: t).font(.postText(size: 11, weight: .bold)).monospacedDigit()
        }
        .foregroundStyle(theme.pack.count.opacity(zero ? 0.38 : 1))
    }

    // MARK: السؤال

    private var leafLabel: some View {
        HStack(spacing: 6) {
            GlyphIcon(glyph, size: 15)
            Text(row.node.title).font(.postText(size: m.touch ? 13 : 12, weight: .bold)).lineLimit(1).truncationMode(.tail)
        }
        .foregroundStyle(theme.pack.gold)
        .padding(.trailing, 6)
        .frame(height: 32)
        .background { tint }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .onTapGesture { state.focus = area; onLeaf() }
        .accessibilityElement(children: .combine).accessibilityAddTraits(.isButton)
    }

    private var glyph: String {
        switch row.node {
        case .question(let q): return q.type == .cloze ? "k-cloze" : q.type == .io ? "k-io" : "k-q"
        case .card(let c): return c.type == .cloze ? "k-cloze" : c.type == .io ? "k-io" : "k-c"
        default: return "k-q"
        }
    }

    // MARK: الشرح

    private var videoLabel: some View {
        let v: PackNode.Video? = { if case .video(let v) = row.node { return v }; return nil }()
        let title = draft.node(row.id, .videos)?["name"]?.string ?? ""
        return HStack(spacing: 6) {
            GlyphIcon("video", size: 16).foregroundStyle(theme.pack.gold)
            if naming {
                VideoFields(title: title, length: v?.duration.map(Clock.text) ?? "") { t, l in
                    draft.setVideo(row.id, name: t, url: v?.url ?? "", length: l)
                    finished()
                }
            } else {
                Text(title.isEmpty ? L("العنوان", "Title") : title).font(.postText(size: 13, weight: .bold)).foregroundStyle(title.isEmpty ? theme.pack.soft.opacity(0.7) : theme.pack.gold).lineLimit(1)
                Text(verbatim: v?.duration.map(Clock.text) ?? L("المدة", "Length")).font(.postText(size: 11.5, weight: .semibold)).monospacedDigit()
                    .foregroundStyle(theme.pack.count.opacity(v?.duration == nil ? 0.5 : 1)).padding(.leading, 5).fixedSize()
            }
        }
        .padding(.trailing, 6)
        .frame(height: 32)
        .background { tint }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .onTapGesture { if !naming { name() } }
        .accessibilityElement(children: naming ? .contain : .combine).accessibilityAddTraits(.isButton)
    }
}

/// عنوانُ المقطع ومدّتُه في صفّه
private struct VideoFields: View {
    @Environment(\.theme) private var theme
    let title: String
    let length: String
    let done: (String, String) -> Void
    @State private var name = ""
    @State private var time = ""
    @State private var left = false
    private enum F { case name, time }
    @FocusState private var at: F?

    var body: some View {
        HStack(spacing: 8) {
            TextField("", text: $name, prompt: Text(L("العنوان", "Title")).foregroundStyle(theme.pack.soft.opacity(0.7)))
                .font(.postText(size: 13, weight: .bold)).foregroundStyle(theme.pack.name).focused($at, equals: .name).submitLabel(.next).fieldAlignment()
                .onSubmit { at = .time }
                .frame(maxWidth: 360)
                .overlay(alignment: .bottom) { Rectangle().fill(theme.pack.gold.opacity(at == .name ? 1 : 0.4)).frame(height: 1.2).offset(y: 3) }
            TextField("", text: $time, prompt: Text(verbatim: "12:40").foregroundStyle(theme.pack.soft.opacity(0.6)))
                .font(.postText(size: 12, weight: .bold)).monospacedDigit().foregroundStyle(theme.pack.name).focused($at, equals: .time).submitLabel(.done)
                .keyboardType(.numbersAndPunctuation).multilineTextAlignment(.center)
                .onSubmit { at = nil }
                .frame(width: 58)
                .environment(\.layoutDirection, .leftToRight)
                .overlay(alignment: .bottom) { Rectangle().fill(theme.pack.gold.opacity(at == .time ? 1 : 0.4)).frame(height: 1.2).offset(y: 3) }
        }
        .textFieldStyle(.plain).autocorrectionDisabled()
        .onAppear { name = title; time = length; DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { at = .name } }
        .onChange(of: at) { was, now in
            guard was != nil, now == nil else { return }
            // الانتقالُ بين الحقلين يمرّ بلا أحد: يُنتظر لحظة
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { if at == nil { finish() } }
        }
        .onDisappear(perform: finish)
    }

    private func finish() {
        guard !left else { return }
        left = true
        let t = time.map { c in c.wholeNumberValue.map { Character("\($0)") } ?? c }
        done(name.trimmingCharacters(in: .whitespacesAndNewlines), Clock.seconds(.string(String(t))).map(Clock.text) ?? "")
    }
}
