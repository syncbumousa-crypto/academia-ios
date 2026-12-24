import SwiftUI

/// الزجاج للأشياء التي تطفو فوق محتوى يتحرّك فقط (أشرطة، أقراص، كبسولات، قوائم منبثقة).
/// وسطوح القراءة صلبة. ومع «تقليل الشفافية» يصير الزجاج صبغته الصلبة — كما في الموقع.
struct GlassBackground<S: InsettableShape>: ViewModifier {
    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceTransparency) private var reduce
    var shape: S
    var interactive = false

    func body(content: Content) -> some View {
        content
            .background {
                if reduce {
                    shape.fill(theme.glass)
                } else {
                    ZStack {
                        shape.fill(.ultraThinMaterial)
                        shape.fill(theme.glass.opacity(theme.glassMix))
                    }
                }
            }
            .overlay(shape.strokeBorder(Color.white.opacity(theme.isDark ? 0.10 : 0.85), lineWidth: 0.6))
            .shadow(color: .black.opacity(theme.isDark ? 0.34 : 0.13), radius: 14, y: 8)
    }
}

extension View {
    func glass<S: InsettableShape>(_ shape: S) -> some View { modifier(GlassBackground(shape: shape)) }
    func glassCapsule() -> some View { glass(Capsule()) }
    func glassRounded(_ r: CGFloat = Radius.panel) -> some View { glass(RoundedRectangle(cornerRadius: r, style: .continuous)) }

    /// سطحٌ صلب للقراءة (بطاقة المساهمة، النوافذ)
    func surfaceCard(_ r: CGFloat = Radius.card) -> some View { modifier(SurfaceCard(radius: r)) }

    /// ضغطٌ يصغّر قليلًا (scale .96) — لغة الموقع في `:active`
    func pressable() -> some View { buttonStyle(PressScale()) }
}

struct SurfaceCard: ViewModifier {
    @Environment(\.theme) private var theme
    var radius: CGFloat
    func body(content: Content) -> some View {
        content
            .background(theme.surface, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(theme.border.opacity(0.8), lineWidth: 0.6))
    }
}

struct PressScale: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(Motion.micro, value: configuration.isPressed)
    }
}

/// توهّج الرأس: دائرتان شعاعيتان (بترولي وذهبي) في زاوية البداية — `body::before` في mobile.css
struct TopGlow: View {
    @Environment(\.theme) private var theme
    @Environment(\.layoutDirection) private var dir
    var body: some View {
        GeometryReader { g in
            let lead: UnitPoint = dir == .rightToLeft ? .topTrailing : .topLeading
            ZStack {
                RadialGradient(colors: [theme.glowA, .clear], center: lead, startRadius: 0, endRadius: min(g.size.width, 380))
                RadialGradient(colors: [theme.glowB, .clear], center: UnitPoint(x: dir == .rightToLeft ? 0.3 : 0.7, y: 0.14), startRadius: 0, endRadius: 200)
            }
            .frame(height: 460)
            .frame(maxHeight: .infinity, alignment: .top)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
}

/// خلفية الشاشة: الأرضية + التوهّج
/// أرضٌ صافية — بلا توهّجات. لونها من **المكان الحالي** لا من الشاشة نفسها:
/// فالمغادَر والقادم يتلوّنان معًا باللون نفسه، فلا تمرّ الأرض بالأسود أثناء الانتقال.
struct ScreenBackground: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        Theme.make(model.space, dark: scheme == .dark).revised(LiveDesign.shared.revision).bg
            .animation(.easeInOut(duration: Live.dbl("choreo.wash", 0.34)), value: model.space)
            .ignoresSafeArea()
    }
}


// MARK: - زجاج أبل السائل (iOS 26) — وبديلٌ مقلَّد لما قبله

extension View {
    /// يلبس الشكل زجاج أبل السائل الحقيقيّ (‎glassEffect‎: يكسر ما خلفه كعدسة ويلمع ويتفاعل باللمس) على iOS 26،
    /// وإلا فالبديل المرسوم
    @ViewBuilder
    func liquidGlass<S: Shape, F: View>(_ shape: S, interactive: Bool = true, tint: Color? = nil,
                                         @ViewBuilder fallback: (Self) -> F) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            let g: Glass = {
                var x = Glass.regular
                if let tint { x = x.tint(tint) }
                return interactive ? x.interactive() : x
            }()
            self.glassEffect(g, in: shape)
        } else {
            fallback(self)
        }
        #else
        fallback(self)
        #endif
    }
}

/// حاويةٌ تجمع الزجاج المتجاور فيمتزج وينساب بعضه في بعض (iOS 26)
struct LiquidGlassGroup<C: View>: View {
    var spacing: CGFloat = 16
    @ViewBuilder var content: C
    var body: some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            GlassEffectContainer(spacing: spacing) { content }
        } else {
            content
        }
        #else
        content
        #endif
    }
}
