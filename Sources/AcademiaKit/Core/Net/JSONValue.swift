import Foundation

/// قيمة JSON عامّة — أجسام المساهمات متعدّدة الأشكال حسب القسم (`sec`)،
/// فتُفكّ أولًا هكذا ثم تُقرأ بحسب نوعها. وهو نفس ما يفعله المحرّك: يقرأ ما يعرف ويترك ما لا يعرف.
enum JSONValue: Codable, Hashable, Sendable {
    case string(String), number(Double), bool(Bool), object([String: JSONValue]), array([JSONValue]), null

    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { self = .null }
        else if let b = try? c.decode(Bool.self) { self = .bool(b) }
        else if let n = try? c.decode(Double.self) { self = .number(n) }
        else if let s = try? c.decode(String.self) { self = .string(s) }
        else if let a = try? c.decode([JSONValue].self) { self = .array(a) }
        else { self = .object(try c.decode([String: JSONValue].self)) }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .string(let s): try c.encode(s)
        case .number(let n): try c.encode(n)
        case .bool(let b): try c.encode(b)
        case .object(let o): try c.encode(o)
        case .array(let a): try c.encode(a)
        case .null: try c.encodeNil()
        }
    }

    subscript(key: String) -> JSONValue? {
        if case .object(let o) = self { return o[key] }
        return nil
    }

    var string: String? {
        switch self {
        case .string(let s): return s
        case .number(let n): return n == n.rounded() ? String(Int64(n)) : String(n)
        default: return nil
        }
    }
    var double: Double? {
        switch self {
        case .number(let n): return n
        case .string(let s): return Double(s)
        case .bool(let b): return b ? 1 : 0
        default: return nil
        }
    }
    /// ما جاوز ما يسعه العددُ الصحيح يقف عند حدّه، وما ليس رقمًا فلا شيء
    var int: Int? {
        guard let d = double, !d.isNaN else { return nil }
        return Int(max(-9e15, min(9e15, d)))
    }
    var bool: Bool? {
        switch self {
        case .bool(let b): return b
        case .number(let n): return n != 0
        case .string(let s): return s == "1" || s == "true"
        default: return nil
        }
    }
    var array: [JSONValue]? { if case .array(let a) = self { return a }; return nil }
    var object: [String: JSONValue]? { if case .object(let o) = self { return o }; return nil }
    var isNull: Bool { if case .null = self { return true }; return false }

    /// يفكّ القيمة إلى نوع Codable (عبر ترميز وسيط — يكفي لأجسامٍ صغيرة ومتوسطة)
    func decode<T: Decodable>(_ type: T.Type) -> T? {
        guard let data = try? JSONEncoder().encode(self) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }
}

/// يفكّ 0/1 و true/false و "1"
@propertyWrapper
struct LenientBool: Codable, Hashable, Sendable {
    var wrappedValue: Bool
    init(wrappedValue: Bool) { self.wrappedValue = wrappedValue }
    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if let b = try? c.decode(Bool.self) { wrappedValue = b }
        else if let i = try? c.decode(Int.self) { wrappedValue = i != 0 }
        else if let s = try? c.decode(String.self) { wrappedValue = (s == "1" || s == "true") }
        else { wrappedValue = false }
    }
    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        try c.encode(wrappedValue)
    }
}

extension KeyedDecodingContainer {
    /// غيابُ المفتاح = false، لا خطأ
    func decode(_ type: LenientBool.Type, forKey key: Key) throws -> LenientBool {
        try decodeIfPresent(type, forKey: key) ?? LenientBool(wrappedValue: false)
    }
}

/// الطوابع الزمنية مختلطة في الخادم: ثوانٍ وأجزاءُ ألف. ما فوق ١٠¹¹ أجزاءُ ألف.
enum Stamp {
    static func date(_ raw: Int64?) -> Date? {
        guard let raw, raw > 0 else { return nil }
        let secs = raw > 100_000_000_000 ? Double(raw) / 1000 : Double(raw)
        return Date(timeIntervalSince1970: secs)
    }
    static func ms(_ date: Date = .now) -> Int64 { Int64(date.timeIntervalSince1970 * 1000) }
}

/// عددٌ يصل رقمًا أو نصًّا (أعمدة bigint في Postgres قد تُرسل نصوصًا)
struct FlexInt: Codable, Hashable, Sendable {
    var value: Int64
    init(_ v: Int64) { value = v }
    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if let i = try? c.decode(Int64.self) { value = i }
        else if let d = try? c.decode(Double.self) { value = Int64(d) }
        else if let s = try? c.decode(String.self), let i = Int64(s) { value = i }
        else if let b = try? c.decode(Bool.self) { value = b ? 1 : 0 }
        else { value = 0 }
    }
    func encode(to encoder: Encoder) throws { var c = encoder.singleValueContainer(); try c.encode(value) }
}
