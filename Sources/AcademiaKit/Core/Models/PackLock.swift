import Foundation

/// المدفوعُ مقفلٌ على من لم يشترِه كما في الموقع (‎pcLkRule‎ و‎pcLkAt‎): ما سُعِّر بمجلده أو بمساحته أو مع المساهمة كلِّها، إلّا ما
/// أُهدي معاينةً. والمجلدُ المقفلُ يُوسَّع ويُرى ما تحته من مجلداتٍ وأعداد، ولا يُفتح منه شيء
struct PackLock: Hashable, Sendable {
    /// ما يُشترى فيفتحه: ‎all‎، أو مجلدٌ بمعرّفه، أو مساحةٌ (‎@bank‎ أو ‎bank‎ في التسعير القديم) — وثمنُه
    struct Price: Hashable, Sendable { let key: String; let amount: Double }

    /// حالُ ما في الشجرة: الورقةُ بنفسها، والمجلدُ بما تحته
    struct Spot: Hashable, Sendable {
        var price: Price?
        var isFolder = false
        var locked = 0, open = 0, gifts = 0
        var isGift = false
        /// لا شيءَ فيه يُفتح
        var isShut: Bool { isFolder ? (locked > 0 || price != nil) && open == 0 : price != nil }
        var showsPaid: Bool { isFolder ? locked > 0 || (price != nil && open == 0) : price != nil }
        var showsGift: Bool { isFolder ? gifts > 0 : isGift }
    }

    let total: Double
    /// أثمانُ المجلدات (ومعها ‎@mid‎ و‎@bank‎ و‎@path‎)، أو أثمانُ المساحات، والمعاينات
    let folders: [String: Double]
    let areas: [String: Double]
    let gifts: Set<String>
    private(set) var spots: [String: Spot] = [:]
    /// المراجعُ لا تُسعَّر بالتحديد: تُقفل مع المساهمة كلِّها أو بثمنها القديم
    private(set) var references: Price?

    static func code(_ a: PackArea) -> String {
        switch a {
        case .summary: return "mid"
        case .bank: return "bank"
        case .videos: return "path"
        case .references: return "book"
        }
    }

    init?(_ sale: JSONValue?, summary: [PackNode], bank: [PackNode], videos: [PackNode]) {
        guard let s = sale, let mode = s["m"]?.string, mode == "part" || mode == "lock", let price = s["price"]?.double, price > 0 else { return nil }
        func paid(_ j: JSONValue?) -> [String: Double] { (j?.object ?? [:]).compactMapValues { v in v.double.flatMap { $0 > 0 ? $0 : nil } } }
        let byFolder = paid(s["fp"]), byArea = paid(s["parts"]), whole = byFolder.isEmpty && byArea.isEmpty
        // «فيها معاينة» بلا تفصيلٍ لما سُعِّر: لا يُعرف ما يُقفل
        if whole && mode != "lock" { return nil }
        let free = Set((s["pv"]?.array ?? []).compactMap(\.string))
        // في التسعير بالمجلدات ما لا ثمنَ له مقفلٌ «ضمن الكل» — إلّا ما سُعِّر بالنافذة القديمة فمجانيّ
        let rest = !byFolder.isEmpty && (mode == "lock" || s["pv"]?.array != nil)
        total = price; folders = byFolder; areas = byArea; gifts = free

        func at(_ area: String, _ chain: [String]) -> Price? {
            if chain.contains(where: free.contains) { return nil }
            if whole { return Price(key: "all", amount: price) }
            if byFolder.isEmpty {
                let k = area == "path" && byArea["path"] == nil ? "vid" : area
                return byArea[k].map { Price(key: k, amount: $0) }
            }
            if area == "book" { return nil }
            if let p = byFolder["@" + area] { return Price(key: "@" + area, amount: p) }
            for id in chain { if let p = byFolder[id] { return Price(key: id, amount: p) } }
            return rest ? Price(key: "all", amount: price) : nil
        }
        var all: [String: Spot] = [:]
        func walk(_ area: String, _ ns: [PackNode], _ chain: [String], _ out: inout [String: Spot]) -> (Int, Int, Int) {
            var sum = (0, 0, 0)
            for n in ns {
                if case .folder(let f) = n {
                    let c = chain + [f.id], in_ = walk(area, f.children, c, &out)
                    out[f.id] = Spot(price: at(area, c), isFolder: true, locked: in_.0, open: in_.1, gifts: in_.2)
                    sum = (sum.0 + in_.0, sum.1 + in_.1, sum.2 + in_.2)
                } else {
                    let p = free.contains(n.id) ? nil : at(area, chain)
                    out[n.id] = Spot(price: p, isGift: p == nil)
                    sum = p == nil ? (sum.0, sum.1 + 1, sum.2 + 1) : (sum.0 + 1, sum.1, sum.2)
                }
            }
            return sum
        }
        for (area, ns) in [("mid", summary), ("bank", bank), ("path", videos)] {
            var out: [String: Spot] = [:]
            // مساحةٌ ليس فيها مدفوع: لا كبسولةَ «معاينة» فيها
            if walk(area, ns, [], &out).0 == 0 { for k in out.keys { out[k]?.isGift = false; out[k]?.gifts = 0 } }
            all.merge(out) { a, _ in a }
        }
        spots = all
        references = at("book", [])
    }

    func isShut(_ id: String) -> Bool { spots[id]?.isShut == true }
}

extension PackData {
    /// كما يراها من لم يشترِ: المقفلُ بلا متنه — يبقى اسمُ الشرح، ويُعدّ السؤالُ والمفهومُ ولا يُقرآن
    func sealed(_ l: PackLock) -> PackData {
        func seal(_ ns: [PackNode]) -> [PackNode] {
            ns.map { n in
                if case .folder(var f) = n { f.children = seal(f.children); return .folder(f) }
                guard l.isShut(n.id) else { return n }
                switch n {
                case .card(let c): return .card(PackNode.Card(id: c.id, front: "", back: "", type: c.type, lang: nil, src: c.src))
                case .question(let q): return .question(PackNode.Question(id: q.id, stem: "", optionsHTML: "", correct: nil, explanation: nil, type: q.type, key: nil, src: q.src))
                case .video(var v): v.url = nil; return .video(v)
                case .folder: return n
                }
            }
        }
        var d = self
        d.summary = seal(summary); d.bank = seal(bank); d.videos = seal(videos)
        d.lock = l
        return d
    }
}
