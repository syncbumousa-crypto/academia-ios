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
    @State private var stands = PageStands<V>()
    @FocusState private var typing: Bool

    /// كم دُخل إلى «الرسائل»: ٠ في بقيّة الأبواب و١ فيها. قدرٌ واحدٌ يحمل الصفحتين معًا، فإن رجع في وسطه انعطفتا من مكانهما
    @State private var deep: CGFloat = 0
    /// التي تخرج والانزلاقُ جارٍ، وكم انزلاقًا بدأ
    @State private var leaving: V?
    @State private var trips = 0
    @State private var wide: CGFloat = 0

    var body: some View {
        ZStack {
            ForEach(items) { it in
                let on = it.value == tab
                if on || seen.contains(it.value) {
                    page(it.value)
                        .environment(\.page, stands.of(it.value, shown: on))
                        .offset(x: place(it.value))
                        .opacity(on || leaving == it.value ? 1 : 0).allowsHitTesting(on).accessibilityHidden(!on)
                }
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { wide = $0 }
        .overlay(alignment: .top) { if leaving != nil { PhoneTop(home) } }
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
            seen.insert(t); stands.show(t); model.barsGone = false
            if was == t { deep = aside(t) ? 1 : 0 } else { travel(was, t) }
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
        guard aside(a) != aside(b) else { return }
        let to: CGFloat = aside(b) ? 1 : 0
        guard wide > 0 else { deep = to; return }
        leaving = a; trips += 1; stands.glide(true)
        let n = trips
        // القادمُ يُبنى أوّلًا وهو خارجَ الشاشة، ثمّ ينطلقان معًا
        DispatchQueue.main.async {
            withAnimation(.steady(Self.long), completionCriteria: .removed) { deep = to } completion: { if n == trips { leaving = nil; stands.glide(false) } }
        }
    }
    /// وفي الفحص يُبطَّأ فتلحقه الصورة
    private static var long: Double { Rehearsal.page == "slide" ? 60 : 0.48 }

    /// الموجبُ جهةُ النهاية: يسارًا بالعربي. «الرسائل» تقف هناك، والباقياتُ يخرجن من الجهة الأخرى
    private func place(_ v: V) -> CGFloat { aside(v) ? wide * (1 - deep) : -wide * deep }
}
