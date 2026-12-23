import SwiftUI

/// طرق الانتقال بين الأساس والمجتمعات — للتجربة من «استكشاف»، وتُحفظ ما اختير.
/// المدّة من الطبقة الحيّة: `transition.duration` (افتراضيًّا لكلٍّ مدّته).
enum SpaceTransition: String, CaseIterable, Identifiable, Codable {
    case choreo        // لكلٍّ حركته: كل عنصرٍ يخرج ويدخل بديناميكيته، والرأس ثابت
    case dissolve      // ذوبان: تلاشٍ بطيء متداخل
    case wash          // صبغة: يبقى المكان ويتلوّن، والمحتوى يتلاشى خفيفًا فوقه
    case zoom          // تقريب: المجتمع يكبر من الورقة كأنك دخلتها
    case blur          // ضباب: القديم يتضبّب ويذوب في الجديد
    case reveal        // دائرة: الجلد الجديد ينفتح دائرةً من وسط الشاشة
    case slide         // دفع: الجديد يدخل من جهة البداية كالتنقّل
    var id: String { rawValue }

    var title: L10n.Pair {
        switch self {
        case .choreo: .init("لكلٍّ حركته", "Choreographed")
        case .dissolve: .init("ذوبان", "Dissolve")
        case .wash: .init("صبغة", "Tint wash")
        case .zoom: .init("تقريب", "Zoom in")
        case .blur: .init("ضباب", "Blur")
        case .reveal: .init("دائرة", "Circle reveal")
        case .slide: .init("دفع", "Slide")
        }
    }

    var detail: L10n.Pair {
        switch self {
        case .choreo: .init("كل عنصر يخرج ويدخل بحركته، والرأس ثابت", "Each element moves its own way; the header stays")
        case .dissolve: .init("تلاشٍ هادئ متداخل", "Calm overlapping fade")
        case .wash: .init("الألوان تتبدّل والشاشة ثابتة", "Colours change, the screen stays")
        case .zoom: .init("كأنك تدخل الورقة", "Like stepping into the card")
        case .blur: .init("يتضبّب القديم ويظهر الجديد", "Old blurs into new")
        case .reveal: .init("ينفتح الجلد الجديد دائرةً", "New skin opens as a circle")
        case .slide: .init("يدخل من الجهة كالتنقّل", "Pushes in like navigation")
        }
    }

    private var baseDuration: Double {
        switch self {
        case .choreo: 0.34
        case .dissolve: 0.55
        case .wash: 0.45
        case .zoom: 0.5
        case .blur: 0.6
        case .reveal: 0.65
        case .slide: 0.42
        }
    }

    var animation: Animation { .smooth(duration: Live.dbl("transition.duration", baseDuration)) }

    /// `entering` = داخلٌ إلى مجتمع (لا خارجٌ إلى الأساس) — يحدّد الاتجاه
    func transition(entering: Bool, rtl: Bool) -> AnyTransition {
        switch self {
        case .choreo:
            return .asymmetric(insertion: .opacity,
                               removal: .modifier(active: HoldInPlace(o: 0.999), identity: HoldInPlace(o: 1)))
        case .dissolve:
            return .opacity
        case .wash:
            return .asymmetric(insertion: .opacity.animation(.easeOut(duration: 0.35).delay(0.08)),
                               removal: .opacity.animation(.easeIn(duration: 0.25)))
        case .zoom:
            return entering
                ? .asymmetric(insertion: .scale(scale: 0.86).combined(with: .opacity), removal: .scale(scale: 1.08).combined(with: .opacity))
                : .asymmetric(insertion: .scale(scale: 1.08).combined(with: .opacity), removal: .scale(scale: 0.86).combined(with: .opacity))
        case .blur:
            return .modifier(active: BlurFade(amount: 1), identity: BlurFade(amount: 0))
        case .reveal:
            return .asymmetric(insertion: .modifier(active: CircleReveal(progress: 0), identity: CircleReveal(progress: 1)),
                               removal: .opacity.animation(.linear(duration: 0.01).delay(0.6)))
        case .slide:
            // البداية يمينًا بالعربي — الداخل يأتي من جهة النهاية والخارج يرجع لها
            let lead: Edge = rtl ? .leading : .trailing
            let back: Edge = rtl ? .trailing : .leading
            return entering
                ? .asymmetric(insertion: .move(edge: lead), removal: .move(edge: back).combined(with: .opacity))
                : .asymmetric(insertion: .move(edge: back), removal: .move(edge: lead).combined(with: .opacity))
        }
    }
}

/// ضبابٌ وتلاشٍ معًا
struct BlurFade: ViewModifier {
    var amount: Double
    func body(content: Content) -> some View {
        content.blur(radius: 18 * amount).opacity(1 - amount).scaleEffect(1 + 0.03 * amount)
    }
}

/// دائرةٌ تتّسع من وسط الشاشة حتى تغطّيها
struct CircleReveal: ViewModifier, Animatable {
    var progress: Double
    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }
    func body(content: Content) -> some View {
        content.mask {
            GeometryReader { g in
                let r = hypot(g.size.width, g.size.height) * progress
                Circle()
                    .frame(width: max(1, r * 1.1), height: max(1, r * 1.1))
                    .position(x: g.size.width / 2, y: g.size.height * 0.4)
            }
            .ignoresSafeArea()
        }
    }
}

/// شرائح التجربة في «استكشاف»: اختر طريقة، ثم ادخل مجتمعًا وارجع
struct TransitionLab: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(L("تجربة الانتقال", "Transition lab")).font(.plex(.headline)).foregroundStyle(theme.ink)
                Spacer()
                Text(model.transitionStyle.detail.now).font(.plex(.caption)).foregroundStyle(theme.inkSoft)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(SpaceTransition.allCases) { t in
                        Chip(title: t.title.now, selected: model.transitionStyle == t) {
                            model.transitionStyle = t
                        }
                    }
                }
            }
            HStack(spacing: 8) {
                ForEach(Community.allCases) { c in
                    Button { model.enter(c) } label: {
                        Text(L("جرّب: ", "Try: ") + c.name.now)
                            .font(.plex(.caption, weight: .bold))
                            .padding(.horizontal, 12).frame(height: 32)
                            .background(Capsule().fill(LinearGradient(colors: [c.gradientB, c.gradientA], startPoint: .top, endPoint: .bottom)))
                            .foregroundStyle(.white)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(14)
        .surfaceCard()
        .padding(.horizontal, 16)
    }
}
