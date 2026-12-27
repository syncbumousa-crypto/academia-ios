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

struct ConceptPapers: View {
    @Environment(\.theme) private var theme
    let items: [Concept]
    let state: MaydanState
    let community: Community
    let size: CGSize
    let foot: CGFloat
    var onOpen: (Concept) -> Void
    /// في التحرير: قلمٌ في زاوية الورقة
    var onEdit: ((Concept) -> Void)? = nil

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
            .overlay(alignment: .bottomTrailing) {
                if words, let onEdit {
                    Button { onEdit(it) } label: { GlyphIcon("e-pen", size: 18).foregroundStyle(Self.ink.opacity(0.42)).frame(width: 46, height: 46).contentShape(Rectangle()) }
                        .buttonStyle(PressScale()).padding(8)
                        .accessibilityLabel(L("تعديل البطاقة", "Edit card"))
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
