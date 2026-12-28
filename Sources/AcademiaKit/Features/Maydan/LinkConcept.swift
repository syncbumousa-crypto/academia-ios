import SwiftUI

extension MaydanDraft {
    /// مفهومٌ في الملخّص بمعرّفه أو بمفتاحه: مجلدُه، ورقمُه في جدول ذلك المجلد
    func place(ofConcept ref: String) -> (folder: PackNode.Folder, number: Int)? {
        func walk(_ ns: [PackNode], _ up: PackNode.Folder?) -> (PackNode.Folder, String)? {
            for n in ns {
                switch n {
                case .folder(let f): if let hit = walk(f.children, f) { return hit }
                case .card(let c): if let up, c.id == ref || c.key == ref { return (up, c.id) }
                case .question(let q): if let up, q.id == ref || q.key == ref { return (up, q.id) }
                case .video: break
                }
            }
            return nil
        }
        guard let hit = walk(state.summaryFolders, nil), let i = hit.0.children.tableOrder.firstIndex(where: { $0.id == hit.1 }) else { return nil }
        return (hit.0, i + 1)
    }

    /// ما رُبط به السؤالُ أوّلًا
    func link(of id: String) -> String? { node(id, .bank)?["lk"]?.array?.first?.string }

    /// ‎nil‎ يفكّ الربط — وبعده ينفكّ التحديد
    func link(_ ids: Set<String>, to concept: String?) {
        put(.bank, NodeTree.map(nodes(.bank)) { o in
            guard let k = o["id"]?.string, ids.contains(k) else { return }
            o["lk"] = .array(concept.map { [.string($0)] } ?? [])
        })
        state.marks.subtract(ids)
        if let concept, state.isOpen(.summary) { state.reveal(concept: concept); state.focus = .bank }
    }
}

/// ربطُ ما حُدِّد (أسئلةً أو تظليلات) بمفهومٍ في الملخّص: مجلدُه ثمّ رقمُه في جدوله. والخانةُ فارغةً تفكّ الربط
struct LinkConcept: View {
    @Environment(\.theme) private var theme
    let draft: MaydanDraft
    /// ما رُبط به كلٌّ منها الآن
    let refs: Set<String?>
    let key: Set<String>
    /// والرقمُ الذي بعد الأخير صفٌّ جديد
    var grows = false
    let link: (String?) -> Void
    @State private var open = false
    @State private var folder: String?
    @State private var text = ""
    @State private var choosing = false
    @State private var shake: CGFloat = 0
    @FocusState private var typing: Bool

    var body: some View {
        Group {
            if open { field } else { closed }
        }
        .onChange(of: key) { _, _ in open = false }
    }

    @ViewBuilder private var closed: some View {
        let title = L("اربط بمفهوم في الملخّص", "Link to a concept in the summary")
        if refs == [nil] {
            ToolButton(glyph: "link", title: title) { begin() }.padding(.horizontal, 3)
        } else {
            let at = refs.count == 1 ? refs.first.flatMap { $0 }.flatMap { draft.place(ofConcept: $0) } : nil
            Button(action: begin) {
                HStack(spacing: 5) {
                    GlyphIcon("link", size: 15)
                    if let at { FolderMark(color: Theme.folder(at.folder), size: 15) }
                    Text(verbatim: at.map { "\($0.number)" } ?? (refs.count > 1 ? "…" : "·")).font(.postText(size: 13.5, weight: .bold)).monospacedDigit()
                }
                .foregroundStyle(theme.pack.gold)
                .padding(.horizontal, 10).frame(height: 30)
                .background(Capsule().fill(theme.pack.gold.opacity(0.14)))
                .overlay(Capsule().strokeBorder(theme.pack.gold.opacity(0.6), style: StrokeStyle(lineWidth: 1.2, dash: refs.count > 1 ? [4, 3] : [])))
                .frame(height: 36).contentShape(Rectangle())
            }
            .buttonStyle(PressScale()).padding(.horizontal, 6)
            .accessibilityLabel(title)
        }
    }

    private var cards: [PackNode] {
        guard let folder, let f = draft.state.find(folder) else { return [] }
        return f.children.tableOrder
    }
    private var number: Int? { Int(text.compactMap { $0.wholeNumberValue.map(String.init) }.joined()) }

    private var field: some View {
        let f = folder.flatMap { draft.state.find($0) }
        let n = number ?? 0, right = n >= 1 && n <= cards.count + (grows ? 1 : 0), wrong = !text.isEmpty && !right
        let tint = wrong ? Theme.danger : right ? Theme.ok : theme.pack.gold
        return HStack(spacing: 6) {
            Button { choosing = true } label: {
                HStack(spacing: 5) {
                    Image(systemName: "chevron.down").font(.system(size: 9, weight: .bold)).foregroundStyle(theme.pack.soft)
                    if let f { FolderMark(color: Theme.folder(f), size: 15) }
                    Text(f?.name ?? L("المجلد", "Folder")).font(.postText(size: 12.5, weight: .bold)).foregroundStyle(theme.pack.name).lineLimit(1).hug(120)
                }
                .padding(.horizontal, 9).frame(height: 28)
                .background(Capsule().fill(theme.pack.name.opacity(theme.isDark ? 0.1 : 0.07)))
                .contentShape(Capsule())
            }
            .buttonStyle(PressScale())
            .accessibilityLabel(L("اختر المجلد", "Choose the folder"))
            .popover(isPresented: $choosing) {
                FolderChooser(nodes: draft.state.summaryFolders, value: folder, root: false) { id in folder = id; choosing = false; typing = true }
                    .presentationCompactAdaptation(.popover)
            }
            TextField("", text: $text, prompt: Text(verbatim: "#").foregroundStyle(theme.pack.soft.opacity(0.75)))
                .font(.postText(size: 14, weight: .bold)).monospacedDigit().keyboardType(.numberPad).textFieldStyle(.plain).multilineTextAlignment(.center)
                .foregroundStyle(wrong ? Theme.danger : theme.pack.name)
                .focused($typing).onSubmit(done)
                .frame(width: 42)
                .accessibilityLabel(L("رقم المفهوم في الملخّص", "Concept number in the summary"))
            Button(action: done) {
                Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)).foregroundStyle(tint).frame(width: 30, height: 30).background(Circle().fill(tint.opacity(0.16))).contentShape(Circle())
            }
            .buttonStyle(PressScale())
            .accessibilityLabel(L("اربط", "Link"))
        }
        .padding(.leading, 4).padding(.trailing, 2)
        .frame(height: 34)
        .overlay(Capsule().strokeBorder(tint, lineWidth: 1.4))
        .modifier(Shake(times: shake))
        .padding(.horizontal, 4)
        .transition(.opacity.combined(with: .scale(scale: 0.8)))
    }

    private func begin() {
        let at = refs.count == 1 ? refs.first.flatMap { $0 }.flatMap { draft.place(ofConcept: $0) } : nil
        let st = draft.state
        folder = at?.folder.id ?? st.folder ?? st.summaryFolders.first?.id
        text = ""
        withAnimation(.smooth(duration: 0.25)) { open = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { typing = true }
    }

    private func done() {
        if text.isEmpty {
            if refs == [nil] { withAnimation(.smooth(duration: 0.2)) { open = false } } else { withAnimation(Motion.morph) { link(nil) } }
            return
        }
        guard let n = number, n >= 1, n <= cards.count + (grows ? 1 : 0), let folder else { withAnimation(.linear(duration: 0.35)) { shake += 1 }; return }
        withAnimation(Motion.morph) { link(n <= cards.count ? cards[n - 1].id : draft.newRow(in: folder)) }
    }
}

/// هزّةُ الغلط
private struct Shake: GeometryEffect {
    var times: CGFloat
    var animatableData: CGFloat { get { times } set { times = newValue } }
    func effectValue(size: CGSize) -> ProjectionTransform { ProjectionTransform(CGAffineTransform(translationX: 5 * CGFloat(sin(Double(times) * .pi * 6)), y: 0)) }
}

/// شجرةُ المجلدات ليُختار منها
struct FolderChooser: View {
    @Environment(\.theme) private var theme
    let nodes: [PackNode]
    let value: String?
    /// يُختار «الجذر» كذلك
    var root = true
    let pick: (String?) -> Void
    private struct Row: Identifiable { let id: String; let node: PackNode; let depth: Int }
    private var rows: [Row] {
        func walk(_ ns: [PackNode], _ d: Int) -> [Row] { ns.filter(\.isFolder).flatMap { [Row(id: $0.id, node: $0, depth: d)] + walk($0.children, d + 1) } }
        return walk(nodes, 0)
    }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if root { line(nil, L("الجذر", "Top level"), theme.pack.count, 0) }
                ForEach(rows) { r in line(r.id, r.node.title, Theme.folder(r.node), r.depth) }
            }
            .padding(8)
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(width: 280)
        .hugHeight(360)
        .background(theme.surface)
    }
    private func line(_ id: String?, _ t: String, _ c: Color, _ d: Int) -> some View {
        Button { pick(id) } label: {
            HStack(spacing: 8) {
                FolderMark(color: c, size: 17)
                Text(t).font(.postText(size: 13.5, weight: .bold)).foregroundStyle(theme.pack.name).lineLimit(1)
                Spacer(minLength: 0)
                if id == value { Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundStyle(theme.pack.gold) }
            }
            .padding(.leading, 8 + CGFloat(d) * 16).padding(.trailing, 8).frame(height: 40).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
