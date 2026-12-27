import SwiftUI

/// ما يختاره القارئُ في نافذة «اختبر نفسك» — يبقى كما تركه
struct ExamSettings: Codable, Hashable {
    enum Scope: String, Codable, CaseIterable { case all, sel, new, wrong, old }
    enum Side: String, Codable, CaseIterable { case front, back, mixed, both }

    var scope: Scope = .sel
    /// ما أخطأتَ فيه كم مرّة، وما مرّ على اختبارك به كم يومًا
    var wrongTimes = 1
    var oldDays = 7
    /// أنواعٌ أُطفئت
    var off: Set<String> = []
    // الأسئلة
    var together = false
    var withOptions = true
    var side: Side = .front
    var random = false
    var randomOptions = false
    // الأجوبة
    var repeatWrong = true
    /// ‎0‎: بأبعد مجال
    var repeatAfter = 3
    // المؤقّت
    var timed = false
    var perQuestion = true
    var seconds = 45
    var minutes = 20
    var pauseOnAnswer = true
    var record = true

    static func load() -> ExamSettings { LocalPrefs.get("maydan.exam", as: ExamSettings.self) ?? ExamSettings() }
    func save() { LocalPrefs.set("maydan.exam", self) }
}

/// بندٌ يُختبر به: سؤالٌ بخيارات، أو بطاقةٌ بوجهين، أو فراغٌ، أو صورةٌ أُخفي بعضها
struct ExamItem: Identifiable, Hashable {
    enum Kind: String, CaseIterable { case q, c, cloze, io
        var glyph: String { self == .q ? "k-q" : self == .c ? "k-c" : self == .cloze ? "k-cloze" : "k-io" }
        var title: String {
            switch self {
            case .q: return L("متعدد", "Choice")
            case .c: return L("وجهين", "Two-sided")
            case .cloze: return L("فراغ", "Cloze")
            case .io: return L("إخفاء", "Occlusion")
            }
        }
    }
    let id: String
    let record: String
    let kind: Kind
    let front: String
    let back: String
    let options: [String]
    let correct: Int?
    let note: String?

    init?(_ n: PackNode) {
        switch n {
        case .question(let q):
            id = q.id; record = q.recordID; front = q.stem; options = q.options; correct = q.correct; note = q.explanation
            back = q.options.isEmpty ? q.optionsHTML : ""
            kind = q.type == .cloze ? .cloze : q.type == .io ? .io : .q
        case .card(let c):
            id = c.id; record = c.recordID; front = c.front; back = c.back; options = []; correct = nil; note = nil
            kind = c.type == .cloze ? .cloze : c.type == .io ? .io : .c
        default: return nil
        }
    }
    var choice: Bool { !options.isEmpty }
}

struct ExamLaunch: Identifiable {
    let id = UUID()
    let title: String
    let all: [ExamItem]
    let selected: [ExamItem]
    /// إعادةُ الخطأ أو إعادةُ اختبارٍ سابق: يبدأ حالًا بلا إعداد
    var direct = false
}

// MARK: - النافذة

struct ExamWindow: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    let launch: ExamLaunch
    let community: Community
    let code: String
    let postID: String

    enum Tab: CaseIterable { case sel, qs, ans, time, log }
    @State private var o = ExamSettings.load()
    @State private var tab: Tab = .sel
    @State private var run: ExamRun?
    @State private var naming = false
    @State private var presetName = ""
    @State private var presets: [Preset] = LocalPrefs.get("maydan.presets", as: [Preset].self) ?? []
    struct Preset: Codable, Hashable, Identifiable { var id: String; var name: String; var settings: ExamSettings }

    private var study: StudyStore { model.study(community) }

    var body: some View {
        VStack(spacing: 0) {
            if let run {
                ExamSession(run: run, community: community, close: { dismiss() }) { again in
                    withAnimation(Motion.morph) { self.run = again }
                }
                .id(run.id)
                .transition(.opacity)
            } else {
                setup.transition(.opacity)
            }
        }
        .background(ExamInk(theme.isDark).field.ignoresSafeArea())
        .onAppear { if launch.direct, run == nil { run = make(launch.selected) } }
        .onChange(of: o) { _, n in n.save() }
        .alert(L("احفظ الحال إعدادًا لي", "Save as my preset"), isPresented: $naming) {
            TextField(L("اسم الإعداد", "Preset name"), text: $presetName)
            Button(L("حفظ", "Save")) {
                let n = presetName.trimmingCharacters(in: .whitespaces)
                if !n.isEmpty { presets.append(Preset(id: UUID().uuidString, name: n, settings: o)); LocalPrefs.set("maydan.presets", presets) }
                presetName = ""
            }
            Button(L("إلغاء", "Cancel"), role: .cancel) { presetName = "" }
        }
    }

    // MARK: ما يدخل في الاختبار

    private func scoped(_ s: ExamSettings.Scope) -> [ExamItem] {
        switch s {
        case .all: return launch.all
        case .sel: return launch.selected
        case .new: return launch.selected.filter { study.record($0.record).isNew }
        case .wrong: return launch.selected.filter { study.record($0.record).no >= o.wrongTimes }
        case .old:
            let edge = Date().addingTimeInterval(-Double(o.oldDays) * 86_400)
            return launch.selected.filter { let r = study.record($0.record); return !r.isNew && (r.seen ?? .distantPast) <= edge }
        }
    }

    private var pool: [ExamItem] { scoped(o.scope).filter { !o.off.contains($0.kind.rawValue) } }

    private func make(_ xs: [ExamItem]) -> ExamRun {
        ExamRun(title: launch.title, items: o.random ? xs.shuffled() : xs, settings: o, code: code, postID: postID)
    }

    // MARK: الإعداد

    private var setup: some View {
        let ink = ExamInk(theme.isDark)
        return VStack(spacing: 0) {
            VStack(spacing: 0) {
                HStack {
                    Button { dismiss() } label: { Image(systemName: "xmark").font(.system(size: 14, weight: .bold)).foregroundStyle(ink.text).frame(width: 44, height: 44).contentShape(Rectangle()) }
                        .buttonStyle(.plain).accessibilityLabel(L("إغلاق", "Close"))
                    Spacer()
                    presetMenu
                    Spacer()
                    Color.clear.frame(width: 44, height: 44)
                }
                .padding(.horizontal, 8).padding(.top, 6)
                tabs
            }
            .background(ink.bar)
            .overlay(alignment: .bottom) { ink.line.frame(height: 1) }
            ScrollView {
                Group {
                    switch tab {
                    case .sel: SelTab(o: $o, count: { scoped($0).count }, kinds: Dictionary(grouping: scoped(o.scope), by: \.kind).mapValues(\.count))
                    case .qs: questionsTab
                    case .ans: answersTab
                    case .time, .log: timeTab
                    }
                }
                .padding(16)
                .frame(maxWidth: 780)
                .frame(maxWidth: .infinity)
            }
            HStack {
                let n = pool.count
                Button {
                    guard n > 0 else { return }
                    withAnimation(Motion.morph) { run = make(pool) }
                } label: {
                    HStack(spacing: 9) {
                        Text(L("ابدأ", "Start")).font(.display(size: 17, weight: .bold))
                        Text(verbatim: "\(n)").font(.postText(size: 13, weight: .bold)).monospacedDigit().opacity(0.7)
                    }
                    .foregroundStyle(ink.onGold)
                    .frame(width: 180, height: 46)
                    .background(Capsule().fill(ink.gold))
                }
                .buttonStyle(PressScale()).disabled(n == 0).opacity(n == 0 ? 0.4 : 1)
            }
            .frame(maxWidth: .infinity).padding(.vertical, 10)
            .background(ink.bar.ignoresSafeArea(edges: .bottom))
            .overlay(alignment: .top) { ink.line.frame(height: 1) }
        }
    }

    private var presetMenu: some View {
        let ink = ExamInk(theme.isDark)
        let now = presets.first { $0.settings == o }
        return Menu {
            ForEach(presets) { p in Button { withAnimation(Motion.micro) { o = p.settings } } label: { Label(p.name, systemImage: p.settings == o ? "checkmark" : "slider.horizontal.3") } }
            if !presets.isEmpty { Divider() }
            Button { naming = true } label: { Label(L("احفظ الحال إعدادًا لي", "Save as my preset"), systemImage: "plus") }
            if let now {
                Button(role: .destructive) { presets.removeAll { $0.id == now.id }; LocalPrefs.set("maydan.presets", presets) } label: { Label(L("احذف «\(now.name)»", "Delete “\(now.name)”"), systemImage: "trash") }
            }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "chevron.down").font(.system(size: 10, weight: .bold))
                Text(now?.name ?? L("إعداد مخصص", "Custom")).font(.postText(size: 13.5, weight: .bold))
            }
            .foregroundStyle(ink.text).padding(.horizontal, 18).frame(height: 32)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(ink.soft))
            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(ink.line, lineWidth: 1))
        }
    }

    private var tabs: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 4) {
                tabButton(.sel, "boxtick", L("البطائق المحددة (\(pool.count))", "Selected (\(pool.count))"))
                tabButton(.qs, "cards", L("الأسئلة", "Questions"))
                tabButton(.ans, "eye", L("الأجوبة", "Answers"))
                tabButton(.time, "clock", L("المؤقت", "Timer"), flag: $o.timed)
                tabButton(.log, "log", L("السجل", "Log"), flag: $o.record)
            }
            .padding(.horizontal, 10)
        }
        .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
        .frame(height: 46)
    }

    private func tabButton(_ t: Tab, _ g: String, _ name: String, flag: Binding<Bool>? = nil) -> some View {
        let ink = ExamInk(theme.isDark)
        // «السجل» مفتاحٌ لا تبويب
        let on = tab == t && t != .log
        let dim = flag.map { !$0.wrappedValue } ?? false
        return HStack(spacing: 8) {
            HStack(spacing: 6) {
                GlyphIcon(g, size: 15)
                Text(name).font(.postText(size: 13, weight: .bold)).lineLimit(1).fixedSize()
            }
            .foregroundStyle(on ? ink.gold : ink.text.opacity(dim ? 0.5 : 0.95))
            if let flag { MiniSwitch(on: flag) }
        }
        .padding(.horizontal, 12).frame(height: 46)
        .overlay(alignment: .bottom) { if on { Capsule().fill(ink.gold).frame(height: 2.5) } }
        .contentShape(Rectangle())
        .onTapGesture { withAnimation(Motion.morph) { if t == .log { o.record.toggle() } else { tab = t } } }
        .accessibilityElement(children: .combine).accessibilityAddTraits(.isButton)
    }

    // MARK: الأسئلة · الأجوبة · المؤقّت

    private var questionsTab: some View {
        VStack(alignment: .leading, spacing: 22) {
            section(L("طريقة عرض الأسئلة", "How questions show")) {
                Segments(nil, nil, [(false, L("مفردة", "One by one")), (true, L("سوية في صفحة", "All on one page"))], $o.together)
            }
            section(L("ظهور الأسئلة", "What shows")) {
                Segments("k-q", nil, [(true, L("مع الخيارات", "With options")), (false, L("بدون الخيارات", "No options"))], $o.withOptions)
                Segments("k-c", nil, [(.front, L("الوجه هو السؤال", "Front asks")), (.back, L("الظهر هو السؤال", "Back asks")), (.mixed, L("مرة الوجه ومرة الظهر", "Alternate")), (.both, L("كلاهما", "Both"))], $o.side)
            }
            section(L("الترتيب", "Order")) {
                Segments(nil, L("ترتيب الأسئلة", "Questions"), [(false, L("مرتبة كما هي", "As is")), (true, L("عشوائية", "Random"))], $o.random)
                Segments("k-q", L("ترتيب خيارات", "Options"), [(false, L("مرتبة كما هي", "As is")), (true, L("عشوائية", "Random"))], $o.randomOptions)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var answersTab: some View {
        VStack(alignment: .leading, spacing: 12) {
            Segments(nil, L("ما أخطأت فيه يعاد عليك", "Wrong ones come back"), [(true, L("نعم", "Yes")), (false, L("لا", "No"))], $o.repeatWrong)
            Segments(nil, L("يظهر بعد", "After"), [(1, L("1 بطاقة", "1")), (2, L("2 بطاقة", "2")), (3, L("3 بطاقة", "3")), (5, L("5 بطاقة", "5")), (0, L("بأبعد مجال", "As far as possible"))], $o.repeatAfter)
                .opacity(o.repeatWrong ? 1 : 0.4).disabled(!o.repeatWrong)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var timeTab: some View {
        VStack(alignment: .leading, spacing: 12) {
            Segments(nil, L("طريقة الوقت", "Clock"), [(true, L("لكل سؤال", "Per question")), (false, L("للاختبار كله", "Whole test"))], $o.perQuestion)
            if o.perQuestion {
                Segments(nil, L("وقت السؤال", "Each"), [(15, L("15 ث", "15 s")), (30, L("30 ث", "30 s")), (45, L("45 ث", "45 s")), (60, L("دقيقة", "1 min")), (120, L("دقيقتان", "2 min"))], $o.seconds)
            } else {
                Segments(nil, L("وقت الاختبار", "Total"), [(10, L("10 د", "10 min")), (20, L("20 د", "20 min")), (30, L("30 د", "30 min")), (45, L("45 د", "45 min")), (60, L("60 د", "60 min"))], $o.minutes)
            }
            Segments(nil, L("يقف الوقت عند إظهار الإجابة", "Pause while the answer shows"), [(true, L("نعم", "Yes")), (false, L("لا", "No"))], $o.pauseOnAnswer)
        }
        .opacity(o.timed ? 1 : 0.4)
        .disabled(!o.timed)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func section<C: View>(_ t: String, @ViewBuilder _ c: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(t).font(.postText(size: 13, weight: .bold)).foregroundStyle(ExamInk(theme.isDark).gold)
            c()
        }
    }
}

/// ألوانُ نافذة الاختبار كما في الموقع
struct ExamInk {
    let dark: Bool
    init(_ d: Bool) { dark = d }
    var bar: Color { dark ? Color(hex: 0x13232a) : .white }
    var field: Color { dark ? Color(hex: 0x1c2e35) : Color(hex: 0xf2f6f7) }
    var soft: Color { dark ? Color.white.opacity(0.09) : Color(hex: 0x14233f).opacity(0.05) }
    var line: Color { dark ? Color.white.opacity(0.13) : Color(hex: 0x14233f).opacity(0.12) }
    var text: Color { dark ? Color(hex: 0xe6edf1) : Color(hex: 0x14233f) }
    var gold: Color { dark ? Color(hex: 0xe1c172) : Color(hex: 0xc79a3c) }
    var onGold: Color { Color(hex: 0x14202a) }
    var ok: Color { Color(hex: 0x4e9d57) }
    var no: Color { Color(hex: 0xc0455f) }
}

private struct MiniSwitch: View {
    @Environment(\.theme) private var theme
    @Binding var on: Bool
    var body: some View {
        let ink = ExamInk(theme.isDark)
        Capsule().fill(on ? ink.gold : ink.soft)
            .frame(width: 30, height: 17)
            .overlay(alignment: on ? .trailing : .leading) { Circle().fill(on ? ink.onGold : ink.text.opacity(0.5)).frame(width: 11, height: 11).padding(3) }
            .contentShape(Rectangle().inset(by: -10))
            .onTapGesture { withAnimation(Motion.micro) { on.toggle() } }
            .accessibilityElement().accessibilityAddTraits(.isButton).accessibilityValue(on ? L("مفعّل", "On") : L("مطفأ", "Off"))
    }
}

/// مقسومٌ بعنوانه: المختارُ ذهبيّ — ويلتفّ على سطرين إن ضاق العرض
private struct Segments<V: Hashable>: View {
    @Environment(\.theme) private var theme
    let glyph: String?
    let title: String?
    let options: [(V, String)]
    @Binding var pick: V
    init(_ g: String?, _ t: String?, _ o: [(V, String)], _ p: Binding<V>) { glyph = g; title = t; options = o; _pick = p }

    var body: some View {
        let ink = ExamInk(theme.isDark)
        FlowLayout(spacing: 4) {
            if glyph != nil || title != nil {
                HStack(spacing: 6) {
                    if let title { Text(title).font(.postText(size: 13, weight: .bold)) }
                    if let glyph { GlyphIcon(glyph, size: 16) }
                }
                .foregroundStyle(ink.text).padding(.horizontal, 10).frame(height: 32)
            }
            ForEach(options, id: \.0) { v, t in
                let on = v == pick
                Button { withAnimation(Motion.micro) { pick = v } } label: {
                    Text(t).font(.postText(size: 13, weight: .bold)).foregroundStyle(on ? ink.onGold : ink.text.opacity(0.85))
                        .padding(.horizontal, 13).frame(height: 32)
                        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(on ? ink.gold : .clear))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(ink.soft))
    }
}

/// «البطائق المحددة»: النطاقُ رقاقات، والأنواعُ أربعُ خاناتٍ بأعدادها
private struct SelTab: View {
    @Environment(\.theme) private var theme
    @Binding var o: ExamSettings
    let count: (ExamSettings.Scope) -> Int
    let kinds: [ExamItem.Kind: Int]

    var body: some View {
        VStack(spacing: 14) {
            FlowLayout(spacing: 7) {
                chip(.all, L("الكل", "All"))
                chip(.sel, L("بناء على التحديد", "Selected"))
                chip(.new, L("ما لم أذاكره", "Not studied"))
                chip(.wrong, L("ما أخطأت فيه", "Got wrong"), [1, 2, 3, 5], $o.wrongTimes) { L("\($0) مرة", "\($0)×") }
                chip(.old, L("ما مر على اختباري به", "Last tested"), [1, 3, 7, 14, 30], $o.oldDays) { L("\($0) يوم", "\($0) d") }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                ForEach(ExamItem.Kind.allCases, id: \.self) { k in cell(k) }
            }
        }
    }

    private func chip(_ s: ExamSettings.Scope, _ t: String, _ subs: [Int] = [], _ sub: Binding<Int>? = nil, _ name: @escaping (Int) -> String = { "\($0)" }) -> some View {
        let ink = ExamInk(theme.isDark)
        let n = count(s), on = o.scope == s
        return HStack(spacing: 6) {
            Text(t).font(.postText(size: 13, weight: .bold))
            if let sub {
                Menu {
                    Picker("", selection: sub) { ForEach(subs, id: \.self) { Text(name($0)).tag($0) } }
                } label: {
                    HStack(spacing: 3) { Text(name(sub.wrappedValue)).font(.postText(size: 12, weight: .bold)); Image(systemName: "chevron.down").font(.system(size: 7, weight: .bold)) }
                        .padding(.horizontal, 7).frame(height: 22).background(Capsule().fill(ink.soft))
                }
            }
            Text(verbatim: "(\(n))").font(.postText(size: 12.5, weight: .bold)).monospacedDigit().opacity(0.8)
        }
        .foregroundStyle(on ? ink.gold : ink.text.opacity(n == 0 ? 0.42 : 1))
        .padding(.horizontal, 13).frame(height: 34)
        .background(Capsule().fill(on ? ink.gold.opacity(0.16) : .clear))
        .overlay(Capsule().strokeBorder(on ? ink.gold : ink.line, lineWidth: 1.2))
        .contentShape(Capsule())
        .onTapGesture { withAnimation(Motion.micro) { o.scope = s } }
        .accessibilityElement(children: .combine).accessibilityAddTraits(.isButton)
    }

    private func cell(_ k: ExamItem.Kind) -> some View {
        let ink = ExamInk(theme.isDark)
        let n = kinds[k] ?? 0, on = n > 0 && !o.off.contains(k.rawValue)
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        return VStack(spacing: 0) {
            HStack(spacing: 12) {
                RoundedRectangle(cornerRadius: 7, style: .continuous).fill(on ? ink.text : .clear)
                    .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(on ? .clear : ink.line, lineWidth: 1.4))
                    .overlay { if on { CheckMark().stroke(ink.bar, style: StrokeStyle(lineWidth: 2.4, lineCap: .round, lineJoin: .round)).environment(\.layoutDirection, .leftToRight) } }
                    .frame(width: 25, height: 25)
                Text(verbatim: "\(n)").font(.display(size: 34, weight: .bold)).foregroundStyle(ink.text)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 14).frame(maxHeight: .infinity)
            HStack(spacing: 8) {
                GlyphIcon(k.glyph, size: 21)
                Text(k.title).font(.display(size: 16, weight: .bold))
                Spacer(minLength: 0)
            }
            .foregroundStyle(ink.text)
            .padding(.horizontal, 14).frame(height: 42)
            .background(on ? ink.soft : .clear)
        }
        .frame(height: 138)
        .opacity(on ? 1 : 0.42)
        .clipShape(shape)
        .overlay(shape.strokeBorder(on ? ink.text.opacity(0.7) : ink.line, lineWidth: 1.2))
        .contentShape(shape)
        .onTapGesture {
            guard n > 0 else { return }
            withAnimation(Motion.micro) { if o.off.contains(k.rawValue) { o.off.remove(k.rawValue) } else { o.off.insert(k.rawValue) } }
        }
        .accessibilityElement(children: .combine).accessibilityAddTraits(.isButton)
    }
}
