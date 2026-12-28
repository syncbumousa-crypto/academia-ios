import SwiftUI

/// صفحاتُ الأبواب وشريطُها فوقها. الصفحةُ تُبنى أوّل ما تُفتح ثمّ تبقى حيّةً في مكانها، والتنقّلُ بينها لحظيّ.
/// و«الرسائل» يسار الصفحات (‎aside‎): يُدخل إليها ويُخرج منها انزلاقًا، والاسمُ فوقُ والشريطُ ثابتان
struct BarShell<V: Hashable, Page: View>: View {
    @Environment(AppModel.self) private var model
    /// اسمُ المكان فوق
    let home: String
    let items: [BarItem<V>]
    @Binding var tab: V
    let find: FindState
    let prompt: String
    var filters = true
    @ViewBuilder let page: (V) -> Page
    @State private var seen: Set<V> = []
    @FocusState private var typing: Bool

    /// الانزلاقُ الجاري: من أين وإلى أين، ومن أيّ طرفٍ يدخل القادم
    private struct Trip: Equatable { let from: V; let to: V; let side: CGFloat; let id = UUID() }
    @State private var trip: Trip?
    @State private var step: CGFloat = 1
    @State private var wide: CGFloat = 0

    var body: some View {
        ZStack {
            ForEach(items) { it in
                let on = it.value == tab
                if on || seen.contains(it.value) {
                    page(it.value)
                        .environment(\.pageShown, on)
                        .environment(\.topShared, trip != nil)
                        .offset(x: place(it.value))
                        .opacity(on || trip?.from == it.value ? 1 : 0).allowsHitTesting(on && trip == nil).accessibilityHidden(!on)
                }
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { wide = $0 }
        .overlay(alignment: .top) { if trip != nil { PhoneTop(home) } }
        // خطُّ البيت وحدَه، بلا لوحة المفاتيح: منه يُحسب مكانُ الشريط و«ساهم»
        .background {
            Color.clear.onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.bottom } action: { model.barLift = PhoneBar.lift($0) }
                .ignoresSafeArea(.keyboard, edges: .bottom)
        }
        .overlay(alignment: .bottom) {
            FloatingBar(items: items, tab: $tab, find: find, prompt: prompt, filters: filters, typing: $typing)
                .frame(maxWidth: 460)
                .padding(.horizontal, PhoneBar.side)
                .padding(.bottom, typing ? 8 : model.barLift)
                .offset(y: model.barsGone || model.barOff ? PhoneBar.height + PhoneBar.bottom + 30 : 0)
                .allowsHitTesting(!model.barsGone && !model.barOff)
                .animation(PhoneBar.curve, value: model.barsGone)
                .animation(PhoneBar.curve, value: model.barOff)
                // يجلس فوق لوحة المفاتيح في البحث وحدَه، وفي كتابةٍ غيره يبقى خلفها
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                .ignoresSafeArea(find.on ? [] : .keyboard, edges: .bottom)
                .animation(PhoneBar.curve, value: find.on)
                .animation(PhoneBar.curve, value: typing)
                .dynamicTypeSize(...DynamicTypeSize.xLarge)
        }
        .onChange(of: typing) { _, t in find.typing = t }
        .onChange(of: tab, initial: true) { was, t in
            // كان في بابٍ لا مكانَ له هنا: إلى «استكشف»
            guard items.contains(where: { $0.value == t }) else { (items.first(where: \.finds) ?? items.first).map { tab = $0.value }; return }
            seen.insert(t); model.barsGone = false
            if was != t { travel(was, t) }
            if was != t, find.on { typing = false; find.close() }
        }
        .onAppear {
            // جاء وفي البحث شيء (نافذةُ الآيباد ضاقت): يُفتح ليُرى
            if !find.filter.isEmpty { find.on = true }
            if Rehearsal.page == "find" { find.on = true; typing = true }
            // للفحص: ينتقل إلى الرسائل كما ينتقل القارئ، فيُرى الانزلاقُ في وسطه
            if Rehearsal.page == "slide", let t = items.first(where: \.aside) { DispatchQueue.main.asyncAfter(deadline: .now() + 6) { tab = t.value } }
        }
        .onDisappear { model.barsGone = false; model.barOff = false }
    }

    // MARK: الانزلاق

    private func aside(_ v: V) -> Bool { items.first { $0.value == v }?.aside == true }

    private func travel(_ a: V, _ b: V) {
        guard aside(a) != aside(b), wide > 0 else { trip = nil; return }
        let t = Trip(from: a, to: b, side: aside(b) ? 1 : -1)
        trip = t; step = 0
        // القادمُ يقف أوّلًا خارجَ الشاشة، ثمّ ينطلقان معًا
        DispatchQueue.main.async {
            withAnimation(.timingCurve(0.32, 0.72, 0, 1, duration: Self.long)) { step = 1 }
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.long + 0.02) { if trip == t { trip = nil } }
        }
    }
    /// وفي الفحص يُبطَّأ فتلحقه الصورة
    private static var long: Double { Rehearsal.page == "slide" ? 60 : 0.52 }

    /// الموجبُ جهةُ النهاية: يسارًا بالعربي
    private func place(_ v: V) -> CGFloat {
        guard let t = trip else { return 0 }
        if v == t.to { return t.side * wide * (1 - step) }
        if v == t.from { return -t.side * wide * step }
        return 0
    }
}
