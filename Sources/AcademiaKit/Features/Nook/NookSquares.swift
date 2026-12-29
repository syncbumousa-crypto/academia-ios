import SwiftUI

/// مربّعاتُ المادة الخمسة: صفٌّ في الآيباد كالكمبيوتر، وتحت بعضها في الجوال. الضيّقُ يقول خبرَه بلمحةٍ على أرضٍ هي مقياسُه،
/// والسهمُ ينشره (وفي الآيباد ينشر الصفَّ كلَّه)
struct NookSquares: View {
    @Environment(\.horizontalSizeClass) private var hSize
    let facts: NookFacts
    /// ما يفتحه صاحبُه ليكتبه
    let edit: (NookCell) -> Void
    @AppStorage("nook.wide") private var wide = Rehearsal.part == "open" ? "info,doc,abs,grade,src" : ""

    private var cells: [NookCell] { NookCell.allCases.filter { !($0 == .abs && facts.community.hidesAbsence) } }
    private var phone: Bool { hSize == .compact }
    private func isOpen(_ c: NookCell) -> Bool { wide.split(separator: ",").contains { $0 == c.rawValue } }

    var body: some View {
        if phone {
            VStack(spacing: 14) { ForEach(cells) { square($0) } }
        } else {
            NookRow(shares: cells.map(\.share), spacing: 14) { ForEach(cells) { square($0) } }
        }
    }

    private func toggle(_ c: NookCell) {
        var on = Set(wide.split(separator: ",").map(String.init))
        let open = on.contains(c.rawValue)
        let all = phone ? [c.rawValue] : cells.map(\.rawValue)
        if open { on.subtract(all) } else { on.formUnion(all) }
        withAnimation(Motion.morph) { wide = NookCell.allCases.map(\.rawValue).filter { on.contains($0) }.joined(separator: ",") }
    }

    @ViewBuilder private func square(_ c: NookCell) -> some View {
        let open = isOpen(c)
        if c == .doc {
            // العدُّ على ساعاته يمشي وحدَه
            TimelineView(.everyMinute) { t in NookSquare(cell: c, facts: facts, open: open, now: t.date, toggle: { toggle(c) }, edit: { edit(c) }) }
        } else {
            NookSquare(cell: c, facts: facts, open: open, now: .now, toggle: { toggle(c) }, edit: { edit(c) })
        }
    }
}

/// صفٌّ بأنصبة: كلٌّ بعرض نصيبه وبقامة أطولها. وإن ضاق (الآيباد واقفًا) فسطران
struct NookRow: Layout {
    let shares: [CGFloat]
    let spacing: CGFloat

    private func rows(_ w: CGFloat, _ n: Int) -> [Range<Int>] {
        guard w < 860, n > 3 else { return [0..<n] }
        return [0..<3, 3..<n]
    }
    private func widths(_ r: Range<Int>, _ w: CGFloat) -> [CGFloat] {
        let sum = r.reduce(CGFloat(0)) { $0 + (shares.indices.contains($1) ? shares[$1] : 1) }
        let room = max(0, w - spacing * CGFloat(r.count - 1))
        return r.map { room * (shares.indices.contains($0) ? shares[$0] : 1) / max(1, sum) }
    }
    private func tall(_ r: Range<Int>, _ ws: [CGFloat], _ xs: Subviews) -> CGFloat {
        var h: CGFloat = 0
        for (k, i) in r.enumerated() { h = max(h, xs[i].sizeThatFits(ProposedViewSize(width: ws[k], height: nil)).height) }
        return h
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let w = proposal.width ?? 900
        var h: CGFloat = 0
        for (n, r) in rows(w, subviews.count).enumerated() { h += tall(r, widths(r, w), subviews) + (n > 0 ? spacing : 0) }
        return CGSize(width: w, height: h)
    }
    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = b.minY
        for r in rows(b.width, subviews.count) {
            let ws = widths(r, b.width), h = tall(r, ws, subviews)
            var x = b.minX
            for (k, i) in r.enumerated() {
                subviews[i].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(width: ws[k], height: h))
                x += ws[k] + spacing
            }
            y += h + spacing
        }
    }
}

struct NookSquare: View {
    @Environment(\.theme) private var theme
    @Environment(\.horizontalSizeClass) private var hSize
    let cell: NookCell
    let facts: NookFacts
    let open: Bool
    let now: Date
    let toggle: () -> Void
    let edit: () -> Void
    /// المجلدُ المفتوح في «المصادر»
    @State private var folder: String?

    private var phone: Bool { hSize == .compact }

    var body: some View {
        let filled = facts.has(cell)
        VStack(alignment: .leading, spacing: 0) {
            if open { head(filled) } else { face(filled) }
            if open { inside(filled).padding(.horizontal, phone ? 13 : 10).padding(.bottom, phone ? 14 : 12).transition(.opacity) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background { plate(filled) }
        .contentShape(RoundedRectangle(cornerRadius: 17, style: .continuous))
    }

    // MARK: الأرض

    private func plate(_ filled: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: 17, style: .continuous)
        return shape.fill(theme.isDark ? theme.surface : .white)
            .overlay { if !open, filled { NookScale(cell: cell, facts: facts, now: now).clipShape(shape) } }
            .overlay { shape.strokeBorder(theme.isDark ? theme.border.opacity(0.85) : theme.tint.opacity(0.16), lineWidth: 1) }
            .overlay(alignment: .leading) { if !open, filled { NookPin(cell: cell, facts: facts, now: now) } }
            .shadow(color: .black.opacity(theme.isDark ? 0.3 : 0.06), radius: 7, y: 3)
    }

    // MARK: الضيّق

    private func face(_ filled: Bool) -> some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: phone ? 5 : 4) {
                HStack(spacing: 5) {
                    SiteIcon(name: cell.rawValue, filled: true, size: 12)
                    Text(cell.title).font(.display(size: 12, weight: .bold)).lineLimit(1)
                }
                .foregroundStyle(filled && cell != .src ? theme.inkSoft.opacity(0.85) : theme.isDark ? theme.tintText.opacity(0.72) : theme.tintText)
                if cell == .src { NookShelfSum(code: facts.course.key(lab: facts.lab), community: facts.community) }
                else if filled { NookWord(cell: cell, facts: facts, now: now) }
                else if facts.waiting { NookWaiting() }
                else { invite }
            }
            Spacer(minLength: 0)
            if cell == .src { plus }
            chevron
        }
        .padding(.leading, 14).padding(.trailing, 6)
        .frame(height: phone ? 60 : 56)
        .contentShape(Rectangle())
        .onTapGesture(perform: toggle)
        .accessibilityElement(children: .contain)
    }

    /// المسلخُ في الداكن: حروفٌ بلون الأرض على تيلٍ خافت
    private var dim: Bool { theme.isDark && facts.community == .maslakh }
    private var invite: some View {
        Button(action: edit) {
            HStack(spacing: 5) {
                Image(systemName: "plus").font(.system(size: 9, weight: .black))
                Text(cell.invite).font(.display(size: phone ? 12.5 : 11.5, weight: .bold)).lineLimit(1).minimumScaleFactor(0.8)
            }
            .foregroundStyle(dim ? theme.surface : .white.opacity(0.94))
            .padding(.horizontal, phone ? 11 : 9).frame(height: 24)
            .background(Capsule().fill(dim ? Color(hex: 0x34676f) : theme.isDark ? theme.tint.mix(with: .white, by: 0.1) : theme.tint))
            .contentShape(Capsule().inset(by: -8))
        }
        .buttonStyle(PressScale())
    }

    private var plus: some View {
        NookShelfAdd(code: facts.course.key(lab: facts.lab), community: facts.community, folder: folder, show: { if !open { toggle() } })
    }

    private var chevron: some View {
        Button(action: toggle) {
            Image(systemName: open ? "chevron.up" : "chevron.down").font(.system(size: 12, weight: .bold)).foregroundStyle(theme.inkSoft.opacity(0.75))
                .frame(width: phone ? 36 : 28, height: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(open ? L("ضيّق", "Collapse") : L("وسّع", "Expand"))
    }

    // MARK: الواسع

    private func head(_ filled: Bool) -> some View {
        HStack(spacing: phone ? 7 : 5) {
            SiteIcon(name: cell.rawValue, filled: true, size: 14)
            Text(cell.title).font(.display(size: 14, weight: .bold)).lineLimit(1).minimumScaleFactor(0.7).layoutPriority(1)
            // إن ضاق عنها السطرُ لم تُقل ناقصة
            if filled, cell != .src { ViewThatFits(in: .horizontal) { say; Color.clear.frame(width: 0, height: 1) } }
            Spacer(minLength: 0)
            if cell == .src { plus }
            else if filled {
                Button(action: edit) { GlyphIcon("nav-gear", size: 16).foregroundStyle(theme.inkSoft.opacity(0.85)).frame(width: phone ? 36 : 28, height: 44).contentShape(Rectangle()) }
                    .buttonStyle(PressScale()).accessibilityLabel(L("تعديل البنود", "Edit fields"))
            }
            chevron
        }
        .foregroundStyle(theme.tintText)
        .padding(.leading, phone ? 14 : 12).padding(.trailing, 6).frame(height: 50)
        .contentShape(Rectangle())
        .onTapGesture(perform: toggle)
    }

    /// جملةُ الحال بجنب العنوان: قولُ الضيّق نفسُه
    @ViewBuilder private var say: some View {
        let t: String = {
            switch cell {
            case .info: let n = facts.info.topics; return n > 0 ? "\(n) " + L("موضوع", "topics") : ""
            case .doc:
                let o = NookOffice(facts.doctor?.entry.hours ?? [], now: now)
                return o.mood == .none ? "" : "\(o.count) \(o.unit) \(o.rest)"
            case .abs: return facts.absent.place
            default: return ""
            }
        }()
        if !t.isEmpty { Text(t).font(.postText(size: 11, weight: .semibold)).foregroundStyle(theme.inkSoft).lineLimit(1).fixedSize() }
    }

    @ViewBuilder private func inside(_ filled: Bool) -> some View {
        if cell == .src { NookShelfTable(code: facts.course.key(lab: facts.lab), community: facts.community, folder: $folder) }
        else if filled {
            switch cell {
            case .info: NookInfoWide(data: facts.info, course: facts.course)
            case .doc: if let d = facts.doctor { NookDoctorWide(doctor: d, now: now) }
            case .abs: NookAbsenceWide(facts: facts)
            case .grade: NookGradeWide(facts: facts)
            case .src: EmptyView()
            }
        } else if facts.waiting { NookWaiting().padding(.vertical, 10) }
        else {
            invite.frame(maxWidth: .infinity).padding(.vertical, 18)
        }
    }
}

struct NookWaiting: View {
    @Environment(\.theme) private var theme
    var body: some View {
        HStack(spacing: 7) {
            ProgressView().controlSize(.mini)
            Text(L("جارٍ التحميل…", "Loading…")).font(.postText(size: 12, weight: .semibold)).foregroundStyle(theme.inkSoft)
        }
    }
}

// MARK: - خبرُ الضيّق

/// رقمٌ كبيرٌ ولفظُه: عددُ المواضيع، وكم بقي على الدكتور، وكسرُ غيابك، وحرفُك
private struct NookWord: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    let cell: NookCell
    let facts: NookFacts
    let now: Date

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            switch cell {
            case .info:
                let n = facts.info.topics
                NookBookMini(course: facts.course, img: facts.info.bookImg, url: model.catalog(facts.community).coverURL(facts.course.code), width: 17).alignmentGuide(.firstTextBaseline) { $0[.bottom] - 4 }
                if n > 0 { big("\(n)", theme.ink); small(L("موضوع", "topics")) } else { small(L("لا مواضيع", "No topics")) }
            case .doc:
                let o = NookOffice(facts.doctor?.entry.hours ?? [], now: now)
                if o.mood == .none { small(L("لم تسجل ساعاته", "No office hours")) }
                else {
                    big(o.count, tone(o.mood))
                    Text(o.unit).font(.display(size: 13, weight: .bold)).foregroundStyle(tone(o.mood))
                    small(o.rest)
                }
            case .abs:
                let a = facts.absent
                // «١ من ٣» كما تُقرأ: من اليمين في العربيّة ومن اليسار في الإنجليزيّة
                big(L("\(facts.policy.free)/\(a.used)", "\(a.used)/\(facts.policy.free)"), tone(a.mood)); small(a.place)
            case .grade:
                if let g = facts.grade { big(g.band.letter, Color(hex: g.band.color).mix(with: theme.isDark ? .white : .black, by: theme.isDark ? 0.12 : 0.18)); small(g.percent, digits: true) }
            case .src: EmptyView()
            }
        }
    }

    private func big(_ t: String, _ c: Color) -> some View {
        Text(verbatim: t).font(.display(size: 21, weight: .bold)).foregroundStyle(c).lineLimit(1).fixedSize().environment(\.layoutDirection, .leftToRight)
    }
    private func small(_ t: String, digits: Bool = false) -> some View {
        Text(t).font(.display(size: 11.5, weight: .bold)).foregroundStyle(theme.inkSoft).lineLimit(1).minimumScaleFactor(0.8)
            .environment(\.layoutDirection, digits ? .leftToRight : L10n.current == .ar ? .rightToLeft : .leftToRight)
    }
    private func tone(_ m: NookOffice.Mood) -> Color {
        switch m {
        case .on: return Color(hex: theme.isDark ? 0x74c48c : 0x2f8f57)
        case .soon: return Color(hex: theme.isDark ? 0xe1c172 : 0xa8842e)
        default: return theme.inkSoft.opacity(0.9)
        }
    }
    private func tone(_ m: NookAbsence.Mood) -> Color {
        switch m {
        case .safe: return Color(hex: theme.isDark ? 0x74c48c : 0x2f8f57)
        case .last, .spent: return Color(hex: theme.isDark ? 0xe1c172 : 0xa8842e)
        case .ded, .edge: return Color(hex: theme.isDark ? 0xe59a9a : 0xb8505a)
        case .dn: return theme.isDark ? Color(hex: 0xc3cdd0) : Color(hex: 0x3a444a)
        }
    }
}

/// غلافُ المادة صغيرًا: صورتُه إن كانت، وإلّا المرسوم
struct NookBookMini: View {
    let course: Course
    let img: String?
    let url: URL?
    let width: CGFloat
    var body: some View {
        BookCover(course: course, imageURL: img?.isEmpty == false ? APIClient.assetURL(img) : url, width: width, tilt: 0)
    }
}

// MARK: - الأرضُ هي المقياس

/// أسبوعُ الدكتور، ومناطقُ الغياب، وسُلَّمُ الحروف — تحت الرقم، خافتة
private struct NookScale: View {
    @Environment(\.theme) private var theme
    let cell: NookCell
    let facts: NookFacts
    let now: Date
    private struct Piece: Identifiable { let id: Int; let wide: Double; let color: Color }

    var body: some View {
        let xs = pieces
        GeometryReader { g in
            HStack(spacing: 0) { ForEach(xs) { p in Rectangle().fill(p.color).frame(width: max(0, g.size.width * p.wide)) } }
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }

    private var pieces: [Piece] {
        let ok = Color(hex: 0x74c48c), bad = Color(hex: 0xe59a9a), dead = Color(hex: theme.isDark ? 0x9fb0b2 : 0x5d6b82)
        switch cell {
        case .doc:
            let o = NookOffice(facts.doctor?.entry.hours ?? [], now: now)
            return o.segs.enumerated().map { i, s in Piece(id: i, wide: s.wide, color: s.on ? Color(hex: 0x5fbf7a).opacity(0.26) : bad.opacity(theme.isDark ? 0.12 : 0.2)) }
        case .abs:
            let v = facts.policy, n = v.dn > 0 ? v.dn : max(v.free, v.dedFrom, 1)
            guard n <= 24 else { return [] }
            var out: [Piece] = []
            for i in 1...n {
                let c: Color = v.dn > 0 && i >= v.dn ? dead : v.dedFrom > 0 && i >= v.dedFrom ? bad : i <= v.free ? ok : theme.ink.opacity(0.4)
                if let l = out.last, l.color == c.opacity(0.22) { out[out.count - 1] = Piece(id: l.id, wide: l.wide + 1 / Double(n), color: l.color) }
                else { out.append(Piece(id: i, wide: 1 / Double(n), color: c.opacity(0.22))) }
            }
            return out
        case .grade:
            let n = Double(NookGrade.bands.count)
            return NookGrade.bands.enumerated().map { i, b in Piece(id: i, wide: 1 / n, color: Color(hex: b.color).opacity(0.22)) }
        default: return []
        }
    }
}

/// أين أنت منه: خيطٌ يعبر المربّع من فوقه إلى تحته
private struct NookPin: View {
    @Environment(\.theme) private var theme
    let cell: NookCell
    let facts: NookFacts
    let now: Date
    var body: some View {
        if let at {
            GeometryReader { g in
                RoundedRectangle(cornerRadius: 1.5).fill(.white.opacity(theme.isDark ? 0.2 : 0.5))
                    .overlay(RoundedRectangle(cornerRadius: 1.5).stroke(theme.isDark ? Color.black.opacity(0.75) : Color(hex: 0x24303a), lineWidth: 0.8))
                    .frame(width: 2.8, height: g.size.height + 8)
                    .offset(x: max(8, min(g.size.width - 11, g.size.width * at)) - 1.4, y: -4)
                    .animation(Motion.settle, value: at)
            }
            .allowsHitTesting(false).accessibilityHidden(true)
        }
    }
    private var at: Double? {
        switch cell {
        case .doc: return NookOffice(facts.doctor?.entry.hours ?? [], now: now).at
        case .abs: return facts.absent.at
        case .grade: return facts.grade?.at
        default: return nil
        }
    }
}
