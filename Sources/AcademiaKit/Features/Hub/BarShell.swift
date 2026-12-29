import SwiftUI

/// أين تقف الصفحاتُ والشاشةُ تنزلق عليها: مصفوفةٌ بترتيب أبوابها، فما بعدها يدخل من جهته وما قبلها من جهته.
/// ولا يُصفّ إلا ما يُرى (الخارجُ والداخل): فمن أوّل الشريط إلى آخره شاشةٌ واحدة، ومن غيّر رأيه في الطريق وجد ما بعده ملاصقًا لما يراه
struct PageTrack<V: Hashable> {
    private(set) var spots: [V: Int] = [:]
    /// أين تقف الشاشة
    private(set) var at = 0

    init(_ v: V? = nil) { if let v { spots[v] = 0 } }
    mutating func go(_ v: V, forward: Bool) {
        let to = spots[v] ?? (forward ? (spots.values.max() ?? 0) + 1 : (spots.values.min() ?? 0) - 1)
        spots[v] = to; at = to
    }
}

/// ما يفيض عن عرض الصفحة (جبالُ البستان) لا يقع على جارتها. ومن فوقُ وتحتُ يمتدّ كما هو إلى حافّة الشاشة
private struct PageSides: Shape {
    func path(in r: CGRect) -> Path { Path(r.insetBy(dx: 0, dy: -1000)) }
}

/// صفحاتُ الأبواب وشريطُها فوقها. الصفحةُ تُبنى أوّل ما تُفتح ثمّ تبقى حيّةً في مكانها.
/// ويُنتقل بينها انزلاقًا يمينًا ويسارًا كترتيبها في الشريط، والاسمُ فوقُ والشريطُ ثابتان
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

    @State private var track = PageTrack<V>()
    /// أين الشاشةُ الآن من ‎track‎. قدرٌ واحدٌ يحمل الصفحات كلَّها معًا، فإن غيّر رأيه في وسطه انعطفت من مكانها
    @State private var eye: CGFloat = 0
    /// كم انزلاقًا بدأ
    @State private var trips = 0
    @State private var wide: CGFloat = 0

    var body: some View {
        let gliding = track.spots.count > 1
        ZStack {
            ForEach(items) { it in
                let on = it.value == tab, spot = track.spots[it.value]
                if on || seen.contains(it.value) {
                    page(it.value)
                        .environment(\.page, stands.of(it.value, shown: on))
                        .clipShape(PageSides())
                        // الموجبُ جهةُ النهاية: يسارًا بالعربي
                        .offset(x: CGFloat(spot ?? 0) * wide)
                        .opacity(spot == nil ? 0 : 1).allowsHitTesting(on).accessibilityHidden(!on)
                }
            }
        }
        .offset(x: -eye * wide)
        .modifier(Arrival(value: eye, goal: CGFloat(track.at)) { settle() })
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { wide = $0 }
        .overlay(alignment: .top) { if gliding { PhoneTop(home) } }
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
            if was == t { track = PageTrack(t) } else { travel(was, t) }
            if was != t, find.on { typing = false; find.close() }
        }
        .onAppear {
            // جاء وفي البحث شيء (نافذةُ الآيباد ضاقت): يُفتح ليُرى
            if !find.filter.isEmpty { find.on = true }
            if Rehearsal.page == "find" { find.on = true; typing = true }
            // للفحص: ينتقل إلى بابٍ (‎@slide.0‎ أوّلُها، وبلا رقمٍ آخرُها) كما ينتقل القارئ، فيُرى الانزلاقُ في وسطه
            if Rehearsal.page == "slide", let t = items.indices.contains(Rehearsal.part.flatMap(Int.init) ?? -1) ? items[Int(Rehearsal.part ?? "") ?? 0] : items.last {
                DispatchQueue.main.asyncAfter(deadline: .now() + 6) { tab = t.value }
            }
        }
        .onDisappear { model.barsGone = false; model.barOff = false }
    }

    // MARK: الانزلاق

    private func travel(_ a: V, _ b: V) {
        let from = items.firstIndex { $0.value == a } ?? 0, to = items.firstIndex { $0.value == b } ?? 0
        guard wide > 0 else { track = PageTrack(b); return }
        track.go(b, forward: to > from); stands.glide(true); trips += 1
        let n = trips
        // القادمةُ تُبنى أوّلًا وهي خارجَ الشاشة، ثمّ تنطلق مع الخارجة
        DispatchQueue.main.async {
            withAnimation(.steady(Self.long)) { eye = CGFloat(track.at) }
            // احتياطًا: لو لم يُخبر الوصولُ لا تبقى أزرارُ فوق غائبة
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.long * 4) { if n == trips { settle() } }
        }
    }
    /// سكنت: لا تبقى إلا المفتوحة، وتعود إلى أوّل المصفوفة في مكانها نفسِه
    private func settle() {
        guard track.spots.count > 1, eye == CGFloat(track.at) else { return }
        track = PageTrack(tab); eye = 0; stands.glide(false)
    }
    /// وفي الفحص يُبطَّأ فتلحقه الصورة
    private static var long: Double { Rehearsal.page == "slide" ? 60 : 0.48 }
}
