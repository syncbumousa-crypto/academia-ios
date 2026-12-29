import Foundation
import Observation

/// سجلُّ التكرار المتباعد وسجلُّ الاختبارات لمجتمعٍ واحد.
/// الزائر يذاكر ويختبر وتُحفظ له محليًّا؛ والعضو تُرفع له إلى `udoc srs` و`udoc xt:<id>`.
/// وكلاهما بصيغة الموقع نفسها، فيقرؤه الموقع ويقرؤه التطبيق.
@MainActor
@Observable
final class StudyStore {
    let community: Community
    private(set) var records: [String: SRSRecord] = [:] { didSet { rev += 1 } }
    /// يزيد مع كلّ تغيّرٍ في السجلّ — تُبنى عليه أعدادُ المجلدات من جديد
    private(set) var rev = 0
    private(set) var exams: [ExamRecord] = []
    /// دورةُ ذاكرته كما ضبطها في الموقع
    private(set) var cycle = MemoryCycle.standard
    /// علمُ كلّ سؤال (‎1…6‎)، وما اختِير من خيارات كلّ سؤالٍ على هذا الجهاز
    private(set) var flags: [String: Int] = [:]
    private(set) var picks: [String: [String: Int]] = [:]
    /// حُذف هنا ولم يبلغ الحسابَ بعد
    @ObservationIgnored private var gone: Set<String> = []
    @ObservationIgnored private var srsRev = 0
    /// في السجلّ ما لم يبلغ الحسابَ بعد — ويبقى مكتوبًا لو أُغلق التطبيق
    @ObservationIgnored private var dirty = false { didSet { if dirty != oldValue { LocalPrefs.set("srsdirty.\(community.rawValue)", dirty) } } }
    @ObservationIgnored private var examsRead = false

    private var key: String { community.rawValue }

    init(community: Community) {
        self.community = community
        let k = community.rawValue
        records = DiskCache.kept([String: SRSRecord].self, key: "srs.\(k)") ?? [:]
        cycle = LocalPrefs.get("mcs.\(k)", as: MemoryCycle.self) ?? .standard
        flags = LocalPrefs.get("flags.\(k)", as: [String: Int].self) ?? [:]
        picks = DiskCache.kept([String: [String: Int]].self, key: "picks.\(k)") ?? [:]
        gone = LocalPrefs.get("xtgone.\(k)", as: Set<String>.self) ?? []
        srsRev = LocalPrefs.get("srsrev.\(k)", as: Int.self) ?? 0
        dirty = LocalPrefs.get("srsdirty.\(k)", as: Bool.self) ?? false
        if let xs = DiskCache.kept([ExamRecord].self, key: "xt.\(k)") { exams = xs }
        else if let old = DiskCache.kept([OldExamRecord].self, key: "exams.\(k)") {
            exams = old.map(\.now).sorted { $0.ts > $1.ts }
            DiskCache.keep(exams, key: "xt.\(k)")
        }
    }

    // MARK: المذاكرة

    func record(_ id: String) -> SRSRecord { records[id] ?? SRSRecord() }

    /// كلُّ حكمٍ يُحصى، صوابًا كان أو خطأً
    func tally(_ id: String, right: Bool) { put(id, AcademiaModel.tally(record(id), right: right)); Activity.log(answers: 1) }
    /// والجدولةُ وحدَها
    func schedule(_ id: String, right: Bool) { put(id, AcademiaModel.plan(record(id), right: right, cycle: cycle)) }
    /// تُردُّ الجدولةُ إلى ما كانت، والعدُّ باقٍ
    func unschedule(_ id: String, to was: SRSRecord?) {
        var r = record(id)
        let w = was ?? SRSRecord()
        r.stage = w.stage; r.due = w.due; r.every = w.every; r.span = w.span; r.ease = w.ease; r.plan = w.plan
        put(id, r)
    }
    private func put(_ id: String, _ r: SRSRecord) {
        records[id] = r
        dirty = true
        DiskCache.keep(records, key: "srs.\(key)")
    }

    func flag(_ id: String, _ v: Int) {
        flags[id] = flags[id] == v ? nil : v
        LocalPrefs.set("flags.\(key)", flags)
    }
    /// اختار هذا الخيار: يُعدّ في توزيع الأجوبة
    func picked(_ id: String, _ i: Int) {
        picks[id, default: [:]][String(i), default: 0] += 1
        DiskCache.keep(picks, key: "picks.\(key)")
    }

    // MARK: الاختبارات

    /// يُقيَّد مع كلّ حكم: من خرج في منتصفه يجد ما بلغه
    func save(_ e: ExamRecord) {
        var x = e
        x.sent = false
        if let i = exams.firstIndex(where: { $0.id == e.id }) { x.stored = exams[i].stored; exams[i] = x } else { exams.insert(x, at: 0) }
        // الثلاثون للزائر وحدَه: لا حسابَ يحفظ له
        if TokenStore.shared.token == nil, exams.count > 30 { exams.removeLast(exams.count - 30) }
        keep()
    }

    func deleteExam(_ id: String) {
        let had = exams.first { $0.id == id }?.stored == true
        exams.removeAll { $0.id == id }
        keep()
        guard had else { return }
        gone.insert(id)
        LocalPrefs.set("xtgone.\(key)", gone)
        Task { await pushExams() }
    }

    private func keep() { DiskCache.keep(exams, key: "xt.\(key)") }

    /// ما جاء خفيفًا يُجلب بطابوره قبل أن يُكمَل
    func full(_ id: String) async -> ExamRecord? {
        guard let i = exams.firstIndex(where: { $0.id == id }) else { return nil }
        guard exams[i].light else { return exams[i] }
        guard let r: UDocResponse = try? await APIClient.shared.json(.init(path: "/udoc", query: [.init(name: "kind", value: "xt:\(id)")], community: community)),
              let d = r.data, let e = ExamRecord(web: d), e.id == id, let k = exams.firstIndex(where: { $0.id == id }) else { return nil }
        exams[k] = e
        keep()
        return e
    }

    /// الدمجُ اتّحادٌ لا ترجيح: ما في الحساب وما هنا يجتمعان، والأبعدُ شوطًا يغلب، وما حُذف من جهازٍ آخر يُحذف هنا
    func pullExams() async {
        struct R: Decodable { struct Item: Decodable { let data: JSONValue?; let big: Bool? }; let list: [Item] }
        guard TokenStore.shared.token != nil else { return }
        guard let r: R = try? await APIClient.shared.json(.init(path: "/udoc", query: [.init(name: "list", value: "xt")], community: community)) else { return }
        examsRead = true
        var out = exams
        var there = Set<String>()
        for it in r.list {
            guard let d = it.data, let id = d["id"]?.string else { continue }
            there.insert(id)
            if gone.contains(id) { continue }
            let i = out.firstIndex { $0.id == id }
            // وثيقةٌ كتبها التطبيقُ بصيغته القديمة: تبقى نسختُنا وتُرفع فوقها
            guard var e = ExamRecord(web: d) else { if let i { out[i].stored = true; out[i].sent = false }; continue }
            e.light = it.big ?? false
            guard let i else { out.append(e); continue }
            if e.ahead(of: out[i]) { out[i] = e } else { out[i].stored = true }
        }
        out.removeAll { $0.stored && !there.contains($0.id) }
        out.sort { $0.ts > $1.ts }
        guard out != exams else { return }
        exams = out
        keep()
    }

    func pushExams() async {
        guard TokenStore.shared.token != nil else { return }
        for id in gone {
            guard (try? await APIClient.shared.data(.init(method: .delete, path: "/udoc", query: [.init(name: "kind", value: "xt:\(id)")], community: community))) != nil else { break }
            gone.remove(id)
        }
        LocalPrefs.set("xtgone.\(key)", gone)
        // ولا يُدفع قبل جذب: من لم يقرأ لا يعرف ما حُذف في جهازٍ آخر
        if !examsRead { await pullExams() }
        guard examsRead else { return }
        for e in exams where !e.sent && !e.light && !DemoPosts.owns(e.pid) {
            let body = UDocWrite(kind: "xt:\(e.id)", data: e.web, base: nil, force: nil)
            guard (try? await APIClient.shared.data(.init(method: .put, path: "/udoc", body: APIClient.body(body), community: community))) != nil else { return }
            // ما تبدّل في أثناء الرفع يبقى لما بعده
            if let i = exams.firstIndex(where: { $0.id == e.id }) { exams[i].stored = true; if exams[i] == mark(e) { exams[i].sent = true } }
        }
        keep()
    }
    private func mark(_ e: ExamRecord) -> ExamRecord { var x = e; x.stored = true; return x }

    // MARK: المزامنة (للعضو)

    /// ما ضبطه في الموقع ويحتاجه التطبيق: دورةُ ذاكرته، ولغتاه — تُقرأ ولا تُكتب
    private func pullPrefs() async {
        guard let r: UDocResponse = try? await APIClient.shared.json(.init(path: "/udoc", query: [.init(name: "kind", value: "prefs")], community: community)),
              let st = r.data?["st"] else { return }
        let c = MemoryCycle(web: st["mcs"]) ?? .standard
        if c != cycle { cycle = c; LocalPrefs.set("mcs.\(key)", c) }
        Langs.adopt(st["lnP"]?["p"]?.string, st["lnP"]?["s"]?.string)
    }

    func sync() async {
        guard TokenStore.shared.token != nil else { return }
        await pullPrefs()
        // ١ · اجذب السجلّ وادمجه: لكل بطاقة يعلو الأحدثُ رؤيةً
        if let r: UDocResponse = try? await APIClient.shared.json(.init(path: "/udoc", query: [.init(name: "kind", value: "srs")], community: community)) {
            srsRev = r.revision
            var now = records
            for (k, v) in r.data?["map"]?.object ?? [:] {
                let remote = Self.fromWeb(v)
                if let local = now[k], (local.seen ?? .distantPast) >= (remote.seen ?? .distantPast) { continue }
                now[k] = remote
            }
            if now != records { records = now; DiskCache.keep(records, key: "srs.\(key)") }
        }
        // ٢ · ادفع إن تبدّل شيءٌ هنا — ولا يُكتب فراغٌ فوق ممتلئ
        // ومذاكرةُ العيّنات على الجهاز وحدَه
        let mine = records.filter { !DemoPosts.owns($0.key) }
        if dirty, !mine.isEmpty {
            let map = JSONValue.object(mine.mapValues { Self.toWeb($0) })
            let body = UDocWrite(kind: "srs", data: .object(["map": map]), base: srsRev, force: nil)
            if let w: UDocWriteResult = try? await APIClient.shared.json(.init(method: .put, path: "/udoc", body: APIClient.body(body), community: community)) {
                srsRev = Int(w.rev?.value ?? Int64(srsRev + 1))
                dirty = false
            }
        }
        LocalPrefs.set("srsrev.\(key)", srsRev)
        // ٣ · الاختبارات: كلٌّ في مستنده
        await pullExams()
        await pushExams()
    }

    private static let iso: DateFormatter = {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"; return f
    }()

    static func fromWeb(_ j: JSONValue) -> SRSRecord {
        var r = SRSRecord()
        if let ms = j["ms"]?.int { r.stage = ms; r.span = j["mn"]?.int ?? 4; r.plan = j["mv"]?.int }
        r.every = j["i"]?.int
        r.ease = j["e"]?.int
        r.due = j["d"]?.string.flatMap { iso.date(from: String($0.prefix(10))) } ?? .distantPast
        r.ok = j["ok"]?.int ?? 0
        r.no = j["no"]?.int ?? 0
        r.last = j["l"]?.int.map { $0 == 1 }
        r.history = j["h"]?.string ?? ""
        r.seen = Stamp.date(j["t"]?.double.map { Int64($0) }) ?? .distantPast
        return r
    }

    static func toWeb(_ r: SRSRecord) -> JSONValue {
        var o: [String: JSONValue] = [
            "ok": .number(Double(r.ok)), "no": .number(Double(r.no)), "h": .string(r.history), "t": .number(Double(Stamp.ms(r.seen ?? .now)))
        ]
        if let l = r.last { o["l"] = .number(l ? 1 : 0) }
        // عُدَّ ولمّا يُجدوَل: لا جدولةَ تُخترع له
        guard r.due > .distantPast else { return .object(o) }
        let days = max(0, Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: .now), to: r.due).day ?? 0)
        o["e"] = .number(Double(r.ease ?? 250))
        o["i"] = .number(Double(r.every ?? days))
        o["d"] = .string(iso.string(from: r.due))
        if !r.isOld { o["ms"] = .number(Double(r.stage)); o["mn"] = .number(Double(r.span ?? 4)); o["mv"] = .number(Double(r.plan ?? 0)) }
        return .object(o)
    }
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
