import Foundation
import Observation

/// «الركن»: أترام المستخدم وموادّ كل ترم وتاريخاه — `udoc kind=nook` في كل مجتمع.
///
/// المزامنة **بالعمليات لا بالنُّسخ**: نجذب المستند الخام، ونطبّق العملية عليه وحدها
/// (فلا تضيع حقولٌ لا يعرفها التطبيق: picks، libBin…)، ونكتب بـ`base`.
/// وعند ٤٠٩ `stale` نجذب ثانيةً ونعيد تطبيق العملية نفسها. وشواهد الترم كما في المحرّك:
/// `termAt[t]` متى تبدّل، و`termsGone[t]` متى حُذف — والحذف صريحٌ لا يُستنتج.
@MainActor
@Observable
final class NookStore {
    let community: Community
    private(set) var raw: [String: JSONValue] = [:]
    private(set) var rev: Int = 0
    private(set) var loading = false
    private(set) var error: String?
    /// ما غيّره صاحبُه ولم يبلغ الخادمَ بعد: يُجمع قليلًا فلا تخرج رحلةٌ مع كلّ ضغطة، ويُعاد على ما يأتي من الخادم،
    /// ويبقى على الجهاز إلى أن يصل
    private(set) var waiting: [Op] = []
    @ObservationIgnored private var timer: Task<Void, Never>?
    @ObservationIgnored private var sending = false
    /// لمن هذا الذي على الجهاز: دخل غيرُه فلا يرى منه شيئًا ولا يُكتب في ركنه شيءٌ منه
    @ObservationIgnored private let uid: @MainActor () -> String?
    @ObservationIgnored private var owner: String?

    struct Term: Identifiable, Hashable {
        var id: String { name }
        var name: String
        var start: Date?
        var end: Date?
        var codes: [String]

        var isCurrent: Bool {
            guard let start, let end else { return false }
            let now = Date()
            return start <= now && now <= end.addingTimeInterval(86_400)
        }
        var progress: Double? {
            guard let d = days, d.total > 0 else { return nil }
            return Double(d.done) / Double(d.total)
        }
        /// كم مضى من أيّامه وكم هي، وكم بقي على أن يبدأ (‎progressFor‎)
        var days: (done: Int, total: Int, until: Int)? {
            guard let start, let end else { return nil }
            var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "Asia/Riyadh") ?? .current
            func gap(_ a: Date, _ b: Date) -> Int { cal.dateComponents([.day], from: a, to: b).day ?? 0 }
            let total = max(0, gap(start, end)), today = cal.startOfDay(for: Date()), first = NookStore.midnight(start, cal), last = NookStore.midnight(end, cal)
            if today < first { return (0, total, gap(today, first)) }
            if today > last { return (total, total, 0) }
            return (gap(first, today), total, 0)
        }
    }

    enum Op: Codable {
        case addTerm(String)
        case deleteTerm(String)
        case renameTerm(String, String)
        case setDates(String, Date?, Date?)
        case addCourse(String, String)
        case removeCourse(String, String)
        /// ما يخصّك في مادّةٍ من ترمك (غيابُك ودرجاتُك ودكتورُك — وللمعمل ما يخصّه): يُكتب ما في آخر المسار وحدَه
        case mark(String, String, Bool, [String], JSONValue?)
    }

    init(community: Community, uid: @escaping @MainActor () -> String? = { nil }) {
        self.community = community
        self.uid = uid
        owner = LocalPrefs.get("nookown.\(community.rawValue)", as: String.self)
        waiting = DiskCache.kept([Op].self, key: "nookwait.\(community.rawValue)") ?? []
        if let cached = DiskCache.load([String: JSONValue].self, key: "nook.\(community.rawValue)") { raw = cached }
        rev = LocalPrefs.get("nookrev.\(community.rawValue)", as: Int.self) ?? 0
    }

    /// للفحص التلقائيّ (‎Rehearsal‎)
    func pretend(_ json: String) { raw = (try? JSONDecoder().decode([String: JSONValue].self, from: Data(json.utf8))) ?? raw }

    var terms: [Term] {
        let names = raw["terms"]?.array?.compactMap(\.string) ?? []
        return names.map { n in
            let d = raw["termDates"]?[n]
            let codes = (raw["libs"]?[n]?.array ?? []).compactMap { $0["code"]?.string }
            return Term(name: n, start: Self.day(d?["s"]?.string), end: Self.day(d?["e"]?.string), codes: codes)
        }
    }

    /// الترم الحاليّ: الذي يحوي اليوم، وإلا آخر ترمٍ فيه مواد
    var currentTerm: Term? { terms.first(where: \.isCurrent) ?? terms.last(where: { !$0.codes.isEmpty }) ?? terms.last }

    /// غيرُ صاحبه دخل: يبدأ خاليًا
    private func claim() {
        guard let now = uid(), now != owner else { return }
        if owner != nil { raw = [:]; rev = 0; waiting = []; DiskCache.remove("nookwait.\(community.rawValue)"); persist() }
        owner = now
        LocalPrefs.set("nookown.\(community.rawValue)", now)
    }

    func pull() async {
        claim()
        loading = true; defer { loading = false }
        do {
            let r: UDocResponse = try await APIClient.shared.json(.init(path: "/udoc", query: [.init(name: "kind", value: "nook")], community: community))
            var d = r.data?.object ?? [:]
            for op in waiting { Self.patch(&d, op) }
            raw = d
            rev = r.revision
            persist()
            error = nil
            if !waiting.isEmpty, !sending { Task { await send() } }
        } catch let e as APIError where e.isAuth {
            error = nil
        } catch {
            self.error = (error as? LocalizedError)?.errorDescription
        }
    }

    /// تفاؤليًّا على الجهاز أوّلًا
    private func take(_ op: Op) {
        claim()
        var d = raw
        Self.patch(&d, op)
        raw = d
        waiting.append(op)
        persist()
        DiskCache.keep(waiting, key: "nookwait.\(community.rawValue)")
    }

    func apply(_ op: Op) async {
        take(op)
        await flush()
    }

    /// لما يُضغط مرّاتٍ متتابعة: يُرسل بعد أن تسكن اليد
    func soon(_ op: Op) {
        take(op)
        timer?.cancel()
        timer = Task {
            try? await Task.sleep(for: .seconds(1.2))
            if !Task.isCancelled { await send() }
        }
    }

    func flush() async {
        timer?.cancel()
        await send()
    }

    private func send() async {
        guard !waiting.isEmpty, !sending, !APIClient.readOnly else { return }
        sending = true; defer { sending = false }
        var tries = 0
        while !waiting.isEmpty, tries < 6 {
            tries += 1
            let n = waiting.count
            do {
                let body = UDocWrite(kind: "nook", data: .object(raw), base: rev, force: nil)
                let r: UDocWriteResult = try await APIClient.shared.json(.init(method: .put, path: "/udoc", body: APIClient.body(body), community: community))
                rev = Int(r.rev?.value ?? Int64(rev + 1))
                waiting.removeFirst(min(n, waiting.count))
                persist()
                DiskCache.keep(waiting, key: "nookwait.\(community.rawValue)")
                error = nil
            } catch let e as APIError where e.code == "stale" {
                // كتب جهازٌ آخر بعدنا: تُجذب نسختُه ويُعاد عليها ما ينتظر
                await pull()
            } catch {
                self.error = (error as? LocalizedError)?.errorDescription
                return
            }
        }
    }

    // MARK: تطبيق العملية على المستند الخام

    static func patch(_ d: inout [String: JSONValue], _ op: Op) {
        let now = JSONValue.number(Double(Int(Date().timeIntervalSince1970)))
        var terms = d["terms"]?.array?.compactMap(\.string) ?? []
        var libs = d["libs"]?.object ?? [:]
        var dates = d["termDates"]?.object ?? [:]
        var at = d["termAt"]?.object ?? [:]
        var gone = d["termsGone"]?.object ?? [:]

        switch op {
        case .addTerm(let n):
            guard !terms.contains(n) else { break }
            terms.append(n); at[n] = now; gone[n] = nil
        case .deleteTerm(let n):
            terms.removeAll { $0 == n }; libs[n] = nil; dates[n] = nil; gone[n] = now
        case .renameTerm(let a, let b):
            guard let i = terms.firstIndex(of: a), !terms.contains(b) else { break }
            terms[i] = b
            libs[b] = libs[a]; libs[a] = nil
            dates[b] = dates[a]; dates[a] = nil
            gone[a] = now; at[b] = now
        case .setDates(let n, let s, let e):
            var o = dates[n]?.object ?? [:]
            o["s"] = s.map { JSONValue.string(dayString($0)) } ?? JSONValue.null
            o["e"] = e.map { JSONValue.string(dayString($0)) } ?? JSONValue.null
            dates[n] = .object(o); at[n] = now
        case .addCourse(let n, let code):
            var xs = libs[n]?.array ?? []
            // جديدةٌ على الركن: ميدانُها فيه يبدأ خاليًا ولا تُنسخ إليه مساهمتُه (‎nkMdNew‎)
            let bin: [String: JSONValue] = d["libBin"]?.object ?? [:]
            let has: (JSONValue) -> Bool = { v in (v.array ?? []).contains { $0["code"]?.string == code } }
            let known = libs.values.contains(where: has) || bin.values.contains(where: has)
            if !known { for k in [code, code + "::معمل"] { d["nkMd"] = put(d["nkMd"], ["c", k], .number(1)) } }
            if !xs.contains(where: { $0["code"]?.string == code }) { xs.append(.object(["code": .string(code)])) }
            libs[n] = .array(xs); at[n] = now
            if !terms.contains(n) { terms.append(n) }
        case .removeCourse(let n, let code):
            var xs = libs[n]?.array ?? []
            xs.removeAll { $0["code"]?.string == code }
            libs[n] = .array(xs); at[n] = now
        case .mark(let n, let code, let lab, let path, let v):
            var xs = libs[n]?.array ?? []
            guard let i = xs.firstIndex(where: { $0["code"]?.string == code }), var e = xs[i].object else { break }
            let bag = lab ? "picksLab" : "picks"
            e[bag] = put(e[bag], path[...], v)
            xs[i] = .object(e)
            libs[n] = .array(xs); at[n] = now
        }
        d["terms"] = .array(terms.map { .string($0) })
        d["libs"] = .object(libs)
        d["termDates"] = .object(dates)
        d["termAt"] = .object(at)
        d["termsGone"] = .object(gone)
    }

    /// يكتب ما في آخر المسار ويُبقي ما حوله (و‎nil‎ يمحوه)
    private static func put(_ j: JSONValue?, _ path: ArraySlice<String>, _ v: JSONValue?) -> JSONValue? {
        guard let k = path.first else { return v }
        var o = j?.object ?? [:]
        o[k] = put(o[k], path.dropFirst(), v)
        return .object(o)
    }

    private func persist() {
        DiskCache.save(raw, key: "nook.\(community.rawValue)")
        LocalPrefs.set("nookrev.\(community.rawValue)", rev)
    }

    private static let dayFmt: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()
    static func day(_ s: String?) -> Date? { s.flatMap { dayFmt.date(from: String($0.prefix(10))) } }
    static func dayString(_ d: Date) -> String { dayFmt.string(from: d) }
    /// أوّلُ يومه بتوقيت الرياض (والتاريخُ محفوظٌ يومًا بلا ساعة)
    nonisolated fileprivate static func midnight(_ d: Date, _ cal: Calendar) -> Date {
        let p = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: d)
        return cal.date(from: p) ?? d
    }

    // MARK: ما يخصّك في مادّةٍ من ترمك

    /// صندوقُها: للمحاضرة ‎picks‎ وللمعمل ‎picksLab‎ كما في الموقع
    func bag(_ term: String, _ code: String, lab: Bool) -> JSONValue? {
        (raw["libs"]?[term]?.array ?? []).first { $0["code"]?.string == code }?[lab ? "picksLab" : "picks"]
    }

    /// غيابُك وتأخيرُك فيها. وما سُجّل في نسخةٍ قديمةٍ من التطبيق (كان على الجهاز وحدَه) يُقرأ ما لم يُكتب مكانَه
    func absence(_ term: String, _ code: String, lab: Bool) -> (abs: Int, late: Int) {
        if let m = bag(term, code, lab: lab)?["absMe"] { return (m["abs"]?.int ?? 0, m["late"]?.int ?? 0) }
        guard !lab, let v = LocalPrefs.get("abs.\(community.rawValue).\(code)", as: [Int].self) else { return (0, 0) }
        return (v.first ?? 0, v.dropFirst().first ?? 0)
    }
    func setAbsence(_ term: String, _ code: String, lab: Bool, abs: Int, late: Int) {
        func n(_ v: Int) -> JSONValue? { v > 0 ? .number(Double(min(99, v))) : nil }
        soon(.mark(term, code, lab, ["absMe", "abs"], n(abs)))
        soon(.mark(term, code, lab, ["absMe", "late"], n(late)))
        LocalPrefs.set("abs.\(community.rawValue).\(code)", nil as [Int]?)
    }

    /// أفُصل ميدانُ ركنه عن مساهمته في هذه المادة؟ (‎nkMd‎: قبل الفصل كان الركنُ يعرض المساهمةَ نفسَها)
    func split(_ key: String) -> Bool { raw["nkMd"]?["c"]?[key]?.bool == true }
    /// ومتى فُصل ركنُه أوّلَ مرّة (بأجزاء الألف): ما كُتب بعده لا يُنسخ إليه
    var splitAt: Double? { raw["nkMd"]?["t"]?.double }
}
