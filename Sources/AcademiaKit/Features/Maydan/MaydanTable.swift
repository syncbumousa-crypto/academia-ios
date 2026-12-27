import SwiftUI

/// صفٌّ في جدول الملخّص: مفهومٌ أو ترويسة. و«الملتصق» يتّصل بجاره بلا فسحة فيُقرآن جدولًا واحدًا
struct TableRow: Identifiable {
    enum Kind { case head([String]), concept(Concept) }
    let id: String
    let kind: Kind
    var up = false
    var down = false
    var isHead: Bool { if case .head = kind { return true }; return false }
}

/// جدولُ المفاهيم — للقراءة وللكتابة، كما في الكمبيوتر: رقمٌ فمصطلحٌ فمعنى، وترويساتٌ حيث وُضعت، وألوانٌ و«غير مطلوب»
/// وصفوفٌ ملتصقة. في القراءة نقرتان على خانةٍ تخفيانها؛ وفي التحرير تُكتب الخانةُ في مكانها وأدواتُ صفّها في التذييل
struct ConceptTable: View {
    @Environment(\.theme) private var theme
    let state: MaydanState
    let community: Community
    let size: CGSize
    let foot: CGFloat
    var onOpen: (Concept) -> Void

    var body: some View {
        let side: CGFloat = size.width < 420 ? 8 : 14
        let inner = size.width - 2 * side
        let num: CGFloat = inner < 270 ? 38 : inner < 400 ? 44 : 52
        // عمودُ المفهوم ثلثُه أو أقلّ، والمعنى ما بقي
        let term = (inner - num) * (inner < 270 ? 0.44 : inner < 400 ? 0.38 : inner < 640 ? 0.34 : 0.295)
        let gap: CGFloat = inner < 400 ? 10 : 14
        let rows = state.tableRows
        ScrollViewReader { proxy in
            ScrollView(.vertical, showsIndicators: false) {
                LazyVStack(spacing: 0) {
                    ForEach(rows) { r in
                        TableLine(row: r, state: state, community: community, num: num, term: term, onOpen: onOpen)
                            .padding(.bottom, r.isHead ? 8 : r.down ? -1 : gap)
                            // إطارُ المحدَّد فوق حدّ جاره الملتصق
                            .zIndex(state.row == r.id || state.pointed == r.id ? 1 : 0)
                            .id(r.id)
                    }
                }
                .padding(.horizontal, side)
                .padding(.top, 14).padding(.bottom, foot + (state.editing ? 30 : 0))
                .frame(minHeight: size.height, alignment: .top)
                .background { if state.editing { Color.clear.contentShape(Rectangle()).onTapGesture { state.row = nil; state.cell = nil } } }
            }
            .onChange(of: state.pointed, initial: true) { _, p in
                guard let p else { return }
                withAnimation(Motion.settle) { proxy.scrollTo(p, anchor: .center) }
            }
            .onChange(of: state.row) { was, r in
                // صفٌّ أُضيف: يُجلب إلى العين
                guard let r, state.editing, was != r, state.cell?.hasPrefix(r) == true else { return }
                withAnimation(Motion.settle) { proxy.scrollTo(r, anchor: UnitPoint(x: 0.5, y: 0.7)) }
            }
        }
    }
}

private struct TableLine: View {
    @Environment(\.theme) private var theme
    let row: TableRow
    let state: MaydanState
    let community: Community
    let num: CGFloat
    let term: CGFloat
    var onOpen: (Concept) -> Void

    private var line: Color { theme.isDark ? Color.white.opacity(0.14) : Color(hex: 0x14233f).opacity(0.13) }
    private var slim: Bool { num < 40 }
    private var tight: Bool { num < 50 }

    var body: some View {
        switch row.kind {
        case .head(let cells): head(cells)
        case .concept(let c): concept(c)
        }
    }

    private func outline(_ on: Bool, _ c: Color) -> some View {
        shape.strokeBorder(on ? c : line, lineWidth: on ? 1.6 : 1)
    }
    private var shape: UnevenRoundedRectangle {
        let t: CGFloat = row.up ? 0 : 12, b: CGFloat = row.down ? 0 : 12
        return UnevenRoundedRectangle(cornerRadii: RectangleCornerRadii(topLeading: t, bottomLeading: b, bottomTrailing: b, topTrailing: t), style: .continuous)
    }
    private var gold: Color { theme.pack.gold.opacity(0.85) }

    // MARK: الترويسة

    private func head(_ cells: [String]) -> some View {
        let on = state.editing && state.row == row.id
        return HStack(spacing: 0) {
            title(cells, 0).frame(width: num)
            title(cells, 1).padding(.horizontal, 10).frame(width: term, alignment: .leading)
            title(cells, 2).padding(.horizontal, 12).frame(maxWidth: .infinity, alignment: .leading)
        }
        .font(.postText(size: 12.5, weight: .bold)).foregroundStyle(theme.pack.count)
        .frame(minHeight: 37)
        .overlay(alignment: .leading) { line.frame(width: 1).padding(.leading, num) }
        .overlay(alignment: .leading) { line.frame(width: 1).padding(.leading, num + term) }
        .background(shape.fill(theme.isDark ? Color.white.opacity(0.065) : Color.white.opacity(0.7)))
        .overlay { outline(on, gold).allowsHitTesting(false) }
        .contentShape(shape)
        .onTapGesture { if state.editing { state.row = row.id; state.cell = nil } }
    }

    @ViewBuilder private func title(_ cells: [String], _ i: Int) -> some View {
        let t = cells.indices.contains(i) && !cells[i].isEmpty ? HTMLText.plain(cells[i]) ?? cells[i] : Self.name(i)
        let key = "\(row.id)|\(i)"
        if let d = state.draft {
            if state.cell == key {
                CellField(value: t, size: 12.5, weight: .bold, color: theme.pack.name, single: true, center: i == 0) { d.writeHead(row.id, i, $0) } done: { if state.cell == key { state.cell = nil } }
            } else {
                Text(t).lineLimit(2).frame(maxWidth: .infinity, minHeight: 30, alignment: i == 0 ? .center : .leading).contentShape(Rectangle())
                    .onTapGesture { state.row = row.id; state.cell = key; state.focus = .summary }
            }
        } else { Text(t).lineLimit(1) }
    }

    static func name(_ i: Int) -> String { i == 0 ? "#" : L("اسم العمود \(i)", "COLUMN \(i)") }

    // MARK: المفهوم

    private func concept(_ it: Concept) -> some View {
        let edit = state.editing
        let on = edit ? state.row == it.id : state.picksRow && state.tonguePick == it.id
        let pointed = state.pointed == it.id
        return HStack(spacing: 0) {
            Group {
                if edit {
                    Text(verbatim: "\(it.number)").font(.digits(size: tight ? 14 : 16)).foregroundStyle(theme.pack.name)
                        .frame(maxWidth: .infinity, maxHeight: .infinity).contentShape(Rectangle())
                        .onTapGesture { state.focus = .summary; state.cell = nil; state.row = on ? nil : it.id }
                        .accessibilityAddTraits(.isButton).accessibilityLabel(L("تحديد الصف \(it.number)", "Select row \(it.number)"))
                } else { NumberDisc(item: it, community: community, size: slim ? 31 : tight ? 36 : 44, state: state) }
            }
            .frame(width: num)
            if it.selfAnswering {
                // جوابُه في متنه: عمودٌ واحد بعرض الاثنين، وإخفاؤه إخفاءُ فراغاته
                let key = "\(it.id)|f", covered = PackProgress.shared.isCovered(key)
                RichHTML(html: it.front, size: 13.5, weight: .semibold, ink: it.optional ? theme.pack.soft : nil, cloze: covered ? .hidden([]) : .shown, maxImage: 260).padding(12).frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                    .onTapGesture(count: 2) { withAnimation(.easeOut(duration: 0.18)) { PackProgress.shared.cover([key], !covered) } }
                    .onTapGesture { if state.picksRow { state.tonguePick = it.id } else if covered && !edit { withAnimation(.easeOut(duration: 0.18)) { PackProgress.shared.cover([key], false) } } else { open(it) } }
            } else {
                cell(it, "f").frame(width: term, alignment: .leading)
                cell(it, "b").frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .frame(minHeight: edit ? 46 : 64)
        .fixedSize(horizontal: false, vertical: true)
        .overlay(alignment: .leading) { line.frame(width: 1).padding(.leading, num) }
        .overlay(alignment: .leading) { if !it.selfAnswering { line.frame(width: 1).padding(.leading, num + term) } }
        .background { fill(it, pointed) }
        .overlay { outline(pointed || on, pointed ? PackArea.summary.tone(theme.isDark) : gold).allowsHitTesting(false) }
        .contentShape(shape)
    }

    private func open(_ it: Concept) {
        if let d = state.draft {
            state.row = it.id; state.cell = nil
            d.edit(it.id, .summary)
        } else { onOpen(it) }
    }

    @ViewBuilder private func cell(_ it: Concept, _ field: String) -> some View {
        let html = field == "f" ? it.front : it.back
        let front = field == "f"
        let key = "\(it.id)|\(field)"
        let size: CGFloat = front ? (slim ? 12 : tight ? 13 : 14) : (slim ? 12.5 : tight ? 13 : 13.5)
        let side: CGFloat = slim ? (front ? 6 : 8) : (front ? 10 : 12)
        let covered = PackProgress.shared.isCovered(key)
        let color = it.optional ? theme.pack.soft : theme.pack.name
        if let d = state.draft, state.cell == key {
            CellField(value: html, size: size, weight: front ? .bold : .medium, color: theme.pack.name, single: front) { d.write(it.id, field, $0) } done: { next in
                if state.cell == key { state.cell = next && front ? "\(it.id)|b" : nil }
            }
            .toolbar { ToolbarItemGroup(placement: .keyboard) { bar(d, key) } }
            .padding(.horizontal, side).padding(.vertical, 11)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(theme.pack.gold, lineWidth: 2).padding(2).allowsHitTesting(false))
        } else {
            Group {
                if html.isEmpty && state.editing { Text(front ? L("المصطلح", "Term") : L("المعنى", "Meaning")).font(.postText(size: size, weight: .medium)).foregroundStyle(theme.pack.soft.opacity(0.5)) }
                else { RichHTML(html: html, size: size, weight: front ? .bold : .medium, ink: it.optional ? color : nil, maxImage: front ? 160 : 260) }
            }
            .opacity(covered ? 0 : 1)
            .padding(.horizontal, side).padding(.vertical, state.editing ? 11 : 12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .overlay { if covered { RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder((theme.isDark ? Color(hex: 0xe9eef0) : Color(hex: 0x14233f)).opacity(0.25), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4])).padding(7) } }
            .contentShape(Rectangle())
            .onTapGesture(count: 2) { withAnimation(.easeOut(duration: 0.18)) { PackProgress.shared.cover([key], !covered) } }
            .onTapGesture {
                if state.editing {
                    state.focus = .summary
                    // متنٌ منسَّق (كُتب في نافذة البطاقة): يُحرَّر فيها، والنصُّ يُكتب في خانته
                    if HTMLText.isRich(html) { open(it) } else { state.row = it.id; state.cell = key }
                } else if state.picksRow { state.tonguePick = it.id }
                else if covered { withAnimation(.easeOut(duration: 0.18)) { PackProgress.shared.cover([key], false) } }
                else { onOpen(it) }
            }
            .accessibilityLabel(covered ? L("مخفيّ", "Hidden") : HTMLText.plain(html) ?? "")
        }
    }

    /// فوق لوحة المفاتيح والخانةُ تُكتب: مفهومٌ جديدٌ تحت هذا، والخانةُ التالية، وتمّ
    @ViewBuilder private func bar(_ d: MaydanDraft, _ key: String) -> some View {
        Button { withAnimation(Motion.morph) { d.addConcept() } } label: { Label(L("مفهوم", "Concept"), systemImage: "plus").labelStyle(.titleAndIcon) }
        Spacer()
        Button(L("التالي", "Next")) { d.nextCell(after: key) }.disabled(d.cell(after: key) == nil)
        Button(L("تم", "Done")) { state.cell = nil }.fontWeight(.bold)
    }

    @ViewBuilder private func fill(_ it: Concept, _ pointed: Bool) -> some View {
        let dark = theme.isDark
        ZStack {
            if pointed { shape.fill(PackArea.summary.rgb.color.opacity(0.14)) }
            switch it.tint {
            case "y"?: shape.fill(Color(hex: 0xfde68a).opacity(dark ? 0.13 : 0.38))
            case "g"?: shape.fill(Color(hex: dark ? 0x86efac : 0xbbf7d0).opacity(dark ? 0.12 : 0.45))
            case "b"?: shape.fill(Color(hex: dark ? 0x93c5fd : 0xbfdbfe).opacity(dark ? 0.13 : 0.45))
            default: EmptyView()
            }
            if it.optional { Stripes().stroke(Color(hex: 0x7f7f7f).opacity(0.16), lineWidth: 2).clipShape(shape) }
        }
    }
}

/// خطوطٌ مائلة: «غير مطلوب»
struct Stripes: Shape {
    var gap: CGFloat = 9.9
    func path(in r: CGRect) -> Path {
        var p = Path()
        var x = r.minX - r.height
        while x < r.maxX {
            p.move(to: CGPoint(x: x, y: r.maxY)); p.addLine(to: CGPoint(x: x + r.height, y: r.minY))
            x += gap
        }
        return p
    }
}

/// خانةٌ تُكتب في مكانها. ‎`single`‎: «عودة» تُنهيها (وفي المصطلح تنقل إلى المعنى)، وغيرُها سطرٌ جديد.
/// يُحفظ ما يُكتب بعد لحظةٍ من آخر حرف، وحين يتركها المؤشّر
struct CellField: View {
    @Environment(\.theme) private var theme
    let value: String
    let size: CGFloat
    let weight: Font.Weight
    let color: Color
    var single = false
    var center = false
    let change: (String) -> Void
    /// ‎`true`‎: بـ«عودة»
    let done: (Bool) -> Void
    @State private var text = ""
    @State private var saved = ""
    @State private var wait: Task<Void, Never>?
    @FocusState private var typing: Bool

    init(value: String, size: CGFloat, weight: Font.Weight, color: Color, single: Bool = false, center: Bool = false, change: @escaping (String) -> Void, done: @escaping (Bool) -> Void) {
        self.value = value; self.size = size; self.weight = weight; self.color = color; self.single = single; self.center = center; self.change = change; self.done = done
    }
    init(value: String, size: CGFloat, weight: Font.Weight, color: Color, single: Bool = false, center: Bool = false, change: @escaping (String) -> Void, done: @escaping () -> Void) {
        self.init(value: value, size: size, weight: weight, color: color, single: single, center: center, change: change, done: { (_: Bool) in done() })
    }

    var body: some View {
        TextField("", text: $text, axis: .vertical)
            .font(.postText(size: size, weight: weight)).foregroundStyle(color)
            .lineSpacing(size * 0.28)
            .textFieldStyle(.plain).autocorrectionDisabled()
            .multilineTextAlignment(center ? .center : .leading)
            .focused($typing)
            .frame(maxWidth: .infinity, alignment: center ? .center : .leading)
            .environment(\.layoutDirection, (RichDoc.isRTL(text) ?? (L10n.current == .ar)) ? .rightToLeft : .leftToRight)
            .onAppear { text = value; saved = value; DispatchQueue.main.async { typing = true } }
            .onChange(of: text) { _, t in
                if single, t.contains(where: \.isNewline) { text = t.filter { !$0.isNewline }; push(); done(true); return }
                wait?.cancel()
                wait = Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(420))
                    if !Task.isCancelled { push() }
                }
            }
            .onChange(of: typing) { was, on in if was && !on { push(); done(false) } }
            .onDisappear(perform: push)
    }
    private func push() {
        wait?.cancel()
        let t = text.filter { !(single && $0.isNewline) }
        guard t != saved else { return }
        saved = t
        change(t)
    }
}
