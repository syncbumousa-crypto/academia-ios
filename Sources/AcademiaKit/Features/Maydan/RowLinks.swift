import SwiftUI
import PDFKit

extension MaydanState {
    /// ما تطلبه قائمةُ الصفّ فيفتحه لوحُ الملخّص بعد أن تُغلق
    enum Ask: Equatable { case card(String), exam(String, [String]) }

    /// تظليلاتُ مفهومٍ وحداتٍ (المجموعةُ وحدةٌ واحدة) بترتيبها في المصدر
    func units(of c: Concept) -> [[HighlightMark]] {
        var out: [String: [HighlightMark]] = [:], order: [String] = []
        func top(_ m: HighlightMark) -> Double { m.bars.map(\.top).min() ?? 0 }
        func before(_ a: HighlightMark, _ b: HighlightMark) -> Bool { (a.source, a.page, top(a)) < (b.source, b.page, top(b)) }
        for m in entry.pack.marks.filter({ $0.concepts.contains(c.id) || c.key.map($0.concepts.contains) == true }).sorted(by: before) {
            let k = m.group ?? m.id
            if out[k] == nil { order.append(k) }
            out[k, default: []].append(m)
        }
        return order.compactMap { out[$0] }
    }

    /// أسئلةُ البنك المربوطةُ به
    func questions(of c: Concept) -> [PackNode] {
        entry.pack.bank.leaves.filter { n in
            let ls: [String] = { switch n { case .question(let q): return q.links; case .card(let x): return x.links; default: return [] } }()
            return ls.contains { $0 == c.id || $0 == c.key }
        }
    }
}

/// لمسُ رقم المفهوم: ما رُبط به — تظليلاتُه في المصادر، وأسئلتُه في البنك بدوائر مرّاتك
struct RowLinks: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    let item: Concept
    let state: MaydanState
    let community: Community
    @State private var asked: Bool?
    @State private var wide: String?

    private var gold: Color { theme.isDark ? Color(hex: 0xe1c172) : Color(hex: 0xb08310) }
    private var quiet: Color { theme.ink.opacity(0.55) }
    private var plate: Color { theme.isDark ? Color.white.opacity(0.045) : Color(hex: 0x14233f).opacity(0.045) }

    var body: some View {
        let us = state.units(of: item), qs = state.questions(of: item)
        let onQuestions = asked ?? us.isEmpty
        VStack(alignment: .leading, spacing: 6) {
            Text(us.isEmpty && qs.isEmpty ? L("الصف \(item.number)", "Row \(item.number)") : L("مربوط بالصف \(item.number)", "Linked to row \(item.number)"))
                .font(.postText(size: 11.5, weight: .semibold)).foregroundStyle(quiet).padding(.horizontal, 8).padding(.top, 2)
            if us.isEmpty && qs.isEmpty { none } else {
                if !qs.isEmpty { tabs(us.count, qs.count, onQuestions) }
                ScrollView {
                    VStack(alignment: .leading, spacing: 6) {
                        if qs.isEmpty || !onQuestions {
                            if us.isEmpty { none }
                            ForEach(us, id: \.first?.id) { u in unit(u) }
                        } else {
                            ForEach(qs) { q in question(q) }
                        }
                    }
                }
                .scrollBounceBehavior(.basedOnSize)
                .hugHeight(330)
                if !qs.isEmpty && onQuestions { test(qs) }
            }
        }
        .padding(9)
        .frame(width: 330)
        .background(theme.surface)
        .environment(\.layoutDirection, L10n.current.direction)
    }

    private var none: some View {
        Text(L("غير مربوط بشيء", "Not linked to anything")).font(.postText(size: 12.5, weight: .semibold)).foregroundStyle(quiet).padding(.horizontal, 10).padding(.top, 4).padding(.bottom, 8)
    }

    private func tabs(_ marks: Int, _ asks: Int, _ on: Bool) -> some View {
        HStack(spacing: 3) {
            tab("mark", L("التظليلات", "Highlights"), marks, !on) { asked = false }
            tab("k-q", L("الأسئلة", "Questions"), asks, on) { asked = true }
        }
        .padding(3)
        .background(Capsule().fill(theme.ink.opacity(0.07)))
    }

    private func tab(_ g: String, _ t: String, _ n: Int, _ on: Bool, _ act: @escaping () -> Void) -> some View {
        Button { withAnimation(.smooth(duration: 0.22)) { act() } } label: {
            HStack(spacing: 6) {
                GlyphIcon(g, size: 16)
                Text(t).font(.postText(size: 12.5, weight: .bold))
                Text(verbatim: "\(n)").font(.postText(size: 10.5, weight: .bold)).monospacedDigit().padding(.horizontal, 6).frame(height: 16).background(Capsule().fill(theme.ink.opacity(0.1)))
            }
            .foregroundStyle(on ? gold : theme.ink.opacity(0.6))
            .frame(maxWidth: .infinity).frame(height: 32)
            .background { if on { Capsule().fill(theme.isDark ? Color(hex: 0x33424a) : .white).shadow(color: .black.opacity(0.14), radius: 3, y: 1) } }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    // MARK: التظليلات

    private func unit(_ u: [HighlightMark]) -> some View {
        let words = u.filter { !$0.isBox && !$0.text.isEmpty }, pictures = u.filter { $0.isBox || $0.text.isEmpty }
        return Button { dismiss(); if let m = u.first { state.openPage(m) } } label: {
            VStack(alignment: .leading, spacing: 6) {
                if !words.isEmpty {
                    Text(Self.inked(words)).font(.postText(size: 13.5, weight: .medium)).lineSpacing(6).multilineTextAlignment(.leading)
                }
                if !pictures.isEmpty { FlowLayout(spacing: 6) { ForEach(pictures) { m in MarkPicture(mark: m, state: state) } } }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(plate))
            .contentShape(Rectangle())
        }
        .buttonStyle(PressScale())
        .accessibilityHint(L("إلى موضعه في المصدر", "Show it in the source"))
    }

    /// نصوصُ التظليل بألوانها، وأجزاءُ المجموعة في سطرٍ واحد
    private static func inked(_ ms: [HighlightMark]) -> AttributedString {
        var out = AttributedString()
        for m in ms {
            var a = AttributedString(" " + m.text + " ")
            a.backgroundColor = m.tint.color
            a.foregroundColor = Color(hex: 0x1d1f21)
            out += a
            out += AttributedString(" ")
        }
        return out
    }

    // MARK: الأسئلة

    private func question(_ n: PackNode) -> some View {
        let (rec, glyph): (String, String) = {
            switch n {
            case .question(let q): return (q.recordID, q.type == .cloze ? "k-cloze" : q.type == .io ? "k-io" : "k-q")
            case .card(let c): return (c.recordID, c.type == .cloze ? "k-cloze" : c.type == .io ? "k-io" : "k-c")
            default: return (n.id, "k-q")
            }
        }()
        let past = Self.history(model.study(community).record(rec))
        let open = wide == n.id
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 9) {
                Button { dismiss(); state.ask = .card(n.id) } label: {
                    HStack(spacing: 9) {
                        GlyphIcon(glyph, size: 20)
                        Text(n.title).font(.postText(size: 13, weight: .semibold)).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .foregroundStyle(gold).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                if past.isEmpty { Text(L("ما اختبرته", "Not tested")).font(.postText(size: 11, weight: .semibold)).foregroundStyle(quiet) }
                else {
                    Button { withAnimation(.smooth(duration: 0.22)) { wide = open ? nil : n.id } } label: {
                        HStack(spacing: 3) {
                            if past.count > 6 { Text(verbatim: "···").font(.postText(size: 11, weight: .bold)).foregroundStyle(quiet) }
                            Attempts(past: Array(past.suffix(6)))
                        }
                        .padding(.vertical, 8).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).disabled(past.count <= 6)
                    .accessibilityLabel(L("كل محاولاتك", "All your attempts") + " · \(past.count)")
                }
            }
            if open {
                VStack(alignment: .leading, spacing: 6) {
                    Text(L("كل محاولاتك", "All your attempts") + " · \(past.count) · \(past.filter { $0 }.count) " + L("صح", "right")).font(.postText(size: 10.5, weight: .semibold)).foregroundStyle(quiet)
                    FlowLayout(spacing: 4) { ForEach(Array(past.enumerated()), id: \.offset) { i, y in Attempts.dot(y, i == past.count - 1, theme.isDark) } }
                        .environment(\.layoutDirection, .leftToRight)
                    HStack { Text(L("الأقدم", "Oldest")); Spacer(); Text(L("الأحدث", "Newest")) }
                        .font(.postText(size: 9.5, weight: .semibold)).foregroundStyle(quiet).environment(\.layoutDirection, .leftToRight)
                }
                .transition(.opacity)
            }
        }
        .padding(.horizontal, 10).padding(.vertical, 5)
        .frame(minHeight: 42)
        .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(plate))
    }

    /// تاريخُ إجاباته، وما سبق التاريخَ يُقرَّب من العدّادين: الصوابُ ثمّ الخطأ
    private static func history(_ r: SRSRecord) -> [Bool] {
        let h = r.history.map { $0 == "y" }, all = r.ok + r.no
        guard all > h.count else { return h }
        var miss = min(all, 50) - h.count
        guard miss > 0 else { return h }
        var last: [Bool] = []
        if h.isEmpty { last = [r.last ?? (r.ok > 0)]; miss -= 1 }
        var right: Int = r.ok
        for x in h where x { right -= 1 }
        if last.first == true { right -= 1 }
        let y: Int = min(miss, max(0, right))
        return [Bool](repeating: true, count: y) + [Bool](repeating: false, count: miss - y) + last + h
    }

    private func test(_ qs: [PackNode]) -> some View {
        Button { dismiss(); state.ask = .exam(HTMLText.plain(item.front) ?? "", qs.map(\.id)) } label: {
            HStack(spacing: 7) { Image(systemName: "play.fill").font(.system(size: 10)); Text(L("اختبرني فيها", "Test me on these")).font(.postText(size: 13, weight: .bold)) }
                .foregroundStyle(Color(hex: 0x1a1406))
                .frame(maxWidth: .infinity).frame(height: 36)
                .background(Capsule().fill(Color(hex: 0xe1c172)))
        }
        .buttonStyle(PressScale()).padding(.top, 2)
    }
}

/// دوائرُ المحاولات: الأخيرةُ بإطار
private struct Attempts: View {
    @Environment(\.theme) private var theme
    let past: [Bool]
    var body: some View {
        HStack(spacing: 3) { ForEach(Array(past.enumerated()), id: \.offset) { i, y in Self.dot(y, i == past.count - 1, theme.isDark) } }
            .environment(\.layoutDirection, .leftToRight)
    }
    static func dot(_ y: Bool, _ last: Bool, _ dark: Bool) -> some View {
        let c = y ? Color(hex: dark ? 0x6cc48a : 0x4fae73) : Color(hex: dark ? 0xef6b6b : 0xe05a5a)
        return Circle().fill(c).frame(width: last ? 11 : 9, height: last ? 11 : 9)
            .padding(last ? 3.5 : 0)
            .overlay { if last { Circle().strokeBorder(c, lineWidth: 1.5) } }
    }
}

/// تظليلُ مربّع: صورتُه مقصوصةً من صفحته — أو رقمُ الصفحة إن كان المصدرُ مخفيًّا
private struct MarkPicture: View {
    @Environment(\.theme) private var theme
    let mark: HighlightMark
    let state: MaydanState
    @State private var image: UIImage?
    var body: some View {
        let r = mark.bars.reduce((1.0, 0.0, 1.0, 0.0)) { (min($0.0, $1.left), max($0.1, $1.right), min($0.2, $1.top), max($0.3, $1.bottom)) }
        let shape = max(0.3, min(4.6, (r.1 - r.0) / max(0.001, r.3 - r.2) * 0.707))
        Group {
            if let image { Image(uiImage: image).resizable().scaledToFit().frame(height: 64) }
            else {
                Color(hex: 0xf4f2ec).frame(width: 64 * CGFloat(shape), height: 64)
                    .overlay(Text(L("ص \(mark.page)", "p. \(mark.page)")).font(.postText(size: 11, weight: .bold)).foregroundStyle(Color(hex: 0x6b7180)))
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 4, style: .continuous).strokeBorder(mark.tint.color, lineWidth: 1.5))
        .task {
            guard let f = state.entry.pack.references.first(where: { $0.suffix == mark.source }), let doc = BookShelf.shared.document(f), let p = doc.page(at: mark.page - 1) else { return }
            let b = p.bounds(for: .cropBox), w: CGFloat = 1400
            guard b.width > 0 else { return }
            let whole = p.thumbnail(of: CGSize(width: w, height: w * b.height / b.width), for: .cropBox)
            guard let g = whole.cgImage else { return }
            let iw = CGFloat(g.width), ih = CGFloat(g.height)
            if let c = g.cropping(to: CGRect(x: r.0 * iw, y: r.2 * ih, width: max(1, (r.1 - r.0) * iw), height: max(1, (r.3 - r.2) * ih))) { image = UIImage(cgImage: c) }
        }
    }
}
