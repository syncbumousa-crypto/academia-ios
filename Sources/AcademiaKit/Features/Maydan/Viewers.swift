import Foundation

/// معرّفُ فيديو ‎YouTube‎ من أيّ صيغةٍ لرابطه
enum YouTube {
    static func id(_ s: String) -> String? {
        let patterns = [#"youtu\.be/([A-Za-z0-9_-]{6,})"#, #"[?&]v=([A-Za-z0-9_-]{6,})"#, #"/embed/([A-Za-z0-9_-]{6,})"#, #"/shorts/([A-Za-z0-9_-]{6,})"#]
        for p in patterns {
            if let r = s.range(of: p, options: .regularExpression) {
                let m = String(s[r])
                return m.components(separatedBy: CharacterSet(charactersIn: "/=")).last
            }
        }
        return nil
    }
}
