import SwiftUI

/// «لكلٍّ حركته» — انتقالٌ مُصمَّم عنصرًا عنصرًا بين الأساس والمجتمعات.
/// الثوابت: اسم المكان يتبدّل فقط، والعلامة يتغيّر لونها، وقرص الحساب لا يتحرّك.
/// وكلّ ما سواها يخرج بحركته ويدخل بحركته:
///   العناوين ترتفع وتتضبّب · حقل البحث ينطوي إلى بدايته · الشرائح تنكمش ·
///   أوراق المجتمعات تسقط مائلةً متتابعة (والمضغوطة تغوص فيك) · الكتب تنكفئ على ظهورها ثم تقوم واقفة ·
///   الكتل تهبط وتخفت. وبين الخروج والدخول: الأرض تُصبَغ بلون المكان الجديد.
/// التوقيتات كلّها حيّة: `choreo.exit`، `choreo.wash`، `choreo.gap`، `choreo.step`.
enum ChoreoPhase: Equatable { case idle, exit, arrive }

enum ChoreoRole: Equatable {
    case name            // اسم المكان في الرأس — يتبدّل فقط
    case heading         // عنوان أو سطر تحته
    case field           // حقل البحث
    case chips           // صفّ شرائح
    case card(target: Bool) // ورقة مجتمع (المضغوطة = target)
    case shelf           // شريط الكتب الكبير
    case book            // كتابٌ واحد على رفّ
    case block           // كتلة عامة
}

private struct Pose {
    var opacity: Double = 1
    var dx: CGFloat = 0, dy: CGFloat = 0
    var scale: CGFloat = 1, scaleX: CGFloat = 1
    var anchor: UnitPoint = .center
    var rotate: Double = 0
    var tiltX: Double = 0          // انكفاءٌ ثلاثي الأبعاد حول المحور الأفقي
    var blur: CGFloat = 0
    static let rest = Pose()
}

struct ChoreoModifier: ViewModifier {
    let role: ChoreoRole
    let index: Int
    @Environment(AppModel.self) private var model
    @Environment(\.space) private var space
    @Environment(\.accessibilityReduceMotion) private var reduce

    private enum Mode { case shown, out, pre }

    private var mode: Mode {
        guard model.transitionStyle == .choreo else { return .shown }
        if space != model.space { return .out }            // المكان المغادَر بعد التبديل: يبقى خارجًا
        switch model.choreo {
        case .idle: return .shown
        case .exit: return .out
        case .arrive: return .pre
        }
    }

    private var step: Double { Live.dbl("choreo.step", 0.045) }
    private var i: Double { Double(min(index, 12)) }

    private func pose(_ m: Mode) -> Pose {
        if m == .shown { return .rest }
        if reduce { return Pose(opacity: m == .out && role == .name ? 0 : (role == .name ? 1 : 0)) }
        let out = m == .out
        switch role {
        case .name:
            return out ? Pose(opacity: 0, scale: 0.96, blur: 8) : .rest
        case .heading:
            return Pose(opacity: 0, dy: out ? -16 : 14, blur: 5)
        case .field:
            return Pose(opacity: 0, scaleX: out ? 0.12 : 0.3, anchor: .leading)
        case .chips:
            return Pose(opacity: 0, scale: out ? 0.6 : 0.75, anchor: .leading)
        case .card(let target):
            if out && target { return Pose(opacity: 0, scale: 1.12, blur: 12) }
            let side: Double = index.isMultiple(of: 2) ? 1 : -1
            return out ? Pose(opacity: 0, dy: 90, rotate: 7 * side) : Pose(opacity: 0, dy: 60, rotate: -5 * side)
        case .shelf:
            return Pose(opacity: 0, anchor: .bottom, tiltX: out ? 75 : 70)
        case .book:
            return Pose(opacity: 0, anchor: .bottom, tiltX: out ? -85 : 80)
        case .block:
            return Pose(opacity: 0, dy: out ? 26 : 30, scale: 0.98)
        }
    }

    private func animation(for m: Mode) -> Animation? {
        switch m {
        case .pre: return nil
        case .out:
            switch role {
            case .name: return .easeIn(duration: 0.22).delay(0.14)
            case .card(true): return .easeIn(duration: 0.34)
            case .card: return .easeIn(duration: 0.3).delay(0.04 + i * 0.05)
            case .book: return .easeIn(duration: 0.24).delay(i * 0.03)
            case .shelf: return .easeIn(duration: 0.3).delay(0.05)
            case .field: return .easeIn(duration: 0.26).delay(i * step)
            default: return .easeIn(duration: 0.24).delay(i * step)
            }
        case .shown:
            let base: Double = Live.dbl("choreo.enterBase", 0.06)
            let turn: Double = base + i * step * 1.4
            switch role {
            case .name: return .easeOut(duration: 0.2)
            case .field: return .spring(response: 0.5, dampingFraction: 0.72).delay(turn)
            case .chips: return .spring(response: 0.42, dampingFraction: 0.66).delay(turn)
            case .book:
                let late: Double = base + 0.1 + i * 0.04
                return .spring(response: 0.55, dampingFraction: 0.68).delay(late)
            case .shelf: return .spring(response: 0.6, dampingFraction: 0.74).delay(turn)
            case .card:
                let late: Double = base + 0.08 + i * 0.06
                return .spring(response: 0.55, dampingFraction: 0.76).delay(late)
            default: return .spring(response: 0.5, dampingFraction: 0.82).delay(turn)
            }
        }
    }

    func body(content: Content) -> some View {
        let m = mode
        let p = pose(m)
        content
            .scaleEffect(x: p.scaleX, y: 1, anchor: p.anchor)
            .scaleEffect(p.scale, anchor: p.anchor)
            .rotation3DEffect(.degrees(p.tiltX), axis: (x: 1, y: 0, z: 0), anchor: p.anchor, perspective: 0.6)
            .rotationEffect(.degrees(p.rotate))
            .offset(x: p.dx, y: p.dy)
            .blur(radius: p.blur)
            .opacity(p.opacity)
            .animation(animation(for: m), value: m)
    }
}

extension View {
    func choreo(_ role: ChoreoRole, _ index: Int = 0) -> some View { modifier(ChoreoModifier(role: role, index: index)) }
}

/// يُبقي المكان المغادَر مرسومًا تحت الجديد إلى أن تكتمل صبغته
struct HoldInPlace: ViewModifier {
    let o: Double
    func body(content: Content) -> some View { content.opacity(o) }
}
