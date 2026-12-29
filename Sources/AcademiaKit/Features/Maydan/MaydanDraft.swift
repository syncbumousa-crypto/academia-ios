import SwiftUI
import Observation

/// عملياتُ الشجرة الخام كما يحفظها الموقع: بالمعرّف وفي أيّ عمق
enum NodeTree {
    typealias Node = [String: JSONValue]

    /// موضعُ ما يُنزَّل: قبل عقدةٍ أو بعدها، أو آخرَ مجلدٍ أو أوّلَه (‎nil‎: الجذر)
    enum Spot: Equatable {
        case before(String), after(String), end(String?), start(String?)
    }

    static func newID() -> String { "i" + String(UInt64.random(in: 1...UInt64.max), radix: 36) }

    static func find(_ id: String, _ ns: [JSONValue]) -> JSONValue? {
        for n in ns {
            if n["id"]?.string == id { return n }
            if let ch = n["ch"]?.array, let hit = find(id, ch) { return hit }
        }
        return nil
    }

    static func update(_ id: String, _ ns: [JSONValue], _ f: (inout Node) -> Void) -> [JSONValue] {
        ns.map { n in
            guard var o = n.object else { return n }
            if o["id"]?.string == id { f(&o); return .object(o) }
            guard let ch = o["ch"]?.array, !ch.isEmpty else { return n }
            o["ch"] = .array(update(id, ch, f))
            return .object(o)
        }
    }

    static func remove(_ ids: Set<String>, _ ns: [JSONValue], taken: inout [JSONValue]) -> [JSONValue] {
        var out: [JSONValue] = []
        for n in ns {
            guard var o = n.object else { out.append(n); continue }
            if let id = o["id"]?.string, ids.contains(id) { taken.append(n); continue }
            if let ch = o["ch"]?.array, !ch.isEmpty { o["ch"] = .array(remove(ids, ch, taken: &taken)); out.append(.object(o)) }
            else { out.append(n) }
        }
        return out
    }

    static func insert(_ xs: [JSONValue], _ ns: [JSONValue], at s: Spot) -> [JSONValue] {
        switch s {
        case .end(nil): return ns + xs
        case .start(nil): return xs + ns
        case .end(let id?): return update(id, ns) { o in o["ch"] = .array((o["ch"]?.array ?? []) + xs) }
        case .start(let id?): return update(id, ns) { o in o["ch"] = .array(xs + (o["ch"]?.array ?? [])) }
        case .before(let id), .after(let id):
            var out: [JSONValue] = []
            for n in ns {
                if n["id"]?.string == id {
                    if case .before = s { out += xs; out.append(n) } else { out.append(n); out += xs }
                } else if var o = n.object, let ch = o["ch"]?.array, !ch.isEmpty {
                    o["ch"] = .array(insert(xs, ch, at: s))
                    out.append(.object(o))
                } else { out.append(n) }
            }
            return out
        }
    }

    /// المجلداتُ فوق العقدة، من الجذر إليها
    static func trail(_ id: String, _ ns: [JSONValue]) -> [String]? {
        for n in ns {
            if n["id"]?.string == id { return [] }
            if let ch = n["ch"]?.array, let hit = trail(id, ch) { return [n["id"]?.string ?? ""] + hit }
        }
        return nil
    }

    static func each(_ ns: [JSONValue], _ f: (JSONValue) -> Void) {
        for n in ns { f(n); if let ch = n["ch"]?.array { each(ch, f) } }
    }
}

/// مساهمتي في الميدان وهي تُكتب: متنُ البطائق ومتنُ الشروح كما في الموقع حرفًا بحرف (فما لا يعرفه التطبيق يبقى)،
/// وحالُ ألواحها — وتُحفظ مسوّدةً على الجهاز مع كلّ تغيير حتّى تُنشر بـ«تمّ» أو تُلغى
@MainActor @Observable
final class MaydanDraft: Identifiable {
    let community: Community
    let code: String
    /// مفتاحُ المادة في الخادم (المعملُ مفتاحٌ وحدَه)
    let key: String
    let uid: String
    let state: MaydanState

    private(set) var cards: [String: JSONValue]
    private(set) var films: [String: JSONValue]
    private(set) var status: PostVisibility
    /// غُيّر فيها شيءٌ عمّا نُشر
    private(set) var changed = false
    private(set) var canUndo = false
    private(set) var canRedo = false

    enum Ask: Int, Identifiable { case finish, status; var id: Int { rawValue } }
    var asking: Ask?
    var discarding = false
    var sending = false
    var error: String?
    /// تُملأ خاناتُ لغةٍ جديدة الآن
    var translating = false
    /// ملفُّ مصدرٍ يُرفع الآن، وما تعذّر منه
    var uploading: String?
    var sourceError: String?
    /// آخرُ مجلدٍ لُمس في كلّ شجرة: إليه ينزل السؤالُ الجديد
    var lastFolder: [PackArea: String] = [:]
    /// رُفع الستارُ عن نافذة بطاقة: جديدةٌ في مجلدٍ أو قائمةٌ تُعدَّل
    var editor: CardEdit?
    @ObservationIgnored var close: () -> Void = {}

    private(set) var hadCards: Bool
    private(set) var hadFilms: Bool
    private var cacheKey: String
    /// ‎`on`‎: حالُ ما على الخادم حين كُتبت هذه فوقه (لميدان الركن)
    private struct Saved: Codable, Sendable { var cards: JSONValue; var films: JSONValue; var st: String; var on: [String]? }
    private struct Snap { var cards: [String: JSONValue]; var films: [String: JSONValue] }
    @ObservationIgnored private var undos: [Snap] = []
    @ObservationIgnored private var redos: [Snap] = []
    @ObservationIgnored private var lastKey = ""
    @ObservationIgnored private var lastAt = Date.distantPast
    @ObservationIgnored private var saving: Task<Void, Never>?

    init(entry: MaydanEntry?, user: PublicUser, code: String, key courseKey: String, community: Community) {
        let cardsPost = entry.flatMap { $0.post.section == .cards ? $0.post : nil }
        let filmsPost = entry.flatMap { $0.videosPost ?? ($0.post.section == .videos ? $0.post : nil) }
        self.community = community
        self.code = code
        key = courseKey
        uid = user.id
        hadCards = cardsPost != nil
        hadFilms = filmsPost != nil
        var c = cardsPost?.data?.object ?? [:]
        var f = Self.deck(filmsPost?.data?.object ?? [:])
        // شروحٌ وحدَها: عنوانُها وغلافُها وسعرُها في منشورها
        if cardsPost == nil { for k in Self.shared { if let v = f[k] { c[k] = v } } }
        var st = PostVisibility(rawValue: cardsPost?.st ?? filmsPost?.st ?? "") ?? .priv
        let key = Self.shelf(community, courseKey, user.id, cardsPost, filmsPost)
        cacheKey = key
        // كانت المسوّداتُ بلا اسم صاحبها: تُنقل إلى مكانها
        let old = Self.shelf(community, courseKey, nil, cardsPost, filmsPost)
        if DiskCache.kept(Saved.self, key: key) == nil, let s = DiskCache.kept(Saved.self, key: old) { DiskCache.keep(s, key: key); DiskCache.remove(old) }
        var was = false
        if let s = DiskCache.kept(Saved.self, key: key), let sc = s.cards.object, let sf = s.films.object {
            c = sc; f = sf; st = PostVisibility(rawValue: s.st) ?? st; was = true; seen = s.on
        }
        cards = c
        films = f
        status = st
        var post = cardsPost ?? Post(id: "edit", uid: user.id, code: code, sec: .cards, data: .null, st: st.rawValue)
        post.u = PostAuthor(name: user.name, img: user.img)
        let e = MaydanEntry(id: "edit·" + (cardsPost?.id ?? "new"), post: post, videosPost: nil, pack: PackData(.object(c), videosPost: .object(f)))
        state = MaydanState(entry: e)
        changed = was
        state.draft = self
        // ما كان القارئُ يراه من مساهمته يبقى مفتوحًا أمامه
        if let id = entry?.id, let o = MaydanStates.shared.known(id) {
            for a in o.open { state.toggle(a) }
            state.folder = o.folder; state.expanded = o.expanded; state.unfolded = o.unfolded; state.solo = o.solo
            state.shares = o.shares; state.rowHeights = o.rowHeights; state.videosWidth = o.videosWidth; state.videosTouched = o.videosTouched
        }
        state.settle()
    }

    /// مكانُ مسوّدتها على الجهاز: باسم ما بُنيت عليه
    private static func shelf(_ c: Community, _ key: String, _ uid: String?, _ cards: Post?, _ films: Post?) -> String {
        "draft.\(c.rawValue).\(key).maydan.\(uid.map { $0 + "." } ?? "")\(cards?.id ?? "new").\(cards?.ts ?? 0).\(films?.ts ?? 0)"
    }

    /// ما يخصّ المساهمةَ كلَّها لا قسمًا منها
    private static let shared = ["title", "cv", "img", "sale"]

    /// صيغةُ الشروح القديمة (قائمةٌ مسطّحة) إلى شجرة، كما يرحّلها الموقع
    nonisolated static func deck(_ d: [String: JSONValue]) -> [String: JSONValue] {
        guard d["deck"]?.array == nil, let vs = d["vids"]?.array else { return d }
        let none = JSONValue.string("")
        var list: [JSONValue] = []
        for v in vs {
            guard let x = v.object else { continue }
            var n: [String: JSONValue] = ["id": .string(NodeTree.newID()), "t": .string("v")]
            n["vt"] = x["t"] ?? .string("link")
            for k in ["name", "v", "dur", "fname"] { n[k] = x[k] ?? none }
            list.append(.object(n))
        }
        var o = d
        o["deck"] = .array(list)
        o["vids"] = nil
        o["listId"] = nil
        return o
    }

    // MARK: القراءة والكتابة

    func nodes(_ a: PackArea) -> [JSONValue] {
        switch a {
        case .summary: return cards["deck"]?.array ?? []
        case .bank: return cards["qb"]?.array ?? []
        case .videos: return films["deck"]?.array ?? []
        case .references: return []
        }
    }

    func node(_ id: String, _ a: PackArea) -> JSONValue? { NodeTree.find(id, nodes(a)) }

    /// `key`: الكتابةُ المتتابعة في الموضع نفسه خطوةٌ واحدة في التراجع
    func put(_ a: PackArea, _ ns: [JSONValue], key: String = "") {
        var c = cards, f = films
        switch a {
        case .summary: c["deck"] = .array(ns)
        case .bank: c["qb"] = .array(ns)
        case .videos: f["deck"] = .array(ns)
        case .references: break
        }
        commit(c, f, key: key)
    }

    func set(_ k: String, _ v: JSONValue?, key: String = "") {
        var c = cards
        c[k] = v
        commit(c, films, key: key)
    }

    func commit(_ c: [String: JSONValue], _ f: [String: JSONValue], key: String) {
        let now = Date()
        if key.isEmpty || key != lastKey || now.timeIntervalSince(lastAt) > 2.5 {
            undos.append(Snap(cards: cards, films: films))
            if undos.count > 60 { undos.removeFirst() }
        }
        lastKey = key; lastAt = now
        redos = []
        let was = (cards, films)
        cards = c; films = f
        renew(from: was)
    }

    /// تُفكّ الشجرةُ التي تغيّرت وحدَها: بنكُ ستمئة سؤالٍ لا يُفكّ لأنّ حرفًا كُتب في الملخّص
    private func renew(from was: ([String: JSONValue], [String: JSONValue])) {
        changed = true
        canUndo = !undos.isEmpty; canRedo = !redos.isEmpty
        var e = state.entry
        var head = cards
        head["deck"] = nil; head["qb"] = nil
        var p = PackData(.object(head), videosPost: .object(["jr": films["jr"] ?? .null]))
        p.summary = was.0["deck"] == cards["deck"] ? e.pack.summary : PackNode.parse(cards["deck"])
        p.bank = was.0["qb"] == cards["qb"] ? e.pack.bank : PackNode.parse(cards["qb"])
        p.videos = was.1["deck"] == films["deck"] ? e.pack.videos : PackNode.parse(films["deck"])
        e.pack = p
        e.rev += 1
        state.renew(e)
        save()
        if keeps != nil { keepSoon() }
    }

    func undo() {
        guard let s = undos.popLast() else { return }
        redos.append(Snap(cards: cards, films: films))
        step(to: s)
    }

    private func step(to s: Snap) {
        let was = (cards, films)
        cards = s.cards; films = s.films; lastKey = ""
        state.cell = nil
        withAnimation(Motion.morph) { renew(from: was) }
    }

    func redo() {
        guard let s = redos.popLast() else { return }
        undos.append(Snap(cards: cards, films: films))
        step(to: s)
    }

    /// بعد نصف ثانيةٍ من آخر تغيير وخارج خيط الواجهة: بنكٌ من ستمئة سؤالٍ لا يُكتب مع كلّ حرف
    private func save() {
        saving?.cancel()
        let s = Saved(cards: .object(cards), films: .object(films), st: status.rawValue, on: seen), key = cacheKey
        saving = Task.detached(priority: .utility) {
            try? await Task.sleep(for: .milliseconds(500))
            if Task.isCancelled { return }
            DiskCache.keep(s, key: key)
        }
    }

    func forget() { saving?.cancel(); DiskCache.remove(cacheKey); if keeps != nil { LocalPrefs.set(mark, nil as Bool?) } }

    // MARK: الرأس

    var title: Binding<String> {
        Binding(get: { self.cards["title"]?.string ?? "" }, set: { self.set("title", .string(String($0.prefix(120))), key: "title") })
    }

    func setCover(_ cv: [String: JSONValue], image: String? = nil) {
        var c = cards
        c["cv"] = .object(cv)
        if let image { c["img"] = .string(image) }
        commit(c, films, key: "cover")
    }

    func setStatus(_ v: PostVisibility) { status = v; changed = true; save() }

    // MARK: المجلدات

    /// «مجلد ٣» بعد أكبر رقمٍ موجود
    private func nextName(_ a: PackArea) -> String {
        let base = L("مجلد", "Folder")
        var top = 0
        NodeTree.each(nodes(a)) { n in
            guard n["t"]?.string == "f", let s = n["name"]?.string?.trimmingCharacters(in: .whitespaces), s.hasPrefix(base + " "), let k = Int(s.dropFirst(base.count + 1)) else { return }
            top = max(top, k)
        }
        return "\(base) \(top + 1)"
    }

    /// لونٌ لم يُستعمل بعد، وإلّا أيُّ لون
    private func freeColor(_ a: PackArea) -> Int {
        var used = Set<Int>()
        NodeTree.each(nodes(a)) { n in if n["t"]?.string == "f", let c = n["ci"]?.int { used.insert(c) } }
        let all = Array(SourcesData.folderColors.indices)
        return all.filter { !used.contains($0) }.randomElement() ?? all.randomElement() ?? 0
    }

    @discardableResult
    func addFolder(_ a: PackArea, in parent: String? = nil) -> String {
        let id = NodeTree.newID()
        let o: [String: JSONValue] = ["id": .string(id), "t": .string("f"), "name": .string(nextName(a)), "ci": .number(Double(freeColor(a))), "open": .bool(true), "ch": .array([])]
        put(a, NodeTree.insert([.object(o)], nodes(a), at: .end(parent)))
        if a == .summary {
            if let parent { state.expanded.formUnion((NodeTree.trail(parent, nodes(a)) ?? []) + [parent]) }
            state.folder = id; state.solo = false; state.row = nil
        } else {
            state.unfold(a, [id] + (parent.map { [$0] } ?? []))
            lastFolder[a] = id
        }
        state.focus = a
        state.naming = id
        return id
    }

    func rename(_ id: String, _ a: PackArea, to name: String) {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !n.isEmpty, node(id, a)?["name"]?.string != n else { return }
        put(a, NodeTree.update(id, nodes(a)) { $0["name"] = .string(String(n.prefix(160))) }, key: "name·" + id)
    }

    func paint(_ id: String, _ a: PackArea, color: Int?, emoji: String?) {
        put(a, NodeTree.update(id, nodes(a)) { o in
            if let color { o["ci"] = .number(Double(color)); o["em"] = nil }
            if let emoji { o["em"] = .string(emoji) }
        })
    }

    /// زمنُ مفاهيم المجلد: كما حُدِّد لكلٍّ، أو يُكمَل الفارغ، أو زمنٌ واحد
    func pace(_ id: String, mode: String, seconds: Double) {
        put(.summary, NodeTree.update(id, nodes(.summary)) { $0["tmm"] = .string(mode); $0["tmv"] = .number(seconds) }, key: "pace·" + id)
    }

    func remove(_ ids: Set<String>, _ a: PackArea) {
        guard !ids.isEmpty else { return }
        var gone: [JSONValue] = []
        let left = NodeTree.remove(ids, nodes(a), taken: &gone)
        guard !gone.isEmpty else { return }
        put(a, left)
        state.picked.subtract(ids)
        if let l = lastFolder[a], NodeTree.find(l, left) == nil { lastFolder[a] = nil }
        if let r = state.row, NodeTree.find(r, nodes(.summary)) == nil, !r.hasPrefix("h:") { state.row = nil }
    }

    func move(_ ids: [String], _ a: PackArea, to s: NodeTree.Spot) {
        let set = Set(ids)
        // لا يدخل مجلدٌ في نفسه ولا في ما تحته
        switch s {
        case .before(let t), .after(let t):
            if set.contains(t) || !set.isDisjoint(with: NodeTree.trail(t, nodes(a)) ?? []) { return }
        case .end(let t?), .start(let t?):
            if set.contains(t) || !set.isDisjoint(with: NodeTree.trail(t, nodes(a)) ?? []) { return }
        default: break
        }
        var taken: [JSONValue] = []
        let left = NodeTree.remove(set, nodes(a), taken: &taken)
        guard !taken.isEmpty else { return }
        put(a, NodeTree.insert(taken, left, at: s))
    }

    // MARK: البطائق والأسئلة

    /// نافذةُ البطاقة لقائمةٍ من قبل
    func edit(_ id: String, _ a: PackArea) {
        guard let n = node(id, a) else { return }
        editor = CardEdit(id: id, area: a, kind: CardEdit.Kind(n), folder: NodeTree.trail(id, nodes(a))?.last, exists: true)
    }
    /// ولجديدةٍ يُختار نوعُها أوّلًا، في آخر مجلدٍ لُمس
    func compose(_ a: PackArea) {
        let into = a == .summary ? (state.folder == MaydanState.rootFolder ? nil : state.folder) : lastFolder[a].flatMap { node($0, a) == nil ? nil : $0 }
        editor = CardEdit(id: NodeTree.newID(), area: a, kind: nil, folder: into, exists: false)
    }

    /// تُحفظ في مكانها إن كانت، وإلّا تنزل آخرَ مجلدها
    func store(_ n: [String: JSONValue], _ a: PackArea, in folder: String?) {
        var n = n
        guard let id = n["id"]?.string else { return }
        let ns = nodes(a)
        if let old = NodeTree.find(id, ns) {
            // نسخةٌ آليّةٌ عُدّلت في نافذتها صارت نسختَه
            if a == .summary { for f in ["f", "b"] where old[f] != n[f] { LingoSwap.touched(&n, f, n["ln"]?.string ?? written) } }
            let was = NodeTree.trail(id, ns)?.last
            var out = NodeTree.update(id, ns) { $0 = n }
            if was != folder {
                var t: [JSONValue] = []
                out = NodeTree.insert([.object(n)], NodeTree.remove([id], out, taken: &t), at: .end(folder))
            }
            put(a, out)
        } else {
            put(a, NodeTree.insert([.object(n)], ns, at: .end(folder)))
        }
        if let folder { state.unfold(a, (NodeTree.trail(folder, ns) ?? []) + [folder]); lastFolder[a] = folder }
    }

    // MARK: الشروح

    @discardableResult
    func addVideo(_ link: String) -> String? {
        var s = link.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return nil }
        if s.range(of: "^https?:", options: [.regularExpression, .caseInsensitive]) == nil { s = "https://" + s }
        guard let u = URL(string: s), (u.host() ?? "").contains(".") else { return nil }
        let id = NodeTree.newID()
        let o: [String: JSONValue] = ["id": .string(id), "t": .string("v"), "vt": .string("link"), "name": .string(""), "v": .string(s), "dur": .string(""), "fname": .string("")]
        let into = lastFolder[.videos].flatMap { NodeTree.find($0, nodes(.videos)) == nil ? nil : $0 }
        put(.videos, NodeTree.insert([.object(o)], nodes(.videos), at: .end(into)))
        Task { await name(video: id, from: s) }
        return id
    }

    /// قائمةٌ كاملةٌ مرّةً واحدة: كلُّ سطرٍ «رابط | عنوان | مدّة»، وسطرٌ يبدأ بـ‎#‎ مجلد
    func addVideos(_ text: String) -> Int {
        let lines = text.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        guard lines.count > 1 else { return addVideo(text) == nil ? 0 : 1 }
        var ns = nodes(.videos)
        var into: String?
        var bare: [(String, String)] = []
        var count = 0
        for l in lines {
            if l.hasPrefix("#") {
                let id = NodeTree.newID()
                ns.append(.object(["id": .string(id), "t": .string("f"), "name": .string(String(l.drop { $0 == "#" || $0 == " " })), "ci": .number(Double(count % SourcesData.folderColors.count)), "open": .bool(true), "ch": .array([])]))
                into = id
                continue
            }
            let ps = l.split(omittingEmptySubsequences: false) { $0 == "|" || $0 == "\t" }.map { $0.trimmingCharacters(in: .whitespaces) }
            guard var v = ps.first, !v.isEmpty else { continue }
            if v.range(of: "^https?:", options: [.regularExpression, .caseInsensitive]) == nil { v = "https://" + v }
            let id = NodeTree.newID(), title = ps.count > 1 ? ps[1] : ""
            let o: [String: JSONValue] = ["id": .string(id), "t": .string("v"), "vt": .string("link"), "name": .string(title), "v": .string(v), "dur": .string(ps.count > 2 ? ps[2] : ""), "fname": .string("")]
            ns = NodeTree.insert([.object(o)], ns, at: .end(into))
            if title.isEmpty { bare.append((id, v)) }
            count += 1
        }
        guard count > 0 else { return 0 }
        put(.videos, ns)
        if let into { state.unfold(.videos, [into]) }
        Task { for b in bare { await name(video: b.0, from: b.1) } }
        return count
    }

    func setVideo(_ id: String, name: String, url: String, length: String) {
        put(.videos, NodeTree.update(id, nodes(.videos)) { o in
            o["name"] = .string(name); o["v"] = .string(url); o["dur"] = .string(length)
        }, key: "video·" + id)
    }

    /// عنوانُ المقطع من يوتيوب إن لم يُكتب له اسم
    private func name(video id: String, from link: String) async {
        struct R: Decodable { let title: String? }
        guard let q = link.addingPercentEncoding(withAllowedCharacters: .alphanumerics), let u = URL(string: "https://noembed.com/embed?url=" + q),
              let (d, _) = try? await URLSession.shared.data(from: u), let r = try? JSONDecoder().decode(R.self, from: d), let t = r.title, !t.isEmpty else { return }
        guard let n = node(id, .videos), (n["name"]?.string ?? "").isEmpty else { return }
        put(.videos, NodeTree.update(id, nodes(.videos)) { $0["name"] = .string(t) }, key: "auto·" + id)
    }

    /// «قائمة» أو «رحلة»
    func setJourney(_ a: PackArea, _ on: Bool) {
        if a == .videos { var f = films; f["jr"] = .bool(on); commit(cards, f, key: "") } else { set("jr", .bool(on)) }
    }

    // MARK: النشر

    /// فيها ما يُنشر؟
    var canFinish: Bool { !nodes(.summary).isEmpty || !nodes(.bank).isEmpty || !nodes(.videos).isEmpty || !(cards["src"]?["files"]?.array ?? []).isEmpty }

    /// صفوفٌ أُضيفت ولم يُكتب فيها شيءٌ لا تُرسل
    private var payload: JSONValue {
        func clean(_ ns: [JSONValue]) -> [JSONValue] {
            ns.compactMap { n in
                guard var o = n.object else { return n }
                if let ch = o["ch"]?.array { o["ch"] = .array(clean(ch)); return .object(o) }
                let t = o["t"]?.string ?? "c"
                if t == "c", (o["f"]?.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, (o["b"]?.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return nil }
                return .object(o)
            }
        }
        var c = cards
        c["title"] = c["title"] ?? .string("")
        c["deck"] = .array(clean(nodes(.summary)))
        if !nodes(.bank).isEmpty || c["qb"] != nil { c["qb"] = .array(clean(nodes(.bank))) }
        return .object(c)
    }

    /// العامّةُ تُحفظ فورًا، وغيرُها يُسأل صاحبها من يراها
    func finish(_ s: CourseStore) {
        guard canFinish, !sending else { return }
        // خانةٌ أو اسمٌ ما زال يُكتب: يُحفظ ما فيه قبل الإرسال
        let late = state.cell != nil || state.naming != nil
        state.cell = nil; state.naming = nil
        Task {
            if late { try? await Task.sleep(for: .milliseconds(160)) }
            if status == .pub { send(s) } else { asking = .finish }
        }
    }

    func send(_ s: CourseStore) {
        guard !sending else { return }
        let body = payload
        let size = (try? JSONEncoder().encode(body).count) ?? 0
        if size > 400_000 { error = L("المساهمة أكبر من الحدّ (\(size / 1024) من ٤٠٠ ك.ب)", "The contribution is over the limit (\(size / 1024) of 400 KB)"); return }
        sending = true
        error = nil
        Task {
            defer { sending = false }
            do {
                let filled = !nodes(.summary).isEmpty || !nodes(.bank).isEmpty || !(cards["src"]?["files"]?.array ?? []).isEmpty
                if filled || hadCards { try await s.publish(sec: .cards, data: body, visibility: status, me: uid) }
                if !nodes(.videos).isEmpty || hadFilms {
                    var f = films
                    if !filled && !hadCards { for k in Self.shared { f[k] = cards[k] } }
                    if (f["title"]?.string ?? "").isEmpty { f["title"] = cards["title"] ?? .string("") }
                    try await s.publish(sec: .videos, data: .object(f), visibility: status, me: uid)
                }
                forget()
                close()
            } catch {
                self.error = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            }
        }
    }

    func cancel() { if changed && canFinish { discarding = true } else { drop() } }
    func drop() { forget(); close() }

    // MARK: ميدانُ الركن: لصاحبه وحدَه، ويُحفظ من نفسه بلا «تمّ»

    enum Keep: Equatable { case still, waiting, sending, kept, failed(String), clash }
    private(set) var keep = Keep.still
    @ObservationIgnored private(set) var keeps: CourseStore?
    /// معرّفا ما لم يبلغ الخادمَ بعد (نسخةُ الركن من مساهمته: مشتقّان من أصليهما، فجهازان يكتبان النسخةَ نفسَها)
    @ObservationIgnored private var born: (cards: String?, films: String?) = (nil, nil)
    @ObservationIgnored private var keeper: Task<Void, Never>?
    @ObservationIgnored private var touches = 0
    /// حالُ ما على الخادم حين بُني هذا عليه (‎nil‎: كُتب ولم تُقرأ حالُه بعده)
    @ObservationIgnored private var seen: [String]?
    /// آخرُ ما بُعث من كلّ شطر: ما لم يتغيّر منهما لا يُبعث ثانية
    @ObservationIgnored private var sent: (cards: JSONValue?, films: JSONValue?) = (nil, nil)

    func keepIn(_ s: CourseStore, cards: String?, films: String?) {
        keeps = s
        born = (cards, films)
        let now = server(s)
        // مسوّدةٌ لم تُرفع، وكتب بعدها جهازٌ آخر: يُسأل ولا يُكتب فوقه
        if changed, let was = seen, was != now { keep = .clash; return }
        seen = now
        if changed { keepSoon() } else { sent = (hadCards && cards == nil ? payload : nil, hadFilms && films == nil ? .object(self.films) : nil) }
    }

    /// كتب جهازٌ آخر، وليس هنا شيءٌ لم يُرفع: يُؤخذ جديدُه بلا سؤال
    var behind: Bool { guard let s = keeps, !changed, keep != .sending, let seen else { return false }; return server(s) != seen }

    /// (‎updated‎ وحدَه يتبدّل مع كلّ كتابة؛ و‎ts‎ وقتُ مولدها)
    private func server(_ s: CourseStore) -> [String] { [s.mine(.cards, me: uid), s.mine(.videos, me: uid)].map { p in p.map { "\($0.id)·\($0.updated ?? $0.ts ?? 0)" } ?? "" } }

    /// ما كُتب ولم يصل: يُرفع أوّلَ ما تُفتح مادّتُه ثانية ولو لم يفتح ميدانَها
    private var mark: String { "nookunsent.\(community.rawValue).\(uid).\(key)" }
    static func unsent(_ s: CourseStore, _ uid: String) -> Bool { LocalPrefs.get("nookunsent.\(s.community.rawValue).\(uid).\(s.key)", as: Bool.self) == true }

    private func keepSoon() {
        if touches == 0 { LocalPrefs.set(mark, true) }
        touches += 1
        if keep != .clash { keep = .waiting }
        keeper?.cancel()
        keeper = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled { await self?.keepNow() }
        }
    }

    /// لم يختر بعدُ أيُّ النسختين تبقى: يُقال على الحافّة، وضغطُه يسأل ثانية
    func setAside() { if keep == .clash { keep = .failed(L("تغيّر من جهاز ثاني. اضغط للاختيار", "Changed elsewhere. Tap to choose")) } }

    /// ‎`over`‎: نسختُه هذه فوق ما كتبه جهازٌ آخر بعدها — بقوله هو
    func keepNow(over: Bool = false) async {
        guard let s = keeps, changed, keep != .sending, keep != .clash || over, !APIClient.readOnly else { return }
        let at = touches
        keep = .sending
        // قبل الكتابة يُقرأ ما على الخادم إن مضى على آخر قراءةٍ زمن: كتب جهازٌ آخر؟
        if s.fetched.map({ Date.now.timeIntervalSince($0) > 40 }) ?? true { await s.reload() }
        guard let got = s.fetched, Date.now.timeIntervalSince(got) < 60 else { keep = .failed(L("بلا اتصال: محفوظ على جهازك، ويُرفع أوّل ما يرجع", "Offline: kept on this device and sent once you're back")); return }
        if !over, let seen, server(s) != seen { keep = .clash; return }
        let body = payload, reel = JSONValue.object(films), size = (try? JSONEncoder().encode(body).count) ?? 0
        if size > 400_000 { keep = .failed(L("أكبر من الحدّ (\(size / 1024) من ٤٠٠ ك.ب)", "Over the limit (\(size / 1024) of 400 KB)")); return }
        do {
            let filled = !nodes(.summary).isEmpty || !nodes(.bank).isEmpty || !(cards["src"]?["files"]?.array ?? []).isEmpty
            if filled || hadCards, body != sent.cards { seen = nil; try await s.publish(sec: .cards, data: body, visibility: .priv, me: uid, as: born.cards, fresh: false); hadCards = true; sent.cards = body }
            if !nodes(.videos).isEmpty || hadFilms, reel != sent.films { seen = nil; try await s.publish(sec: .videos, data: reel, visibility: .priv, me: uid, as: born.films, fresh: false); hadFilms = true; sent.films = reel }
            if seen == nil {
                let asked = Date.now
                await s.reload()
                if let got = s.fetched, got >= asked { seen = server(s) }
            }
            forget()
            cacheKey = Self.shelf(community, key, uid, s.mine(.cards, me: uid), s.mine(.videos, me: uid))
            if touches == at { changed = false; touches = 0; LocalPrefs.set(mark, nil as Bool?); keep = .kept } else { save(); keepSoon() }
        } catch {
            keep = .failed((error as? LocalizedError)?.errorDescription ?? error.localizedDescription)
        }
    }
}

/// بطاقةٌ في نافذة التحرير: جديدةٌ (بلا نوعٍ حتّى يُختار) أو قائمة
struct CardEdit: Identifiable, Hashable {
    enum Kind: String, CaseIterable, Hashable { case choice, sides, cloze, hide
        /// حقلا الموقع: ‎`t`‎ و‎`ctype`‎
        var type: (String, String) {
            switch self {
            case .choice: return ("q", "basic")
            case .sides: return ("c", "basic")
            case .cloze: return ("c", "cloze")
            case .hide: return ("c", "io")
            }
        }
        var glyph: String {
            switch self {
            case .choice: return "k-q"
            case .sides: return "k-c"
            case .cloze: return "k-cloze"
            case .hide: return "k-io"
            }
        }
        var title: String {
            switch self {
            case .choice: return L("المتعدّد", "Choice")
            case .sides: return L("الوجهين", "Two-sided")
            case .cloze: return L("الفراغ", "Cloze")
            case .hide: return L("الإخفاء", "Occlusion")
            }
        }
        init(_ n: JSONValue) {
            switch (n["t"]?.string ?? "c", n["ctype"]?.string ?? "basic") {
            case (_, "cloze"): self = .cloze
            case (_, "io"): self = .hide
            case ("q", _): self = HTMLText.listItems(n["b"]?.string).isEmpty && !(n["b"]?.string ?? "").isEmpty ? .sides : .choice
            default: self = .sides
            }
        }
    }
    let id: String
    let area: PackArea
    var kind: Kind?
    var folder: String?
    /// قائمةٌ من قبل
    var exists: Bool
}
