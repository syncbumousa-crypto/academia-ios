import SwiftUI

/// عرضُ الملخّص بلغةٍ أخرى: نسخةُ صاحبه بها إن كُتبت، وإلّا ترجمةٌ آليّة — والمحفوظُ لا يُمسّ
@MainActor
struct DeckLingo {
    /// للكلّ (‎nil‎: كما كُتب)، ولصفوفٍ وحدَها
    let to: String?
    let rows: [String: String]
    let base: String
    let source: Translator.Source
    let community: Community
    /// ما تُرجم آليًّا، وما ينتظر، ومن أيّ لغة
    private(set) var machine = 0
    private(set) var waiting = 0
    private(set) var from: String?

    init(to: String?, rows: [String: String], base: String, source: Translator.Source, community: Community) {
        self.to = to; self.rows = rows; self.base = base; self.source = source; self.community = community
    }

    /// لغةُ المكتوب: ما سمّاه صاحبُه، وإلّا فبكلام أوّل ستّين بطاقة (بلا وسومها)
    nonisolated static func base(_ p: PackData) -> String {
        if let t = p.tongue, !t.isEmpty { return t }
        var text = "", n = 0
        for l in p.summary.leaves {
            guard case .card(let c) = l else { continue }
            text += c.front + " " + c.back + " "
            n += 1
            if n == 60 { break }
        }
        return Langs.detect(text) ?? "ar"
    }

    mutating func view(_ ns: [PackNode]) -> [PackNode] {
        var out: [PackNode] = []
        out.reserveCapacity(ns.count)
        for n in ns {
            switch n {
            case .card(let c): out.append(.card(card(c)))
            case .folder(var f):
                f.name = name(f.name)
                f.children = view(f.children)
                if let to, to != base {
                    f.headers = headers(f.headers, f.headTongues[to])
                    for i in f.heads.indices { f.heads[i].cells = headers(f.heads[i].cells, f.heads[i].tongues[to]) }
                }
                out.append(.folder(f))
            default: out.append(n)
            }
        }
        return out
    }

    /// اسمٌ يتبع لغةَ العرض، ويبقى بأصله حتّى تصل ترجمتُه
    func name(_ s: String) -> String {
        let cur = to ?? base
        guard let l = Langs.detect(s), l != cur, case .text(let t) = Translator.shared.ask(s, to: cur, source, community) else { return s }
        return t
    }

    private func headers(_ was: [String], _ own: [String]?) -> [String] { own ?? was.map(name) }

    private mutating func card(_ was: PackNode.Card) -> PackNode.Card {
        var c = was
        var cur = c.tongue ?? base
        func turn(_ t: String) {
            guard t != cur else { return }
            c.tongues[cur] = c.front.isEmpty && c.back.isEmpty ? nil : PackNode.Side(front: c.front, back: c.back)
            let g = c.tongues[t] ?? PackNode.Side()
            c.front = g.front; c.back = g.back
            c.tongues[t] = nil
            cur = t
        }
        let first = cur
        if let to, to != base { turn(to) }
        if let r = rows[c.id] { turn(r) }
        c.front = fill(c.front, c, \.front, cur, first)
        c.back = fill(c.back, c, \.back, cur, first)
        return c
    }

    /// ما لم يُكتب بهذه اللغة: من أصله، وإلّا فمن أيّ لغةٍ كُتب بها
    private mutating func fill(_ now: String, _ c: PackNode.Card, _ side: KeyPath<PackNode.Side, String>, _ cur: String, _ first: String) -> String {
        func has(_ k: String) -> String? { c.tongues[k].map { $0[keyPath: side] }.flatMap { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : $0 } }
        guard now.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return now }
        guard let k = has(first) != nil && first != cur ? first : c.tongues.keys.sorted().first(where: { $0 != cur && has($0) != nil }), let text = has(k) else { return now }
        // ما لا كلامَ فيه (صورة، رقم) أو كُتب بها أصلًا يبقى كما هو
        guard let l = Langs.detect(text), l != cur else { return text }
        switch Translator.shared.ask(text, to: cur, source, community) {
        case .text(let t): machine += 1; from = k; return t
        case .waiting: waiting += 1; from = k; return Translator.pending
        case .none: return text
        }
    }
}

extension MaydanState {
    /// لغةُ ما كتبه صاحبُه
    var written: String { DeckLingo.base(entry.pack) }

    /// العنوانُ كما يُعرض
    var title: String? {
        guard let t = entry.pack.title, !t.isEmpty else { return nil }
        guard !editing, tongue != nil else { return t }
        return DeckLingo(to: tongue, rows: [:], base: written, source: .post(entry.post.id), community: home).name(t)
    }

    /// والكبسولةُ على الصفّ: لمسُ الصفّ يختاره لها ولا يفتحه
    var picksRow: Bool { !editing && tongueOpen && tongueRow }

    /// يُعرض الجدولُ كلُّه بها (وتُنسى لغاتُ الصفوف)، أو الصفُّ المحدَّد وحدَه
    func speak(_ to: String) {
        Translator.shared.retry()
        let base = written
        if !tongueRow {
            tongue = to == base ? nil : to
            rowTongues = [:]
        } else if let r = tonguePick {
            rowTongues[r] = to == (tongue ?? base) ? nil : to
        }
    }
}

/// كبسولةُ اللغة: أيقونةٌ تنبسط في مكانها عن نطاقين (الجدول كلّه · الصف المحدَّد) ولغتيك، والنقاطُ لباقي اللغات.
/// في القراءة تبدّل العرضَ وحدَه، وفي التحرير تبدّل ما يُكتب
struct LangSeg: View {
    @Environment(\.theme) private var theme
    let state: MaydanState
    var draft: MaydanDraft? = nil
    @State private var more = false

    private struct Facts { var current: String?; var mixed = false; var row: String? }
    private var facts: Facts {
        let base = state.written
        if draft != nil {
            let row = state.row.flatMap { $0.hasPrefix("h:") ? nil : $0 }
            var seen = Set<String>(), own = base
            for l in state.entry.pack.summary.leaves { if case .card(let c) = l { let t = c.tongue ?? base; seen.insert(t); if c.id == row { own = t } } }
            let mixed = seen.count > 1
            return Facts(current: state.tongueRow ? (row == nil ? nil : own) : mixed ? nil : base, mixed: mixed, row: row)
        }
        let all = state.tongue ?? base
        let mixed = state.rowTongues.values.contains { $0 != all }
        if state.tongueRow { return Facts(current: state.tonguePick.map { state.rowTongues[$0] ?? all }, mixed: mixed, row: state.tonguePick) }
        return Facts(current: mixed ? nil : all, mixed: mixed)
    }

    var body: some View {
        let f = facts, open = state.tongueOpen, mine = Langs.mine
        HStack(spacing: 0) {
            Button {
                withAnimation(.smooth(duration: 0.3)) { state.tongueOpen.toggle(); if !state.tongueOpen { more = false } }
            } label: {
                Group { if draft?.translating == true { ProgressView().controlSize(.small) } else { GlyphIcon("e-lang", size: 18).foregroundStyle(theme.pack.name) } }
                    .frame(width: 36, height: 36)
                    .background { if open { Circle().fill(theme.pack.name.opacity(theme.isDark ? 0.14 : 0.08)).overlay(Circle().strokeBorder(theme.pack.name.opacity(theme.isDark ? 0.4 : 0.3), lineWidth: 1.3)) } }
                    .overlay(alignment: .topTrailing) { if f.mixed && !open { Circle().fill(theme.pack.gold).frame(width: 7, height: 7).padding(5) } }
                    .contentShape(Circle())
            }
            .buttonStyle(PressScale())
            .accessibilityLabel(L("لغة المحتوى", "Content language")).accessibilityAddTraits(open ? .isSelected : [])
            if open {
                HStack(spacing: 1) {
                    split
                    scope("ln-all", L("الجدول كله", "The whole table"), !state.tongueRow) { state.tongueRow = false }
                    scope("ln-row", L("الصف المحدد", "The selected row"), state.tongueRow) { state.tongueRow = true }
                    split
                    ForEach(mine, id: \.self) { word($0, f) }
                    if !more, let c = f.current, !mine.contains(c) { word(c, f) }
                    scope("e-dots", L("لغات أخرى", "Other languages"), more) { more.toggle() }
                    if more { ForEach(Langs.all.filter { !mine.contains($0.code) }) { word($0.code, f) } }
                }
                .transition(.opacity.combined(with: .scale(scale: 0.6, anchor: L10n.current == .ar ? .trailing : .leading)))
            }
        }
        .padding(2).toolCapsule()
    }

    private var split: some View { Rectangle().fill(theme.pack.line).frame(width: 1, height: 18).padding(.horizontal, 5) }

    private func scope(_ g: String, _ t: String, _ on: Bool, _ act: @escaping () -> Void) -> some View {
        Button { withAnimation(.smooth(duration: 0.3)) { act() } } label: {
            Group { if g == "e-dots" { Image(systemName: "ellipsis").font(.system(size: 14, weight: .bold)) } else { GlyphIcon(g, size: 17) } }
                .foregroundStyle(theme.pack.name.opacity(on ? 1 : 0.55)).frame(width: 34, height: 34)
                .background { if on { Circle().fill(theme.pack.name.opacity(theme.isDark ? 0.14 : 0.1)).overlay(Circle().strokeBorder(theme.pack.name.opacity(0.36), lineWidth: 1.3)) } }
                .contentShape(Rectangle())
        }
        .buttonStyle(PressScale()).accessibilityLabel(t).accessibilityAddTraits(on ? .isSelected : [])
    }

    private func word(_ c: String, _ f: Facts) -> some View {
        let on = f.current == c, off = state.tongueRow && f.row == nil
        return Button {
            withAnimation(Motion.morph) { if let draft { draft.speak(c, only: state.tongueRow ? f.row : nil) } else { state.speak(c) } }
        } label: {
            Text(Langs.of(c)?.name ?? c).font(.postText(size: 12.5, weight: .semibold)).lineLimit(1).fixedSize()
                .foregroundStyle(on ? (theme.isDark ? Color(hex: 0x10161c) : .white) : theme.pack.name.opacity(0.65))
                .padding(.horizontal, 11).frame(height: 32)
                .background(Capsule().fill(on ? (theme.isDark ? Color.white.opacity(0.92) : Color(hex: 0x14233f)) : .clear))
                .contentShape(Capsule())
        }
        .buttonStyle(PressScale())
        .disabled(off).opacity(off ? 0.4 : 1)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// «مترجَم آليًّا من …»
struct MachineMark: View {
    @Environment(\.theme) private var theme
    let from: String
    var back: (() -> Void)? = nil
    var body: some View {
        let tint = theme.isDark ? Color(hex: 0x56b8b0) : Color(hex: 0x2c5e65)
        HStack(spacing: 5) {
            GlyphIcon("tr", size: 14).foregroundStyle(tint)
            Text(L("مترجم آليا من \(Langs.name(from))", "Machine-translated from \(Langs.name(from))")).foregroundStyle(theme.pack.soft)
            if let back {
                Text(verbatim: "·").foregroundStyle(theme.pack.soft)
                Button(action: back) { Text(L("عرض الأصل", "Show original")).fontWeight(.semibold).foregroundStyle(tint).padding(.vertical, 8).contentShape(Rectangle()) }.buttonStyle(.plain)
            }
        }
        .font(.postText(size: 12, weight: .medium)).lineLimit(1)
        .transition(.opacity)
    }
}

/// مكانَ نصٍّ تُنتظر ترجمتُه: سطران يلمعان
struct PendingLines: View {
    @Environment(\.accessibilityReduceMotion) private var still
    var size: CGFloat = 14
    @State private var on = false
    var body: some View {
        VStack(alignment: .leading, spacing: size * 0.62) {
            bar(0.88)
            bar(0.7)
        }
        .padding(.vertical, 4)
        .frame(minWidth: 80, maxWidth: .infinity, alignment: .leading)
        .opacity(on ? 1 : 0.45)
        .onAppear { if !still { withAnimation(.easeInOut(duration: 0.75).repeatForever(autoreverses: true)) { on = true } } }
        .accessibilityLabel(L("يترجم…", "Translating…"))
    }
    private func bar(_ w: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: 5).fill(Color(hex: 0x7f8c96).opacity(0.3)).frame(height: size * 0.72)
            .scaleEffect(x: w, y: 1, anchor: L10n.current == .ar ? .trailing : .leading)
    }
}
