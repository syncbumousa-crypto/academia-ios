import SwiftUI

/// حركةٌ ناعمةٌ لا تقفز. فتحُ صفحةٍ يشغل الجهازَ لحظةً فتفوت إطارات، والحركةُ المعتادةُ تلحق ما فاتها دفعةً واحدةً فتُرى قفزة —
/// وهذه تكمل من حيث وقفت. وإذا غيّر رأيه في وسطها انعطفت من مكانها
struct Steady: CustomAnimation {
    /// كم تأخذ إلى أن تكاد تستقرّ
    let duration: Double
    /// أكثرُ ما تمشيه في إطارٍ واحد
    private static let stride = 1.0 / 30

    private struct Pace { var seen = 0.0, gone = 0.0 }
    private enum PaceKey: AnimationStateKey { static var defaultValue: Pace { Pace() } }

    func animate<V: VectorArithmetic>(value: V, time: TimeInterval, context: inout AnimationContext<V>) -> V? {
        var p = context.state[PaceKey.self]
        p.gone += min(Self.stride, max(0, time - p.seen))
        p.seen = max(time, p.seen)
        context.state[PaceKey.self] = p
        if p.gone >= duration { context.isLogicallyComplete = true }
        return p.gone < duration * 1.5 ? value.scaled(by: Self.eased(p.gone / duration)) : nil
    }

    /// كم قُطع من الطريق: نابضٌ بلا ارتداد، يبدأ من السكون وينتهي إليه
    static func eased(_ t: Double) -> Double {
        let a = 2 * Double.pi * t
        return 1 - exp(-a) * (1 + a)
    }
}

extension Animation {
    static func steady(_ duration: Double = 0.42) -> Animation { Animation(Steady(duration: duration)) }
}

/// يُخبر إذا بلغ القدرُ المتحرّكُ غايتَه على الشاشة فعلًا. (و‎completion‎ في ‎withAnimation‎ قد يُنادى من أوّلها)
struct Arrival: ViewModifier, Animatable {
    var value: CGFloat
    let goal: CGFloat
    let done: () -> Void
    var animatableData: CGFloat {
        get { value }
        set {
            value = newValue
            if newValue == goal { let done = done; DispatchQueue.main.async { done() } }
        }
    }
    func body(content: Content) -> some View { content }
}

/// كم صار كلُّ بابٍ مختارًا (من ٠ إلى ١)، وكم انفتح البحث. في السكون واحدٌ ١ والباقي ٠، وفي الحركة ينقص هذا بقدر ما يزيد ذاك
struct BarWeight: VectorArithmetic {
    /// الأبوابُ بترتيبها، وآخرُها البحث
    private var v: SIMD8<Double> = .zero

    private init(_ v: SIMD8<Double>) { self.v = v }
    init(at: Int, find: Bool) {
        if (0..<7).contains(at) { v[at] = 1 }
        v[7] = find ? 1 : 0
    }

    subscript(door: Int) -> Double { v[door] }
    var find: Double { v[7] }

    static var zero: BarWeight { BarWeight(.zero) }
    static func + (a: BarWeight, b: BarWeight) -> BarWeight { BarWeight(a.v + b.v) }
    static func - (a: BarWeight, b: BarWeight) -> BarWeight { BarWeight(a.v - b.v) }
    mutating func scale(by k: Double) { v *= k }
    var magnitudeSquared: Double { (v * v).sum() }
}

/// مقاساتُ الشريط في لحظةٍ من حركته، كلُّها من ‎weight‎ وحدَه فلا يسبق شيءٌ شيئًا: الأبوابُ تقتسم العرضَ كاملًا في كلّ لحظة،
/// والاسمُ لا يُرى منه إلا ما وسعه بابُه، والعدسةُ لا تظهر حتّى يتّسع لها — فلا يركب شيءٌ على شيء
struct BarPlan {
    /// حشوُ الشريط من جانبيه، وارتفاعُ الأبواب، وقدُّ صندوق الأيقونة، وأين تقف في المختار، وأين يبدأ الاسمُ بعدها
    static let inset: CGFloat = 7, tall: CGFloat = 44, box: CGFloat = 26, lead: CGFloat = 13, name: CGFloat = 47
    /// العدسةُ وما حولها في آخر بابها، وما يذوب من آخر الاسم إذا ضاق عليه بابُه
    static let lens: CGFloat = 40, melt: CGFloat = 10

    struct Door {
        var x: CGFloat = 0, width: CGFloat = 0
        /// أين أيقونتُه فيه، واسمُه بعدها أينما كانت، وكم وسعه
        var icon: CGFloat = 0, name: CGFloat = 0, room: CGFloat = 0
        /// ظهورُ الاسم والعدسة، وامتلاءُ الأيقونة وخطُّها الفارغ، والبابُ كلُّه (يغيب غيرُ المختار في البحث)
        var word = 0.0, lens = 0.0, full = 0.0, line = 1.0, seen = 1.0
        fileprivate var mid: CGFloat { x + width / 2 }
    }

    private(set) var doors: [Door] = []
    /// لوحُ المختار
    private(set) var pill: (x: CGFloat, width: CGFloat) = (0, 0)
    /// كم صارت العدسةُ ‎✕‎
    let cross: Double

    init(width w: CGFloat, words: [CGFloat], finds: [Bool], weight: BarWeight) {
        let find = Self.unit(weight.find)
        cross = Self.part(find, 0.3, 0.75)
        // المختارُ يتّسع لأيقونته واسمه (والعدسةُ في بابها)، والباقون يقتسمون ما بقي
        let on = words.indices.map { Self.unit(weight[$0]) }
        let open = words.indices.map { min(w, Self.name + words[$0] + (finds[$0] ? 52 : 17)) }
        var sum = 0.0, taken: CGFloat = 0
        for i in words.indices { sum += on[i]; taken += open[i] * CGFloat(on[i]) }
        guard sum > 0.001 else { return }
        let others = CGFloat(Double(words.count) - sum)
        let rest: CGFloat = others > 0.001 ? max(0, (w - taken) / others) : 0

        var x: CGFloat = 0
        for i in words.indices {
            let k = CGFloat(on[i])
            var d = Door(x: x, width: open[i] * k + rest * (1 - k))
            d.icon = Self.lead * k + (d.width - Self.box) / 2 * (1 - k)
            // اسمُ الخارج يغيب قبل أن يضيق بابُه، واسمُ القادم يظهر بعد أن يتّسع
            d.word = Self.part(on[i], 0.5, 0.95) * (1 - Self.part(find, 0, 0.35))
            d.lens = Self.part(on[i], 0.55, 1)
            d.full = Self.part(on[i], 0.1, 0.75)
            d.line = 1 - Self.part(on[i], 0.5, 0.95)
            d.seen = on[i] + (1 - on[i]) * (1 - Self.part(find, 0, 0.25))
            x += d.width; doors.append(d)
        }
        slide(w, on, sum: CGFloat(sum), full: taken)
        if find > 0 { spread(w, on, CGFloat(find)) }
        for i in doors.indices {
            doors[i].name = doors[i].icon + Self.name - Self.lead
            doors[i].room = max(0, doors[i].width - doors[i].name - (finds[i] ? Self.lens + 3 : 7))
        }
    }

    /// اللوحُ ينزلق من بابٍ إلى باب، ويمتدّ قليلًا وهو ماشٍ: طرفُه الأماميُّ يسبق والخلفيُّ يلحق
    private mutating func slide(_ w: CGFloat, _ on: [Double], sum: CGFloat, full: CGFloat) {
        var mid: CGFloat = 0, reach: CGFloat = 0
        for i in doors.indices {
            mid += doors[i].mid * CGFloat(on[i]) / sum
            for j in doors.indices where j > i { reach += CGFloat(on[i] * on[j]) * abs(doors[j].mid - doors[i].mid) }
        }
        let half: CGFloat = full / sum / 2 + reach * 0.2
        let a: CGFloat = max(0, mid - half), b: CGFloat = min(w, mid + half)
        pill = (a, max(0, b - a))
    }

    /// البحثُ يأخذ الشريطَ كلَّه: بابُه يتّسع، ومن على جانبيه يُدفعون إلى الخارج كما هم فلا ينضغطون
    private mutating func spread(_ w: CGFloat, _ on: [Double], _ find: CGFloat) {
        let was = doors
        for i in was.indices {
            var push: CGFloat = 0
            for s in was.indices {
                let gap: CGFloat = s == i || i < s ? -was[s].x : w - was[s].x - was[s].width
                push += gap * CGFloat(on[s])
            }
            doors[i].x += push * find
            doors[i].width += (w - was[i].width) * CGFloat(on[i]) * find
        }
        pill = (pill.x * (1 - find), pill.width + (w - pill.width) * find)
    }

    private static func unit(_ v: Double) -> Double { min(1, max(0, v)) }
    /// كم قُطع من ‎a‎ إلى ‎b‎، بلينٍ في طرفيه
    private static func part(_ v: Double, _ a: Double, _ b: Double) -> Double {
        let t = unit((v - a) / (b - a))
        return t * t * (3 - 2 * t)
    }
}
