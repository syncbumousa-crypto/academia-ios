import SwiftUI

// MARK: - شريطُ المجلدات

/// كبسولاتٌ زجاجيّة تتقاسم العرض بالتساوي، وما طال اسمُه أخذ عرضَه؛ وما زاد عن العرض يُمرَّر
private struct EqualShare: Layout {
    var total: CGFloat
    var spacing: CGFloat = 6

    private func widths(_ subs: Subviews) -> [CGFloat] {
        let ideal = subs.map { $0.sizeThatFits(.unspecified).width }
        var out = ideal
        var rest = total - spacing * CGFloat(max(0, subs.count - 1))
        guard ideal.reduce(0, +) < rest else { return ideal }
        // من زاد على نصيبه أخذ عرضَه، والباقون يتقاسمون ما بقي
        var open = Array(ideal.indices)
        while !open.isEmpty {
            let share = rest / CGFloat(open.count)
            let big = open.filter { ideal[$0] > share }
            if big.isEmpty { for i in open { out[i] = share }; break }
            for i in big { rest -= ideal[i] }
            open.removeAll { big.contains($0) }
        }
        return out
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let w: [CGFloat] = widths(subviews)
        var tall: CGFloat = proposal.height ?? 0
        var wide: CGFloat = spacing * CGFloat(max(0, w.count - 1))
        for (i, s) in subviews.enumerated() {
            wide += w[i]
            tall = max(tall, s.sizeThatFits(ProposedViewSize(width: w[i], height: proposal.height)).height)
        }
        return CGSize(width: wide, height: tall)
    }

    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let w = widths(subviews)
        var x = b.minX
        for (i, s) in subviews.enumerated() {
            s.place(at: CGPoint(x: x, y: b.minY), anchor: .topLeading, proposal: ProposedViewSize(width: w[i], height: b.height))
            x += w[i] + spacing
        }
    }
}

struct FolderStrip: View {
    @Environment(AppModel.self) private var model
    let entry: MaydanEntry
    let state: MaydanState
    let community: Community
    let width: CGFloat

    /// زاويةُ البداية لأيقونة المساحة وأقواس عرضها
    private let corner: CGFloat = 36

    var body: some View {
        let folders = state.summaryFolders
        if state.editing && folders.isEmpty { StripPlaceholder(width: width, corner: corner) } else { strip(folders) }
    }

    private func strip(_ folders: [PackNode]) -> some View {
        let stats = state.stats(.summary, study: model.study(community))
        let h = state.trayHeight(folders)
        return ScrollView(.horizontal, showsIndicators: false) {
            StripRow(nodes: folders, total: max(60, width - corner - 8), height: h, state: state, stats: stats)
                .frame(height: h)
                .padding(.trailing, 8)
        }
        .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
        .scrollClipDisabled()
        .frame(width: max(0, width - corner))
        .clipShape(Rectangle().inset(by: -1))
        .padding(.leading, corner)
        .padding(.top, 11).padding(.bottom, 8)
        .frame(width: width, alignment: .leading)
    }
}

/// لا مجلداتِ بعد: مكانُها منقّط
private struct StripPlaceholder: View {
    @Environment(\.theme) private var theme
    let width: CGFloat
    let corner: CGFloat
    var body: some View {
        HStack(spacing: 8) {
            GlyphIcon("fold", size: 15).scaleEffect(x: L10n.current == .ar ? -1 : 1)
            Text(L("هنا تظهر مجلدات الملخص", "Summary folders appear here")).font(.display(size: 12.5, weight: .bold)).lineLimit(1)
        }
        .foregroundStyle(theme.pack.name.opacity(0.85))
        .frame(maxWidth: .infinity).frame(height: 38)
        .overlay(Capsule().strokeBorder(theme.pack.soft.opacity(0.4), style: StrokeStyle(lineWidth: 1, dash: [3, 3])))
        .padding(.leading, corner).padding(.trailing, 12)
        .padding(.top, 11).padding(.bottom, 8)
        .frame(width: width)
        .allowsHitTesting(false)
    }
}

private struct StripRow: View {
    let nodes: [PackNode]
    let total: CGFloat
    let height: CGFloat
    let state: MaydanState
    let stats: AreaStats
    var body: some View {
        EqualShare(total: total) {
            ForEach(nodes) { n in
                if case .folder(let f) = n { FolderPill(folder: f, state: state, stats: stats, height: height).frame(maxWidth: .infinity) }
            }
        }
        .frame(height: height)
    }
}

private struct FolderPill: View {
    @Environment(\.theme) private var theme
    let folder: PackNode.Folder
    let state: MaydanState
    let stats: AreaStats
    let height: CGFloat
    @State private var menu = false
    @State private var over = false
    @State private var wide: CGFloat = 0

    var body: some View {
        if let d = state.draft, folder.id != MaydanState.rootFolder {
            // في التحرير يُمسك المجلدُ بضغطةٍ مطوّلة فيُنقل: على طرف أخيه يجاوره، وعلى وسطه يدخل فيه
            pill
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { wide = $0 }
                .draggable(folder.id) { Text(folder.name).font(.postText(size: 13, weight: .bold)).padding(.horizontal, 14).frame(height: 38) }
                .dropDestination(for: String.self) { ids, at in
                    guard let id = ids.first, id != folder.id else { return false }
                    let rtl = L10n.current == .ar
                    let t = wide > 0 ? (rtl ? 1 - at.x / wide : at.x / wide) : 0.5
                    withAnimation(Motion.morph) { d.move([id], .summary, to: t < 0.3 ? .before(folder.id) : t > 0.7 ? .after(folder.id) : .end(folder.id)) }
                    if t >= 0.3 && t <= 0.7 { state.expanded.insert(folder.id) }
                    return true
                } isTargeted: { over = $0 }
        } else { pill }
    }

    private var pill: some View {
        let kids = folder.children.filter(\.isFolder)
        let open = !kids.isEmpty && state.expanded.contains(folder.id)
        let on = state.folder == folder.id
        let r: CGFloat = open ? 24 : 19
        let shape = RoundedRectangle(cornerRadius: r, style: .continuous)
        return VStack(alignment: .leading, spacing: 0) {
            face(kids: !kids.isEmpty, open: open)
                .frame(height: open ? 49 : 38)
            if open {
                StripRow(nodes: kids, total: 0, height: state.trayHeight(kids), state: state, stats: stats)
                    .padding(.horizontal, 6).padding(.bottom, 6.5)
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: height, alignment: .top)
        .background { ground(shape, open: open, on: on) }
        .overlay { if on { shape.strokeBorder(Theme.folder(folder), lineWidth: 1.6) } }
        .overlay { if over { shape.strokeBorder(theme.pack.gold, lineWidth: 2) } }
        .contentShape(shape)
        .onTapGesture { withAnimation(Motion.morph) { state.pick(folder); state.focus = .summary } }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(folder.name)
    }

    private func ground(_ shape: RoundedRectangle, open: Bool, on: Bool) -> some View {
        let dark = theme.isDark, lit: Bool = on && !open
        let night: Double = lit ? 0.15 : 0.067, day: Double = lit ? 0.95 : 0.55
        let tint: Color = open ? Theme.folder(folder).opacity(dark ? 0.06 : 0.05) : Color.clear
        let top: Color = Color.white.opacity(dark ? 0.16 : 0.95), low: Color = Color.white.opacity(dark ? 0.03 : 0.3)
        let rim = LinearGradient(colors: [top, low], startPoint: .top, endPoint: .bottom)
        return shape.fill(Color.white.opacity(dark ? night : day))
            .overlay(shape.fill(tint))
            .overlay(shape.strokeBorder(rim, lineWidth: 0.8))
            .shadow(color: Color.black.opacity(dark ? 0.16 : 0.06), radius: 5, y: 3)
    }

    private func face(kids: Bool, open: Bool) -> some View {
        // المفتوحُ يقول ما فيه هو، والمطويُّ ما فيه كلَّه
        let s = stats.of(folder.id)
        let root = folder.id == MaydanState.rootFolder
        let spot = state.entry.pack.lock?.spots[folder.id], dim: Double = spot?.isShut == true ? 0.45 : 1
        return HStack(spacing: 8) {
            if kids {
                TreeTriangle(open: open, rtl: L10n.current == .ar).fill(theme.pack.tri.opacity(0.75))
                    .frame(width: 11, height: 11)
                    .environment(\.layoutDirection, .leftToRight)
                    .opacity(dim)
                    .frame(width: 26, height: 38).contentShape(Rectangle())
                    .onTapGesture { withAnimation(.smooth(duration: 0.3)) { state.toggleTray(folder); state.focus = .summary } }
                    .padding(.trailing, -8)
                    .accessibilityElement().accessibilityAddTraits(.isButton)
                    .accessibilityLabel(open ? L("طيّ \(folder.name)", "Collapse \(folder.name)") : L("توسيع \(folder.name)", "Expand \(folder.name)"))
            }
            if let d = state.draft, !root {
                Button { menu = true; state.focus = .summary } label: { icon(root).frame(width: 32, height: 38).contentShape(Rectangle()) }
                    .buttonStyle(PressScale())
                    .accessibilityLabel(L("خيارات \(folder.name)", "\(folder.name) options"))
                    .popover(isPresented: $menu) { FolderMenu(folder: folder, area: .summary, draft: d).presentationCompactAdaptation(.popover) }
                    .padding(.horizontal, -5)
            } else { icon(root).opacity(dim) }
            if let d = state.draft, state.naming == folder.id {
                NameField(value: folder.name, font: .postText(size: 13, weight: .bold)) { t in
                    d.rename(folder.id, .summary, to: t)
                    if state.naming == folder.id { state.naming = nil }
                }
                .frame(width: 150)
                .overlay(alignment: .bottom) { Rectangle().fill(theme.pack.gold).frame(height: 1.4).offset(y: 3) }
            } else {
                Text(folder.name.trimmingCharacters(in: .whitespaces)).font(.postText(size: 13, weight: .bold)).foregroundStyle(theme.isDark ? Color(hex: 0xeef2f3) : Color(hex: 0x14233f))
                    .lineLimit(1).truncationMode(.tail)
                    .hug(210)
                    .opacity(dim)
            }
            StageBall(stat: s, timed: state.timed.contains(.summary), size: 22, count: open ? s.direct : nil)
                .padding(.leading, 4)
                .opacity(dim)
            LockPills(spot: spot)
        }
        .padding(.leading, kids ? 4 : 14).padding(.trailing, 15)
        .fixedSize()
    }

    @ViewBuilder private func icon(_ root: Bool) -> some View {
        if let e = folder.emoji.flatMap(FolderFace.emoji) { Text(verbatim: e).font(.system(size: 17)).frame(width: 22, height: 22) }
        else { FolderMark(color: root ? theme.pack.count : Theme.folder(folder), size: 22) }
    }
}

// MARK: - لوحُ الملخّص

struct SummaryPane: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    let entry: MaydanEntry
    let state: MaydanState
    let community: Community
    let code: String
    let size: CGSize
    let foot: CGFloat
    let touch: Bool
    @Binding var showAccount: Bool
    var onOpen: (Concept) -> Void

    var body: some View {
        let xs = state.concepts
        // ما بعضُه مدفوع: سطرُه في القاع، فيُترك له مكانُه
        let shut = state.shutHere, foot = foot + (shut > 0 && !xs.isEmpty ? 42 : 0)
        // الصفحةُ المبرمَجة هي «لوحُ» مجلدها، وعرضا الجدول والأوراق لبطائقه إن كانت له
        let page = state.openFolder?.space.flatMap { state.summaryView == .tree || xs.isEmpty ? $0 : nil }
        Group {
            if state.editing && entry.pack.summary.isEmpty {
                EmptyPane(area: .summary, state: state, size: size)
            } else if state.folder == nil {
                SummaryWaiting(size: size)
            } else if let page {
                SpacePane(entry: entry, state: state, page: page, community: community, code: code, size: size, foot: foot, showAccount: $showAccount)
            } else if xs.isEmpty && state.editing {
                EmptyPane(area: .summary, state: state, size: size)
            } else if xs.isEmpty && shut > 0 {
                PaidNotice(state: state, size: size)
            } else if xs.isEmpty {
                Text(L("لا مفاهيم في هذا المجلد", "No concepts in this folder"))
                    .font(.postText(size: 15, weight: .bold)).foregroundStyle(theme.pack.name)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                switch state.summaryView {
                case .table: ConceptTable(state: state, community: community, size: size, foot: foot, onOpen: onOpen)
                case .cards: ConceptPapers(items: xs, state: state, community: community, size: size, foot: foot, onOpen: onOpen, onEdit: state.draft.map { d in { c in d.edit(c.id, .summary) } })
                case .tree: if let f = state.openFolder { ConceptBoard(folder: f, state: state, community: community, size: size, foot: foot, onOpen: onOpen) }
                }
            }
        }
        .id("\(state.folder ?? "")·\(state.solo)·\(page == nil ? state.summaryView.rawValue : "sp")")
        .transition(.opacity)
        .frame(width: size.width, height: size.height)
        .overlay(alignment: .bottom) { if shut > 0 && !xs.isEmpty && page == nil { PaidStrip(n: shut, state: state).padding(.bottom, max(10, self.foot)) } }
    }
}

/// قبل أن يُختار مجلد: رسمةٌ و«هنا يظهر الملخص» وسهمٌ إلى المجلدات
struct SummaryWaiting: View {
    @Environment(\.theme) private var theme
    let size: CGSize
    @State private var nudge = false

    var body: some View {
        let w = min(170, size.width * 0.62)
        VStack(spacing: 0) {
            art.frame(width: w, height: w * 0.65)
            Text(L("هنا يظهر الملخص", "The summary appears here")).font(.postText(size: 18, weight: .bold)).foregroundStyle(theme.pack.name)
                .multilineTextAlignment(.center)
                .padding(.top, 20)
            HStack(spacing: 9) {
                Image(systemName: "arrow.up").font(.system(size: 12, weight: .bold)).offset(y: nudge ? -3 : 1)
                    .animation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true), value: nudge)
                Text(L("يمكنك من الأعلى اختيار المجلد المطلوب", "Choose a folder from above")).font(.postText(size: 13, weight: .semibold))
                    .multilineTextAlignment(.center)
            }
            .foregroundStyle(theme.pack.soft)
            .padding(.top, 14).padding(.horizontal, 12)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear { nudge = true }
    }

    private var art: some View {
        let ln = theme.isDark ? Color(hex: 0x3f4a4d) : Color(hex: 0xc9d4d7), hi = theme.isDark ? Color(hex: 0x5b686c) : Color(hex: 0x8fa3a9)
        let bg = theme.pack.pane
        return Canvas { ctx, sz in
            let k = sz.width / 200
            var c = ctx
            c.scaleBy(x: k, y: k); c.translateBy(x: 0, y: 6)
            func round(_ g: GraphicsContext, _ r: CGRect, _ q: CGFloat, fill: Color?, _ s: Color, _ w: CGFloat) {
                let p = Path(roundedRect: r, cornerRadius: q)
                if let fill { g.fill(p, with: .color(fill)) }
                g.stroke(p, with: .color(s), lineWidth: w)
            }
            func line(_ g: GraphicsContext, _ d: String, _ s: Color, _ w: CGFloat) {
                g.stroke(Glyph.path(d[...]), with: .color(s), style: StrokeStyle(lineWidth: w, lineCap: .round, lineJoin: .round))
            }
            // الجدول
            var a = c
            a.translateBy(x: 52, y: 70); a.rotate(by: .degrees(-11)); a.translateBy(x: -52, y: -70)
            round(a, CGRect(x: 18, y: 26, width: 68, height: 88), 11, fill: bg, ln, 1.8)
            line(a, "M18,44L86,44M18,62L86,62M18,80L86,80M18,98L86,98M42,26L42,114", ln, 1.5)
            line(a, "M26,35L34,35M50,35L76,35M26,53L34,53M50,53L70,53M26,71L34,71M50,71L74,71M26,89L34,89M50,89L66,89", ln, 4)
            // اللوحة
            var b = c
            b.translateBy(x: 148, y: 70); b.rotate(by: .degrees(11)); b.translateBy(x: -148, y: -70)
            round(b, CGRect(x: 114, y: 26, width: 68, height: 88), 11, fill: bg, ln, 1.8)
            round(b, CGRect(x: 134, y: 38, width: 28, height: 12), 4, fill: nil, ln, 1.6)
            line(b, "M148,50L148,59M128,59L168,59M128,59L128,67M148,59L148,67M168,59L168,67M148,79L148,87", ln, 1.6)
            for r in [CGRect(x: 120, y: 67, width: 16, height: 11), CGRect(x: 140, y: 67, width: 16, height: 11), CGRect(x: 160, y: 67, width: 16, height: 11), CGRect(x: 140, y: 87, width: 16, height: 11)] {
                round(b, r, 3.5, fill: nil, ln, 1.6)
            }
            // الورقة
            let front = Glyph.path("M80,18L120,18C128,18,132,22,132,30L132,94C132,102,128,106,120,106L98,106L68,76L68,30C68,22,72,18,80,18Z"[...])
            c.fill(front, with: .color(bg)); c.stroke(front, with: .color(hi), lineWidth: 2)
            c.draw(Text(verbatim: "؟").font(.postText(size: 34, weight: .bold)).foregroundStyle(hi), at: CGPoint(x: 102, y: 50))
            let fold = Glyph.path("M68,76C79.3,72.7,89,73.3,97,78C100.3,87.3,100.7,96.7,98,106Z"[...])
            c.fill(fold, with: .color(bg)); c.stroke(fold, with: .color(hi), style: StrokeStyle(lineWidth: 2, lineJoin: .round))
            line(c, "M80,82L90,82M86,90L92,90", hi.opacity(0.7), 2.6)
        }
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }
}
