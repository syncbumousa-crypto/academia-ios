import SwiftUI

/// ذهبُ السعر في الموقع (‎pc-v2__pr‎)
func priceGold(_ dark: Bool) -> Color { Color(hex: dark ? 0xe6c97c : 0x9a7420) }

/// كبسولتا المدفوع في الشجرة: «معاينة» ذهبيّةٌ بهديّتها، و«مدفوع» رماديّة — بلا أقفالٍ ولا أسعار
struct LockPills: View {
    @Environment(\.theme) private var theme
    let spot: PackLock.Spot?
    var body: some View {
        if let s = spot, s.showsGift || s.showsPaid {
            HStack(spacing: 4) {
                if s.showsGift { pill(L("معاينة", "Preview"), "gift", Color(hex: 0x1d2427), Color(hex: 0xd9b25f)) }
                if s.showsPaid { pill(L("مدفوع", "Paid"), nil, Color(hex: theme.isDark ? 0xdfe7e9 : 0x4a5357), Color(hex: theme.isDark ? 0x3d484c : 0xe1e6e8)) }
            }
            .fixedSize()
        }
    }
    private func pill(_ t: String, _ glyph: String?, _ ink: Color, _ ground: Color) -> some View {
        HStack(spacing: 3) {
            if let glyph { GlyphIcon(glyph, size: 10) }
            Text(t).font(.postText(size: 10.5, weight: .bold))
        }
        .foregroundStyle(ink).padding(.horizontal, 7).frame(height: 17).background(Capsule().fill(ground))
    }
}

/// المبلغُ برمز الريال
struct PriceText: View {
    let amount: Double
    var size: CGFloat = 12
    var body: some View {
        HStack(spacing: 3) {
            Text(verbatim: amount.formatted(.number.precision(.fractionLength(0...2)).locale(Locale(identifier: "en_US")))).font(.postText(size: size, weight: .heavy))
            RiyalMark().fill(.primary).frame(width: size * 0.84, height: size * 0.92).environment(\.layoutDirection, .leftToRight)
        }
    }
}

/// «مقفل · افتحه بـ X ﷼»: يفتح نافذةَ الاختيار وما لُمس محدَّدٌ فيها
struct LockOffer: View {
    @Environment(\.theme) private var theme
    let price: PackLock.Price
    let state: MaydanState
    var body: some View {
        Button { state.offer(price.key) } label: {
            HStack(spacing: 4) {
                GlyphIcon("lock", size: 11)
                Text(L("مقفل · افتحه بـ", "Locked · unlock for")).font(.postText(size: 12, weight: .bold))
                PriceText(amount: price.amount)
            }
            .foregroundStyle(priceGold(theme.isDark))
            .padding(.horizontal, 10).frame(height: 26)
            .background(Capsule().fill(Color(hex: 0xc9a24a).opacity(0.14)))
            .contentShape(Capsule())
        }
        .buttonStyle(PressScale())
        .fixedSize()
    }
}

/// مجلدٌ كلُّ ما فيه مدفوع: صندوقٌ مقفلٌ فيه أوراقُه، و«شراء» يفتح نافذةَ الاختيار
struct PaidNotice: View {
    @Environment(\.theme) private var theme
    let state: MaydanState
    let size: CGSize

    var body: some View {
        let w = min(190, size.width * 0.62)
        VStack(spacing: 14) {
            art.frame(width: w, height: w * 120 / 190)
            Text(L("محتوى مدفوع", "Paid content")).font(.postText(size: 17, weight: .bold)).foregroundStyle(theme.pack.name)
            buy
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var buy: some View {
        Button { state.offer("all") } label: {
            Text(L("شراء", "Buy")).font(.postText(size: 13.5, weight: .bold)).foregroundStyle(Color(hex: 0x1d2427))
                .padding(.horizontal, 20).frame(height: 34).background(Capsule().fill(Color(hex: 0xd9b25f)))
        }
        .buttonStyle(PressScale())
    }

    private var art: some View {
        let ln = theme.isDark ? Color(hex: 0x5b686c) : Color(hex: 0x8fa3a9), bg = theme.pack.pane, gold = priceGold(theme.isDark)
        return Canvas { ctx, sz in
            var c = ctx
            c.scaleBy(x: sz.width / 190, y: sz.width / 190)
            func line(_ g: GraphicsContext, _ d: String, _ s: Color, _ w: CGFloat) {
                g.stroke(Glyph.path(d[...]), with: .color(s), style: StrokeStyle(lineWidth: w, lineCap: .round, lineJoin: .round))
            }
            func box(_ g: GraphicsContext, _ r: CGRect, _ q: CGFloat, _ w: CGFloat) {
                let p = Path(roundedRect: r, cornerRadius: q)
                g.fill(p, with: .color(bg)); g.stroke(p, with: .color(ln), lineWidth: w)
            }
            line(c, "M42,56L50,42C51.4,39.5,54,38,57,38L61,38M149,56L141,42C139.600,39.5,137,38,134,38L130,38", ln, 1.8)
            for (turn, x) in [(-9.0, 58.0), (8.0, 92.0)] {
                var g = c
                g.translateBy(x: x + 21, y: 34); g.rotate(by: .degrees(turn)); g.translateBy(x: -(x + 21), y: -34)
                box(g, CGRect(x: x, y: 18, width: 42, height: 40), 6, 1.6)
                line(g, "M\(x + 8),28L\(x + 32),28M\(x + 8),37L\(x + 26),37", ln.opacity(0.7), 4)
            }
            box(c, CGRect(x: 36, y: 56, width: 118, height: 54), 10, 1.8)
            var k = c
            k.translateBy(x: 95, y: 66); k.scaleBy(x: 1.05, y: 1.05)
            line(k, "M-10,-5L-10,-13C-10,-18.523,-5.523,-23,0,-23C5.523,-23,10,-18.523,10,-13L10,-5", gold, 2.6)
            let body = Path(roundedRect: CGRect(x: -16, y: -6, width: 32, height: 27), cornerRadius: 8)
            k.fill(body, with: .color(bg)); k.fill(body, with: .color(gold.opacity(0.16))); k.stroke(body, with: .color(gold), lineWidth: 2.2)
            k.fill(Path(ellipseIn: CGRect(x: -3.6, y: 1.5, width: 7.2, height: 7.2)), with: .color(gold))
            k.fill(Glyph.path("M-1.8,8L1.8,8L2.8,13.5L-2.8,13.5Z"[...]), with: .color(gold))
        }
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }
}

/// وبعضُه مدفوع: سطرٌ في أسفل ما يُقرأ
struct PaidStrip: View {
    @Environment(\.theme) private var theme
    let n: Int
    let state: MaydanState
    var body: some View {
        Button { state.offer("all") } label: {
            HStack(spacing: 7) {
                GlyphIcon("lock", size: 13)
                Text(n == 1 ? L("مفهوم مدفوع", "1 paid concept") : n == 2 ? L("مفهومان مدفوعان", "2 paid concepts") : L("\(n) \(n <= 10 ? "مفاهيم مدفوعة" : "مفهومًا مدفوعًا")", "\(n) paid concepts"))
                    .font(.postText(size: 12.5, weight: .bold))
                Text(verbatim: "·")
                Text(L("شراء", "Buy")).font(.postText(size: 12.5, weight: .bold)).underline()
            }
            .foregroundStyle(priceGold(theme.isDark))
            .padding(.horizontal, 16).frame(height: 34)
            .background { Capsule().fill(theme.pack.pane).overlay(Capsule().fill(Color(hex: 0xc9a24a).opacity(0.14))).overlay(Capsule().strokeBorder(Color(hex: 0xc9a24a).opacity(0.3), lineWidth: 1)) }
            .shadow(color: .black.opacity(theme.isDark ? 0.3 : 0.12), radius: 8, y: 3)
        }
        .buttonStyle(PressScale())
    }
}

extension MaydanState {
    /// تُفتح نافذةُ الاختيار وفيها ما لُمس: مجلدٌ بعينه، أو مساحةٌ، أو الكلّ
    func offer(_ key: String) {
        guard let l = entry.pack.lock else { return }
        switch key {
        case "all": offer = .all
        case let k where k.hasPrefix("@") || l.areas[k] != nil:
            let area = PackArea.allCases.first { PackLock.code($0) == k.replacingOccurrences(of: "@", with: "") } ?? .videos
            offer = .area(area)
        default: offer = .some([key])
        }
        withAnimation(Motion.pane) { headFolded = false; maximized = false }
        // بعد أن ينبسط الرأس: الرقاقةُ فيه
        Task { try? await Task.sleep(for: .milliseconds(280)); pricing = true }
    }

    /// ما يُقرأ منها ويُختبر فيه
    func readable(_ xs: [PackNode]) -> [PackNode] {
        guard let l = entry.pack.lock else { return xs }
        return xs.filter { !l.isShut($0.id) }
    }
}
