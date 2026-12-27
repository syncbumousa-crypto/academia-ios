import SwiftUI
import Observation

/// ما يختاره القارئُ في نافذة «اختبر نفسك» — يبقى كما تركه (إلّا الطريقة: تُسأل كلَّ مرّة)
struct ExamSettings: Codable, Hashable {
    enum Scope: String, Codable, CaseIterable { case all, sel, new, wrong, old }
    enum Side: String, Codable, CaseIterable { case front, back, mix, both }
    /// ورقيٌّ أمامك · رقميّ · ورقيٌّ في قاعة الاختبار
    enum Mode: String, Codable, CaseIterable, Identifiable { case paper, digital, sim
        var id: String { rawValue }
        var glyph: String { "x-" + rawValue }
        var title: String {
            switch self {
            case .paper: return L("ورقي", "Paper")
            case .digital: return L("رقمي", "Digital")
            case .sim: return L("ورقي بالمسلخ", "Paper on Almaslakh")
            }
        }
    }

    var scope: Scope = .sel
    /// ما أخطأتَ فيه كم مرّة، وما مرّ على اختبارك به كم يومًا
    var wrongTimes = 1
    var oldDays = 7
    /// أنواعٌ أُطفئت
    var off: Set<String> = []
    // الأسئلة
    var together = false
    var withOptions = true
    var side: Side = .front
    /// أنواعٌ تأتي أوجهُها المترابطةُ وراء بعض (وغيرُها بعيدةٌ عن بعضها)
    var near: Set<String> = []
    var random = false
    var randomOptions = false
    // الأجوبة
    var repeatWrong = true
    /// ‎0‎: بأبعد مجال
    var repeatAfter = 3
    // المؤقّت
    var timed = false
    var perQuestion = false
    var seconds = 45
    var minutes = 25
    var pauseOnAnswer = true
    var record = true
    var mode: Mode?
    // تفضيلُ الجهاز في أثناء الاختبار: الصوتُ والرحلة
    var soundAsk = true, soundAnswer = true, soundVerdict = true, soundSecond = false, soundMinute = false
    var line = true, count = true

    enum CodingKeys: String, CodingKey {
        case scope, wrongTimes, oldDays, off, together, withOptions, side, near, random, randomOptions, repeatWrong, repeatAfter
        case timed, perQuestion, seconds, minutes, pauseOnAnswer, record, mode
        case soundAsk, soundAnswer, soundVerdict, soundSecond, soundMinute, line, count
    }

    init() {}
    /// ما لا يعرفه المحفوظُ القديم يبقى على أصله
    init(from decoder: Decoder) throws {
        self.init()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func get<T: Decodable>(_ k: CodingKeys, _ v: inout T) { if let x = try? c.decode(T.self, forKey: k) { v = x } }
        get(.scope, &scope); get(.wrongTimes, &wrongTimes); get(.oldDays, &oldDays); get(.off, &off)
        get(.together, &together); get(.withOptions, &withOptions); get(.side, &side); get(.near, &near)
        get(.random, &random); get(.randomOptions, &randomOptions); get(.repeatWrong, &repeatWrong); get(.repeatAfter, &repeatAfter)
        get(.timed, &timed); get(.perQuestion, &perQuestion); get(.seconds, &seconds); get(.minutes, &minutes)
        get(.pauseOnAnswer, &pauseOnAnswer); get(.record, &record)
        mode = try? c.decode(Mode.self, forKey: .mode)
        get(.soundAsk, &soundAsk); get(.soundAnswer, &soundAnswer); get(.soundVerdict, &soundVerdict)
        get(.soundSecond, &soundSecond); get(.soundMinute, &soundMinute); get(.line, &line); get(.count, &count)
    }

    static func load() -> ExamSettings {
        var o = LocalPrefs.get("maydan.exam", as: ExamSettings.self) ?? ExamSettings()
        o.mode = nil
        return o
    }
    func save() { LocalPrefs.set("maydan.exam", self) }

    // MARK: صيغةُ الموقع في سجلّ الاختبار

    var web: JSONValue {
        func t(_ s: String) -> JSONValue { .string(s) }
        func n(_ i: Int) -> JSONValue { .number(Double(i)) }
        func kin(_ k: String) -> JSONValue { .string(near.contains(k) ? "near" : "far") }
        var o: [String: JSONValue] = [:]
        o["kopt"] = .object(["q": t(withOptions ? "with" : "without"), "c": t(side.rawValue), "cloze": t("each"), "io": t("each")])
        o["kin"] = .object(["c": kin("c"), "cloze": kin("cloze"), "io": kin("io")])
        o["scope"] = t(scope.rawValue); o["wrongN"] = n(wrongTimes); o["oldD"] = n(oldDays)
        o["order"] = t(random ? "shuffle" : "tree"); o["qChoices"] = t(randomOptions ? "shuffle" : "fixed")
        o["view"] = t(together ? "all" : "one"); o["again"] = .bool(repeatWrong)
        o["againAfter"] = repeatAfter == 0 ? t("far") : n(repeatAfter)
        o["timer"] = t(!timed ? "off" : perQuestion ? "perq" : "total"); o["tsec"] = n(seconds); o["tmin"] = n(minutes)
        o["tpause"] = .bool(pauseOnAnswer); o["record"] = .bool(record); o["mode"] = t(mode?.rawValue ?? "")
        o["sndQ"] = .bool(soundAsk); o["sndA"] = .bool(soundAnswer); o["sndJg"] = .bool(soundVerdict)
        o["sndSec"] = .bool(soundSecond); o["sndMin"] = .bool(soundMinute)
        o["jrLine"] = .bool(line); o["jrDone"] = .bool(count)
        return .object(o)
    }

    /// إعداداتُ اختبارٍ مضى تُردّ فوق ما هنا
    func back(_ j: JSONValue) -> ExamSettings {
        var o = self
        if let s = j["scope"]?.string.flatMap(Scope.init) { o.scope = s }
        if let v = j["wrongN"]?.int { o.wrongTimes = v }
        if let v = j["oldD"]?.int { o.oldDays = v }
        if let v = j["kopt"]?["q"]?.string { o.withOptions = v != "without" }
        if let v = j["kopt"]?["c"]?.string.flatMap(Side.init) { o.side = v }
        if let k = j["kin"]?.object { o.near = Set(k.filter { $0.value.string == "near" }.keys) }
        if let v = j["order"]?.string { o.random = v == "shuffle" }
        if let v = j["qChoices"]?.string { o.randomOptions = v == "shuffle" }
        if let v = j["view"]?.string { o.together = v == "all" }
        if let v = j["again"]?.bool { o.repeatWrong = v }
        if let v = j["againAfter"] { o.repeatAfter = v.int ?? 0 }
        if let v = j["timer"]?.string { o.timed = v != "off"; if v != "off" { o.perQuestion = v == "perq" } }
        if let v = j["tsec"]?.int { o.seconds = v }
        if let v = j["tmin"]?.int { o.minutes = v }
        if let v = j["tpause"]?.bool { o.pauseOnAnswer = v }
        if let v = j["record"]?.bool { o.record = v }
        o.mode = j["mode"]?.string.flatMap(Mode.init)
        return o
    }
}

/// بطاقةٌ يُختبر بها: سؤالٌ بخيارات، أو وجهان، أو فراغٌ، أو صورةٌ أُخفي بعضها
struct ExamItem: Identifiable, Hashable {
    enum Kind: String, CaseIterable { case q, c, cloze, io
        var glyph: String { self == .q ? "k-q" : self == .c ? "k-c" : self == .cloze ? "k-cloze" : "k-io" }
        var title: String {
            switch self {
            case .q: return L("متعدد", "Choices")
            case .c: return L("وجهين", "Two-sided")
            case .cloze: return L("فراغ", "Blank")
            case .io: return L("إخفاء", "Occlusion")
            }
        }
    }
    let id: String
    let record: String
    let kind: Kind
    private(set) var front: String
    private(set) var back: String
    private(set) var options: [String]
    /// لغتُه، ونسخُه بغيرها، وخياراتُه كما كُتبت
    let tongue: String?
    private let tongues: [String: PackNode.Side]
    private let sheet: String
    let correct: Int?
    let note: String?
    let polled: PackNode.Polled?
    let seal: PackNode.Seal
    /// أرقامُ أوجهها: فراغاتٌ أو أقنعةٌ برقمٍ واحدٍ وجهٌ واحد
    let faces: [Int]

    init?(_ n: PackNode) {
        switch n {
        case .question(let q):
            id = q.id; record = q.recordID; front = q.stem; note = q.explanation; polled = q.polled; seal = q.seal
            kind = q.type == .cloze ? .cloze : q.type == .io ? .io : .q
            options = kind == .q ? q.options : []
            correct = kind == .q ? q.correct : nil
            back = options.isEmpty ? q.optionsHTML : ""
            sheet = q.optionsHTML; tongues = [:]
            tongue = Langs.detect(q.stem + " " + q.optionsHTML)
        case .card(let c):
            id = c.id; record = c.recordID; front = c.front; back = c.back; options = []; correct = nil; note = nil; polled = c.polled; seal = c.seal
            kind = c.type == .cloze ? .cloze : c.type == .io ? .io : .c
            sheet = c.back; tongues = c.tongues
            tongue = c.lang ?? Langs.detect(c.front + " " + c.back)
        default: return nil
        }
        switch kind {
        case .cloze: faces = RichDoc.of(front).clozes.union(RichDoc.of(back).clozes).sorted()
        case .io: faces = RichDoc.of(front).masks.sorted()
        default: faces = []
        }
    }

    /// بلغةٍ أخرى: نسخةُ صاحبه، وإلّا ترجمةٌ آليّة (`from` لغةُ أصلها، ومكانَ ما لم يصل سطران لامعان)
    @MainActor func said(_ to: String, _ source: Translator.Source, _ community: Community) -> (item: ExamItem, from: String?, waiting: Bool) {
        guard let src = tongue, src != to else { return (self, nil, false) }
        var out = self, machine = false, waiting = false
        func turn(_ text: String, _ own: String?) -> String? {
            if let own, !own.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return own }
            guard let l = Langs.detect(text), l != to else { return nil }
            switch Translator.shared.ask(text, to: to, source, community) {
            case .text(let t): machine = true; return t
            case .waiting: waiting = true; return Translator.pending
            case .none: return nil
            }
        }
        if let f = turn(front, tongues[to]?.front) { out.front = f }
        if kind == .q, !options.isEmpty {
            if let b = turn(sheet, nil) {
                let xs = b == Translator.pending ? options.map { _ in Translator.pending } : HTMLText.listItems(b)
                if xs.count == options.count { out.options = xs }
            }
        } else if let b = turn(back, tongues[to]?.back) { out.back = b }
        return (out, machine && !waiting ? src : nil, waiting)
    }
}

/// سؤالٌ في الطابور: وجهٌ من بطاقة. ومعرّفُه `cid#وجه` كما في الموقع
struct ExamUnit: Identifiable, Hashable {
    var item: ExamItem
    let face: Int
    var id: String { item.record + "#" + String(face) }
    var cid: String { item.record }
    /// رقمُ الفراغ أو القناع الذي يُسأل عنه
    var number: Int? { item.faces.indices.contains(face - 1) ? item.faces[face - 1] : nil }
    /// الظهرُ يسأل والوجهُ يجيب
    var swapped: Bool { item.kind == .c && face == 2 }

    var ask: String { swapped ? item.back : item.front }
    var answer: String { swapped ? item.front : item.back }
}

/// بناءُ الطابور: ما دخل من البطائق، وظهورُ كلّ نوع، والترتيبُ والتفريق
enum ExamQueue {
    static func units(_ items: [ExamItem], _ o: ExamSettings) -> [ExamUnit] {
        items.enumerated().flatMap { i, it -> [ExamUnit] in
            switch it.kind {
            case .q: return [ExamUnit(item: it, face: 1)]
            case .c:
                // ما لا ظهرَ له لا يُقلب
                guard !it.back.isEmpty else { return [ExamUnit(item: it, face: 1)] }
                switch o.side {
                case .front: return [ExamUnit(item: it, face: 1)]
                case .back: return [ExamUnit(item: it, face: 2)]
                case .mix: return [ExamUnit(item: it, face: i % 2 == 1 ? 2 : 1)]
                case .both: return [ExamUnit(item: it, face: 1), ExamUnit(item: it, face: 2)]
                }
            case .cloze, .io: return (1...max(1, it.faces.count)).map { ExamUnit(item: it, face: $0) }
            }
        }
    }

    static func build(_ items: [ExamItem], _ o: ExamSettings) -> [ExamUnit] {
        var xs = units(items.filter { !o.off.contains($0.kind.rawValue) }, o)
        if o.random { xs.shuffle() }
        // من طُلب بقاؤه وراء بعضه كتلةٌ واحدةٌ في عين الموزّع
        var blocks: [[ExamUnit]] = []
        var at: [String: Int] = [:]
        for u in xs {
            if !o.near.contains(u.item.kind.rawValue) { blocks.append([u]); continue }
            if let i = at[u.cid] { blocks[i].append(u) } else { at[u.cid] = blocks.count; blocks.append([u]) }
        }
        return spread(blocks).flatMap { $0 }
    }

    /// أوجهُ البطاقة الواحدة تتباعد بخطوةٍ واحدة، وما له وجهٌ واحدٌ يبقى على ترتيبه
    private static func spread(_ blocks: [[ExamUnit]]) -> [[ExamUnit]] {
        let n = blocks.count
        var family: [String: [Int]] = [:]
        for (i, b) in blocks.enumerated() { family[b[0].cid, default: []].append(i) }
        guard n > 2, family.values.contains(where: { $0.count > 1 }) else { return blocks }
        var place = [Double](repeating: 0, count: n)
        for xs in family.values {
            let step = Double(n) / Double(xs.count), first = Double(xs[0])
            for (j, i) in xs.enumerated() {
                let p = first + Double(j) * step
                place[i] = xs.count == 1 ? Double(i) : p >= Double(n) ? p - Double(n) : p
            }
        }
        var out = blocks.indices.sorted { place[$0] != place[$1] ? place[$0] < place[$1] : $0 < $1 }.map { blocks[$0] }
        // متلاصقان من بطاقةٍ واحدة: يُبدَّل أحدُهما بأقرب صفٍّ يصلح به الموضعان
        func id(_ i: Int) -> String? { out.indices.contains(i) ? out[i][0].cid : nil }
        func fits(_ i: Int) -> Bool { id(i) != id(i - 1) && id(i) != id(i + 1) }
        for i in 1..<n where id(i) == id(i - 1) {
            search: for d in 2..<n {
                for j in [i + d, i - d] where out.indices.contains(j) && id(j) != id(i) {
                    out.swapAt(i, j)
                    if fits(i), fits(j) { break search }
                    out.swapAt(i, j)
                }
            }
        }
        return out
    }
}

/// جلسةُ اختبارٍ واحدة: الطابورُ يُمشى سؤالًا سؤالًا، أو تُعرض أسئلتُه سويّةً ولكلٍّ حالُه — أو مراجعةُ ما مضى
@MainActor
@Observable
final class ExamRun: Identifiable {
    enum Phase: String { case ask, pick, show }
    enum Stage { case run, done, review }
    struct Turn: Identifiable, Hashable {
        let id: Int
        let unit: ExamUnit
        var redo = false
        /// ترتيبُ الخيارات على الشاشة
        var order: [Int]
    }
    /// حالُ سؤالٍ واحد في «سويّة»
    struct Spot: Hashable { var phase: Phase = .ask; var pick: Int?; var right: Bool? }

    let id = UUID()
    var settings: ExamSettings
    private(set) var turns: [Turn]
    private(set) var index = 0
    private(set) var phase: Phase = .ask
    private(set) var pick: Int?
    /// الحكمُ على السؤال الذي بين يديك
    private(set) var verdict: Bool?
    private(set) var spots: [Int: Spot] = [:]
    private(set) var stage: Stage = .run
    private(set) var answers: [ExamRecord.Answer] = []
    private(set) var wrong: [String] = []
    private(set) var left = 0
    private(set) var total = 0
    private(set) var record: ExamRecord

    @ObservationIgnored private var spent = 0.0
    @ObservationIgnored private var since: Date?
    /// ما قُعد به على هذا السؤال وحدَه
    @ObservationIgnored private var here = 0.0
    @ObservationIgnored private var lastAt = Date.now
    @ObservationIgnored private var before: [String: SRSRecord] = [:]
    @ObservationIgnored private var bad: Set<String> = []
    @ObservationIgnored private var next = 0
    @ObservationIgnored private var kept = true

    var together: Bool { record.view == "all" }
    var current: Turn? { stage == .run && turns.indices.contains(index) ? turns[index] : nil }
    var time: Int { Int((spent * 1000).rounded()) }

    /// اختبارٌ جديد
    init(_ units: [ExamUnit], settings o: ExamSettings, record r: ExamRecord) {
        settings = o
        turns = units.enumerated().map { i, u in Turn(id: i, unit: u, order: Self.order(u, o)) }
        next = units.count
        var x = r
        x.set = o.web
        x.view = o.together ? "all" : "one"
        x.qs = units.map(\.id)
        x.n = units.count
        record = x
        clock(fresh: true)
        begin()
    }

    /// يُستأنف من حيث وقف
    init?(resume r: ExamRecord, settings o: ExamSettings, find: (String) -> ExamItem?) {
        guard let j = r.run else { return nil }
        settings = o
        var i = 0
        var out: [Turn] = []
        for q in j["q"]?.array ?? [] {
            guard let c = q["cid"]?.string, let it = find(c) else { continue }
            let u = ExamUnit(item: it, face: max(1, q["face"]?.int ?? 1))
            out.append(Turn(id: i, unit: u, redo: q["redo"]?.bool ?? false, order: Self.order(u, o)))
            i += 1
        }
        guard !out.isEmpty else { return nil }
        turns = out
        next = i
        record = r
        index = min(j["i"]?.int ?? 0, out.count - 1)
        phase = j["phase"]?.string.flatMap(Phase.init) ?? .ask
        pick = j["pick"]?.int
        verdict = j["judged"]?.string.map { $0 == "ok" }
        wrong = (j["wrong"]?.array ?? []).compactMap(\.string)
        answers = r.ans
        spent = Double(r.spent) / 1000
        for (k, v) in j["st"]?.object ?? [:] {
            guard let n = Int(k) else { continue }
            spots[n] = Spot(phase: v["ph"]?.string.flatMap(Phase.init) ?? .ask, pick: v["p"]?.int, right: v["j"]?.string.map { $0 == "ok" })
        }
        clock(fresh: true)
        begin()
    }

    /// نظرةٌ في ما مضى: ورقتُه (`stage: .done`) أو أسئلتُه بأحكامها (`.review`)
    init(look r: ExamRecord, stage s: Stage, settings o: ExamSettings, find: (String) -> ExamItem?) {
        settings = o
        var x = r
        if s == .review { x.view = "all" }
        record = x
        answers = r.ans
        spent = Double(r.spent) / 1000
        wrong = (r.run?["wrong"]?.array ?? []).compactMap(\.string)
        kept = false
        let first = Dictionary(r.first.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        var out: [Turn] = []
        var seen: [Int: Spot] = [:]
        for (i, q) in (r.qs.isEmpty ? r.first.map(\.id) : r.qs).enumerated() {
            let cut = q.lastIndex(of: "#")
            let cid = cut.map { String(q[..<$0]) } ?? q, face = cut.flatMap { Int(q[q.index(after: $0)...]) } ?? 1
            guard let it = find(cid) else { continue }
            let u = ExamUnit(item: it, face: max(1, face))
            let a = first[q]
            seen[out.count] = Spot(phase: .show, pick: a?.p, right: a?.ok)
            out.append(Turn(id: i, unit: u, order: Array(it.options.indices)))
        }
        turns = out
        spots = seen
        stage = s
    }

    private static func order(_ u: ExamUnit, _ o: ExamSettings) -> [Int] {
        let xs = Array(u.item.options.indices)
        return o.randomOptions ? xs.shuffled() : xs
    }

    // MARK: الزمن

    private func begin() { since = .now; here = 0; lastAt = .now }
    /// ما قُعد به على السؤال وحدَه: يقف حين يخرج الجواب أو يقع حكم
    private func hold() {
        guard let s = since else { return }
        let d = Date.now.timeIntervalSince(s)
        spent += d; here += d
        since = nil
    }
    private func clock(fresh: Bool) {
        guard settings.timed else { return }
        if fresh || total == 0 {
            // «لكلّ سؤال» في «سويّة» مدّةٌ واحدة: الثواني × عددُ الأسئلة
            total = settings.perQuestion ? settings.seconds * (record.view == "all" ? max(1, turns.count) : 1) : settings.minutes * 60
            left = total
        }
    }
    private var answered: Bool { !together && (phase == .show || verdict != nil) }
    /// المؤقّتُ يُرفع في «لكلّ سؤال» متى خرج جوابُه، ويقف في «للاختبار كلّه» إن شئت
    var clockShows: Bool { settings.timed && stage == .run && !(settings.perQuestion && answered) }

    func tick(_ study: StudyStore) {
        guard stage == .run, settings.timed, left > 0 else { return }
        if answered, settings.perQuestion || settings.pauseOnAnswer { return }
        left -= 1
        if left > 0 {
            if settings.soundSecond { ExamSound.second() }
            if settings.soundMinute, left % 60 == 0 { ExamSound.minute() }
            return
        }
        if !settings.perQuestion || together { finish(study); return }
        // نفد الوقتُ ولم تُجب: خطأ، ويُكشف الجوابُ ويقف عندك
        unanswered(study)
    }

    // MARK: سؤالٌ سؤال

    /// أظهر الخيارات ← أظهر الجواب
    func reveal(_ study: StudyStore) {
        guard let t = current, verdict == nil else { return }
        let q = t.unit.item.kind == .q
        if phase == .ask, q, !settings.withOptions { phase = .pick; return }
        guard phase != .show else { return }
        // رأى الصوابَ قبل أن يلتزم بخيار: لم يُجب
        if q { unanswered(study); return }
        phase = .show
        hold()
        if settings.soundAnswer { ExamSound.answer() }
        keep(study)
    }

    private func unanswered(_ study: StudyStore) {
        guard let t = current, verdict == nil else { return }
        hold()
        verdict = false
        phase = .show
        judge(t.unit, redo: t.redo, right: false, pick: nil, study)
        keep(study)
    }

    func choose(_ i: Int, _ study: StudyStore) {
        guard let t = current, verdict == nil, phase != .show else { return }
        hold()
        pick = i
        phase = .show
        let ok = i == t.unit.item.correct
        verdict = ok
        judge(t.unit, redo: t.redo, right: ok, pick: i, study)
        keep(study)
    }

    /// حكمُك على نفسك — ويُقدَّم بنفسه: رأيتَ الجوابَ قبل أن تحكم
    func mark(_ right: Bool, _ study: StudyStore) {
        guard let t = current, verdict == nil, phase == .show else { return }
        hold()
        verdict = right
        judge(t.unit, redo: t.redo, right: right, pick: nil, study)
        advance(study)
    }

    func advance(_ study: StudyStore) {
        guard let t = current, let v = verdict else { return }
        // ما أخطأتَ فيه يعود بعد كذا بطاقة
        if !v, settings.repeatWrong {
            let at = settings.repeatAfter == 0 ? turns.count : min(turns.count, index + 1 + settings.repeatAfter)
            turns.insert(Turn(id: next, unit: t.unit, redo: true, order: Self.order(t.unit, settings)), at: at)
            next += 1
        }
        index += 1
        phase = .ask; pick = nil; verdict = nil
        if index >= turns.count { finish(study); return }
        if settings.timed { clock(fresh: settings.perQuestion) }
        begin()
        if settings.soundAsk { ExamSound.ask(after: 0.19) }
        keep(study)
    }

    // MARK: سويّةً في صفحة

    func spot(_ i: Int) -> Spot { spots[i] ?? Spot() }
    var judged: Int { spots.values.filter { $0.right != nil }.count }

    func reveal(at i: Int, _ study: StudyStore) {
        guard stage == .run, turns.indices.contains(i) else { return }
        var s = spot(i)
        guard s.right == nil, s.phase != .show else { return }
        if turns[i].unit.item.kind == .q { s.phase = .pick; spots[i] = s; return }
        s.phase = .show
        spots[i] = s
        if settings.soundAnswer { ExamSound.answer() }
        keep(study)
    }
    func choose(_ k: Int, at i: Int, _ study: StudyStore) {
        guard turns.indices.contains(i) else { return }
        settle(i, k == turns[i].unit.item.correct, k, study)
    }
    func mark(_ right: Bool, at i: Int, _ study: StudyStore) { settle(i, right, nil, study) }

    private func settle(_ i: Int, _ right: Bool, _ k: Int?, _ study: StudyStore) {
        guard stage == .run, turns.indices.contains(i), spot(i).right == nil else { return }
        // زمنُ السؤال ما بين حكمه والحكم الذي قبله: لا سؤالَ معروضٌ وحدَه يُقاس عليه
        here = Date.now.timeIntervalSince(lastAt)
        lastAt = .now
        spots[i] = Spot(phase: .show, pick: k, right: right)
        judge(turns[i].unit, redo: false, right: right, pick: k, study)
        keep(study)
    }

    // MARK: الحكمُ وما يُكتب منه

    private func judge(_ u: ExamUnit, redo: Bool, right: Bool, pick: Int?, _ study: StudyStore) {
        if !right, !wrong.contains(u.cid) { wrong.append(u.cid) }
        answers.append(.init(id: u.id, cid: u.cid, redo: redo, ok: right, ms: Int((here * 1000).rounded()), p: pick))
        if settings.soundVerdict { ExamSound.verdict(right) } else if settings.soundAnswer { ExamSound.answer() }
        if let pick { study.picked(u.cid, pick) }
        guard settings.record else { return }
        // كلُّ حكمٍ يُحصى، والجدولةُ مرّةً للبطاقة في الجلسة — ووجهٌ لاحقٌ أخطأتَ فيه يردّها ثمّ يجدولها خطأً
        let c = u.cid
        if before[c] == nil {
            before[c] = study.record(c)
            study.tally(c, right: right)
            study.schedule(c, right: right)
            if !right { bad.insert(c) }
        } else {
            study.tally(c, right: right)
            if !right, bad.insert(c).inserted { study.unschedule(c, to: before[c]); study.schedule(c, right: false) }
        }
    }

    func finish(_ study: StudyStore) {
        guard stage == .run else { return }
        hold()
        stage = .done
        keep(study)
        Activity.log(seconds: Int(spent))
        Task { await study.sync() }
    }

    /// ما بلغتَه يُقيَّد مع كلّ حكم وعند الخروج
    func keep(_ study: StudyStore) {
        guard kept, stage != .review else { return }
        var r = record
        r.ans = answers
        r.spent = time + Int((since.map { Date.now.timeIntervalSince($0) } ?? 0) * 1000)
        r.n = turns.count
        r.at = together ? judged : index
        r.done = stage == .done
        r.run = r.done ? nil : state
        record = r
        study.save(r)
    }

    /// حالُ الجلسة كما يكتبها الموقع: بها يُكمَل
    private var state: JSONValue {
        let q: [JSONValue] = turns.map { t in
            var o: [String: JSONValue] = ["id": .string(t.unit.id), "cid": .string(t.unit.cid), "k": .string(t.unit.item.kind.rawValue)]
            o["nm"] = .string(""); o["face"] = .number(Double(t.unit.face)); o["faces"] = .number(Double(max(1, t.unit.item.faces.count))); o["pos"] = .number(Double(t.id))
            if t.redo { o["redo"] = .bool(true) }
            return .object(o)
        }
        var o: [String: JSONValue] = ["q": .array(q), "i": .number(Double(index)), "phase": .string(phase.rawValue)]
        o["pick"] = pick.map { JSONValue.number(Double($0)) } ?? .null
        o["judged"] = verdict.map { JSONValue.string($0 ? "ok" : "no") } ?? .null
        o["ok"] = .number(Double(answers.filter(\.ok).count))
        o["no"] = .number(Double(answers.filter { !$0.ok }.count))
        o["wrong"] = .array(wrong.map { JSONValue.string($0) })
        o["t0"] = .number(Double(Stamp.ms(record.ts)))
        o["ms"] = .number(0); o["tick"] = .number(0); o["qms"] = .number(0)
        o["ans"] = record.web["ans"] ?? .array([])
        o["spent"] = .number(Double(time))
        if together {
            var st: [String: JSONValue] = [:]
            for (i, s) in spots {
                st[String(i)] = .object(["ph": .string(s.phase.rawValue), "p": s.pick.map { JSONValue.number(Double($0)) } ?? .null, "j": s.right.map { JSONValue.string($0 ? "ok" : "no") } ?? .null])
            }
            o["view"] = .string("all")
            o["st"] = .object(st)
        }
        return .object(o)
    }

    // MARK: النتيجة

    var hasRedo: Bool { Set(answers.map(\.id)).count < answers.count }
    func score(redo: Bool) -> ExamRecord.Score {
        var r = record
        r.ans = answers
        let use = redo ? answers : r.first
        // و«سويّة»: ما تُرك بلا جوابٍ يُحسب من الكلّ
        let n = together && !redo ? max(use.count, r.qs.count) : use.count, ok = use.filter(\.ok).count
        return .init(n: n, ok: ok, no: use.count - ok)
    }
    /// ما أخطأتَ فيه بأوجهه كلِّها في هذا الاختبار
    var missed: [ExamUnit] { turns.filter { !$0.redo && wrong.contains($0.unit.cid) }.map(\.unit) }
}
