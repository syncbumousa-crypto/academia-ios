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
    @State private var breathe = false

    /// شبحٌ ما دام غلافه المصوَّر لم يكتمل (كـ`bk--imgwait`)؛ وإن سقط عاد المرسوم
    private var ghost: Bool {
        !course.isTraining && (loading || (imageURL != nil && !imgIn && !imgFailed))
    }
    private var ghostColor: Color {
        let c = theme.isDark ? Color(red: 127/255, green: 192/255, blue: 199/255) : Color(red: 44/255, green: 94/255, blue: 101/255)
        return c.opacity(theme.isDark ? (breathe ? 0.06 : 0.2) : (breathe ? 0.08 : 0.22))
    }

    private var h: CGFloat { width / 0.7 }
    private var t: CGFloat { max(4, width * Live.num("book.thickness", 0.12)) }
    private var r: CGFloat { max(1.5, width * 0.03) }

    var body: some View {
        let rtl = dir == .rightToLeft
        let g = BookGeometry(w: width, h: h, t: t, tilt: tilt, rtl: rtl)
        ZStack(alignment: .topLeading) {
            if tilt != 0 {
                UnevenRoundedRectangle(cornerRadii: corners(rtl: !rtl), style: .continuous)
                    .fill(ghost ? ghostColor : Color(hex: 0x10242b))
                    .frame(width: width, height: h)
                    .projectionEffect(g.backCover)
                if ghost {
                    Rectangle().fill(ghostColor).frame(width: t, height: h - 2).projectionEffect(g.pages)
                } else {
                LinearGradient(stops: [
                    .init(color: Color(hex: 0xe3ddcd), location: 0), .init(color: Color(hex: 0xf6f2e7), location: 0.12),
                    .init(color: Color(hex: 0xe7e1d1), location: 0.25), .init(color: Color(hex: 0xf6f2e7), location: 0.38),
                    .init(color: Color(hex: 0xe7e1d1), location: 0.5), .init(color: Color(hex: 0xf6f2e7), location: 0.63),
                    .init(color: Color(hex: 0xe7e1d1), location: 0.75), .init(color: Color(hex: 0xf4efe3), location: 0.88),
                    .init(color: Color(hex: 0xe3ddcd), location: 1)], startPoint: .leading, endPoint: .trailing)
                    .overlay(LinearGradient(colors: [.black.opacity(0.18), .clear], startPoint: rtl ? .trailing : .leading, endPoint: rtl ? .leading : .trailing))
                    .frame(width: t, height: h - 2)
                    .projectionEffect(g.pages)
                }
            }
            face(rtl: rtl)
                .frame(width: width, height: h)
                .clipShape(UnevenRoundedRectangle(cornerRadii: corners(rtl: rtl), style: .continuous))
                .projectionEffect(g.front)
        }
        .frame(width: width, height: h, alignment: .topLeading)
        .environment(\.layoutDirection, .leftToRight)      // الهندسة يساريّةٌ ثابتة
        .shadow(color: .black.opacity(ghost ? 0 : (theme.isDark ? 0.5 : 0.3)), radius: width * 0.1, x: 0, y: width * 0.08)
        .onChange(of: imageURL) { _, _ in imgIn = false; imgFailed = false }
        .onAppear { if ghost { startBreathing() } }
        .onChange(of: ghost) { _, g in if g { startBreathing() } else { breathe = false } }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(course.displayName)\(activity.map { " · " + $0.label.now } ?? "")")
    }

    private func startBreathing() {
        breathe = false
        withAnimation(.easeInOut(duration: 0.7).repeatForever(autoreverses: true)) { breathe = true }
    }

    /// زوايا جهة الفتح مدوّرة، وجهة الكعب شبه حادّة
    private func corners(rtl: Bool) -> RectangleCornerRadii {
        rtl ? .init(topLeading: r, bottomLeading: r, bottomTrailing: 1, topTrailing: 1)
            : .init(topLeading: 1, bottomLeading: 1, bottomTrailing: r, topTrailing: r)
    }

    @ViewBuilder private func face(rtl: Bool) -> some View {
        ZStack {
            if course.isTraining { badge } else if !ghost { drawn }
            if ghost {
                // الشبح: لونٌ باهتٌ يخفّ ويقوى، لا كتابةَ عليه، وحلقةٌ صغيرةٌ تدور في وسطه
                ghostColor
                GhostRing(size: max(10, width * 0.16), isDark: theme.isDark)
            }
            if let imageURL, !course.isTraining {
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
            // ظلّ الكعب ولمعته
            if !ghost {
            LinearGradient(stops: [.init(color: .black.opacity(0.32), location: 0), .init(color: .white.opacity(0.10), location: 0.35),
                                   .init(color: .black.opacity(0.06), location: 0.6), .init(color: .clear, location: 1)],
                           startPoint: rtl ? .trailing : .leading, endPoint: rtl ? .leading : .trailing)
                .frame(width: width * 0.1)
                .frame(maxWidth: .infinity, alignment: rtl ? .trailing : .leading)
            }
            if let activity, !ghost { BookRibbon(activity: activity, bookWidth: width) }
        }
    }

    /// الكتاب المرسوم: يُرى ريثما تصل الصورة، ويبقى إن لم تصل
    private var drawn: some View {
        ZStack {
            LinearGradient(colors: [theme.bookFrom, theme.bookTo], startPoint: .topLeading, endPoint: .bottomTrailing)
            VStack(spacing: width * 0.03) {
                Text(course.dept).font(.plex(size: width * 0.12, weight: .semibold)).foregroundStyle(.white.opacity(0.75))
                Text(course.number).font(.display(size: width * 0.26, weight: .bold)).foregroundStyle(.white)
                Rectangle().fill(theme.bookBand.opacity(0.9)).frame(height: max(1.5, width * 0.025)).padding(.horizontal, width * 0.2)
                if L10n.current == .ar, width > 70 {
                    Text(course.displayName).font(.plex(size: width * 0.095, weight: .semibold)).foregroundStyle(.white.opacity(0.85))
                        .lineLimit(2).multilineTextAlignment(.center)
                        .environment(\.layoutDirection, .rightToLeft)
                }
            }
            .padding(width * 0.08)
        }
    }

    private var badge: some View {
        ZStack {
            LinearGradient(colors: [Color(hex: 0x3a6f76), Color(hex: 0x22454b)], startPoint: .topLeading, endPoint: .bottomTrailing)
            VStack(spacing: width * 0.05) {
                Capsule().fill(.black.opacity(0.3)).frame(width: width * 0.3, height: width * 0.05)
                Circle().fill(.white.opacity(0.15)).frame(width: width * 0.36)
                    .overlay(Image(systemName: "person.fill").font(.system(size: width * 0.16)).foregroundStyle(.white.opacity(0.7)))
                Text(course.number).font(.display(size: width * 0.2, weight: .bold)).foregroundStyle(Color(hex: 0xe1c172))
                Text(L("تدريب", "Training")).font(.plex(size: width * 0.1, weight: .semibold)).foregroundStyle(.white.opacity(0.8))
            }
        }
    }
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
                .modifier(Unpicked(amount: selected == .lab ? 0 : open))
                .rotationEffect(.degrees(-4 + 4 * open))
                .offset(x: (-6 - 68 * o) * s, y: (-2 + 2 * o) * s)
                .onTapGesture { onPick?(.lab) }
                .allowsHitTesting(onPick != nil)
            BookCover(course: course, imageURL: lectureURL, width: width, tilt: tilt, loading: loading, activity: .lecture)
                .modifier(Unpicked(amount: selected == .lecture ? 0 : open))
                .rotationEffect(.degrees(7 - 7 * open))
                .offset(x: (10 + 64 * o) * s, y: (5 - 5 * o) * s)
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
        .onAppear { withAnimation(.linear(duration: 0.8).repeatForever(autoreverses: false)) { spin = true } }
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
    var body: some View {
        let w = Live.num("book.width", 104)
        let sign: Double = dir == .rightToLeft ? -1 : 1
        ZStack {
            ForEach([2, 1, 0], id: \.self) { k in
                ForEach(k == 0 ? [0] : [-k, k], id: \.self) { d in
                    VStack(spacing: 9) {
                        BookSkeleton(width: w, tilt: d == 0 ? Live.dbl("reel.heroTilt", 9) : Live.dbl("book.tilt", 26))
                    }
                    .frame(width: 132)
                    .environment(\.layoutDirection, dir)
                    .scaleEffect(CGFloat(1.2 - Double(abs(d)) * 0.22))
                    .offset(x: CGFloat(Double(d) * Live.dbl("reel.gap", 160) * sign))
                }
            }
        }
        .frame(maxWidth: .infinity)
        .environment(\.layoutDirection, .leftToRight)
        .frame(height: Live.num("reel.height", 296))
        .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.12),
                                     .init(color: .black, location: 0.88), .init(color: .clear, location: 1)],
                             startPoint: .leading, endPoint: .trailing))
        .accessibilityLabel(L("تُحمَّل المواد…", "Loading courses…"))
    }
}

/// لمعةٌ تمرّ على الهيكل
struct Shimmer: ViewModifier {
    var active: Bool
    @State private var x: CGFloat = -1
    @Environment(\.accessibilityReduceMotion) private var reduce

    func body(content: Content) -> some View {
        content.overlay {
            if active && !reduce {
                GeometryReader { g in
                    LinearGradient(colors: [.clear, .white.opacity(0.22), .clear], startPoint: .leading, endPoint: .trailing)
                        .frame(width: g.size.width * 0.6)
                        .rotationEffect(.degrees(18))
                        .offset(x: x * g.size.width * 1.6)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .allowsHitTesting(false)
                .onAppear { withAnimation(.linear(duration: 1.25).repeatForever(autoreverses: false)) { x = 1 } }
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
    let courses: [Course]
    let coverURL: (Course) -> URL?
    var labCoverURL: (Course) -> URL? = { _ in nil }
    /// الكتاب البطل هو المختار — لا يُفتح بالنقر، ومحتواه يظهر تحت البكرة
    @Binding var centered: String?
    /// المختار في حزمة المحاضرة/المعمل (true = المعمل)
    @Binding var labPicks: [String: Bool]
    /// قائمة الأغلفة لم تصل بعد: الكتب بلا غلافٍ معروف أشباحٌ تتنفّس
    var coversPending = false

    @State private var c: Double = 0
    @State private var dragFrom: Double?
    @State private var axisLocked: Bool?

    private var gap: Double { Live.dbl("reel.gap", 160) }
    private var sens: Double { Live.dbl("reel.sens", 1) }   // السحب ١:١ كالموقع
    private var sign: Double { dir == .rightToLeft ? -1 : 1 }
    private var maxIdx: Double { Double(max(0, courses.count - 1)) }
    private static let glide = Animation.timingCurve(0.215, 0.61, 0.355, 1, duration: 0.3)   // easeOutCubic

    var body: some View {
        let centerIdx = Int(c.rounded())
        let lo = max(0, centerIdx - 3), hi = min(courses.count - 1, centerIdx + 3)
        VStack(spacing: 0) {
            GeometryReader { g in
                ZStack {
                    if lo <= hi {
                        ForEach(lo...hi, id: \.self) { i in
                            slot(i, width: g.size.width)
                        }
                    }
                }
                .frame(width: g.size.width, height: g.size.height)
            }
            .frame(height: Live.num("reel.height", 296))
            .contentShape(Rectangle())
            .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.12),
                                         .init(color: .black, location: 0.88), .init(color: .clear, location: 1)],
                                 startPoint: .leading, endPoint: .trailing))
            .simultaneousGesture(drag)
            // المسرح والسحب يساريّا الإحداثيات دائمًا، والاتّجاه يُحسب صراحةً:
            // بالعربي يبدأ الأوّل في المنتصف وما بعده يسارًا، والمحتوى يتبع الإصبع
            .environment(\.layoutDirection, .leftToRight)

        }
        .onAppear { sync() }
        .onChange(of: courses.count) { _, _ in sync() }
        .onChange(of: courses.first?.code) { _, _ in sync() }
        .sensoryFeedback(.selection, trigger: centerIdx)
    }

    /// إزاحة حزم المعمل القريبة من المنتصف لجيرانها (‎PUSH = 96·o‎)
    private func push(for i: Int) -> Double {
        var shift = 0.0
        let near = max(0, Int(c.rounded()) - 2)...min(courses.count - 1, Int(c.rounded()) + 2)
        guard !courses.isEmpty else { return 0 }
        for b in near where courses[b].lab {
            let o = max(0, 1 - abs(Double(b) - c))
            if i > b { shift += 96 * o } else if i < b { shift -= 96 * o }
        }
        return shift
    }

    @ViewBuilder private func slot(_ i: Int, width: CGFloat) -> some View {
        let course = courses[i]
        let d = Double(i) - c
        let ad = min(abs(d), 2)
        let near = max(0, 1 - abs(d))              // ١ في المنتصف ← ٠ بعد خطوة
        let isCenter = Int(c.rounded()) == i
        let tilt = Live.dbl("book.tilt", 26) - (Live.dbl("book.tilt", 26) - Live.dbl("reel.heroTilt", 9)) * near
        let bw = Live.num("book.width", 104)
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
            VStack(spacing: 1) {
                Text(course.displayName).font(.plex(.subheadline, weight: .bold)).foregroundStyle(theme.ink).lineLimit(1)
                Text("\(course.h) " + L("س", "cr")).font(.plex(.caption2, weight: .semibold)).foregroundStyle(theme.inkSoft)
            }
        }
        .frame(width: 132)
        .environment(\.layoutDirection, dir)
        .modifier(ReelBob(active: isCenter))
        .scaleEffect(CGFloat(1.2 - ad * 0.22))
        .offset(x: CGFloat((d * gap + push(for: i)) * sign))
        .zIndex(100 - ad * 10)
        .contentShape(Rectangle())
        .onTapGesture {
            if !isCenter { go(to: Double(i)) }
        }
        .accessibilityAddTraits(isCenter ? .isSelected : [])
    }

    private var drag: some Gesture {
        DragGesture(minimumDistance: 6)
            .onChanged { v in
                if axisLocked == nil { axisLocked = abs(v.translation.width) > abs(v.translation.height) }
                guard axisLocked == true else { return }
                if dragFrom == nil { dragFrom = c }
                // المحتوى يتبع الإصبع أبطأ منه (‎SENS‎)، ويقاوم خلف الطرفين
                var next = (dragFrom ?? c) + Double(v.translation.width) * sens / gap * sign * -1
                if next < 0 { next = next * 0.35 } else if next > maxIdx { next = maxIdx + (next - maxIdx) * 0.35 }
                c = next
            }
            .onEnded { v in
                defer { dragFrom = nil; axisLocked = nil }
                guard axisLocked == true else { return }
                let fling = Double(v.predictedEndTranslation.width - v.translation.width) * sens / gap * sign * -1
                go(to: (c + max(-3, min(3, fling * 0.5))).rounded())
            }
    }

    private func go(to target: Double) {
        let t = max(0, min(maxIdx, target.rounded()))
        withAnimation(Self.glide) { c = t }
        let code = courses.isEmpty ? nil : courses[Int(t)].code
        if centered != code { withAnimation(Motion.settle) { centered = code } }
    }

    private func sync() {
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
            .offset(y: active && up && !reduce ? -6 : 0)
            .onAppear { start() }
            .onChange(of: active) { _, _ in start() }
    }
    private func start() {
        guard active, !reduce else { up = false; return }
        up = false
        withAnimation(.easeInOut(duration: 3.333 / 2).repeatForever(autoreverses: true)) { up = true }
    }
}
