import SwiftUI

/// ما تُفتح به نافذةُ الاختبار
struct ExamLaunch: Identifiable {
    /// إعدادٌ جديد · إعدادُ اختبارٍ مضى (و`go`: يبدأ حالًا) · يُكمَل من حيث وقف · ورقتُه · أسئلتُه بأحكامها
    enum Start { case setup, again(ExamRecord, go: Bool), resume(ExamRecord), result(ExamRecord), review(ExamRecord) }
    let id = UUID()
    let title: String
    let code: String
    let postID: String
    var who = ""
    var uid: String?
    /// ما يدخل في الاختبار
    var items: [ExamItem]
    /// كلُّ ما في المساهمة: يُطلب منه ما يُكمَل أو يُراجَع
    var pool: [ExamItem] = []
    var start: Start = .setup

    init(_ entry: MaydanEntry, code: String, title: String, items: [ExamItem], start: Start = .setup) {
        self.title = title
        self.code = code
        postID = entry.post.id
        who = entry.post.authorName
        uid = entry.post.uid
        self.items = items
        self.start = start
        if case .setup = start { return }
        pool = Self.pool(entry.pack)
    }
    static func pool(_ p: PackData) -> [ExamItem] { (p.summary.leaves + p.bank.leaves).filter { p.lock?.isShut($0.id) != true }.compactMap(ExamItem.init) }
    /// من سجلّ الاختبارات: الرزمةُ قد تكون ذهبت
    init(record r: ExamRecord, pool xs: [ExamItem], start s: Start) {
        title = r.title; code = r.code; postID = r.pid; who = r.who; items = []; pool = xs; start = s
    }
}

struct ExamWindow: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    @Environment(\.horizontalSizeClass) private var width
    @State var launch: ExamLaunch
    let community: Community

    enum Tab { case sel, qs, ans, time }
    @State private var o = ExamSettings.load()
    /// ما دخل من البطائق: الوسومُ تعيد تحديدَه
    @State private var marks: Set<String> = []
    @State var tab: Tab = .sel
    @State private var run: ExamRun?
    @State private var hall: HallPaper?
    @State private var modes = false
    @State private var opened = false
    // يُكتب
    @State private var naming = false
    @State private var custom: ExamSettings.Scope?
    @State private var text = ""
    @State private var presets: [Preset] = LocalPrefs.get("maydan.presets", as: [Preset].self) ?? []
    struct Preset: Codable, Hashable, Identifiable { var id: String; var name: String; var settings: ExamSettings }

    private var study: StudyStore { model.study(community) }
    private var ink: ExamInk { ExamInk(theme.isDark) }

    var body: some View {
        VStack(spacing: 0) {
            if let run {
                ExamSession(run: run, launch: launch, community: community, tune: tune, close: close, redo: { start(run.missed) }, again: again)
                    .id(run.id)
                    .transition(.opacity)
            } else if opened {
                setup.transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(ink.field.ignoresSafeArea())
        .onAppear(perform: open)
        .onDisappear { if let run, run.stage == .run { run.keep(study) } }
        .onChange(of: o) { _, n in n.save() }
        .interactiveDismissDisabled(run?.stage == .run)
        .fullScreenCover(item: $hall) { h in ExamHall(paper: h) }
        .alert(L("احفظ الحال إعدادا لي", "Save as my preset"), isPresented: $naming) {
            TextField(L("سم إعدادك…", "Name it…"), text: $text)
            Button(L("احفظ", "Save"), action: keepPreset)
            Button(L("إلغاء", "Cancel"), role: .cancel) { text = "" }
        }
        .alert(custom == .old ? L("كم يوما", "How many days") : L("كم مرة", "How many times"), isPresented: Binding(get: { custom != nil }, set: { if !$0 { custom = nil } })) {
            TextField("", text: $text).keyboardType(.numberPad)
            Button(L("تم", "Done")) {
                let n = text.compactMap(\.wholeNumberValue).reduce(0) { min(9_999, $0 * 10 + $1) }
                if n > 0, let c = custom { limit(c, n) }
                text = ""
            }
            Button(L("إلغاء", "Cancel"), role: .cancel) { text = "" }
        }
    }

    // MARK: الفتح

    private func open() {
        guard !opened else { return }
        opened = true
        marks = Set(launch.items.map(\.record))
        func find(_ c: String) -> ExamItem? { launch.pool.first { $0.record == c || $0.id == c } }
        switch launch.start {
        case .setup:
            if o.scope != .sel, launch.items.contains(where: { has($0, o.scope) }) { sync() } else { o.scope = .sel }
        case .again(let r, let go):
            refill(r)
            if go, o.mode != nil, o.mode != .sim { start(queue) }
        case .resume(let r):
            if let x = ExamRun(resume: r, settings: o.back(r.set), find: find) { run = x } else { refill(r) }
        case .result(let r): run = ExamRun(look: r, stage: .done, settings: o, find: find)
        case .review(let r): run = ExamRun(look: r, stage: .review, settings: o, find: find)
        }
    }

    /// يُعاد بتحديدك وإعداداتك يومَها، لا من طابورٍ قديم: ما لم يبقَ من البطائق يسقط من نفسه
    private func refill(_ r: ExamRecord) {
        let want = Set(r.ids)
        launch.items = launch.pool.filter { want.contains($0.record) || want.contains($0.id) }
        marks = Set(launch.items.map(\.record))
        o = o.back(r.set)
        o.scope = .sel
    }

    private func again() {
        guard case .review(let r) = launch.start else { return }
        refill(r)
        if o.mode != nil, o.mode != .sim { start(queue) } else { withAnimation(Motion.morph) { run = nil } }
    }

    private func close() {
        if let run, run.stage == .run { run.keep(study); Task { await study.sync() } }
        dismiss()
    }

    /// مفاتيحُ الترس تُحفظ وتجري في الاختبار القائم
    private func tune(_ k: WritableKeyPath<ExamSettings, Bool>) {
        o[keyPath: k].toggle()
        run?.settings[keyPath: k] = o[keyPath: k]
    }

    // MARK: ما يدخل في الاختبار

    private func has(_ it: ExamItem, _ s: ExamSettings.Scope) -> Bool {
        let r = study.record(it.record)
        switch s {
        case .all: return true
        case .sel: return marks.contains(it.record)
        case .new: return r.ok + r.no == 0
        case .wrong: return r.no == o.wrongTimes
        case .old:
            guard let i = r.every, i > 0, r.due > .distantPast else { return false }
            let cal = Calendar.current
            let last = cal.date(byAdding: .day, value: -i, to: cal.startOfDay(for: r.due)) ?? r.due
            return (cal.dateComponents([.day], from: last, to: cal.startOfDay(for: .now)).day ?? -1) >= o.oldDays
        }
    }
    private func count(_ s: ExamSettings.Scope) -> Int { launch.items.filter { has($0, s) }.count }
    private func count(_ s: ExamSettings.Scope, with n: Int) -> Int {
        launch.items.filter { it in
            let r = study.record(it.record)
            if s == .wrong { return r.no == n }
            var x = o; x.oldDays = n
            guard let i = r.every, i > 0, r.due > .distantPast else { return false }
            let cal = Calendar.current
            let last = cal.date(byAdding: .day, value: -i, to: cal.startOfDay(for: r.due)) ?? r.due
            return (cal.dateComponents([.day], from: last, to: cal.startOfDay(for: .now)).day ?? -1) >= x.oldDays
        }.count
    }
    /// الوسمُ يعيد تحديدَ البطائق: التحديدُ هو الحقيقةُ الوحيدة
    private func sync() { if o.scope != .sel { marks = Set(launch.items.filter { has($0, o.scope) }.map(\.record)) } }
    private func choose(_ s: ExamSettings.Scope) { o.scope = s; sync() }
    private func limit(_ s: ExamSettings.Scope, _ n: Int) {
        if s == .wrong { o.wrongTimes = n } else { o.oldDays = n }
        choose(s)
    }

    private var chosen: [ExamItem] { launch.items.filter { marks.contains($0.record) } }
    private var queue: [ExamUnit] { ExamQueue.build(chosen, o) }

    private func go() {
        guard let m = o.mode else { return }
        let xs = queue
        guard !xs.isEmpty else { return }
        if m == .sim { hall = HallPaper(units: xs, code: launch.code, minutes: o.timed && !o.perQuestion ? o.minutes : 0) } else { start(xs) }
    }

    private func start(_ xs: [ExamUnit]) {
        guard !xs.isEmpty else { return }
        var r = ExamRecord(id: ExamRecord.newID(), ts: .now, code: launch.code, pid: launch.postID)
        r.who = launch.who
        r.title = launch.title
        r.ids = launch.items.map(\.record).filter(marks.contains)
        let x = ExamRun(xs, settings: o, record: r)
        // القيدُ يقع عند «ابدأ»: من خرج في منتصفه يجده
        x.keep(study)
        if o.soundAsk { ExamSound.ask() }
        withAnimation(Motion.morph) { run = x }
    }

    private func keepPreset() {
        let n = text.trimmingCharacters(in: .whitespaces)
        presets.append(Preset(id: UUID().uuidString, name: n.isEmpty ? L("إعدادي \(presets.count + 1)", "Preset \(presets.count + 1)") : n, settings: o))
        LocalPrefs.set("maydan.presets", presets)
        text = ""
    }

    // MARK: الإعداد

    private var setup: some View {
        let units = ExamQueue.units(launch.items, o), mine = units.filter { marks.contains($0.cid) }
        let cards = Set(mine.filter { !o.off.contains($0.item.kind.rawValue) }.map(\.cid)).count
        return VStack(spacing: 0) {
            VStack(spacing: 0) {
                HStack {
                    Button(action: close) { Image(systemName: "xmark").font(.system(size: 14, weight: .bold)).foregroundStyle(ink.lab).frame(width: 44, height: 44).contentShape(Rectangle()) }
                        .buttonStyle(.plain).accessibilityLabel(L("إغلاق", "Close"))
                    Spacer()
                    presetMenu
                    Spacer()
                    Color.clear.frame(width: 44, height: 44)
                }
                .padding(.horizontal, 8).padding(.top, 6)
                tabs(cards)
            }
            .background(ink.bar)
            .overlay(alignment: .bottom) { ink.line.frame(height: 1) }
            ScrollView {
                Group {
                    switch tab {
                    case .sel: selection(units, mine)
                    case .qs: questions
                    case .ans: answers
                    case .time: timer
                    }
                }
                .padding(16)
                .frame(maxWidth: 820)
                .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
            startPill(cards > 0)
                .frame(maxWidth: .infinity).padding(.vertical, 10)
                .background(ink.bar.ignoresSafeArea(edges: .bottom))
                .overlay(alignment: .top) { ink.line.frame(height: 1) }
        }
    }

    /// كتلةٌ واحدةٌ شطراها معدِّلٌ وفعل: الطريقةُ تُختار كلَّ مرّة، فلا يبدأ بلا اختيار
    private func startPill(_ any: Bool) -> some View {
        let on = any && o.mode != nil
        let round = UnevenRoundedRectangle(topLeadingRadius: 17, bottomLeadingRadius: 17, bottomTrailingRadius: 0, topTrailingRadius: 0, style: .continuous)
        return HStack(spacing: 0) {
            Button { modes = true } label: {
                HStack(spacing: 6) {
                    Image(systemName: "chevron.down").font(.system(size: 12, weight: .heavy)).rotationEffect(.degrees(modes ? 180 : 0))
                    if let m = o.mode {
                        GlyphIcon(m.glyph, size: 20)
                        Text(m.title).font(.postText(size: 14, weight: .bold)).lineLimit(1)
                    } else { Text(verbatim: "—").font(.postText(size: 14, weight: .bold)).opacity(0.7) }
                }
                .foregroundStyle(ink.gold)
                .padding(.leading, 15).padding(.trailing, 13).frame(height: 44)
                .background(ink.gold.opacity(0.14))
                .overlay { if o.mode == nil { round.stroke(ink.gold.opacity(0.55), style: StrokeStyle(lineWidth: 1.4, dash: [4, 3])).padding(5) } }
                .overlay(alignment: .trailing) { ink.gold.opacity(0.34).frame(width: 1) }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L("طريقة الاختبار", "Test mode"))
            .popover(isPresented: $modes) { modeList.presentationCompactAdaptation(.popover) }
            Button(action: go) {
                Text(L("ابدأ", "Start")).font(.display(size: 18.5, weight: .bold)).foregroundStyle(on ? ink.onGold : ink.lab)
                    .padding(.horizontal, 42).frame(height: 44)
                    .background(on ? ink.gold : ink.soft)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain).disabled(!on)
            .keyboardShortcut(.return, modifiers: [])
        }
        .clipShape(Capsule())
    }

    private var modeList: some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(ExamSettings.Mode.allCases) { m in
                let on = m == o.mode
                Button { withAnimation(Motion.micro) { o.mode = m }; modes = false } label: {
                    HStack(spacing: 10) {
                        GlyphIcon(m.glyph, size: 20)
                        Text(m.title).font(.postText(size: 14.5, weight: .bold))
                        Spacer(minLength: 0)
                    }
                    .foregroundStyle(on ? ink.gold : ink.text)
                    .padding(.horizontal, 12).frame(height: 44)
                    .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(on ? ink.gold.opacity(0.15) : .clear))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(6).frame(width: 208)
        .background(ink.bar)
    }

    private var presetMenu: some View {
        let now = presets.first { p in var a = p.settings, b = o; a.scope = b.scope; b.mode = a.mode; return a == b }
        return Menu {
            if presets.isEmpty { Text(L("لم تحفظ إعدادا بعد. اضبط ما تريد ثم احفظه باسمه.", "No presets yet. Set what you want, then save it.")) }
            ForEach(presets) { p in
                Button { withAnimation(Motion.micro) { let s = p.settings; o = s; sync() } } label: { Label(p.name, systemImage: p == now ? "checkmark" : "slider.horizontal.3") }
            }
            Divider()
            Button { naming = true } label: { Label(L("احفظ الحال إعدادا لي", "Save as my preset"), systemImage: "plus") }
            if let now {
                Button(role: .destructive) { presets.removeAll { $0.id == now.id }; LocalPrefs.set("maydan.presets", presets) } label: { Label(L("احذف «\(now.name)»", "Delete “\(now.name)”"), systemImage: "trash") }
            }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "chevron.down").font(.system(size: 10, weight: .bold)).foregroundStyle(ink.lab)
                Text(now?.name ?? L("إعداد مخصص", "Custom")).font(.postText(size: 13.5, weight: now == nil ? .medium : .semibold)).foregroundStyle(now == nil ? ink.lab : ink.strong).lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12).frame(width: 220, height: 34)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(ink.fill))
            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(ink.edge, lineWidth: 1))
        }
    }

    // MARK: التبويبات

    private func tabs(_ n: Int) -> some View {
        Group {
            if width == .compact {
                ScrollViewReader { p in
                    ScrollView(.horizontal, showsIndicators: false) { row(n, wide: false).padding(.horizontal, 10) }
                        .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
                        .onChange(of: tab) { _, t in withAnimation(Motion.morph) { p.scrollTo(t, anchor: .center) } }
                }
            }
            else { row(n, wide: true).padding(.horizontal, 14) }
        }
        .frame(height: 46)
    }

    private func row(_ n: Int, wide: Bool) -> some View {
        HStack(spacing: 4) {
            item(.sel, "boxtick", L("البطائق المحددة", "Selected cards"), wide, n: n).id(Tab.sel)
            item(.qs, "x-qs", L("الأسئلة", "Questions"), wide).id(Tab.qs)
            item(.ans, "eye", L("الأجوبة", "Answers"), wide).id(Tab.ans)
            item(.time, "clock", L("المؤقت", "Timer"), wide, flag: $o.timed).id(Tab.time)
            // «السجل» مفتاحٌ لا تبويب
            item(nil, "x-bars", L("السجل", "Record"), wide, flag: $o.record)
        }
    }

    private func item(_ t: Tab?, _ g: String, _ name: String, _ wide: Bool, n: Int? = nil, flag: Binding<Bool>? = nil) -> some View {
        let on = t == tab
        let dim = flag.map { !$0.wrappedValue } ?? false
        return HStack(spacing: 8) {
            HStack(spacing: 6) {
                GlyphIcon(g, size: 17)
                Text(name).font(.postText(size: 13, weight: .semibold)).lineLimit(1).fixedSize()
                if let n { Text(verbatim: "(\(n))").font(.postText(size: 13, weight: .bold)).monospacedDigit().lineLimit(1).fixedSize() }
            }
            .foregroundStyle(on ? ink.gold : ink.lab)
            if let flag { MiniSwitch(on: flag) }
        }
        .opacity(dim ? 0.5 : 1)
        .padding(.horizontal, 11).frame(height: 46).frame(maxWidth: wide ? .infinity : nil)
        .overlay(alignment: .bottom) { if on { Capsule().fill(ink.gold).frame(height: 2).padding(.horizontal, 8) } }
        .contentShape(Rectangle())
        .onTapGesture { withAnimation(Motion.morph) { if let t { tab = t } else { o.record.toggle() } } }
        .accessibilityElement(children: .combine).accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }

    // MARK: البطائق المحددة

    private func selection(_ units: [ExamUnit], _ mine: [ExamUnit]) -> some View {
        VStack(spacing: 14) {
            FlowLayout(spacing: 7) {
                chip(.all, L("الكل", "All"))
                chip(.sel, L("بناء على التحديد", "Based on selection"))
                chip(.new, L("ما لم أذاكره", "Not studied yet"))
                chip(.wrong, L("ما أخطأت فيه", "Got wrong"), o.wrongTimes, [1, 2, 3, 4, 5]) { L("\($0) مرة", "\($0)×") }
                chip(.old, L("ما مر على اختباري به", "Not tested lately"), o.oldDays, [3, 7, 10, 30]) { L("\($0) يوم", "\($0) days") }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                ForEach(ExamItem.Kind.allCases, id: \.self) { k in
                    cell(k, mine.filter { $0.item.kind == k }.count, units.filter { $0.item.kind == k }.count)
                }
            }
        }
    }

    private func chip(_ s: ExamSettings.Scope, _ t: String, _ value: Int = 0, _ subs: [Int] = [], _ name: @escaping (Int) -> String = { "\($0)" }) -> some View {
        let n = count(s), on = o.scope == s
        return HStack(spacing: 6) {
            Text(t).font(.postText(size: 13, weight: .semibold))
            if !subs.isEmpty {
                Menu {
                    ForEach(subs, id: \.self) { v in
                        Button { withAnimation(Motion.micro) { limit(s, v) } } label: {
                            let t = "\(name(v)) (\(count(s, with: v)))"
                            if v == value { Label(t, systemImage: "checkmark") } else { Text(verbatim: t) }
                        }
                    }
                    Divider()
                    Button(subs.contains(value) ? L("مخصص…", "Custom…") : L("مخصص: \(name(value))", "Custom: \(name(value))")) { text = "\(value)"; custom = s }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "chevron.down").font(.system(size: 8, weight: .bold))
                        Text(name(value)).font(.postText(size: 13, weight: .bold))
                    }
                    .foregroundStyle(on ? ink.gold : ink.lab)
                    .padding(.horizontal, 7).frame(height: 26).background(Capsule().fill(ink.soft)).contentShape(Capsule())
                }
            }
            Text(verbatim: "(\(n))").font(.postText(size: 12.5, weight: .bold)).monospacedDigit().foregroundStyle(on ? ink.gold : ink.lab)
        }
        .foregroundStyle(on ? ink.gold : ink.text)
        .opacity(n == 0 ? 0.45 : 1)
        .padding(.horizontal, 13).frame(height: 36)
        .background(Capsule().fill(on ? ink.gold.opacity(0.15) : .clear))
        .overlay(Capsule().strokeBorder(on ? ink.gold : ink.edge, lineWidth: 1))
        .contentShape(Capsule())
        .onTapGesture { withAnimation(Motion.micro) { choose(s) } }
        .accessibilityElement(children: .combine).accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }

    /// الرقمُ والعلامةُ في الأعلى، والاسمُ وعددُه الكلّيّ في الأسفل
    private func cell(_ k: ExamItem.Kind, _ n: Int, _ all: Int) -> some View {
        let on = all > 0 && !o.off.contains(k.rawValue)
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        return VStack(spacing: 0) {
            HStack(spacing: 11) {
                RoundedRectangle(cornerRadius: 7, style: .continuous).fill(on ? ink.kind : .clear)
                    .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(on ? .clear : ink.edge, lineWidth: 1.5))
                    .overlay { if on { CheckMark().stroke(ink.onGold, style: StrokeStyle(lineWidth: 2.4, lineCap: .round, lineJoin: .round)).environment(\.layoutDirection, .leftToRight) } }
                    .frame(width: 27, height: 27)
                Text(verbatim: "\(n)").font(.display(size: 38, weight: .bold)).foregroundStyle(on ? ink.kind : ink.lab).contentTransition(.numericText())
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 14).frame(maxHeight: .infinity)
            HStack(spacing: 8) {
                GlyphIcon(k.glyph, size: 24).foregroundStyle(on ? ink.kind : ink.lab)
                (Text(k.title).font(.display(size: 17.5, weight: .bold)).foregroundStyle(on ? ink.strong : ink.lab)
                    + Text(verbatim: " (\(all))").font(.display(size: 16, weight: .bold)).foregroundStyle(ink.lab))
                    .lineLimit(1).minimumScaleFactor(0.8)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12).frame(height: 46)
            .background(ink.kind.opacity(on ? 0.1 : 0.04))
        }
        .frame(height: 142)
        .clipShape(shape)
        .overlay(shape.strokeBorder(on ? ink.kind.opacity(0.6) : ink.line, lineWidth: 1.5))
        .opacity(all == 0 ? 0.42 : on ? 1 : 0.52)
        .contentShape(shape)
        .onTapGesture {
            guard all > 0 else { return }
            withAnimation(Motion.micro) { if o.off.contains(k.rawValue) { o.off.remove(k.rawValue) } else { o.off.insert(k.rawValue) } }
        }
        .accessibilityElement(children: .combine).accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }

    // MARK: الأسئلة

    private var questions: some View {
        let plain = L("مرتبة كما هي", "As is"), rnd = L("عشوائية", "Random")
        return VStack(alignment: .leading, spacing: 9) {
            title(L("طريقة عرض الأسئلة", "How questions show"))
            Segments([], [(false, L("مفردة", "One by one")), (true, L("سوية في صفحة", "Together on a page"))], $o.together)
            line
            title(L("ظهور الأسئلة", "What shows"))
            Segments([.glyph("k-q")], [(true, L("مع الخيارات", "With choices")), (false, L("بدون الخيارات", "Without choices"))], $o.withOptions)
            Segments([.glyph("k-c")], [(.front, L("الوجه هو السؤال", "Front asks")), (.back, L("الظهر هو السؤال", "Back asks")), (.mix, L("مرة الوجه ومرة الظهر", "Alternate")), (.both, L("الوجه والظهر كلاهما", "Both sides"))], $o.side)
            line
            title(L("الترتيب", "Order"))
            Segments([.text(L("ترتيب الأسئلة", "Questions"))], [(false, plain), (true, rnd)], $o.random)
            Segments([.text(L("ترتيب خيارات", "Choices of")), .glyph("k-q")], [(false, plain), (true, rnd)], $o.randomOptions, off: !o.withOptions)
            ForEach([ExamItem.Kind.c, .cloze, .io], id: \.self) { k in
                Segments([.text(L("أسئلة", "Linked")), .glyph(k.glyph), .text(L("المترابطة", "ones"))], [(false, L("بعيدة عن بعضها", "Far apart")), (true, L("وراء بعض", "In a row"))],
                         Binding(get: { o.near.contains(k.rawValue) }, set: { if $0 { o.near.insert(k.rawValue) } else { o.near.remove(k.rawValue) } }), off: k == .c && o.side != .both)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func title(_ t: String) -> some View { Text(t).font(.postText(size: 13.5, weight: .bold)).foregroundStyle(ink.gold).padding(.bottom, 2) }
    private var line: some View { ink.line.frame(height: 1).padding(.top, 8).padding(.bottom, 5) }

    // MARK: الأجوبة · المؤقّت

    private var answers: some View {
        VStack(alignment: .leading, spacing: 9) {
            // و«سويّة» لا طابورَ فيها يُعاد إليه
            Segments([.text(L("ما أخطأت فيه يعاد عليك", "Mistakes come back"))], [(true, L("نعم", "Yes")), (false, L("لا", "No"))], $o.repeatWrong, off: o.together)
            Segments([.text(L("يظهر بعد", "After"))], [1, 2, 3, 5].map { n in (n, L("\(n) بطاقة", "\(n) cards")) } + [(0, L("بأبعد مجال", "As far as possible"))], $o.repeatAfter, off: !o.repeatWrong || o.together)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var timer: some View {
        let per = o.timed && o.perQuestion
        return VStack(alignment: .leading, spacing: 9) {
            Segments(head: [.text(L("طريقة الوقت", "Clock"))], options: [(true, L("لكل سؤال", "Per question")), (false, L("للاختبار كله", "Whole test"))], pick: o.timed ? o.perQuestion : nil, off: !o.timed, set: { o.perQuestion = $0 }) { EmptyView() }
            if per {
                Segments(head: [.text(L("الوقت لكل سؤال", "Each question"))], options: [15, 30, 45, 60].map { ($0, "\($0)") }, pick: o.seconds, set: { o.seconds = $0 }) { NumberBox(unit: L("ثانية", "seconds"), range: 1...600, value: $o.seconds) }
            } else {
                Segments(head: [.text(L("وقت الاختبار", "Test time"))], options: [10, 20, 30, 45].map { ($0, "\($0)") }, pick: o.minutes, off: !o.timed, set: { o.minutes = $0 }) { NumberBox(unit: L("دقيقة", "minutes"), range: 1...300, value: $o.minutes) }
            }
            Segments([.text(L("يقف الوقت عند إظهار الإجابة", "Pause while the answer shows"))], [(true, L("نعم", "Yes")), (false, L("لا", "No"))], $o.pauseOnAnswer, off: !o.timed || per)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
