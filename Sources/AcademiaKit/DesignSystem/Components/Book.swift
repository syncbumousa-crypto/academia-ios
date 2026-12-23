import SwiftUI

/// الكتاب ثلاثيّ الأبعاد: غلافٌ مائل ٢٦° حول المحور الرأسيّ، وكتلة صفحاتٍ كريمية،
/// والكعب يمينًا بالعربي ويسارًا بالإنجليزي. بلا صورة ⇐ كتابٌ مرسوم برقم المادة واسمها.
struct BookCover: View {
    @Environment(\.theme) private var theme
    @Environment(\.layoutDirection) private var dir
    let course: Course
    var imageURL: URL?
    var width: CGFloat = 110
    var tilt: Double = 14
    var loading = false

    private var height: CGFloat { width / 0.7 }
    private var thickness: CGFloat { max(8, width * 0.09) }

    var body: some View {
        let sign: Double = dir == .rightToLeft ? -1 : 1
        ZStack(alignment: dir == .rightToLeft ? .trailing : .leading) {
            // كتلة الصفحات
            LinearGradient(colors: [Color(hex: 0xe3ddcd), Color(hex: 0xf6f2e7), Color(hex: 0xe7e1d1)], startPoint: .leading, endPoint: .trailing)
                .frame(width: thickness, height: height - 6)
                .offset(x: (dir == .rightToLeft ? -1 : 1) * (width - thickness / 2))
                .opacity(0.95)
            face
        }
        .frame(width: width, height: height)
        .rotation3DEffect(.degrees(tilt * sign), axis: (x: 0, y: 1, z: 0), anchor: .center, perspective: 0.55)
        .shadow(color: .black.opacity(theme.isDark ? 0.5 : 0.28), radius: 10, x: 0, y: 8)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(course.displayName) · \(course.h) " + L("ساعات", "credit hours"))
    }

    @ViewBuilder private var face: some View {
        let rtl = dir == .rightToLeft
        let lead: CGFloat = rtl ? 3 : 1
        let trail: CGFloat = rtl ? 1 : 3
        let shape = UnevenRoundedRectangle(cornerRadii: RectangleCornerRadii(topLeading: lead, bottomLeading: lead, bottomTrailing: trail, topTrailing: trail),
                                           style: .continuous)
        ZStack {
            if course.isTraining {
                badge
            } else if let imageURL {
                RemoteImage(url: imageURL) { drawn }
            } else {
                drawn
            }
            if loading {
                ProgressView().tint(.white).controlSize(.small)
            }
            // لمعة الكعب
            LinearGradient(colors: [.black.opacity(0.28), .clear, .white.opacity(0.06), .clear], startPoint: dir == .rightToLeft ? .trailing : .leading, endPoint: dir == .rightToLeft ? .leading : .trailing)
                .frame(width: width * 0.12)
                .frame(maxWidth: .infinity, alignment: dir == .rightToLeft ? .trailing : .leading)
        }
        .frame(width: width, height: height)
        .clipShape(shape)
    }

    /// الكتاب المرسوم: تدرّج المجتمع، ورقم المادة كبيرًا، والاسم العربي
    private var drawn: some View {
        ZStack {
            LinearGradient(colors: [theme.bookFrom, theme.bookTo], startPoint: .topLeading, endPoint: .bottomTrailing)
            VStack(spacing: 4) {
                Text(course.dept).font(.plex(size: width * 0.13, weight: .semibold)).foregroundStyle(.white.opacity(0.75))
                Text(course.number).font(.display(size: width * 0.27, weight: .bold)).foregroundStyle(.white)
                Rectangle().fill(theme.bookBand.opacity(0.9)).frame(height: 3).padding(.horizontal, width * 0.18)
                if L10n.current == .ar {
                    Text(course.displayName).font(.plex(size: width * 0.1, weight: .semibold)).foregroundStyle(.white.opacity(0.85)).lineLimit(1)
                }
            }
            .padding(8)
        }
    }

    /// بطاقة الموظّف لمقرّرات التدريب ومشاريع التخرّج
    private var badge: some View {
        ZStack {
            LinearGradient(colors: [Color(hex: 0x3a6f76), Color(hex: 0x22454b)], startPoint: .topLeading, endPoint: .bottomTrailing)
            VStack(spacing: 6) {
                Capsule().fill(.black.opacity(0.3)).frame(width: width * 0.3, height: 6)
                Circle().fill(.white.opacity(0.15)).frame(width: width * 0.36).overlay(Image(systemName: "person.fill").foregroundStyle(.white.opacity(0.7)))
                Text(course.number).font(.display(size: width * 0.2, weight: .bold)).foregroundStyle(Color(hex: 0xe1c172))
                Text(L("تدريب", "Training")).font(.plex(size: width * 0.1, weight: .semibold)).foregroundStyle(.white.opacity(0.8))
            }
        }
    }
}

/// بكرة الكتب (Cover-Flow): كتابٌ واحد في الوسط دائمًا مكبّرًا، وكل خطوة عنه تصغّر.
/// تمركُز كتابٍ يحمّل مساهماته تحتها مباشرةً (`onCenter`)، والنقر على الأوسط يفتحه.
struct CoverFlowReel: View {
    @Environment(\.theme) private var theme
    let courses: [Course]
    let coverURL: (Course) -> URL?
    @Binding var centered: String?
    var onOpen: (Course) -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(spacing: Live.num("reel.spacing", 18)) {
                ForEach(courses) { c in
                    VStack(spacing: 10) {
                        BookCover(course: c, imageURL: coverURL(c), width: Live.num("book.width", 104), tilt: Live.dbl("book.tilt", 14))
                        VStack(spacing: 2) {
                            Text(c.displayName).font(.plex(.subheadline, weight: .bold)).foregroundStyle(theme.ink).lineLimit(1)
                            Text("\(c.h) " + L("س", "cr")).font(.plex(.caption2)).foregroundStyle(theme.inkSoft)
                        }
                    }
                    .frame(width: Live.num("book.width", 104) + 20)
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
