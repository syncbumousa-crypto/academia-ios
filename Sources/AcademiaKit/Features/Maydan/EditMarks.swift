import SwiftUI

/// حبرُ التظليل كما في الموقع: لونُه على الصفحة، ولونُه في الشريط
enum MarkInk: String, CaseIterable, Identifiable {
    case y, g, b, p
    var id: String { rawValue }
    var color: Color {
        switch self {
        case .y: return Color(hex: 0xf3d27a)
        case .g: return Color(hex: 0x9fd6a8)
        case .b: return Color(hex: 0x9cc6ec)
        case .p: return Color(hex: 0xf2aec2)
        }
    }
    var name: String {
        switch self {
        case .y: return L("أصفر", "Yellow")
        case .g: return L("أخضر", "Green")
        case .b: return L("أزرق", "Blue")
        case .p: return L("وردي", "Pink")
        }
    }
}

/// أداةُ التظليل: قلمٌ على النصّ، أو مربّعٌ على منطقة
enum MarkTool: String { case pen, box }

/// ما يصير تظليلًا: صفحتُه وأسطرُه كسورًا منها، ونصُّه إن كان نصًّا
struct NewMark {
    let page: Int
    let bars: [HighlightMark.Bar]
    let text: String
    let box: Bool
}

extension MaydanState {
    /// لكلّ أداةٍ حبرُها، ويبقى على الجهاز
    func ink(_ t: MarkTool) -> MarkInk { t == .box ? inkBox : inkPen }
    func setInk(_ i: MarkInk, _ t: MarkTool) {
        if t == .box { inkBox = i; LocalPrefs.set("maydan.inkb", i.rawValue) } else { inkPen = i; LocalPrefs.set("maydan.ink", i.rawValue) }
    }
}

extension MaydanDraft {
    var marks: [JSONValue] { cards["hl"]?["marks"]?.array ?? [] }

    private func setMarks(_ ms: [JSONValue]) {
        var c = cards
        var hl = c["hl"]?.object ?? [:]
        hl["marks"] = .array(ms)
        c["hl"] = .object(hl)
        commit(c, films, key: "")
    }
    private func change(_ ids: Set<String>, _ f: (inout [String: JSONValue]) -> Void) {
        setMarks(marks.map { m in
            guard let k = m["id"]?.string, ids.contains(k), var o = m.object else { return m }
            f(&o)
            return .object(o)
        })
    }

    /// المحدَّدُ من تظليلات المصدر المفتوح
    var chosenMarks: [HighlightMark] { state.framed.isEmpty ? [] : state.entry.pack.marks.filter { state.framed.contains($0.id) } }

    func addMark(_ n: NewMark) {
        guard let f = state.file, !n.bars.isEmpty else { return }
        let id = NodeTree.newID()
        func four(_ v: Double) -> JSONValue { .number((v * 10_000).rounded() / 10_000) }
        var o: [String: JSONValue] = [
            "id": .string(id), "s": .string(f.suffix), "k": .number(Double(n.page)), "c": .array([]), "d": .string(RichDoc.isRTL(n.text) == true ? "r" : "l"),
            "col": .string(state.ink(n.box ? .box : .pen).rawValue), "kind": .string(n.box ? "box" : "t"),
            "bars": .array(n.bars.map { .array([four($0.left), four($0.right), four($0.top), four($0.bottom)]) }), "tx": .string(String(n.text.prefix(400)))]
        if !n.box { o["txv"] = .number(2) }
        setMarks(marks + [.object(o)])
        // أوّلُ ما يُنتهى منه يتحدّد
        state.framed = [id]
    }

    /// نقرُ تظليل: يُضاف بمجموعته إلى التحديد أو يُرفع منه
    func toggleMark(_ m: HighlightMark) {
        let unit = Set(m.group.map { g in state.entry.pack.marks.filter { $0.group == g }.map(\.id) } ?? [m.id])
        if state.framed.contains(m.id) { state.framed.subtract(unit) } else { state.framed.formUnion(unit) }
    }

    func inkMarks(_ ids: Set<String>, _ i: MarkInk) { change(ids) { $0["col"] = .string(i.rawValue) } }
    func removeMarks(_ ids: Set<String>) {
        setMarks(marks.filter { m in !(m["id"]?.string.map(ids.contains) ?? false) })
        state.framed.subtract(ids)
    }
    func groupMarks(_ ids: Set<String>) {
        let g = NodeTree.newID()
        let row = marks.first { m in m["id"]?.string.map(ids.contains) == true && !(m["c"]?.array ?? []).isEmpty }?["c"]
        change(ids) { $0["g"] = .string(g); if let row { $0["c"] = row } }
    }
    func ungroupMarks(_ ids: Set<String>) { change(ids) { $0["g"] = nil } }

    /// يُربط ما حُدِّد بمفهومٍ من الملخّص (‎nil‎ يفكّه) — وبعد الربط ينفكّ التحديد
    func linkMarks(_ ids: Set<String>, to concept: String?) {
        change(ids) { $0["c"] = .array(concept.map { [.string($0)] } ?? []) }
        state.framed = []
        if let concept, state.isOpen(.summary) { state.reveal(concept: concept); state.focus = .references }
    }

    /// صفٌّ جديدٌ في آخر مجلد: لتظليلٍ يُربط بالرقم الذي بعد الأخير
    func newRow(in folder: String) -> String {
        let id = NodeTree.newID()
        let into = folder == MaydanState.rootFolder ? nil : folder
        put(.summary, NodeTree.insert([.object(["id": .string(id), "t": .string("c"), "f": .string(""), "b": .string("")])], nodes(.summary), at: .end(into)))
        return id
    }
}

/// أدواتُ التظليل في تذييل المراجع والكتابُ مفتوح: القلمُ والمربّعُ وأحبارُهما — وإذا حُدِّد تظليلٌ سبقتها كبسولةٌ تربطه بصفّه وتجمّعه وتحذفه
struct MarkTools: View {
    @Environment(\.theme) private var theme
    let draft: MaydanDraft
    private var state: MaydanState { draft.state }

    var body: some View {
        let ms = draft.chosenMarks
        if !ms.isEmpty { chosen(ms) }
        HStack(spacing: 2) {
            tool(.pen, "mark", L("ظلّل نصًّا", "Highlight text"))
            tool(.box, "hl-box", L("ظلّل منطقة", "Highlight an area"))
            Rectangle().fill(theme.pack.line).frame(width: 1, height: 18).padding(.horizontal, 3)
            ForEach(MarkInk.allCases) { i in ink(i, ms) }
        }
        .padding(.horizontal, 4).padding(.vertical, 2)
        .toolCapsule()
    }

    private func tool(_ t: MarkTool, _ g: String, _ title: String) -> some View {
        let on = state.tool == t
        return Button { withAnimation(Motion.micro) { state.tool = on ? nil : t } } label: {
            GlyphIcon(g, size: 18).foregroundStyle(on ? theme.pack.name : theme.pack.count)
                .frame(width: 36, height: 36)
                .overlay(alignment: .bottom) { Capsule().fill(state.ink(t).color).frame(width: 16, height: 3).offset(y: -2) }
                .background { if on { Circle().fill(theme.pack.name.opacity(theme.isDark ? 0.16 : 0.1)).overlay(Circle().strokeBorder(theme.pack.name.opacity(0.4), lineWidth: 1.3)) } }
                .contentShape(Circle())
        }
        .buttonStyle(PressScale())
        .accessibilityLabel(title).accessibilityAddTraits(on ? .isSelected : [])
    }

    private func ink(_ i: MarkInk, _ ms: [HighlightMark]) -> some View {
        let cols = Set(ms.map(\.color))
        let on = ms.isEmpty ? state.ink(state.tool ?? .pen) == i : cols == [i.rawValue]
        return Button {
            if ms.isEmpty { state.setInk(i, state.tool ?? .pen) } else { draft.inkMarks(Set(ms.map(\.id)), i) }
        } label: {
            Circle().fill(i.color).frame(width: 18, height: 18)
                .frame(width: 30, height: 36)
                .background { if on { Circle().strokeBorder(theme.pack.name.opacity(0.55), lineWidth: 1.6).frame(width: 27, height: 27) } }
                .contentShape(Rectangle())
        }
        .buttonStyle(PressScale())
        .accessibilityLabel(i.name).accessibilityAddTraits(on ? .isSelected : [])
    }

    private func chosen(_ ms: [HighlightMark]) -> some View {
        let ids = Set(ms.map(\.id)), units = Set(ms.map { $0.group ?? $0.id }).count
        let group = ms.first?.group
        let one = ms.count > 1 && group != nil && ms.allSatisfy { $0.group == group }
        return HStack(spacing: 0) {
            HStack(spacing: 6) {
                Text(verbatim: "\(units)").font(.postText(size: 12, weight: .bold)).monospacedDigit().padding(.horizontal, 6).frame(height: 18).background(Capsule().fill(theme.pack.gold.opacity(0.2)))
                Text(units > 1 ? L("محدّدة", "selected") : one ? L("مجموعة محدّدة", "group selected") : L("تظليل محدّد", "highlight selected")).font(.postText(size: 12.5, weight: .bold))
            }
            .foregroundStyle(theme.pack.gold).padding(.horizontal, 12)
            line
            if !state.summaryFolders.isEmpty {
                LinkConcept(draft: draft, refs: Set(ms.map { $0.concepts.first }), key: ids, grows: true) { draft.linkMarks(ids, to: $0) }
                line
            }
            if one { ToolButton(glyph: "hl-ungrp", title: L("فكّ التجميع", "Ungroup")) { draft.ungroupMarks(ids) } }
            else if units > 1 { ToolButton(glyph: "hl-grp", title: L("جمّعها تظليلًا واحدًا", "Group into one highlight")) { draft.groupMarks(ids) } }
            ToolButton(glyph: "trash", title: L("حذف", "Delete"), color: Theme.danger) { withAnimation(Motion.micro) { draft.removeMarks(ids) } }.padding(.trailing, 3)
        }
        .padding(2)
        .toolCapsule()
        .transition(.opacity.combined(with: .scale(scale: 0.85)))
    }

    private var line: some View { Rectangle().fill(theme.pack.line).frame(width: 1, height: 18) }
}
