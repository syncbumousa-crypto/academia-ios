import Foundation

/// اختبارٌ واحد: مستندٌ مستقلٌّ في الحساب (`xt:<id>`) بصيغة الموقع حرفًا — يُبدأ هنا ويُكمَل أو يُراجَع هناك، والعكس
struct ExamRecord: Codable, Identifiable, Hashable, Sendable {
    /// حكمٌ على وجه بطاقة: `id` الوجهُ (`cid#وجه`)، و`p` الخيارُ المختار في المتعدّد
    struct Answer: Codable, Hashable, Sendable {
        var id: String
        var cid: String
        var redo: Bool
        var ok: Bool
        var ms: Int
        var p: Int? = nil
    }

    var id: String
    var ts: Date
    var code: String
    var pid: String
    var who = ""
    /// ما اختُبر فيه (للتطبيق — الموقعُ لا يكتبه)
    var title = ""
    /// البطائقُ التي حُدِّدت، وإعداداتُها يومَها
    var ids: [String] = []
    var set: JSONValue = .object([:])
    var done = false
    var ans: [Answer] = []
    /// ما قُعد به على الأسئلة وحدَها، بأجزاء الألف
    var spent = 0
    var at = 0
    var n = 0
    /// طابورُه كما بُدئ، وطريقةُ عرضه
    var qs: [String] = []
    var view = "one"
    /// حالُ الجلسة لما لم يكتمل
    var run: JSONValue? = nil

    // على الجهاز وحدَه
    /// بلغ الحسابَ كما هو الآن · هو في الحساب · جاء خفيفًا بلا طابوره
    var sent = false
    var stored = false
    var light = false

    static func newID() -> String {
        let r = String(UInt64.random(in: 0..<1_679_616), radix: 36)
        return "x" + String(Stamp.ms(), radix: 36) + String(repeating: "0", count: max(0, 4 - r.count)) + r
    }

    // MARK: حصادُه

    struct Score: Hashable { let n: Int, ok: Int, no: Int
        var percent: Int {
            if n == 0 { return 0 }
            let part: Double = Double(ok) / Double(n) * 100
            return Int(part.rounded())
        }
    }

    /// أوّلُ إجابةٍ لكلّ سؤال: الإعادةُ تعليمٌ لا امتحان
    var first: [Answer] {
        var seen = Set<String>()
        return ans.filter { seen.insert($0.id).inserted }
    }
    /// `whole`: والمتروكُ بلا جوابٍ في المقام كذلك (سجلُّ البنك)
    func score(whole: Bool = false) -> Score {
        let f = first, ok = f.filter(\.ok).count
        return Score(n: whole ? max(qs.count, f.count) : f.count, ok: ok, no: f.count - ok)
    }

    /// الأبعدُ شوطًا يغلب: اكتمل، أو أجاب أكثر
    func ahead(of o: ExamRecord) -> Bool { done != o.done ? done : ans.count > o.ans.count }

    // MARK: صيغةُ الموقع

    var web: JSONValue {
        let list: [JSONValue] = ans.map { a in
            var o: [String: JSONValue] = ["id": .string(a.id), "cid": .string(a.cid), "redo": .bool(a.redo), "ok": .bool(a.ok), "ms": .number(Double(a.ms))]
            if let p = a.p { o["p"] = .number(Double(p)) }
            return .object(o)
        }
        var o: [String: JSONValue] = ["id": .string(id), "ts": .number(Double(Stamp.ms(ts))), "code": .string(code), "pid": .string(pid), "who": .string(who)]
        o["ids"] = .array(ids.map { JSONValue.string($0) })
        o["set"] = set
        o["done"] = .bool(done)
        o["ans"] = .array(list)
        o["spent"] = .number(Double(spent))
        o["at"] = .number(Double(at))
        o["n"] = .number(Double(n))
        o["qs"] = .array(qs.map { JSONValue.string($0) })
        o["view"] = .string(view)
        o["run"] = run ?? .null
        if !title.isEmpty { o["t"] = .string(title) }
        return .object(o)
    }

    init(id: String, ts: Date, code: String, pid: String) { self.id = id; self.ts = ts; self.code = code; self.pid = pid }

    /// وثيقةٌ من الحساب — ‎nil‎: ليست بصيغة الموقع
    init?(web j: JSONValue) {
        guard let id = j["id"]?.string, let t = j["ts"]?.double, let when = Stamp.date(Int64(t)) else { return nil }
        self.init(id: id, ts: when, code: j["code"]?.string ?? "", pid: j["pid"]?.string ?? "")
        who = j["who"]?.string ?? ""
        title = j["t"]?.string ?? ""
        ids = (j["ids"]?.array ?? []).compactMap(\.string)
        set = j["set"] ?? .object([:])
        done = j["done"]?.bool ?? false
        ans = (j["ans"]?.array ?? []).compactMap { a in
            guard let x = a["id"]?.string else { return nil }
            return Answer(id: x, cid: a["cid"]?.string ?? x, redo: a["redo"]?.bool ?? false, ok: a["ok"]?.bool ?? false, ms: a["ms"]?.int ?? 0, p: a["p"]?.int)
        }
        spent = j["spent"]?.int ?? 0
        at = j["at"]?.int ?? 0
        n = j["n"]?.int ?? 0
        qs = (j["qs"]?.array ?? []).compactMap(\.string)
        view = j["view"]?.string ?? "one"
        if let r = j["run"], r != .null { run = r }
        sent = true
        stored = true
    }
}

/// ما كان التطبيقُ يكتبه قبل صيغة الموقع — يُحوَّل مرّةً ويُرفع من جديدٍ فوق وثيقته القديمة
struct OldExamRecord: Codable {
    struct Answer: Codable { var id: String; var right: Bool; var ms: Int }
    var id: String
    var code: String
    var postID: String
    var title: String
    var started: Date
    var finished: Date?
    var queue: [String]
    var answers: [Answer]

    var now: ExamRecord {
        var r = ExamRecord(id: id, ts: started, code: code, pid: postID)
        r.title = title
        r.ids = queue
        r.qs = queue.map { $0 + "#1" }
        r.ans = answers.map { .init(id: $0.id + "#1", cid: $0.id, redo: false, ok: $0.right, ms: $0.ms) }
        r.spent = answers.reduce(0) { $0 + $1.ms }
        r.done = finished != nil
        r.at = answers.count
        r.n = queue.count
        return r
    }
}
