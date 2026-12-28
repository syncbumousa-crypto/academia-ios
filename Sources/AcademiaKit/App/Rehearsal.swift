import Foundation

/// للفحص التلقائيّ على آيباد افتراضيّ (‎tools/ci-build.yml‎): يفتح شاشةً بعينها ليُرى أنّها لا تطيح.
/// ‎AC_OPEN=maslakh/IAS 111/maydan/summary+bank‎ — المكانُ ثمّ المادةُ ثمّ القسمُ ثمّ ما يُفتح في المساهمات.
/// وعلى الجهاز الحقيقيّ لا يُقرأ شيء
enum Rehearsal {
    private static let parts: [String] = {
        #if targetEnvironment(simulator)
        return (ProcessInfo.processInfo.environment["AC_OPEN"] ?? "").split(separator: "/").map(String.init)
        #else
        return []
        #endif
    }()
    private static func part(_ i: Int) -> String? { parts.indices.contains(i) ? parts[i] : nil }

    static var space: Space? {
        guard let p = part(0) else { return nil }
        return Community(rawValue: p).map { Space.community($0) } ?? .hub
    }
    static var course: String? { part(1) }
    static var tab: CourseTab? { part(2).flatMap { CourseTab(rawValue: $0) } }
    static var areas: [PackArea] { (part(3) ?? "").split(separator: "+").compactMap { PackArea(rawValue: String($0)) } }
}
