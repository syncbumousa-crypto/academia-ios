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
    func body(content: Content) -> some View {
        let lead = !far && dir == .rightToLeft
        content.overlay(alignment: lead ? .topLeading : .topTrailing) {
            if n > 0 {
                CountPill(n: n)
                    .background(Capsule().inset(by: -2).fill(theme.isDark ? theme.surface : .white))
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
    @Environment(\.layoutDirection) private var dir
    @Environment(\.displayScale) private var scale
    @Environment(\.dynamicTypeSize) private var type
    let items: [BarItem<V>]
    @Binding var tab: V
    @Bindable var find: FindState
    let prompt: String
    /// زرُّ الفلاتر في البحث
    var filters = true
    @FocusState.Binding var typing: Bool
    @State private var words: [V: CGFloat] = [:]
    @State private var mover = BarMover()
    @State private var taps = 0

    var body: some View {
        let at = items.firstIndex { $0.value == tab } ?? 0
        GeometryReader { g in
            let w: CGFloat = max(0, g.size.width - BarPlan.inset * 2)
            ZStack(alignment: .leading) {
                BarStage(look: look(w), at: at, find: find.on, mover: mover).frame(width: w, height: BarPlan.tall)
                buttons(w, at).allowsHitTesting(!find.on).accessibilityHidden(find.on)
                field(at).opacity(find.on ? 1 : 0).allowsHitTesting(find.on).accessibilityHidden(!find.on)
                    .animation(find.on ? .easeOut(duration: 0.2).delay(0.14) : .easeOut(duration: 0.1), value: find.on)
            }
            .frame(height: BarPlan.tall)
            .padding(.horizontal, BarPlan.inset)
            .frame(height: PhoneBar.height)
        }
        .frame(height: PhoneBar.height)
        .background { rulers }
        .modifier(BarGlass(shape: Capsule()))
        .sensoryFeedback(.selection, trigger: taps)
        .modifier(KeepsAccountAvatar())
    }

    private func look(_ w: CGFloat) -> BarLook {
        let dark = theme.isDark
        return BarLook(
            faces: items.map { .init(icon: $0.icon, title: $0.title, finds: $0.finds, person: $0.isAccount, badge: $0.badge) }, width: w,
            // غيرُ المختار بحبر الصفحة: يُقرأ فوق ما يمرّ من وراء الزجاج
            ink: theme.ink, lit: theme.lit(space), rest: theme.ink.opacity(dark ? 1 : 0.8),
            well: Color.black.opacity(dark ? 0.28 : 0.07), ring: dark ? theme.surface : .white,
            plate: dark ? 0.14 : 0.08, field: dark ? 0.08 : 0.05,
            rtl: dir == .rightToLeft, scale: scale, type: type, photo: model.session.isSignedIn ? AccountAvatar.shared.image : nil)
    }

    /// أعراضُ الأسماء تُقاس وهي مخفيّة: بها تُعرف مواضعُ الضغط
    private var rulers: some View {
        ZStack {
            ForEach(items) { it in
                BarWord(it.title).onGeometryChange(for: CGFloat.self) { $0.size.width } action: { words[it.value] = $0 }
            }
        }
        .hidden()
    }

    /// مواضعُ الضغط، والرسمُ والحركةُ في ‎BarStage‎ تحتها
    private func buttons(_ w: CGFloat, _ at: Int) -> some View {
        let plan = BarPlan(width: w, words: items.map { words[$0.value] ?? 48 }, finds: items.map(\.finds), weight: BarWeight(at: at, find: false))
        return HStack(spacing: 0) {
            ForEach(plan.doors.indices, id: \.self) { i in
                let it = items[i], on = i == at
                Button { tap(i) } label: { Color.clear.frame(width: plan.doors[i].width, height: BarPlan.tall).contentShape(Rectangle()) }
                    .buttonStyle(BarPress { mover.press(i, $0) })
                    .accessibilityLabel(it.title)
                    .accessibilityValue(it.badge > 0 ? L("\(it.badge) ما قريتها", "\(it.badge) unread") : "")
                    .accessibilityHint(on && it.finds ? prompt : "")
                    .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }

    private func tap(_ i: Int) {
        let it = items[i]
        model.barsGone = false
        guard it.value == tab else {
            taps += 1
            mover.go(BarWeight(at: i, find: false)) { tab = it.value }
            return
        }
        // والمختارُ إذا ضُغط: بابُ البحث يفتحه، وغيرُه يرجع إلى أوّل صفحته
        if it.finds { mover.go(BarWeight(at: i, find: true)) { find.on = true; typing = true } } else { model.toTop += 1 }
    }

    // MARK: البحث

    private func field(_ at: Int) -> some View {
        let n = find.filter.activeCount
        let asked = n > 0 || !find.filter.query.isEmpty
        let lit = theme.lit(space)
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
                    GlyphIcon("nav-flt", size: 21).foregroundStyle(n > 0 ? lit : theme.ink)
                        .frame(width: 40, height: BarPlan.tall)
                        .overlay(alignment: .topTrailing) {
                            if n > 0 {
                                Text(verbatim: "\(n)").font(.postText(size: 10, weight: .bold)).foregroundStyle(theme.bg)
                                    .frame(minWidth: 16, minHeight: 16).background(Capsule().fill(lit)).padding(.top, 4)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L("الفلاتر", "Filters"))
            }
            // ✕ مكانَ العدسة: يرسمها ‎BarStage‎ منها، وهذا موضعُ ضغطها
            Button { mover.go(BarWeight(at: at, find: false)) { typing = false; find.close() } } label: {
                Color.clear.frame(width: 40, height: BarPlan.tall).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L("إغلاق البحث", "Close search"))
        }
        .padding(.leading, BarPlan.name).padding(.trailing, 2)
    }
}

/// يُخبر الرسمَ تحته باللمس ليصغر قليلًا
private struct BarPress: ButtonStyle {
    let down: (Bool) -> Void
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.onChange(of: configuration.isPressed) { _, p in down(p) }
    }
}

extension Theme {
    /// المختارُ في الشريط وفوق: ذهبُ المجتمع في الداكن، وفي الفاتح ذهبُ المسلخ الغامق أو لونُ مجتمعه
    func lit(_ space: Space) -> Color { isDark ? gold : space == .community(.maslakh) ? Color(hex: 0x8a6a1e) : tintText }
}

/// ثوبُ الشريط وكبسولةِ الكتابة: زجاجُ أبل المحايد كالشريط القديم، وحولَه حرفٌ رفيع. والصبغةُ تُبقيه داكنًا إذا مرّ من ورائه غلافٌ فاتح.
/// و‎deep‎ للنوافذ التي فيها كلام: زجاجٌ أكثف، أعلاه أفتحُ من أسفله (‎.ba8‎)
struct BarGlass<S: InsettableShape>: ViewModifier {
    @Environment(\.theme) private var theme
    let shape: S
    var deep = false
    func body(content: Content) -> some View {
        let dark = theme.isDark
        // قيس من تسجيل شاشة القديم: ‎#182125‎ فوق صفحةٍ ‎#0f1619‎، وحرفُه ‎#2c3b42‎
        let tint: Color? = deep ? nil : theme.surface.opacity(dark ? 0.35 : 0.5)
        let high: Color = deep ? (dark ? theme.barHigh.opacity(0.6) : Color.white.opacity(0.8)) : Color.white.opacity(dark ? 0.015 : 0)
        let low: Color = deep ? (dark ? theme.surface.opacity(0.75) : theme.glass.opacity(0.8)) : high
        content
            .background {
                shape.fill(LinearGradient(colors: [high, low], startPoint: .top, endPoint: .bottom))
                    .background(shape.fill((dark ? theme.surface : Color.white).opacity(deep ? 0.6 : 0)))
            }
            .contentShape(shape)
            .liquidGlass(shape, interactive: false, tint: tint) { v in
                v.background {
                    shape.fill(tint ?? .clear)
                        .background(shape.fill(.ultraThinMaterial))
                        .shadow(color: Color.black.opacity(dark ? 0.5 : 0.16), radius: 17, y: 12)
                }
            }
            .overlay {
                shape.strokeBorder(LinearGradient(colors: [edge, rim, rim], startPoint: .top, endPoint: .bottom), lineWidth: 1)
                    .allowsHitTesting(false)
            }
    }
    /// أعلى الحرف، وما بقي منه
    private var edge: Color { theme.isDark ? (deep ? Color.white.opacity(0.26) : theme.border) : Color.white.opacity(0.9) }
    private var rim: Color {
        guard theme.isDark else { return theme.ink.opacity(deep ? 0.1 : 0.09) }
        return deep ? Color(hex: 0xaad7dc).opacity(0.2) : theme.border.opacity(0.85)
    }
}

// MARK: - ما تفعله الصفحات تحته

/// حالُ الصفحة بين أخواتها. كائنٌ ثابتٌ لكلّ صفحةٍ يتبدّل ما فيه، فلا يستيقظ إلا من يقرؤه.
/// (كانت قيمةً في البيئة، وتبدُّلُها يوقظ الصفحةَ كلَّها: فتتأخّر حركةُ الشريط عن الإصبع)
@Observable
final class PageStand {
    /// هي المفتوحةُ من أخواتها (الباقياتُ حيّاتٌ تحتها)
    var shown: Bool
    /// تنزلق، والاسمُ فوق ثابتٌ في مكانه يرسمه الشريط: فلا ترسمه
    var gliding = false
    init(shown: Bool = true) { self.shown = shown }
}

/// أحوالُ صفحات الأبواب: يُنشأ حالُ كلٍّ منها أوّلَ ما تُبنى
@MainActor
final class PageStands<V: Hashable> {
    private var all: [V: PageStand] = [:]
    func of(_ v: V, shown: Bool) -> PageStand {
        if let s = all[v] { return s }
        let s = PageStand(shown: shown)
        all[v] = s
        return s
    }
    func show(_ v: V) { for (k, s) in all where s.shown != (k == v) { s.shown = k == v } }
    func glide(_ on: Bool) { for s in all.values where s.gliding != on { s.gliding = on } }
}

private struct PageStandKey: EnvironmentKey { nonisolated(unsafe) static let defaultValue = PageStand() }
extension EnvironmentValues {
    var page: PageStand {
        get { self[PageStandKey.self] }
        set { self[PageStandKey.self] = newValue }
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
    @Environment(\.page) private var page
    /// في البحث يبقيان
    let held: Bool
    /// ليس حالًا يُراقَب: فلا يُعاد رسمُ شيءٍ مع كلّ نقطة تمرير
    private final class Run { var sum: CGFloat = 0 }
    @State private var run = Run()

    func body(content: Content) -> some View {
        content.onScrollGeometryChange(for: ScrollProbe.self) { g in
            ScrollProbe(y: g.contentOffset.y + g.contentInsets.top, room: g.contentSize.height + g.contentInsets.top + g.contentInsets.bottom - g.containerSize.height)
        } action: { old, new in
            guard hSize == .compact, page.shown else { return }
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
    @Environment(\.page) private var page
    let also: Int
    @State private var asked = 0
    func body(content: Content) -> some View {
        content.background { TopJump(tick: asked + also, shown: page.shown).allowsHitTesting(false) }
            .onChange(of: model.toTop) { _, _ in if page.shown { asked += 1 } }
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
