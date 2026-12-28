import SwiftUI

/// مساهمتي وهي تُكتب: المتنُ كما في الموقع (قاموسٌ خام — فما لا يعرفه التطبيق من حقولٍ يبقى كما هو)،
/// ووضعُها، وتُحفظ مسوّدةً في الجهاز مع كلّ تغيير حتّى تُنشر بـ«تمّ» أو تُلغى
@MainActor @Observable
final class EditDraft: Identifiable {
    let tab: CourseTab
    let sec: PostSection
    /// معرّف المساهمة المنشورة من قبل (‎nil‎ جديدة)
    let postID: String?
    private(set) var data: [String: JSONValue]
    private(set) var status: PostVisibility
    func setStatus(_ v: PostVisibility) { status = v; save() }
    /// «الدكاترة»: صفُّ الدكتور الذي أكتب عنه داخل مساهمتي
    private(set) var row = 0
    private let cacheKey: String

    private struct Saved: Codable, Sendable { var data: JSONValue; var st: String; var row: Int }

    init(tab: CourseTab, sec: PostSection, post: Post?, course: String, community: Community) {
        self.tab = tab
        self.sec = sec
        postID = post?.id
        data = post?.data?.object ?? [:]
        status = PostVisibility(rawValue: post?.st ?? "") ?? .priv      // الافتراض «خاصّة» كالموقع
        cacheKey = "draft.\(community.rawValue).\(course).\(sec.rawValue).\(post?.id ?? "new").\(post?.ts ?? 0)"
        if let s = DiskCache.kept(Saved.self, key: cacheKey), let d = s.data.object {
            data = d
            status = PostVisibility(rawValue: s.st) ?? status
            row = s.row
        }
        if tab == .src { data["tree"] = .array(Self.wholeTree(data)) }
    }

    /// الحفظ بعد نصف ثانيةٍ من آخر تغيير، وخارج خيط الواجهة: قد يكون في المتن ملفّاتٌ كبيرة
    @ObservationIgnored private var saving: Task<Void, Never>?
    private func save() {
        saving?.cancel()
        let snap = Saved(data: .object(data), st: status.rawValue, row: row), key = cacheKey
        saving = Task.detached(priority: .utility) {
            try? await Task.sleep(for: .milliseconds(500))
            if Task.isCancelled { return }
            DiskCache.keep(snap, key: key)
        }
    }
    func forget() { saving?.cancel(); DiskCache.remove(cacheKey) }

    // MARK: الحقول

    /// حقولُ ما يُكتب الآن: متنُ المساهمة، وفي «الدكاترة» صفُّ الدكتور
    var fields: [String: JSONValue] {
        get { tab == .doc ? (rows.indices.contains(row) ? rows[row].object ?? [:] : [:]) : data }
        set {
            if tab == .doc {
                var r = rows
                if r.indices.contains(row) { r[row] = .object(newValue) } else { row = r.count; r.append(.object(newValue)) }
                data["docs"] = .array(r)
            } else {
                data = newValue
            }
            save()
        }
    }
    var rows: [JSONValue] { data["docs"]?.array ?? [] }

    func text(_ k: String) -> String { fields[k]?.string ?? "" }
    func number(_ k: String) -> Double { fields[k]?.double ?? 0 }
    func list(_ k: String) -> [JSONValue] { fields[k]?.array ?? [] }
    func set(_ k: String, _ v: JSONValue) { var f = fields; f[k] = v; fields = f }
    func bind(_ k: String, max: Int = 400) -> Binding<String> {
        Binding(get: { self.text(k) }, set: { self.set(k, .string(String($0.prefix(max)))) })
    }
    func step(_ k: String, by d: Double, in r: ClosedRange<Double>) {
        set(k, .number(min(r.upperBound, Swift.max(r.lowerBound, number(k) + d))))
    }

    // MARK: الدكاترة

    /// يختار الدكتور الذي أكتب عنه: إن كان لي عنه صفٌّ فُتح، وإلّا انتقل ما أكتبه الآن إليه (كالموقع)
    func pick(_ key: String, identity: [String: JSONValue]) {
        if let i = rows.firstIndex(where: { DoctorEntry.key($0["n"]?.string ?? "") == key }) {
            if i != row, rows.indices.contains(row), Self.emptyDoctor(rows[row]) {
                var r = rows
                r.remove(at: row)
                data["docs"] = .array(r)
                row = i > row ? i - 1 : i
            } else {
                row = i
            }
            save()
            return
        }
        var f: [String: JSONValue] = rows.indices.contains(row) && !isSaved(row) ? fields : [:]
        if f.isEmpty { row = rows.count }
        for k in ["id", "n", "en", "img", "fromId", "by"] { f[k] = identity[k] }
        fields = f
    }
    /// صفوفُ الدكاترة المنشورة من قبل لا يُنقل أحدُها إلى غير صاحبه: يُفتح صفٌّ جديد
    @ObservationIgnored private var savedRows = Set<String>()
    private func isSaved(_ i: Int) -> Bool { savedRows.contains(rows[i]["n"]?.string ?? "") }
    func rememberSaved(_ names: [String]) { savedRows = Set(names) }
    func open(row i: Int) { row = i }

    static func emptyDoctor(_ j: JSONValue) -> Bool {
        let filled = ["e", "d", "bld", "room"].contains { !(j[$0]?.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        return !filled && (j["hours"]?.array ?? []).isEmpty && (j["teach"]?.double ?? 0) == 0 && (j["grade"]?.double ?? 0) == 0
    }

    // MARK: متى يُضغط «تمّ»؟ (‎isEmptyData‎ و‎srcNoTitle‎)

    private func blank(_ k: String) -> Bool { text(k).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    var canFinish: Bool {
        switch tab {
        case .info:
            return !blank("desc") || !blank("type") || !blank("lang") || !blank("book") || !blank("bookImg") || number("rel") > 0
                || list("topics").contains { !($0["name"]?.string ?? "").isEmpty || !($0["num"]?.string ?? "").isEmpty }
        case .grade: return !list("items").isEmpty || !blank("note")
        case .abs: return ["free", "dedFrom", "dedAmt", "dn", "late"].contains { number($0) > 0 }
        case .src: return !blank("title")
        case .doc: return !blank("n") && !Self.emptyDoctor(.object(fields))
        case .maydan: return false
        }
    }

    var completeness: Double {
        let j = JSONValue.object(fields)
        switch tab {
        case .info: return InfoData(j).completeness
        case .abs: return AbsView(j).completeness
        case .grade: return min(100, GradeData(j).total) / 100
        case .src: return (blank("html") ? 0 : 0.5) + (SourcesData(j, channel: sec).files.isEmpty ? 0 : 0.5)
        case .doc:
            let parts = [!blank("e"), !list("hours").isEmpty, !(blank("bld") && blank("room")), number("teach") > 0, number("grade") > 0, !blank("d")]
            return Double(parts.filter { $0 }.count) / 6
        case .maydan: return 0
        }
    }

    /// ما يُرسل
    var payload: JSONValue {
        var d = data
        if tab == .info {
            // موضوعٌ أُضيف ولم يُكتب فيه شيء لا يُرسل
            d["topics"] = .array((d["topics"]?.array ?? []).filter { !($0["name"]?.string ?? "").isEmpty || !($0["num"]?.string ?? "").isEmpty })
        }
        if tab == .doc {
            d["docs"] = .array((d["docs"]?.array ?? []).compactMap { r -> JSONValue? in
                guard var o = r.object else { return r }
                let name = o["n"]?.string ?? ""
                if Self.emptyDoctor(r) && !savedRows.contains(name) { return nil }      // دكتورٌ اختير ولم يُكتب عنه شيء
                if (o["id"]?.string ?? "").isEmpty { o["id"] = .string("dr-" + DoctorEntry.key(name)) }
                if let hs = o["hours"]?.array {
                    o["hours"] = .array(hs.filter { !OfficeHour.time($0["from"]).isEmpty || !OfficeHour.time($0["to"]).isEmpty })
                }
                return .object(o)
            })
        }
        return .object(d)
    }

    // MARK: درج المصادر (‎tree‎ و‎files‎)

    /// الشجرة كاملة: مرجعٌ بلا ملفّ يسقط، وملفٌّ بلا مرجعٍ يلحق بالجذر (‎srcTree‎)
    private static func wholeTree(_ d: [String: JSONValue]) -> [JSONValue] {
        let files = d["files"]?.object ?? [:]
        func alive(_ id: String) -> Bool {
            guard let f = files[id] else { return false }
            return !(f["name"]?.string ?? "").isEmpty || !(f["v"]?.string ?? "").isEmpty
        }
        var seen = Set<String>()
        func clean(_ xs: [JSONValue]) -> [JSONValue] {
            var out: [JSONValue] = []
            for n in xs {
                guard var o = n.object, let id = o["id"]?.string else { continue }
                if o["t"]?.string == "f" {
                    o["ch"] = .array(clean(o["ch"]?.array ?? []))
                    out.append(.object(o))
                } else if alive(id), !seen.contains(id) {
                    seen.insert(id)
                    out.append(n)
                }
            }
            return out
        }
        var tree = clean(d["tree"]?.array ?? [])
        for f in SourcesData(.object(d), channel: .srcU).files where !seen.contains(f.id) {
            tree.append(.object(["t": .string("x"), "id": .string(f.id)]))
        }
        return tree
    }

    private static func map(_ xs: [JSONValue], _ id: String, _ change: ([String: JSONValue]) -> [String: JSONValue]?) -> [JSONValue] {
        xs.compactMap { n -> JSONValue? in
            guard var o = n.object else { return n }
            if o["id"]?.string == id { return change(o).map { JSONValue.object($0) } }
            if let ch = o["ch"]?.array { o["ch"] = .array(map(ch, id, change)) }
            return .object(o)
        }
    }

    private static func newID() -> String { "s" + String(UInt64.random(in: 1...UInt64.max), radix: 36) }

    func addFile(_ f: [String: JSONValue], in folder: String?) {
        let id = Self.newID()
        var d = data
        var files = d["files"]?.object ?? [:]
        files[id] = .object(f)
        d["files"] = .object(files)
        let ref = JSONValue.object(["t": .string("x"), "id": .string(id)])
        let tree = d["tree"]?.array ?? []
        if let folder {
            d["tree"] = .array(Self.map(tree, folder) { o in
                var o = o
                o["ch"] = .array((o["ch"]?.array ?? []) + [ref])
                return o
            })
        } else {
            d["tree"] = .array(tree + [ref])
        }
        fields = d
    }

    /// مجلدٌ جديد في الجذر بأوّل لونٍ لم يُستعمل
    func addFolder(_ name: String) {
        let tree = data["tree"]?.array ?? []
        let used = Set(tree.compactMap { $0["t"]?.string == "f" ? $0["ci"]?.int : nil })
        let ci = SourcesData.folderColors.indices.first { !used.contains($0) } ?? tree.count % SourcesData.folderColors.count
        let node = JSONValue.object(["t": .string("f"), "id": .string(Self.newID()), "name": .string(String(name.prefix(80))),
                                     "ci": .number(Double(ci)), "ch": .array([])])
        set("tree", .array([node] + tree))
    }

    func rename(_ n: SourceNode, to name: String) {
        var d = data
        if n.isFolder {
            d["tree"] = .array(Self.map(d["tree"]?.array ?? [], n.id) { o in var o = o; o["name"] = .string(String(name.prefix(80))); return o })
        } else {
            var files = d["files"]?.object ?? [:]
            var f = files[n.id]?.object ?? [:]
            f["name"] = .string(String(name.prefix(120)))
            files[n.id] = .object(f)
            d["files"] = .object(files)
        }
        fields = d
    }

    func paint(_ id: String, color: Int?, emoji: String?) {
        set("tree", .array(Self.map(data["tree"]?.array ?? [], id) { o in
            var o = o
            if let color { o["ci"] = .number(Double(color)); o["em"] = nil }
            if let emoji { o["em"] = .string(emoji) }
            return o
        }))
    }

    /// حذفُ مجلدٍ يحذف ملفّاته معه
    func remove(_ n: SourceNode) {
        var d = data
        var files = d["files"]?.object ?? [:]
        func drop(_ x: SourceNode) { if x.isFolder { x.children.forEach(drop) } else { files[x.id] = nil } }
        drop(n)
        d["files"] = .object(files)
        d["tree"] = .array(Self.map(d["tree"]?.array ?? [], n.id) { _ in nil })
        fields = d
    }
}
