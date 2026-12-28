import Foundation

/// للفحص التلقائيّ على جهازٍ افتراضيّ (‎tools/ci-build.yml‎): يفتح شاشةً بعينها ليُرى أنّها لا تطيح.
/// ‎AC_OPEN=maslakh/IAS 111/maydan/summary+bank‎ — المكانُ ثمّ المادةُ ثمّ القسمُ ثمّ ما يُفتح في المساهمات.
/// و‎maslakh@chats‎ بابٌ من أبواب الشريط (‎account · nook · library · garden · chats‎)، و‎@find‎ البحث، و‎@down‎ الصفحةُ نازلة (و‎@up‎ نزلت ثمّ صعدت قليلًا)، و‎@slide‎ الانزلاقُ إلى الرسائل في وسطه،
/// وبعد الباب ما يُفتح فيه: ‎@account.kept‎ غيرُ المنشور و‎.settings‎ لوحةُ الترس و‎.all‎ الإعداداتُ كلُّها، و‎@library.bell‎، و‎@chats.open‎ أوّلُ محادثة و‎.friends‎ و‎.groups‎. و‎.light‎ بالفاتح، و‎.wide‎ شريطُ الآيباد عريض،
/// و‎+me‎ في آخره عضوٌ وهميّ (بلا رمز دخول، ولا يُكتب إلى الخادم شيء).
/// وعلى الجهاز الحقيقيّ لا يُقرأ شيء
enum Rehearsal {
    private static let raw: String = {
        #if targetEnvironment(simulator)
        return ProcessInfo.processInfo.environment["AC_OPEN"] ?? ""
        #else
        return ""
        #endif
    }()
    static let member = raw.hasSuffix("+me")
    private static let parts: [String] = (member ? String(raw.dropLast(3)) : raw).split(separator: "/").map(String.init)
    private static func bit(_ i: Int) -> String? { parts.indices.contains(i) ? parts[i] : nil }

    static var space: Space? {
        guard let p = bit(0)?.split(separator: "@").first else { return nil }
        return Community(rawValue: String(p)).map { Space.community($0) } ?? .hub
    }
    private static var door: [String] {
        guard let p = bit(0), let i = p.firstIndex(of: "@") else { return [] }
        return p[p.index(after: i)...].split(separator: ".").map(String.init)
    }
    static var page: String? { door.first }
    static var part: String? { door.dropFirst().first }
    /// شريطُ الآيباد عريض
    static var wide: Bool { door.contains("wide") }
    static var light: Bool { door.contains("light") }
    static var course: String? { bit(1) }
    static var tab: CourseTab? { bit(2).flatMap { CourseTab(rawValue: $0) } }
    static var areas: [PackArea] { (bit(3) ?? "").split(separator: "+").compactMap { PackArea(rawValue: String($0)) } }

    // MARK: العضوُ الوهميّ

    static let user = PublicUser(id: "udbf4a46c9534b8183ddf8400", name: "wq45", email: "me@example.com", img: "/api/media/84f5b55b5161319af21207543f516baea6162888575a9761a14d24da6bc46760")
    static let nook = """
    {"terms":["الترم الأول","الترم الثاني"],"termDates":{"الترم الثاني":{"s":"2026-11-01","e":"2027-02-20"}},"libs":{"الترم الثاني":[{"code":"IAS 111"},{"code":"ACCT 110"},{"code":"MATH 101"}]}}
    """
    static let posts = """
    [{"id":"a","code":"IAS 111","sec":"cards","st":"pub","likes":12},{"id":"b","code":"ACCT 110","sec":"videos","st":"pub","likes":3},{"id":"c","code":"ACCT 210","sec":"info","st":"pub","likes":0},
     {"id":"d","code":"PHYS 101::معمل","sec":"srcU","st":"pub","likes":41},{"id":"e","code":"MATH 101","sec":"doc","st":"pub"},{"id":"h","code":"MGT 301","sec":"cards","st":"pub","likes":7},{"id":"i","code":"ICS 104","sec":"cards","st":"pub"},
     {"id":"f","code":"ACCT 301","sec":"cards","st":"priv"},{"id":"g","code":"MATH 106","sec":"srcP","st":"unlist"}]
    """
    static var chats: [ChatGroup]? {
        guard member else { return nil }
        let now = Int64(Date.now.timeIntervalSince1970)
        let js = """
        [{"id":"g1","code":"IAS 111","name":"إسلامي 111","my":"member","unread":3,"n":24,"last_ts":\(now - 900),"last":{"name":"نورة","txt":"رفعت ملخص الفصل الرابع"}},
         {"id":"g2","code":"ACCT 110","name":"محاسبة 110، شعبة 4","my":"owner","vis":"priv","n":11,"last_ts":\(now - 90000),"last":{"name":"سلمان","txt":"متى الاختبار الثاني؟ أحد عنده فكرة عن الفصول الداخلة"}},
         {"id":"g3","code":"ZZZ 999","name":"مجموعة المشروع","my":"member","n":5,"last_ts":\(now - 400000)}]
        """
        return try? JSONDecoder().decode([ChatGroup].self, from: Data(js.utf8))
    }
    static var messages: [ChatMessage]? { member ? talk : nil }
    static var talk: [ChatMessage] {
        let now = Int64(Date.now.timeIntervalSince1970), me = user.id
        let js = """
        [{"id":"1","uid":"n","name":"نورة","txt":"السلام عليكم، أحد عنده ملخص الفصل الرابع؟","ts":\(now - 90000)},
         {"id":"2","uid":"s","name":"سلمان","txt":"وعليكم السلام، موجود بقسم الميدان","ts":\(now - 89000)},
         {"id":"3","uid":"n","name":"نورة","txt":"شكرًا، لقيته","ts":\(now - 1500)},
         {"id":"4","uid":"n","name":"نورة","txt":"بس فيه صفحتين ناقصة، اللي عن أركان الإيمان. تقدر تصورها وترفعها مع المصادر؟","ts":\(now - 1400)},
         {"id":"5","uid":"\(me)","name":"wq45","txt":"أبشري","ts":\(now - 1200),"reply":"4"},
         {"id":"6","uid":"\(me)","name":"wq45","txt":"رفعتها الحين، شوفيها في المصادر وقولي لي إذا باقي شي","ts":\(now - 1000)},
         {"id":"7","uid":"n","name":"نورة","txt":"رفعت ملخص الفصل الرابع","ts":\(now - 900)}]
        """
        return (try? JSONDecoder().decode([ChatMessage].self, from: Data(js.utf8))) ?? []
    }
}
