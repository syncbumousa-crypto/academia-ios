import Foundation

/// تاريخ المساهمة بصيغة الموقع نفسها (‎agoTxt‎ / ‎absDateTxt‎) — بلغة التطبيق لا لغة الجهاز
enum SiteDate {
    /// «اليوم · أمس · قبل يومين · قبل ٣ أيام · قبل أسبوعين · قبل شهر · قبل ٣ أشهر · قبل سنة · قبل ٨ سنوات · قبل ١٣ سنة»
    static func ago(_ d: Date, now: Date = .now) -> String {
        let n = max(0, Int(now.timeIntervalSince(d) / 86_400))
        return L(arAgo(n), enAgo(n))
    }

    /// يوم/شهر/سنة بالأرقام (‎13/4/2013‎) — لا اسم شهر
    static func absolute(_ d: Date) -> String {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!   // كالموقع: ‎toISOString().slice(0, 10)‎
        let p = c.dateComponents([.year, .month, .day], from: d)
        return "\(p.day ?? 0)/\(p.month ?? 0)/\(p.year ?? 0)"
    }

    private static func arAgo(_ n: Int) -> String {
        if n == 0 { return "اليوم" }
        if n == 1 { return "أمس" }
        if n == 2 { return "قبل يومين" }
        if n <= 10 { return "قبل \(n) أيام" }
        if n < 30 { let w = Int((Double(n) / 7).rounded()); return w == 2 ? "قبل أسبوعين" : "قبل \(w) أسابيع" }
        if n < 365 {
            let m = Int((Double(n) / 30).rounded())
            return m == 1 ? "قبل شهر" : m == 2 ? "قبل شهرين" : m <= 10 ? "قبل \(m) أشهر" : "قبل \(m) شهرًا"
        }
        let y = Int((Double(n) / 365).rounded())
        return y == 1 ? "قبل سنة" : y == 2 ? "قبل سنتين" : y <= 10 ? "قبل \(y) سنوات" : "قبل \(y) سنة"
    }

    private static func enAgo(_ n: Int) -> String {
        if n == 0 { return "today" }
        if n == 1 { return "yesterday" }
        if n <= 10 { return "\(n)d ago" }
        if n < 30 { return "\(Int((Double(n) / 7).rounded()))w ago" }
        if n < 365 { return "\(Int((Double(n) / 30).rounded()))mo ago" }
        return "\(Int((Double(n) / 365).rounded()))y ago"
    }
}
