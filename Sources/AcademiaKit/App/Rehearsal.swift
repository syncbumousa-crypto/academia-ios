import Foundation

/// للفحص التلقائيّ على جهازٍ افتراضيّ (‎tools/ci-build.yml‎): يفتح شاشةً بعينها ليُرى أنّها لا تطيح.
/// ‎AC_OPEN=maslakh/IAS 111/maydan/summary+bank‎ — المكانُ ثمّ المادةُ ثمّ القسمُ ثمّ ما يُفتح في المساهمات.
/// و‎maslakh@chats‎ بابٌ من أبواب الشريط (‎account · nook · library · garden · chats‎)، و‎@find‎ البحث، و‎@down‎ الصفحةُ نازلة (و‎@up‎ نزلت ثمّ صعدت قليلًا)، و‎@slide‎ الانزلاقُ إلى الرسائل في وسطه،
/// وبعد الباب ما يُفتح فيه: ‎@account.kept‎ غيرُ المنشور و‎.settings‎ لوحةُ الترس و‎.all‎ الإعداداتُ كلُّها، و‎@library.bell‎ و‎@library.skins‎ (ألوانُ الشريط كلُّها)، و‎@chats.open‎ أوّلُ محادثة و‎.friends‎ و‎.groups‎، و‎@nook.open‎ مربّعاتُ المادة منشورة (و‎/MGT 301/maydan/summary‎ ميدانُها مفتوح، و‎@nook.half‎ خانةٌ تُفتح وهي في وسط حركتها، و‎.down‎ معها الصفحةُ نازلة). و‎.light‎ بالفاتح، و‎.wide‎ شريطُ الآيباد عريض،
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
    /// الصفحةُ نازلة
    static var down: Bool { door.contains("down") }
    static var course: String? { bit(1) }
    static var tab: CourseTab? { bit(2).flatMap { CourseTab(rawValue: $0) } }
    static var areas: [PackArea] { (bit(3) ?? "").split(separator: "+").compactMap { PackArea(rawValue: String($0)) } }

    // MARK: العضوُ الوهميّ

    static let user = PublicUser(id: "udbf4a46c9534b8183ddf8400", name: "wq45", email: "me@example.com", img: "/api/media/84f5b55b5161319af21207543f516baea6162888575a9761a14d24da6bc46760")
    static let nook = """
    {"terms":["24A","24B","24C","25A","26B"],"termDates":{"26B":{"s":"2026-08-30","e":"2027-01-14"}},"lastNook":{"term":"26B","code":"MGT 301"},"nkMd":{"u":"udbf4a46c9534b8183ddf8400","t":1,"c":{"MGT 301":1}},
     "libs":{"24A":[{"code":"ACCT 110"}],"24B":[{"code":"IAS 111"}],"26B":[{"code":"MGT 301","picks":{"docDr":"dr-1","absMe":{"abs":1,"late":2},"gradeMe":{"اختبار أول":{"g":17,"d":"2026-11-02"},"اختبار ثاني":{"d":"2027-01-10"}}}},{"code":"STAT 214"},{"code":"ICS 104"},{"code":"MATH 105"}]}}
    """
    /// ما كتبه لمادة ركنه: أقسامُها الأربعة، وميدانُه الذي فيه
    static let study: [String: String] = [
        "MGT 301": """
        [{"id":"r1","uid":"\(user.id)","sec":"info","st":"priv","ts":1796945779409,"data":{"book":"Management","type":"theory","lang":"en","rel":40,"desc":"مادة تعطيك أساسيات الإدارة.","topics":[{"num":"1","name":"Introduction to management"},{"num":"2","name":"Planning"},{"num":"3","name":"Strategy"},{"num":"4","name":"Organizing"},{"num":"5","name":"Leadership"},{"num":"6","name":"Control"}]}},
         {"id":"r2","uid":"\(user.id)","sec":"doc","st":"priv","ts":1796945779409,"data":{"docs":[{"id":"dr-1","n":"دكتور المعاينة","e":"doctor@example.com","bld":"24","room":"210","teach":9,"grade":8,"d":"شرحه مرتب.","hours":[{"day":0,"from":{"h":"10","m":"00","ap":"am"},"to":{"h":"11","m":"00","ap":"am"}},{"day":2,"from":{"h":"1","m":"00","ap":"pm"},"to":{"h":"2","m":"00","ap":"pm"}}]}]}},
         {"id":"r3","uid":"\(user.id)","sec":"abs","st":"priv","ts":1796945779409,"data":{"free":3,"dedFrom":4,"dedAmt":2,"dn":9,"late":3}},
         {"id":"r4","uid":"\(user.id)","sec":"grade","st":"priv","ts":1796945779409,"data":{"method":"avg","items":[{"name":"اختبار أول","pct":20},{"name":"اختبار ثاني","pct":20},{"name":"مشروع","pct":25},{"name":"نهائي","pct":35}]}}]
        """,
        "MGT 301::ركن": """
        [{"id":"r5","uid":"\(user.id)","sec":"cards","st":"priv","ts":1796945779409,"data":{"title":"","deck":[
            {"id":"k1","t":"f","name":"الاستراتيجية","ci":3,"open":true,"ch":[
              {"id":"k2","t":"f","name":"أساسيات","ci":4,"open":true,"ch":[{"id":"k3","t":"c","f":"الإدارة الاستراتيجية","b":"ما يفعله المدراء لصياغة استراتيجيات المنظمة."},{"id":"k4","t":"c","f":"نموذج العمل","b":"كيف تكسب الشركة المال: هل يدفع العملاء مقابل ما تصنعه؟"}]},
              {"id":"k5","t":"c","f":"الميزة التنافسية","b":"ما يميز المنظمة عن منافسيها."}]},
            {"id":"k6","t":"f","name":"أدوات التخطيط","ci":6,"open":true,"ch":[{"id":"k7","t":"c","f":"التنبؤ","b":"توقع النتائج قبل حدوثها."}]}],
          "qb":[{"id":"q1","t":"f","name":"الفصل الثامن","ci":7,"open":true,"ch":[
              {"id":"q2","t":"q","ctype":"basic","f":"Opportunities are:","ok":1,"b":"<ul><li>Activities the firm does well</li><li>Positive trends in external factors</li><li>Positive trends inside the firm</li></ul>"},
              {"id":"q3","t":"q","ctype":"basic","f":"A mission is:","ok":0,"b":"<ul><li>A statement of the organization’s purpose</li><li>A list of long-term goals</li></ul>"}]}]}},
         {"id":"r6","uid":"\(user.id)","sec":"videos","st":"priv","ts":1796945779409,"data":{"deck":[{"id":"v1","t":"v","vt":"link","name":"شرح الفصل الثامن","v":"https://www.youtube.com/watch?v=aqz-KE-bpKQ","dur":"10:34"}]}}]
        """,
    ]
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
