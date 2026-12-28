import SwiftUI
import PhotosUI

/// قناعٌ على صورة «الإخفاء»: كسورٌ من عرضها وقامتها
struct IOMask: Identifiable, Hashable {
    var id = UUID()
    var l: Double, t: Double, w: Double, h: Double
    var oval = false
    /// ثابتٌ لا يُسأل عنه
    var fixed = false
    var n = 1
    var fill: String?

    /// النقطةُ داخل صندوقه
    func holds(_ x: Double, _ y: Double) -> Bool {
        let across: Bool = x >= l && x <= l + w
        let down: Bool = y >= t && y <= t + h
        return across && down
    }

    private static func num(_ v: Double) -> String {
        guard v.isFinite, v > 0 else { return ".0000" }
        var s = String(format: "%.4f", v)
        while s.hasPrefix("0") { s.removeFirst() }
        while s.hasSuffix("0") { s.removeLast() }
        return s
    }

    /// سطرُه كما يكتبه الموقع (صيغةُ أنكي)
    var line: String {
        var p: [String] = ["left=\(Self.num(l))", "top=\(Self.num(t))"]
        if oval { p.append("rx=\(Self.num(w / 2))"); p.append("ry=\(Self.num(h / 2))") }
        else { p.append("width=\(Self.num(w))"); p.append("height=\(Self.num(h))") }
        if let f = fill, f.lowercased() != "#ffeba2" { p.append("fill=\(f)") }
        let body: String = "image-occlusion:\(oval ? "ellipse" : "rect"):\(p.joined(separator: ":"))"
        return fixed ? "\(body)<br>" : "{{c\(n)::\(body)}}<br>"
    }

    init(l: Double, t: Double, w: Double, h: Double, oval: Bool = false, n: Int = 1) { self.l = l; self.t = t; self.w = w; self.h = h; self.oval = oval; self.n = n }
    init(_ b: RichDoc.Box) {
        self.init(l: b.left, t: b.top, w: b.width, h: b.height, oval: b.oval, n: max(1, b.index))
        fixed = b.fixed
        fill = b.fill.map { String(format: "#%06x", $0) }
    }
}

/// بطاقةٌ منسوخةٌ في الجيب: تُلصق في أيّ نافذة
@MainActor
enum CardPocket { static var node: [String: JSONValue]? }

/// ما في نافذة البطاقة وهي تُكتب
@MainActor @Observable
final class CardSheet {
    struct Choice: Identifiable, Hashable { let id: String; var html: String }
    let area: PackArea
    let draft: MaydanDraft
    private(set) var id: String
    var kind: CardEdit.Kind?
    var folder: String?
    private(set) var exists: Bool
    private var base: [String: JSONValue]
    var front = ""
    var back = ""
    var choices: [Choice] = []
    var right: String?
    /// ‎`<img>`‎ كما كُتب
    var picture = ""
    var masks: [IOMask] = []
    private(set) var saved: [String: JSONValue]?
    /// يتبدّل مع كلّ بطاقةٍ جديدة في النافذة نفسِها
    private(set) var turn = 0
    /// نسخةٌ مضت تُطالَع الآن، وما كُتب قبلها ولم يُحفظ محجوزٌ حتّى يُعاد إليه
    private(set) var viewing: Int?
    private var held: [String: JSONValue]?
    private var settled: [String: JSONValue]?

    init(_ e: CardEdit, draft: MaydanDraft) {
        area = e.area; self.draft = draft; id = e.id; kind = e.kind; folder = e.folder; exists = e.exists
        base = draft.node(e.id, e.area)?.object ?? [:]
        load(base)
        if e.exists { saved = node }
    }

    private func load(_ o: [String: JSONValue]) {
        front = o["f"]?.string ?? ""
        back = o["b"]?.string ?? ""
        choices = []; right = nil; picture = ""; masks = []
        switch kind {
        case .choice?:
            choices = HTMLText.listItems(o["b"]?.string).map { Choice(id: UUID().uuidString, html: $0) }
            if let k = o["ok"]?.int, choices.indices.contains(k) { right = choices[k].id }
        case .hide?:
            if let a = front.range(of: "<img"), let b = front[a.lowerBound...].firstIndex(of: ">") { picture = String(front[a.lowerBound...b]) }
            for b in RichDoc.of(front).blocks { if case .image(_, let xs) = b { masks += xs.map(IOMask.init) } }
        default: break
        }
        fillBlank()
    }

    private func fillBlank() { if kind == .choice, choices.isEmpty { choices = [Choice(id: UUID().uuidString, html: "")] } }

    /// يُختار النوعُ أو يُبدَّل: وما كُتب ينتقل معه
    func pick(_ k: CardEdit.Kind) {
        if kind == .choice, k == .sides, back.isEmpty, let r = right, let c = choices.first(where: { $0.id == r }) { back = c.html }
        if k == .choice, let was = kind, was == .sides, choices.allSatisfy({ $0.html.isEmpty }), !back.isEmpty { let c = Choice(id: UUID().uuidString, html: back); choices = [c]; right = c.id }
        kind = k
        fillBlank()
    }

    var node: [String: JSONValue] {
        var o = base
        guard let kind else { return o }
        o["id"] = .string(id)
        o["t"] = .string(kind.type.0)
        o["ctype"] = .string(kind.type.1)
        o["f"] = .string(front)
        switch kind {
        case .choice:
            let xs = choices.filter { !Self.blank($0.html) }
            o["b"] = .string("<ul>" + xs.map { "<li>\($0.html)</li>" }.joined() + "</ul>")
            o["ok"] = .number(Double(xs.firstIndex { $0.id == right } ?? -1))
        case .sides:
            o["b"] = .string(back)
            if o["ok"]?.int != nil { o["ok"] = nil }
        case .cloze:
            o["b"] = .string("")
            if o["ok"]?.int != nil { o["ok"] = nil }
        case .hide:
            o["f"] = .string(picture + masks.filter { $0.w > 0 && $0.h > 0 }.map(\.line).joined())
            o["b"] = .string("")
            if o["ok"]?.int != nil { o["ok"] = nil }
        }
        if !exists {
            if o["lang"] == nil {
                let words = HTMLText.plain(front) ?? HTMLText.plain(back) ?? ""
                o["lang"] = .string((RichDoc.isRTL(words) ?? (L10n.current == .ar)) ? "ar" : "en")
            }
            o["v"] = .number(1)
        }
        return o
    }

    static func blank(_ h: String) -> Bool { !h.contains("<img") && (HTMLText.plain(h) ?? "").isEmpty }

    /// لم يُكتب فيها شيء
    var isBlank: Bool {
        switch kind {
        case nil: return true
        case .hide?: return picture.isEmpty
        case .choice?: return Self.blank(front) && choices.allSatisfy { Self.blank($0.html) }
        case .sides?: return Self.blank(front) && Self.blank(back)
        case .cloze?: return Self.blank(front)
        }
    }
    private var edited: Bool { saved.map { $0 != node } ?? true }
    private var moved: Bool { exists && place != folder }
    /// كُتبت في الموقع ولم تُنزل هناك
    private var pending: Bool { CardVersions.isDraft(base) }
    var isSaved: Bool { exists && !edited && !moved && !pending && viewing == nil }
    var dirty: Bool { !isBlank && (edited || moved || held != nil) }
    private var place: String? { NodeTree.trail(id, draft.nodes(area))?.last }

    // MARK: نسختُها

    /// حالُها لونًا: لم تنزل · فيها ما لم يُنزل · استقرّت · نسخةٌ مضت تُطالَع
    enum Mood { case fresh, draft, settled, past }
    var mood: Mood {
        if !exists { return .fresh }
        if viewing != nil, !edited { return .past }
        return edited || pending ? .draft : .settled
    }
    var seal: PackNode.Seal {
        var s = PackNode.Seal(.object(base))
        switch mood {
        case .fresh: s = PackNode.Seal()
        case .past: s.version = viewing ?? 1; s.warns = 0; s.offers = 0
        // أوّلُ حرفٍ يقطع رقمًا جديدًا — والجديدةُ تبدأ بلا تنبيهٍ ولا اقتراح
        case .draft: s.version = pending && viewing == nil ? CardVersions.current(base) : max(CardVersions.current(base), CardVersions.top(base)) + 1; s.warns = 0; s.offers = 0
        case .settled: break
        }
        return s
    }
    var versions: [CardVersions.Row] { exists ? CardVersions.rows(base) : [] }
    var version: Int { CardVersions.current(base) }

    /// يُطالَع نصُّ نسخةٍ مضت: لا يتبدّل شيءٌ حتّى تُستعاد أو يُكتب فيها
    func look(_ r: CardVersions.Row) {
        if r.version == version {
            guard viewing != nil else { return }
            viewing = nil
            load(held ?? base)
            saved = settled
            held = nil; settled = nil
        } else {
            if viewing == nil { held = edited ? node : nil; settled = saved }
            viewing = r.version
            var o = base
            o["f"] = .string(r.front); o["b"] = .string(r.back)
            load(o)
            saved = node
        }
        turn += 1
    }

    func save() {
        guard !isBlank else { return }
        let now = Double(Stamp.ms())
        var n = node
        if !exists { n["ct"] = .number(now) } else {
            let past = mood == .past ? viewing : nil
            // ما كُتب قبل المطالعة لا يضيع: نسخةٌ في سجلّها
            if let h = held { base = CardVersions.land(base, h, at: now); held = nil; if past == nil { for k in ["hist", "v", "pv", "pend", "dt", "pt"] { n[k] = base[k] } } }
            if let past { n = CardVersions.back(base, to: past) ?? base } else if edited || pending { n = CardVersions.land(base, n, at: now) }
        }
        draft.store(n, area, in: folder)
        base = draft.node(id, area)?.object ?? n
        exists = true
        viewing = nil; settled = nil
        saved = node
    }

    /// حفظُ ما كُتب عند الخروج: من يُطالع نسخةً مضت يعود إلى ما في يده أوّلًا
    func keep() {
        if mood == .past, let now = versions.first(where: { $0.version == version }) { look(now) }
        save()
    }

    /// كم سؤالًا يُولد منها: أرقامُ فراغاتها أو أقنعتها
    var faces: Int {
        switch kind {
        case .cloze?: return max(1, RichDoc.of(front).clozes.count)
        case .hide?: return max(1, Set(masks.filter { !$0.fixed }.map(\.n)).count)
        default: return 1
        }
    }

    /// المتنُ وحدَه: بلا هويّته وسجلّه وروابطه وكلام الناس فيه
    private static func body(_ n: [String: JSONValue]) -> [String: JSONValue] { n.filter { CardVersions.body.contains($0.key) } }

    /// التاليةُ من نوعها وفي مجلدها
    func next() {
        id = NodeTree.newID(); base = [:]; exists = false; saved = nil; viewing = nil; held = nil; settled = nil; turn += 1
        front = ""; back = ""; choices = []; right = nil; picture = ""; masks = []
        fillBlank()
    }

    func duplicate() {
        if !isSaved { save() }
        base = Self.body(node)
        id = NodeTree.newID()
        exists = false; saved = nil; viewing = nil; held = nil; settled = nil
    }

    func copy() { CardPocket.node = Self.body(node) }
    /// يحلّ المتنُ الملصوقُ محلَّ ما فيها، وتبقى هي هي بسجلّها وروابطها
    func paste() {
        guard let n = CardPocket.node else { return }
        kind = CardEdit.Kind(.object(n))
        if !exists { base = n } else { base["ok"] = n["ok"] }
        turn += 1
        load(n)
    }

    func remove() {
        if exists { draft.remove([id], area) }
    }
}

struct CardEditorView: View {
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    @Environment(\.horizontalSizeClass) private var hSize
    let community: Community
    let course: Course
    @State private var sheet: CardSheet
    @State private var typing = CardTyping()
    @State private var leaving = false
    @State private var sure = false
    @State private var folders = false
    @State private var landed = false
    /// نسخُها مبسوطةٌ تحت الختم
    @State private var fan = false
    @State private var zoom = CardRuler.kept

    init(edit: CardEdit, draft: MaydanDraft, community: Community, course: Course) {
        self.community = community
        self.course = course
        _sheet = State(initialValue: CardSheet(edit, draft: draft))
    }

    private var ground: Color { theme.isDark ? Color(hex: 0x10222a) : Color(hex: 0xf4f7f8) }
    private var bar: Color { theme.isDark ? Color(hex: 0x1d333b) : .white }
    private var ink: CardInk2 { CardInk2(dark: theme.isDark) }
    private var compact: Bool { hSize == .compact }
    /// ذهبيٌّ لما لم ينزل، وبرتقاليٌّ لما فيه تعديل، وأخضرُ لما استقرّ، ورصاصيٌّ لما مضى
    private var tone: Color {
        switch sheet.mood {
        case .fresh: return theme.pack.gold
        case .draft: return Color(hex: 0xd1791f)
        case .settled: return CardInk2.seal
        case .past: return Color(hex: 0x7c8ba0)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            if sheet.kind == nil { kinds } else { boxes }
            if typing.box != nil { CardTools(typing: typing, cloze: sheet.kind == .cloze) }
            else if !sheet.isBlank || sheet.saved != nil { footer }
        }
        .background(ground.ignoresSafeArea())
        .interactiveDismissDisabled(sheet.dirty)
        .confirmationDialog(L("لم تُحفظ البطاقة", "The card isn't saved"), isPresented: $leaving, titleVisibility: .visible) {
            Button(L("حفظ", "Save")) { sheet.keep(); dismiss() }
            Button(L("تجاهل التغيير", "Discard"), role: .destructive) { dismiss() }
            Button(L("متابعة الكتابة", "Keep editing"), role: .cancel) {}
        }
        .sensoryFeedback(.success, trigger: landed) { _, n in n }
    }

    // MARK: الرأس

    private var header: some View {
        ZStack {
            if sheet.kind != nil { stamp.padding(.horizontal, 48) } else {
                Text(sheet.area == .bank ? L("سؤال جديد", "New question") : L("مفهوم جديد", "New concept")).font(.display(size: 15, weight: .bold)).foregroundStyle(theme.ink)
            }
            HStack(spacing: 10) {
                Button { typing.leave(); if sheet.dirty { leaving = true } else { dismiss() } } label: {
                    Image(systemName: "xmark").font(.system(size: 14, weight: .bold)).frame(width: 40, height: 40).contentShape(Rectangle())
                }
                .accessibilityLabel(L("إغلاق", "Close"))
                Spacer(minLength: 0)
                if let k = sheet.kind { type(k) }
            }
        }
        .buttonStyle(.plain).foregroundStyle(theme.ink)
        .padding(.horizontal, 10).frame(height: 54)
        .background(bar)
    }

    /// الختمُ: رقمُ ما في يدك ولونُ حاله — وتحته نسخُها
    private var stamp: some View {
        let rows = sheet.versions
        return Button { typing.leave(); fan = true } label: {
            SealedBy(seal: sheet.seal, owner: L("أنت", "You"), tone: tone, bare: rows.isEmpty, opens: !rows.isEmpty)
                .frame(height: 44).contentShape(Rectangle())
        }
        .buttonStyle(PressScale())
        .disabled(rows.isEmpty)
        .animation(Motion.micro, value: sheet.mood)
        .accessibilityHint(L("نسخ هذه البطاقة", "Versions of this card"))
        .popover(isPresented: $fan) {
            VersionFan(rows: rows, seen: sheet.viewing ?? sheet.version, current: sheet.version) { r in
                fan = false
                withAnimation(Motion.morph) { sheet.look(r) }
            }
            .presentationCompactAdaptation(.popover)
        }
    }

    private func type(_ k: CardEdit.Kind) -> some View {
        Menu {
            ForEach(CardEdit.Kind.allCases, id: \.self) { x in
                Button { typing.leave(); withAnimation(Motion.morph) { sheet.pick(x) } } label: { if x == k { Label(x.title, systemImage: "checkmark") } else { Text(x.title) } }
            }
        } label: {
            HStack(spacing: 5) {
                GlyphIcon(k.glyph, size: 22).foregroundStyle(theme.pack.gold)
                Image(systemName: "chevron.down").font(.system(size: 8.5, weight: .bold)).foregroundStyle(theme.inkSoft)
            }
            .frame(width: 48, height: 40).contentShape(Rectangle())
        }
        .accessibilityLabel(L("نوع البطاقة: \(k.title)", "Card type: \(k.title)"))
    }

    // MARK: الأنواع

    private var kinds: some View {
        let wide = hSize == .regular
        return VStack {
            Spacer(minLength: 0)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 14), count: wide ? 4 : 2), spacing: 14) {
                ForEach(CardEdit.Kind.allCases, id: \.self) { k in
                    Button {
                        withAnimation(Motion.morph) { sheet.pick(k) }
                        typing.wanted = "front"
                    } label: {
                        VStack(spacing: 18) {
                            GlyphIcon(k.glyph, size: 46).foregroundStyle(theme.isDark ? Color(hex: 0xd5e6e9) : Color(hex: 0x2c5e65))
                            Text(k.title).font(.display(size: 15.5, weight: .bold)).foregroundStyle(theme.pack.name)
                        }
                        .frame(maxWidth: .infinity).frame(height: 146)
                        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(theme.isDark ? Color(hex: 0x16282f) : .white))
                        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(theme.pack.line, lineWidth: 1))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(PressScale())
                }
            }
            .frame(maxWidth: wide ? 680 : 420)
            .padding(.horizontal, 22)
            if CardPocket.node != nil {
                Button { withAnimation(Motion.morph) { sheet.paste() } } label: {
                    HStack(spacing: 8) { GlyphIcon("paste", size: 17); Text(L("الصق بطاقةً", "Paste card")).font(.postText(size: 13.5, weight: .bold)) }
                        .foregroundStyle(theme.pack.soft).frame(height: 44).contentShape(Rectangle())
                }
                .buttonStyle(PressScale()).padding(.top, 12)
            }
            Spacer(minLength: 0)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .transition(.opacity)
    }

    // MARK: الصناديق

    private var boxes: some View {
        ScrollView {
            VStack(spacing: 10) {
                CardRuler(zoom: $zoom, color: ink.soft)
                switch sheet.kind {
                case .choice?:
                    box("front", $sheet.front, minHeight: 74) { QuestionMark(on: typing.box == "front") } tools: { EmptyView() }
                    ForEach($sheet.choices) { $c in choice($c) }
                    adder
                case .sides?:
                    box("front", $sheet.front, minHeight: 92) { GlyphIcon("front", size: 18) } tools: { EmptyView() }
                    box("back", $sheet.back, minHeight: 92) { GlyphIcon("back", size: 18) } tools: { EmptyView() }
                case .cloze?:
                    box("front", $sheet.front, minHeight: 130, reach: 52) { GlyphIcon("k-cloze", size: 18) } tools: {
                        HStack(spacing: 6) {
                            mini("cloze", L("فراغ", "Blank")) { typing.cloze(new: false) }
                            mini("cloze-new", L("فراغ برقم جديد", "Blank with a new number")) { typing.cloze(new: true) }
                        }
                    }
                    Text(L("حدّد كلمةً ثمّ اضغط ⟨[…]⟩ فتصير فراغًا", "Select a word, then tap […] to blank it")).font(.postText(size: 12, weight: .medium)).foregroundStyle(theme.pack.soft).padding(.top, 2)
                case .hide?:
                    OcclusionBox(sheet: sheet)
                case nil: EmptyView()
                }
            }
            .padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 30)
            // المطالعةُ تخفت: يُحسّ أنّها ليست ما في يدك
            .opacity(sheet.mood == .past ? 0.82 : 1)
            .frame(maxWidth: 720)
            .frame(maxWidth: .infinity)
            .id(sheet.turn)
        }
        .scrollDismissesKeyboard(.interactively)
        .transition(.opacity)
    }

    /// صندوقٌ يُكتب فيه: لسانُه أيقونتُه، ويلبس الذهبَ حين يكون فيه المؤشّر
    private func box<I: View, T: View>(_ id: String, _ html: Binding<String>, minHeight: CGFloat, reach: CGFloat = 24, size: CGFloat = 16.5, @ViewBuilder icon: () -> I, @ViewBuilder tools: () -> T) -> some View {
        let on = typing.box == id
        let open = on && reach > 24
        let shape = TabBoxShape(w: open ? reach : 24, h: open ? 34 : 24)
        return Group {
            if CardStyle.writable(html.wrappedValue) {
                CardTextView(id: id, typing: typing, html: html.wrappedValue, size: size * CGFloat(zoom), ink: theme.pack.name, gold: theme.pack.gold, dark: theme.isDark) { html.wrappedValue = $0 }
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    RichHTML(html: html.wrappedValue, size: size * CGFloat(zoom))
                    Text(L("في هذا المتن جدول، ويُحرَّر من الموقع", "This text has a table; edit it on the website")).font(.postText(size: 11.5, weight: .medium)).foregroundStyle(theme.pack.soft)
                }
            }
        }
        .frame(maxWidth: .infinity, minHeight: minHeight - 28, alignment: .topLeading)
        .padding(.horizontal, 15).padding(.vertical, 14)
        .contentShape(Rectangle())
        .onTapGesture { typing.wanted = id }
        .background {
            shape.fill(theme.isDark ? Color(hex: 0x1b2f36) : .white)
                .overlay(shape.stroke(on ? theme.pack.gold : theme.isDark ? .clear : Color(hex: 0x14233f).opacity(0.14), lineWidth: on ? 1.4 : 1))
        }
        .overlay(alignment: .top) {
            ZStack {
                if open { tools().transition(.opacity) } else { icon().foregroundStyle(on ? theme.pack.gold : theme.isDark ? Color(hex: 0xcfe0e3) : Color(hex: 0x4b6a71)).transition(.opacity) }
            }
            .frame(height: open ? 34 : 24).offset(y: open ? -33 : -22)
        }
        .padding(.top, open ? 34 : 24)
        .animation(.smooth(duration: 0.22), value: open)
    }

    private func mini(_ g: String, _ title: String, _ act: @escaping () -> Void) -> some View {
        Button(action: act) { GlyphIcon(g, size: 20).foregroundStyle(theme.pack.name).frame(width: 40, height: 34).contentShape(Rectangle()) }
            .buttonStyle(PressScale()).accessibilityLabel(title)
    }

    private func choice(_ c: Binding<CardSheet.Choice>) -> some View {
        let id = c.wrappedValue.id
        let right = sheet.right == id
        let known = sheet.right != nil
        let green = Color(hex: 0x4e9d57), red = Color(hex: 0xc0455f)
        return box(id, c.html, minHeight: 62, reach: 66, size: 16) {
            // ضغطُ لسان الخيار يجعله الصحيح
            Button { withAnimation(Motion.micro) { sheet.right = right ? nil : id } } label: {
                GlyphIcon("opt", size: 19).foregroundStyle(known ? (right ? green : red) : theme.isDark ? Color(hex: 0xcfe0e3) : Color(hex: 0x4b6a71)).frame(width: 48, height: 26).contentShape(Rectangle())
            }
            .buttonStyle(PressScale())
            .accessibilityLabel(right ? L("الإجابة الصحيحة", "Correct answer") : L("اجعله الإجابة الصحيحة", "Mark as the correct answer"))
        } tools: {
            HStack(spacing: 7) {
                HStack(spacing: 0) {
                    verdict("checkmark", right, green, L("اجعله الإجابة الصحيحة", "Mark as the correct answer")) { sheet.right = id }
                    verdict("xmark", known && !right, red, L("اجعله خاطئًا", "Mark as wrong")) { if right { sheet.right = nil } }
                }
                .background(Capsule().fill(Color.black.opacity(theme.isDark ? 0.25 : 0.06)))
                Rectangle().fill(theme.pack.line).frame(width: 1, height: 15)
                Button { typing.leave(); withAnimation(Motion.morph) { sheet.choices.removeAll { $0.id == id }; if right { sheet.right = nil } } } label: {
                    GlyphIcon("trash", size: 17).foregroundStyle(red).frame(width: 32, height: 32).contentShape(Rectangle())
                }
                .buttonStyle(PressScale()).disabled(sheet.choices.count < 2).opacity(sheet.choices.count < 2 ? 0.35 : 1)
                .accessibilityLabel(L("حذف الخيار", "Delete choice"))
            }
        }
    }

    private func verdict(_ s: String, _ on: Bool, _ c: Color, _ title: String, _ act: @escaping () -> Void) -> some View {
        Button { withAnimation(Motion.micro, act) } label: {
            Image(systemName: s).font(.system(size: 11.5, weight: .bold)).foregroundStyle(on ? .white : theme.pack.soft)
                .frame(width: 33, height: 25).background { if on { Capsule().fill(c) } }.contentShape(Rectangle().inset(by: -4))
        }
        .buttonStyle(.plain).accessibilityLabel(title).accessibilityAddTraits(on ? .isSelected : [])
    }

    private var adder: some View {
        Button {
            let c = CardSheet.Choice(id: UUID().uuidString, html: "")
            withAnimation(Motion.morph) { sheet.choices.append(c) }
            typing.wanted = c.id
        } label: {
            HStack(spacing: 10) {
                Rectangle().fill(theme.pack.line).frame(height: 1)
                Image(systemName: "plus").font(.system(size: 14, weight: .bold)).foregroundStyle(theme.pack.name)
                Rectangle().fill(theme.pack.line).frame(height: 1)
            }
            .frame(height: 46).contentShape(Rectangle())
        }
        .buttonStyle(PressScale())
        .accessibilityLabel(L("إضافة خيار", "Add choice"))
    }

    // MARK: القاع

    @AppStorage("ac.card.close") private var closes = true
    @AppStorage("ac.card.chain") private var chains = false

    private var footer: some View {
        Group {
            if compact {
                VStack(spacing: 6) {
                    place
                    HStack(spacing: 4) { helpers; save.padding(.horizontal, 4); remove; Spacer(minLength: 0); if sheet.exists { news(flat: true) } }
                }
            } else {
                HStack(spacing: 4) {
                    helpers
                    save.padding(.leading, 4)
                    Rectangle().fill(tone.opacity(0.8)).frame(width: 10, height: 1.5)
                    place
                    remove
                    Spacer(minLength: 6)
                    if sheet.exists { news(flat: false) }
                }
            }
        }
        .padding(.horizontal, 12).padding(.top, 9).padding(.bottom, 7)
        .frame(maxWidth: 860).frame(maxWidth: .infinity)
        .background(bar.ignoresSafeArea(edges: .bottom))
        .overlay(alignment: .top) { ink.line.frame(height: 1) }
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }

    @ViewBuilder private var helpers: some View {
        Menu {
            Toggle(L("تُغلق البطاقة مع الحفظ", "Close the card on save"), isOn: $closes)
            Toggle(L("تُفتح جديدة كنوعها مع الحفظ", "Open a new one of its kind on save"), isOn: $chains)
        } label: { GlyphIcon("gearsave", size: 22).foregroundStyle(theme.ink).frame(width: 40, height: 44).contentShape(Rectangle()) }
            .accessibilityLabel(L("مع الحفظ", "On save"))
        Menu {
            Button { sheet.copy() } label: { Label(L("انسخ البطاقة", "Copy card"), systemImage: "doc.on.doc") }
            Button { withAnimation(Motion.morph) { sheet.paste() } } label: { Label(L("الصق بطاقةً", "Paste card"), systemImage: "doc.on.clipboard") }.disabled(CardPocket.node == nil)
            Button { withAnimation(Motion.morph) { sheet.duplicate() } } label: { Label(L("كرّر البطاقة", "Duplicate card"), systemImage: "plus.square.on.square") }
        } label: { GlyphIcon("pocket", size: 22).foregroundStyle(theme.ink).frame(width: 40, height: 44).contentShape(Rectangle()) }
            .accessibilityLabel(L("الجيب", "Pocket"))
    }

    @ViewBuilder private var remove: some View {
        if sheet.exists {
            Button { if sure { sheet.remove(); dismiss() } else { withAnimation(Motion.micro) { sure = true } } } label: {
                HStack(spacing: 5) {
                    GlyphIcon("trash", size: 19)
                    if sure { Text(L("تأكيد", "Confirm")).font(.postText(size: 12, weight: .bold)) }
                }
                .foregroundStyle(Theme.danger).frame(minWidth: 40).frame(height: 44).contentShape(Rectangle())
            }
            .buttonStyle(PressScale())
            .accessibilityLabel(sure ? L("اضغط مرة ثانية للتأكيد", "Press again to confirm") : L("حذف البطاقة", "Delete card"))
        }
    }

    /// أخبارُها عند الناس
    private func news(flat: Bool) -> some View {
        let n = sheet.draft.node(sheet.id, sheet.area)
        let polled = PackNode.Polled(n?["a"])
        return FactCluster(comments: sheet.draft.state.talk?.count(sheet.id) ?? 0, right: polled?.ok ?? 0, wrong: polled?.no ?? 0, flat: flat)
    }

    /// الزرُّ يلبس جلدَ الختم: طوقان ولونُ الحال، وفوقه كم سؤالًا يُولد منها
    private var save: some View {
        let done = sheet.isSaved, past = sheet.mood == .past, c = tone, n = sheet.faces
        return Button(action: keep) {
            GlyphIcon(done ? "cloud-ok" : "land", size: 20).foregroundStyle(c)
                .frame(width: 46, height: 38)
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(c, lineWidth: 2))
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(c.opacity(0.4), lineWidth: 1).padding(4))
                .overlay(alignment: .topTrailing) { count(n, c).offset(x: -8, y: -8) }
                .contentShape(Rectangle().inset(by: -4))
        }
        .buttonStyle(PressScale())
        .disabled(done || sheet.isBlank)
        .animation(Motion.micro, value: sheet.mood)
        .accessibilityLabel(done ? L("محفوظة", "Saved") : past ? L("استعادة هذه النسخة", "Restore this version") : L("حفظ البطاقة", "Save card"))
        .accessibilityValue(n > 1 ? L("\(n) أسئلة", "\(n) questions") : "")
    }

    private func count(_ n: Int, _ c: Color) -> some View {
        ZStack {
            ForEach(Array((0..<min(n - 1, 3)).reversed()), id: \.self) { i in
                RoundedRectangle(cornerRadius: 3.2, style: .continuous).fill(c).opacity(1 - Double(i + 1) * 0.2)
                    .overlay(RoundedRectangle(cornerRadius: 3.2, style: .continuous).stroke(bar, lineWidth: 1.4))
                    .frame(width: 21, height: 14)
                    .rotationEffect(.degrees(Double(i + 1) * 7), anchor: UnitPoint(x: 0.5, y: 1.5))
            }
            Text(verbatim: "\(n)").font(.postText(size: 10, weight: .bold)).monospacedDigit().foregroundStyle(Color(hex: 0x14233f))
                .padding(.horizontal, 4).frame(minWidth: 21).frame(height: 14)
                .background(RoundedRectangle(cornerRadius: 3.2, style: .continuous).fill(c))
                .overlay(RoundedRectangle(cornerRadius: 3.2, style: .continuous).stroke(bar, lineWidth: 1.4))
        }
        .fixedSize()
        .accessibilityHidden(true)
    }

    private func keep() {
        typing.leave()
        withAnimation(Motion.morph) { sheet.save() }
        landed.toggle()
        if chains {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                withAnimation(Motion.morph) { sheet.next() }
                typing.wanted = "front"
            }
        } else if closes {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { dismiss() }
        }
    }

    /// المجلدُ الذي تنزل فيه: يُضغط فتُنقل
    private var place: some View {
        let ns = sheet.draft.state.nodes(sheet.area), f = folderNode(sheet.folder)
        let trail = sheet.folder.map { (NodeTree.trail($0, sheet.draft.nodes(sheet.area)) ?? []) + [$0] } ?? []
        let names = trail.compactMap { folderNode($0)?.title.trimmingCharacters(in: .whitespaces) }
        let count = (f?.children ?? ns).filter { !$0.isFolder }.count
        return Button { folders = true } label: {
            CardPath(course: course, community: community, status: sheet.draft.status, names: names, color: f.map { Theme.folder($0) } ?? theme.pack.count, count: count, brief: compact, tone: tone, opens: true)
        }
        .buttonStyle(PressScale())
        .accessibilityLabel(L("المجلد: \(f?.title ?? "الجذر")", "Folder: \(f?.title ?? "Top level")"))
        .popover(isPresented: $folders) { FolderChooser(nodes: ns, value: sheet.folder) { sheet.folder = $0; folders = false }.presentationCompactAdaptation(.popover) }
    }

    private func folderNode(_ id: String?) -> PackNode? {
        guard let id else { return nil }
        func walk(_ ns: [PackNode]) -> PackNode? { for n in ns where n.isFolder { if n.id == id { return n }; if let h = walk(n.children) { return h } }; return nil }
        return walk(sheet.draft.state.nodes(sheet.area))
    }
}

/// نسخُ البطاقة تحت ختمها: لكلٍّ ختمٌ مصغّر، ومتى كُتبت
struct VersionFan: View {
    @Environment(\.theme) private var theme
    let rows: [CardVersions.Row]
    let seen: Int
    let current: Int
    let pick: (CardVersions.Row) -> Void
    var body: some View {
        ScrollView {
            VStack(spacing: 4) { ForEach(rows) { line($0) } }.padding(8)
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(width: 272)
        .hugHeight(340)
        .background(theme.surface)
    }
    private func line(_ r: CardVersions.Row) -> some View {
        let c = !r.published ? Color(hex: 0xd1791f) : r.version == current ? CardInk2.seal : Color(hex: 0x7c8ba0)
        var s = PackNode.Seal(); s.version = r.version
        let at = r.at > 0 ? Date(timeIntervalSince1970: r.at / 1000) : nil
        return Button { pick(r) } label: {
            HStack(spacing: 11) {
                CardSeal(seal: s, tone: c, bare: true)
                VStack(alignment: .leading, spacing: 1) {
                    Text(at.map { SiteDate.since($0) } ?? "—").font(.postText(size: 13, weight: .bold)).foregroundStyle(theme.pack.name)
                    Text(verbatim: r.gone ? L("لم يُحفظ نصّها", "Its text wasn't kept") : at.map { SiteDate.stamp($0) } ?? "").font(.postText(size: 11, weight: .medium)).monospacedDigit().foregroundStyle(theme.pack.soft)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 7).frame(height: 44)
            .background { if r.version == seen { RoundedRectangle(cornerRadius: 10, style: .continuous).fill(theme.ink.opacity(0.07)) } }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).disabled(r.gone).opacity(r.gone ? 0.55 : 1)
        .accessibilityAddTraits(r.version == seen ? .isSelected : [])
    }
}

/// شجرةُ المجلدات ليُختار منها
struct FolderChooser: View {
    @Environment(\.theme) private var theme
    let nodes: [PackNode]
    let value: String?
    /// يُختار «الجذر» كذلك
    var root = true
    let pick: (String?) -> Void
    private struct Row: Identifiable { let id: String; let node: PackNode; let depth: Int }
    private var rows: [Row] {
        func walk(_ ns: [PackNode], _ d: Int) -> [Row] { ns.filter(\.isFolder).flatMap { [Row(id: $0.id, node: $0, depth: d)] + walk($0.children, d + 1) } }
        return walk(nodes, 0)
    }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if root { line(nil, L("الجذر", "Top level"), theme.pack.count, 0) }
                ForEach(rows) { r in line(r.id, r.node.title, Theme.folder(r.node), r.depth) }
            }
            .padding(8)
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(width: 280)
        .hugHeight(360)
        .background(theme.surface)
    }
    private func line(_ id: String?, _ t: String, _ c: Color, _ d: Int) -> some View {
        Button { pick(id) } label: {
            HStack(spacing: 8) {
                FolderMark(color: c, size: 17)
                Text(t).font(.postText(size: 13.5, weight: .bold)).foregroundStyle(theme.pack.name).lineLimit(1)
                Spacer(minLength: 0)
                if id == value { Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundStyle(theme.pack.gold) }
            }
            .padding(.leading, 8 + CGFloat(d) * 16).padding(.trailing, 8).frame(height: 40).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// «؟» محفورةٌ في بطاقةٍ مصمتة: لسانُ السؤال
struct QuestionMark: View {
    @Environment(\.theme) private var theme
    let on: Bool
    var tint: Color? = nil
    var body: some View {
        RoundedRectangle(cornerRadius: 4, style: .continuous)
            .fill(on ? theme.pack.gold : tint ?? (theme.isDark ? Color(hex: 0xcfe0e3) : Color(hex: 0x4b6a71)))
            .frame(width: 21, height: 16)
            .overlay(Text(verbatim: L("؟", "?")).font(.postText(size: 13, weight: .bold)).foregroundStyle(theme.isDark ? Color(hex: 0x1b2f36) : .white))
    }
}

/// شريطُ التنسيق فوق لوحة المفاتيح
private struct CardTools: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    let typing: CardTyping
    let cloze: Bool
    @State private var palette: Pal?
    @State private var photo: PhotosPickerItem?
    @State private var busy = false
    private enum Pal: Int, Identifiable { case ink, mark; var id: Int { rawValue } }

    var body: some View {
        HStack(spacing: 0) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 1) {
                    if cloze {
                        glyph("cloze", L("فراغ", "Blank"), false) { typing.cloze(new: false) }
                        glyph("cloze-new", L("فراغ برقم جديد", "Blank with a new number"), false) { typing.cloze(new: true) }
                        split
                    }
                    word("bold", CardTyping.Mark.bold, L("عريض", "Bold"))
                    word("italic", .italic, L("مائل", "Italic"))
                    word("underline", .under, L("تحته خط", "Underline"))
                    split
                    paint(.mark, "hl", L("تظليل", "Highlight"), typing.mark.flatMap(CardInk.of).map { Color(hex: $0.mark) })
                    paint(.ink, "ink", L("لون النص", "Text colour"), typing.ink.flatMap(CardInk.of).map { Color(hex: theme.isDark ? $0.dark : $0.light) })
                    split
                    glyph("ul", L("قائمة نقطية", "Bullets"), typing.item == "ul") { typing.list("ul") }
                    glyph("ol", L("قائمة مرقّمة", "Numbers"), typing.item == "ol") { typing.list("ol") }
                    split
                    PhotosPicker(selection: $photo, matching: .images) {
                        Group { if busy { ProgressView().controlSize(.small) } else { GlyphIcon("pick", size: 20) } }.foregroundStyle(theme.pack.name).frame(width: 40, height: 40).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).disabled(busy).accessibilityLabel(L("صورة", "Image"))
                }
                .padding(.horizontal, 8)
            }
            Rectangle().fill(theme.pack.line).frame(width: 1, height: 22)
            Button { typing.leave() } label: { Image(systemName: "keyboard.chevron.compact.down").font(.system(size: 16, weight: .semibold)).foregroundStyle(theme.pack.soft).frame(width: 52, height: 44).contentShape(Rectangle()) }
                .buttonStyle(PressScale()).accessibilityLabel(L("إخفاء لوحة المفاتيح", "Hide keyboard"))
        }
        .frame(height: 46)
        .background(theme.isDark ? Color(hex: 0x1d333b) : .white)
        .overlay(alignment: .top) { Rectangle().fill(theme.pack.line).frame(height: 1) }
        .onChange(of: photo) { _, item in
            guard let item else { return }
            busy = true
            Task {
                defer { busy = false; photo = nil }
                guard let d = try? await item.loadTransferable(type: Data.self), let img = UIImage(data: d), let u = try? await EditUpload.image(d, side: 1200, model.session) else { return }
                typing.insert(tag: "<img src=\"\(u)\">", img)
            }
        }
    }

    private var split: some View { Rectangle().fill(theme.pack.line).frame(width: 1, height: 18).padding(.horizontal, 4) }

    private func face<V: View>(_ on: Bool, @ViewBuilder _ v: () -> V) -> some View {
        v().foregroundStyle(theme.pack.name).frame(width: 40, height: 40)
            .background { if on { RoundedRectangle(cornerRadius: 9, style: .continuous).fill(theme.pack.name.opacity(0.15)) } }
            .contentShape(Rectangle())
    }
    private func word(_ s: String, _ m: CardTyping.Mark, _ t: String) -> some View {
        let on = typing.on.contains(m.key)
        return Button { typing.toggle(m) } label: { face(on) { Image(systemName: s).font(.system(size: 16, weight: .semibold)) } }
            .buttonStyle(.plain).accessibilityLabel(t).accessibilityAddTraits(on ? .isSelected : [])
    }
    private func glyph(_ g: String, _ t: String, _ on: Bool, _ act: @escaping () -> Void) -> some View {
        Button(action: act) { face(on) { GlyphIcon(g, size: 20) } }.buttonStyle(.plain).accessibilityLabel(t).accessibilityAddTraits(on ? .isSelected : [])
    }
    private func paint(_ p: Pal, _ g: String, _ t: String, _ c: Color?) -> some View {
        Button { palette = p } label: {
            face(c != nil) { GlyphIcon(g, size: 20).overlay(alignment: .bottom) { if let c { Capsule().fill(c).frame(width: 18, height: 3).offset(y: 4) } } }
        }
        .buttonStyle(.plain).accessibilityLabel(t)
        .popover(isPresented: Binding(get: { palette == p }, set: { if !$0 { palette = nil } })) { colors(p).presentationCompactAdaptation(.popover) }
    }

    private func colors(_ p: Pal) -> some View {
        let now = p == .ink ? typing.ink : typing.mark
        let key = p == .ink ? CardStyle.ink : CardStyle.mark
        return VStack(spacing: 8) {
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(38), spacing: 4), count: 6), spacing: 4) {
                ForEach(CardInk.all, id: \.key) { c in
                    Button { typing.paint(key, c.key); palette = nil } label: {
                        Circle().fill(Color(hex: p == .mark ? c.mark : theme.isDark ? c.dark : c.light)).frame(width: 26, height: 26)
                            .overlay { if now == c.key { Circle().inset(by: -3).stroke(theme.pack.name, lineWidth: 2) } }
                            .frame(width: 38, height: 38).contentShape(Circle())
                    }
                    .buttonStyle(.plain).accessibilityLabel(c.key)
                }
            }
            Button { typing.paint(key, nil); palette = nil } label: {
                Text(p == .ink ? L("بلا لون", "No colour") : L("بلا تظليل", "No highlight")).font(.postText(size: 13, weight: .bold)).foregroundStyle(theme.pack.soft).frame(maxWidth: .infinity).frame(height: 36).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(12)
        .background(theme.surface)
    }
}

// MARK: - الإخفاء

/// صورةٌ تُرسم عليها الأقنعة: اسحب على الصورة فيظهر قناع، والمسه لتنقله أو تكبّره أو تحذفه
private struct OcclusionBox: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    let sheet: CardSheet
    @State private var photo: PhotosPickerItem?
    @State private var busy = false
    @State private var failed = false
    @State private var chosen: UUID?
    @State private var oval = false
    @State private var act: Act?

    private enum Act { case draw(CGPoint), move(CGPoint, IOMask), size(Double, Double) }
    private static let fills = ["#ffeba2", "#79b9ff", "#7ece00", "#ff8d9d", "#d793ff", "#ffffff"]

    var body: some View {
        let shape = TabBoxShape(w: 24, h: 24)
        VStack(spacing: 12) {
            Group {
                if sheet.picture.isEmpty { empty } else { canvas }
            }
            .frame(maxWidth: .infinity)
            .padding(10)
            .background {
                shape.fill(theme.isDark ? Color(hex: 0x1b2f36) : .white)
                    .overlay(shape.stroke(chosen != nil ? theme.pack.gold : theme.isDark ? .clear : Color(hex: 0x14233f).opacity(0.14), lineWidth: 1.2))
            }
            .overlay(alignment: .top) { GlyphIcon("k-io", size: 20).foregroundStyle(theme.isDark ? Color(hex: 0xcfe0e3) : Color(hex: 0x4b6a71)).frame(height: 24).offset(y: -22) }
            .padding(.top, 24)
            if !sheet.picture.isEmpty { tools }
            if failed { Text(L("تعذّرت الصورة", "Couldn't add the image")).font(.postText(size: 12.5, weight: .medium)).foregroundStyle(Theme.danger) }
        }
        .onChange(of: photo) { _, item in
            guard let item else { return }
            busy = true; failed = false
            Task {
                defer { photo = nil }
                await put(try? await item.loadTransferable(type: Data.self))
            }
        }
    }

    private func put(_ d: Data?) async {
        defer { busy = false }
        guard let d, let u = try? await EditUpload.image(d, side: 1400, model.session) else { failed = true; return }
        sheet.picture = "<img src=\"\(u)\">"
        sheet.masks = []
    }

    private var empty: some View {
        VStack(spacing: 12) {
            if busy { ProgressView().frame(height: 110) } else {
                PhotosPicker(selection: $photo, matching: .images) { pill("pick", L("تحديد صورة", "Choose an image")) }.buttonStyle(.plain)
                Button {
                    guard let img = UIPasteboard.general.image, let d = img.jpegData(compressionQuality: 0.95) else { failed = true; return }
                    busy = true; failed = false
                    Task { await put(d) }
                } label: { pill("paste", L("لصق صورة", "Paste an image")) }.buttonStyle(PressScale())
            }
        }
        .frame(minHeight: 170)
    }

    private func pill(_ g: String, _ t: String) -> some View {
        HStack(spacing: 10) { GlyphIcon(g, size: 18); Text(t).font(.postText(size: 14, weight: .semibold)) }
            .foregroundStyle(theme.pack.name)
            .padding(.horizontal, 20).frame(height: 42)
            .overlay(Capsule().strokeBorder(theme.pack.soft.opacity(0.55), style: StrokeStyle(lineWidth: 1.1, dash: [4, 3.5])))
            .contentShape(Capsule())
    }

    private var canvas: some View {
        let src = CardStyle.attr(sheet.picture, "src").replacingOccurrences(of: "&amp;", with: "&")
        return CardImage(src: src)
            .overlay {
                GeometryReader { g in
                    ZStack(alignment: .topLeading) {
                        Color.clear
                        ForEach(sheet.masks) { m in mask(m, g.size) }
                    }
                    .contentShape(Rectangle())
                    .highPriorityGesture(DragGesture(minimumDistance: 0).onChanged { drag($0, g.size) }.onEnded { end($0, g.size) })
                }
                .environment(\.layoutDirection, .leftToRight)
            }
    }

    private func mask(_ m: IOMask, _ s: CGSize) -> some View {
        let on = m.id == chosen
        let c = m.fill.flatMap(RichDoc.color) ?? 0xffeba2
        let shape = m.oval ? AnyShape(Ellipse()) : AnyShape(RoundedRectangle(cornerRadius: 3))
        let w = CGFloat(m.w) * s.width, h = CGFloat(m.h) * s.height
        // المنقّطُ يُسأل عنه، والمصمتُ ثابت
        return shape.fill(Color(hex: c).opacity(0.86))
            .overlay(shape.stroke(on ? theme.pack.gold : Color.black.opacity(0.55), style: StrokeStyle(lineWidth: on ? 2.4 : 1.4, dash: m.fixed ? [] : [5, 3])))
            .overlay { if on { ForEach(0..<4, id: \.self) { i in Circle().fill(.white).frame(width: 13, height: 13).overlay(Circle().strokeBorder(theme.pack.gold, lineWidth: 2.4)).position(x: i % 2 == 0 ? 0 : w, y: i < 2 ? 0 : h) } } }
            .frame(width: max(1, w), height: max(1, h))
            .offset(x: CGFloat(m.l) * s.width, y: CGFloat(m.t) * s.height)
    }

    private func unit(_ p: CGPoint, _ s: CGSize) -> (Double, Double) {
        let x: CGFloat = p.x / max(1, s.width), y: CGFloat = p.y / max(1, s.height)
        return (Double(min(1, max(0, x))), Double(min(1, max(0, y))))
    }

    private func drag(_ v: DragGesture.Value, _ s: CGSize) {
        let (x, y) = unit(v.location, s)
        if act == nil {
            let (sx, sy) = unit(v.startLocation, s)
            if let i = sheet.masks.firstIndex(where: { $0.id == chosen }) {
                let m = sheet.masks[i]
                // زاويةٌ قريبة من الإصبع: يُمسك منها، وما يقابلها ثابت
                let right: Double = m.l + m.w, low: Double = m.t + m.h
                let corners: [(Double, Double, Double, Double)] = [(m.l, m.t, right, low), (right, m.t, m.l, low), (m.l, low, right, m.t), (right, low, m.l, m.t)]
                for (cx, cy, ox, oy) in corners {
                    let dx: Double = Double(s.width) * (cx - sx), dy: Double = Double(s.height) * (cy - sy)
                    if hypot(dx, dy) < 22 { act = .size(ox, oy); break }
                }
            }
            if act == nil, let m = sheet.masks.last(where: { $0.holds(sx, sy) }) { chosen = m.id; act = .move(v.startLocation, m) }
            if act == nil { act = .draw(v.startLocation) }
        }
        switch act {
        case .draw(let p)?:
            guard hypot(v.translation.width, v.translation.height) > 8 else { return }
            let (a, b) = unit(p, s)
            if chosen == nil || !sheet.masks.contains(where: { $0.id == chosen && $0.w >= 0 }) || drawing == nil {
                let m = IOMask(l: a, t: b, w: 0, h: 0, oval: oval, n: (sheet.masks.map(\.n).max() ?? 0) + 1)
                sheet.masks.append(m); chosen = m.id; drawing = m.id
            }
            let wide: Double = abs(x - a), tall: Double = abs(y - b)
            set { $0.l = min(a, x); $0.t = min(b, y); $0.w = wide; $0.h = tall }
        case .move(_, let m)?:
            let dx: Double = Double(v.translation.width / max(1, s.width)), dy: Double = Double(v.translation.height / max(1, s.height))
            let left: Double = min(max(0, m.l + dx), 1 - m.w), top: Double = min(max(0, m.t + dy), 1 - m.h)
            set { $0.l = left; $0.t = top }
        case .size(let ox, let oy)?:
            let wide: Double = abs(x - ox), tall: Double = abs(y - oy)
            set { $0.l = min(ox, x); $0.t = min(oy, y); $0.w = wide; $0.h = tall }
        case nil: break
        }
    }
    @State private var drawing: UUID?

    private func set(_ f: (inout IOMask) -> Void) { if let i = sheet.masks.firstIndex(where: { $0.id == chosen }) { f(&sheet.masks[i]) } }

    private func end(_ v: DragGesture.Value, _ s: CGSize) {
        let far = hypot(v.translation.width, v.translation.height)
        if case .draw? = act, far <= 8 { chosen = nil }
        // ما دقّ عن خمس نقاطٍ لا يُخفي شيئًا
        if let i = sheet.masks.firstIndex(where: { $0.id == chosen }), CGFloat(sheet.masks[i].w) * s.width < 5 || CGFloat(sheet.masks[i].h) * s.height < 5 { sheet.masks.remove(at: i); chosen = nil }
        act = nil; drawing = nil
    }

    private var tools: some View {
        let m = sheet.masks.first { $0.id == chosen }
        return HStack(spacing: 7) {
            HStack(spacing: 0) {
                shapeButton(false); shapeButton(true)
            }
            .padding(2).toolCapsule()
            if let m {
                HStack(spacing: 0) {
                    Button { set { $0.fixed.toggle() } } label: {
                        Text(m.fixed ? L("ثابت", "Fixed") : L("يُسأل عنه", "Asked")).font(.postText(size: 12.5, weight: .bold)).foregroundStyle(theme.pack.name).padding(.horizontal, 12).frame(height: 36).contentShape(Rectangle())
                    }
                    .buttonStyle(PressScale())
                    ForEach(Self.fills, id: \.self) { f in
                        let on = (m.fill ?? "#ffeba2").lowercased() == f
                        Button { set { $0.fill = f } } label: {
                            Circle().fill(Color(hex: RichDoc.color(f) ?? 0)).frame(width: 18, height: 18).overlay(Circle().strokeBorder(Color.black.opacity(0.2), lineWidth: 1))
                                .overlay { if on { Circle().inset(by: -3).stroke(theme.pack.name, lineWidth: 1.6) } }
                                .frame(width: 29, height: 36).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                    Button { withAnimation(Motion.micro) { sheet.masks.removeAll { $0.id == chosen }; chosen = nil } } label: { GlyphIcon("trash", size: 18).foregroundStyle(Theme.danger).frame(width: 38, height: 36).contentShape(Rectangle()) }
                        .buttonStyle(PressScale()).accessibilityLabel(L("حذف القناع", "Delete mask"))
                }
                .padding(2).toolCapsule()
                .transition(.opacity)
            } else {
                Text(sheet.masks.isEmpty ? L("اسحب على الصورة لتخفي جزءًا منها", "Drag on the image to hide a part") : L("المس قناعًا لتعدّله", "Tap a mask to edit it"))
                    .font(.postText(size: 12.5, weight: .medium)).foregroundStyle(theme.pack.soft).lineLimit(1).minimumScaleFactor(0.8)
                Spacer(minLength: 0)
                PhotosPicker(selection: $photo, matching: .images) {
                    Group { if busy { ProgressView().controlSize(.small) } else { GlyphIcon("e-swapf", size: 19) } }.foregroundStyle(theme.pack.name).frame(width: 40, height: 40).toolCapsule()
                }
                .buttonStyle(.plain).accessibilityLabel(L("استبدال الصورة", "Replace image"))
            }
        }
        .animation(.smooth(duration: 0.22), value: chosen)
    }

    private func shapeButton(_ o: Bool) -> some View {
        let m = sheet.masks.first { $0.id == chosen }
        let on = (m?.oval ?? oval) == o
        return Button { oval = o; set { $0.oval = o } } label: {
            Group { if o { Ellipse().strokeBorder(lineWidth: 1.8).frame(width: 19, height: 14) } else { RoundedRectangle(cornerRadius: 3).strokeBorder(lineWidth: 1.8).frame(width: 18, height: 14) } }
                .foregroundStyle(theme.pack.name).frame(width: 38, height: 36)
                .background { if on { Capsule().fill(theme.pack.name.opacity(0.14)) } }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(o ? L("بيضويّ", "Ellipse") : L("مستطيل", "Rectangle"))
    }
}
