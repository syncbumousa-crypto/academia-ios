import SwiftUI
import UIKit

/// بابٌ في شريط الجوال
struct BarItem<V: Hashable>: Identifiable {
    let value: V
    let title: String
    /// أيقونتُه في ‎Glyph‎، ومملوءتُها (وهو مختار) باسمها و‎-on‎
    let icon: String
    /// بابُ الحساب: صورةُ صاحبه مكان الأيقونة
    var isAccount = false
    /// فيه عدسةُ البحث
    var finds = false
    /// كم ينتظره خلفه
    var badge = 0
    var id: V { value }
}

/// (‎.nb‎) الشارةُ على كتف الأيقونة اليمين في اللغتين: حافّتُها ثابتةٌ وتكبر إلى الداخل
struct CountBadge: ViewModifier {
    @Environment(\.layoutDirection) private var dir
    let n: Int
    func body(content: Content) -> some View {
        let rtl = dir == .rightToLeft
        content.overlay(alignment: rtl ? .topLeading : .topTrailing) {
            if n > 0 {
                Text(verbatim: n > 99 ? "+99" : "\(n)").font(.postText(size: 10.5, weight: .bold)).monospacedDigit().foregroundStyle(.white)
                    .lineLimit(1).fixedSize()
                    .padding(.horizontal, 4).frame(minWidth: 17, minHeight: 17).background(Capsule().fill(Color(hex: 0xec6a63)))
                    .offset(x: rtl ? -7 : 7, y: -8.5)
                    .transition(.scale.combined(with: .opacity))
            }
        }
    }
}

/// البحثُ في الشريط: نصُّه وفلاترُه وكم خرج منه — يقرؤه الشريطُ والصفحةُ معًا
@MainActor
@Observable
final class FindState {
    var on = false
    /// لوحةُ المفاتيح له الآن
    var typing = false
    var filter = CourseFilter()
    var showFilter = false
    var count = 0
    /// كم ضُغط «بحث» في لوحة المفاتيح
    var sent = 0

    /// ✕: يُطوى ويُمحى ما كُتب وما اختير
    func close() { on = false; filter = CourseFilter() }
}

/// مقاساتُ الشريط والاسم في الجوال — يعرفها الشريطُ والصفحاتُ التي تحته
enum PhoneBar {
    /// ارتفاعُ الشريط، وبُعدُه عن حافّتي الشاشة وأسفلها
    static let height: CGFloat = 53, side: CGFloat = 26, bottom: CGFloat = 26
    /// ارتفاعُ سطر الاسم فوق
    static let top: CGFloat = 46
    /// ما يُترك تحت آخر الصفحة ليُقرأ فوق الشريط
    static let tail: CGFloat = 86
    /// حركةُ الموقع: ‎cubic-bezier(.32,.72,0,1)‎
    static let curve = Animation.timingCurve(0.32, 0.72, 0, 1, duration: 0.42)
    /// من أسفل المنطقة الآمنة إلى أسفل الشريط: فوق خطّ البيت يهبط فيها قليلًا، وبلا خطٍّ يرتفع عن الحافّة
    static func lift(_ safe: CGFloat) -> CGFloat { safe > 0 ? bottom - safe : 14 }
}

/// شريطُ الجوال: كبسولةٌ تطفو فوق الصفحة. المختارُ يتّسع لاسمه والباقون يقتسمون ما بقي، و«استكشف» فيه العدسة:
/// يأخذ الشريطَ كلَّه فيصير حقلَ البحث، ومعه الفلترُ و✕ (كما في ‎mobile-mk.js · layout‎)
struct FloatingBar<V: Hashable>: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    @Environment(\.space) private var space
    let items: [BarItem<V>]
    @Binding var tab: V
    @Bindable var find: FindState
    let prompt: String
    /// زرُّ الفلاتر في البحث
    var filters = true
    @FocusState.Binding var typing: Bool
    @State private var words: [V: CGFloat] = [:]

    private let inset: CGFloat = 7.5, tall: CGFloat = 38

    var body: some View {
        GeometryReader { g in
            let ws = widths(max(0, g.size.width - inset * 2))
            let at = items.firstIndex { $0.value == tab } ?? 0
            ZStack(alignment: .leading) {
                Capsule().fill(plate).frame(width: ws[at], height: tall)
                    .padding(.leading, ws[..<at].reduce(0, +))
                HStack(spacing: 0) {
                    ForEach(items.indices, id: \.self) { i in cell(items[i], ws[i]) }
                }
                field.opacity(find.on ? 1 : 0).allowsHitTesting(find.on).accessibilityHidden(!find.on)
                    .animation(find.on ? .easeOut(duration: 0.2).delay(0.12) : nil, value: find.on)
            }
            .frame(height: tall)
            .padding(inset)
            .animation(PhoneBar.curve, value: tab)
            .animation(PhoneBar.curve, value: find.on)
        }
        .frame(height: PhoneBar.height)
        .background { rulers }
        .modifier(BarGlass(shape: Capsule()))
        .sensoryFeedback(.selection, trigger: tab)
        .modifier(KeepsAccountAvatar())
    }

    // MARK: القياس

    /// عرضُ المختار: أيقونتُه واسمُه (والعدسةُ في بابها). وفي البحث يأخذ بابُه الكلّ
    private func widths(_ w: CGFloat) -> [CGFloat] {
        if find.on { return items.map { $0.value == tab ? w : 0 } }
        guard let sel = items.first(where: { $0.value == tab }), items.count > 1 else { return items.map { _ in w } }
        let word: CGFloat = words[sel.value] ?? 49
        let tail: CGFloat = sel.finds ? 49 : 15
        let act: CGFloat = min(w, 35 + word + tail)
        let rest: CGFloat = (w - act) / CGFloat(items.count - 1)
        return items.map { $0.value == tab ? act : rest }
    }

    /// أعراضُ الأسماء تُقاس وهي مخفيّة: فيتّسع البابُ لاسمه من أوّل ضغطة
    private var rulers: some View {
        ZStack {
            ForEach(items) { it in
                word(it).onGeometryChange(for: CGFloat.self) { $0.size.width } action: { words[it.value] = $0 }
            }
        }
        .hidden()
    }

    private func word(_ it: BarItem<V>) -> some View { Text(it.title).font(.postText(size: 13.5, weight: .bold)).lineLimit(1).fixedSize() }

    // MARK: الأبواب

    private func cell(_ it: BarItem<V>, _ w: CGFloat) -> some View {
        let on = it.value == tab
        let gone = find.on && !on
        let centre: CGFloat = max(0, (w - 20) / 2)
        return Button { tap(it) } label: {
            ZStack(alignment: .leading) {
                icon(it, on).modifier(CountBadge(n: on ? 0 : it.badge)).padding(.leading, on ? 9 : centre)
                if on {
                    word(it).padding(.leading, 35).opacity(find.on ? 0 : 1)
                        .transition(.asymmetric(insertion: .opacity.animation(.easeOut(duration: 0.25).delay(0.08)), removal: .identity))
                }
                if on && it.finds {
                    GlyphIcon("nav-lens", size: 17.5).foregroundStyle(theme.ink)
                        .frame(width: 30, height: 30)
                        .background(Circle().fill(well))
                        .padding(.leading, max(0, w - 34)).opacity(find.on ? 0 : 1)
                        .transition(.opacity)
                }
            }
            .frame(width: w, height: tall, alignment: .leading)
            .foregroundStyle(on ? lit : theme.inkSoft)
            .clipped()
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .opacity(gone ? 0 : 1)
        .animation(.easeOut(duration: 0.15), value: gone)
        .allowsHitTesting(!find.on)
        .accessibilityHidden(find.on)
        .accessibilityLabel(it.title)
        .accessibilityValue(it.badge > 0 ? L("\(it.badge) ما قريتها", "\(it.badge) unread") : "")
        .accessibilityHint(on && it.finds ? prompt : "")
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    @ViewBuilder private func icon(_ it: BarItem<V>, _ on: Bool) -> some View {
        if it.isAccount, model.session.isSignedIn, let img = AccountAvatar.shared.image {
            Image(uiImage: img).resizable().scaledToFill().frame(width: 20, height: 20).clipShape(Circle())
                .grayscale(on ? 0 : 1).opacity(on ? 1 : 0.85)
                .overlay(Circle().inset(by: -1.5).stroke(lineWidth: 1.5))
        } else if it.isAccount {
            GlyphIcon(it.icon, size: 20)
        } else {
            ZStack {
                GlyphIcon(it.icon, size: 20).opacity(on ? 0 : 1)
                GlyphIcon(it.icon + "-on", size: 20).opacity(on ? 1 : 0).scaleEffect(on ? 1 : 0.6)
            }
        }
    }

    private func tap(_ it: BarItem<V>) {
        model.barsGone = false
        guard it.value == tab else { tab = it.value; return }
        // والمختارُ إذا ضُغط: بابُ البحث يفتحه، وغيرُه يرجع إلى أوّل صفحته
        if it.finds { find.on = true; typing = true } else { model.toTop += 1 }
    }

    // MARK: البحث

    private var field: some View {
        let n = find.filter.activeCount
        let asked = n > 0 || !find.filter.query.isEmpty
        return HStack(spacing: 2) {
            TextField("", text: $find.filter.query, prompt: Text(prompt).foregroundStyle(theme.inkSoft))
                .font(.postText(size: 16, weight: .medium)).foregroundStyle(theme.ink)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .focused($typing)
                .submitLabel(.search)
                .onSubmit { typing = false; find.sent += 1 }
                .lineLimit(1)
                .fieldAlignment()
                .frame(maxWidth: .infinity)
                .accessibilityLabel(prompt)
            if asked {
                Text(verbatim: "\(find.count)").font(.postText(size: 12.5, weight: .medium)).monospacedDigit().foregroundStyle(theme.inkSoft)
                    .padding(.horizontal, 4)
            }
            if filters {
                Button { find.showFilter = true } label: {
                    GlyphIcon("nav-flt", size: 19).foregroundStyle(n > 0 ? lit : theme.ink)
                        .frame(width: 36, height: tall)
                        .overlay(alignment: .topTrailing) {
                            if n > 0 {
                                Text(verbatim: "\(n)").font(.postText(size: 10, weight: .bold)).foregroundStyle(theme.bg)
                                    .frame(minWidth: 15, minHeight: 15).background(Capsule().fill(lit)).padding(.top, 3)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L("الفلاتر", "Filters"))
            }
            Button { typing = false; find.close() } label: {
                GlyphIcon("nav-x", size: 14).foregroundStyle(theme.ink)
                    .frame(width: 30, height: 30).background(Circle().fill(well))
                    .frame(width: 34, height: tall).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L("إغلاق البحث", "Close search"))
        }
        .padding(.leading, 38).padding(.trailing, 2)
    }

    // MARK: الألوان

    /// لوحُ المختار
    private var plate: Color { theme.isDark ? Color.white.opacity(0.15) : theme.ink.opacity(0.1) }
    /// جوفُ العدسة و✕
    private var well: Color { theme.isDark ? Color(hex: 0x081013).opacity(0.45) : Color.black.opacity(0.07) }
    /// المختار: كريميٌّ ذهبيٌّ في الداكن، وفي الفاتح ذهبُ المسلخ الغامق أو لونُ مجتمعه
    private var lit: Color { theme.isDark ? theme.accentA : space == .community(.maslakh) ? Color(hex: 0x8a6a1e) : theme.tintText }
}

/// ثوبُ الشريط (وكبسولةِ الكتابة في المحادثة): زجاجُ النظام بلون السطح وحرفٌ رفيعٌ حوله
struct BarGlass<S: InsettableShape>: ViewModifier {
    @Environment(\.theme) private var theme
    let shape: S
    func body(content: Content) -> some View {
        let rim: Color = theme.isDark ? Color.white.opacity(0.13) : theme.ink.opacity(0.1)
        content
            .background { shape.fill(Color.white.opacity(theme.isDark ? 0.04 : 0)) }
            .contentShape(shape)
            .liquidGlass(shape, interactive: false, tint: theme.floatTint) { v in
                v.background {
                    ZStack { shape.fill(.ultraThinMaterial); shape.fill(theme.floatTint) }
                        .shadow(color: Color.black.opacity(theme.isDark ? 0.5 : 0.16), radius: 17, y: 10)
                }
            }
            .overlay(shape.strokeBorder(rim, lineWidth: 1).allowsHitTesting(false))
    }
}

/// صفحاتُ الأبواب وشريطُها فوقها. الصفحةُ تُبنى أوّل ما تُفتح ثمّ تبقى حيّةً في مكانها
struct BarShell<V: Hashable, Page: View>: View {
    @Environment(AppModel.self) private var model
    let items: [BarItem<V>]
    @Binding var tab: V
    let find: FindState
    let prompt: String
    var filters = true
    @ViewBuilder let page: (V) -> Page
    @State private var seen: Set<V> = []
    @FocusState private var typing: Bool

    var body: some View {
        ZStack {
            ForEach(items) { it in
                let on = it.value == tab
                if on || seen.contains(it.value) {
                    page(it.value).environment(\.pageShown, on)
                        .opacity(on ? 1 : 0).allowsHitTesting(on).accessibilityHidden(!on)
                }
            }
        }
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
            // كان في بابٍ لا مكانَ له هنا (نافذةُ الآيباد ضاقت): إلى «استكشف»
            guard items.contains(where: { $0.value == t }) else { (items.first(where: \.finds) ?? items.first).map { tab = $0.value }; return }
            seen.insert(t); model.barsGone = false
            if was != t, find.on { typing = false; find.close() }
        }
        .onAppear {
            // جاء وفي البحث شيء (نافذةُ الآيباد ضاقت): يُفتح ليُرى
            if !find.filter.isEmpty { find.on = true }
            if Rehearsal.page == "find" { find.on = true; typing = true }
        }
        .onDisappear { model.barsGone = false; model.barOff = false }
    }
}

// MARK: - ما تفعله الصفحات تحته

private struct PageShownKey: EnvironmentKey { static let defaultValue = true }
extension EnvironmentValues {
    /// الصفحةُ هي المفتوحةُ من أخواتها (الباقياتُ حيّاتٌ تحتها)
    var pageShown: Bool {
        get { self[PageShownKey.self] }
        set { self[PageShownKey.self] = newValue }
    }
}

/// موضع التمرير وفُسحة الصفحة (كم تزيد على الشاشة)
struct ScrollProbe: Equatable {
    var y: CGFloat
    var room: CGFloat
}

/// يغيب الاسمُ والشريطُ من أوّل نزولٍ ويعودان من أوّل صعود (‎mobile-mk.js · onScroll‎). للجوال وحدَه
private struct BarsFollowScroll: ViewModifier {
    @Environment(AppModel.self) private var model
    @Environment(\.horizontalSizeClass) private var hSize
    @Environment(\.pageShown) private var shown
    /// في البحث يبقيان
    let held: Bool
    /// ليس حالًا يُراقَب: فلا يُعاد رسمُ شيءٍ مع كلّ نقطة تمرير
    private final class Run { var sum: CGFloat = 0 }
    @State private var run = Run()

    func body(content: Content) -> some View {
        content.onScrollGeometryChange(for: ScrollProbe.self) { g in
            ScrollProbe(y: g.contentOffset.y + g.contentInsets.top, room: g.contentSize.height + g.contentInsets.top + g.contentInsets.bottom - g.containerSize.height)
        } action: { old, new in
            guard hSize == .compact, shown else { return }
            if held || new.y < 10 || new.room < 60 { set(false); return }
            // تغيّرُ طول المحتوى ليس تمريرًا، وارتدادُ آخر الصفحة ليس صعودًا
            guard abs(new.room - old.room) < 1 else { return }
            let d: CGFloat = new.y - old.y
            if d < 0 && new.y > new.room - 2 { return }
            run.sum = (d > 0) == (run.sum > 0) ? run.sum + d : d
            if abs(run.sum) > 10 { set(run.sum > 0) }
        }
    }

    private func set(_ gone: Bool) {
        if !gone { run.sum = 0 }
        if gone != model.barsGone { model.barsGone = gone }
    }
}

/// يرجع إلى أوّل الصفحة إذا ضُغط بابُها وهي مفتوحة، أو تغيّر ‎also‎ (البحثُ يُري نتائجَه من أوّلها)
private struct ReturnsToTop: ViewModifier {
    @Environment(AppModel.self) private var model
    @Environment(\.pageShown) private var shown
    let also: Int
    @State private var asked = 0
    func body(content: Content) -> some View {
        content.background { TopJump(tick: asked + also, shown: shown).allowsHitTesting(false) }
            .onChange(of: model.toTop) { _, _ in if shown { asked += 1 } }
    }
}

private struct TopJump: UIViewRepresentable {
    let tick: Int
    /// الصفحاتُ حيّةٌ بعضُها فوق بعض: ضغطُ أعلى الشاشة للمفتوحة وحدَها
    let shown: Bool
    func makeUIView(context: Context) -> UIView {
        let v = UIView(); v.tag = tick
        if ["down", "up"].contains(Rehearsal.page) { Self.descend(v) }
        return v
    }
    /// للفحص: ينزل كما ينزل القارئ، بعد أن تمتلئ الصفحة
    @MainActor private static func descend(_ v: UIView, tries: Int = 60) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
            guard let s = scroll(v), s.contentSize.height - s.bounds.height > 900 else { if tries > 0 { descend(v, tries: tries - 1) }; return }
            go(v, 420)
            // و‎@up‎: ثمّ يصعد قليلًا
            if Rehearsal.page == "up" { DispatchQueue.main.asyncAfter(deadline: .now() + 3) { go(v, 300) } }
        }
    }
    func updateUIView(_ v: UIView, context: Context) {
        if let s = Self.scroll(v), s.scrollsToTop != shown { s.scrollsToTop = shown }
        guard v.tag != tick else { return }
        v.tag = tick
        Self.go(v, 0)
    }
    @MainActor private static func scroll(_ v: UIView) -> UIScrollView? {
        var p = v.superview
        while let x = p, !(x is UIScrollView) { p = x.superview }
        return p as? UIScrollView
    }
    @MainActor private static func go(_ v: UIView, _ y: CGFloat) {
        guard let s = scroll(v) else { return }
        s.setContentOffset(CGPoint(x: s.contentOffset.x, y: y - s.adjustedContentInset.top), animated: true)
    }
}

extension View {
    /// على الـ‎ScrollView‎: يُخفي النزولُ الاسمَ والشريط ويعيدهما الصعود
    func barsFollowScroll(held: Bool = false) -> some View { modifier(BarsFollowScroll(held: held)) }
    /// على محتوى الـ‎ScrollView‎ لا عليها
    func returnsToTop(also: Int = 0) -> some View { modifier(ReturnsToTop(also: also)) }
}
