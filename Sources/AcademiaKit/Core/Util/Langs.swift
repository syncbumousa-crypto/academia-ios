import Foundation

/// لغاتُ المحتوى كما في سجلّ الموقع: لغتان لك تتنقّل بينهما، والباقي عند الحاجة. ولا تفرض لغةُ التطبيق شيئًا عليها
enum Langs {
    struct Lang: Identifiable, Hashable, Sendable {
        let code: String
        /// اسمُها بها، واختصارُها
        let name: String
        let short: String
        var rtl = false
        var id: String { code }
    }
    static let all: [Lang] = [
        Lang(code: "ar", name: "العربية", short: "ع", rtl: true),
        Lang(code: "en", name: "English", short: "EN"),
        Lang(code: "fr", name: "Français", short: "FR"),
        Lang(code: "es", name: "Español", short: "ES"),
        Lang(code: "id", name: "Bahasa Indonesia", short: "ID"),
        Lang(code: "tr", name: "Türkçe", short: "TR")
    ]
    static func of(_ c: String?) -> Lang? { all.first { $0.code == c } }

    /// لغتاه: ما اختاره، وإلّا لغةُ التطبيق وثانيةُ جهازه، وإلّا العربيةُ والإنقليزية
    static var mine: [String] {
        let known = Set(all.map(\.code))
        let device = Locale.preferredLanguages.map { String($0.prefix { $0 != "-" && $0 != "_" }).lowercased() }.filter(known.contains)
        let p = LocalPrefs.get("ln.p", as: String.self).flatMap { known.contains($0) ? $0 : nil } ?? L10n.current.rawValue
        let s = LocalPrefs.get("ln.s", as: String.self).flatMap { known.contains($0) && $0 != p ? $0 : nil } ?? device.first { $0 != p } ?? (p == "ar" ? "en" : "ar")
        return [p, s]
    }
    /// اختيارُ إحداهما مكانَ الأخرى يبدّلهما
    static func choose(_ c: String, second: Bool) {
        let m = mine
        let p = second ? (c == m[0] ? m[1] : m[0]) : c
        let s = second ? c : (c == m[1] ? m[0] : m[1])
        LocalPrefs.set("ln.p", p)
        LocalPrefs.set("ln.s", s)
    }

    /// لغتاه في حسابه: تُؤخذان ما لم يختر هنا
    static func adopt(_ p: String?, _ s: String?) {
        guard LocalPrefs.get("ln.p", as: String.self) == nil, let p, let s, p != s, of(p) != nil, of(s) != nil else { return }
        LocalPrefs.set("ln.p", p)
        LocalPrefs.set("ln.s", s)
    }

    /// اسمُها بلغة التطبيق
    static func name(_ c: String) -> String {
        if L10n.current == .ar, c == "ar" { return "العربية" }
        if L10n.current == .ar, c == "en" { return "الإنقليزية" }
        return Locale(identifier: L10n.current.rawValue).localizedString(forLanguageCode: c) ?? of(c)?.name ?? c
    }

    // MARK: لغةُ النصّ

    /// ما ليس كلامًا: الروابطُ والبريدُ والوسوم، والرموزُ الملصقةُ بالأرقام (‎ACCT301‎)، والفراغاتُ والأرقام
    private static let skip = try? NSRegularExpression(pattern: #"https?://\S+|www\.\S+|\S+@\S+\.\S+|\b[A-Za-z]{1,6}\s?\d{2,4}[A-Za-z]?\b|\b(?:[A-Za-z]\.)+[A-Za-z]+\b|\b[A-Za-z]\+|\{\{[^}]*\}\}|<[^>]+>|&[a-z]+;"#)
    private static let words: [String: Set<String>] = {
        let w = [
            "en": "the and of to is in that for with are this it be on as by from which was not have",
            "fr": "le la les des et est une du dans que pour pas sur avec qui au ce sont aux cette être",
            "es": "el los las de que y en un una es por con para del se no su al lo como más está",
            "id": "yang dan di ini itu dengan untuk dari tidak ke pada adalah akan dalam juga atau bisa ada",
            "tr": "ve bir bu için ile da de olarak çok ne daha gibi olan değil ama var mi ya en"
        ]
        return w.mapValues { Set($0.split(separator: " ").map(String.init)) }
    }()
    private static let marks: [String: Set<Character>] = ["tr": Set("ğışİŞĞ"), "es": Set("ñ¿¡"), "fr": Set("èêëœùûîïâ")]

    /// بنسبة الحروف، ثمّ بكلماتها الشائعة لِما حروفُه لاتينيّة — ‎nil‎: لا كلامَ فيه
    static func detect(_ text: String) -> String? {
        let whole = NSRange(text.startIndex..., in: text)
        let t = skip?.stringByReplacingMatches(in: text, range: whole, withTemplate: " ") ?? text
        var arab = 0, latin = 0
        for u in t.unicodeScalars {
            switch u.value {
            case 0x600...0x6FF, 0x750...0x77F, 0xFB50...0xFDFF, 0xFE70...0xFEFF: if u.properties.isAlphabetic { arab += 1 }
            case 0x41...0x5A, 0x61...0x7A, 0xC0...0x24F: latin += 1
            default: break
            }
        }
        if arab + latin == 0 { return nil }
        if arab >= latin { return "ar" }
        var best = "en", top = 0
        let ws = t.lowercased().split { !$0.isLetter }.map(String.init)
        for l in all where !l.rtl {
            var n = 0
            if let set = words[l.code] { for w in ws where set.contains(w) { n += 1 } }
            if let m = marks[l.code] { for c in t where m.contains(c) { n += 2 } }
            if n > top { top = n; best = l.code }
        }
        return best
    }
}
