import SwiftUI

extension View {
    /// ثوبُ أدوات التذييل: كبسولةٌ على أرض الصفحة
    func toolCapsule() -> some View { modifier(ToolCapsule()) }
}

private struct ToolCapsule: ViewModifier {
    @Environment(\.theme) private var theme
    func body(content: Content) -> some View {
        content
            .background(Capsule().fill(theme.isDark ? Color(hex: 0x20292d) : .white).shadow(color: .black.opacity(theme.isDark ? 0.3 : 0.08), radius: 8, y: 4))
            .overlay(Capsule().strokeBorder(theme.pack.line, lineWidth: 1).allowsHitTesting(false))
            .contentShape(Capsule())
    }
}

/// «إضافة أول …»: زرٌّ واحدٌ حين تكون المساحةُ خالية
struct FirstPill: View {
    @Environment(\.theme) private var theme
    let title: String
    let act: () -> Void
    var body: some View {
        Button(action: act) {
            HStack(spacing: 10) {
                Image(systemName: "plus").font(.system(size: 13, weight: .bold)).foregroundStyle(theme.pack.gold)
                Text(title).font(.postText(size: 13.5, weight: .bold)).foregroundStyle(theme.pack.name)
            }
            .padding(.horizontal, 20).frame(height: 42).toolCapsule()
        }
        .buttonStyle(PressScale())
    }
}

struct ToolButton: View {
    @Environment(\.theme) private var theme
    let glyph: String
    let title: String
    var color: Color? = nil
    var on = false
    var off = false
    var word: String? = nil
    var act: () -> Void
    var body: some View {
        Button(action: act) {
            HStack(spacing: 6) {
                GlyphIcon(glyph, size: 18)
                if let word { Text(word).font(.postText(size: 12.5, weight: .bold)) }
            }
            .foregroundStyle(color ?? theme.pack.name)
            .padding(.horizontal, word == nil ? 0 : 10)
            .frame(minWidth: 36).frame(height: 36)
            .background { if on { Capsule().fill(theme.pack.name.opacity(theme.isDark ? 0.16 : 0.1)).overlay(Capsule().strokeBorder(theme.pack.name.opacity(theme.isDark ? 0.4 : 0.3), lineWidth: 1.3)) } }
            .contentShape(Rectangle())
        }
        .buttonStyle(PressScale())
        .disabled(off).opacity(off ? 0.3 : 1)
        .accessibilityLabel(title)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// مجموعةُ أدوات: رأسٌ بأيقونته يتّسع في مكانه عن أزراره، وضغطُه ثانيةً يطويها — وتبقى على حالها بين الصفوف
private struct ToolSeg<Head: View, Inner: View>: View {
    @Environment(\.theme) private var theme
    let key: String
    let title: String
    let state: MaydanState
    @ViewBuilder var head: Head
    @ViewBuilder var inner: Inner
    var body: some View {
        let open = state.tools.contains(key)
        HStack(spacing: 0) {
            Button {
                withAnimation(.smooth(duration: 0.28)) { if open { state.tools.remove(key) } else { state.tools.insert(key) } }
                LocalPrefs.set("maydan.tools", Array(state.tools))
            } label: {
                head.frame(width: 36, height: 36)
                    .background { if open { Circle().fill(theme.pack.name.opacity(theme.isDark ? 0.14 : 0.08)).overlay(Circle().strokeBorder(theme.pack.name.opacity(theme.isDark ? 0.4 : 0.3), lineWidth: 1.3)) } }
                    .contentShape(Circle())
            }
            .buttonStyle(PressScale())
            .accessibilityLabel(title)
            if open { HStack(spacing: 1) { inner }.padding(.leading, 3).transition(.opacity.combined(with: .scale(scale: 0.6, anchor: L10n.current == .ar ? .trailing : .leading))) }
        }
        .padding(2)
        .toolCapsule()
    }
}

/// تذييلُ التحرير: أدواتُ المساحة الملموسة وحدَها، كما في الكمبيوتر
struct EditFoot: View {
    @Environment(\.theme) private var theme
    let draft: MaydanDraft
    let community: Community
    let compact: Bool

    private var state: MaydanState { draft.state }

    var body: some View {
        let area = state.focus.flatMap { state.isOpen($0) ? $0 : nil }
        VStack(spacing: 0) {
            GripLine(label: state.footFolded ? L("إظهار الأدوات", "Show tools") : L("طيّ الأدوات", "Fold tools")) {
                withAnimation(Motion.morph) { state.footFolded.toggle() }
            }
            if !state.footFolded, let area {
                // تسعها الشاشةُ فتتوسّط، وإلّا فتُمرَّر
                ViewThatFits(in: .horizontal) {
                    row(area)
                    ScrollView(.horizontal, showsIndicators: false) { row(area).padding(.horizontal, 2) }
                }
                .frame(maxWidth: .infinity).frame(height: 52)
                .transition(.opacity.combined(with: .offset(y: -6)))
            }
        }
        .animation(Motion.morph, value: area)
    }

    private func row(_ a: PackArea) -> some View {
        HStack(spacing: 7) {
            switch a {
            case .summary: summary
            case .bank: tree(.bank)
            case .videos: tree(.videos)
            case .references:
                SourceTools(draft: draft)
                if state.bookOpen, let f = state.file, BookShelf.shared.document(f) != nil {
                    MarkTools(draft: draft)
                    if state.bookMode == .scroll { SheetZoom(state: state) }
                }
            }
            if draft.canUndo || draft.canRedo {
                split
                let back: CGFloat = L10n.current == .ar ? -1 : 1
                HStack(spacing: 0) {
                    ToolButton(glyph: "undo", title: L("تراجع", "Undo"), off: !draft.canUndo) { draft.undo() }.scaleEffect(x: back)
                    ToolButton(glyph: "undo", title: L("إعادة", "Redo"), off: !draft.canRedo) { draft.redo() }.scaleEffect(x: -back)
                }
                .padding(2).toolCapsule()
            }
            if a == .summary, board { BoardZoom(state: state) }
            if a == .summary, state.summaryView == .cards, state.folder != nil, !state.concepts.isEmpty { PaperMap(state: state) }
        }
        .padding(.vertical, 5)
        .fixedSize()
    }

    private var board: Bool { state.summaryView == .tree && state.boardFrame != nil }

    private var split: some View { Rectangle().fill(theme.pack.line).frame(width: 1, height: 22).padding(.horizontal, 1) }
    private var gold: Color { theme.pack.gold }

    // MARK: الملخّص

    @ViewBuilder private var summary: some View {
        if state.entry.pack.summary.isEmpty {
            FirstPill(title: L("إضافة أول مجلد", "Add the first folder")) { withAnimation(Motion.pane) { _ = draft.addFolder(.summary) } }
        } else {
            let can = draft.allowed()
            let table = state.summaryView == .table && state.folder != nil && !state.concepts.isEmpty
            if table { HideAll(state: state) }
            LangSeg(state: state, draft: draft)
            split
            ToolSeg(key: "add", title: L("إضافة", "Add"), state: state) { GlyphIcon("e-add", size: 18).foregroundStyle(gold) } inner: {
                ToolButton(glyph: "e-fold", title: L("مجلد", "Folder"), color: gold) { withAnimation(Motion.morph) { _ = draft.addFolder(.summary) } }.scaleEffect(x: L10n.current == .ar ? -1 : 1)
                ToolButton(glyph: "e-bulb", title: L("مفهوم", "Concept"), color: gold) { withAnimation(Motion.morph) { draft.addConcept() } }
                if table { ToolButton(glyph: "e-head", title: L("صف ترويسة", "Header row"), color: gold) { withAnimation(Motion.morph) { draft.addHead() } } }
            }
            if board { onBoard }
            if state.row != nil, table {
                ToolSeg(key: "mv", title: L("التحريك", "Move"), state: state) { GlyphIcon("e-move", size: 18).foregroundStyle(theme.pack.name) } inner: {
                    tool(.up, "e-up", L("تحريك لأعلى", "Move up"), can)
                    tool(.dn, "e-dn", L("تحريك لأسفل", "Move down"), can)
                    if state.row?.hasPrefix("h:") != true {
                        AskNumber(tool: .swap, glyph: "e-swap", title: L("تبديل مع صف آخر", "Swap with another row"), draft: draft, off: !can.contains(.swap))
                        AskNumber(tool: .num, glyph: "e-num", title: L("نقل لرقم آخر", "Move to another number"), draft: draft, off: !can.contains(.num))
                    }
                }
                if state.row?.hasPrefix("h:") != true {
                    ToolSeg(key: "jn", title: L("الدمج والفصل", "Join and split"), state: state) { GlyphIcon("e-join", size: 18).foregroundStyle(theme.pack.name) } inner: {
                        tool(.jup, "e-jup", L("دمج مع الصف الأعلى", "Join with the row above"), can)
                        tool(.jdn, "e-jdn", L("دمج مع الصف الأسفل", "Join with the row below"), can)
                        tool(.sup, "e-sup", L("فصل عن الصف الأعلى", "Split from the row above"), can)
                        tool(.sdn, "e-sdn", L("فصل عن الصف الأسفل", "Split from the row below"), can)
                    }
                    marks
                    time
                }
                if can.contains(.del) {
                    HStack(spacing: 0) { ToolButton(glyph: "trash", title: L("حذف الصف", "Delete row"), color: Theme.danger) { withAnimation(Motion.morph) { draft.row(.del) } } }.padding(2).toolCapsule()
                }
            }
        }
    }

    /// ما حُدِّد على اللوحة: بطاقةٌ تُفتح أو تُحذف، أو سهمٌ يُكتب عليه أو يُحذف
    @ViewBuilder private var onBoard: some View {
        if let id = state.wire, let l = wire(id) {
            HStack(spacing: 4) {
                GlyphIcon("link", size: 16).foregroundStyle(gold).padding(.leading, 10)
                TextField("", text: Binding(get: { l.label }, set: { draft.setWire(id, $0) }), prompt: Text(L("اكتب على السهم", "Label the arrow")).foregroundStyle(theme.pack.soft.opacity(0.75)))
                    .font(.postText(size: 13.5, weight: .semibold)).textFieldStyle(.plain).submitLabel(.done).fieldAlignment()
                    .foregroundStyle(theme.pack.name)
                    .frame(width: compact ? 138 : 180, height: 36)
                Rectangle().fill(theme.pack.line).frame(width: 1, height: 18)
                ToolButton(glyph: "trash", title: L("حذف السهم", "Delete arrow"), color: Theme.danger) { withAnimation(Motion.micro) { draft.setWire(id, nil) } }
            }
            .padding(2).toolCapsule()
            .id(id)
        } else if let id = state.card, state.concepts.contains(where: { $0.id == id }) {
            HStack(spacing: 0) {
                ToolButton(glyph: "e-pen", title: L("تعديل البطاقة", "Edit card")) { draft.edit(id, .summary) }
                ToolButton(glyph: "trash", title: L("حذف البطاقة", "Delete card"), color: Theme.danger) { withAnimation(Motion.morph) { draft.removeCard(id) } }
            }
            .padding(2).toolCapsule()
        }
    }

    private func wire(_ id: String) -> PackNode.Link? {
        func find(_ f: PackNode.Folder) -> PackNode.Link? {
            if let l = f.links.first(where: { $0.id == id }) { return l }
            for n in f.children { if case .folder(let g) = n, let l = find(g) { return l } }
            return nil
        }
        return state.openFolder.flatMap(find)
    }

    private func tool(_ t: RowTool, _ g: String, _ title: String, _ can: Set<RowTool>) -> some View {
        ToolButton(glyph: g, title: title, off: !can.contains(t)) { withAnimation(Motion.morph) { draft.row(t) } }
    }

    private var chosen: Concept? { state.row.flatMap { r in state.concepts.first { $0.id == r } } }

    private var marks: some View {
        let c = chosen
        let paints: [(RowTool, UInt32, String)] = [(.y, 0xfde68a, L("تلوين أصفر", "Yellow")), (.g, 0xbbf7d0, L("تلوين أخضر", "Green")), (.b, 0xbfdbfe, L("تلوين أزرق", "Blue"))]
        return ToolSeg(key: "mk", title: L("التمييز والتلوين", "Mark and colour"), state: state) {
            HStack(spacing: 2) { ForEach(paints, id: \.0) { p in RoundedRectangle(cornerRadius: 1.5).fill(Color(hex: p.1)).frame(width: 4, height: 15) } }
        } inner: {
            ToolButton(glyph: "e-nr", title: L("غير مطلوب", "Not required"), on: c?.optional == true) { draft.row(.nr) }
            ForEach(paints, id: \.0) { p in
                let on = c?.tint == p.0.rawValue
                Button { draft.row(p.0) } label: {
                    RoundedRectangle(cornerRadius: 4.5).fill(Color(hex: p.1)).frame(width: 17, height: 17)
                        .frame(width: 34, height: 36)
                        .background { if on { Circle().strokeBorder(theme.pack.name.opacity(0.5), lineWidth: 1.5).frame(width: 32, height: 32) } }
                        .contentShape(Rectangle())
                }
                .buttonStyle(PressScale())
                .accessibilityLabel(p.2).accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }

    private var time: some View {
        let t = draft.rowSeconds
        return ToolSeg(key: "tm", title: L("زمن لهذا الصف", "Time for this row"), state: state) { GlyphIcon("q-time", size: 18).foregroundStyle(t > 0 ? gold : theme.pack.name) } inner: {
            stepper(t / 60, L("د", "m"), 60, pad: false)
            stepper(t % 60, L("ث", "s"), 15, pad: true)
        }
    }

    private func stepper(_ v: Int, _ unit: String, _ by: Int, pad: Bool) -> some View {
        HStack(spacing: 0) {
            mini("minus") { draft.addSeconds(-by) }
            Text(verbatim: pad ? String(format: "%02d", v) : "\(v)").font(.postText(size: 13.5, weight: .bold)).monospacedDigit().foregroundStyle(theme.pack.name).frame(minWidth: 20)
            mini("plus") { draft.addSeconds(by) }
            Text(unit).font(.postText(size: 11.5, weight: .bold)).foregroundStyle(theme.pack.soft).padding(.trailing, 6)
        }
        .environment(\.layoutDirection, .leftToRight)
    }
    private func mini(_ s: String, _ act: @escaping () -> Void) -> some View {
        Button(action: act) { Image(systemName: s).font(.system(size: 10, weight: .bold)).foregroundStyle(theme.pack.name).frame(width: 28, height: 36).contentShape(Rectangle()) }
            .buttonStyle(PressScale()).buttonRepeatBehavior(.enabled)
            .accessibilityLabel(s == "plus" ? L("زيادة", "Increase") : L("إنقاص", "Decrease"))
    }

    // MARK: البنك والشروح

    @ViewBuilder private func tree(_ a: PackArea) -> some View {
        let empty = state.nodes(a).isEmpty
        let marked = state.marked(a)
        if a == .bank && empty {
            FirstPill(title: L("إضافة أول سؤال", "Add the first question")) { draft.compose(.bank) }
            HStack(spacing: 0) { ToolButton(glyph: "e-fold", title: L("مجلد", "Folder"), color: gold) { withAnimation(Motion.pane) { _ = draft.addFolder(.bank) } }.scaleEffect(x: L10n.current == .ar ? -1 : 1) }.padding(2).toolCapsule()
        } else {
            ToolSeg(key: a == .bank ? "qadd" : "vadd", title: L("إضافة", "Add"), state: state) { GlyphIcon("e-add", size: 18).foregroundStyle(gold) } inner: {
                ToolButton(glyph: "e-fold", title: L("مجلد", "Folder"), color: gold) { withAnimation(Motion.morph) { _ = draft.addFolder(a) } }.scaleEffect(x: L10n.current == .ar ? -1 : 1)
                if a == .bank { ToolButton(glyph: "e-qm", title: L("سؤال", "Question"), color: gold) { draft.compose(.bank) } } else { LinkTool(draft: draft) }
            }
            if !empty { journey(a) }
            if !marked.isEmpty {
                split
                selection(a, marked)
            }
        }
    }

    private func journey(_ a: PackArea) -> some View {
        let on = a == .videos ? state.entry.pack.videoJourney : state.entry.pack.journey
        return ToolSeg(key: "jr", title: L("طريقة العرض", "View"), state: state) { GlyphIcon("e-jr", size: 18).foregroundStyle(theme.pack.name) } inner: {
            ToolButton(glyph: "jr-off", title: L("قائمة", "List"), on: !on, word: L("قائمة", "List")) { withAnimation(Motion.morph) { draft.setJourney(a, false) } }
            ToolButton(glyph: "jr-on", title: L("رحلة", "Journey"), on: on, word: L("رحلة", "Journey")) { withAnimation(Motion.morph) { draft.setJourney(a, true) } }
        }
    }

    private func selection(_ a: PackArea, _ xs: [PackNode]) -> some View {
        let leaves = xs.leaves.count, folders = xs.reduce(0) { $0 + $1.folderCount }
        return HStack(spacing: 0) {
            HStack(spacing: compact ? 9 : 14) {
                count("folder", folders)
                count(a == .videos ? "video" : "cards", leaves)
            }
            .padding(.horizontal, compact ? 11 : 15)
            Rectangle().fill(theme.pack.line).frame(width: 1, height: 18)
            Button { withAnimation(Motion.micro) { state.marks.subtract(xs.map(\.id)) } } label: {
                Text(L("إلغاء التحديد", "Clear")).font(.postText(size: 13, weight: .bold)).foregroundStyle(theme.pack.soft).padding(.horizontal, 13).frame(height: 36).contentShape(Rectangle())
            }
            .buttonStyle(PressScale())
            Rectangle().fill(theme.pack.line).frame(width: 1, height: 18)
            // أسئلةٌ وحدَها: تُربط بمفهومها في الملخّص
            if a == .bank, folders == 0, !state.entry.pack.summary.leaves.isEmpty {
                LinkConcept(draft: draft, refs: Set(xs.map { draft.link(of: $0.id) }), key: Set(xs.map(\.id))) { draft.link(Set(xs.map(\.id)), to: $0) }
                Rectangle().fill(theme.pack.line).frame(width: 1, height: 18)
            }
            ToolButton(glyph: "trash", title: L("حذف المحدد", "Delete selected"), color: Theme.danger) { withAnimation(Motion.morph) { draft.remove(Set(xs.map(\.id)), a) } }.padding(.horizontal, 3)
        }
        .padding(2).toolCapsule()
    }

    private func count(_ g: String, _ n: Int) -> some View {
        HStack(spacing: 5) {
            GlyphIcon(g, size: 16).scaleEffect(x: g == "folder" && L10n.current == .ar ? -1 : 1)
            Text(verbatim: "\(n)").font(.postText(size: 13.5, weight: .bold)).monospacedDigit()
        }
        .foregroundStyle(theme.pack.count.opacity(n == 0 ? 0.4 : 1))
    }
}

/// «إخفاء الكل» أو «إظهار الكل»: خاناتُ الجدول المعروض
struct HideAll: View {
    @Environment(\.theme) private var theme
    let state: MaydanState
    var body: some View {
        let cells = state.concepts.flatMap { $0.selfAnswering ? ["\($0.id)|f"] : ["\($0.id)|f", "\($0.id)|b"] }
        let shown = cells.contains { !PackProgress.shared.isCovered($0) }
        Button { withAnimation(.easeOut(duration: 0.2)) { PackProgress.shared.cover(cells, shown) } } label: {
            Text(shown ? L("إخفاء الكل", "Hide all") : L("إظهار الكل", "Show all")).font(.postText(size: 13, weight: .bold)).foregroundStyle(theme.pack.name)
                .padding(.horizontal, 16).frame(height: 40).toolCapsule()
        }
        .buttonStyle(PressScale())
    }
}

/// «تبديل مع صف آخر» و«نقل لرقم آخر»: رقمٌ يُسأل عنه فوق الزرّ
private struct AskNumber: View {
    @Environment(\.theme) private var theme
    let tool: RowTool
    let glyph: String
    let title: String
    let draft: MaydanDraft
    let off: Bool
    @State private var asking = false
    @State private var text = ""
    @FocusState private var typing: Bool
    var body: some View {
        ToolButton(glyph: glyph, title: title, off: off) { text = ""; asking = true }
            .popover(isPresented: $asking) {
                HStack(spacing: 10) {
                    Text(title).font(.postText(size: 13, weight: .bold)).foregroundStyle(theme.pack.name)
                    TextField("", text: $text, prompt: Text(L("رقم الصف", "Row number")).foregroundStyle(theme.pack.soft.opacity(0.7)))
                        .font(.postText(size: 14, weight: .bold)).keyboardType(.numberPad).multilineTextAlignment(.center).textFieldStyle(.plain)
                        .focused($typing)
                        .frame(width: 92, height: 34)
                        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(theme.pack.line.opacity(0.5)))
                        .onSubmit(go)
                    Button(action: go) { Image(systemName: "checkmark").font(.system(size: 13, weight: .bold)).foregroundStyle(theme.pack.gold).frame(width: 34, height: 34).background(Circle().fill(theme.pack.gold.opacity(0.16))) }
                        .buttonStyle(PressScale()).accessibilityLabel(L("تم", "Done"))
                }
                .padding(12)
                .background(theme.surface)
                .onAppear { DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { typing = true } }
                .presentationCompactAdaptation(.popover)
            }
    }
    private func go() {
        let n = Int(text.compactMap { $0.wholeNumberValue.map(String.init) }.joined()) ?? 0
        asking = false
        guard n > 0 else { return }
        withAnimation(Motion.morph) { draft.row(tool, to: n - 1) }
    }
}

/// رابطُ يوتيوب يُلصق في مكانه من التذييل — وقائمةٌ كاملة («رابط | عنوان | مدّة» في كلّ سطر) تنزل مرّةً واحدة
private struct LinkTool: View {
    @Environment(\.theme) private var theme
    let draft: MaydanDraft
    @State private var open = false
    @State private var text = ""
    @State private var bad = false
    @FocusState private var typing: Bool
    var body: some View {
        HStack(spacing: 4) {
            ToolButton(glyph: "link", title: L("رابط يوتيوب", "YouTube link"), color: theme.pack.gold, on: open) {
                withAnimation(.smooth(duration: 0.25)) { open.toggle() }
                if open { DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { typing = true } }
            }
            if open {
                HStack(spacing: 6) {
                    TextField("", text: $text, prompt: Text(L("الصق رابط يوتيوب", "Paste a YouTube link")).foregroundStyle(theme.pack.soft.opacity(0.75)))
                        .font(.postText(size: 13, weight: .medium)).textFieldStyle(.plain).keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                        .focused($typing).submitLabel(.done).onSubmit(add).fieldAlignment()
                    if text.isEmpty {
                        PasteButton(payloadType: String.self) { xs in Task { @MainActor in take(xs.joined(separator: "\n")) } }
                            .labelStyle(.iconOnly).buttonBorderShape(.capsule).controlSize(.mini).tint(theme.pack.gold)
                    } else {
                        Button(action: add) { Image(systemName: "plus").font(.system(size: 12, weight: .bold)).foregroundStyle(theme.pack.gold).frame(width: 28, height: 28).contentShape(Circle()) }
                            .buttonStyle(PressScale()).accessibilityLabel(L("إضافة", "Add"))
                    }
                }
                .padding(.leading, 12).padding(.trailing, 5)
                .frame(width: 246, height: 34)
                .overlay(Capsule().strokeBorder(bad ? Theme.danger : theme.pack.gold, lineWidth: 1.4))
                .padding(.trailing, 3)
                .transition(.opacity.combined(with: .scale(scale: 0.8, anchor: L10n.current == .ar ? .trailing : .leading)))
            }
        }
        .onChange(of: text) { _, _ in bad = false }
    }
    private func add() { take(text) }
    private func take(_ s: String) {
        let n = withAnimation(Motion.morph) { draft.addVideos(s) }
        if n == 0 { bad = !s.isEmpty; if !s.isEmpty { text = s } } else { text = ""; bad = false }
    }
}
