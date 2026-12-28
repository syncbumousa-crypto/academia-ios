import SwiftUI

// «أوراق» الملخّص كما في الموقع: رزمةٌ كريميّة تُقلب

/// ورقةٌ مربّعة لها لسانٌ من أعلاها يحمل رقمَها. ‎`tab`‎ موضعُ اللسان من العرض (وبعد القلب يصير في الجهة الأخرى)
struct PaperShape: Shape {
    var tab: CGFloat = 0.72
    var radius: CGFloat = 4
    /// قامةُ اللسان من العرض
    static let rise: CGFloat = 0.17
    /// مقياسُ اللسان: على الورقة من عرضها، وعلى بطاقة اللوحة ثابت
    var unit: CGFloat? = nil

    func path(in r: CGRect) -> Path {
        let k = unit ?? r.width / 200
        let d = r.minX + r.width * tab
        let y = r.minY
        func p(_ x: CGFloat, _ h: CGFloat) -> CGPoint { CGPoint(x: d + (x - 144) * k, y: y + h * k) }
        var q = Path()
        q.move(to: CGPoint(x: r.minX, y: r.minY + radius))
        q.addArc(tangent1End: CGPoint(x: r.minX, y: r.minY), tangent2End: CGPoint(x: r.maxX, y: r.minY), radius: radius)
        q.addLine(to: p(95, 0))
        q.addCurve(to: p(117, -16.5), control1: p(111.5, 0), control2: p(117, -3.3))
        q.addCurve(to: p(144, -34), control1: p(117, -26.13), control2: p(129.15, -34))
        q.addCurve(to: p(171, -16.5), control1: p(158.85, -34), control2: p(171, -26.13))
        q.addCurve(to: p(193, 0), control1: p(171, -3.3), control2: p(176.5, 0))
        q.addArc(tangent1End: CGPoint(x: r.maxX, y: r.minY), tangent2End: CGPoint(x: r.maxX, y: r.maxY), radius: radius)
        q.addArc(tangent1End: CGPoint(x: r.maxX, y: r.maxY), tangent2End: CGPoint(x: r.minX, y: r.maxY), radius: radius)
        q.addArc(tangent1End: CGPoint(x: r.minX, y: r.maxY), tangent2End: CGPoint(x: r.minX, y: r.minY), radius: radius)
        q.closeSubpath()
        return q
    }
}

// MARK: - الشبكة

/// مساحةُ الأوراق ثلاثةٌ في ثلاثة: الرزمةُ في الوسط، وما أُرسل إلى طرفٍ صار فيه رزمة. الصفُّ أو العمودُ الذي فيه ورقٌ نصيبٌ
/// متساوٍ من المساحة، والفارغُ ينطوي إلى صفر — فإذا حُملت ورقةٌ انفرجت التسعةُ كلُّها لتُفلت في أيّها
struct PaperGrid {
    static let mid = 4
    let rects: [CGRect]
    /// ما يُعرض منها
    let shown: Set<Int>

    init(_ box: CGRect, has: Set<Int>, focus: Set<Int> = [], open: Bool = false, rtl: Bool) {
        let narrow = focus.isEmpty || focus.count == 9 || open ? [] : focus
        func tracks(_ w: [CGFloat], _ len: CGFloat) -> [(CGFloat, CGFloat)] {
            let sum: CGFloat = max(0.001, w.reduce(0, +))
            var x: CGFloat = 0
            var out: [(CGFloat, CGFloat)] = []
            for k in w { let l: CGFloat = len * k / sum; out.append((x, l)); x += l }
            return out
        }
        func place(_ c: [(CGFloat, CGFloat)], _ r: [(CGFloat, CGFloat)], _ i: Int, _ j: Int) -> CGRect {
            let at: CGFloat = c[i].0, wide: CGFloat = c[i].1
            let x: CGFloat = rtl ? box.width - at - wide : at
            return CGRect(x: box.minX + x, y: box.minY + r[j].0, width: wide, height: r[j].1)
        }
        func nine(_ w: [CGFloat], _ h: [CGFloat]) -> [CGRect] {
            let c = tracks(w, box.width), r = tracks(h, box.height)
            return (0..<9).map { (i: Int) -> CGRect in place(c, r, i % 3, i / 3) }
        }
        if open {
            rects = nine([1, 1.25, 1], [1, 1.25, 1])
            shown = Set(0..<9)
            return
        }
        if !narrow.isEmpty, !Self.whole(narrow) {
            // ما تباعد يُصفّ جنبًا إلى جنب بترتيبه على الشاشة
            let o: [Int] = narrow.sorted { (a: Int, b: Int) -> Bool in a % 3 == b % 3 ? a < b : a % 3 < b % 3 }
            let nc: Int = o.count <= 3 ? o.count : (o.count + 1) / 2
            let nr: Int = (o.count + nc - 1) / nc
            let c = tracks([CGFloat](repeating: 1, count: nc), box.width), r = tracks([CGFloat](repeating: 1, count: nr), box.height)
            var out = [CGRect](repeating: CGRect(x: box.midX, y: box.midY, width: 0, height: 0), count: 9)
            for (k, i) in o.enumerated() { out[i] = place(c, r, k % nc, k / nc) }
            rects = out
            shown = narrow
            return
        }
        let on: Set<Int> = narrow.isEmpty ? has.union([Self.mid]) : narrow
        var cols: [CGFloat] = [0, 0, 0], lines: [CGFloat] = [0, 0, 0]
        for i in on { cols[i % 3] = 1; lines[i / 3] = 1 }
        rects = nine(cols, lines)
        shown = on
    }

    /// مستطيلٌ متّصل؟ فيبقى كلٌّ في مكانه
    private static func whole(_ s: Set<Int>) -> Bool {
        let c = Set(s.map { $0 % 3 }).sorted(), r = Set(s.map { $0 / 3 }).sorted()
        func run(_ a: [Int]) -> Bool { a.last! - a.first! == a.count - 1 }
        return run(c) && run(r) && c.count * r.count == s.count
    }

    /// ضلعُ الورقة في مربّعها — وفوقها لسانُها
    static func paper(_ r: CGRect) -> CGFloat {
        let wide: CGFloat = (r.width - 8) * 0.8
        let room: CGFloat = (r.height - 8) * 0.84 - 30
        let tall: CGFloat = room / (1 + PaperShape.rise)
        return max(30, min(440, min(wide, tall)))
    }
    /// وسطُ الورقة: يتوسّط المربّعَ مجموعُها ولسانها
    static func centre(_ r: CGRect) -> CGPoint {
        let lift: CGFloat = paper(r) * PaperShape.rise / 2
        return CGPoint(x: r.midX, y: r.midY + lift)
    }
    func cell(at p: CGPoint) -> Int? { rects.indices.first { shown.contains($0) && rects[$0].contains(p) } }
}

extension MaydanState {
    /// أوراقُ مربّعٍ بترتيبها: العليا أوّلًا
    func pile(_ cell: Int, _ items: [Concept]) -> [Concept] {
        let at = piles[boardKey] ?? [:]
        let mine = items.filter { (at[$0.id] ?? PaperGrid.mid) == cell }
        guard let o = pileOrder["\(boardKey)#\(cell)"], !o.isEmpty else { return mine }
        var rank: [String: Int] = [:]
        for (i, id) in o.enumerated() where rank[id] == nil { rank[id] = i }
        // وما لا رتبةَ له بعدها بترتيبه
        let keyed: [(Int, Concept)] = mine.enumerated().map { i, c in (rank[c.id] ?? 1_000_000 + i, c) }
        return keyed.sorted { $0.0 < $1.0 }.map(\.1)
    }
    /// العليا إلى القاع، أو من القاع إلى الأعلى
    func turnPile(_ cell: Int, _ items: [Concept], back: Bool = false) {
        var ids = pile(cell, items).map(\.id)
        guard ids.count > 1 else { return }
        if back { ids.insert(ids.removeLast(), at: 0) } else { ids.append(ids.removeFirst()) }
        pileOrder["\(boardKey)#\(cell)"] = ids
    }
    /// تُرسل الورقةُ إلى مربّعٍ فتصير أعلى رزمته — ويبقى ذلك لهذا القارئ في هذا المجلد
    func send(_ id: String, to cell: Int, _ items: [Concept]) {
        var all = piles[boardKey] ?? [:]
        all[id] = cell == PaperGrid.mid ? nil : cell
        piles[boardKey] = all.isEmpty ? nil : all
        LocalPrefs.set("maydan.piles." + entry.post.id, piles.isEmpty ? nil : piles)
        raise(id, items)
    }
    func raise(_ id: String, _ items: [Concept]) {
        let cell = piles[boardKey]?[id] ?? PaperGrid.mid
        let ids = pile(cell, items).map(\.id)
        guard ids.contains(id) else { return }
        pileOrder["\(boardKey)#\(cell)"] = [id] + ids.filter { $0 != id }
    }
}

// MARK: - العرض

/// أين الورقةُ المحمولة وكيف تميل: وحدَه يتغيّر مع كلّ حركة، فلا يُعاد رسمُ الرزم تحتها
@MainActor @Observable
private final class PaperHand {
    var at: CGPoint = .zero
    var tilt = 0.0
    var small = false
}

/// «أوراق»: الورقةُ تُقلب بلمسها أو بسحبها أفقيًّا، وتُحمل إلى مربّعٍ من التسعة فتصير فيه رزمة، ورميُها إلى أعلى يردّها إلى القاع
struct ConceptPapers: View {
    @Environment(\.theme) private var theme
    @Environment(\.horizontalSizeClass) private var hSize
    let items: [Concept]
    let state: MaydanState
    let community: Community
    let size: CGSize
    let foot: CGFloat
    var onOpen: (Concept) -> Void
    /// في التحرير: قلمٌ في زاوية الورقة
    var onEdit: ((Concept) -> Void)? = nil

    /// الورقةُ في اليد
    private struct Held: Equatable { let id: String; let from: Int; let back: Bool; let grab: CGSize; var over: Int? }
    @State private var held: Held?
    @State private var hand = PaperHand()
    @State private var landing: PaperPile.Landing?
    @State private var ask = PaperPile.Ask()

    private var rtl: Bool { L10n.current == .ar }
    private var box: CGRect { CGRect(x: 6, y: 6, width: size.width - 12, height: max(120, size.height - 6 - max(12, foot))) }
    private var has: Set<Int> {
        guard let at = state.piles[state.boardKey] else { return [] }
        return Set(items.compactMap { at[$0.id] })
    }
    private var rest: PaperGrid { PaperGrid(box, has: has, focus: state.pileFocus[state.boardKey] ?? [], rtl: rtl) }
    private var wide: PaperGrid { PaperGrid(box, has: [], open: true, rtl: rtl) }

    var body: some View {
        let rest = rest, wide = wide
        let now = held == nil ? rest : wide
        ZStack(alignment: .topLeading) {
            ForEach(0..<9, id: \.self) { c in square(c, now, rest, wide) }
            if let h = held, let it = items.first(where: { $0.id == h.id }) {
                Carried(item: it, community: community, side: PaperGrid.paper(rest.rects[h.from]), small: PaperGrid.paper(wide.rects[h.from]), back: h.back, grab: h.grab, hand: hand).zIndex(5)
            }
            if held == nil, now.shown == [PaperGrid.mid] { counter }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .coordinateSpace(.named("papers"))
        .environment(\.layoutDirection, .leftToRight)
        .onChange(of: state.pointed, initial: true) { _, p in
            guard let p, items.contains(where: { $0.id == p }) else { return }
            withAnimation(Motion.settle) { state.raise(p, items) }
            Task { try? await Task.sleep(for: .seconds(1.2)); if state.pointed == p { state.pointed = nil } }
        }
        .onDisappear { PageHold.shared.on = false }
    }

    private func square(_ c: Int, _ now: PaperGrid, _ rest: PaperGrid, _ wide: PaperGrid) -> some View {
        let r = now.rects[c], xs = state.pile(c, items)
        let seen = now.shown.contains(c) && r.width > 24
        // الورقةُ بمقاسها وهي ساكنة، وتصغر رسمًا حين تنفرج الشبكة: فلا يُعاد رصُّ كلامها مع كلّ إطار
        let own = Self.own(c, rest, wide)
        let k = seen ? PaperGrid.paper(r) / own : 0.2
        return ZStack {
            if let h = held {
                let on = h.over == c
                RoundedRectangle(cornerRadius: 14, style: .continuous).fill(theme.pack.gold.opacity(on ? 0.1 : 0))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(theme.pack.gold.opacity(on ? 1 : 0.45), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4])))
                    .padding(2)
                    .transition(.opacity)
            }
            if !xs.isEmpty {
                PaperPile(cards: xs, side: own, community: community, state: state, lifted: held?.id == xs[0].id, eager: (hSize != .compact || state.maximized) && !PaperFace.long(xs[0]), landing: landing, ask: c == PaperGrid.mid ? ask : nil, onEdit: onEdit,
                          touch: { state.focus = .summary }, next: { state.turnPile(c, items, back: $0) }, hold: { id, back, grab, at in lift(id, c, back, grab, at) }, move: move, release: release)
                    .scaleEffect(k)
                    .offset(y: seen ? PaperGrid.paper(r) * PaperShape.rise / 2 : 0)
                    .transition(.identity)
            }
        }
        .frame(width: r.width, height: r.height)
        .offset(x: r.minX, y: r.minY)
        .opacity(seen ? 1 : 0)
        .allowsHitTesting(seen)
        .zIndex(c == held?.from ? 1 : 0)
    }

    private static func own(_ c: Int, _ rest: PaperGrid, _ wide: PaperGrid) -> CGFloat {
        PaperGrid.paper(rest.shown.contains(c) && rest.rects[c].width > 24 ? rest.rects[c] : wide.rects[c])
    }

    /// وهي رزمةٌ واحدة: أين وقف منها
    private var counter: some View {
        let xs = state.pile(PaperGrid.mid, items)
        let ids = Set(xs.map(\.id))
        let i = xs.first.flatMap { t in items.filter { ids.contains($0.id) }.firstIndex { $0.id == t.id } } ?? 0
        return HStack(spacing: 14) {
            // التاليةُ في جهة القراءة: يسارًا بالعربيّة
            arrow(back: !rtl, off: xs.count < 2) { ask = PaperPile.Ask(n: ask.n + 1, back: !rtl) }
            Text(verbatim: "\(i + 1) / \(xs.count)").font(.postText(size: 12.5, weight: .semibold)).monospacedDigit().foregroundStyle(theme.pack.count).frame(minWidth: 54)
            arrow(back: rtl, off: xs.count < 2) { ask = PaperPile.Ask(n: ask.n + 1, back: rtl) }
        }
        .opacity(xs.isEmpty ? 0 : 1)
        .frame(width: size.width, height: 34)
        .offset(y: size.height - 36)
        .transition(.opacity)
    }

    private func arrow(back: Bool, off: Bool, _ act: @escaping () -> Void) -> some View {
        Button { state.focus = .summary; act() } label: {
            Image(systemName: (back == rtl) ? "chevron.right" : "chevron.left").font(.system(size: 13, weight: .bold))
                .foregroundStyle(theme.pack.count.opacity(off ? 0.25 : 1))
                .frame(width: 40, height: 34).contentShape(Rectangle())
        }
        .buttonStyle(PressScale()).disabled(off)
        .accessibilityLabel(back ? L("السابقة", "Previous") : L("التالية", "Next"))
    }

    // MARK: الحمل

    private func lift(_ id: String, _ from: Int, _ back: Bool, _ grab: CGSize, _ at: CGPoint) {
        guard held == nil else { return }
        state.focus = .summary
        PageHold.shared.on = true
        landing = nil
        hand.at = at; hand.tilt = 0; hand.small = false
        withAnimation(.smooth(duration: 0.42)) { held = Held(id: id, from: from, back: back, grab: grab, over: from) }
        DispatchQueue.main.async { withAnimation(.smooth(duration: 0.42)) { hand.small = true } }
    }

    private func move(_ at: CGPoint, _ v: CGSize) {
        guard held != nil else { return }
        hand.at = at
        let over = wide.cell(at: at)
        if held?.over != over { withAnimation(.easeOut(duration: 0.15)) { held?.over = over } }
        // تميل بسرعة اليد
        withAnimation(.interactiveSpring(response: 0.22, dampingFraction: 0.7)) { hand.tilt = Double(max(-1600, min(1600, v.width))) * 0.01 }
    }

    private func release(_ v: CGSize) {
        PageHold.shared.on = false
        guard let h = held else { return }
        let rest = rest, wide = wide
        let to = h.over ?? h.from
        let big = PaperGrid.paper(wide.rects[h.from]), k = hand.small ? big / Self.own(h.from, rest, wide) : 1
        let there = wide.rects[to], home = PaperGrid.centre(there), s = PaperGrid.paper(there)
        landing = PaperPile.Landing(id: h.id, by: CGSize(width: hand.at.x - h.grab.width * k - home.x, height: hand.at.y - h.grab.height * k - home.y),
                                    scale: big / s * 1.03, tilt: hand.tilt, room: s, toss: to == h.from && v.height < -900, stamp: UUID())
        if to != h.from { state.send(h.id, to: to, items) }
        withAnimation(.smooth(duration: 0.42)) { held = nil }
    }

    /// المحمولةُ فوق المربّعات كلِّها، تحت الإصبع من حيث أُمسكت
    private struct Carried: View {
        @Environment(\.theme) private var theme
        let item: Concept
        let community: Community
        let side: CGFloat
        let small: CGFloat
        let back: Bool
        let grab: CGSize
        let hand: PaperHand
        var body: some View {
            let k = hand.small ? small / side : 1
            PaperFace(item: item, side: side, front: !back, community: community)
                .shadow(color: .black.opacity(theme.isDark ? 0.5 : 0.24), radius: 16, y: 14)
                .rotationEffect(.degrees(hand.tilt))
                .scaleEffect(k * 1.03)
                .offset(x: -grab.width * k, y: -grab.height * k)
                .position(hand.at)
                .allowsHitTesting(false)
        }
    }
}

/// ما دام في اليد شيءٌ يُحمل لا تُمرَّر الصفحةُ تحته
@MainActor @Observable
final class PageHold {
    static let shared = PageHold()
    var on = false
}
private struct HoldsStill: ViewModifier { func body(content: Content) -> some View { content.scrollDisabled(PageHold.shared.on) } }
extension View { func holdsStill() -> some View { modifier(HoldsStill()) } }

// MARK: - رزمةُ مربّع

struct PaperPile: View {
    @Environment(\.theme) private var theme
    /// من حيث أُفلتت الورقة: من هناك تبدأ وتهبط على رزمتها — أو تُرمى إلى قاعها
    struct Landing: Equatable { let id: String; let by: CGSize; let scale: CGFloat; let tilt: Double; let room: CGFloat; let toss: Bool; let stamp: UUID }
    struct Ask: Equatable { var n = 0; var back = false }

    let cards: [Concept]
    let side: CGFloat
    let community: Community
    let state: MaydanState
    let lifted: Bool
    /// تُحمل بأوّل سحبٍ رأسيّ، أو بعد ضغطةٍ قصيرة حيث تُمرَّر الصفحةُ تحتها
    let eager: Bool
    let landing: Landing?
    /// السهمان: التالية أو السابقة
    let ask: Ask?
    var onEdit: ((Concept) -> Void)?
    let touch: () -> Void
    let next: (Bool) -> Void
    let hold: (String, Bool, CGSize, CGPoint) -> Void
    let move: (CGPoint, CGSize) -> Void
    let release: (CGSize) -> Void

    @State private var turn = 0.0
    @State private var base: Double?
    @State private var holding = false
    @State private var shift: CGSize = .zero
    @State private var tilt = 0.0
    @State private var swell: CGFloat = 1
    @State private var landed: UUID?
    @State private var frame: CGRect = .zero
    // الرمية: خلف الرزمة، والتي تليها تصعد إلى مكانها
    @State private var behind = false
    @State private var risen = false
    @State private var busy = false

    private var back: Bool { Int((turn / 180).rounded()) % 2 != 0 }

    var body: some View {
        let top = cards[0]
        let fresh = landing.flatMap { $0.id == top.id && landed != $0.stamp ? $0 : nil }
        let slot = risen ? (0.0, 0, 0) : (PaperEdges.lean(1), PaperEdges.drift(1), PaperEdges.step(cards.count, side))
        ZStack {
            PaperEdges(count: cards.count, side: side).allowsHitTesting(false)
            if cards.count > 1 {
                PaperFace(item: cards[1], side: side, front: true, community: community)
                    .rotationEffect(.degrees(slot.0)).offset(x: slot.1, y: slot.2)
                    .allowsHitTesting(false)
                    .id(cards[1].id).transition(.identity)
            }
            FlipPaper(turn: turn, side: side,
                      front: PaperFace(item: top, side: side, front: true, community: community, state: state, onEdit: onEdit),
                      back: PaperFace(item: top, side: side, front: false, community: community, onEdit: onEdit))
                .shadow(color: .black.opacity(theme.isDark ? 0.36 : 0.15), radius: base == nil ? 10 : 18, y: base == nil ? 7 : 14)
                .scaleEffect(fresh?.scale ?? swell)
                .rotationEffect(.degrees(fresh?.tilt ?? tilt))
                .offset(fresh.map(by) ?? shift)
                .opacity(lifted ? 0 : 1)
                .contentShape(PaperShape(tab: PaperFace.tab))
                .onTapGesture { p in touch(); flip(p.x > side / 2 ? 1 : -1) }
                .modifier(PaperHands(eager: eager, drag: drag, dragEnd: dragEnd, press: press, lost: lost))
                .id(top.id).transition(.identity)
                .zIndex(behind ? -1 : 1)
        }
        .frame(width: side, height: side)
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .named("papers")) } action: { frame = $0 }
        .onAppear(perform: settle)
        .onChange(of: top.id) { _, _ in turn = 0; base = nil; settle() }
        .onChange(of: landing) { _, _ in settle() }
        .onChange(of: ask) { _, a in if let a, a.n > 0 { a.back ? fetch() : toss() } }
        .accessibilityElement(children: .combine)
        .accessibilityHint(L("المسها لتقلبها", "Tap to flip"))
        .accessibilityAction { flip(1) }
        .accessibilityAction(named: L("التالية", "Next")) { toss() }
    }

    private func by(_ l: Landing) -> CGSize { CGSize(width: l.by.width * side / l.room, height: l.by.height * side / l.room) }

    private func still(_ f: () -> Void) {
        var t = Transaction(); t.disablesAnimations = true
        withTransaction(t, f)
    }
    private func after(_ s: Double, _ f: @escaping () -> Void) { DispatchQueue.main.asyncAfter(deadline: .now() + s, execute: f) }

    /// هبطت هنا للتوّ: من حيث أُفلتت إلى مكانها
    private func settle() {
        guard let l = landing, l.id == cards[0].id, landed != l.stamp else { return }
        still { shift = by(l); tilt = l.tilt; swell = l.scale; landed = l.stamp; turn = 0 }
        DispatchQueue.main.async {
            if l.toss { withAnimation(.smooth(duration: 0.3)) { swell = 1 }; toss(); return }
            withAnimation(.spring(response: 0.42, dampingFraction: 0.7)) { shift = .zero; swell = 1 }
            withAnimation(.spring(response: 0.43, dampingFraction: 0.42)) { tilt = 0 }
        }
    }

    // MARK: الدور

    private var slotBelow: (CGSize, Double) {
        let n = cards.count - 1
        return (CGSize(width: PaperEdges.drift(n), height: CGFloat(n) * PaperEdges.step(cards.count, side)), PaperEdges.lean(n))
    }

    /// تصعد فوق الرزمة ثمّ تنزل خلفها إلى قاعها
    private func toss() {
        guard !busy else { return }
        guard cards.count > 1 else { withAnimation(.spring(response: 0.42, dampingFraction: 0.7)) { shift = .zero; tilt = 0; swell = 1 }; return }
        busy = true
        let low = slotBelow
        withAnimation(.spring(response: 0.4, dampingFraction: 0.86)) { shift = CGSize(width: 0, height: -side * 1.1); tilt = tilt < 0 ? -5 : 5 }
        after(0.25) {
            behind = true
            withAnimation(.spring(response: 0.46, dampingFraction: 0.8)) { shift = low.0; tilt = low.1; risen = true }
            after(0.4) { still { next(false); shift = .zero; tilt = 0; behind = false; risen = false; turn = 0 }; busy = false }
        }
    }

    /// والسابقةُ تعود من القاع إلى أعلاها
    private func fetch() {
        guard !busy, cards.count > 1 else { return }
        busy = true
        let low = slotBelow
        still { next(true); behind = true; shift = low.0; tilt = low.1; turn = 0; risen = true }
        DispatchQueue.main.async {
            withAnimation(.spring(response: 0.4, dampingFraction: 0.86)) { shift = CGSize(width: 0, height: -side * 1.1); tilt = 4 }
            after(0.27) {
                behind = false
                withAnimation(.spring(response: 0.44, dampingFraction: 0.76)) { shift = .zero; tilt = 0; risen = false }
                after(0.36) { busy = false }
            }
        }
    }

    private func flip(_ d: Double) {
        guard !busy else { return }
        let at = (turn / 180).rounded() * 180
        withAnimation(.spring(response: 0.72, dampingFraction: 0.68)) { turn = at + 180 * d }
    }

    // MARK: اليد — أفقيٌّ يقلبها مع الإصبع، ورأسيٌّ أو مائلٌ يحملها

    private func drag(_ v: DragGesture.Value) {
        if holding { move(v.location, v.velocity); return }
        guard !busy else { return }
        if base == nil {
            let t = v.translation
            if abs(t.width) > abs(t.height) * 1.4 { touch(); base = turn }
            else if eager { take(v.startLocation, v.location); return }
            else { return }
        }
        if let b = base { turn = b + Double(v.translation.width) * 180 / Double(side * 0.85) }
    }

    private func dragEnd(_ v: DragGesture.Value) {
        if holding { holding = false; release(v.velocity); return }
        guard let b = base else { return }
        base = nil
        let at: Double = (b / 180).rounded() * 180
        let push: Double = Double(v.velocity.width) * 180 / Double(side * 0.85)
        let far: Double = turn + push * 0.12, half: Double = far / 180
        let want: Double = half.rounded() * 180
        withAnimation(.spring(response: 0.72, dampingFraction: 0.68)) { turn = min(at + 180, max(at - 180, want)) }
    }

    private func press(_ v: DragGesture.Value?, _ ended: Bool) {
        guard let v else { return }
        if ended { if holding { holding = false; release(v.velocity) }; return }
        if holding { move(v.location, v.velocity) }
        else if base == nil, !busy, hypot(v.translation.width, v.translation.height) > 6 { take(v.startLocation, v.location) }
    }

    /// قُطعت الحركةُ من النظام: تعود إلى مكانها
    private func lost() {
        if holding { holding = false; release(.zero) }
        if let b = base { base = nil; withAnimation(.spring(response: 0.5, dampingFraction: 0.8)) { turn = (b / 180).rounded() * 180 } }
    }

    private func take(_ start: CGPoint, _ at: CGPoint) {
        holding = true
        hold(cards[0].id, back, CGSize(width: start.x - frame.midX, height: start.y - frame.midY), at)
    }
}

/// يدا القارئ على الورقة: سحبٌ واحدٌ حيث لا تُمرَّر الصفحة، وإلّا فالأفقيُّ مع تمريرها والحملُ بعد ضغطة
private struct PaperHands: ViewModifier {
    let eager: Bool
    let drag: (DragGesture.Value) -> Void
    let dragEnd: (DragGesture.Value) -> Void
    let press: (DragGesture.Value?, Bool) -> Void
    let lost: () -> Void
    @State private var down = false
    @GestureState private var live = false

    func body(content: Content) -> some View {
        Group {
            if eager {
                content.highPriorityGesture(DragGesture(minimumDistance: 7, coordinateSpace: .named("papers")).updating($live) { _, l, _ in l = true }.onChanged(drag).onEnded(dragEnd))
            } else {
                content
                    .simultaneousGesture(DragGesture(minimumDistance: 12, coordinateSpace: .named("papers")).updating($live) { _, l, _ in l = true }.onChanged(drag).onEnded(dragEnd))
                    .simultaneousGesture(LongPressGesture(minimumDuration: 0.2, maximumDistance: 8)
                        .sequenced(before: DragGesture(minimumDistance: 0, coordinateSpace: .named("papers")))
                        .onChanged { v in if case .second(true, let d) = v { if !down { down = true; PageHold.shared.on = true }; press(d, false) } }
                        .onEnded { v in down = false; PageHold.shared.on = false; if case .second(_, let d) = v { press(d, true) } })
                    .sensoryFeedback(.impact(weight: .medium), trigger: down) { _, on in on }
            }
        }
        .onChange(of: live) { was, on in if was && !on { DispatchQueue.main.async { down = false; PageHold.shared.on = false; lost() } } }
    }
}

/// حوافُّ ما تحت العليا: كلُّ ورقةٍ بميلها وإزاحتها، والكثيرةُ عيّنةٌ تحفظ سُمكها
private struct PaperEdges: View {
    @Environment(\.theme) private var theme
    let count: Int
    let side: CGFloat
    private static func seed(_ i: Int) -> Double { let x = sin(Double(i) * 12.9898 + 4.1) * 43758.5453; return x - x.rounded(.down) }
    static func lean(_ i: Int) -> Double { (seed(i) - 0.5) * 3.4 }
    static func drift(_ i: Int) -> CGFloat { CGFloat((seed(i + 50) - 0.5) * 5) }
    static func step(_ n: Int, _ side: CGFloat) -> CGFloat { min(4, 36 / CGFloat(max(1, n - 1))) * min(1, side / 300) }

    var body: some View {
        // حول الورقة متّسعٌ لميل ما تحتها وإزاحته. والمقاسات بأنواعها الصريحة: كانت أبطأَ سطرٍ على المترجم في التطبيق كلّه
        let lift: CGFloat = side * PaperShape.rise
        let wide: CGFloat = side + 52
        let tall: CGFloat = side + lift + lift + 88
        let shade: Color = Color.black.opacity(theme.isDark ? 0.42 : 0.18)
        Canvas { ctx, size in edges(ctx, size) }
            .frame(width: wide, height: tall)
            .shadow(color: shade, radius: 14, y: 10)
    }

    private func edges(_ ctx: GraphicsContext, _ size: CGSize) {
        let n = count
        guard n > 1 else { return }
        let paper: Color = PaperFace.paper(theme.isDark), edge: Color = PaperFace.edge(theme.isDark)
        let dy: CGFloat = Self.step(n, side), half: CGFloat = side / 2
        let sheet: Path = PaperShape(tab: PaperFace.tab).path(in: CGRect(x: -half, y: -half, width: side, height: side))
        let tenth: Double = Double(n - 1) / 10
        let every: Int = max(1, Int(tenth.rounded(.up)))
        for i in stride(from: n - 1, through: 1, by: -1) where i <= 10 || i == n - 1 || i % every == 0 {
            let x: CGFloat = size.width / 2 + Self.drift(i)
            let y: CGFloat = size.height / 2 + CGFloat(i) * dy
            let dim: Double = min(0.3, Double(i) * 0.014)
            var c = ctx
            c.translateBy(x: x, y: y)
            c.rotate(by: .degrees(Self.lean(i)))
            c.fill(sheet, with: .color(paper))
            c.fill(sheet, with: .color(Color.black.opacity(dim)))
            c.stroke(sheet, with: .color(edge), lineWidth: 0.8)
        }
    }
}

/// الورقةُ وهي تُقلب: تظهر صفحتُها الأخرى حين تقوم على حدّها، وتعتم وهي قائمة
private struct FlipPaper<Front: View, Back: View>: View {
    var turn: Double
    let side: CGFloat
    let front: Front
    let back: Back
    var body: some View {
        let t: Double = turn * Double.pi / 180
        let face: Bool = cos(t) >= 0
        let up: Double = abs(sin(t))
        // العتمةُ تميل مع جهة القلب
        let flat: Double = face ? t : t - Double.pi
        let slant: Double = sin(t) < 0 ? -0.35 : 0.35
        let dim: Double = 0.55 * (1 - cos(flat + slant)) - 0.033
        let grow: CGFloat = CGFloat(1 + 0.03 * up), rise: CGFloat = CGFloat(-9 * up)
        ZStack {
            front.opacity(face ? 1 : 0).allowsHitTesting(face)
            back.scaleEffect(x: -1).opacity(face ? 0 : 1).allowsHitTesting(!face)
        }
        .overlay(PaperShape(tab: PaperFace.tab).fill(Color(hex: 0x121828).opacity(min(0.6, max(0, dim)))).allowsHitTesting(false))
        .rotation3DEffect(.degrees(turn), axis: (x: 0, y: 1, z: 0), perspective: side / 1300)
        .scaleEffect(grow)
        .offset(y: rise)
    }
}
extension FlipPaper: Animatable { var animatableData: Double { get { turn } set { turn = newValue } } }

/// وجهُ الورقة: المفهومُ ورقمُه في لسانها · وظهرُها المعنى ولسانُها في الجهة الأخرى
struct PaperFace: View {
    @Environment(\.theme) private var theme
    let item: Concept
    let side: CGFloat
    let front: Bool
    let community: Community
    var state: MaydanState? = nil
    var onEdit: ((Concept) -> Void)? = nil

    static var tab: CGFloat { L10n.current == .ar ? 0.72 : 0.28 }
    static func paper(_ dark: Bool) -> Color { dark ? Color(hex: 0xe9e5da) : Color(hex: 0xfbfaf5) }
    static func edge(_ dark: Bool) -> Color { dark ? Color(hex: 0xc9c3b4) : Color(hex: 0xe4dfd2) }
    private static let ink = Color(hex: 0x1c2947)

    var body: some View {
        let html = front || item.selfAnswering ? item.front : item.back
        let at = front ? Self.tab : 1 - Self.tab
        let text = RichHTML(html: html.isEmpty ? "—" : html, size: Self.fit(html, side, front), weight: front ? .bold : .medium, ink: Self.ink,
                            cloze: item.selfAnswering && front ? .hidden([]) : .shown, spacing: 8, center: true)
            .padding(.horizontal, side * 0.09).padding(.vertical, side * 0.07)
        PaperShape(tab: at).fill(Self.paper(theme.isDark))
            .overlay(PaperShape(tab: at).stroke(Self.edge(theme.isDark), lineWidth: 0.8))
            .frame(width: side, height: side)
            .overlay {
                // ما يسعه الوجهُ يتوسّطه، وما زاد يُمرَّر
                ViewThatFits(in: .vertical) {
                    text.frame(width: side)
                    ScrollView(.vertical, showsIndicators: false) { text.frame(width: side) }.scrollBounceBehavior(.basedOnSize)
                }
                .frame(width: side, height: side)
                .clipped()
                .environment(\.layoutDirection, L10n.current.direction)
            }
            .overlay(alignment: L10n.current == .ar ? .bottomTrailing : .bottomLeading) {
                if let onEdit, side > 130 {
                    Button { onEdit(item) } label: { GlyphIcon("e-pen", size: 18).foregroundStyle(Self.ink.opacity(0.42)).frame(width: 46, height: 46).contentShape(Rectangle()) }
                        .buttonStyle(PressScale()).padding(8)
                        .accessibilityLabel(L("تعديل البطاقة", "Edit card"))
                }
            }
            .overlay(alignment: .topLeading) {
                if front {
                    NumberDisc(item: item, community: community, size: side * 0.118, paper: true, state: state)
                        .offset(x: side * at - side * 0.059, y: -side * 0.078 - side * 0.059)
                }
            }
    }

    /// كلامٌ لا يسعه الوجه: سحبُه الرأسيُّ يمرّره، والحملُ بضغطة
    static func long(_ it: Concept) -> Bool {
        [it.front, it.back].contains { RichDoc.of($0).hasImage || (HTMLText.plain($0) ?? "").count > 290 }
    }

    /// كما في الموقع: الكلمةُ كبيرة، ويصغر الخطُّ بقدر طول الكلام
    private static func fit(_ html: String, _ s: CGFloat, _ front: Bool) -> CGFloat {
        if RichDoc.of(html).hasImage { return max(8, s * 0.044) }
        let n = Double((HTMLText.plain(html) ?? "").count)
        let k = max(front ? 5.4 : 4.6, min(front ? 16 : 9, (front ? 70 : 60) / max(1, (n * 3).squareRoot())))
        return max(6, s * CGFloat(k) / 100)
    }
}

/// التذييل: خريطةُ المربّعات التسعة — ما أُشِّر عليه يُعرض وحدَه، ولا شيء يعني الكلّ. ولمستان على مربّع: هو وحدَه
struct PaperMap: View {
    @Environment(\.theme) private var theme
    let state: MaydanState
    @State private var seen: Set<Int> = []
    @State private var adding = true

    private let w: CGFloat = 36, h: CGFloat = 10
    private var rtl: Bool { L10n.current == .ar }
    var body: some View {
        let on = state.pileFocus[state.boardKey] ?? []
        let all = on.isEmpty, dark = theme.isDark
        let gap: CGFloat = all ? 0 : 2
        VStack(spacing: gap) {
            ForEach(0..<3, id: \.self) { r in
                HStack(spacing: gap) {
                    ForEach(rtl ? [2, 1, 0] : [0, 1, 2], id: \.self) { c in tile(r * 3 + c, on, all) }
                }
            }
        }
        .padding(3)
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(dark ? Color(hex: 0x1e272a) : Color(hex: 0x142832).opacity(0.05)))
        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(all ? theme.pack.gold.opacity(0.45) : dark ? Color(hex: 0x3a464a) : Color(hex: 0x142832).opacity(0.16), lineWidth: 1))
        .padding(.vertical, 2)
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 0)
            .onChanged { v in
                guard let i = at(v.location), !seen.contains(i) else { return }
                if seen.isEmpty { adding = !on.contains(i) }
                seen.insert(i)
                set(adding ? on.union([i]) : on.subtracting([i]))
            }
            .onEnded { _ in seen = [] })
        .simultaneousGesture(SpatialTapGesture(count: 2).onEnded { v in if let i = at(v.location) { set([i]) } })
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityElement()
        .accessibilityLabel(L("المربّعات المعروضة", "Squares on view"))
        .accessibilityValue(all ? L("الكل", "All") : "\(on.count)")
        .accessibilityAction { set([]) }
    }

    private func tile(_ i: Int, _ on: Set<Int>, _ all: Bool) -> some View {
        let dark = theme.isDark, mine = on.contains(i)
        let x = rtl ? 2 - i % 3 : i % 3, y = i / 3
        func r(_ a: Int, _ b: Int) -> CGFloat { x == a && y == b ? 6 : all ? 0 : 3 }
        let shape = UnevenRoundedRectangle(topLeadingRadius: r(0, 0), bottomLeadingRadius: r(0, 2), bottomTrailingRadius: r(2, 2), topTrailingRadius: r(2, 0), style: .continuous)
        return shape
            .fill(all ? theme.pack.gold.opacity(0.2) : mine ? theme.pack.gold : dark ? Color(hex: 0x364145).opacity(0.6) : Color(hex: 0x142832).opacity(0.08))
            .overlay { if !all && !mine { shape.strokeBorder(dark ? Color(hex: 0x445156) : Color(hex: 0x142832).opacity(0.14), lineWidth: 1) } }
            .overlay { if mine { Image(systemName: "checkmark").font(.system(size: 7.5, weight: .heavy)).foregroundStyle(dark ? Color(hex: 0x2a2a1e) : Color(hex: 0x2c2614)) } }
            .frame(width: w, height: h)
    }

    /// الأولُ في جهة البداية: يمينًا بالعربيّة
    private func at(_ p: CGPoint) -> Int? {
        let x: CGFloat = (p.x - 3) / (w + 1), y: CGFloat = (p.y - 5) / (h + 1)
        let c: Int = min(2, max(0, Int(x.rounded(.down)))), r: Int = min(2, max(0, Int(y.rounded(.down))))
        return r * 3 + (rtl ? 2 - c : c)
    }

    private func set(_ s: Set<Int>) {
        state.focus = .summary
        withAnimation(.smooth(duration: 0.4)) { state.pileFocus[state.boardKey] = s.isEmpty || s.count == 9 ? nil : s }
    }
}
