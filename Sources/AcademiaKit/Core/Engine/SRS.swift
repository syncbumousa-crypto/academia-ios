import Foundation

/// التكرار المتباعد — «نموذج أكاديميا» (لايتنر + بيورك، `MCS_ACD` في المحرّك):
/// الثبات الأوّل S₀ = ١٫٥ يوم، والموعد حين يهبط التذكّر إلى ٥٠٪ (d = S·ln2)،
/// وكل مراجعة ناجحة في موعدها تضرب الثبات في (1.2 + 4(1 − e^(−t/S))).
/// فتخرج المراحل القصيرة ≈ [١، ٣، ١١، ٣٤] يومًا، ثم المدى الطويل ضعفُ آخرها ثم يتضاعف.
/// الخطأ ⇐ «نسيتها» اليوم، ثم الرجوع مرحلةً واحدة.
struct SRSRecord: Codable, Hashable, Sendable {
    var stage: Int = -1          // -1 جديدة
    var due: Date = .distantPast
    var ok: Int = 0
    var no: Int = 0
    var last: Bool? = nil
    var history: String = ""     // آخر ٥٠ إجابة: y/n
    var seen: Date? = nil

    var isNew: Bool { stage < 0 && seen == nil }
    var isDue: Bool { due <= Date() }
}

enum SRSGrade: Int, CaseIterable, Identifiable, Sendable {
    case again, hard, good, easy
    var id: Int { rawValue }
    var label: L10n.Pair {
        switch self {
        case .again: .init("مرة أخرى", "Again")
        case .hard: .init("صعب", "Hard")
        case .good: .init("جيد", "Good")
        case .easy: .init("سهل", "Easy")
        }
    }
}

enum MemoryStage: Hashable {
    case new, forgot, learning, short(Int), long
    var label: L10n.Pair {
        switch self {
        case .new: .init("جديدة", "New")
        case .forgot: .init("نسيتها", "Forgot")
        case .learning: .init("أتعلّمها", "Learning")
        case .short(let i): .init("المرحلة \(i + 1)", "Stage \(i + 1)")
        case .long: .init("المدى الطويل", "Long term")
        }
    }
}

enum AcademiaModel {
    static let s0 = 1.5
    static let shortStages = 4

    /// أيام كل مرحلة قصيرة محسوبةً لا مكتوبة
    static let stageDays: [Int] = {
        var s = s0
        var out: [Int] = []
        for _ in 0..<shortStages {
            let d = s * log(2)
            out.append(max(1, Int(d.rounded())))
            let t = d
            s = s * (1.2 + 4 * (1 - exp(-t / s)))
        }
        return out
    }()

    static func days(forStage stage: Int) -> Int {
        if stage < 0 { return 0 }
        if stage < stageDays.count { return stageDays[stage] }
        // المدى الطويل: ضعف آخر مرحلة ثم يتضاعف
        let extra = stage - stageDays.count + 1
        return stageDays.last! * Int(pow(2.0, Double(extra)))
    }

    static func next(_ r: SRSRecord, grade: SRSGrade, now: Date = .now) -> SRSRecord {
        var n = r
        n.seen = now
        let cal = Calendar.current
        let today = cal.startOfDay(for: now)
        switch grade {
        case .again:
            n.no += 1; n.last = false
            n.stage = max(-1, r.stage - 1)
            n.due = now // تعود في الجلسة نفسها
        case .hard:
            n.ok += 1; n.last = true
            n.stage = max(0, r.stage)
            let d = max(1, Int(Double(days(forStage: n.stage)) * 0.6))
            n.due = cal.date(byAdding: .day, value: d, to: today) ?? now
        case .good:
            n.ok += 1; n.last = true
            n.stage = r.stage + 1
            n.due = cal.date(byAdding: .day, value: days(forStage: n.stage), to: today) ?? now
        case .easy:
            n.ok += 1; n.last = true
            n.stage = r.stage + 2
            n.due = cal.date(byAdding: .day, value: days(forStage: n.stage), to: today) ?? now
        }
        n.history = String((n.history + (grade == .again ? "n" : "y")).suffix(50))
        return n
    }

    /// ما يُكتب تحت زرّ التقييم: «الآن» أو «N يوم»
    static func preview(_ r: SRSRecord, grade: SRSGrade) -> String {
        let n = next(r, grade: grade)
        let days = Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: .now), to: n.due).day ?? 0
        if days <= 0 { return L("الآن", "Now") }
        return L10n.current == .ar ? "\(days) يوم" : "\(days)d"
    }

    static func stage(_ r: SRSRecord) -> MemoryStage {
        if r.isNew { return .new }
        if r.last == false { return .forgot }
        if r.stage < 0 { return .learning }
        if r.stage < shortStages { return .short(r.stage) }
        return .long
    }
}

// MARK: - حاسبة الغياب (`absState` في المحرّك، بعينها)

struct AbsenceState: Sendable {
    enum Status { case safe, last, spent, ded, edge, dn }
    let effective: Int
    let left: Int
    let lost: Double
    let status: Status

    init(policy A: AbsencePolicy, absences: Int, lates: Int) {
        let eff = absences + lates / max(1, A.late)
        effective = eff
        left = max(0, A.free - eff)
        lost = eff >= A.dedFrom ? Double(eff - A.dedFrom + 1) * A.dedAmt : 0
        if eff >= A.dn { status = .dn }
        else if A.dn - eff <= 1 { status = .edge }
        else if eff >= A.dedFrom { status = .ded }
        else if left == 0 { status = .spent }
        else if left == 1 { status = .last }
        else { status = .safe }
    }

    var sentence: String {
        switch status {
        case .safe: return L10n.current == .ar ? "متوفر \(ArabicPlural.absences(left))" : "\(left) free absences left"
        case .last: return L("آخر غياب مجاني", "Last free absence")
        case .spent: return L("لا يتوفر غياب", "No free absences left")
        case .ded: return L("خصم \(fmt(lost))% بالغياب", "\(fmt(lost))% deducted for absence")
        case .edge: return L("غياب واحد ويقع الحرمان", "One more absence and it's DN")
        case .dn: return L("وقع الحرمان", "DN reached")
        }
    }

    private func fmt(_ d: Double) -> String { d == d.rounded() ? String(Int(d)) : String(format: "%.1f", d) }
}
