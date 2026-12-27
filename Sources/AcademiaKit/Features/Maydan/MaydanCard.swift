import SwiftUI

/// نافذةُ البطاقة كما في الموقع: صندوقٌ للسؤال فصندوقٌ لكلّ خيار (أو وجهٌ وظهر)، ولكلٍّ لسانٌ من أعلاه بأيقونته —
/// وتحتها مسارُها في المساهمة وتعليقاتُها والتنقّلُ بين أخواتها
struct CardLaunch: Identifiable, Hashable {
    let area: PackArea
    /// أخواتُها بترتيبها — يُتنقَّل بينها
    let siblings: [PackNode]
    var index: Int
    var path: [String]
    var id: String { siblings.indices.contains(index) ? siblings[index].id : "-" }
}

extension MaydanState {
    /// البطاقةُ في سياقها: أخواتُها في مجلدها، واسمُ كلّ مجلدٍ فوقها
    func launch(_ id: String, _ area: PackArea) -> CardLaunch? {
        let roots = area == .summary ? entry.pack.summary : area == .videos ? entry.pack.videos : entry.pack.bank
        func walk(_ ns: [PackNode], _ path: [String]) -> CardLaunch? {
            let leaves = ns.filter { !$0.isFolder }
            if let i = leaves.firstIndex(where: { $0.id == id }) { return CardLaunch(area: area, siblings: leaves, index: i, path: path) }
            for n in ns { if case .folder(let f) = n, let hit = walk(f.children, path + [f.name.trimmingCharacters(in: .whitespaces)]) { return hit } }
            return nil
        }
        return walk(roots, [])
    }
}

struct CardWindow: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    @State var launch: CardLaunch
    let state: MaydanState
    let community: Community
    let course: Course
    @State private var talk = false

    var body: some View {
        let n = launch.siblings.indices.contains(launch.index) ? launch.siblings[launch.index] : nil
        VStack(spacing: 0) {
            header(n)
            ScrollView {
                VStack(spacing: 14) {
                    if let n { content(n) }
                }
                .padding(.horizontal, 18).padding(.top, 14).padding(.bottom, 24)
                .frame(maxWidth: 720)
                .frame(maxWidth: .infinity)
                .id(launch.index)
                .transition(.opacity)
            }
            footer(n)
        }
        .background(theme.isDark ? Color(hex: 0x10222a) : Color(hex: 0xf4f7f8))
        .sheet(isPresented: $talk) {
            if let s = state.talk, let n { CommentsSheet(store: s, nid: n.id, title: n.title).themed(.community(community)) }
        }
    }

    private var bar: Color { theme.isDark ? Color(hex: 0x1d333b) : .white }

    private func header(_ n: PackNode?) -> some View {
        HStack(spacing: 10) {
            Button { dismiss() } label: { Image(systemName: "xmark").font(.system(size: 14, weight: .bold)).frame(width: 40, height: 40).contentShape(Rectangle()) }
                .accessibilityLabel(L("إغلاق", "Close"))
            Spacer()
            if let n {
                GlyphIcon(glyph(n), size: 20).foregroundStyle(theme.pack.gold)
                Text(verbatim: "\(launch.index + 1) / \(launch.siblings.count)").font(.postText(size: 13, weight: .bold)).monospacedDigit().foregroundStyle(theme.inkSoft)
                    .environment(\.layoutDirection, .leftToRight)
            }
            Spacer()
            if let n, launch.area == .summary { DoneToggle(id: record(n)) } else { Color.clear.frame(width: 40, height: 40) }
        }
        .buttonStyle(.plain).foregroundStyle(theme.ink)
        .padding(.horizontal, 10).frame(height: 54)
        .background(bar)
    }

    @ViewBuilder private func content(_ n: PackNode) -> some View {
        switch n {
        case .question(let q):
            TabBox(icon: "cards", tint: theme.pack.count) { RichHTML(html: q.stem, size: 16, weight: .semibold) }
            if q.type == .q || !q.options.isEmpty {
                ForEach(Array(q.options.enumerated()), id: \.offset) { i, o in
                    let right = i == q.correct
                    TabBox(icon: right ? "tick" : nil, tint: right ? Color(hex: 0x4e9d57) : Color(hex: 0xc0455f), strong: right) { RichHTML(html: o, size: 15, weight: right ? .bold : .medium) }
                }
            } else if !q.optionsHTML.isEmpty {
                TabBox(icon: "eye", tint: Color(hex: 0x4e9d57)) { RichHTML(html: q.optionsHTML, size: 15, weight: .medium) }
            }
            if let ex = q.explanation, !ex.isEmpty { TabBox(icon: "page", tint: theme.pack.gold) { RichHTML(html: ex, size: 14.5, weight: .medium) } }
            linked(q)
        case .card(let c):
            TabBox(icon: "cards", tint: theme.pack.count) { RichHTML(html: c.front, size: 16, weight: .semibold, cloze: .shown) }
            if !c.back.isEmpty { TabBox(icon: "eye", tint: Color(hex: 0x4e9d57)) { RichHTML(html: c.back, size: 15.5, weight: .medium) } }
            pages(c.id)
        default: EmptyView()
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
            .background(Capsule().fill(a.rgb.color.opacity(0.14)))
    }

    private func footer(_ n: PackNode?) -> some View {
        let count = n.map { state.talk?.count($0.id) ?? 0 } ?? 0
        return HStack(spacing: 12) {
            move(-1)
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 5) {
                    FolderMark(color: launch.area.rgb.color, size: 15)
                    Text(launch.path.suffix(2).joined(separator: " ‹ ")).font(.display(size: 12.5, weight: .bold)).foregroundStyle(theme.ink).lineLimit(1).truncationMode(.head)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button { talk = true } label: {
                HStack(spacing: 4) { GlyphIcon("talk", size: 18); Text(verbatim: "\(count)").font(.postText(size: 13, weight: .bold)).monospacedDigit() }
                    .foregroundStyle(count > 0 ? theme.pack.gold : theme.inkSoft).frame(height: 40).contentShape(Rectangle())
            }
            .buttonStyle(.plain).accessibilityLabel(L("التعليقات \(count)", "Comments \(count)"))
            move(1)
        }
        .padding(.horizontal, 12).padding(.vertical, 6)
        .background(bar.ignoresSafeArea(edges: .bottom))
    }

    private func move(_ d: Int) -> some View {
        let to = launch.index + d
        let ok = launch.siblings.indices.contains(to)
        let left = (d > 0) == (L10n.current == .ar)
        return Button { withAnimation(.smooth(duration: 0.24)) { launch.index = to } } label: {
            Image(systemName: left ? "chevron.left" : "chevron.right").font(.system(size: 15, weight: .bold))
                .foregroundStyle(theme.ink.opacity(ok ? 1 : 0.22)).frame(width: 40, height: 40).contentShape(Rectangle())
        }
        .buttonStyle(PressScale()).disabled(!ok)
        .accessibilityLabel(d > 0 ? L("التالي", "Next") : L("السابق", "Previous"))
    }

    private func record(_ n: PackNode) -> String {
        switch n { case .card(let c): return c.recordID; case .question(let q): return q.recordID; default: return n.id }
    }

    private func glyph(_ n: PackNode) -> String {
        switch n {
        case .question(let q): return q.type == .cloze ? "k-cloze" : q.type == .io ? "k-io" : "k-q"
        case .card(let c): return c.type == .cloze ? "k-cloze" : c.type == .io ? "k-io" : "k-c"
        default: return "video"
        }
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

/// صندوقٌ له لسانٌ في وسط حافّته العليا يحمل أيقونته
struct TabBox<Content: View>: View {
    @Environment(\.theme) private var theme
    var icon: String?
    var tint: Color
    var strong = false
    @ViewBuilder var content: Content

    var body: some View {
        let shape = TabBoxShape()
        content
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 15).padding(.vertical, 14)
            .frame(minHeight: 52)
            .background {
                shape.fill(theme.isDark ? Color(hex: 0x1b2f36) : .white)
                    .overlay(shape.stroke(strong ? tint : theme.isDark ? Color.white.opacity(0.34) : Color(hex: 0x14233f).opacity(0.2), lineWidth: strong ? 1.6 : 1))
            }
            .overlay(alignment: .top) {
                Group {
                    if let icon { GlyphIcon(icon, size: 15).foregroundStyle(tint) }
                    else { Circle().fill(tint).frame(width: 12, height: 12).overlay(Capsule().fill(.white).frame(width: 7, height: 1.8)) }
                }
                .frame(height: 22).offset(y: -20)
            }
            .padding(.top, 22)
    }
}

struct TabBoxShape: Shape {
    /// نصفُ عرض اللسان وقامتُه
    var w: CGFloat = 24
    var h: CGFloat = 22
    var animatableData: AnimatablePair<CGFloat, CGFloat> { get { AnimatablePair(w, h) } set { w = newValue.first; h = newValue.second } }
    func path(in r: CGRect) -> Path {
        let m = r.midX
        let q: [(Double, Double, Double)] = [
            (Double(r.minX), Double(r.minY), 18), (Double(m - w), Double(r.minY), 0), (Double(m - w), Double(r.minY - h), 12), (Double(m + w), Double(r.minY - h), 12),
            (Double(m + w), Double(r.minY), 0), (Double(r.maxX), Double(r.minY), 18), (Double(r.maxX), Double(r.maxY), 18), (Double(r.minX), Double(r.maxY), 18)
        ]
        return PaneVec.rounded(q)
    }
}
