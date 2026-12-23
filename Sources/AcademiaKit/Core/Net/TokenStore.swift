import Foundation
import Security

/// جرّة المستخدم الوحيدة التي يحتاجها التطبيق (`academia2:tok:user` في الموقع).
/// رمزٌ معتم من ٦٤ حرفًا ست عشريًّا، عمره ستون يومًا بلا تجديد. يُحفظ في سلسلة المفاتيح.
/// ولا تُرسل جرّة الموقع (`x-as: site`) ولا قفل اللوحة (`x-alock`) أبدًا — تلك للأدمن.
final class TokenStore: @unchecked Sendable {
    static let shared = TokenStore()

    private let service = "com.acdemia.app.session"
    private let account = "user"
    private let lock = NSLock()
    private var cached: String??

    var token: String? {
        lock.lock(); defer { lock.unlock() }
        if let cached { return cached }
        let v = read()
        cached = .some(v)
        return v
    }

    func save(_ tok: String) {
        lock.lock(); defer { lock.unlock() }
        let data = Data(tok.utf8)
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                kSecAttrService as String: service,
                                kSecAttrAccount as String: account]
        SecItemDelete(q as CFDictionary)
        var add = q
        add[kSecValueData as String] = data
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        SecItemAdd(add as CFDictionary, nil)
        cached = .some(tok)
    }

    func clear() {
        lock.lock(); defer { lock.unlock() }
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                kSecAttrService as String: service,
                                kSecAttrAccount as String: account]
        SecItemDelete(q as CFDictionary)
        cached = .some(nil)
    }

    private func read() -> String? {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                kSecAttrService as String: service,
                                kSecAttrAccount as String: account,
                                kSecReturnData as String: true,
                                kSecMatchLimit as String: kSecMatchLimitOne]
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess,
              let data = out as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }
}
