import Foundation
import Observation

/// كتالوج مجتمعٍ واحد: المواد والوسوم والأغلفة. يقلع من القرص ثم يُحدَّث إن تغيّر `v`.
@MainActor
@Observable
final class CatalogStore {
    let community: Community
    private(set) var catalog: Catalog?
    /// أغلفة المساهمات المثبّتة («لا تثبيت، لا غلاف») — `code → bookImg`
    private(set) var covers: [String: String] = [:]
    private(set) var loading = false
    private(set) var error: String?

    init(community: Community) {
        self.community = community
        if let c = DiskCache.load(Catalog.self, key: "catalog.\(community.rawValue)") { catalog = c }
        if let cv = DiskCache.load([String: String].self, key: "covers.\(community.rawValue)") { covers = cv }
    }

    var courses: [Course] { catalog?.courses ?? [] }
    var tags: [Tag] { catalog?.tags ?? [] }
    func course(_ code: String) -> Course? {
        // ومفتاحا المعمل وميدان الركن مادّتُهما ما قبلهما
        let base = code.components(separatedBy: "::").first ?? code
        return courses.first { $0.code == base }
    }
    func tag(_ id: String) -> Tag? { tags.first { $0.id == id } }

    func refresh() async {
        guard !loading else { return }
        loading = true; defer { loading = false }
        do {
            async let cat: Catalog = APIClient.shared.json(.init(path: "/catalog", community: community, revalidate: true))
            async let cov: CoversResponse = APIClient.shared.json(.init(path: "/posts", query: [.init(name: "covers", value: "1")], community: community))
            let c = try await cat
            if c.v != catalog?.v || catalog == nil {
                catalog = c
                DiskCache.save(c, key: "catalog.\(community.rawValue)")
            }
            if let cv = try? await cov {
                var m: [String: String] = [:]
                for p in cv.covers { if let code = p.code, let img = p.data?["bookImg"]?.string, !img.isEmpty { m[code] = img } }
                covers = m
                DiskCache.save(m, key: "covers.\(community.rawValue)")
            }
            error = nil
        } catch {
            self.error = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
    }

    /// الغلاف: المساهمة المثبّتة ثم غلاف الموقع الساكن (`assets/covers/CODE.jpg`) — وإلا كتابٌ مرسوم
    func coverURL(_ code: String) -> URL? {
        if let s = covers[code] { return APIClient.assetURL(s) }
        return nil
    }
    /// غلاف كتاب المعمل: مفتاحه «CODE::معمل» كالموقع (`actCode`)
    func labCoverURL(_ code: String) -> URL? {
        if let s = covers["\(code)::معمل"] { return APIClient.assetURL(s) }
        return nil
    }
}

// MARK: - البحث والتصنيفات (كما `marketView` + `facets()`)

struct CourseFilter: Equatable, Sendable {
    var query = ""
    var hours: Set<Int> = []
    var level: ProgramLevel? = nil
    var major: String? = nil
    var kinds: Set<CourseKind> = []
    var activity: Activity? = nil

    enum Activity: String, CaseIterable, Identifiable, Sendable {
        case lecture, lab
        var id: String { rawValue }
        var label: L10n.Pair { self == .lecture ? .init("محاضرة", "Lecture") : .init("معمل", "Lab") }
    }

    var activeCount: Int {
        var n: Int = hours.count + kinds.count
        if level != nil { n += 1 }
        if major != nil { n += 1 }
        if activity != nil { n += 1 }
        return n
    }
    var isEmpty: Bool { activeCount == 0 && query.isEmpty }

    func matches(_ c: Course, tags: [Tag], ignoring: Facet? = nil, levelIDs: Set<String>? = nil) -> Bool {
        if !query.isEmpty {
            let hay = [c.code, c.ar, c.full ?? "", c.code.replacingOccurrences(of: " ", with: "")].joined(separator: " ")
            if !ArabicSearch.matches(query, in: hay) { return false }
        }
        if ignoring != .hours, !hours.isEmpty, !hours.contains(c.h) { return false }
        if ignoring != .level, let level {
            // (تُمرَّر محسوبةً مرّةً للقائمة كلّها — كانت تُبنى لكلّ مادّة فيعلق اختيار البرنامج)
            let ids = levelIDs ?? Set(tags.filter { $0.level == level }.map(\.id))
            if !c.tags.contains(where: ids.contains) { return false }
        }
        if ignoring != .major, let major, !c.tags.contains(major) { return false }
        if ignoring != .kind, !kinds.isEmpty {
            let pool = major.map { [$0] } ?? c.tags
            if !pool.contains(where: { t in c.kind(for: t).map(kinds.contains) ?? false }) { return false }
        }
        if ignoring != .activity, let activity {
            if activity == .lab && !c.lab { return false }
        }
        return true
    }

    enum Facet { case hours, level, major, kind, activity }
}

extension CatalogStore {
    private func levelIDs(_ f: CourseFilter) -> Set<String>? {
        f.level.map { lv in Set(tags.filter { $0.level == lv }.map(\.id)) }
    }

    func filtered(_ f: CourseFilter) -> [Course] {
        let ids = levelIDs(f)
        return courses.filter { f.matches($0, tags: tags, levelIDs: ids) }
    }

    /// أعداد التخصّصات كلّها في مرورٍ واحد على المواد (بدل مرورٍ لكلّ تخصّص)
    func majorCounts(_ f: CourseFilter) -> [String: Int] {
        var g = f; g.major = nil
        let ids = levelIDs(g)
        var out: [String: Int] = [:]
        for c in courses where g.matches(c, tags: tags, levelIDs: ids) {
            for t in c.tags { out[t, default: 0] += 1 }
        }
        return out
    }

    /// عدد ما ينتج لو اخترتَ هذا الخيار، محسوبًا على بقية التصنيفات (الشريحة الصفرية تُطفأ)
    func facetCount(_ f: CourseFilter, _ facet: CourseFilter.Facet, apply: (inout CourseFilter) -> Void) -> Int {
        var g = f
        apply(&g)
        let ids = levelIDs(g)
        return courses.reduce(0) { $0 + (g.matches($1, tags: tags, levelIDs: ids) ? 1 : 0) }
    }

    var hourOptions: [Int] { Array(Set(courses.map(\.h))).sorted() }

    func majors(for level: ProgramLevel) -> [Tag] {
        tags.filter { $0.level == level && $0.id != "pyp" }
    }
}
