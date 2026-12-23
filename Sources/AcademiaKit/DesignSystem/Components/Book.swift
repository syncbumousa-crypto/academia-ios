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
    var loading = false
    var activity: BookActivity? = nil

    private var h: CGFloat { width / 0.7 }
    private var t: CGFloat { max(4, width * Live.num("book.thickness", 0.12)) }
    private var r: CGFloat { max(1.5, width * 0.03) }

    var body: some View {
        let rtl = dir == .rightToLeft
        let g = BookGeometry(w: width, h: h, t: t, tilt: tilt, rtl: rtl)
        ZStack(alignment: .topLeading) {
            if tilt != 0 {
                UnevenRoundedRectangle(cornerRadii: corners(rtl: !rtl), style: .continuous)
                    .fill(Color(hex: 0x10242b))
                    .frame(width: width, height: h)
                    .projectionEffect(g.backCover)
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
            face(rtl: rtl)
                .frame(width: width, height: h)
                .clipShape(UnevenRoundedRectangle(cornerRadii: corners(rtl: rtl), style: .continuous))
                .projectionEffect(g.front)
        }
        .frame(width: width, height: h, alignment: .topLeading)
        .environment(\.layoutDirection, .leftToRight)      // الهندسة يساريّةٌ ثابتة
        .shadow(color: .black.opacity(theme.isDark ? 0.5 : 0.3), radius: width * 0.1, x: 0, y: width * 0.08)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(course.displayName)\(activity.map { " · " + $0.label.now } ?? "")")
    }

    /// زوايا جهة الفتح مدوّرة، وجهة الكعب شبه حادّة
    private func corners(rtl: Bool) -> RectangleCornerRadii {
        rtl ? .init(topLeading: r, bottomLeading: r, bottomTrailing: 1, topTrailing: 1)
            : .init(topLeading: 1, bottomLeading: 1, bottomTrailing: r, topTrailing: r)
    }

    @ViewBuilder private func face(rtl: Bool) -> some View {
        ZStack {
            if course.isTraining { badge } else { drawn }
            if let imageURL, !course.isTraining {
                AsyncImage(url: imageURL, transaction: Transaction(animation: .easeOut(duration: 0.25))) { phase in
                    switch phase {
                    case .success(let img): img.resizable().aspectRatio(contentMode: .fill)
                    case .empty: Color.white.opacity(0.001).shimmer(active: true)
                    default: Color.clear
                    }
                }
                .frame(width: width, height: h)
            }
            if loading { Color.clear.shimmer(active: true) }
            // ظلّ الكعب ولمعته
            LinearGradient(stops: [.init(color: .black.opacity(0.32), location: 0), .init(color: .white.opacity(0.10), location: 0.35),
                                   .init(color: .black.opacity(0.06), location: 0.6), .init(color: .clear, location: 1)],
                           startPoint: rtl ? .trailing : .leading, endPoint: rtl ? .leading : .trailing)
                .frame(width: width * 0.1)
                .frame(maxWidth: .infinity, alignment: rtl ? .trailing : .leading)
            if let activity { BookRibbon(activity: activity, bookWidth: width) }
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

    var body: some View {
        let s = width / 98
        ZStack {
            BookCover(course: course, imageURL: labURL, width: width * 0.95, tilt: tilt, activity: .lab)
                .rotationEffect(.degrees(-4))
                .offset(x: -14 * s, y: -2 * s)
            BookCover(course: course, imageURL: lectureURL, width: width, tilt: tilt, activity: .lecture)
                .rotationEffect(.degrees(7))
                .offset(x: 12 * s, y: 5 * s)
        }
        .environment(\.layoutDirection, .leftToRight)
        .frame(width: width + 30 * s, height: width / 0.7 + 8 * s)
    }
}

// MARK: - الهيكل ريثما تُحمَّل الكتب

/// كتابٌ هيكليّ بالهندسة نفسها: سطوحٌ رماديّة ولمعةٌ تمرّ
struct BookSkeleton: View {
    @Environment(\.theme) private var theme
    @Environment(\.layoutDirection) private var dir
    var width: CGFloat = 104
    var tilt: Double = Live.dbl("book.tilt", 26)

    var body: some View {
        let h = width / 0.7, t = max(4, width * 0.12)
        let g = BookGeometry(w: width, h: h, t: t, tilt: tilt, rtl: dir == .rightToLeft)
        ZStack(alignment: .topLeading) {
            if tilt != 0 {
                RoundedRectangle(cornerRadius: 3).fill(theme.ink.opacity(0.10)).frame(width: width, height: h).projectionEffect(g.backCover)
                Rectangle().fill(theme.ink.opacity(0.06)).frame(width: t, height: h - 2).projectionEffect(g.pages)
            }
            RoundedRectangle(cornerRadius: 3).fill(theme.ink.opacity(0.08))
                .overlay {
                    VStack(spacing: width * 0.06) {
                        Capsule().fill(theme.ink.opacity(0.08)).frame(width: width * 0.3, height: width * 0.07)
                        Capsule().fill(theme.ink.opacity(0.10)).frame(width: width * 0.5, height: width * 0.16)
                        Capsule().fill(theme.ink.opacity(0.07)).frame(width: width * 0.55, height: width * 0.04)
                    }
                }
                .shimmer(active: true)
                .clipShape(RoundedRectangle(cornerRadius: 3))
                .frame(width: width, height: h)
                .projectionEffect(g.front)
        }
        .frame(width: width, height: h, alignment: .topLeading)
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }
}

/// صفٌّ هيكليّ للبكرة: كتابٌ مكبّر في الوسط وجيرانه يصغرون، وتحت كلٍّ سطرا اسمٍ هيكليّان
struct BookSkeletonReel: View {
    @Environment(\.theme) private var theme
    var body: some View {
        let w = Live.num("book.width", 104)
        HStack(spacing: Live.num("reel.spacing", 18)) {
            ForEach(-2...2, id: \.self) { k in
                let d = Double(abs(k))
                VStack(spacing: 10) {
                    BookSkeleton(width: w)
                    Capsule().fill(theme.ink.opacity(0.08)).frame(width: w * 0.7, height: 10)
                    Capsule().fill(theme.ink.opacity(0.06)).frame(width: w * 0.3, height: 8)
                }
                .scaleEffect(k == 0 ? 1.12 : max(0.7, 1 - d * 0.22))
                .opacity(k == 0 ? 1 : max(0.35, 1 - d * 0.45))
                .rotation3DEffect(.degrees(Double(k) * -18), axis: (x: 0, y: 1, z: 0), perspective: 0.5)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 26)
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

// MARK: - البكرة

/// بكرة الكتب (Cover-Flow): كتابٌ واحد في الوسط دائمًا مكبّرًا، وكل خطوة عنه تصغّر.
/// مادةٌ لها معمل تُرسم حزمةَ كتابين بشريطَيهما.
struct CoverFlowReel: View {
    @Environment(\.theme) private var theme
    let courses: [Course]
    let coverURL: (Course) -> URL?
    var labCoverURL: (Course) -> URL? = { _ in nil }
    @Binding var centered: String?
    var onOpen: (Course) -> Void

    var body: some View {
        let w = Live.num("book.width", 104)
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(alignment: .bottom, spacing: Live.num("reel.spacing", 18)) {
                ForEach(courses) { c in
                    VStack(spacing: 10) {
                        Group {
                            if c.lab {
                                BookBundle(course: c, lectureURL: coverURL(c), labURL: labCoverURL(c) ?? coverURL(c), width: w * 0.88)
                            } else {
                                BookCover(course: c, imageURL: coverURL(c), width: w)
                            }
                        }
                        .frame(height: w / 0.7 + 8, alignment: .bottom)
                        VStack(spacing: 2) {
                            Text(c.displayName).font(.plex(.subheadline, weight: .bold)).foregroundStyle(theme.ink).lineLimit(1)
                            Text("\(c.h) " + L("س", "cr")).font(.plex(.caption2)).foregroundStyle(theme.inkSoft)
                        }
                    }
                    .frame(width: w + 30)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        if centered == c.code { onOpen(c) }
                        else { withAnimation(Motion.settle) { centered = c.code } }
                    }
                    .scrollTransition(.interactive, axis: .horizontal) { content, phase in
                        let d: Double = abs(phase.value)
                        let scale: CGFloat = phase.isIdentity ? 1.12 : CGFloat(max(0.7, 1 - d * 0.22))
                        let alpha: Double = phase.isIdentity ? 1 : max(0.35, 1 - d * 0.45)
                        return content
                            .scaleEffect(scale)
                            .opacity(alpha)
                            .rotation3DEffect(.degrees(phase.value * -18), axis: (x: 0, y: 1, z: 0), perspective: 0.5)
                    }
                    .id(c.code)
                }
            }
            .scrollTargetLayout()
            .padding(.vertical, 26)
        }
        .scrollTargetBehavior(.viewAligned)
        .scrollPosition(id: $centered, anchor: .center)
        .safeAreaPadding(.horizontal, 130)
        .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.12),
                                     .init(color: .black, location: 0.88), .init(color: .clear, location: 1)],
                             startPoint: .leading, endPoint: .trailing))
        .sensoryFeedback(.selection, trigger: centered)
    }
}
