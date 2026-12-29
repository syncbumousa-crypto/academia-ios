import SwiftUI
import QuartzCore

// MARK: - الكتاب ثلاثيّ الأبعاد (كـ`.bk` في الموقع: «الميلان الكلاسيكي»)
//
// ثلاثة سطوح في فضاءٍ واحد، يُسقَط كلٌّ منها بمصفوفةٍ كاملة (لا تقريب ولا التواء):
//   الغلاف الخلفي (عمق −t) · كتلة الصفحات على جهة الفتح · الوجه.
// عربي: الكعب يمين، والصفحات يسار، والكتاب يميل فيُقبل يسارُه ويُدبر يمينُه — فتُرى الصفحات.
// English: مرآته تمامًا. والهندسة كلّها تُحسب بإحداثيّاتٍ يساريّةٍ ثابتة،
// فلا يقلبها اتّجاه الواجهة من تحتنا.

/// شارة النشاط على ركن الغلاف (أعلى اليمين في اللغتين، كالموقع)
enum BookActivity: Equatable {
    case lecture, lab
    var label: L10n.Pair { self == .lab ? .init("معمل", "Lab") : .init("محاضرة", "Lecture") }
    var symbol: String { self == .lab ? "flask" : "display" }
}

private struct BookGeometry {
    let w: CGFloat, h: CGFloat, t: CGFloat
    let tilt: Double          // درجات
    let rtl: Bool

    private var d: CGFloat { h * Live.num("book.perspective", 4.8) }

    /// الدوران حول محور الكتاب الرأسي ثم المنظور، حول مركزه
    private var world: CATransform3D {
        let a = CGFloat(tilt * .pi / 180) * (rtl ? 1 : -1)
        let c = cos(a), s = sin(a)
        var r = CATransform3DIdentity
        // x' = c·x + s·z ، z' = −s·x + c·z  (موجبٌ: يُقبل اليسار ويُدبر اليمين)
        r.m11 = c; r.m31 = s
        r.m13 = -s; r.m33 = c
        var p = CATransform3DIdentity
        p.m34 = -1 / d
        let toC = CATransform3DMakeTranslation(-w / 2, -h / 2, 0)
        let back = CATransform3DMakeTranslation(w / 2, h / 2, 0)
        return CATransform3DConcat(CATransform3DConcat(CATransform3DConcat(toC, r), p), back)
    }

    var front: ProjectionTransform { ProjectionTransform(world) }

    var backCover: ProjectionTransform {
        ProjectionTransform(CATransform3DConcat(CATransform3DMakeTranslation(0, 0, -t), world))
    }

    /// سطح الصفحات: مستطيلٌ t×(h−2) يُطوى إلى مستوى حافّة الفتح
    var pages: ProjectionTransform {
        var m = CATransform3DIdentity
        m.m11 = 0; m.m22 = 1; m.m33 = 0; m.m42 = 1
        if rtl {        // حافّة الفتح يسارًا (x = 0): u=t عند الوجه، u=0 عند الظهر
            m.m41 = 0; m.m13 = 1; m.m43 = -t
        } else {        // يمينًا (x = w): u=0 عند الوجه، u=t عند الظهر
            m.m41 = w; m.m13 = -1; m.m43 = 0
        }
        return ProjectionTransform(CATransform3DConcat(m, world))
    }
}

struct BookCover: View {
    @Environment(\.theme) private var theme
    @Environment(\.layoutDirection) private var dir
    let course: Course
    var imageURL: URL?
    var width: CGFloat = 110
    var tilt: Double = Live.dbl("book.tilt", 26)
    /// قائمة الأغلفة لم تصل بعد (كـ`bk--wait`) — الكتاب شبحٌ يتنفّس حتى تُعرف
    var loading = false
    var activity: BookActivity? = nil

    @State private var imgIn = false
    @State private var imgFailed = false

    private var kind: BadgeKind? { course.badgeKind }
    /// شبحٌ ما دام غلافه المصوَّر لم يكتمل (كـ`bk--imgwait`)؛ وإن سقط عاد المرسوم
    private var ghost: Bool { kind == nil && (loading || (imageURL != nil && !imgIn && !imgFailed)) }
    private var ghostColor: Color {
        let c = theme.isDark ? Color(red: 127/255, green: 192/255, blue: 199/255) : Color(red: 44/255, green: 94/255, blue: 101/255)
        return c.opacity(theme.isDark ? 0.2 : 0.22)
    }

    /// ما يخفت إليه الشبح في نفَسه
    private var ghostLow: Double { theme.isDark ? 0.3 : 0.36 }

    /// ‎k‎ = مقياس الموقع: كتابه بقامة ‎150‎
    private var h: CGFloat { kind == nil ? width / 0.7 : width / 0.68 }
    private var k: CGFloat { h / 150 }
    private var t: CGFloat { kind == nil ? max(4, width * Live.num("book.thickness", 0.12)) : 5 * k }
    private var r: CGFloat { kind == nil ? max(1.5, 3 * k) : 11 * k }

    var body: some View {
        let rtl = dir == .rightToLeft
        let g = BookGeometry(w: width, h: h, t: t, tilt: tilt, rtl: rtl)
        let edge = kind.map { BadgeStyle($0, dark: theme.isDark).edge }
        ZStack(alignment: .topLeading) {
            if tilt != 0 {
                // الغلاف الخلفي
                UnevenRoundedRectangle(cornerRadii: corners(rtl: !rtl), style: .continuous)
                    .fill(ghost ? ghostColor : (edge ?? Color(hex: 0x10242b)))
                    .modifier(Breath(on: ghost, low: ghostLow))
                    .mask { if kind != nil { BadgeHole().fill(style: FillStyle(eoFill: true)) } else { Rectangle() } }
                    .frame(width: width, height: h)
                    .projectionEffect(g.backCover)
                // كتلة الصفحات (وللبطاقة حافّةٌ بلون ظهرها)
                Group {
                    if ghost { Rectangle().fill(ghostColor).modifier(Breath(on: true, low: ghostLow)) }
                    else if let edge { Rectangle().fill(edge) }
                    else { pagesFill(rtl: rtl) }
                }
                .frame(width: t, height: kind == nil ? h - 2 : h - 22 * k)
                .offset(y: kind == nil ? 0 : 10 * k)
                .projectionEffect(g.pages)
            }
            ZStack(alignment: .top) {
                face(rtl: rtl)
                    .frame(width: width, height: h)
                    .clipShape(UnevenRoundedRectangle(cornerRadii: corners(rtl: rtl), style: .continuous))
                    .mask { if kind != nil { BadgeHole().fill(style: FillStyle(eoFill: true)) } else { Rectangle() } }
                if kind != nil { BadgeClip(k: k).offset(y: -15 * k) }
            }
            .frame(width: width, height: h, alignment: .top)
            .projectionEffect(g.front)
        }
        .frame(width: width, height: h, alignment: .topLeading)
        .environment(\.layoutDirection, .leftToRight)      // الهندسة يساريّةٌ ثابتة
        .shadow(color: .black.opacity(ghost ? 0 : (theme.isDark ? 0.5 : 0.3)), radius: width * 0.1, x: 0, y: width * 0.08)
        // الكتاب يُرسم مرّةً صورةً واحدة مصقولة الحوافّ، ثمّ تُحرَّك الصورة كما هي:
        // كان الإسقاطُ يُعاد مع كلّ إطارٍ من الطفو عند موضعٍ كسريّ جديد، فترتجف حوافّه كالسراب
        .padding(width * 0.35)
        .drawingGroup()
        .padding(-width * 0.35)
        .onChange(of: imageURL) { _, _ in imgIn = false; imgFailed = false }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(course.displayName)\(activity.map { " · " + $0.label.now } ?? "")")
    }

    /// زوايا جهة الفتح مدوّرة، وجهة الكعب شبه حادّة (والبطاقة مدوّرةٌ كلّها)
    private func corners(rtl: Bool) -> RectangleCornerRadii {
        if kind != nil { return .init(topLeading: r, bottomLeading: r, bottomTrailing: r, topTrailing: r) }
        return rtl ? .init(topLeading: r, bottomLeading: r, bottomTrailing: 1, topTrailing: 1)
                   : .init(topLeading: 1, bottomLeading: 1, bottomTrailing: r, topTrailing: r)
    }

    private func pagesFill(rtl: Bool) -> some View {
        LinearGradient(stops: [
            .init(color: Color(hex: 0xe3ddcd), location: 0), .init(color: Color(hex: 0xf6f2e7), location: 0.12),
            .init(color: Color(hex: 0xe7e1d1), location: 0.25), .init(color: Color(hex: 0xf6f2e7), location: 0.38),
            .init(color: Color(hex: 0xe7e1d1), location: 0.5), .init(color: Color(hex: 0xf6f2e7), location: 0.63),
            .init(color: Color(hex: 0xe7e1d1), location: 0.75), .init(color: Color(hex: 0xf4efe3), location: 0.88),
            .init(color: Color(hex: 0xe3ddcd), location: 1)], startPoint: .leading, endPoint: .trailing)
    }

    @ViewBuilder private func face(rtl: Bool) -> some View {
        ZStack {
            if let kind { BadgeFace(course: course, kind: kind, k: k, dark: theme.isDark) }
            else if ghost {
                // الشبح: لونٌ باهتٌ يخفّ ويقوى، لا كتابةَ عليه، وحلقةٌ صغيرةٌ تدور في وسطه
                ghostColor.modifier(Breath(on: true, low: ghostLow))
                GhostRing(size: 16 * k, isDark: theme.isDark)
            } else {
                DrawnFace(course: course, k: k)
            }
            if let imageURL, kind == nil {
                AsyncImage(url: imageURL) { phase in
                    switch phase {
                    // لا تُرى الصورة وهي تصل: تظهر دفعةً حين تكتمل، بتلاشٍ قصير
                    case .success(let img):
                        img.resizable().aspectRatio(contentMode: .fill)
                            .opacity(imgIn ? 1 : 0)
                            .onAppear { withAnimation(.easeOut(duration: 0.22)) { imgIn = true } }
                    case .failure: Color.clear.onAppear { imgFailed = true }
                    default: Color.clear
                    }
                }
                .frame(width: width, height: h)
            }
            if let activity, !ghost { BookRibbon(activity: activity, bookWidth: width) }
        }
    }
}

/// الغلاف المرسوم للمواد بلا صورة (كـ`.bk--ph .bkface`): بتروليّ الهويّة لكلّ المواد،
/// اسم القسم فوق ورقم المادة تحته بخطّ KFUPM Display، وإطارٌ داخليّ رقيق
private struct DrawnFace: View {
    let course: Course
    let k: CGFloat
    var body: some View {
        let ar = L10n.current == .ar
        ZStack {
            LinearGradient(colors: [Color(hex: 0x3a6f76), Color(hex: 0x22454b)], startPoint: UnitPoint(x: 0.25, y: 0), endPoint: UnitPoint(x: 0.75, y: 1))
            VStack(spacing: 4 * k) {
                Text(course.deptLabel)
                    .font(.custom("KFUPM-Bold", size: (ar ? 14 : 15) * k))
                    .tracking(ar ? 0 : 0.75 * k)
                    .lineSpacing(ar ? 2 * k : 0)
                    .multilineTextAlignment(.center)
                    .opacity(0.9)
                    .environment(\.layoutDirection, ar ? .rightToLeft : .leftToRight)
                Text(course.number)
                    .font(.custom("KFUPM-Bold", size: 27 * k))
            }
            .foregroundStyle(Color(hex: 0xeef3f3))
            .padding(8 * k)
        }
        .overlay(Rectangle().strokeBorder(.white.opacity(0.06), lineWidth: 1))
    }
}

/// ألوان بطاقة الموظّف (كـ`.bk--b-s · c · g`)
private struct BadgeStyle {
    var body: [Color], band: Color, edge: Color, num: Color, sub: Color, wm: Color, wmOpacity: Double, ring: Color?
    init(_ kind: BadgeKind, dark: Bool) {
        switch kind {
        case .summer:
            body = [Color(hex: 0x3a6f76), Color(hex: 0x22454b)]; band = dark ? Color(hex: 0xe1c172) : Color(hex: 0x1c3f45)
            edge = Color(hex: 0x10242b); num = Color(hex: 0xe1c172); sub = Color(hex: 0xeef3f3); wm = Color(hex: 0xe1c172)
            wmOpacity = dark ? 0.16 : 0.14; ring = dark ? nil : Color(red: 225/255, green: 193/255, blue: 114/255).opacity(0.65)
        case .coop:
            body = [Color(hex: 0x3a6f76), Color(hex: 0x22454b)]; band = dark ? Color(hex: 0xcfd8dc) : Color(hex: 0x1c3f45)
            edge = Color(hex: 0x10242b); num = Color(hex: 0xcfd8dc); sub = Color(hex: 0xeef3f3); wm = Color(hex: 0xcfd8dc)
            wmOpacity = dark ? 0.16 : 0.14; ring = dark ? nil : Color(red: 207/255, green: 216/255, blue: 220/255).opacity(0.65)
        case .grad:
            body = [Color(hex: 0x2b2b2b), Color(hex: 0x0a0a0a)]; band = Color(hex: 0x0a0a0a)
            edge = .black; num = Color(hex: 0xe1c172); sub = Color(hex: 0xe1c172); wm = Color(hex: 0xc9a25c)
            wmOpacity = 0.26; ring = dark ? nil : Color(red: 201/255, green: 162/255, blue: 92/255).opacity(0.7)
        }
    }
}

/// وجه البطاقة: شريطٌ علويّ، وعلامةٌ مائيّة (شمس · كوكب · قبّعة تخرّج)، والقسم والرقم، ولمعةٌ للتخرّج
private struct BadgeFace: View {
    let course: Course
    let kind: BadgeKind
    let k: CGFloat
    let dark: Bool
    var body: some View {
        let st = BadgeStyle(kind, dark: dark)
        let ar = L10n.current == .ar
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            ZStack(alignment: .topLeading) {
                LinearGradient(colors: st.body, startPoint: UnitPoint(x: 0.25, y: 0), endPoint: UnitPoint(x: 0.75, y: 1))
                Rectangle().fill(st.band).frame(width: w, height: h * 0.24)
                BadgeMark(kind: kind)
                    .fill(st.wm, style: FillStyle(eoFill: false))
                    .opacity(st.wmOpacity)
                    .frame(width: w * wmWidth, height: w * wmWidth)
                    .offset(x: w * wmLeft, y: wmTop(w: w, h: h))
                if kind == .grad {
                    LinearGradient(stops: [.init(color: .clear, location: 0.30), .init(color: Color(red: 1, green: 236/255, blue: 170/255).opacity(0.16), location: 0.46),
                                           .init(color: .white.opacity(0.06), location: 0.49), .init(color: .clear, location: 0.64)],
                                   startPoint: UnitPoint(x: 0, y: 0.2), endPoint: UnitPoint(x: 1, y: 0.8))
                        .mask(LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.38), .init(color: .clear, location: 0.62)],
                                             startPoint: .bottom, endPoint: .top))
                }
                VStack(spacing: 4 * k) {
                    Text(course.deptLabel)
                        .font(.custom("KFUPM-Bold", size: (ar ? 14 : 15) * k))
                        .multilineTextAlignment(.center)
                        .foregroundStyle(st.sub)
                        .environment(\.layoutDirection, ar ? .rightToLeft : .leftToRight)
                    Text(course.number).font(.custom("KFUPM-Bold", size: 27 * k)).foregroundStyle(st.num)
                }
                .padding(.horizontal, 8 * k)
                // في وسط ما تحت الترويسة عموديًّا، لا في وسط البطاقة كلّها
                .frame(width: w, height: h * 0.76)
                .offset(y: h * 0.24)
                if let ring = st.ring {
                    RoundedRectangle(cornerRadius: 11 * k, style: .continuous).strokeBorder(ring, lineWidth: 1.5)
                }
            }
        }
    }
    private var wmWidth: CGFloat { kind == .summer ? 0.86 : (kind == .coop ? 1.0 : 0.92) }
    private var wmLeft: CGFloat { kind == .summer ? -0.43 : (kind == .coop ? -0.64 : -0.46) }
    private func wmTop(w: CGFloat, h: CGFloat) -> CGFloat {
        switch kind {
        case .summer: return h * 0.33
        case .coop: return h * 0.28
        case .grad: return h * 0.94 - w * 0.552   // ‎bottom: 6%‎ (الرسم يشغل أعلى ‎60%‎ من مربّعه تقريبًا: ‎0.92 × 0.6‎)
        }
    }
}

/// علامات البطاقة المائيّة بإحداثيّات ‎100×100‎ كالموقع
private struct BadgeMark: Shape {
    let kind: BadgeKind
    func path(in rect: CGRect) -> Path {
        let s = rect.width / 100
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rect.minX + x * s, y: rect.minY + y * s) }
        var path = Path()
        switch kind {
        case .summer:
            path.addEllipse(in: CGRect(origin: p(31, 31), size: CGSize(width: 38 * s, height: 38 * s)))
            for i in 0..<8 {
                let a = Double(i) * .pi / 4
                var ray = Path()
                ray.move(to: p(50 + cos(a) * 32, 50 + sin(a) * 32)); ray.addLine(to: p(50 + cos(a) * 40, 50 + sin(a) * 40))
                path.addPath(ray.strokedPath(StrokeStyle(lineWidth: 12 * s, lineCap: .round)))
            }
        case .coop:
            path.addEllipse(in: CGRect(origin: p(23, 23), size: CGSize(width: 54 * s, height: 54 * s)))
            var ring = Path()
            ring.addEllipse(in: CGRect(origin: p(4, 37), size: CGSize(width: 92 * s, height: 26 * s)))
            let rot = CGAffineTransform(translationX: -p(50, 50).x, y: -p(50, 50).y)
                .concatenating(CGAffineTransform(rotationAngle: -22 * .pi / 180))
                .concatenating(CGAffineTransform(translationX: p(50, 50).x, y: p(50, 50).y))
            path.addPath(ring.strokedPath(StrokeStyle(lineWidth: 7 * s, lineCap: .round)).applying(rot))
        case .grad:
            path.move(to: p(50, 24)); path.addLine(to: p(92, 42)); path.addLine(to: p(50, 60)); path.addLine(to: p(8, 42)); path.closeSubpath()
            var tassel = Path()
            tassel.move(to: p(50, 42)); tassel.addLine(to: p(82, 50)); tassel.addLine(to: p(82, 68))
            path.addPath(tassel.strokedPath(StrokeStyle(lineWidth: 4 * s, lineCap: .round)))
            path.addEllipse(in: CGRect(origin: p(77, 67), size: CGSize(width: 10 * s, height: 10 * s)))
        }
        return path
    }
}

/// ثقب المشبك في أعلى البطاقة: يُرى ما خلفها من خلاله (‎27…41 × 6.7…11.4‎ من ‎68×100‎)
private struct BadgeHole: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path(rect)
        let sx = rect.width / 68, sy = rect.height / 100
        p.addRoundedRect(in: CGRect(x: 24.65 * sx, y: 6.7 * sy, width: 18.7 * sx, height: 4.7 * sy),
                         cornerSize: CGSize(width: 2.35 * sy, height: 2.35 * sy))
        return p
    }
}

/// المشبك المعدنيّ فوق البطاقة
private struct BadgeClip: View {
    let k: CGFloat
    var body: some View {
        ZStack(alignment: .top) {
            UnevenRoundedRectangle(cornerRadii: .init(topLeading: 8 * k, bottomLeading: 0, bottomTrailing: 0, topTrailing: 8 * k))
                .stroke(Color(hex: 0xb4b2a9), lineWidth: 3.5 * k)
                .frame(width: 16 * k - 3.5 * k, height: 26 * k)
                .mask(Rectangle().frame(width: 20 * k, height: 26 * k).offset(y: -1.75 * k))
            RoundedRectangle(cornerRadius: 3 * k).fill(Color(hex: 0x888780))
                .frame(width: 34 * k, height: 9 * k)
                .offset(y: -9 * k)
        }
        .frame(width: 34 * k, height: 26 * k, alignment: .top)
        .allowsHitTesting(false)
    }
}

// الميل يُستكمل بين قيمتيه في الانتقال (اعتدال البطل وعودة المغادر)
extension BookCover: Animatable {
    var animatableData: Double { get { tilt } set { tilt = newValue } }
}
extension BookBundle: Animatable {
    var animatableData: Double { get { tilt } set { tilt = newValue } }
}

/// الشريط الركني القطري: المحاضرة بتروليّ الهويّة، والمعمل أسودُ متدرّج — أيقونةٌ وكلمة
struct BookRibbon: View {
    let activity: BookActivity
    let bookWidth: CGFloat
    var body: some View {
        let s = bookWidth / 98
        HStack(spacing: 3 * s) {
            Image(systemName: activity.symbol).font(.system(size: 8 * s, weight: .bold))
            Text(activity.label.now).font(.plex(size: 8 * s, weight: .heavy))
        }
        .foregroundStyle(.white)
        .frame(width: 78 * s, height: 14 * s)
        .background {
            ZStack {
                if activity == .lab {
                    LinearGradient(colors: [Color(hex: 0x3a3a42), Color(hex: 0x131318), Color(hex: 0x060608)], startPoint: .topLeading, endPoint: .bottomTrailing)
                } else {
                    Color(hex: 0x2c5e65)
                }
                LinearGradient(stops: [.init(color: .black.opacity(0.3), location: 0), .init(color: .clear, location: 0.22),
                                       .init(color: .clear, location: 0.78), .init(color: .black.opacity(0.3), location: 1)],
                               startPoint: .leading, endPoint: .trailing)
            }
        }
        .shadow(color: .black.opacity(0.38), radius: 2 * s, y: 1 * s)
        .rotationEffect(.degrees(45))
        .position(x: bookWidth - 15 * s, y: 16 * s)
        .environment(\.layoutDirection, .leftToRight)
        .allowsHitTesting(false)
    }
}

/// مادةٌ لها معمل: حزمةُ كتابين — المحاضرة أمامًا يمينًا، والمعمل خلفها يسارًا (كإغلاق «التفتّح» في الموقع)
struct BookBundle: View {
    @Environment(\.layoutDirection) private var dir
    let course: Course
    var lectureURL: URL?
    var labURL: URL?
    var width: CGFloat
    var tilt: Double = Live.dbl("book.tilt", 26)
    /// التفتّح: ٠ مغلقة متراكبة ← ١ منفصلة معتدلة (كـ`--o` في الموقع)
    var open: Double = 0
    var loading = false
    /// المختار منهما؛ الآخر يبهت بقدر التفتّح (لا بهتان وهي مغلقة)
    var selected: BookActivity = .lecture
    /// نقرُ أحد الكتابين في الحزمة المتمركزة يختاره
    var onPick: ((BookActivity) -> Void)? = nil

    var body: some View {
        let s = width / 98
        let o = CGFloat(open)
        ZStack {
            BookCover(course: course, imageURL: labURL, width: width * (0.95 + 0.05 * o), tilt: tilt, loading: loading, activity: .lab)
                .environment(\.layoutDirection, dir)      // الكعب يمينًا بالعربي كسائر الكتب
                .modifier(Unpicked(amount: selected == .lab ? 0 : open))
                .rotationEffect(.degrees(-4 + 4 * open))
                .offset(x: (-6 - 68 * o) * s, y: (-2 + 2 * o) * s)
                .transaction { $0.animation = nil }      // التفتّح يتبع الموضع إطارًا بإطار — لا يُستكمل فيقفز
                .onTapGesture { onPick?(.lab) }
                .allowsHitTesting(onPick != nil)
            BookCover(course: course, imageURL: lectureURL, width: width, tilt: tilt, loading: loading, activity: .lecture)
                .environment(\.layoutDirection, dir)
                .modifier(Unpicked(amount: selected == .lecture ? 0 : open))
                .rotationEffect(.degrees(7 - 7 * open))
                .offset(x: (10 + 64 * o) * s, y: (5 - 5 * o) * s)
                .transaction { $0.animation = nil }
                .onTapGesture { onPick?(.lecture) }
                .allowsHitTesting(onPick != nil)
        }
        .environment(\.layoutDirection, .leftToRight)
        .frame(width: width + 30 * s, height: width / 0.7 + 8 * s)
    }
}

/// غير المختار في الحزمة: يبهت ويفقد شيئًا من لونه بقدر التفتّح (كـ`.cimg--book:not(.sel)`)
private struct Unpicked: ViewModifier {
    let amount: Double
    func body(content: Content) -> some View {
        content
            .grayscale(0.5 * amount)
            .brightness(-0.12 * amount)
            .opacity(1 - 0.6 * amount)
    }
}

// MARK: - الهيكل ريثما تُحمَّل الكتب

/// الحلقة الصغيرة الدائرة في وسط الشبح (كـ`bkGhostRing`)
struct GhostRing: View {
    let size: CGFloat
    let isDark: Bool
    @State private var spin = false
    var body: some View {
        let base = isDark ? Color(red: 127/255, green: 192/255, blue: 199/255) : Color(red: 44/255, green: 94/255, blue: 101/255)
        ZStack {
            Circle().stroke(base.opacity(isDark ? 0.2 : 0.22), lineWidth: 2)
            Circle().trim(from: 0, to: 0.25).stroke(base, style: StrokeStyle(lineWidth: 2, lineCap: .butt))
                .rotationEffect(.degrees(spin ? 360 : 0))
        }
        .frame(width: size, height: size)
        .endless(.linear(duration: 0.8).repeatForever(autoreverses: false), $spin)
    }
}

/// كتابٌ لم تُعرف مادّته بعد (القائمة لم تصل): الشبح نفسه بالهندسة نفسها
struct BookSkeleton: View {
    var width: CGFloat = 104
    var tilt: Double = Live.dbl("book.tilt", 26)
    var body: some View {
        BookCover(course: Course(code: " ", ar: ""), imageURL: nil, width: width, tilt: tilt, loading: true)
            .accessibilityHidden(true)
    }
}

/// صفٌّ هيكليّ للبكرة: كتابٌ مكبّر في الوسط وجيرانه يصغرون، وتحت كلٍّ سطرا اسمٍ هيكليّان
struct BookSkeletonReel: View {
    @Environment(\.theme) private var theme
    @Environment(\.layoutDirection) private var dir
    @Environment(\.horizontalSizeClass) private var hSize
    var body: some View {
        let k: Double = hSize == .compact ? Live.dbl("reel.compact", 0.8) : 1
        let w: CGFloat = Live.num("book.width", 104) * CGFloat(k)
        let gap: Double = Live.dbl("reel.gap", 160) * k * (dir == .rightToLeft ? -1 : 1)
        ZStack {
            // الأبعد أوّلًا، والبطلُ فوقها — في مواضع الكتب نفسها، فلا تقفز حين تصل
            ForEach([-2, 2, -1, 1, 0], id: \.self) { (d: Int) in
                let far: Double = Double(abs(d)) * 0.22
                BookSkeleton(width: w, tilt: d == 0 ? Live.dbl("reel.heroTilt", 9) : Live.dbl("book.tilt", 26))
                    .environment(\.layoutDirection, dir)
                    .scaleEffect(CGFloat(1.2 - far))
                    .offset(x: CGFloat(Double(d) * gap))
            }
        }
        .frame(maxWidth: .infinity)
        .environment(\.layoutDirection, .leftToRight)
        .frame(height: Live.num("reel.height", 296) * CGFloat(k))
        .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.12),
                                     .init(color: .black, location: 0.88), .init(color: .clear, location: 1)],
                             startPoint: .leading, endPoint: .trailing))
        .accessibilityLabel(L("تُحمَّل المواد…", "Loading courses…"))
    }
}

/// لمعةٌ تمرّ على الهيكل
struct Shimmer: ViewModifier {
    var active: Bool
    @State private var run = false
    @Environment(\.accessibilityReduceMotion) private var reduce

    func body(content: Content) -> some View {
        content.overlay {
            if active && !reduce {
                GeometryReader { g in
                    LinearGradient(colors: [.clear, .white.opacity(0.22), .clear], startPoint: .leading, endPoint: .trailing)
                        .frame(width: g.size.width * 0.6)
                        .rotationEffect(.degrees(18))
                        .offset(x: (run ? 1 : -1) * g.size.width * 1.6)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .allowsHitTesting(false)
                .endless(.linear(duration: 1.25).repeatForever(autoreverses: false), $run)
            }
        }
    }
}

extension View {
    func shimmer(active: Bool) -> some View { modifier(Shimmer(active: active)) }
}

// MARK: - البكرة (كـ`.book-reel` في نسخة الحاسب)
//
// مسرحٌ لا تمرير: موضعٌ كسريّ `c`، وكل كتابٍ على بُعد (i − c)·GAP من المنتصف —
// ما بعده يسارًا بالعربي ويمينًا بالإنجليزي. المقياس ١٫٢ − ٠٫٢٢·min(|d|، ٢):
// البطل أكبر بوضوح، والجيران أصغر، والأبعد يستقرّ. لا دوران ولا بهتان.
// البطل يعتدل (٩° بدل ٢٦°) ويطفو؛ وحزمة المعمل تتفتّح في المنتصف وتدفع جيرانها.

struct CoverFlowReel: View {
    @Environment(\.theme) private var theme
    @Environment(\.layoutDirection) private var dir
    @Environment(\.horizontalSizeClass) private var hSize
    let courses: [Course]
    let coverURL: (Course) -> URL?
    var labCoverURL: (Course) -> URL? = { _ in nil }
    /// الكتاب البطل هو المختار — لا يُفتح بالنقر، ومحتواه يظهر تحت البكرة
    @Binding var centered: String?
    /// المختار في حزمة المحاضرة/المعمل (true = المعمل)
    @Binding var labPicks: [String: Bool]
    /// قائمة الأغلفة لم تصل بعد: الكتب بلا غلافٍ معروف أشباحٌ تتنفّس
    var coversPending = false

    /// انزلاقٌ جارٍ: يُحسب الموضع منه في كلّ إطار (كـ`glideTo` بـrequestAnimationFrame في الموقع)،
    /// فكلّ ما يُشتقّ من الموضع — المقياس، الدفع، التفتّح، النافذة، البطل — يتبعه لحظةً بلحظة
    private struct Glide: Equatable { var from: Double; var to: Double; var start: Date; var id = UUID() }

    @State private var c: Double = 0
    @State private var glide: Glide?
    /// عرضُ المسرح (لمعرفة الكتاب الملموس من موضع اللمسة)
    @State private var stageWidth: CGFloat = 0
    private func updateWidth(_ w: CGFloat) { if abs(w - stageWidth) > 0.5 { DispatchQueue.main.async { stageWidth = w } } }
    @State private var dragFrom: Double?
    @State private var axisLocked: Bool?

    /// على الآيفون البكرة أصغر قليلًا (الكتب والمسافات والمسرح)، وعلى الآيباد بمقاس الموقع
    private var k: Double { hSize == .compact ? Live.dbl("reel.compact", 0.8) : 1 }
    private var gap: Double { Live.dbl("reel.gap", 160) * k }
    private var snapTime: Double { Live.dbl("reel.snap", 0.3) }
    private var sign: Double { dir == .rightToLeft ? -1 : 1 }
    private var maxIdx: Double { Double(max(0, courses.count - 1)) }

    private func position(at date: Date) -> Double {
        guard let g = glide else { return c }
        let k = min(1, max(0, date.timeIntervalSince(g.start) / snapTime))
        let e = 1 - pow(1 - k, 3)                      // easeOutCubic
        return g.from + (g.to - g.from) * e
    }

    var body: some View {
        TimelineView(.animation(paused: glide == nil)) { tl in
            let p = position(at: tl.date)
            let centerIdx = Int(p.rounded())
            let lo = max(0, centerIdx - 4), hi = min(courses.count - 1, centerIdx + 4)
            GeometryReader { g in
                let _ = updateWidth(g.size.width)
                ZStack {
                    if lo <= hi {
                        ForEach(lo...hi, id: \.self) { i in
                            slot(i, p: p)
                        }
                    }
                }
                .frame(width: g.size.width, height: g.size.height)
            }
            .frame(height: Live.num("reel.height", 296) * k)
            .contentShape(Rectangle())
            // لمسُ أيّ كتابٍ ظاهرٍ — قريبٍ أو بعيد — يُزلق الرفَّ إليه: يُعرف الكتابُ من موضع اللمسة على المسرح
            // (أقربُ الكتب إليها بإزاحتها الحقيقيّة) لا من لمسِ الكتاب نفسه، فلا يبتلعها غلافٌ ولا حزمة معمل
            .simultaneousGesture(SpatialTapGesture().onEnded { v in tapAt(v.location.x, p: p) })
            // التلاشي على الجانبين وحدهما: يُوسَّع القناع رأسيًّا فلا يقصّ رأسَ البطل ولا مشبكَ البطاقة
            .padding(.vertical, 60)
            .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.12),
                                         .init(color: .black, location: 0.88), .init(color: .clear, location: 1)],
                                 startPoint: .leading, endPoint: .trailing))
            .padding(.vertical, -60)
            .simultaneousGesture(drag)
            // المسرح والسحب يساريّا الإحداثيات دائمًا، والاتّجاه يُحسب صراحةً:
            // بالعربي يبدأ الأوّل في المنتصف وما بعده يسارًا، والمحتوى يتبع الإصبع
            .environment(\.layoutDirection, .leftToRight)
            .sensoryFeedback(.selection, trigger: centerIdx)
        }
        .onAppear { sync() }
        .onChange(of: courses.count) { _, _ in sync() }
        .onChange(of: courses.first?.code) { _, _ in sync() }
    }

    /// إزاحة حزم المعمل القريبة من المنتصف لجيرانها (‎PUSH = 96·o‎)
    private func push(for i: Int, p: Double) -> Double {
        guard !courses.isEmpty else { return 0 }
        var shift = 0.0
        let near = max(0, Int(p.rounded()) - 2)...min(courses.count - 1, Int(p.rounded()) + 2)
        for b in near where courses[b].lab {
            let o = max(0, 1 - abs(Double(b) - p))
            if i > b { shift += 96 * o } else if i < b { shift -= 96 * o }
        }
        return shift
    }

    @ViewBuilder private func slot(_ i: Int, p: Double) -> some View {
        let course = courses[i]
        let d = Double(i) - p
        let ad = min(abs(d), 2)
        let near = max(0, 1 - abs(d))              // تفتّح حزمة المعمل: ١ في المنتصف ← ٠ بعد خطوة
        let isCenter = Int(p.rounded()) == i
        // الميل يتبع «البطل» بانتقالٍ مستقلّ ‎.45s‎ (كـ`transition: transform .45s ease` على ‎.bk‎):
        // يعتدل الكتاب حين يصير بطلًا ويعود إلى ميله حين يغادر — متأخّرًا قليلًا عن الحركة، فيلين آخرها
        let tilt = isCenter ? Live.dbl("reel.heroTilt", 9) : Live.dbl("book.tilt", 26)
        let bw = Live.num("book.width", 104) * k
        VStack(spacing: 9) {
            Group {
                if course.lab {
                    BookBundle(course: course, lectureURL: coverURL(course), labURL: labCoverURL(course) ?? coverURL(course),
                               width: bw * 0.94, tilt: tilt, open: near, loading: coversPending && coverURL(course) == nil,
                               selected: (labPicks[course.code] ?? false) ? .lab : .lecture,
                               onPick: isCenter ? { a in withAnimation(.easeOut(duration: 0.32)) { labPicks[course.code] = (a == .lab) } } : nil)
                } else {
                    BookCover(course: course, imageURL: coverURL(course), width: bw, tilt: tilt,
                              loading: coversPending && coverURL(course) == nil)
                }
            }
            .animation(.easeInOut(duration: Live.dbl("reel.tiltTime", 0.45)), value: isCenter)
            VStack(spacing: 1) {
                Text(course.displayName).font(.plex(.subheadline, weight: .bold)).foregroundStyle(theme.ink).lineLimit(1)
                Text("\(course.h) " + L("س", "cr")).font(.plex(.caption2, weight: .semibold)).foregroundStyle(theme.inkSoft)
            }
        }
        .frame(width: 132 * k)
        .environment(\.layoutDirection, dir)
        .compositingGroup()      // الكتابُ واسمُه قطعةٌ واحدةٌ تطفو: كان الاسمُ يطفو وحدَه بعكس كتابه إذا أُعيدت كتابتُه بعد أن بدأ الطفو
        .modifier(ReelBob(active: isCenter))
        .scaleEffect(CGFloat(1.2 - ad * 0.22))
        .offset(x: CGFloat((d * gap + push(for: i, p: p)) * sign))
        .zIndex(100 - ad * 10)
        .accessibilityAddTraits(isCenter ? .isSelected : [])
        .accessibilityAction { if !isCenter { go(to: Double(i)) } }
    }

    private var drag: some Gesture {
        DragGesture(minimumDistance: 4)
            .onChanged { v in
                if axisLocked == nil { axisLocked = abs(v.translation.width) > abs(v.translation.height) }
                guard axisLocked == true else { return }
                if dragFrom == nil {
                    // الإمساك يوقف أيَّ انزلاقٍ جارٍ حيث هو
                    let now = position(at: .now)
                    glide = nil; c = now; dragFrom = now
                }
                // الكتب تتبع الإصبع ١:١، ولا تتجاوز الطرفين (‎clampPos‎)
                let next = (dragFrom ?? c) - Double(v.translation.width) / gap * sign
                c = max(0, min(maxIdx, next))
            }
            .onEnded { _ in
                defer { dragFrom = nil; axisLocked = nil }
                guard axisLocked == true else { return }
                go(to: c.rounded())                     // الإفلات يلتقط أقرب كتاب
            }
    }

    /// الكتابُ الأقربُ إلى موضع اللمسة (بإزاحته كما رُسم)، فإن لم يكن البطلَ انزلق الرفُّ إليه
    private func tapAt(_ x: CGFloat, p: Double) {
        guard !courses.isEmpty, stageWidth > 0 else { return }
        let mid = Double(stageWidth) / 2
        let centerIdx = Int(p.rounded())
        let lo = max(0, centerIdx - 4), hi = min(courses.count - 1, centerIdx + 4)
        var best = centerIdx, bestDist = Double.infinity
        for i in lo...hi {
            let off: Double = (Double(i) - p) * gap + push(for: i, p: p)
            let cx: Double = mid + off * sign
            let dd: Double = abs(cx - Double(x))
            if dd < bestDist { bestDist = dd; best = i }
        }
        // البطلُ نفسُه: لمستُه لحزمته (محاضرة/معمل) لا للرفّ
        guard best != centerIdx, bestDist < gap * 0.6 else { return }
        go(to: Double(best))
    }

    private func go(to target: Double) {
        let t = max(0, min(maxIdx, target.rounded()))
        let from = position(at: .now)
        let g = Glide(from: from, to: t, start: .now)
        glide = g; c = t
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(snapTime + 0.02))
            if glide?.id == g.id { glide = nil }
        }
        let code = courses.isEmpty ? nil : courses[Int(t)].code
        if centered != code {
            // المحتوى تحته يتبع البطل بعد سكونٍ قصير (‎90ms‎ في الموقع)
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(90))
                if c == t { withAnimation(Motion.settle) { centered = code } }
            }
        }
    }

    private func sync() {
        glide = nil
        if let code = centered, let i = courses.firstIndex(where: { $0.code == code }) { c = Double(i) }
        else { c = 0; centered = courses.first?.code }
    }
}

/// تعويمٌ حيّ للبطل: ٦ نقاط صعودًا ونزولًا في ٣٫٣ ثانية
private struct ReelBob: ViewModifier {
    let active: Bool
    @State private var up = false
    @Environment(\.accessibilityReduceMotion) private var reduce
    func body(content: Content) -> some View {
        content
            .offset(y: up ? -6 : 0)
            .endless(.easeInOut(duration: 3.333 / 2).repeatForever(autoreverses: true), $up, on: active && !reduce)
    }
}

// MARK: - الحركة التي لا تنتهي
//
// ‎withAnimation(.repeatForever)‎ تأخذ معها كلَّ ما تغيّر مكانُه في اللحظة نفسها لا صاحبَها وحده: كان تعويمُ الكتاب يبدأ وشريطُ
// النظام يختفي، فيبقى سطرُ الاسم فوق يصعد وينزل بلا توقّف، وتُحسب الصفحةُ كلُّها مع كلّ إطار. فتبدأ وحدَها بعد أن تستقرّ الصفحة
// (و‎.animation(_:body:)‎ جُرّبت على جهاز أبل: تُثبّت الشريطَ ولا تُحرّك الكتاب)

private struct Endless: ViewModifier {
    let on: Bool
    let move: Animation
    @Binding var flag: Bool
    func body(content: Content) -> some View {
        content.task(id: on) {
            // من توقّف رجع إلى مكانه بهدوء لا دفعةً
            guard on else { if flag { withAnimation(.easeOut(duration: 0.3)) { flag = false } }; return }
            guard !flag else { return }
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
            withAnimation(move) { flag = true }
        }
    }
}

extension View {
    /// حركةٌ لا تنتهي على ‎flag‎ ما دام ‎on‎
    func endless(_ move: Animation, _ flag: Binding<Bool>, on: Bool = true) -> some View { modifier(Endless(on: on, move: move, flag: flag)) }
}

/// نفَسُ الهيكل: يخفت ويعود ما دام ‎on‎
struct Breath: ViewModifier {
    let on: Bool
    var low: Double = 0.45
    var time: Double = 0.7
    @State private var dim = false
    @Environment(\.accessibilityReduceMotion) private var reduce
    func body(content: Content) -> some View {
        content
            .opacity(dim ? low : 1)
            .endless(.easeInOut(duration: time).repeatForever(autoreverses: true), $dim, on: on && !reduce)
    }
}
