import SwiftUI

/// سطرُ البيع كما في الموقع (‎pcSaleHTML‎): «مجانية» بهديّتها، أو السعرُ فرقاقةُ ما يُشترى فـ«شراء»، والمعاينةُ نصًّا بعدها إن اتّسع لها
struct SaleLine: View {
    @Environment(\.theme) private var theme
    @Environment(\.horizontalSizeClass) private var width
    let pack: PackData
    let state: MaydanState
    /// صاحبُها لا يُعرض له سعرُ ما كتب: «مدفوعة» وحدَها
    var mine = false
    @State private var soon = false

    private var ink: Color { theme.isDark ? Color(hex: 0x8fc9c9) : Color(hex: 0x2c5e65) }

    var body: some View {
        let preview = L("يوجد معاينة مجانية", "Free preview available")
        Group {
            if let p = pack.price, p > 0 {
                if mine {
                    Text(pack.saleMode == "part" ? preview : L("مدفوعة", "Paid")).font(.postText(size: 14, weight: .semibold))
                } else if let l = pack.lock {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 8) { offer(l); if pack.saleMode == "part" { Text(preview).font(.postText(size: 11.5, weight: .medium)) } }.fixedSize()
                        offer(l)
                    }
                } else {
                    HStack(spacing: 9) { price(p); if pack.saleMode == "part" { Text(preview).font(.postText(size: 11.5, weight: .medium)).foregroundStyle(theme.inkSoft) } }
                }
            } else {
                HStack(spacing: 9) { GlyphIcon("gift", size: 16.8); Text(L("مجانية", "Free")).font(.postText(size: 14, weight: .semibold)) }
            }
        }
        .foregroundStyle(ink)
        .frame(height: 28)
        .alert(L("الشراء غير مفعل بعد", "Buying isn't available yet"), isPresented: $soon) { Button(L("تمام", "OK")) {} }
    }

    private func price(_ v: Double) -> some View {
        HStack(spacing: 4) { GlyphIcon("lock", size: 12.5); PriceText(amount: v, size: 15) }.foregroundStyle(priceGold(theme.isDark))
    }

    private func offer(_ l: PackLock) -> some View {
        let choice = Offers(lock: l, pack: pack)
        return HStack(spacing: 8) {
            price(choice.amount(state.offer)).contentTransition(.numericText())
            if choice.splits {
                Button { state.pricing = true } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "chevron.down").font(.system(size: 9, weight: .bold)).rotationEffect(.degrees(state.pricing ? 180 : 0))
                        Text(choice.name(state.offer)).font(.postText(size: 12, weight: .bold)).lineLimit(1)
                    }
                    .foregroundStyle(theme.isDark ? Color(hex: state.pricing ? 0xbfe3e3 : 0xcfd9db) : Color(hex: 0x2c5e65))
                    .padding(.horizontal, 9).frame(height: 26)
                    .background(Capsule().fill(theme.isDark ? Color.white.opacity(state.pricing ? 0.2 : 0.1) : Color(hex: 0x2c5e65).opacity(state.pricing ? 0.18 : 0.1)))
                    .contentShape(Capsule())
                }
                .buttonStyle(PressScale())
                .popover(isPresented: Binding(get: { state.pricing }, set: { state.pricing = $0 })) {
                    OfferPicker(choice: choice, state: state).presentationCompactAdaptation(.popover)
                }
            }
            Button { soon = true } label: {
                Text(L("شراء", "Buy")).font(.postText(size: 12.5, weight: .bold)).foregroundStyle(Color(hex: 0x1d2427))
                    .padding(.horizontal, 13).frame(height: 27).background(Capsule().fill(Color(hex: 0xd9b25f))).contentShape(Capsule())
            }
            .buttonStyle(PressScale())
        }
        .fixedSize()
    }
}

/// ما يُشترى من المساهمة وبكم: الكلّ، أو مساحةٌ بما سُعِّر فيها، أو مجلداتٌ بأعيانها
struct Offers {
    let lock: PackLock
    let pack: PackData

    func nodes(_ a: PackArea) -> [PackNode] { a == .summary ? pack.summary : a == .bank ? pack.bank : a == .videos ? pack.videos : [] }
    private static func folders(_ ns: [PackNode]) -> [PackNode.Folder] {
        ns.flatMap { n -> [PackNode.Folder] in if case .folder(let f) = n { return [f] + folders(f.children) }; return [] }
    }
    /// المسعَّرُ في المساحة من مجلداتها، ومعه المساحةُ نفسُها إن سُعِّرت
    func keys(_ a: PackArea) -> [String] {
        let whole = "@" + PackLock.code(a)
        return (lock.folders[whole] != nil ? [whole] : []) + Self.folders(nodes(a)).map(\.id).filter { lock.folders[$0] != nil }
    }
    /// المساحاتُ المسعَّرة بترتيب الموقع
    var areas: [PackArea] {
        let order: [PackArea] = [.videos, .references, .summary, .bank]
        return lock.folders.isEmpty ? order.filter { areaPrice($0) != nil } : order.filter { !keys($0).isEmpty }
    }
    var splits: Bool { !lock.folders.isEmpty || !lock.areas.isEmpty }

    private func areaPrice(_ a: PackArea) -> Double? { lock.areas[PackLock.code(a)] ?? (a == .videos ? lock.areas["vid"] : nil) }
    func amount(_ a: PackArea) -> Double { lock.folders.isEmpty ? areaPrice(a) ?? 0 : keys(a).reduce(0) { $0 + (lock.folders[$1] ?? 0) } }
    func amount(_ o: MaydanState.Offer) -> Double {
        switch o {
        case .all: return lock.total
        case .area(let a): return amount(a)
        case .some(let ks): return ks.isEmpty ? lock.total : ks.reduce(0) { $0 + (lock.folders[$1] ?? 0) }
        }
    }

    func name(_ a: PackArea) -> String {
        switch a {
        case .summary: return L("الملخص", "Summary")
        case .bank: return L("بنك الأسئلة", "Question bank")
        case .videos: return L("الشروح", "Explanations")
        case .references: return L("المراجع", "References")
        }
    }
    func name(_ o: MaydanState.Offer) -> String {
        switch o {
        case .all: return L("الكل", "All")
        case .area(let a): return name(a)
        case .some(let ks):
            let n = ks.count
            if n == 0 { return L("الكل", "All") }
            return n == 1 ? L("مجلد واحد", "1 folder") : n == 2 ? L("مجلدان", "2 folders") : L("\(n) \(n <= 10 ? "مجلدات" : "مجلدًا")", "\(n) folders")
        }
    }
}

/// نافذةُ الاختيار (‎pcPopHTML‎): الكلّ، أو مساحةٌ وحدَها، أو «اختيار محدد» فتنبسط شجرةُ المجلدات بأثمانها
struct OfferPicker: View {
    @Environment(\.theme) private var theme
    let choice: Offers
    let state: MaydanState
    @State private var open: Set<String> = []

    private var custom: Bool { if case .some = state.offer { return true }; return false }
    private var picked: Set<String> { if case .some(let ks) = state.offer { return ks }; return [] }
    private var tint: Color { Color(hex: theme.isDark ? 0x8fc9c9 : 0x3f8f97) }

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            radio(L("الكل", "All"), choice.lock.total, state.offer == .all) { state.offer = .all; state.pricing = false }
            ForEach(choice.areas) { a in
                radio(choice.lock.folders.isEmpty ? choice.name(a) : L("\(choice.name(a)) فقط", "\(choice.name(a)) only"), choice.amount(a), state.offer == .area(a)) { state.offer = .area(a); state.pricing = false }
            }
            if !choice.lock.folders.isEmpty {
                radio(L("اختيار محدد", "Pick folders"), nil, custom) {
                    withAnimation(.smooth(duration: 0.25)) {
                        if !custom { state.offer = .some(Set(choice.areas.flatMap(choice.keys))) }
                        open.formUnion(choice.areas.map { "§" + $0.rawValue })
                    }
                }
                if custom {
                    Rectangle().fill(theme.ink.opacity(0.1)).frame(height: 1).padding(.vertical, 5)
                    ScrollView(showsIndicators: false) { VStack(alignment: .leading, spacing: 0) { ForEach(choice.areas) { section($0) } } }
                        .frame(maxHeight: 290)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(8)
        .frame(width: 304)
        .environment(\.layoutDirection, L10n.current == .ar ? .rightToLeft : .leftToRight)
        .onAppear { if custom { open = Set(choice.areas.map { "§" + $0.rawValue }) } }
    }

    private func radio(_ t: String, _ v: Double?, _ on: Bool, _ act: @escaping () -> Void) -> some View {
        Button(action: act) {
            HStack(spacing: 10) {
                Circle().strokeBorder(on ? tint : theme.ink.opacity(0.38), lineWidth: on ? 5 : 1.5).frame(width: 16, height: 16)
                Text(t).font(.postText(size: 14, weight: .semibold)).foregroundStyle(theme.ink)
                Spacer(minLength: 6)
                if let v { PriceText(amount: v, size: 13.5).foregroundStyle(priceGold(theme.isDark)) }
            }
            .padding(.horizontal, 10).frame(height: 40).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func toggle(_ ks: [String]) {
        var s = picked
        if ks.allSatisfy(s.contains) { s.subtract(ks) } else { s.formUnion(ks) }
        withAnimation(.smooth(duration: 0.2)) { state.offer = .some(s) }
    }

    @ViewBuilder private func section(_ a: PackArea) -> some View {
        let ks = choice.keys(a), n = ks.filter(picked.contains).count, k = "§" + a.rawValue
        line(depth: 0, check: n == 0 ? false : n == ks.count ? true : nil, fold: k, name: choice.name(a), bold: true) {
            SiteIcon(name: a.siteIcon, filled: true, size: 16).foregroundStyle(a.tone(theme.isDark))
        } tail: { PriceText(amount: choice.amount(a), size: 13).foregroundStyle(priceGold(theme.isDark)) } act: { toggle(ks) }
        if open.contains(k) { kids(choice.nodes(a), 1, inside: choice.lock.folders["@" + PackLock.code(a)] != nil, gift: false) }
    }

    /// ‎inside‎: تحت ما سُعِّر فيُشترى معه
    private func kids(_ ns: [PackNode], _ depth: Int, inside: Bool, gift: Bool) -> AnyView {
        AnyView(ForEach(ns.filter(\.isFolder)) { n in
            if case .folder(let f) = n {
                let free = !inside && choice.lock.gifts.contains(f.id), price = free || inside ? nil : choice.lock.folders[f.id]
                let sub = f.children.contains(where: \.isFolder)
                line(depth: depth, check: price == nil ? nil : picked.contains(f.id), able: price != nil, fold: sub ? f.id : nil, name: f.name, bold: false) {
                    if let e = f.emoji.flatMap(FolderFace.emoji) { Text(verbatim: e).font(.system(size: 13)) } else { FolderMark(color: Theme.folder(f), size: 16) }
                } tail: {
                    if inside { note(gift ? L("ضمن المعاينة", "In the preview") : L("ضمن المجلد", "In the folder")) }
                    else if free { HStack(spacing: 3) { GlyphIcon("gift", size: 11); Text(L("معاينة مجانية", "Free preview")).font(.postText(size: 11.5, weight: .bold)) }.foregroundStyle(priceGold(theme.isDark)) }
                    else if let price { PriceText(amount: price, size: 13).foregroundStyle(priceGold(theme.isDark)) }
                    else if !Self.priced(f, choice.lock) { note(L("ضمن الكل", "With all")) }
                } act: { if price != nil { toggle([f.id]) } }
                if sub, open.contains(f.id) { kids(f.children, depth + 1, inside: inside || price != nil || free, gift: gift || free) }
            }
        })
    }

    private static func priced(_ f: PackNode.Folder, _ l: PackLock) -> Bool {
        f.children.contains { n in if case .folder(let x) = n { return l.folders[x.id] != nil || l.gifts.contains(x.id) || priced(x, l) }; return false }
    }

    private func note(_ t: String) -> some View { Text(t).font(.postText(size: 11.5, weight: .medium)).foregroundStyle(theme.ink.opacity(0.5)) }

    private func line<I: View, T: View>(depth: Int, check: Bool?, able: Bool = true, fold: String?, name: String, bold: Bool,
                                        @ViewBuilder icon: () -> I, @ViewBuilder tail: () -> T, act: @escaping () -> Void) -> some View {
        HStack(spacing: 7) {
            ZStack {
                if able {
                    RoundedRectangle(cornerRadius: 5, style: .continuous).fill(check == false ? .clear : tint.opacity(0.2))
                    RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(check == false ? theme.ink.opacity(0.35) : tint.opacity(0.6), lineWidth: 1.4)
                    if check == true { CheckMark().stroke(tint, style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round)) }
                    if check == nil { Capsule().fill(tint).frame(width: 7, height: 2) }
                }
            }
            .frame(width: 16, height: 16).environment(\.layoutDirection, .leftToRight)
            Group {
                if let fold {
                    Button { withAnimation(.smooth(duration: 0.25)) { if open.contains(fold) { open.remove(fold) } else { open.insert(fold) } } } label: {
                        Image(systemName: "chevron.down").font(.system(size: 9, weight: .bold)).foregroundStyle(theme.ink.opacity(0.6))
                            .rotationEffect(.degrees(open.contains(fold) ? 0 : L10n.current == .ar ? 90 : -90)).frame(width: 20, height: 30).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                } else { Color.clear.frame(width: 20, height: 30) }
            }
            .padding(.horizontal, -3)
            icon()
            Text(name).font(.postText(size: 13, weight: bold ? .bold : .semibold)).foregroundStyle(theme.ink.opacity(able ? 1 : 0.85)).lineLimit(1)
            Spacer(minLength: 6)
            tail()
        }
        .padding(.leading, CGFloat(depth) * 16)
        .padding(.horizontal, 6).frame(height: 34).contentShape(Rectangle())
        .onTapGesture(perform: act)
    }
}
