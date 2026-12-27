import SwiftUI

// طريقتا الملخّص الأخريان كما في الموقع: رزمةُ أوراقٍ كريميّة تُقلب، ولوحةٌ منقّطة تُبسط عليها البطائق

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

struct ConceptPapers: View {
    @Environment(\.theme) private var theme
    let items: [Concept]
    let state: MaydanState
    let community: Community
    let size: CGSize
    let foot: CGFloat
    var onOpen: (Concept) -> Void

    @State private var turn: Double = 0        // ‎0‎ وجهٌ · ‎180‎ ظهر
    @State private var slide: CGFloat = 0
    @State private var busy = false

    private static let cream = Color(hex: 0xe9e5da), ink = Color(hex: 0x1c2947)
    private var rtl: Bool { L10n.current == .ar }

    var body: some View {
        let w = max(150, min(size.width - (size.width < 420 ? 44 : 120), (size.height - foot - 64) / (1 + PaperShape.rise), 380))
        let i = min(max(0, state.paper), max(0, items.count - 1))
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            ZStack {
                // ما تحتها من الرزمة: تميل كلُّ واحدةٍ قليلًا
                ForEach([3, 2, 1], id: \.self) { d in
                    if items.indices.contains(i + d) {
                        sheet(items[i + d], w, front: true, words: d == 1)
                            .rotationEffect(.degrees([0, -0.5, 0.6, -0.9][d]))
                            .offset(x: [0, 1.8, -1.6, 2.4][d], y: [0, 4, 7.5, 11][d])
                    }
                }
                if items.indices.contains(i) { current(items[i], w) }
            }
            .frame(width: w, height: w)
            .padding(.top, w * PaperShape.rise)
            .contentShape(Rectangle())
            .onTapGesture { tap(i) }
            // معها تمريرُ الصفحة: لا تستجيب إلّا لسحبٍ أفقيّ
            .simultaneousGesture(DragGesture(minimumDistance: 14)
                .onChanged { v in if slide != 0 || abs(v.translation.width) > abs(v.translation.height) * 1.4 { slide = v.translation.width } }
                .onEnded { v in if slide != 0 { ended(v, i) } })
            HStack(spacing: 18) {
                arrow(back: true, off: i == 0) { go(-1, i) }
                Text(verbatim: "\(i + 1) / \(items.count)").font(.postText(size: 12.5, weight: .semibold)).monospacedDigit().foregroundStyle(theme.pack.count)
                    .frame(minWidth: 54)
                arrow(back: false, off: i >= items.count - 1) { go(1, i) }
            }
            .padding(.top, 20)
            Spacer(minLength: 0)
        }
        .padding(.bottom, max(8, foot - 18))
        .frame(width: size.width, height: size.height)
        .environment(\.layoutDirection, .leftToRight)
    }

    private func current(_ it: Concept, _ w: CGFloat) -> some View {
        ZStack {
            sheet(it, w, front: true, words: true).opacity(turn < 90 ? 1 : 0)
            sheet(it, w, front: false, words: true).scaleEffect(x: -1).opacity(turn < 90 ? 0 : 1)
        }
        // الورقةُ تعتم وهي قائمة، وتعود إلى ضوئها حين تستوي
        .overlay {
            LinearGradient(colors: [.black.opacity(0.26), .black.opacity(0.05), .black.opacity(0.2)], startPoint: .leading, endPoint: .trailing)
                .clipShape(PaperShape()).opacity(sin(turn * .pi / 180)).allowsHitTesting(false)
        }
        .rotation3DEffect(.degrees(rtl ? -turn : turn), axis: (x: 0, y: 1, z: 0), perspective: 0.45)
        .shadow(color: .black.opacity(theme.isDark ? 0.4 : 0.16), radius: 12, y: 9)
        .rotationEffect(.degrees(Double(slide / 40)), anchor: .bottom)
        .offset(x: slide)
    }

    /// ‎`front`‎: المفهومُ ورقمُه · وظهرُها المعنى ولسانُها في الجهة الأخرى
    private func sheet(_ it: Concept, _ w: CGFloat, front: Bool, words: Bool) -> some View {
        let html = front || it.selfAnswering ? it.front : it.back
        let tab: CGFloat = 0.72
        return PaperShape(tab: front ? tab : 1 - tab).fill(Self.cream)
            .overlay(PaperShape(tab: front ? tab : 1 - tab).stroke(Color.black.opacity(0.1), lineWidth: 0.6))
            .frame(width: w, height: w)
            .overlay {
                if words {
                    ScrollView(.vertical, showsIndicators: false) {
                        RichHTML(html: html.isEmpty ? "—" : html, size: Self.fit(html, w, front), weight: front ? .bold : .semibold, ink: Self.ink,
                                 cloze: it.selfAnswering && front ? .hidden([]) : .shown, spacing: 8, center: true)
                            .padding(.horizontal, w * 0.09).padding(.vertical, 18)
                            .frame(minWidth: w, minHeight: w)
                    }
                    .scrollBounceBehavior(.basedOnSize)
                    .frame(width: w, height: w)
                    .environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight)
                }
            }
            .overlay(alignment: .topLeading) {
                if front {
                    NumberDisc(item: it, community: community, size: w * 0.118, paper: true)
                        .offset(x: w * tab - w * 0.059, y: -w * 0.078 - w * 0.059)
                }
            }
    }

    /// كلمةٌ واحدةٌ كبيرة، والنصُّ الطويل يصغر حتى يسعه المربّع
    private static func fit(_ html: String, _ w: CGFloat, _ front: Bool) -> CGFloat {
        let doc = RichDoc.of(html)
        if doc.hasImage { return max(13, w * 0.044) }
        let n = (HTMLText.plain(html) ?? "").count
        let k: CGFloat = n <= 9 ? 0.15 : n <= 18 ? 0.105 : n <= 42 ? 0.078 : n <= 90 ? 0.062 : n <= 180 ? 0.051 : 0.043
        return max(13, min(w * k * (front ? 1 : 0.88), 54))
    }

    private func arrow(back: Bool, off: Bool, _ act: @escaping () -> Void) -> some View {
        Button(action: act) {
            Image(systemName: (back == rtl) ? "chevron.right" : "chevron.left").font(.system(size: 13, weight: .bold))
                .foregroundStyle(theme.pack.count.opacity(off ? 0.25 : 1))
                .frame(width: 40, height: 34).contentShape(Rectangle())
        }
        .buttonStyle(PressScale()).disabled(off)
        .accessibilityLabel(back ? L("السابقة", "Previous") : L("التالية", "Next"))
    }

    // MARK: الحركة

    private func tap(_ i: Int) {
        guard !busy else { return }
        if turn < 90 { withAnimation(.smooth(duration: 0.5)) { turn = 180 } }
        else if i < items.count - 1 { go(1, i) }
        else { withAnimation(.smooth(duration: 0.5)) { turn = 0 } }
    }

    private func ended(_ v: DragGesture.Value, _ i: Int) {
        let d = v.predictedEndTranslation.width
        // كتقليب الكتاب: إلى جهة ما قُرئ يأتي ما بعده
        let next = rtl ? d > 90 : d < -90, prev = rtl ? d < -90 : d > 90
        if next && i < items.count - 1 { go(1, i) }
        else if prev && i > 0 { go(-1, i) }
        else { withAnimation(.spring(response: 0.34, dampingFraction: 0.8)) { slide = 0 } }
    }

    private func go(_ by: Int, _ i: Int) {
        guard !busy, items.indices.contains(i + by) else { return }
        busy = true
        let out: CGFloat = (by > 0) == rtl ? 1 : -1
        let far = size.width * 0.75 + 200
        if by > 0 {
            withAnimation(.easeIn(duration: 0.22)) { slide = out * far }
            after(0.22) {
                var t = Transaction(); t.disablesAnimations = true
                withTransaction(t) { state.paper = i + 1; slide = 0; turn = 0 }
                busy = false
            }
        } else {
            // السابقةُ تعود من حيث ذهبت فوق الرزمة
            var t = Transaction(); t.disablesAnimations = true
            withTransaction(t) { state.paper = i - 1; slide = -out * far; turn = 0 }
            after(0.02) {
                withAnimation(.spring(response: 0.36, dampingFraction: 0.86)) { slide = 0 }
                busy = false
            }
        }
    }

    private func after(_ s: Double, _ f: @escaping () -> Void) { DispatchQueue.main.asyncAfter(deadline: .now() + s, execute: f) }
}

// MARK: - اللوحة

/// أعمدةٌ تُملأ من الأقصر، أوّلُها في جهة البداية — كما يفرشها الموقع
private struct BoardGrid: Layout {
    var columns: Int
    var rtl: Bool
    static let card: CGFloat = 240, gapX: CGFloat = 50, gapY: CGFloat = 20, tab: CGFloat = 40, pad: CGFloat = 26

    private func spots(_ subs: Subviews) -> ([CGPoint], CGSize) {
        var bottoms = [CGFloat](repeating: Self.pad, count: columns)
        var out: [CGPoint] = []
        let w = 2 * Self.pad + CGFloat(columns) * Self.card + CGFloat(columns - 1) * Self.gapX
        for s in subs {
            let h = s.sizeThatFits(ProposedViewSize(width: Self.card, height: nil)).height
            var c = 0
            for j in 1..<max(1, columns) where bottoms[j] < bottoms[c] - 0.5 { c = j }
            let x = Self.pad + CGFloat(c) * (Self.card + Self.gapX)
            out.append(CGPoint(x: rtl ? w - x - Self.card : x, y: bottoms[c] + Self.tab))
            bottoms[c] += Self.tab + h + Self.gapY
        }
        return (out, CGSize(width: w, height: (bottoms.max() ?? 0) + Self.pad))
    }
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize { spots(subviews).1 }
    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let p = spots(subviews).0
        for (i, s) in subviews.enumerated() {
            s.place(at: CGPoint(x: b.minX + p[i].x, y: b.minY + p[i].y), anchor: .topLeading, proposal: ProposedViewSize(width: Self.card, height: nil))
        }
    }
}

struct ConceptBoard: View {
    @Environment(\.theme) private var theme
    let items: [Concept]
    let links: [PackNode.Link]
    let state: MaydanState
    let community: Community
    let size: CGSize
    let foot: CGFloat
    var onOpen: (Concept) -> Void

    @State private var zoom: CGFloat = 0
    @State private var held: CGFloat = 1
    @State private var pan: CGSize = .zero
    @State private var from: CGSize?
    @State private var extent: CGSize = .zero
    @State private var frames: [String: CGRect] = [:]
    @State private var shown = 80

    private var rtl: Bool { L10n.current == .ar }

    var body: some View {
        let side: CGFloat = size.width < 420 ? 8 : 14
        let box = CGSize(width: size.width - 2 * side, height: size.height - 14 - (foot > 20 ? 44 : side))
        let cols = min(size.width < 420 ? 2 : 3, max(1, Int(Double(items.count).squareRoot().rounded(.up))))
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        let z = (zoom == 0 ? fit(box, cols) : zoom) * held
        let xs = Array(items.prefix(shown))
        ZStack(alignment: .topLeading) {
            shape.fill(theme.isDark ? Color.white.opacity(0.035) : Color.white.opacity(0.65))
            dots(z).clipShape(shape)
            BoardGrid(columns: cols, rtl: rtl) {
                ForEach(xs) { it in
                    BoardCard(item: it, community: community)
                        .onGeometryChange(for: CGRect.self) { $0.frame(in: .named("board")) } action: { frames[it.id] = $0 }
                        .onTapGesture { onOpen(it) }
                }
            }
            .fixedSize()
            .background { arrows }
            .coordinateSpace(.named("board"))
            .onGeometryChange(for: CGSize.self) { $0.size } action: { extent = $0 }
            .scaleEffect(z, anchor: .topLeading)
            .offset(x: origin(box, z).x + pan.width, y: origin(box, z).y + pan.height)
            .frame(width: box.width, height: box.height, alignment: .topLeading)
        }
        .frame(width: box.width, height: box.height)
        .clipShape(shape)
        .overlay(shape.strokeBorder(theme.pack.line, lineWidth: 1))
        .contentShape(shape)
        .highPriorityGesture(DragGesture(minimumDistance: 6)
            .onChanged { v in
                if from == nil { from = pan }
                pan = CGSize(width: (from?.width ?? 0) + v.translation.width, height: (from?.height ?? 0) + v.translation.height)
            }
            .onEnded { v in
                let base = from ?? .zero
                from = nil
                let end = CGSize(width: base.width + v.predictedEndTranslation.width, height: base.height + v.predictedEndTranslation.height)
                withAnimation(.smooth(duration: 0.35)) { pan = clamp(end, box, z) }
            })
        .simultaneousGesture(MagnifyGesture()
            .onChanged { v in held = min(3, max(0.3, v.magnification)) }
            .onEnded { _ in
                let base = zoom == 0 ? fit(box, cols) : zoom
                let n = min(1.8, max(0.25, base * held))
                zoom = n; held = 1
                withAnimation(.smooth(duration: 0.25)) { pan = clamp(pan, box, n) }
            })
        .overlay(alignment: rtl ? .bottomLeading : .bottomTrailing) { zoomBar(box, cols, z) }
        .offset(y: 14)
        .frame(width: size.width, height: size.height, alignment: .top)
        .environment(\.layoutDirection, .leftToRight)
    }

    private func fit(_ box: CGSize, _ cols: Int) -> CGFloat {
        let w = 2 * BoardGrid.pad + CGFloat(cols) * BoardGrid.card + CGFloat(cols - 1) * BoardGrid.gapX
        let a = min(1, box.width / w)
        guard extent.height > 1 else { return a }
        return min(a, max(box.height / extent.height, a * 0.72))
    }

    /// البدايةُ يمينًا بالعربيّة
    private func origin(_ box: CGSize, _ z: CGFloat) -> CGPoint { CGPoint(x: rtl ? box.width - extent.width * z : 0, y: 0) }

    private func clamp(_ p: CGSize, _ box: CGSize, _ z: CGFloat) -> CGSize {
        let ex = max(0, extent.width * z - box.width), ey = max(0, extent.height * z - box.height)
        let x = rtl ? min(max(p.width, 0), ex) : max(min(p.width, 0), -ex)
        return CGSize(width: x, height: max(min(p.height, 0), -ey))
    }

    private func dots(_ z: CGFloat) -> some View {
        let c = theme.isDark ? Color.white.opacity(0.16) : Color(hex: 0x14233f).opacity(0.14)
        let step = max(12, 20 * z)
        let dx = pan.width.truncatingRemainder(dividingBy: step), dy = pan.height.truncatingRemainder(dividingBy: step)
        return Canvas { ctx, sz in
            var p = Path()
            var y = dy - step + 9
            while y < sz.height + step {
                var x = dx - step + 9
                while x < sz.width + step { p.addEllipse(in: CGRect(x: x - 0.8, y: y - 0.8, width: 1.6, height: 1.6)); x += step }
                y += step
            }
            ctx.fill(p, with: .color(c))
        }
    }

    /// أسهمُ الترابط بين البطائق وما كُتب عليها
    private var arrows: some View {
        let tone = PackArea.summary.tone(theme.isDark)
        return Canvas { ctx, _ in
            for l in links {
                guard let a = frames[l.from], let b = frames[l.to] else { continue }
                let p = Self.edge(a, toward: b), q = Self.edge(b, toward: a)
                let mx = (p.x + q.x) / 2
                var line = Path()
                line.move(to: p)
                if abs(p.x - q.x) > abs(p.y - q.y) { line.addCurve(to: q, control1: CGPoint(x: mx, y: p.y), control2: CGPoint(x: mx, y: q.y)) }
                else { let my = (p.y + q.y) / 2; line.addCurve(to: q, control1: CGPoint(x: p.x, y: my), control2: CGPoint(x: q.x, y: my)) }
                ctx.stroke(line, with: .color(tone.opacity(0.75)), style: StrokeStyle(lineWidth: 2, lineCap: .round))
                let ang = abs(p.x - q.x) > abs(p.y - q.y) ? (q.x > p.x ? 0 : Double.pi) : (q.y > p.y ? Double.pi / 2 : -Double.pi / 2)
                var tip = Path()
                for s in [-1.0, 1.0] {
                    tip.move(to: q)
                    tip.addLine(to: CGPoint(x: q.x - 9 * CGFloat(cos(ang + s * 0.5)), y: q.y - 9 * CGFloat(sin(ang + s * 0.5))))
                }
                ctx.stroke(tip, with: .color(tone.opacity(0.9)), style: StrokeStyle(lineWidth: 2, lineCap: .round))
                if !l.label.isEmpty {
                    let t = ctx.resolve(Text(verbatim: l.label).font(.postText(size: 12, weight: .semibold)).foregroundStyle(theme.pack.name))
                    let m = t.measure(in: CGSize(width: 180, height: 60))
                    let r = CGRect(x: mx - m.width / 2 - 7, y: (p.y + q.y) / 2 - m.height / 2 - 3, width: m.width + 14, height: m.height + 6)
                    ctx.fill(Path(roundedRect: r, cornerRadius: r.height / 2), with: .color(theme.pack.pane))
                    ctx.draw(t, at: CGPoint(x: r.midX, y: r.midY))
                }
            }
        }
        .allowsHitTesting(false)
    }

    private static func edge(_ a: CGRect, toward b: CGRect) -> CGPoint {
        let dx = b.midX - a.midX, dy = b.midY - a.midY
        if abs(dx) * a.height > abs(dy) * a.width { return CGPoint(x: dx > 0 ? a.maxX + 3 : a.minX - 3, y: a.midY) }
        return CGPoint(x: a.midX, y: dy > 0 ? a.maxY + 3 : a.minY - 3)
    }

    private func zoomBar(_ box: CGSize, _ cols: Int, _ z: CGFloat) -> some View {
        HStack(spacing: 0) {
            if items.count > shown {
                Button { shown += 80 } label: { Text(L("+\(items.count - shown)", "+\(items.count - shown)")).font(.postText(size: 12, weight: .bold)).padding(.horizontal, 12).frame(height: 32) }
                Rectangle().fill(theme.pack.line).frame(width: 1, height: 16)
            }
            Button { set(z * 0.8, box) } label: { Image(systemName: "minus").font(.system(size: 11, weight: .bold)).frame(width: 34, height: 32) }
            Button { withAnimation(.smooth(duration: 0.3)) { zoom = 0; pan = .zero } } label: {
                Text(verbatim: "\(Int((z * 100).rounded()))%").font(.postText(size: 11.5, weight: .bold)).monospacedDigit().frame(width: 44, height: 32)
            }
            Button { set(z * 1.25, box) } label: { Image(systemName: "plus").font(.system(size: 11, weight: .bold)).frame(width: 34, height: 32) }
        }
        .buttonStyle(.plain)
        .foregroundStyle(theme.pack.count)
        .background(Capsule().fill(theme.pack.pane))
        .overlay(Capsule().strokeBorder(theme.pack.line, lineWidth: 1))
        .padding(10)
    }

    private func set(_ v: CGFloat, _ box: CGSize) {
        let n = min(1.8, max(0.25, v))
        withAnimation(.smooth(duration: 0.25)) { zoom = n; pan = clamp(pan, box, n) }
    }
}

/// بطاقةُ اللوحة: لسانٌ برقمها، فالمفهوم، فخطّ، فالمعنى
private struct BoardCard: View {
    @Environment(\.theme) private var theme
    let item: Concept
    let community: Community
    var body: some View {
        let dark = theme.isDark
        let shape = PaperShape(tab: 0.7, radius: 12, unit: 1.19)
        VStack(alignment: .leading, spacing: 0) {
            RichHTML(html: item.front, size: 14, weight: .bold, maxImage: 180).padding(.horizontal, 13).padding(.vertical, 10)
            if !item.selfAnswering, !item.back.isEmpty {
                Rectangle().fill(theme.pack.line).frame(height: 1)
                RichHTML(html: item.back, size: 13, weight: .medium, maxImage: 200).padding(.horizontal, 13).padding(.vertical, 10)
            }
        }
        .frame(width: 240, alignment: .leading)
        .environment(\.layoutDirection, L10n.current.direction)
        .background {
            shape.fill(dark ? Color(hex: 0x3a4448) : .white)
                .overlay(shape.stroke(dark ? Color.white.opacity(0.12) : Color(hex: 0x14233f).opacity(0.12), lineWidth: 1))
                .shadow(color: .black.opacity(dark ? 0.25 : 0.08), radius: 6, y: 4)
        }
        .overlay(alignment: .topLeading) {
            NumberDisc(item: item, community: community, size: 30).offset(x: 240 * 0.7 - 15, y: -36)
        }
        .contentShape(Rectangle())
    }
}
