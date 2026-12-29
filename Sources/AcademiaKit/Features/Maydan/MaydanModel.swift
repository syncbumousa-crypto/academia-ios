import SwiftUI
import Observation

/// مساهمةُ كاتبٍ واحد في «الميدان»: منشورُ البطائق (عنوانٌ وغلافٌ وملخّصٌ وبنكٌ ومراجع) ومعه منشورُ شروحه إن كان.
/// ومن له شروحٌ وحدَها فصفُّه من منشور الشروح
struct MaydanEntry: Identifiable, Hashable {
    let id: String
    let post: Post
    let videosPost: Post?
    var pack: PackData
    /// رقمُ التعديل في مساهمةٍ تُكتب
    var rev = 0

    static func == (a: Self, b: Self) -> Bool {
        a.id == b.id && a.rev == b.rev && a.post.updated == b.post.updated && a.post.ts == b.post.ts && a.post.likes == b.post.likes && a.post.liked == b.post.liked
            && a.post.st == b.post.st && a.videosPost?.id == b.videosPost?.id && a.videosPost?.updated == b.videosPost?.updated
    }
    func hash(into h: inout Hasher) { h.combine(id) }

    /// المساحاتُ التي فيها شيء، بترتيبها الثابت: شروح · مراجع · ملخّص · بنك
    var areas: [PackArea] { PackArea.ordered.filter { !isEmpty($0) } }

    func isEmpty(_ a: PackArea) -> Bool {
        switch a {
        case .videos: return pack.videos.isEmpty
        case .references: return pack.references.isEmpty
        case .summary: return pack.summary.isEmpty
        case .bank: return pack.bank.isEmpty
        }
    }
}

extension PackArea {
    /// من البداية إلى النهاية (يمينًا إلى يسارٍ بالعربيّة) — أيًّا كان ترتيبُ الفتح
    static let ordered: [PackArea] = [.videos, .references, .summary, .bank]
    var order: Int { Self.ordered.firstIndex(of: self) ?? 0 }
}

/// أعدادُ مجلدٍ بما تحته — تُحسب مرّةً للشجرة كلِّها
struct FolderStat {
    var folders = 0
    var leaves = 0
    /// ما في المجلد نفسِه لا في مجلداته
    var direct = 0
    /// مراحلُ الذاكرة الثماني: جديدة · نسيتها · أخطأت · قصيرة ١–٤ · طويلة
    var stages = [Int](repeating: 0, count: 8)
    var stageSeconds = [Double](repeating: 0, count: 8)
    var done = 0.0
    var doneSeconds = 0.0
    var seconds = 0.0

    var fraction: Double { leaves == 0 ? 0 : min(1, done / Double(leaves)) }
    var timeFraction: Double { seconds <= 0 ? fraction : min(1, doneSeconds / seconds) }

    mutating func add(_ o: FolderStat) {
        folders += o.folders; leaves += o.leaves; done += o.done; doneSeconds += o.doneSeconds; seconds += o.seconds
        for i in 0..<8 { stages[i] += o.stages[i]; stageSeconds[i] += o.stageSeconds[i] }
    }
}

/// أعدادُ مساحةٍ كاملة: لكلّ مجلدٍ، وللجذر
struct AreaStats {
    var root = FolderStat()
    var folders: [String: FolderStat] = [:]
    func of(_ id: String) -> FolderStat { folders[id] ?? FolderStat() }
}

@MainActor
enum PackCounter {
    static func index(_ s: MemoryStage) -> Int {
        switch s {
        case .new: return 0
        case .forgot: return 1
        case .learning: return 2
        case .short(let i): return 3 + min(3, max(0, i))
        case .long: return 7
        }
    }

    static func stage(_ i: Int) -> MemoryStage {
        switch i {
        case 0: return .new
        case 1: return .forgot
        case 2: return .learning
        case 7: return .long
        default: return .short(i - 3)
        }
    }

    /// `links`: أسئلةُ البنك المربوطة بكلّ مفهوم — إجابتُها تُكمل المفهوم وتقول مرحلتَه
    static func build(_ nodes: [PackNode], area: PackArea, study: StudyStore, links: [String: [String]] = [:]) -> AreaStats {
        var out = AreaStats()
        let progress = PackProgress.shared

        /// `same`: زمنٌ واحدٌ لكلّ مفهومٍ ولو كان له زمنُه
        func leaf(_ n: PackNode, fill: Double, same: Bool) -> FolderStat {
            var s = FolderStat()
            s.leaves = 1
            var secs = 0.0, done = 0.0, k = 0
            switch n {
            case .video(let v):
                secs = v.duration ?? 0
                done = progress.watched(v.id)
            case .card(let c):
                let r = study.record(c.recordID)
                k = index(AcademiaModel.stage(r))
                secs = same ? fill : c.seconds ?? fill
                if area == .summary {
                    let qs = links[c.id] ?? c.key.flatMap { links[$0] } ?? []
                    if progress.isDone(c.recordID) { done = 1 }
                    else if !qs.isEmpty { done = Double(qs.filter { study.record($0).last == true }.count) / Double(qs.count) }
                    // مرحلةُ المفهوم من أضعف ما أُجيب من أسئلته
                    let answered = qs.map { study.record($0) }.filter { !$0.isNew }.map { index(AcademiaModel.stage($0)) }
                    if r.isNew, let worst = answered.min() { k = worst }
                } else {
                    done = r.isNew ? 0 : 1
                }
            case .question(let q):
                let r = study.record(q.recordID)
                k = index(AcademiaModel.stage(r))
                secs = q.seconds ?? fill
                done = r.isNew ? 0 : 1
            case .folder: break
            }
            s.seconds = secs
            s.done = done
            s.doneSeconds = done * secs
            s.stages[k] = 1
            s.stageSeconds[k] = secs
            return s
        }

        func walk(_ ns: [PackNode], fill: Double, same: Bool = false) -> FolderStat {
            var sum = FolderStat()
            for n in ns {
                guard case .folder(let f) = n else { sum.add(leaf(n, fill: fill, same: same)); sum.direct += 1; continue }
                var sub = fill, one = same
                if area == .summary, !same, let m = f.timeMode { sub = m == "own" ? 0 : (f.timeValue ?? 60); one = m == "each" }
                var s = walk(f.children, fill: sub, same: one)
                let direct = s.direct
                s.direct = direct
                out.folders[f.id] = s
                s.folders += 1
                s.direct = 0
                sum.add(s)
            }
            return sum
        }
        let fill: Double = area == .summary ? 60 : 0
        out.root = walk(nodes, fill: fill)
        // والمفاهيمُ خارج المجلدات لها كبسولتُها: «الجذر»
        out.folders[MaydanState.rootFolder] = walk(nodes.filter { !$0.isFolder }, fill: fill)
        return out
    }
}

/// حالُ مساهمةٍ واحدة عند هذا القارئ: ما فُتح من مساحاتها، وعروضُها، وما اختير فيها. تبقى ما دام التطبيق مفتوحًا
@MainActor
@Observable
final class MaydanState {
    enum SummaryView: String, CaseIterable { case tree, cards, table
        var glyph: String { "v-" + rawValue }
        var title: L10n.Pair {
            switch self {
            case .tree: return .init("لوحة", "Board")
            case .cards: return .init("أوراق", "Papers")
            case .table: return .init("جدول", "Table")
            }
        }
    }
    enum BookMode: String, CaseIterable { case two, one, scroll
        var glyph: String { "bk-" + rawValue }
        var title: L10n.Pair {
            switch self {
            case .two: return .init("صفحتان", "Two pages")
            case .one: return .init("صفحة واحدة", "One page")
            case .scroll: return .init("صفحات متتالية", "Continuous")
            }
        }
    }
    enum BankTab: String, CaseIterable { case bank, log }

    private(set) var entry: MaydanEntry
    /// المسوّدةُ حين تكون المساهمةُ تُكتب (‎nil‎ للقراءة)
    @ObservationIgnored weak var draft: MaydanDraft?
    var editing: Bool { draft != nil }
    /// المساحاتُ التي تُعرض: في القراءة ما فيه شيء، وفي التحرير الأربعُ كلُّها
    var areas: [PackArea] { editing ? PackArea.ordered : entry.areas }
    /// المفتوحةُ بترتيبها الثابت
    private(set) var open: [PackArea] = []
    var maximized = false
    var headFolded = false
    var footFolded = false
    /// المساحةُ الملموسةُ آخرًا — لوحُها أفتح، وأدواتُها في القاع
    var focus: PackArea?

    // العروض: الشروحُ بالنقاط، والمراجعُ والبنكُ نصيبٌ من عرض الأخوات (بلا اختيارٍ: الثلثُ مع الملخّص، والنصفُ بدونه)
    var videosWidth: CGFloat = 240
    /// سحب القارئُ مقبضَ الشروح: فعرضُها ما اختار ولو فُتح المشغّل
    var videosTouched = false
    var shares: [PackArea: CGFloat] = [:]
    /// ارتفاعُ الصفّ (بأوّل لوحٍ فيه) إن سحبه القارئ
    var rowHeights: [PackArea: CGFloat] = [:]

    // الملخّص
    var summaryView: SummaryView = .table
    var expanded: Set<String> = []
    var folder: String?
    /// المجلدُ المفتوح المضغوط ثانيةً: ما فيه هو وحدَه بلا مجلداته
    var solo = false
    /// «أوراق» كلّ مجلد: في أيّ المربّعات التسعة كلُّ ورقةٍ أُرسلت إلى طرف (يبقى على الجهاز)، وترتيبُ كلّ رزمة، وما يُعرض وحدَه من المربّعات
    var piles: [String: [String: Int]] = [:]
    var pileOrder: [String: [String]] = [:]
    var pileFocus: [String: Set<Int>] = [:]
    /// مفهومٌ أُشير إليه من الكتاب أو من سؤال
    var pointed: String?
    /// لغةُ عرض الملخّص: للكلّ (‎nil‎: كما كُتب)، ولصفوفٍ وحدَها — وكبسولتُها ونطاقُها والصفُّ المحدَّد لها
    var tongue: String?
    var rowTongues: [String: String] = [:]
    var tongueOpen = false
    var tongueRow = false
    var tonguePick: String?
    @ObservationIgnored var home: Community = .maslakh
    @ObservationIgnored private var spokenMemo: (key: String, nodes: [PackNode], from: String?)?
    private var spoken: (key: String, nodes: [PackNode], from: String?) {
        let raw = entry.pack.summary
        guard !editing, tongue != nil || !rowTongues.isEmpty else { return ("", raw, nil) }
        let rows = rowTongues.map { $0.key + ":" + $0.value }.sorted().joined(separator: ",")
        let key = "\(tongue ?? "")|\(Translator.shared.rev)|" + rows
        if let m = spokenMemo, m.key == key { return m }
        var l = DeckLingo(to: tongue, rows: rowTongues, base: DeckLingo.base(entry.pack), source: .post(entry.post.id), community: home)
        let nodes = l.view(raw)
        let v = (key: key, nodes: nodes, from: l.machine > 0 && l.waiting == 0 ? l.from : nil)
        spokenMemo = v
        return v
    }
    /// شجرةُ الملخّص كما تُعرض، وما تُرجم منها آليًّا
    var deck: [PackNode] { spoken.nodes }
    var machineFrom: String? { spoken.from }
    // العددُ أو الوقت — لكلّ مساحةٍ حالُها
    var timed: Set<PackArea> = []
    // الأشجار
    var unfolded: [PackArea: Set<String>] = [:]
    var picked: Set<String> = []
    var bankTab: BankTab = .bank
    // المراجع
    var bookMode: BookMode = .two
    var bookOpen = false
    /// تكبيرُ الصفحات المتتالية الآن، وما طُلب من كبسولته
    var bookZoom: CGFloat = 1
    var zoomAsk = ZoomAsk()
    struct ZoomAsk: Equatable { var n = 0; var to: CGFloat = 1 }
    func zoomBook(_ z: CGFloat) { bookZoom = z; zoomAsk = ZoomAsk(n: zoomAsk.n + 1, to: z) }
    var source = 0
    var page = 0
    /// تظليلاتٌ مؤطّرةٌ في صفحتها: ما أُشير إليه من الملخّص، أو ما حدّده صاحبُها
    var framed: Set<String> = []
    var ask: Ask?
    /// أداةُ التظليل المختارة في التحرير، وحبرُ كلّ أداة
    var tool: MarkTool?
    var inkPen = LocalPrefs.get("maydan.ink", as: String.self).flatMap(MarkInk.init) ?? .y
    var inkBox = LocalPrefs.get("maydan.inkb", as: String.self).flatMap(MarkInk.init) ?? .b
    // الشروح
    var playing: String?
    // المدفوع: ورقةٌ مقفلةٌ لُمست فيُرى تحتها بكم تُفتح، ونافذةُ الاختيار وما اختير فيها
    var tip: String?
    var pricing = false
    var offer: Offer = .all
    enum Offer: Equatable { case all, area(PackArea), some(Set<String>) }
    // التحرير: ما يُسمّى الآن، والصفُّ المحدَّد في الجدول (‎h:‎ للترويسة)، والخانةُ التي يُكتب فيها
    var naming: String?
    /// ما حُدِّد من الأشجار بمعرّفه، مجلدًا كان أو ورقة (فالمجلدُ الفارغُ يُحدَّد كذلك)
    var marks: Set<String> = []
    var row: String?
    var cell: String?
    /// ما حُدِّد على اللوحة: بطاقةٌ أو سهم
    var card: String?
    var wire: String?
    /// نظرُه إلى لوحة كلّ مجلد، والخريطةُ المصغّرة — ونظرةُ المعروضة الأولى تقولها اللوحةُ لتذييلها
    var eyes: [String: BoardEye] = [:]
    var minimap = false
    var boardFrame: BoardFrame?
    var boardKey: String { (folder ?? "") + (solo ? "·" : "") }
    /// أدواتُ التذييل المبسوطة
    var tools: Set<String> = Set(LocalPrefs.get("maydan.tools", as: [String].self) ?? ["add", "qadd", "vadd"])

    @ObservationIgnored private var statsKey: [PackArea: String] = [:]
    @ObservationIgnored private var statsMemo: [PackArea: AreaStats] = [:]
    @ObservationIgnored private var linkMemo: [String: [String]]?
    private var linkMap: [String: [String]] {
        if let m = linkMemo { return m }
        var m: [String: [String]] = [:]
        for n in entry.pack.bank.leaves {
            switch n {
            case .question(let q): for l in q.links { m[l, default: []].append(q.recordID) }
            case .card(let c): for l in c.links { m[l, default: []].append(c.recordID) }
            default: break
            }
        }
        linkMemo = m
        return m
    }

    /// تغيّر المتنُ في التحرير: ما حُسب منه يُحسب من جديد
    func renew(_ e: MaydanEntry) {
        entry = e
        statsKey = [:]; statsMemo = [:]; factsMemo = [:]; linkMemo = nil; bankCards = nil
        if let f = folder, find(f) == nil { folder = nil; solo = false }
        settle()
        let alive = Set(e.pack.bank.leaves.map(\.id)).union(e.pack.videos.leaves.map(\.id))
        if !picked.isSubset(of: alive) { picked.formIntersection(alive) }
        if !marks.isEmpty { marks = marks.filter { trail($0, .bank) != nil || trail($0, .videos) != nil } }
    }

    /// في التحرير يُفتح أوّلُ مجلدٍ ولا يُنتظر اختيارُه — والقارئُ وحدَه يبدأ بالفراغ (كما في الموقع)
    func settle() { if editing, folder == nil { folder = summaryFolders.first?.id } }

    func nodes(_ a: PackArea) -> [PackNode] {
        switch a {
        case .videos: return entry.pack.videos
        case .bank: return entry.pack.bank
        case .summary: return entry.pack.summary
        case .references: return []
        }
    }

    /// المجلداتُ فوقه، من الجذر إليه
    func trail(_ id: String, _ a: PackArea) -> [PackNode]? {
        func walk(_ ns: [PackNode], _ t: [PackNode]) -> [PackNode]? {
            for n in ns {
                if n.id == id { return t }
                if n.isFolder, let hit = walk(n.children, t + [n]) { return hit }
            }
            return nil
        }
        return walk(nodes(a), [])
    }

    /// تحديدُ مجلدٍ يشمل ما فيه؛ ورفعُه عن واحدٍ ممّا فيه يُبقي إخوتَه
    func toggleMark(_ n: PackNode, _ a: PackArea) {
        if marks.remove(n.id) != nil { return }
        let up = trail(n.id, a) ?? []
        if let k = up.firstIndex(where: { marks.contains($0.id) }) {
            marks.remove(up[k].id)
            let path = up[k...].map(\.id) + [n.id]
            for (i, f) in up[k...].enumerated() { for c in f.children where c.id != path[i + 1] { marks.insert(c.id) } }
            return
        }
        func under(_ x: PackNode) { for c in x.children { marks.remove(c.id); under(c) } }
        under(n)
        marks.insert(n.id)
    }

    /// رؤوسُ ما حُدِّد في مساحة
    func marked(_ a: PackArea) -> [PackNode] {
        func walk(_ ns: [PackNode]) -> [PackNode] { ns.flatMap { marks.contains($0.id) ? [$0] : walk($0.children) } }
        return marks.isEmpty ? [] : walk(nodes(a))
    }

    init(entry: MaydanEntry) {
        self.entry = entry
        if let v = LocalPrefs.get("maydan.view", as: String.self).flatMap(SummaryView.init) { summaryView = v }
        piles = LocalPrefs.get("maydan.piles." + entry.post.id, as: [String: [String: Int]].self) ?? [:]
        if let v = LocalPrefs.get("maydan.book", as: String.self).flatMap(BookMode.init) { bookMode = v }
        let seen = Rehearsal.areas.filter { !entry.isEmpty($0) }
        if !seen.isEmpty { open = seen.sorted { $0.order < $1.order }; focus = open.last }
    }

    @ObservationIgnored private var factsMemo: [String: AreaFacts] = [:]
    func facts(_ a: PackArea) -> AreaFacts {
        let k = a.rawValue + L10n.current.rawValue
        if let f = factsMemo[k] { return f }
        let f = AreaFacts(a, entry.pack)
        factsMemo[k] = f
        return f
    }

    /// تعليقاتُ البطائق (الفقاعات): تُجلب مرّةً للمساهمة، وتُقسم على مساحاتها
    @ObservationIgnored private(set) var talk: CommentsStore?
    private(set) var talkCounts: [PackArea: Int] = [:]
    func comments(_ a: PackArea) -> Int? { talkCounts[a] }

    func loadComments(_ community: Community) async {
        home = community
        if talk == nil { talk = CommentsStore(community: community, postID: entry.post.id) }
        guard let talk, !talk.loaded else { return }
        await talk.load()
        var owner: [String: PackArea] = [:]
        for l in entry.pack.summary.leaves { owner[l.id] = .summary }
        for l in entry.pack.bank.leaves { owner[l.id] = .bank }
        var out: [PackArea: Int] = [.summary: 0, .bank: 0]
        for c in talk.all { if let id = c.nid, let a = owner[id] { out[a, default: 0] += 1 } }
        talkCounts = out
    }

    var isOpen: Bool { !open.isEmpty }
    func isOpen(_ a: PackArea) -> Bool { open.contains(a) }

    func toggle(_ a: PackArea) {
        if let i = open.firstIndex(of: a) {
            open.remove(at: i)
            if focus == a { focus = open.last }
            if a == .videos { playing = nil }
            if open.isEmpty { maximized = false; headFolded = false; footFolded = false }
        } else {
            open.append(a)
            open.sort { $0.order < $1.order }
            focus = a
        }
    }

    // MARK: طرقُ العرض، والعددُ والوقت

    func choose(_ a: PackArea, _ option: String) {
        switch a {
        case .summary:
            guard let v = SummaryView(rawValue: option) else { return }
            withAnimation(Motion.morph) { summaryView = v }
            LocalPrefs.set("maydan.view", option)
        case .references:
            guard let v = BookMode(rawValue: option) else { return }
            withAnimation(Motion.morph) { bookMode = v }
            LocalPrefs.set("maydan.book", option)
        case .bank:
            withAnimation(Motion.morph) { bankTab = BankTab(rawValue: option) ?? .bank }
        case .videos: break
        }
    }

    /// حبّاتُ العدد والوقت: للملخّص، وللبنك إن كانت فيه بطائق
    func countsTime(_ a: PackArea) -> Bool {
        switch a {
        case .summary: return !entry.pack.summary.isEmpty
        case .bank: return bankHasCards
        default: return false
        }
    }
    @ObservationIgnored private var bankCards: Bool?
    private var bankHasCards: Bool {
        if let b = bankCards { return b }
        let b = !entry.pack.bank.cards.isEmpty
        bankCards = b
        return b
    }

    /// دوائرُ الشروح تتبع مفتاحَ الملخّص
    func toggleTime(_ a: PackArea) {
        for x in a == .summary ? [PackArea.summary, .videos] : [a] {
            if timed.contains(x) { timed.remove(x) } else { timed.insert(x) }
        }
    }

    /// طولُ لوحٍ ليس فيه إلّا شجرته — ‎nil‎ لما يملأ لوحَه (الكتابُ والملخّص والمشغّل)
    func treeHeight(_ a: PackArea) -> CGFloat? {
        switch a {
        case .summary, .references: return nil
        case .videos:
            if playing != nil { return nil }
            if editing && entry.pack.videos.isEmpty { return 322 }
            return CGFloat(visibleFolders(entry.pack.videos, .videos)) * 40 + 18
        case .bank:
            if editing && entry.pack.bank.isEmpty { return 300 }
            return CGFloat(visibleFolders(entry.pack.bank, .bank)) * 40 + 14
        }
    }

    private func visibleFolders(_ ns: [PackNode], _ a: PackArea) -> Int {
        ns.reduce(0) { t, n in t + 1 + (n.isFolder && !isFolded(a, n.id) ? visibleFolders(n.children, a) : 0) }
    }

    func isFolded(_ a: PackArea, _ id: String) -> Bool { !(unfolded[a]?.contains(id) ?? false) }
    func unfold(_ a: PackArea, _ ids: [String]) { unfolded[a, default: []].formUnion(ids) }
    func toggleFold(_ a: PackArea, _ id: String) {
        var s = unfolded[a] ?? []
        if s.contains(id) { s.remove(id) } else { s.insert(id) }
        unfolded[a] = s
    }

    func stats(_ a: PackArea, study: StudyStore) -> AreaStats {
        let key = "\(study.rev)|\(PackProgress.shared.rev)"
        if statsKey[a] == key, let m = statsMemo[a] { return m }
        let nodes: [PackNode]
        switch a {
        case .videos: nodes = entry.pack.videos
        case .summary: nodes = entry.pack.summary
        case .bank: nodes = entry.pack.bank
        case .references: nodes = []
        }
        let s = PackCounter.build(nodes, area: a, study: study, links: a == .summary ? linkMap : [:])
        statsKey[a] = key; statsMemo[a] = s
        return s
    }

    // MARK: التحديد

    /// أوراقُ المجلد كلُّها محدَّدة؟ (‎nil‎: بعضُها)
    /// ما يُختبر فيه مما تحته: المقفلُ لا يُحدَّد
    private func open(under n: PackNode) -> [String] {
        let ids = n.flatLeaves.map(\.id)
        guard let l = entry.pack.lock else { return ids }
        return ids.filter { !l.isShut($0) }
    }

    func pickState(_ n: PackNode) -> Bool? {
        let ids = open(under: n)
        guard !ids.isEmpty else { return false }
        let k = ids.filter { picked.contains($0) }.count
        return k == 0 ? false : (k == ids.count ? true : nil)
    }

    func togglePick(_ n: PackNode) {
        let ids = open(under: n)
        if pickState(n) == true { picked.subtract(ids) } else { picked.formUnion(ids) }
    }

    func clearPicks(_ a: PackArea) {
        let ids = (a == .videos ? entry.pack.videos : entry.pack.bank).leaves.map(\.id)
        picked.subtract(ids)
    }

    // MARK: المراجع

    var file: ReferenceFile? { entry.pack.references.indices.contains(source) ? entry.pack.references[source] : entry.pack.references.first }
}

@MainActor
final class MaydanStates {
    static let shared = MaydanStates()
    private var all: [String: MaydanState] = [:]
    func known(_ id: String) -> MaydanState? { all[id] }
    /// ما كان مفتوحًا في التحرير يبقى مفتوحًا بعد «تمّ»، وبالعكس
    func hand(_ s: MaydanState, to id: String) { s.maximized = false; all[id] = s }
    func state(_ e: MaydanEntry) -> MaydanState {
        if let s = all[e.id], s.entry == e { return s }
        let s = MaydanState(entry: e)
        // تجدّدت المساهمةُ من الخادم: ما كان مفتوحًا يبقى مفتوحًا
        if let o = all[e.id] {
            for a in o.open where !e.isEmpty(a) { s.toggle(a) }
            s.maximized = o.maximized && s.isOpen; s.headFolded = o.headFolded; s.videosWidth = o.videosWidth; s.videosTouched = o.videosTouched; s.shares = o.shares; s.rowHeights = o.rowHeights
            s.folder = o.folder; s.expanded = o.expanded; s.unfolded = o.unfolded; s.picked = o.picked; s.timed = o.timed
        }
        all[e.id] = s
        return s
    }
}

extension CourseStore {
    /// مساهماتُ «الميدان» بترتيب القائمة، منشورا الكاتب الواحد في صفٍّ واحد
    func maydan(me: String?, sort: Sort) -> [MaydanEntry] {
        let xs = posts(for: .maydan, me: me, sort: sort)
        var out: [MaydanEntry] = []
        var used = Set<String>()
        for p in xs where !used.contains(p.id) {
            let mate = p.uid.flatMap { u in xs.first { $0.id != p.id && $0.uid == u && $0.sec != p.sec } }
            let cards = p.section == .cards ? p : mate
            let videos = p.section == .videos ? p : mate
            used.insert(p.id)
            if let m = mate { used.insert(m.id) }
            out.append(entry(cards: cards, videos: videos, mine: me != nil && p.uid == me))
        }
        return out.filter { !$0.pack.isEmpty || ($0.post.uid != nil && $0.post.uid == me) }
    }

    private func entry(cards: Post?, videos: Post?, mine: Bool) -> MaydanEntry {
        let main = cards ?? videos!
        let key = [cards, videos].compactMap { p in p.map { "\($0.id)·\($0.updated ?? 0)·\($0.ts ?? 0)" } }.joined(separator: "|")
        let pack: PackData
        if let hit = MaydanPacks.shared.packs[key] { pack = hit }
        else {
            // للشروح وحدَها عنوانُها من منشورها
            pack = PackData(cards?.data, videosPost: videos?.data, reading: true)
            MaydanPacks.shared.packs[key] = pack
        }
        // المدفوعُ لغير صاحبه بلا متنه
        var seen = pack
        if !mine, let l = pack.paid {
            let k = key + "|🔒"
            seen = MaydanPacks.shared.packs[k] ?? pack.sealed(l)
            MaydanPacks.shared.packs[k] = seen
        }
        return MaydanEntry(id: main.id, post: main, videosPost: cards == nil ? nil : videos, pack: seen)
    }
}

/// المساهماتُ مفكوكةً مرّةً واحدة: بنكُ ستمئة سؤالٍ لا يُفكّ مع كلّ رسمة
@MainActor
final class MaydanPacks {
    static let shared = MaydanPacks()
    var packs: [String: PackData] = [:]
}
