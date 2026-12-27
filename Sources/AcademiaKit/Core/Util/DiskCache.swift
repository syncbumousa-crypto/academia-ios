import Foundation

/// خبءٌ على القرص بسيط: ملفّ JSON لكل مفتاح في مجلّد Caches — لفتح التطبيق بلا شبكة
/// (الموقع يقلع من الخبء أولًا ثم يحدّث). ولكل مجتمع مفاتيحه، كما يفصل `com.js` مخازنها.
enum DiskCache {
    private static let dir: URL = {
        let d = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("academia", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }()

    /// ما كتبه صاحبُه (سجلُّ مذاكرته واختباراتُه ومسوّداتُ مساهماته) لا يسكن مجلدًا يُفرغه النظامُ إن ضاق
    private static let own: URL = {
        let d = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("academia", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }()

    private static func url(_ key: String, _ base: URL? = nil) -> URL {
        let safe = key.replacingOccurrences(of: "[^A-Za-z0-9_.-]", with: "_", options: .regularExpression)
        return (base ?? dir).appendingPathComponent(safe + ".json")
    }

    static func save<T: Encodable>(_ value: T, key: String) {
        guard let data = try? JSONEncoder().encode(value) else { return }
        try? data.write(to: url(key), options: .atomic)
    }

    static func load<T: Decodable>(_ type: T.Type, key: String) -> T? {
        guard let data = try? Data(contentsOf: url(key)) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }

    private static let queue = DispatchQueue(label: "academia.disk", qos: .utility)
    /// يُكتب خلف الشاشة بترتيب وقوعه: حكمٌ في اختبارٍ لا ينتظر القرص
    static func keep<T: Encodable & Sendable>(_ value: T, key: String) {
        queue.async {
            guard let data = try? JSONEncoder().encode(value) else { return }
            try? data.write(to: url(key, own), options: .atomic)
        }
    }
    /// وما كُتب قبل هذا في المجلد المؤقّت يُقرأ منه
    static func kept<T: Decodable>(_ type: T.Type, key: String) -> T? {
        if let data = try? Data(contentsOf: url(key, own)), let v = try? JSONDecoder().decode(T.self, from: data) { return v }
        return load(type, key: key)
    }

    /// وراء كلّ كتابةٍ تنتظر: فلا يعود ما مُحي
    static func remove(_ key: String) {
        queue.sync { for u in [url(key), url(key, own)] { try? FileManager.default.removeItem(at: u) } }
    }
}

/// تفضيلاتٌ صغيرة محلّية (لا تُزامَن): المجتمع الأخير، «مجتمعاتي»، الأيقونة…
enum LocalPrefs {
    static let defaults = UserDefaults.standard

    static func get<T: Decodable>(_ key: String, as: T.Type = T.self) -> T? {
        guard let d = defaults.data(forKey: "ac." + key) else { return nil }
        return try? JSONDecoder().decode(T.self, from: d)
    }
    static func set<T: Encodable>(_ key: String, _ value: T?) {
        if let value, let d = try? JSONEncoder().encode(value) { defaults.set(d, forKey: "ac." + key) }
        else { defaults.removeObject(forKey: "ac." + key) }
    }
}
