import Foundation

/// التكرار المتباعد — «نموذج أكاديميا» (لايتنر + بيورك، `MCS_ACD` في المحرّك):
/// الثباتُ الأوّل ١٫٥ يوم، والموعدُ حين يهبط التذكّر إلى ٥٠٪ (`d = S·ln2`)، وكلُّ مراجعةٍ ناجحة في موعدها
/// تضرب الثبات في `1.2 + 4(1 − e^(−d/S))` — فتخرج المراحلُ القصيرة ١ · ٣ · ١٠ · ٣٢ يومًا، ثمّ المدى الطويل ضعفُ آخرها ثمّ يتضاعف.
/// والخطأُ يُرجعها مرحلةً وتُسأل اليوم. والعدُّ والجدولةُ شيئان: الاختبارُ يعدّ كلَّ حكم ويجدول البطاقةَ مرّة.
struct SRSRecord: Codable, Hashable, Sendable {
    /// مرحلتُها على السلّم (`ms`): ‎-1‎ خارج الذاكرة · ‎0…3‎ قصيرة · ‎4‎ طويلة
    var stage: Int = -1
    var due: Date = .distantPast
    var ok: Int = 0
    var no: Int = 0
    var last: Bool? = nil
    var history: String = ""     // آخر ٥٠ إجابة: y/n
    var seen: Date? = nil
    /// الفاصلُ بالأيام (`i`)، وعددُ المراحل يومَ كُتبت (`mn`)، والسهولةُ (`e`)، ورقمُ الإعداد (`mv`) — كما يكتبها الموقع
    var every: Int? = nil
    var span: Int? = nil
    var ease: Int? = nil
    var plan: Int? = nil

    var isNew: Bool { stage < 0 && seen == nil }
    var isDue: Bool { due <= Date() }
    /// سجلٌّ كُتب قبل دورة الذاكرة (أو عُدَّ ولمّا يُجدوَل): يُقرأ بفاصله
    var isOld: Bool { span == nil && stage < 0 }
}

enum MemoryStage: Hashable {
    case new, forgot, learning, short(Int), long
    var label: L10n.Pair {
        switch self {
        case .new: .init("جديدة", "New")
        case .forgot: .init("نسيتها", "Forgot")
        case .learning: .init("غلطت فيها", "Missed")
        case .short(let i): .init("المرحلة \(i + 1)", "Stage \(i + 1)")
        case .long: .init("المدى الطويل", "Long term")
        }
    }
}

enum AcademiaModel {
    static let s0 = 1.5
    static let shortStages = 4

    /// أيامُ كلّ مرحلةٍ قصيرة: محسوبةٌ لا مكتوبة
    static let stageDays: [Int] = {
        var s = s0
        var out: [Int] = []
        for _ in 0..<shortStages {
            let d = max(1, Int((s * log(2)).rounded()))
            out.append(d)
            s *= 1.2 + 4 * (1 - exp(-Double(d) / s))
        }
        return out
    }()

    /// أين هي على السلّم الآن: ‎-1‎ خارج الذاكرة · ‎0…3‎ قصيرة · ‎4‎ طويلة. تُقرأ من الجدولة وحدَها لا من آخر حكم
    static func held(_ r: SRSRecord) -> Int {
        guard !r.isOld else {
            let i = r.every ?? 0
            return i <= 0 ? -1 : old(i)
        }
        return r.stage >= (r.span ?? shortStages) ? shortStages : min(r.stage, shortStages - 1)
    }
    private static func old(_ i: Int) -> Int { i <= 2 ? 0 : i <= 3 ? 1 : i <= 7 ? 2 : i <= 13 ? 3 : 4 }

    /// الجدولةُ وحدَها: متى تعود إليك
    static func plan(_ r: SRSRecord, right: Bool, now: Date = .now) -> SRSRecord {
        var n = r
        let cal = Calendar.current, today = cal.startOfDay(for: now)
        let h = held(r), e = r.ease ?? 250
        n.seen = now; n.span = shortStages; n.plan = 0
        guard right else {
            n.stage = max(-1, h - 1); n.every = 0; n.due = today; n.ease = max(130, e - 20)
            return n
        }
        let s = min(shortStages, h + 1)
        var days = 1
        if s < shortStages { days = stageDays[s] } else {
            let base = stageDays[shortStages - 1] * 2, was = r.every ?? 0
            days = h >= shortStages && was > 0 ? max(base, was * 2) : base
        }
        n.stage = s; n.every = days; n.ease = e
        n.due = cal.date(byAdding: .day, value: days, to: today) ?? now
        return n
    }

    /// والعدُّ وحدَه: كم أصبتَ وكم أخطأتَ وأيُّهما آخرُك
    static func tally(_ r: SRSRecord, right: Bool, now: Date = .now) -> SRSRecord {
        var n = r
        if right { n.ok += 1 } else { n.no += 1 }
        n.last = right
        n.history = String((n.history + (right ? "y" : "n")).suffix(50))
        n.seen = now
        return n
    }

    /// المرحلةُ كما يلوّنها الموقع: قصيرةُ المدى إذا حان موعدُها رجعت «نسيتها»
    static func stage(_ r: SRSRecord, now: Date = .now) -> MemoryStage {
        if r.isNew { return .new }
        if !(r.last ?? ((r.every ?? 0) > 0)) { return r.ok > 0 ? .forgot : .learning }
        if r.isOld {
            let k = old(r.every ?? 0)
            return k > 3 ? .long : .short(k)
        }
        let n = r.span ?? shortStages
        if r.stage >= n { return .long }
        if r.due <= now { return .forgot }
        let k = max(0, r.stage)
        return .short(n <= 4 ? min(3, k) : min(3, k * 4 / n))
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
