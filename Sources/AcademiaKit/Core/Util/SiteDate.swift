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

    /// «الآن · قبل دقيقتين · قبل 3 ساعات · أمس…»: لما يتلاحق في الجلسة الواحدة
    static func since(_ d: Date, now: Date = .now) -> String {
        let s = max(0, now.timeIntervalSince(d))
        if s < 45 { return L("الآن", "just now") }
        func say(_ n: Int, _ one: String, _ two: String, _ few: String, _ many: String) -> String { n <= 1 ? one : n == 2 ? two : "قبل \(n) " + (n <= 10 ? few : many) }
        let m = Int(s / 60)
        if m < 60 { return L(say(m, "قبل دقيقة", "قبل دقيقتين", "دقائق", "دقيقة"), m <= 1 ? "a minute ago" : "\(m) minutes ago") }
        let h = m / 60
        if h < 24 { return L(say(h, "قبل ساعة", "قبل ساعتين", "ساعات", "ساعة"), h == 1 ? "an hour ago" : "\(h) hours ago") }
        let n = h / 24
        if n < 30 { return L(say(n, "أمس", "قبل يومين", "أيام", "يومًا"), n == 1 ? "yesterday" : "\(n) days ago") }
        let o = n / 30
        if o < 12 { return L(say(o, "قبل شهر", "قبل شهرين", "أشهر", "شهرًا"), o == 1 ? "a month ago" : "\(o) months ago") }
        return L(say(o / 12, "قبل سنة", "قبل سنتين", "سنوات", "سنة"), o / 12 == 1 ? "a year ago" : "\(o / 12) years ago")
    }

    /// «26/12/2026 · 2:05 م» بتوقيت الرياض كبقيّة تواريخ الموقع
    static func stamp(_ d: Date) -> String {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Asia/Riyadh") ?? .current
        let p = c.dateComponents([.year, .month, .day, .hour, .minute], from: d)
        let h = p.hour ?? 0
        let day: String = "\(p.day ?? 0)/\(p.month ?? 0)/\(p.year ?? 0)"
        let clock: String = String(format: "%d:%02d", h % 12 == 0 ? 12 : h % 12, p.minute ?? 0)
        return "\(day) · \(clock)\(h < 12 ? L(" ص", " AM") : L(" م", " PM"))"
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
