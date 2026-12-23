import SwiftUI

/// «البوّابة» — انتقالٌ مُصمَّم بين الأساس والمجتمع، كل عنصرٍ له دوره:
/// ١ الورقة المضغوطة تكبر من موضعها وتنفتح زواياها حتى تملأ الشاشة،
/// ٢ «استكشاف» خلفها يرجع إلى الوراء ويخفت (عمق)،
/// ٣ اسم المجتمع يطير من الورقة إلى موضع العنوان، والشعار إلى موضع العلامة،
/// ٤ صبغة الورقة تذوب في أرض المجتمع، ومحتواه يدخل متتابعًا (العنوان ثم البحث ثم الكتب).
/// والخروج عكسُه: المجتمع ينطوي ورقةً تعود إلى مكانها في «استكشاف».
struct PortalState: Equatable {
    enum Phase { case card, open, dissolve }
    var community: Community
    var from: CGRect          // موضع الورقة (أو العنوان) في إحداثيات النافذة
    var phase: Phase
    var entering: Bool
}

@MainActor
enum PortalDirector {
    static func timing(_ key: String, _ base: Double) -> Double { Live.dbl("portal.\(key)", base) }

    static func enter(_ c: Community, model: AppModel) {
        let from = model.cardFrames[c] ?? model.headerFrame
        model.portal = PortalState(community: c, from: from, phase: .card, entering: true)
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(16))
            withAnimation(.spring(response: timing("open", 0.5), dampingFraction: 0.86)) { model.portal?.phase = .open }
            try? await Task.sleep(for: .seconds(timing("swap", 0.36)))
            var tr = Transaction(); tr.disablesAnimations = true
            withTransaction(tr) { model.setSpaceSilently(.community(c)) }
            try? await Task.sleep(for: .milliseconds(60))
            withAnimation(.easeOut(duration: timing("dissolve", 0.5))) { model.portal?.phase = .dissolve }
            try? await Task.sleep(for: .seconds(timing("dissolve", 0.5) + 0.05))
            model.portal = nil
        }
    }

    static func leave(model: AppModel) {
        guard let c = model.space.community else { return }
        let to = model.cardFrames[c] ?? model.headerFrame
        // يبدأ مُذابًا فوق المجتمع، فيتكثّف ورقةً تملأ الشاشة
        model.portal = PortalState(community: c, from: to, phase: .dissolve, entering: false)
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(16))
            withAnimation(.easeIn(duration: timing("condense", 0.26))) { model.portal?.phase = .open }
            try? await Task.sleep(for: .seconds(timing("condense", 0.26)))
            var tr = Transaction(); tr.disablesAnimations = true
            withTransaction(tr) { model.setSpaceSilently(.hub) }
            try? await Task.sleep(for: .milliseconds(40))
            withAnimation(.spring(response: timing("close", 0.52), dampingFraction: 0.84)) { model.portal?.phase = .card }
            try? await Task.sleep(for: .seconds(timing("close", 0.52)))
            withAnimation(.easeOut(duration: 0.18)) { model.portal = nil }
        }
    }
}

/// الطبقة العليا: الورقة الطائرة نفسها
struct PortalOverlay: View {
    let state: PortalState
    @Environment(\.layoutDirection) private var dir

    var body: some View {
        GeometryReader { g in
            let full = CGRect(origin: .zero, size: g.size)
            let open = state.phase != .card
            let rect = open ? full : state.from
            let radius: CGFloat = open ? Live.num("portal.radius", 44) : Radius.community
            let c = state.community
            ZStack(alignment: .topLeading) {
                // الجسد: تدرّج الورقة، يذوب في أرض المجتمع
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(LinearGradient(colors: [c.gradientB, c.gradientA], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .overlay {
                        // العلامة المائية تكبر مع الانفتاح
                        Image(c.logoAsset, bundle: .app).resizable().scaledToFit()
                            .frame(width: open ? g.size.width * 0.9 : rect.width * 0.7)
                            .opacity(0.10)
                            .offset(x: open ? -g.size.width * 0.25 : -rect.width * 0.2, y: open ? g.size.height * 0.12 : rect.height * 0.1)
                            .allowsHitTesting(false)
                    }
                    .shadow(color: .black.opacity(open ? 0 : 0.45), radius: 18, y: 10)
                    .frame(width: rect.width, height: rect.height)
                    .position(x: rect.midX, y: rect.midY)
                    .opacity(state.phase == .dissolve ? 0 : 1)

                // الاسم: من وسط الورقة إلى موضع العنوان في الرأس
                let nameTarget = CGPoint(x: dir == .rightToLeft ? g.size.width - 120 : 120, y: g.safeAreaInsets.top + 28)
                let nameStart = CGPoint(x: rect.minX + (dir == .rightToLeft ? rect.width - 110 : 110), y: rect.minY + 42)
                Text(state.entering ? c.brand.now : c.name.now)
                    .font(.display(size: open ? 22 : 30, weight: .bold))
                    .foregroundStyle(.white)
                    .fixedSize()
                    .position(open ? nameTarget : nameStart)
                    .opacity(state.phase == .dissolve ? 0 : 1)
                    .blur(radius: state.phase == .dissolve ? 6 : 0)

                // الشعار: إلى موضع العلامة
                Image(c.logoAsset, bundle: .app).resizable().scaledToFit()
                    .frame(width: open ? 26 : 54, height: open ? 26 : 54)
                    .position(open ? CGPoint(x: dir == .rightToLeft ? g.size.width - 32 : 32, y: g.safeAreaInsets.top + 28)
                                   : CGPoint(x: rect.minX + (dir == .rightToLeft ? 50 : rect.width - 50), y: rect.minY + 50))
                    .opacity(state.phase == .dissolve ? 0 : (open ? 0.9 : 1))
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
}

/// «استكشاف» يرجع إلى الوراء ويخفت حين تنفتح البوّابة
struct PortalDepth: ViewModifier {
    let active: Bool
    func body(content: Content) -> some View {
        content
            .scaleEffect(active ? Live.num("portal.depthScale", 0.92) : 1)
            .brightness(active ? -0.12 : 0)
            .blur(radius: active ? 2 : 0)
    }
}

/// دخولٌ متتابع لعناصر الصفحة بعد البوّابة
struct StaggerIn: ViewModifier {
    let index: Int
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var reduce

    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .offset(y: shown || reduce ? 0 : Live.num("stagger.offset", 22))
            .onAppear {
                withAnimation(.spring(response: 0.55, dampingFraction: 0.82).delay(Live.dbl("stagger.base", 0.28) + Double(index) * Live.dbl("stagger.step", 0.07))) {
                    shown = true
                }
            }
    }
}

extension View {
    func staggerIn(_ index: Int) -> some View { modifier(StaggerIn(index: index)) }
}
