import SwiftUI
import UIKit

/// ما يُرسم في الشريط: الأبوابُ وألوانُها. إذا تبدّل منه شيءٌ رُسمت صورُه من جديد
struct BarLook: Equatable {
    struct Face: Equatable {
        var icon: String, title: String
        var finds = false, person = false
        var badge = 0
    }
    var faces: [Face] = []
    var width: CGFloat = 0
    /// حبرُ العدسة، ولونُ المختار وغيرِه، ولوحُ المختار (في السكون وفي البحث)، وجوفُ العدسة، وطوقُ العدد
    var ink = Color.clear, lit = Color.clear, rest = Color.clear, well = Color.clear, ring = Color.clear
    var plate = 0.0, field = 0.0
    var rtl = false
    var scale: CGFloat = 2
    var type = DynamicTypeSize.large
    var photo: UIImage?
}

/// يُمسكه الشريطُ ليبدأ الحركةَ حالَ الضغطة، قبل أن تُبنى الصفحة
@MainActor
final class BarMover {
    fileprivate weak var stage: BarStageView?
    /// ما ضُغط ولم تلحقه الصفحةُ بعد
    fileprivate var asked: BarWeight?

    /// يمشي الآن إلى ما ضُغط، ثمّ تُبدَّل الصفحة (‎then‎): فلا ينتظر الشريطُ بناءها
    func go(_ w: BarWeight, then: @escaping @MainActor () -> Void) {
        asked = w
        stage?.go(w)
        CATransaction.flush()
        DispatchQueue.main.async {
            then()
            // وإن لم تصل إليه الصفحةُ (بُدِّلت إلى غيره) رجع يتبعها
            DispatchQueue.main.async { if self.asked == w { self.asked = nil } }
        }
    }
    func press(_ at: Int, _ down: Bool) { stage?.press(at, down) }
}

/// ما يتحرّك في الشريط: لوحُ المختار والأيقوناتُ والأسماءُ والعدسة. كلٌّ منها صورةٌ تُرسم مرّةً، وحركتُه تُحسب كاملةً من ‎BarPlan‎
/// وتُسلَّم لمنظومة العرض دفعةً واحدة، فتمشي على مهلها ولو انشغل التطبيقُ ببناء الصفحة التي فُتحت — كشريط أبل نفسِه
struct BarStage: UIViewRepresentable {
    let look: BarLook
    let at: Int
    let find: Bool
    let mover: BarMover

    func makeUIView(context: Context) -> BarStageView {
        let v = BarStageView(frame: .zero)
        v.isUserInteractionEnabled = false
        v.accessibilityElementsHidden = true
        return v
    }

    func updateUIView(_ v: BarStageView, context: Context) {
        let w = BarWeight(at: at, find: find)
        mover.stage = v
        v.dress(look)
        if let a = mover.asked {
            // الصفحةُ لم تلحق الشريطَ بعد: لا يُردّ إليها
            guard a == w else { return }
            mover.asked = nil
        }
        v.go(w)
    }
}

final class BarStageView: UIView {
    /// كم تأخذ الحركةُ إلى أن تكاد تستقرّ، وإلى أن تسكن
    private static let time = 0.42, life = 0.63

    private var look = BarLook()
    private var goal = BarWeight(at: 0, find: false)
    private var placed = false
    /// كلُّ ضغطةٍ فرقٌ يذوب على مهله فوق ما قبله: فمن غيّر رأيه في وسطها انعطف من مكانه
    private var runs: [(delta: BarWeight, start: CFTimeInterval)] = []
    /// متى حُسبت آخرُ لقطات
    private var filmed: CFTimeInterval = 0
    private let pill = CALayer()
    private var doors: [BarDoor] = []

    /// طبقةٌ وأين هي في لحظة. و‎scale‎ لما يكبر ويصغر وحدَه
    struct Pose { let layer: CALayer; var x: CGFloat, width: CGFloat; var alpha = 1.0; var scale: CGFloat? }

    override init(frame: CGRect) {
        super.init(frame: frame)
        pill.bounds.size.height = BarPlan.tall
        pill.position.y = BarPlan.tall / 2
        pill.cornerRadius = BarPlan.tall / 2
        layer.addSublayer(pill)
    }
    required init?(coder: NSCoder) { nil }

    func dress(_ l: BarLook) {
        guard l != look else { return }
        var same = look
        same.width = l.width
        // ما تبدّل إلا العرضُ (دارت الشاشة): الصورُ هي هي
        if same != l {
            let fresh = l.faces.map { BarDoor($0, l) }
            still {
                doors.forEach { $0.leave() }
                fresh.forEach { $0.join(layer) }
                pill.backgroundColor = UIColor(l.ink).cgColor
            }
            doors = fresh
        }
        look = l
        let now = CACurrentMediaTime()
        catchUp(now)
        if placed { runs.isEmpty ? settle() : play(now) }
    }

    func go(_ w: BarWeight) {
        guard placed else { placed = true; goal = w; settle(); return }
        guard w != goal else { return }
        let now = CACurrentMediaTime()
        catchUp(now)
        runs.append((w - goal, now))
        goal = w
        if UIAccessibility.isReduceMotionEnabled { runs = []; settle() } else { play(now) }
    }

    /// ما بدأ على الشاشة متأخّرًا قليلًا عمّا حُسب يُؤخَّر حسابُه بقدره، وما سكن يُترك
    private func catchUp(_ now: CFTimeInterval) {
        if filmed > 0, let a = pill.animation(forKey: "clock"), a.beginTime > filmed {
            for i in runs.indices { runs[i].start += a.beginTime - filmed }
            filmed = a.beginTime
        }
        runs.removeAll { now - $0.start > Self.life }
    }

    /// يصغر قليلًا حالَ اللمس ويرجع
    func press(_ i: Int, _ down: Bool) {
        guard doors.indices.contains(i) else { return }
        let l = doors[i].face, a = CABasicAnimation(keyPath: "transform.scale")
        a.fromValue = l.presentation()?.value(forKeyPath: "transform.scale") ?? (down ? 1 : 0.88)
        a.toValue = down ? 0.88 : 1
        a.duration = down ? 0.12 : 0.26
        a.timingFunction = CAMediaTimingFunction(name: .easeOut)
        still { l.transform = down ? CATransform3DMakeScale(0.88, 0.88, 1) : CATransform3DIdentity }
        l.add(a, forKey: "press")
    }

    // MARK: الحركة

    private func weight(_ t: CFTimeInterval) -> BarWeight {
        runs.reduce(goal) { $0 - $1.delta.scaled(by: 1 - Steady.eased(max(0, t - $1.start) / Self.time)) }
    }

    private func poses(_ w: BarWeight) -> [Pose] {
        let plan = BarPlan(width: look.width, words: doors.map(\.long), finds: look.faces.map(\.finds), weight: w)
        guard plan.doors.count == doors.count else { return [] }
        var out = [Pose(layer: pill, x: side(plan.pill.x, plan.pill.width), width: plan.pill.width, alpha: look.plate + (look.field - look.plate) * w.find)]
        for (d, p) in zip(doors, plan.doors) { out += d.poses(p, cross: plan.cross, side) }
        return out
    }
    /// من أوّل السطر إلى مكانه على الشاشة
    private func side(_ x: CGFloat, _ width: CGFloat) -> CGFloat { look.rtl ? look.width - x - width : x }

    private func still(_ change: () -> Void) {
        CATransaction.begin(); CATransaction.setDisableActions(true); change(); CATransaction.commit()
    }

    /// في مكانه بلا حركة، وعلى حدود النقاط فيبقى الكلامُ حادًّا
    private func settle() {
        still {
            for p in poses(goal) { rest(p); for k in ["x", "width", "alpha", "scale"] { p.layer.removeAnimation(forKey: k) } }
            pill.removeAnimation(forKey: "clock")
        }
    }
    private func rest(_ p: Pose) {
        let w = p.width, x = (p.x * look.scale).rounded() / look.scale
        p.layer.bounds.size.width = w
        p.layer.position.x = x + w / 2
        p.layer.opacity = Float(p.alpha)
        if let s = p.scale { p.layer.transform = CATransform3DMakeScale(s, s, 1) }
    }

    /// تُحسب لقطاتُها كلُّها من الآن إلى أن تسكن، وتُسلَّم
    private func play(_ now: CFTimeInterval) {
        let n = 42
        let film = (0...n).map { poses(weight(now + Self.life * Double($0) / Double(n))) }
        guard let last = film.last, !last.isEmpty else { return }
        still {
            for i in last.indices {
                rest(last[i])
                let l = last[i].layer
                // آخرُ لقطةٍ حيث ستقف
                move(l, "x", "position.x", film.dropLast().map { $0[i].x + $0[i].width / 2 } + [l.position.x])
                move(l, "width", "bounds.size.width", film.map { $0[i].width })
                move(l, "alpha", "opacity", film.map { CGFloat($0[i].alpha) })
                if last[i].scale != nil { move(l, "scale", "transform.scale", film.map { $0[i].scale ?? 1 }) }
            }
            let clock = CABasicAnimation(keyPath: "zPosition")
            clock.fromValue = 0; clock.toValue = 0; clock.duration = Self.life
            pill.add(clock, forKey: "clock")
            filmed = now
        }
    }
    private func move(_ l: CALayer, _ key: String, _ path: String, _ v: [CGFloat]) {
        guard let a = v.first, v.contains(where: { abs($0 - a) > 0.002 }) else { l.removeAnimation(forKey: key); return }
        let k = CAKeyframeAnimation(keyPath: path)
        k.values = v.map { NSNumber(value: Double($0)) }
        k.duration = Self.life
        l.add(k, forKey: key)
    }
}

/// طبقاتُ بابٍ واحد. الصورةُ تُرسم بلونيها، وبين اللونين يُخلط بظهور الثاني فوق الأوّل
@MainActor
private final class BarDoor {
    /// الأيقونةُ وما عليها: خطُّها بلون الساكن وبلون المختار، ومملوءتُها، وصورةُ صاحب الحساب وطوقُها، والعدد
    let face = CALayer()
    private let line = CALayer(), glow = CALayer(), full = CALayer()
    /// الاسمُ ونافذتُه التي يُرى منها، آخرُها يذوب
    private let gate = CALayer(), word = CALayer(), melt = CAGradientLayer()
    private var lens: CALayer?
    private let glass = CALayer(), cross = CALayer()
    private let person: Bool, photo: Bool, rtl: Bool
    /// عرضُ الاسم
    var long: CGFloat { word.bounds.width }
    /// قناعُ الاسم أطولُ من أيّ اسم: فيكفيه أن ينزاح
    private static let veil: CGFloat = 400

    init(_ f: BarLook.Face, _ l: BarLook) {
        person = f.person; photo = f.person && l.photo != nil; rtl = l.rtl
        let box = BarPlan.box, tall = BarPlan.tall
        face.bounds = CGRect(x: 0, y: 0, width: box, height: box)
        face.position = CGPoint(x: 0, y: tall / 2)
        func put(_ c: CALayer, in host: CALayer, _ img: UIImage?, _ r: CGRect) {
            c.contents = img?.cgImage; c.contentsScale = l.scale; c.frame = r
            host.addSublayer(c)
        }
        let whole = CGRect(x: 0, y: 0, width: box, height: box)
        func glyph(_ name: String, _ size: CGFloat, _ box: CGFloat, _ c: Color) -> UIImage? {
            Self.draw(GlyphIcon(name, size: size).frame(width: box, height: box).foregroundStyle(c), l)
        }
        if photo {
            put(line, in: face, l.photo, whole)
            line.cornerRadius = box / 2; line.masksToBounds = true
            glow.frame = whole.insetBy(dx: -2, dy: -2)
            glow.cornerRadius = box / 2 + 2; glow.borderWidth = 2; glow.borderColor = UIColor(l.lit).cgColor
            face.addSublayer(glow)
        } else {
            put(line, in: face, glyph(f.icon, 23, box, l.rest), whole)
            put(glow, in: face, glyph(f.icon, 23, box, l.lit), whole)
            if !f.person { put(full, in: face, glyph(f.icon + "-on", 23, box, l.lit), whole) }
        }
        if f.badge > 0, let img = Self.draw(CountPill(n: f.badge).background(Capsule().inset(by: -2).fill(l.ring)).padding(2), l) {
            // على كتف الأيقونة اليمين في اللغتين
            put(CALayer(), in: face, img, CGRect(x: box + 9 - img.size.width, y: -8, width: img.size.width, height: img.size.height))
        }

        gate.bounds = CGRect(x: 0, y: 0, width: 0, height: tall)
        gate.position = CGPoint(x: 0, y: tall / 2)
        if let img = Self.draw(BarWord(f.title).foregroundStyle(l.lit), l) {
            put(word, in: gate, img, CGRect(x: 0, y: ((tall - img.size.height) / 2 * l.scale).rounded() / l.scale, width: img.size.width, height: img.size.height))
        }
        melt.frame = CGRect(x: 0, y: 0, width: Self.veil, height: tall)
        let soft = NSNumber(value: Double(BarPlan.melt / Self.veil))
        let hard = UIColor.black.cgColor, none = UIColor.clear.cgColor
        melt.startPoint = CGPoint(x: rtl ? 0 : 1, y: 0.5); melt.endPoint = CGPoint(x: rtl ? 1 : 0, y: 0.5)
        melt.colors = [none, hard, hard]; melt.locations = [0, soft, 1]
        gate.mask = melt

        if f.finds {
            let c = CALayer(), side: CGFloat = 36
            c.bounds = CGRect(x: 0, y: 0, width: side, height: side); c.position = CGPoint(x: 0, y: tall / 2)
            c.cornerRadius = side / 2; c.backgroundColor = UIColor(l.well).cgColor
            put(glass, in: c, glyph("nav-lens", 20, side, l.ink), c.bounds)
            put(cross, in: c, glyph("nav-x", 16, side, l.ink), c.bounds)
            lens = c
        }
    }

    func join(_ host: CALayer) { host.addSublayer(face); host.addSublayer(gate); if let lens { host.addSublayer(lens) } }
    func leave() { face.removeFromSuperlayer(); gate.removeFromSuperlayer(); lens?.removeFromSuperlayer() }

    func poses(_ d: BarPlan.Door, cross k: Double, _ side: (CGFloat, CGFloat) -> CGFloat) -> [BarStageView.Pose] {
        let box = BarPlan.box
        var out: [BarStageView.Pose] = [
            .init(layer: face, x: side(d.x + d.icon, box), width: box, alpha: d.seen),
            .init(layer: line, x: 0, width: box, alpha: person ? 1 : d.line),
            .init(layer: glow, x: photo ? -2 : 0, width: photo ? box + 4 : box, alpha: person ? d.full : d.line * d.full),
            .init(layer: gate, x: side(d.x + d.name, d.room), width: d.room, alpha: d.word * d.seen),
            // من اليمين يبدأ الاسمُ من طرف النافذة الأيمن، ومن اليسار ينزاح القناع
            .init(layer: word, x: rtl ? d.room - word.bounds.width : 0, width: word.bounds.width),
            .init(layer: melt, x: rtl ? 0 : d.room - Self.veil, width: Self.veil),
        ]
        if !person { out.append(.init(layer: full, x: 0, width: box, alpha: d.full)) }
        if let lens {
            let w: CGFloat = 36
            out.append(.init(layer: lens, x: side(d.x + d.width - BarPlan.lens, w), width: w, alpha: d.lens, scale: 0.6 + 0.4 * CGFloat(d.lens)))
            out.append(.init(layer: glass, x: 0, width: w, alpha: 1 - k, scale: 1 - 0.3 * CGFloat(k)))
            out.append(.init(layer: cross, x: 0, width: w, alpha: k, scale: 0.7 + 0.3 * CGFloat(k)))
        }
        return out
    }

    private static func draw<V: View>(_ v: V, _ l: BarLook) -> UIImage? {
        let r = ImageRenderer(content: v.environment(\.layoutDirection, l.rtl ? .rightToLeft : .leftToRight).dynamicTypeSize(l.type))
        r.scale = l.scale
        return r.uiImage
    }
}

/// اسمُ الباب
struct BarWord: View {
    let title: String
    init(_ title: String) { self.title = title }
    var body: some View { Text(title).font(.postText(size: 16, weight: .semibold)).lineLimit(1).fixedSize() }
}
