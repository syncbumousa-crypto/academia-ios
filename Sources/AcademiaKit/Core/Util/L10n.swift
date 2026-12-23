import SwiftUI

/// اللغة على طريقة الموقع: كل نصّ زوجٌ (عربي، إنجليزي) عند موضعه — `GL(ar, en)` في المحرّك.
/// فلا ملفّ ترجمة منفصل يتأخّر عن الواجهة، وتبديل اللغة فوريّ بلا إعادة تشغيل.
enum AppLanguage: String, Codable, CaseIterable, Identifiable, Sendable {
    case ar, en
    var id: String { rawValue }
    var direction: LayoutDirection { self == .ar ? .rightToLeft : .leftToRight }
    /// الأرقام لاتينيّة في اللغتين (0-9) كالموقع — لا هنديّة
    var locale: Locale { Locale(identifier: self == .ar ? "ar-SA@numbers=latn" : "en-GB") }
    var label: String { self == .ar ? "عربي" : "English" }
}

enum L10n {
    struct Pair: Hashable, Sendable {
        let ar: String
        let en: String
        init(_ ar: String, _ en: String) { self.ar = ar; self.en = en }
        func callAsFunction(_ lang: AppLanguage) -> String { lang == .ar ? ar : en }
    }

    /// اللغة الحالية — تُكتب من `AppModel` وتُقرأ في كل مكان
    nonisolated(unsafe) static var current: AppLanguage = .ar
}

/// النص المترجم الآن — `L("المكتبة", "Library")`
func L(_ ar: String, _ en: String) -> String { Live.text(L10n.current == .ar ? ar : en) }

extension L10n.Pair {
    var now: String { self(L10n.current) }
}

// MARK: - أعداد عربية بصيغ الجمع

enum ArabicPlural {
    /// «مادة واحدة · مادتان · ٣ مواد · ١١ مادة»
    static func count(_ n: Int, one: String, two: String, few: String, many: String) -> String {
        switch n {
        case 0: return "0 \(many)"
        case 1: return one
        case 2: return two
        case 3...10: return "\(n) \(few)"
        default: return "\(n) \(many)"
        }
    }

    static func courses(_ n: Int) -> String {
        L10n.current == .ar
            ? count(n, one: "مادة واحدة", two: "مادتان", few: "مواد", many: "مادة")
            : "\(n) course\(n == 1 ? "" : "s")"
    }

    static func contributions(_ n: Int) -> String {
        L10n.current == .ar
            ? count(n, one: "مساهمة واحدة", two: "مساهمتان", few: "مساهمات", many: "مساهمة")
            : "\(n) contribution\(n == 1 ? "" : "s")"
    }

    static func absences(_ n: Int) -> String {
        L10n.current == .ar
            ? count(n, one: "غياب واحد", two: "غيابان", few: "غيابات", many: "غيابًا")
            : "\(n) absence\(n == 1 ? "" : "s")"
    }

    static func questions(_ n: Int) -> String {
        L10n.current == .ar
            ? count(n, one: "سؤال واحد", two: "سؤالان", few: "أسئلة", many: "سؤالًا")
            : "\(n) question\(n == 1 ? "" : "s")"
    }

    static func cards(_ n: Int) -> String {
        L10n.current == .ar
            ? count(n, one: "بطاقة واحدة", two: "بطاقتان", few: "بطائق", many: "بطاقة")
            : "\(n) card\(n == 1 ? "" : "s")"
    }
}

// MARK: - تطبيع العربي للبحث (كما في «استكشاف»: بلا تشكيل، أإآ→ا، ة→ه، ى→ي)

enum ArabicSearch {
    static func normalize(_ s: String) -> String {
        var out = s.lowercased()
        out = out.unicodeScalars.filter { !(0x064B...0x065F).contains($0.value) && $0.value != 0x0670 && $0.value != 0x0640 }
            .reduce(into: "") { $0.unicodeScalars.append($1) }
        let map: [Character: Character] = ["أ": "ا", "إ": "ا", "آ": "ا", "ة": "ه", "ى": "ي", "ؤ": "و", "ئ": "ي"]
        out = String(out.map { map[$0] ?? $0 })
        return out.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// كلُّ كلمة في الاستعلام موجودةٌ في النص (AND)
    static func matches(_ query: String, in haystack: String) -> Bool {
        let q = normalize(query)
        guard !q.isEmpty else { return true }
        let h = normalize(haystack)
        return q.split(separator: " ").allSatisfy { h.contains($0) }
    }
}
