import SwiftUI
import CoreText

extension Bundle {
    /// حزمة الموارد: في Xcode هي الحزمة الرئيسية، وفي Swift Playgrounds قد تكون حزمةً فرعية.
    /// لا نستعمل `Bundle.module` — يُسقط التطبيق إن لم يجد حزمته؛ نبحث بأنفسنا ونرجع للرئيسية.
    static let app: Bundle = {
        let probe = "doctor-terms"
        let main = Bundle.main
        if main.url(forResource: probe, withExtension: "json") != nil { return main }
        var dirs = [main.bundleURL, main.resourceURL].compactMap { $0 }
        dirs += dirs.map { $0.appendingPathComponent("Resources") }
        for dir in dirs {
            let items = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []
            for u in items where u.pathExtension == "bundle" {
                if let b = Bundle(url: u), b.url(forResource: probe, withExtension: "json") != nil { return b }
            }
        }
        for b in Bundle.allBundles + Bundle.allFrameworks where b.url(forResource: probe, withExtension: "json") != nil { return b }
        return main
    }()
}

/// تسجيل الخطوط وقت الإقلاع — في Swift Playgrounds لا `UIAppFonts`، فتُسجَّل من ملفاتها.
/// وفي Xcode مسجّلةٌ أصلًا، فيعود التسجيل الثاني بخطأ «مسجّل» لا يضرّ.
enum FontRegistrar {
    static func registerAll() {
        let urls = ["ttf", "otf"].flatMap { Bundle.app.urls(forResourcesWithExtension: $0, subdirectory: nil) ?? [] }
            + ["ttf", "otf"].flatMap { Bundle.app.urls(forResourcesWithExtension: $0, subdirectory: "Fonts") ?? [] }
        for url in Set(urls) {
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
    }
}
