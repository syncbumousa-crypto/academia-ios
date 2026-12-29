import SwiftUI
import UIKit

/// بابٌ في الشريط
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
    /// مكانُه آخرَ الصفحات: يُنتقل إليه ومنه انزلاقًا
    var aside = false
    var id: V { value }
}

/// كم لم يُقرأ: حبّةٌ ذهبيّة (‎.b8 em‎)
struct CountPill: View {
    let n: Int
    var size: CGFloat = 17
    var body: some View {
        Text(verbatim: n > 99 ? "+99" : "\(n)").font(.postText(size: size - 6.5, weight: .bold)).monospacedDigit().foregroundStyle(Color(hex: 0x17262a))
            .lineLimit(1).fixedSize()
            .padding(.horizontal, 4).frame(minWidth: size, minHeight: size)
            .background(Capsule().fill(Color(hex: 0xf2cc62)))
    }
}

/// الحبّةُ على كتف الأيقونة: حافّتُها ثابتةٌ وتكبر إلى الداخل، وحولَها طوقٌ بلون ما تحتها.
/// في شريط الجوال يمينًا في اللغتين، و‎far‎ على طرف الأيقونة الآخر (الشريطُ الجانبيّ)
struct CountBadge: ViewModifier {
    @Environment(\.layoutDirection) private var dir
    @Environment(\.theme) private var theme
    let n: Int
    var far = false
    /// ما تحتها. ‎nil‎: سطحُ المكان
    var under: Color?
    func body(content: Content) -> some View {
        let lead = !far && dir == .rightToLeft
        content.overlay(alignment: lead ? .topLeading : .topTrailing) {
            if n > 0 {
                CountPill(n: n)
                    .background(Capsule().inset(by: -2).fill(under ?? (theme.isDark ? theme.surface : .white)))
                    .offset(x: lead ? -7 : 7, y: -6)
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
    /// ارتفاعُ الشريط، وبُعدُه عن حافّتي الشاشة وأسفلها (‎.ba8‎)
    static let height: CGFloat = 60, side: CGFloat = 12, bottom: CGFloat = 26
    /// ارتفاعُ سطر الاسم فوق
    static let top: CGFloat = 50
    /// ما يُترك تحت آخر الصفحة ليُقرأ فوق الشريط
    static let tail: CGFloat = 94
    /// حركةُ الموقع: ‎cubic-bezier(.32,.72,0,1)‎
    static let curve = Animation.timingCurve(0.32, 0.72, 0, 1, duration: 0.44)
    /// من أسفل المنطقة الآمنة إلى أسفل الشريط: فوق خطّ البيت يهبط فيها قليلًا، وبلا خطٍّ يرتفع عن الحافّة
    static func lift(_ safe: CGFloat) -> CGFloat { safe > 0 ? bottom - safe : 12 }
}

/// شريطُ الجوال: كبسولةُ زجاجٍ تطفو فوق الصفحة وتُرى من ورائها. المختارُ يتّسع لاسمه والباقون يقتسمون ما بقي، والكبسولةُ الخفيفةُ
/// تنزلق إليه وتتّسع بقدر الاسم. و«استكشف» فيه العدسة: يأخذ الشريطَ كلَّه فيصير حقلَ البحث، ومعه الفلترُ و✕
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
    @AppStorage(BarSkin.key) private var skin = BarSkin.old
    @Environment(\.barSkin) private var forced

    /// حشوُ الشريط من جانبيه، وارتفاعُ البنود، وقدُّ صندوق الأيقونة، وأين يبدأ الاسمُ بعدها
    private let inset: CGFloat = 7, tall: CGFloat = 44, box: CGFloat = 26, lead: CGFloat = 13, name: CGFloat = 47

    var body: some View {
        GeometryReader { g in
            let ws = widths(max(0, g.size.width - inset * 2))
            let at = items.firstIndex { $0.value == tab } ?? 0
            ZStack(alignment: .leading) {
                Capsule().fill(find.on ? paint.field : paint.plate).frame(width: ws[at], height: tall)
                    .padding(.leading, ws[..<at].reduce(0, +))
                HStack(spacing: 0) {
                    ForEach(items.indices, id: \.self) { i in cell(items[i], ws[i]) }
                }
                field.opacity(find.on ? 1 : 0).allowsHitTesting(find.on).accessibilityHidden(!find.on)
                    .animation(find.on ? .easeOut(duration: 0.2).delay(0.12) : nil, value: find.on)
            }
            .frame(height: tall)
            .padding(.horizontal, inset)
            .frame(height: PhoneBar.height)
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
        let word: CGFloat = words[sel.value] ?? 48
        let tail: CGFloat = sel.finds ? 52 : 17
        let act: CGFloat = min(w, name + word + tail)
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

    private func word(_ it: BarItem<V>) -> some View { Text(it.title).font(.postText(size: 16, weight: .semibold)).lineLimit(1).fixedSize() }

    // MARK: الأبواب

    private func cell(_ it: BarItem<V>, _ w: CGFloat) -> some View {
        let on = it.value == tab
        let gone = find.on && !on
        let centre: CGFloat = max(0, (w - box) / 2)
        return Button { tap(it) } label: {
            ZStack(alignment: .leading) {
                icon(it, on).frame(width: box, height: box).modifier(CountBadge(n: it.badge, under: paint.base)).padding(.leading, on ? lead : centre)
                if on {
                    word(it).padding(.leading, name).opacity(find.on ? 0 : 1)
                        .transition(.asymmetric(insertion: .opacity.animation(.easeOut(duration: 0.26).delay(0.12)), removal: .identity))
                }
                if on && it.finds {
                    GlyphIcon("nav-lens", size: 20).foregroundStyle(paint.lens)
                        .frame(width: 36, height: 36)
                        .background(Circle().fill(paint.well))
                        .padding(.leading, max(0, w - 40)).opacity(find.on ? 0 : 1)
                        .transition(.scale(scale: 0.5).combined(with: .opacity))
                }
            }
            .frame(width: w, height: tall, alignment: .leading)
            .foregroundStyle(on ? (find.on ? mark : paint.lit) : paint.rest)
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
            Image(uiImage: img).resizable().scaledToFill().frame(width: box, height: box).clipShape(Circle())
                .overlay(Circle().inset(by: -1).stroke(lineWidth: 2).opacity(on ? 1 : 0))
        } else if it.isAccount {
            GlyphIcon(it.icon, size: 23)
        } else {
            ZStack {
                GlyphIcon(it.icon, size: 23).opacity(on ? 0 : 1)
                GlyphIcon(it.icon + "-on", size: 23).opacity(on ? 1 : 0).scaleEffect(on ? 1 : 0.6)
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
                Text(verbatim: "\(find.count)").font(.postText(size: 13, weight: .medium)).monospacedDigit().foregroundStyle(theme.inkSoft)
                    .padding(.horizontal, 4)
            }
            if filters {
                Button { find.showFilter = true } label: {
                    GlyphIcon("nav-flt", size: 21).foregroundStyle(n > 0 ? mark : theme.ink)
                        .frame(width: 40, height: tall)
                        .overlay(alignment: .topTrailing) {
                            if n > 0 {
                                Text(verbatim: "\(n)").font(.postText(size: 10, weight: .bold)).foregroundStyle(theme.bg)
                                    .frame(minWidth: 16, minHeight: 16).background(Capsule().fill(mark)).padding(.top, 4)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L("الفلاتر", "Filters"))
            }
            // مكانَ العدسة نفسِه
            Button { typing = false; find.close() } label: {
                GlyphIcon("nav-x", size: 16).foregroundStyle(theme.ink)
                    .frame(width: 36, height: 36).background(Circle().fill(paint.well))
                    .frame(width: 40, height: tall).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L("إغلاق البحث", "Close search"))
        }
        .padding(.leading, name).padding(.trailing, 2)
    }

    private var paint: BarPaint { (forced ?? skin).paint(theme, space) }
    /// أيقونةُ البحث، والفلترُ وفيه شيء
    private var mark: Color { paint.mark ?? paint.lit }
}

extension Theme {
    /// المختارُ فوق: كريميٌّ ذهبيٌّ في الداكن، وفي الفاتح ذهبُ المسلخ الغامق أو لونُ مجتمعه
    func lit(_ space: Space) -> Color { isDark ? accentA : space == .community(.maslakh) ? Color(hex: 0x8a6a1e) : tintText }
}

/// ثوبُ الشريط وكبسولةِ الكتابة، بلون ‎BarSkin‎ المختار: زجاجٌ وحولَه حرفٌ رفيع.
/// و‎deep‎ للنوافذ التي فيها كلام: زجاجٌ أكثف، أعلاه أفتحُ من أسفله (‎.ba8‎)
struct BarGlass<S: InsettableShape>: ViewModifier {
    @Environment(\.theme) private var theme
    @Environment(\.space) private var space
    @AppStorage(BarSkin.key) private var skin = BarSkin.old
    @Environment(\.barSkin) private var forced
    let shape: S
    var deep = false
    func body(content: Content) -> some View {
        let dark = theme.isDark
        let p = (deep ? BarSkin.now : forced ?? skin).paint(theme, space)
        let high: Color = deep ? (dark ? theme.barHigh.opacity(0.6) : Color.white.opacity(0.8)) : p.high
        let low: Color = deep ? (dark ? theme.surface.opacity(0.75) : theme.glass.opacity(0.8)) : p.low
        content
            .background {
                shape.fill(LinearGradient(colors: [high, low], startPoint: .top, endPoint: .bottom))
                    .background(shape.fill((dark ? theme.surface : Color.white).opacity(deep ? 0.6 : 0)))
            }
            .contentShape(shape)
            .liquidGlass(shape, interactive: false, tint: p.tint, clear: p.clear && !deep) { v in
                v.background {
                    shape.fill(p.tint ?? .clear)
                        .background(shape.fill(.ultraThinMaterial))
                        .shadow(color: Color.black.opacity(dark ? 0.5 : 0.16), radius: 17, y: 12)
                }
            }
            .overlay {
                shape.strokeBorder(LinearGradient(colors: [p.edge, p.rim, p.rim], startPoint: .top, endPoint: .bottom), lineWidth: 1)
                    .allowsHitTesting(false)
            }
    }
}

// MARK: - ما تفعله الصفحات تحته

private struct PageShownKey: EnvironmentKey { static let defaultValue = true }
private struct TopSharedKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    /// الصفحةُ هي المفتوحةُ من أخواتها (الباقياتُ حيّاتٌ تحتها)
    var pageShown: Bool {
        get { self[PageShownKey.self] }
        set { self[PageShownKey.self] = newValue }
    }
    /// الصفحةُ تنزلق، والاسمُ فوق ثابتٌ في مكانه يرسمه الشريط: فلا ترسمه الصفحة
    var topShared: Bool {
        get { self[TopSharedKey.self] }
        set { self[TopSharedKey.self] = newValue }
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
        if ["down", "up"].contains(Rehearsal.page) || Rehearsal.down { Self.descend(v) }
        return v
    }
    /// للفحص: ينزل كما ينزل القارئ، بعد أن تمتلئ الصفحة
    @MainActor private static func descend(_ v: UIView, tries: Int = 60) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
            let nook = Rehearsal.page == "nook"
            guard let s = scroll(v), s.contentSize.height - s.bounds.height > (nook ? 200 : 900) else { if tries > 0 { descend(v, tries: tries - 1) }; return }
            go(v, nook ? min(700, s.contentSize.height - s.bounds.height) : 420)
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
