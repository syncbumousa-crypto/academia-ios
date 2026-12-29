import SwiftUI
import UIKit
import JavaScriptCore

/// شجرةٌ من البستان: نوعُها ومرحلتُها من ١ إلى ١٠
struct GardenTree: Hashable, Sendable {
    let kind: String
    let stage: Int
}

/// أشجارُ البستان بمولّد الموقع نفسِه (‎platform/bustan-flora.js‎ كما هو في الموارد): يُشغَّل هنا بلا متصفّح وتُسجَّل أوامرُ رسمه،
/// ثمّ تُرسم بها الصورةُ بالمقاس المطلوب — فالشجرةُ هنا هي شجرةُ الموقع
actor Flora {
    static let shared = Flora()

    private var engine: JSContext?
    private var shots: [String: Shot] = [:]
    /// الصورةُ وأين جذعُها من يسارها
    struct Shot { let image: UIImage; let trunk: CGFloat }

    /// ‎tall‎: كم يبلغ المكتملُ (المرحلةُ العاشرة) من نقاط الشاشة. والصورةُ تقف على أسفلها
    func image(_ t: GardenTree, tall: CGFloat, scale: CGFloat) -> Shot? {
        let key = "\(t.kind)|\(t.stage)|\(Int(tall))|\(Int(scale))"
        if let hit = shots[key] { return hit }
        guard let js = context(), let r = js.objectForKeyedSubscript("shot")?.call(withArguments: [t.kind, t.stage]), r.isObject,
              let colors = r.forProperty("c")?.toArray() as? [String], let list = r.forProperty("n") else { return nil }
        let n = numbers(js, list)
        guard !n.isEmpty else { return nil }
        let k = tall / 250 * CGFloat(r.forProperty("mul")?.toDouble() ?? 1)
        let w = CGFloat(r.forProperty("w")?.toDouble() ?? 0), h = CGFloat(r.forProperty("h")?.toDouble() ?? 0), x = CGFloat(r.forProperty("x")?.toDouble() ?? 0)
        guard w > 0, h > 0 else { return nil }
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        format.opaque = false
        let img = UIGraphicsImageRenderer(size: CGSize(width: w * k, height: h * k), format: format).image { c in
            // الجذعُ عند س=٠ والأرضُ عند ص=٠، وص لفوق
            c.cgContext.translateBy(x: x * k, y: h * k)
            c.cgContext.scaleBy(x: k, y: -k)
            Self.draw(n, colors, c.cgContext)
        }
        let shot = Shot(image: img, trunk: x * k)
        shots[key] = shot
        return shot
    }

    private func context() -> JSContext? {
        if let engine { return engine }
        guard let u = Bundle.app.url(forResource: "bustan-flora", withExtension: "js"), let src = try? String(contentsOf: u, encoding: .utf8), let js = JSContext() else { return nil }
        js.evaluateScript(Self.recorder)
        js.evaluateScript(src)
        js.evaluateScript(Self.shot)
        guard js.objectForKeyedSubscript("shot")?.isObject == true else { return nil }
        engine = js
        return js
    }

    private func numbers(_ js: JSContext, _ v: JSValue) -> [Float] {
        let c = js.jsGlobalContextRef
        let count = JSObjectGetTypedArrayLength(c, v.jsValueRef, nil)
        guard count > 0, let p = JSObjectGetTypedArrayBytesPtr(c, v.jsValueRef, nil) else { return [] }
        return Array(UnsafeBufferPointer(start: p.assumingMemoryBound(to: Float.self), count: count))
    }

    /// لكلّ عمليّة: نوعُها (٠ تعبئة · ١ خطّ) وشفافيّتُها وسمكُها وعددُ أرقام مسارها، ثمّ المسار
    private static func draw(_ n: [Float], _ colors: [String], _ c: CGContext) {
        c.setLineCap(.round)
        c.setLineJoin(.round)
        var i = 0, op = 0
        while i + 4 <= n.count, op < colors.count {
            let line = n[i] == 1, alpha = CGFloat(n[i + 1]), width = CGFloat(n[i + 2]), end = i + 4 + Int(n[i + 3])
            guard end <= n.count else { return }
            let path = trace(n, i + 4, end)
            let color = tint(colors[op])
            c.setAlpha(alpha)
            c.addPath(path)
            if line { c.setStrokeColor(color); c.setLineWidth(width); c.strokePath() } else { c.setFillColor(color); c.fillPath() }
            i = end
            op += 1
        }
    }

    private static func trace(_ n: [Float], _ from: Int, _ end: Int) -> CGPath {
        let p = CGMutablePath()
        var i = from
        func v(_ k: Int) -> CGFloat { CGFloat(n[i + k]) }
        func at(_ k: Int) -> CGPoint { CGPoint(x: v(k), y: v(k + 1)) }
        while i < end {
            switch Int(n[i]) {
            case 0: p.move(to: at(1)); i += 3
            case 1: p.addLine(to: at(1)); i += 3
            case 2: p.addQuadCurve(to: at(3), control: at(1)); i += 5
            case 3: p.addCurve(to: at(5), control1: at(1), control2: at(3)); i += 7
            case 4:
                let t = CGAffineTransform(translationX: v(1), y: v(2)).rotated(by: v(5)).scaledBy(x: v(3), y: v(4))
                p.addArc(center: .zero, radius: 1, startAngle: v(6), endAngle: v(7), clockwise: n[i + 8] == 1, transform: t)
                i += 9
            default: p.closeSubpath(); i += 1
            }
        }
        return p
    }

    /// ‎#rrggbb‎ أو ‎rgba(r,g,b,a)‎
    private static func tint(_ s: String) -> CGColor {
        if s.hasPrefix("#"), let h = UInt32(s.dropFirst(), radix: 16) {
            let r = CGFloat((h >> 16) & 255) / 255, g = CGFloat((h >> 8) & 255) / 255, b = CGFloat(h & 255) / 255
            return CGColor(srgbRed: r, green: g, blue: b, alpha: 1)
        }
        let p = s.split(whereSeparator: { !"0123456789.".contains($0) }).compactMap { Double($0) }
        guard p.count >= 3 else { return CGColor(gray: 0, alpha: 0) }
        return CGColor(srgbRed: CGFloat(p[0] / 255), green: CGFloat(p[1] / 255), blue: CGFloat(p[2] / 255), alpha: CGFloat(p.count > 3 ? p[3] : 1))
    }

    /// مسارُ المتصفّح (‎Path2D‎) يكتب أوامرَه أرقامًا بدل أن يرسم
    private static let recorder = """
    var self = this;
    class Path2D { constructor() { this.a = [] }
      moveTo(x, y) { this.a.push(0, x, y) } lineTo(x, y) { this.a.push(1, x, y) } closePath() { this.a.push(5) }
      quadraticCurveTo(a, b, x, y) { this.a.push(2, a, b, x, y) } bezierCurveTo(a, b, c, d, x, y) { this.a.push(3, a, b, c, d, x, y) }
      arc(x, y, r, s, e, w) { this.a.push(4, x, y, r, r, 0, s, e, w ? 1 : 0) } ellipse(x, y, p, q, o, s, e, w) { this.a.push(4, x, y, p, q, o, s, e, w ? 1 : 0) } }
    self.Path2D = Path2D;
    """
    private static let shot = """
    function shot(k, s) { const m = self.BstFlora.make(k, s), n = [], c = [];
      for (const o of m.art.o) { n.push(o[0], o[3], o[4] || 0, o[2].a.length); c.push(o[1]); for (const v of o[2].a) n.push(v) }
      return { w: m.w, h: m.h, x: m.x, mul: self.BstFlora.mul(k, s), c: c, n: new Float32Array(n) } }
    """
}
