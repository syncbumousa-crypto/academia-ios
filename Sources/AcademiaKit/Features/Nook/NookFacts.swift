import SwiftUI

/// مربّعاتُ المادة في الركن (‎.nk-four‎)
enum NookCell: String, CaseIterable, Identifiable {
    case info, doc, abs, grade, src
    var id: String { rawValue }
    var tab: CourseTab { CourseTab(rawValue: rawValue) ?? .info }

    var title: String {
        switch self {
        case .info: return L("المادة", "Course")
        case .doc: return L("الدكتور", "Instructor")
        case .abs: return L("الغياب والتأخير", "Absence & lates")
        case .grade: return L("الدرجة", "Grade")
        case .src: return L("المصادر", "Sources")
        }
    }
    /// دعوتُه وهو خالٍ
    var invite: String {
        switch self {
        case .info: return L("سجل بنود المادة", "Log course fields")
        case .doc: return L("سجل بنود الدكتور", "Log instructor fields")
        case .abs: return L("سجل بنود الغياب", "Log absence fields")
        case .grade: return L("سجل بنود الدرجات", "Log grade fields")
        case .src: return ""
        }
    }
    /// نصيبُه من صفّ الآيباد
    var share: CGFloat {
        switch self {
        case .info: return 1
        case .abs, .src: return 1.08
        case .doc: return 1.22
        case .grade: return 1.42
        }
    }
}

/// حالُ الدكتور الآن من ساعاته، وأسبوعُه شرائح (‎docLeft · weekSegs · docSegs‎)
struct NookOffice {
    enum Mood { case none, off, soon, on }
    struct Seg { var wide: Double; var on: Bool }
    var mood = Mood.none
    /// كم بقي على أن يغادر (وهو في مكتبه) أو على أن يتوفّر
    var count = ""
    var unit = ""
    var segs: [Seg] = []
    /// أين نحن من أسبوعه (٠…١) — ولا موضعَ للجمعة والسبت
    var at: Double?

    init(_ hours: [OfficeHour], now: Date = .now) {
        struct Win { let day: Int; let from: Int; let to: Int }
        let wins: [Win] = hours.compactMap { h in
            guard let a = Self.minutes(h.from), let b = Self.minutes(h.to), b > a else { return nil }
            return Win(day: h.day, from: a, to: b)
        }
        guard !wins.isEmpty else { return }
        let p = Calendar(identifier: .gregorian).dateComponents([.weekday, .hour, .minute], from: now)
        let day = (p.weekday ?? 1) - 1, clock = (p.hour ?? 0) * 60 + (p.minute ?? 0)
        let cur = wins.first { $0.day == day && clock >= $0.from && clock < $0.to }
        var left = Int.max
        if let cur {
            mood = .on
            left = cur.to - clock
        } else {
            for k in 0..<8 {
                for w in wins where w.day == (day + k) % 7 {
                    let gap = k * 1440 + w.from - clock
                    if gap > 0 { left = min(left, gap) }
                }
            }
            guard left < Int.max else { return }
            mood = left <= 60 ? .soon : .off
        }
        (count, unit) = Self.words(left)

        if let cur {
            // في مكتبه الآن: نافذتُه وحدَها تملأ المربّع، وما حولها شريحتان
            segs = [Seg(wide: 0.035, on: false), Seg(wide: 0.93, on: true), Seg(wide: 0.035, on: false)]
            at = 0.035 + 0.93 * Double(clock - cur.from) / Double(cur.to - cur.from)
            return
        }
        at = Self.place(day, clock)
        let need = 0.015
        var spans: [(a: Double, b: Double)] = []
        for w in wins {
            guard let a = Self.place(w.day, w.from), let b = Self.place(w.day, w.to), b > a else { continue }
            if b - a >= need { spans.append((a, b)) } else { let c = min(1 - need / 2, max(need / 2, (a + b) / 2)); spans.append((c - need / 2, c + need / 2)) }
        }
        spans.sort { $0.a < $1.a }
        var x = 0.0
        for s in spans {
            if s.a > x { segs.append(Seg(wide: s.a - x, on: false)); x = s.a }
            if s.b > x { segs.append(Seg(wide: s.b - x, on: true)); x = s.b }
        }
        if x < 1 { segs.append(Seg(wide: 1 - x, on: false)) }
    }

    /// موضعُ لحظةٍ من أسبوعٍ خمستُه من الثامنة إلى السادسة والنصف
    private static func place(_ day: Int, _ m: Int) -> Double? {
        guard (0...4).contains(day) else { return nil }
        return (Double(day) + min(1, max(0, Double(m - 480) / 630))) / 5
    }
    static func minutes(_ t: String) -> Int? {
        let p = t.split(separator: ":")
        guard p.count >= 2, let h = Int(p[0]), let m = Int(p[1].prefix(2)) else { return nil }
        return h * 60 + m
    }
    /// أكبرُ وحدةٍ تقوله (‎leftTx‎)
    private static func words(_ m: Int) -> (String, String) {
        if m >= 10080 { return ("\(m / 10080)", L("أسبوع", "wk")) }
        if m >= 1440 { return ("\(m / 1440)", L("يوم", "days")) }
        if m >= 60 { return ("\(m / 60)", L("ساعة", "hr")) }
        return ("\(max(0, m))", L("دقيقة", "min"))
    }

    /// تتمّةُ جملة الرقم
    var rest: String { mood == .on ? L("ويغادر المكتب", "until he leaves") : L("ويتوفر بالمكتب", "until office hours") }
}

/// أين أنت من سياسة غياب مادّتك (‎absState · absDed‎)
struct NookAbsence {
    enum Mood { case safe, last, spent, ded, edge, dn }
    var mood = Mood.safe
    /// غيابُك وما صار غيابًا من تأخيرك
    var used = 0
    /// ما خُصم عليك
    var cut = 0.0
    /// أين أنت من الحرمان (٠…١)
    var at = 0.0

    init(_ v: AbsView, abs: Int, late: Int) {
        used = abs + (v.late > 0 ? late / v.late : 0)
        if v.dedFrom > 0, v.dedAmt > 0, used >= v.dedFrom { cut = min(100, (v.dedAmt * Double(used - v.dedFrom + 1) * 10).rounded() / 10) }
        let cap = v.dn > 0 ? v.dn : max(v.free, v.dedFrom, 1)
        at = min(1, max(0, Double(used) / Double(cap)))
        let left = max(0, v.free - used)
        if v.dn > 0, used >= v.dn { mood = .dn }
        else if v.dn > 0, v.dn - used <= 1 { mood = .edge }
        else if v.dedFrom > 0, used >= v.dedFrom { mood = .ded }
        else if left == 0 { mood = .spent }
        else if left == 1 { mood = .last }
    }

    var place: String {
        switch mood {
        case .safe, .last, .spent: return L("بمنطقة المسموح", "in the free zone")
        case .ded: return L("بمنطقة الخصم", "in the deduction zone")
        case .edge: return L("قريب الحرمان", "close to DN")
        case .dn: return L("محروم", "DN")
        }
    }
}

/// أين أنت من درجة مادّتك (‎gradeStand‎): ما لم تُدخل درجتَه يُحسب تامًّا — فالحصيلةُ سقفُك اليوم
struct NookGrade {
    struct Band { let letter: String; let low: Double; let high: Double; let color: UInt32 }
    static let bands: [Band] = [
        Band(letter: "F", low: 0, high: 60, color: 0xc98a8a), Band(letter: "D", low: 60, high: 65, color: 0xd59a63), Band(letter: "D+", low: 65, high: 70, color: 0xd8a06a),
        Band(letter: "C", low: 70, high: 75, color: 0xdcb765), Band(letter: "C+", low: 75, high: 80, color: 0xcfc06a), Band(letter: "B", low: 80, high: 85, color: 0xa9c07f),
        Band(letter: "B+", low: 85, high: 90, color: 0x8ebd88), Band(letter: "A", low: 90, high: 95, color: 0x6fb094), Band(letter: "A+", low: 95, high: 100, color: 0x4f9e86)]

    struct Row: Identifiable {
        let id: Int
        let name: String
        let pct: Double
        /// ما نلتَه منه وموعدُه
        var got: Double?
        var due: String?
    }
    /// الأقربُ موعدًا أوّلًا، وما لا موعدَ له في الآخر
    let rows: [Row]
    let points: Double
    /// موقفُك من وزن هذا التوزيع: منه الحرفُ واللون
    let stand: Double

    init?(_ data: GradeData, base: Double, marks: JSONValue?, cut: Double, bonus: Double) {
        var xs: [Row] = []
        var got = 0.0, sum = 0.0
        for i in data.items where i.pct > 0 {
            let m = marks?[i.name], g = m?["g"]?.double, d = m?["d"]?.string
            xs.append(Row(id: i.id, name: i.name, pct: i.pct, got: g, due: d?.isEmpty == false ? d : nil))
            got += g.map { min(i.pct, $0) } ?? i.pct
            sum += i.pct
        }
        guard sum > 0 else { return nil }
        let whole = max(base >= 1 && base <= 1000 ? base.rounded() : 100, sum)
        rows = xs.enumerated().sorted { a, b in
            switch (a.element.due, b.element.due) {
            case let (x?, y?): return x == y ? a.offset < b.offset : x < y
            case (_?, nil): return true
            case (nil, _?): return false
            default: return a.offset < b.offset
            }
        }.map(\.element)
        points = max(0, got + whole - sum - cut + bonus)
        stand = points / whole * 100
    }

    var band: Band { Self.bands.last { stand >= $0.low } ?? Self.bands[0] }
    /// موضعُك من سُلَّم الحروف: ما دون ٥٥ مطويّ
    var at: Double { min(1, max(0, (stand - 55) / 45)) }
    var percent: String { NookGrade.tidy(points) + "%" }
    static func tidy(_ d: Double) -> String {
        let r = (d * 10).rounded() / 10
        return r == r.rounded() ? String(Int(r)) : String(format: "%.1f", r)
    }
}

/// ما في مربّعات مادّةٍ من ترمك الآن: من مساهمتك فيها، ومن سجلّك في ركنك
@MainActor
struct NookFacts {
    let community: Community
    let term: String
    let course: Course
    let lab: Bool
    let store: CourseStore
    let nook: NookStore
    let me: String?

    var bag: JSONValue? { nook.bag(term, course.code, lab: lab) }

    /// لم يصل جوابُ الخادم بعد: فلا يُقال «سجّل بنودك» وقد سجّلها
    var waiting: Bool { store.fetched == nil && store.error == nil && store.mine(.info, me: me) == nil && store.mine(.abs, me: me) == nil && store.mine(.grade, me: me) == nil }

    private static func blank(_ v: JSONValue?) -> Bool {
        guard let v, !v.isNull else { return true }
        if let a = v.array { return a.isEmpty }
        if case .number(let n) = v { return n == 0 }
        return (v.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// لكلّ بندٍ مصدرُه: ما ملأه صاحبُه فهو له، وما تركه يجيء ممّا انتقاه من غيره (‎infoValues‎)
    var info: InfoData {
        var o = store.mine(.info, me: me)?.data?.object ?? [:]
        if let pick = bag?["info"], !pick.isNull {
            func from(_ slot: String) -> [String: JSONValue] {
                let id = pick.string ?? pick[slot]?.string ?? ""
                return id.isEmpty ? [:] : store.posts.first { $0.id == id }?.data?.object ?? [:]
            }
            for k in ["type", "lang", "rel", "topics"] where Self.blank(o[k]) { o[k] = from(k)[k] }
            if Self.blank(o["desc"]), Self.blank(o["descH"]) { let d = from("desc"); o["desc"] = d["desc"]; o["descH"] = d["descH"] }
            if Self.blank(o["book"]), Self.blank(o["bookImg"]) { let d = from("book"); o["book"] = d["book"]; o["bookImg"] = d["bookImg"] }
        }
        return InfoData(.object(o))
    }

    struct Doctor {
        /// ما كتبه عنه، واسمُه وصورتُه
        let entry: DoctorEntry
        let img: String?
        let rating: Double?
    }
    /// دكتورُك في هذا الترم (‎docDr‎)، وبنودُه من مساهمتك عنه
    var doctor: Doctor? {
        let id = bag?["docDr"]?.string ?? ""
        guard !id.isEmpty else { return nil }
        let rows = store.mine(.doc, me: me)?.data?["docs"]?.array ?? []
        let mine = rows.first { $0["id"]?.string == id }.map { DoctorEntry($0, fallbackID: id) }
        let group = store.teachers.first { g in g.key == mine?.key || g.entries.contains { $0.entry.id == id } }
        if let mine { return Doctor(entry: mine, img: mine.img?.isEmpty == false ? mine.img : group?.img, rating: group?.averageRating) }
        guard let g = group else { return nil }
        return Doctor(entry: DoctorEntry(.object(["id": .string(id), "n": .string(g.name)]), fallbackID: id), img: g.img, rating: g.averageRating)
    }

    var policy: AbsView { AbsView(store.mine(.abs, me: me)?.data) }
    var absence: (abs: Int, late: Int) { nook.absence(term, course.code, lab: lab) }
    var absent: NookAbsence { let m = absence; return NookAbsence(policy, abs: m.abs, late: m.late) }

    var gradeData: GradeData { GradeData(store.mine(.grade, me: me)?.data) }
    var bonus: Double { bag?["gbonus"]?.double ?? 0 }
    var grade: NookGrade? {
        let d = store.mine(.grade, me: me)?.data
        return NookGrade(GradeData(d), base: d?["base"]?.double ?? 0, marks: bag?["gradeMe"], cut: absent.cut, bonus: bonus)
    }

    /// أفيه شيء؟
    func has(_ c: NookCell) -> Bool {
        switch c {
        case .info: return info.completeness > 0
        case .doc: return doctor != nil
        case .abs: return policy.completeness > 0
        case .grade: return grade != nil
        case .src: return true
        }
    }

    // MARK: ما يُكتب

    func mark(_ path: [String], _ v: JSONValue?, now: Bool = false) {
        let op = NookStore.Op.mark(term, course.code, lab, path, v)
        if now { Task { await nook.apply(op) } } else { nook.soon(op) }
    }
    /// الخاوي يُمحى ولا يُكتب صفرًا: الصفرُ حكمٌ والخلاءُ سكوت
    func setGot(_ name: String, _ v: Double?) { mark(["gradeMe", name, "g"], v.map { .number($0) }) }
    func setDue(_ name: String, _ v: String?) { mark(["gradeMe", name, "d"], v.map { .string($0) }) }
}
