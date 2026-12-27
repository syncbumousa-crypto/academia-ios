import Foundation
import Observation

/// سجلّ التكرار المتباعد وسجلّ الاختبارات لمجتمعٍ واحد.
/// الزائر يذاكر ويختبر وتُحفظ له محليًّا؛ والعضو تُرفع له إلى `udoc srs` و`udoc xt:<id>`.
/// السجلّ بصيغة الموقع نفسها (`{map:{recId:{d, ok, no, l, h, ms, t}}}`) فيقرؤه الموقع ويقرؤه التطبيق.
@MainActor
@Observable
final class StudyStore {
    let community: Community
    private(set) var records: [String: SRSRecord] = [:] { didSet { rev += 1 } }
    /// يزيد مع كلّ تغيّرٍ في السجلّ — تُبنى عليه أعدادُ المجلدات من جديد
    private(set) var rev = 0
    private(set) var exams: [ExamRecord] = []
    private var srsRev = 0
    private var dirty = false

    init(community: Community) {
        self.community = community
        records = DiskCache.load([String: SRSRecord].self, key: "srs.\(community.rawValue)") ?? [:]
        exams = DiskCache.load([ExamRecord].self, key: "exams.\(community.rawValue)") ?? []
        srsRev = LocalPrefs.get("srsrev.\(community.rawValue)", as: Int.self) ?? 0
    }

    func record(_ id: String) -> SRSRecord { records[id] ?? SRSRecord() }

    func grade(_ id: String, _ g: SRSGrade) {
        records[id] = AcademiaModel.next(record(id), grade: g)
        dirty = true
        DiskCache.save(records, key: "srs.\(community.rawValue)")
        Activity.log(answers: 1)
    }

    /// للاختبار: صواب/خطأ يُسجَّل في الذاكرة إن طُلب «السجل»
    func judge(_ id: String, right: Bool) { grade(id, right ? .good : .again) }

    var dueCount: Int { records.values.filter { !$0.isNew && $0.isDue }.count }

    // MARK: الاختبارات

    func save(_ exam: ExamRecord) {
        if let i = exams.firstIndex(where: { $0.id == exam.id }) { exams[i] = exam } else { exams.insert(exam, at: 0) }
        DiskCache.save(exams, key: "exams.\(community.rawValue)")
    }

    func deleteExam(_ id: String) {
        exams.removeAll { $0.id == id }
        DiskCache.save(exams, key: "exams.\(community.rawValue)")
        Task { _ = try? await APIClient.shared.data(.init(method: .delete, path: "/udoc", query: [.init(name: "kind", value: "xt:\(id)")], community: community)) }
    }

    // MARK: المزامنة (للعضو)

    func sync() async {
        guard TokenStore.shared.token != nil else { return }
        // ١ · اجذب السجلّ وادمجه: لكل بطاقة يعلو الأحدثُ رؤيةً
        if let r: UDocResponse = try? await APIClient.shared.json(.init(path: "/udoc", query: [.init(name: "kind", value: "srs")], community: community)) {
            srsRev = r.revision
            for (k, v) in r.data?["map"]?.object ?? [:] {
                let remote = Self.fromWeb(v)
                let local = records[k]
                if local == nil || (remote.seen ?? .distantPast) > (local!.seen ?? .distantPast) { records[k] = remote }
            }
            DiskCache.save(records, key: "srs.\(community.rawValue)")
        }
        // ٢ · ادفع إن تبدّل شيءٌ هنا — ولا يُكتب فراغٌ فوق ممتلئ
        if dirty, !records.isEmpty {
            let map = JSONValue.object(records.mapValues { Self.toWeb($0) })
            let body = UDocWrite(kind: "srs", data: .object(["map": map]), base: srsRev, force: nil)
            if let w: UDocWriteResult = try? await APIClient.shared.json(.init(method: .put, path: "/udoc", body: APIClient.body(body), community: community)) {
                srsRev = Int(w.rev?.value ?? Int64(srsRev + 1))
                dirty = false
            }
        }
        LocalPrefs.set("srsrev.\(community.rawValue)", srsRev)
        // ٣ · الاختبارات: كلٌّ في مستنده
        for e in exams where !e.synced {
            let body = UDocWrite(kind: "xt:\(e.id)", data: e.webJSON, base: nil, force: nil)
            if (try? await APIClient.shared.data(.init(method: .put, path: "/udoc", body: APIClient.body(body), community: community))) != nil {
                var s = e; s.synced = true; save(s)
            }
        }
    }

    private static let iso: DateFormatter = {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"; return f
    }()

    static func fromWeb(_ j: JSONValue) -> SRSRecord {
        var r = SRSRecord()
        r.stage = j["ms"]?.int ?? (j["i"]?.int.map { $0 > 0 ? 0 : -1 } ?? -1)
        r.due = j["d"]?.string.flatMap { iso.date(from: String($0.prefix(10))) } ?? .distantPast
        r.ok = j["ok"]?.int ?? 0
        r.no = j["no"]?.int ?? 0
        r.last = j["l"]?.int.map { $0 == 1 }
        r.history = j["h"]?.string ?? ""
        r.seen = Stamp.date(j["t"]?.double.map { Int64($0) })
        return r
    }

    static func toWeb(_ r: SRSRecord) -> JSONValue {
        let days = max(0, Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: .now), to: r.due).day ?? 0)
        var o: [String: JSONValue] = [
            "e": .number(250), "i": .number(Double(days)), "d": .string(iso.string(from: r.due)),
            "ok": .number(Double(r.ok)), "no": .number(Double(r.no)), "h": .string(r.history),
            "ms": .number(Double(r.stage)), "t": .number(Double(Stamp.ms(r.seen ?? .now)))
        ]
        if let l = r.last { o["l"] = .number(l ? 1 : 0) }
        return .object(o)
    }
}

/// اختبارٌ واحد — مستندٌ مستقلّ `xt:<id>`
struct ExamRecord: Codable, Identifiable, Hashable, Sendable {
    var id: String
    var code: String
    var postID: String
    var title: String
    var started: Date
    var finished: Date?
    var queue: [String]
    var answers: [Answer]
    var synced = false

    struct Answer: Codable, Hashable, Sendable { var id: String; var right: Bool; var ms: Int }

    var right: Int { answers.filter(\.right).count }
    var wrong: Int { answers.count - right }
    var isComplete: Bool { finished != nil }
    var percent: Int { queue.isEmpty ? 0 : Int((Double(right) / Double(queue.count) * 100).rounded()) }
    var duration: TimeInterval { (finished ?? .now).timeIntervalSince(started) }

    var webJSON: JSONValue {
        // مفكَّكٌ عمدًا: قاموسٌ واحد بأعضاءٍ ضمنية متداخلة يُثقل المدقّق
        let end: JSONValue = finished.map { JSONValue.number(Double(Stamp.ms($0))) } ?? JSONValue.null
        let ids: [JSONValue] = queue.map { JSONValue.string($0) }
        let ans: [JSONValue] = answers.map { a in
            let o: [String: JSONValue] = ["cid": .string(a.id), "right": .bool(a.right), "ms": .number(Double(a.ms))]
            return JSONValue.object(o)
        }
        let o: [String: JSONValue] = [
            "id": .string(id), "code": .string(code), "pid": .string(postID), "t": .string(title),
            "start": .number(Double(Stamp.ms(started))), "end": end,
            "ids": .array(ids), "answers": .array(ans), "src": .string("ios")
        ]
        return .object(o)
    }

    static func newID() -> String { "x" + String(UInt64.random(in: 1...UInt64.max), radix: 36).prefix(12) }
}

/// النشاط اليوميّ (لخريطة السنة في «إحصائياتي»)
enum Activity {
    static func log(answers: Int = 0, seconds: Int = 0) {
        let k = day(.now)
        var m = LocalPrefs.get("activity", as: [String: [Int]].self) ?? [:]
        var v = m[k] ?? [0, 0]
        v[0] += answers; v[1] += seconds
        m[k] = v
        LocalPrefs.set("activity", m)
    }
    static func all() -> [String: [Int]] { LocalPrefs.get("activity", as: [String: [Int]].self) ?? [:] }
    static func day(_ d: Date) -> String {
        let c = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: d)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }
}
