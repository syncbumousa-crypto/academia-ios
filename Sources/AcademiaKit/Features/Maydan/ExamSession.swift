import SwiftUI

/// الاختبارُ جاريًا: الترويسةُ خاليةٌ، وخيطُ الرحلة تحتها فمِسطرةُ التقريب فالسؤال، والأفعالُ قبّعاتُ مفاتيح في الذيل
struct ExamSession: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    @Environment(\.horizontalSizeClass) private var width
    let run: ExamRun
    let launch: ExamLaunch
    let community: Community
    let tune: (WritableKeyPath<ExamSettings, Bool>) -> Void
    let close: () -> Void
    let redo: () -> Void
    let again: () -> Void

    @State private var zoom: Double = LocalPrefs.get("maydan.examZoom", as: Double.self) ?? 1
    /// لغةُ السؤال (‎nil‎: كما كُتب) — تبقى كما تركتها
    @State private var tongue: String? = LocalPrefs.get("maydan.examTongue", as: String.self)
    @State private var gear = false
    @State private var fan = false
    @State private var digest = false
    @State private var talk = false
    @State private var comments: CommentsStore?
    @State private var leaving = false
    @State private var withRedo = false

    private var study: StudyStore { model.study(community) }
    private var ink: ExamInk { ExamInk(theme.isDark) }
    private var compact: Bool { width == .compact }
    /// انتهى امتحانُك في هذه البطاقة: يظهر خبرُها
    private var shown: Bool { run.current != nil && run.phase == .show }

    var body: some View {
        VStack(spacing: 0) {
            header
            switch run.stage {
            case .run where run.together:
                ruler
                ExamList(run: run, community: community, zoom: zoom, speech: speech)
            case .run:
                if run.settings.line { journey }
                ruler
                if let t = run.current { question(t) }
            case .review:
                if run.turns.isEmpty { note(L("أسئلة هذا الاختبار لم تعد في الرزمة.", "This test's questions are no longer in the pack.")) } else { ExamList(run: run, community: community, zoom: zoom, speech: speech) }
            case .done: result
            }
            footer
        }
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                if Task.isCancelled { return }
                withAnimation(Motion.morph) { run.tick(study) }
            }
        }
        .task {
            guard run.stage == .run, !run.together, comments == nil else { return }
            let s = CommentsStore(community: community, postID: launch.postID)
            comments = s
            await s.load()
        }
        .sheet(isPresented: $digest) { ExamDigest(units: run.turns.filter { !$0.redo }.map(\.unit)).themed(.community(community)) }
        .sheet(isPresented: $talk) {
            if let c = comments, let u = run.current?.unit { CommentsSheet(store: c, nid: u.item.id, title: HTMLText.plain(u.ask) ?? "").themed(.community(community)) }
        }
        .confirmationDialog(L("تخرج من الاختبار؟", "Leave the test?"), isPresented: $leaving, titleVisibility: .visible) {
            Button(L("أنه الاختبار واعرض النتيجة", "Finish and show the result")) { withAnimation(Motion.settle) { run.finish(study) } }
            Button(L("اخرج وأكمله بعدين", "Leave and finish later")) { close() }
        }
    }

    private func note(_ t: String) -> some View {
        Text(t).font(.postText(size: 14, weight: .medium)).foregroundStyle(ink.lab).multilineTextAlignment(.center).padding(24).frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: الترويسة

    private var header: some View {
        ZStack {
            if run.stage == .review {
                let s = run.record.score(whole: true)
                HStack(spacing: 8) { ScoreFill(score: s); ScoreBox(text: s.text, strong: true); ScoreBox(text: SiteDate.moment(run.record.ts)) }
            } else if shown, !launch.who.isEmpty {
                HStack(spacing: 6) {
                    Text(L("صاحبها", "By")).font(.postText(size: 12, weight: .medium)).foregroundStyle(ink.lab)
                    Text(launch.uid != nil && launch.uid == model.session.uid ? L("أنت", "You") : launch.who).font(.postText(size: 13, weight: .bold)).foregroundStyle(ink.strong).lineLimit(1)
                }
                .transition(.opacity)
            }
            HStack {
                Button { if run.stage == .run, !run.answers.isEmpty { leaving = true } else { close() } } label: {
                    Image(systemName: "xmark").font(.system(size: 14, weight: .bold)).foregroundStyle(ink.lab).frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityLabel(L("إغلاق", "Close"))
                Spacer()
                if compact, run.clockShows { ExamDial(left: run.left).padding(.trailing, 6) }
                else if let u = run.current?.unit, !run.together {
                    let (a, b) = answered(u)
                    AnswerPile(count: a + b, open: shown).padding(.trailing, 8)
                }
            }
        }
        .padding(.horizontal, 8).frame(height: 52)
        .background(ink.bar)
        .overlay(alignment: .bottom) { ink.line.frame(height: 1) }
        .animation(.easeOut(duration: 0.32), value: shown)
    }

    /// خيطُ الرحلة: طرفُه أوّلُ سؤال، ويمتلئ بما قطعت، وفي وسطه موضعُك
    private var journey: some View {
        let n = run.turns.count, done = min(n, run.index + (run.verdict != nil ? 1 : 0))
        return ZStack {
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(ink.line)
                    Capsule().fill(ink.gold).frame(width: g.size.width * CGFloat(done) / CGFloat(max(1, n)))
                }
                .frame(height: 2).frame(maxHeight: .infinity)
            }
            if run.settings.count {
                Text(verbatim: "\(min(n, run.index + 1))/\(n)").font(.postText(size: 12, weight: .bold)).monospacedDigit().foregroundStyle(ink.lab)
                    .environment(\.layoutDirection, .leftToRight)
                    .padding(.horizontal, 9).background(ink.field)
            }
        }
        .frame(height: 18).padding(.horizontal, 16).padding(.top, 5)
        .accessibilityElement(children: .ignore).accessibilityLabel(L("السؤال \(run.index + 1) من \(n)", "Question \(run.index + 1) of \(n)"))
    }

    private var speech: ExamSpeech { ExamSpeech(to: tongue, source: .post(launch.postID), community: community) }

    private var ruler: some View {
        HStack(spacing: 14) {
            HStack(spacing: 2) {
                step("minus", L("تصغير", "Smaller"), -0.1)
                Button { set(1) } label: { Text(verbatim: "\(Int((zoom * 100).rounded()))%").font(.postText(size: 12, weight: .bold)).monospacedDigit().frame(width: 42, height: 32).contentShape(Rectangle()) }
                step("plus", L("تكبير", "Bigger"), 0.1)
            }
            .buttonStyle(.plain).foregroundStyle(ink.lab)
            .environment(\.layoutDirection, .rightToLeft)
            tongues
        }
        .padding(.top, 2)
    }

    /// ع / EN: لغتاك، والمضاءةُ لغةُ ما أمامك
    private var tongues: some View {
        let here = tongue ?? run.current?.unit.item.tongue
        return HStack(spacing: 0) {
            ForEach(Langs.mine, id: \.self) { c in
                let on = here == c
                Button { speak(c == run.current?.unit.item.tongue ? nil : c) } label: {
                    Text(Langs.of(c)?.short ?? c).font(.postText(size: 12.5, weight: .bold)).foregroundStyle(on ? .white : ink.lab)
                        .frame(minWidth: 38).frame(height: 26).background(on ? Color(hex: 0x2c5e65) : .clear).contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityLabel(Langs.name(c)).accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .clipShape(Capsule()).overlay(Capsule().strokeBorder(ink.line, lineWidth: 1))
        .accessibilityElement(children: .contain).accessibilityLabel(L("لغة السؤال", "Question language"))
    }
    private func speak(_ c: String?) {
        Translator.shared.retry()
        withAnimation(Motion.morph) { tongue = c }
        LocalPrefs.set("maydan.examTongue", c)
    }
    private func step(_ g: String, _ t: String, _ d: Double) -> some View {
        Button { set(zoom + d) } label: { Image(systemName: g).font(.system(size: 11, weight: .bold)).frame(width: 36, height: 32).contentShape(Rectangle()) }.accessibilityLabel(t)
    }
    private func set(_ z: Double) {
        withAnimation(Motion.micro) { zoom = min(2, max(0.7, (z * 10).rounded() / 10)) }
        LocalPrefs.set("maydan.examZoom", zoom)
    }

    // MARK: السؤال

    private func question(_ t: ExamRun.Turn) -> some View {
        let s = speech.say(t.unit)
        return GeometryReader { g in
            ScrollView {
                VStack(spacing: 14) {
                    ExamBlock(unit: s.unit, order: t.order, phase: run.phase, pick: run.pick, choices: run.settings.withOptions, zoom: zoom,
                              share: run.phase == .show ? share(t.unit) : [:]) { i in
                        withAnimation(Motion.morph) { run.choose(i, study) }
                    }
                    if let l = s.from { MachineMark(from: l) { speak(nil) } }
                }
                .padding(.horizontal, 18).padding(.vertical, 18)
                .frame(maxWidth: 700)
                .frame(maxWidth: .infinity, minHeight: g.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .id(t.id)
        .transition(.opacity)
        // الثلاثةُ التالية تُطلب ترجمتُها الآن: فلا يُنتظر بين سؤالٍ وسؤال
        .task(id: "\(tongue ?? "")\(run.index)") { for u in run.turns.dropFirst(run.index + 1).prefix(3) { _ = speech.say(u.unit) } }
    }

    /// توزيعُ الأجوبة على الخيارات: نِسبٌ تُجمع مئةً بالضبط (أكبرُ البواقي)
    private func share(_ u: ExamUnit) -> [Int: Int] {
        var n: [Int: Int] = [:]
        for (k, v) in u.item.polled?.options ?? [:] { if let i = Int(k) { n[i, default: 0] += v } }
        for (k, v) in study.picks[u.cid] ?? [:] { if let i = Int(k) { n[i, default: 0] += v } }
        let total = n.values.reduce(0, +)
        guard total > 0 else { return [:] }
        var out: [Int: Int] = [:]
        for i in u.item.options.indices { out[i] = (n[i] ?? 0) * 100 / total }
        var rest = 100 - out.values.reduce(0, +)
        func more(_ i: Int) -> Int { (n[i] ?? 0) * 100 % total }
        for i in u.item.options.indices.sorted(by: { more($0) != more($1) ? more($0) > more($1) : $0 < $1 }) where rest > 0 { out[i, default: 0] += 1; rest -= 1 }
        return out
    }

    // MARK: الذيل

    @ViewBuilder private var footer: some View {
        switch run.stage {
        case .done:
            if !run.missed.isEmpty { bar { outline(L("أعد الخطأ", "Redo mistakes"), gold: false, redo) } }
        case .review:
            if !run.turns.isEmpty { bar { outline(L("أعد الاختبار", "Take it again"), gold: true, again) } }
        case .run where run.together:
            bar {
                ZStack {
                    HStack(spacing: 14) {
                        Text(L("أجبت \(run.judged) من \(run.turns.count)", "Answered \(run.judged) of \(run.turns.count)")).font(.postText(size: 13.5, weight: .medium)).monospacedDigit().foregroundStyle(ink.lab).lineLimit(1)
                        outline(L("أنه الاختبار", "Finish"), gold: run.judged == run.turns.count) { withAnimation(Motion.settle) { run.finish(study) } }
                    }
                    .frame(maxWidth: .infinity, alignment: compact ? .trailing : .center)
                    HStack(spacing: 4) { cog; sum; if !compact, run.clockShows { ExamDial(left: run.left) }; Spacer() }
                }
            }
        case .run:
            bar {
                if compact {
                    VStack(spacing: 4) {
                        actions.frame(maxWidth: .infinity)
                        HStack(spacing: 6) { corner; Spacer(); if shown { facts } }.frame(height: 34)
                    }
                } else {
                    ZStack {
                        actions.frame(maxWidth: .infinity)
                        HStack(spacing: 6) { corner; if run.clockShows { ExamDial(left: run.left).padding(.leading, 6) }; Spacer(); if shown { facts } }
                    }
                }
            }
        }
    }

    private func bar<C: View>(@ViewBuilder _ c: () -> C) -> some View {
        c()
            .padding(.horizontal, 14).padding(.vertical, 8).frame(maxWidth: .infinity, minHeight: 58)
            .background(ink.bar.ignoresSafeArea(edges: .bottom))
            .overlay(alignment: .top) { edge }
    }

    /// حدُّ الذيل نفسُه ينحسر مع الوقت: يُحسّ ولا يُقرأ
    private var edge: some View {
        ZStack(alignment: .leading) {
            ink.line.frame(height: 1)
            if run.clockShows {
                GeometryReader { g in
                    Rectangle().fill(run.left <= 10 ? ink.no : ink.dialInk.opacity(0.45))
                        .frame(width: g.size.width * CGFloat(run.left) / CGFloat(max(1, run.total)), height: 2)
                        .animation(.linear(duration: 1), value: run.left)
                }
                .frame(height: 2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func outline(_ t: String, gold: Bool, _ act: @escaping () -> Void) -> some View {
        Button(action: act) {
            Text(t).font(.postText(size: 14, weight: .bold)).foregroundStyle(gold ? Color(hex: 0x14233f) : ink.text).lineLimit(1)
                .padding(.horizontal, 22).frame(height: 40)
                .background(Capsule().fill(gold ? ink.gold : .clear))
                .overlay(Capsule().strokeBorder(gold ? .clear : ink.edge, lineWidth: 1.4))
                .contentShape(Capsule())
        }
        .buttonStyle(PressScale())
    }

    /// موضعٌ واحدٌ في كلّ طور: أظهر الخيارات ← أظهر الجواب ← أصبت/أخطأت ← التالي
    @ViewBuilder private var actions: some View {
        if let t = run.current {
            if run.verdict != nil { cap(L("التالي", "Next")) { run.advance(study) } }
            else if run.phase != .show {
                cap(t.unit.item.kind == .q && run.phase == .ask && !run.settings.withOptions ? L("أظهر الخيارات", "Show choices") : L("أظهر الجواب", "Show answer")) { run.reveal(study) }
            } else {
                HStack(spacing: compact ? 16 : 26) {
                    KeyCap(sign: "+", title: L("أصبت", "Right"), tint: ink.ok) { withAnimation(Motion.morph) { run.mark(true, study) } }.keyboardShortcut("=", modifiers: [])
                    KeyCap(sign: "−", title: L("أخطأت", "Wrong"), tint: ink.no) { withAnimation(Motion.morph) { run.mark(false, study) } }.keyboardShortcut("-", modifiers: [])
                }
            }
        }
    }
    private func cap(_ t: String, _ act: @escaping () -> Void) -> some View {
        KeyCap(sign: "↵", word: compact ? nil : "Enter", title: t) { withAnimation(Motion.morph) { act() } }.keyboardShortcut(.return, modifiers: [])
    }

    // MARK: الركن: ترسٌ وملخّصٌ وعلم

    private func tool(_ g: String, _ t: String, _ c: Color, _ act: @escaping () -> Void) -> some View {
        Button(action: act) { GlyphIcon(g, size: 21).foregroundStyle(c).frame(width: 36, height: 36).contentShape(Rectangle()) }.buttonStyle(PressScale()).accessibilityLabel(t)
    }
    private var cog: some View {
        tool("gear", L("إعدادات", "Settings"), gear ? ink.gold : ink.lab) { gear = true }
            .popover(isPresented: $gear) { GearSheet(settings: run.settings, tune: tune).presentationCompactAdaptation(.popover) }
    }
    private var sum: some View { tool("x-sum", L("ملخص ما تُختبر فيه", "Summary of what's tested"), ink.lab) { digest = true } }

    @ViewBuilder private var corner: some View {
        cog
        sum
        if shown, let c = run.current?.unit.cid {
            let f = study.flags[c] ?? 0
            tool(f > 0 ? "x-flagon" : "x-flag", f > 0 ? ExamInk.flagName(f) : L("علم السؤال", "Question flag"), f > 0 ? ink.flag(f) : ink.lab) { fan = true }
                .popover(isPresented: $fan) {
                    HStack(spacing: 0) {
                        ForEach(1...ExamInk.flags, id: \.self) { i in
                            Button { withAnimation(Motion.micro) { study.flag(c, i) }; fan = false } label: {
                                GlyphIcon(f == i ? "x-flagon" : "x-flag", size: 22).foregroundStyle(ink.flag(i).opacity(f == i ? 1 : 0.5)).frame(width: 38, height: 44).contentShape(Rectangle())
                            }
                            .buttonStyle(.plain).accessibilityLabel(ExamInk.flagName(i)).accessibilityAddTraits(f == i ? .isSelected : [])
                        }
                    }
                    .padding(.horizontal, 8).background(ink.field).presentationCompactAdaptation(.popover)
                }
                .transition(.opacity)
        }
    }

    private func answered(_ u: ExamUnit) -> (Int, Int) {
        let r = study.record(u.cid)
        return ((u.item.polled?.ok ?? 0) + r.ok, (u.item.polled?.no ?? 0) + r.no)
    }
    /// خبرُ البطاقة: من حفظها ومن رآها وما قيل فيها، ثمّ من أصابها ومن أخطأها. وضغطُه يفتح تعليقاتها
    @ViewBuilder private var facts: some View {
        if let u = run.current?.unit {
            let (a, b) = answered(u), n = comments?.count(u.item.id) ?? 0
            Button { talk = true } label: {
                Group {
                    if compact { HStack(spacing: 9) { fact("save", 0); fact("eye", 0); fact("talk", n); fact("ans-ok", a, ink.ok); fact("ans-no", b, ink.no) } }
                    else {
                        VStack(spacing: 1) {
                            HStack(spacing: 12) { fact("save", 0); fact("eye", 0); fact("talk", n) }
                            HStack(spacing: 12) { fact("ans-ok", a, ink.ok); fact("ans-no", b, ink.no) }
                        }
                    }
                }
                .frame(minHeight: 36).contentShape(Rectangle())
            }
            .buttonStyle(PressScale())
            .accessibilityLabel(L("التعليقات \(n)، أصابها \(a)، أخطأها \(b)", "\(n) comments, \(a) right, \(b) wrong"))
            .transition(.opacity)
        }
    }
    private func fact(_ g: String, _ n: Int, _ c: Color? = nil) -> some View {
        HStack(spacing: 3) { GlyphIcon(g, size: 15).foregroundStyle(c ?? ink.lab); Text(verbatim: "\(n)").font(.postText(size: 12, weight: .bold)).monospacedDigit().foregroundStyle(ink.strong) }
            .frame(height: 18)
    }

    // MARK: ورقةُ النتيجة: نسبةٌ فزمنٌ فثلاثةُ أعداد

    private var result: some View {
        let s = run.score(redo: withRedo && run.hasRedo)
        return GeometryReader { g in ScrollView {
            VStack(spacing: 0) {
                if run.hasRedo {
                    HStack(spacing: 0) {
                        side(L("دون الإعادة", "First tries"), !withRedo) { withRedo = false }
                        side(L("مع الإعادة", "With repeats"), withRedo) { withRedo = true }
                    }
                    .clipShape(Capsule()).overlay(Capsule().strokeBorder(ink.line, lineWidth: 1))
                    .padding(.bottom, 16)
                }
                VStack(spacing: 8) {
                    Text(verbatim: "\(s.percent)%").font(.display(size: 88, weight: .bold)).foregroundStyle(ink.strong).contentTransition(.numericText()).environment(\.layoutDirection, .leftToRight)
                    // الزمنُ يُبسط على عرض النسبة حرفًا حرفًا
                    HStack(spacing: 0) {
                        let t = Array(SiteDate.length(run.time))
                        ForEach(t.indices, id: \.self) { i in
                            Text(verbatim: String(t[i]))
                            if i < t.count - 1 { Spacer(minLength: 2) }
                        }
                    }
                    .font(.display(size: 46, weight: .regular)).foregroundStyle(ink.lab)
                    .environment(\.layoutDirection, .leftToRight)
                }
                .fixedSize(horizontal: true, vertical: false)
                FlowLayout(spacing: 30, hug: true) {
                    number(s.n, ExamInk.questions(s.n), ink.strong); number(s.ok, L("صواب", "right"), ink.ok); number(s.no, L("خطأ", "wrong"), ink.no)
                }
                .padding(.top, 34)
            }
            .padding(.horizontal, 18).padding(.vertical, 24)
            .frame(maxWidth: .infinity, minHeight: g.size.height)
        }
        .scrollBounceBehavior(.basedOnSize) }
    }
    private func side(_ t: String, _ on: Bool, _ act: @escaping () -> Void) -> some View {
        Button { withAnimation(Motion.morph) { act() } } label: {
            Text(t).font(.postText(size: 13, weight: on ? .bold : .medium)).foregroundStyle(on ? ink.onGold : ink.lab).padding(.horizontal, 17).frame(height: 34).background(on ? ink.gold : .clear).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
    private func number(_ n: Int, _ t: String, _ c: Color) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 7) {
            Text(verbatim: "\(n)").font(.display(size: 36, weight: .bold)).foregroundStyle(c).contentTransition(.numericText())
            Text(t).font(.postText(size: 16, weight: .medium)).foregroundStyle(ink.lab)
        }
        .fixedSize()
    }
}

/// من أجاب عنه: حبّتُك وحدَها والسؤالُ قائم — فإذا خرج الجوابُ خرجوا من خلفها ثمّ عددُهم
private struct AnswerPile: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    let count: Int
    let open: Bool

    var body: some View {
        let ink = ExamInk(theme.isDark)
        HStack(spacing: -3) {
            ring(ink) {
                ZStack {
                    Circle().fill(Color(hex: 0x2c5e65))
                    if let u = model.session.user, let url = APIClient.assetURL(u.img) { RemoteImage(url: url) { Color.clear }.clipShape(Circle()) }
                    else if let n = model.session.user?.name.prefix(1), !n.isEmpty { Text(String(n)).font(.postText(size: 11, weight: .bold)).foregroundStyle(.white) }
                    else { Image(systemName: "person.fill").font(.system(size: 9)).foregroundStyle(.white) }
                }
            }
            .zIndex(3)
            if open {
                ForEach(0..<min(2, max(0, count - 1)), id: \.self) { i in ring(ink) { Circle().fill(Color(hex: i == 0 ? 0x6b8f5e : 0xa8724e)) }.zIndex(2 - Double(i)) }
                    .transition(.move(edge: .leading).combined(with: .opacity))
                ring(ink) { Circle().fill(ink.dial).overlay(Text(verbatim: "+\(count)").font(.postText(size: count > 99 ? 7.5 : 9.5, weight: .bold)).monospacedDigit().foregroundStyle(ink.dialInk).environment(\.layoutDirection, .leftToRight)) }
                    .zIndex(-1).transition(.opacity)
            }
        }
        .accessibilityElement(children: .ignore).accessibilityLabel(L("من أجاب عنه: \(open ? count : 0)", "Answered by \(open ? count : 0)"))
        .accessibilityHidden(!open)
    }
    private func ring<V: View>(_ ink: ExamInk, @ViewBuilder _ v: () -> V) -> some View {
        v().frame(width: 23, height: 23).padding(2.5).background(Circle().fill(ink.bar))
    }
}

/// بأيّ لغةٍ تُقرأ الأسئلة
struct ExamSpeech {
    let to: String?
    let source: Translator.Source
    let community: Community
    @MainActor func say(_ u: ExamUnit) -> (unit: ExamUnit, from: String?) {
        guard let to else { return (u, nil) }
        let s = u.item.said(to, source, community)
        var x = u
        x.item = s.item
        return (x, s.from)
    }
}

/// صوتٌ ورحلة: تفضيلُ جهازٍ يُبدَّل في أثناء الاختبار
struct GearSheet: View {
    @Environment(\.theme) private var theme
    let settings: ExamSettings
    let tune: (WritableKeyPath<ExamSettings, Bool>) -> Void
    @State private var now: ExamSettings?

    var body: some View {
        let ink = ExamInk(theme.isDark), s = now ?? settings
        VStack(alignment: .leading, spacing: 11) {
            title(L("الصوت", "Sound"), ink)
            row(L("صوت ظهور سؤال جديد", "New question"), \.soundAsk, s, ink)
            row(L("صوت ظهور الجواب", "Answer shown"), \.soundAnswer, s, ink)
            row(L("صوت الحكم على الجواب", "Right or wrong"), \.soundVerdict, s, ink)
            row(L("نقرة مع كل ثانية", "Tick every second"), \.soundSecond, s, ink)
            row(L("نبرة مع كل دقيقة", "Tone every minute"), \.soundMinute, s, ink)
            title(L("الرحلة", "Journey"), ink).padding(.top, 5)
            row(L("إظهار خط الرحلة", "Show the journey line"), \.line, s, ink)
            row(L("إظهار المكتمل من الرحلة", "Show the count"), \.count, s, ink).opacity(s.line ? 1 : 0.45).allowsHitTesting(s.line)
        }
        .padding(16).frame(width: 258, alignment: .leading)
        .background(ink.field)
    }
    private func title(_ t: String, _ ink: ExamInk) -> some View { Text(t).font(.postText(size: 13, weight: .bold)).foregroundStyle(ink.gold) }
    private func row(_ t: String, _ k: WritableKeyPath<ExamSettings, Bool>, _ s: ExamSettings, _ ink: ExamInk) -> some View {
        let flip = { var x = now ?? settings; x[keyPath: k].toggle(); now = x; tune(k) }
        return HStack(spacing: 10) {
            MiniSwitch(on: Binding(get: { s[keyPath: k] }, set: { _ in flip() }))
            Text(t).font(.postText(size: 13.5, weight: .medium)).foregroundStyle(ink.text).lineLimit(1)
            Spacer(minLength: 0)
        }
        .frame(height: 26).contentShape(Rectangle())
        .onTapGesture { withAnimation(Motion.micro) { flip() } }
    }
}

/// سؤالٌ واحد: متنُه، وخياراتُه مرقّمة (المختارُ أحمرُ إن أخطأ والصوابُ أخضر)، أو جوابُه تحت خطٍّ قصير
struct ExamBlock: View {
    @Environment(\.theme) private var theme
    let unit: ExamUnit
    let order: [Int]
    let phase: ExamRun.Phase
    let pick: Int?
    let choices: Bool
    let zoom: Double
    /// في «سويّة»: يبدأ من أوّل السطر
    var inline = false
    var live = true
    var share: [Int: Int] = [:]
    let choose: (Int) -> Void

    var body: some View {
        let ink = ExamInk(theme.isDark), z = CGFloat(zoom), it = unit.item
        let own = it.kind == .cloze || it.kind == .io
        VStack(alignment: inline ? .leading : .center, spacing: inline ? 12 : 16) {
            RichHTML(html: unit.ask, size: (inline ? 16.5 : 18.5) * z, weight: .medium, ink: ink.text, cloze: own ? hide(open: false) : .plain, spacing: 9, center: !inline, hug: !inline)
            if it.kind == .q {
                if choices || phase != .ask {
                    VStack(spacing: 8) { ForEach(Array(order.enumerated()), id: \.element) { n, i in option(n + 1, i, ink, z) } }
                        .transition(.opacity.combined(with: .offset(y: 8)))
                }
                if phase == .show, let ex = it.note, !ex.isEmpty { extra(ex, ink, z) }
            } else if phase == .show {
                VStack(alignment: inline ? .leading : .center, spacing: inline ? 12 : 16) {
                    ink.line.frame(width: 50, height: 1)
                    if own {
                        RichHTML(html: unit.ask, size: (inline ? 16 : 17.5) * z, weight: .medium, ink: ink.strong, cloze: hide(open: true), spacing: 9, center: !inline, hug: !inline)
                        if !unit.answer.isEmpty { extra(unit.answer, ink, z) }
                    } else {
                        RichHTML(html: unit.answer.isEmpty ? "—" : unit.answer, size: (inline ? 16 : 17.5) * z, weight: .medium, ink: ink.strong, cloze: .plain, spacing: 9, center: !inline, hug: !inline)
                    }
                }
                .transition(.opacity.combined(with: .offset(y: 12)))
            }
        }
        .frame(maxWidth: .infinity, alignment: inline ? .leading : .center)
    }

    /// يُخفى المسؤولُ عنه وحدَه — وبلا رقمٍ: كلُّها
    private func hide(open: Bool) -> RichHTML.ClozeMode {
        guard let k = unit.number else { return open ? .shown : .hidden([]) }
        return .ask(k, open: open)
    }

    private func extra(_ html: String, _ ink: ExamInk, _ z: CGFloat) -> some View {
        VStack(alignment: inline ? .leading : .center, spacing: 11) {
            Line().stroke(ink.line, style: StrokeStyle(lineWidth: 1, dash: [4, 4])).frame(height: 1)
            RichHTML(html: html, size: 14.5 * z, weight: .regular, ink: ink.lab, spacing: 7, center: !inline, hug: !inline)
        }
    }
    private struct Line: Shape { func path(in r: CGRect) -> Path { Path { $0.move(to: CGPoint(x: r.minX, y: r.midY)); $0.addLine(to: CGPoint(x: r.maxX, y: r.midY)) } } }

    private func option(_ n: Int, _ i: Int, _ ink: ExamInk, _ z: CGFloat) -> some View {
        let shown = phase == .show, right = shown && i == unit.item.correct, wrong = shown && i == pick && !right
        let tone = right ? ink.ok : wrong ? ink.no : ink.line
        let shape = RoundedRectangle(cornerRadius: 11, style: .continuous)
        return Button { choose(i) } label: {
            HStack(spacing: 11) {
                Text(verbatim: "\(n)").font(.postText(size: 12.5, weight: .bold)).monospacedDigit().foregroundStyle(right || wrong ? .white : ink.lab)
                    .frame(width: 24, height: 24)
                    .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(right || wrong ? tone : ink.soft))
                RichHTML(html: unit.item.options.indices.contains(i) ? unit.item.options[i] : "", size: 15.5 * z, weight: .medium, ink: ink.text, hug: !inline).frame(maxWidth: .infinity, alignment: .leading)
                if let p = share[i] {
                    Text(verbatim: "\(p)%").font(.postText(size: 13.5, weight: .bold)).monospacedDigit().foregroundStyle(ink.lab).environment(\.layoutDirection, .leftToRight).fixedSize().transition(.opacity)
                }
            }
            .padding(.horizontal, 13).padding(.vertical, 10)
            .frame(minHeight: 46)
            .overlay(shape.strokeBorder(tone, lineWidth: 1.5))
            .contentShape(shape)
        }
        .buttonStyle(PressScale())
        .allowsHitTesting(live && !shown)
        .modifier(DigitKey(n: n, on: live && !shown && !inline))
        .sensoryFeedback(trigger: pick) { (_: Int?, p: Int?) -> SensoryFeedback? in
            guard let p, p == i, live else { return nil }
            return i == unit.item.correct ? SensoryFeedback.success : SensoryFeedback.error
        }
        .accessibilityAddTraits(right ? .isSelected : [])
    }

    /// أرقامُ لوحة المفاتيح تختار
    private struct DigitKey: ViewModifier {
        let n: Int
        let on: Bool
        func body(content: Content) -> some View {
            if on, n <= 9 { content.keyboardShortcut(KeyEquivalent(Character(String(n))), modifiers: []) } else { content }
        }
    }
}

/// «سويّة في صفحة» والمراجعة: الأسئلةُ تحت بعض، والشريطُ الجانبيُّ علامةٌ لكلّ سؤالٍ تلوَّن بحكمه
struct ExamList: View {
    @Environment(\.theme) private var theme
    let run: ExamRun
    let community: Community
    let zoom: Double
    let speech: ExamSpeech
    @State private var spot = ScrollSpot()
    @State private var jump: Int?
    @State private var held = false
    struct ScrollSpot: Equatable { var top = 0.0; var part = 1.0 }

    var body: some View {
        let ink = ExamInk(theme.isDark)
        ScrollViewReader { p in
            ScrollView(.vertical, showsIndicators: false) {
                LazyVStack(spacing: 12) {
                    ForEach(run.turns.indices, id: \.self) { i in
                        ExamCard(run: run, community: community, i: i, zoom: zoom, speech: speech).id(i)
                    }
                }
                .padding(.vertical, 14).padding(.leading, 14).padding(.trailing, 28)
                .frame(maxWidth: 780).frame(maxWidth: .infinity)
            }
            .onScrollGeometryChange(for: ScrollSpot.self) { g in
                let h = max(1, g.contentSize.height), v = g.containerSize.height
                return ScrollSpot(top: Double(max(0, min(h - v, g.contentOffset.y)) / h), part: Double(min(1, v / h)))
            } action: { _, s in spot = s }
            .overlay(alignment: .trailing) { rail(ink).padding(.vertical, 12).padding(.trailing, 5) }
            .onChange(of: jump) { _, i in if let i { withAnimation(held ? nil : .smooth(duration: 0.35)) { p.scrollTo(i, anchor: .top) } } }
        }
    }

    private func rail(_ ink: ExamInk) -> some View {
        let n = run.turns.count
        return GeometryReader { g in
            let h = g.size.height, step = h / CGFloat(max(1, n))
            ZStack(alignment: .top) {
                Capsule().fill(ink.soft).frame(width: held ? 6 : 4)
                if spot.part < 0.999 {
                    let t = max(24, h * CGFloat(spot.part))
                    Capsule().fill(held ? ink.gold : ink.edge).frame(width: held ? 6 : 4, height: t).offset(y: min(h - t, h * CGFloat(spot.top)))
                }
                ForEach(run.turns.indices, id: \.self) { i in
                    let v = run.spot(i).right
                    Capsule().fill(v == nil ? ink.lab.opacity(0.35) : v == true ? ink.good : ink.bad).frame(width: 9, height: 3).offset(y: step * (CGFloat(i) + 0.5) - 1.5)
                }
            }
            .frame(width: g.size.width, height: h, alignment: .top)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { v in
                held = held || abs(v.translation.height) > 3
                jump = max(0, min(n - 1, Int(v.location.y / max(1, step))))
            }.onEnded { _ in jump = nil; withAnimation(Motion.micro) { held = false } })
        }
        .frame(width: 18)
        .accessibilityHidden(true)
    }
}

private struct ExamCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    let run: ExamRun
    let community: Community
    let i: Int
    let zoom: Double
    let speech: ExamSpeech

    var body: some View {
        let ink = ExamInk(theme.isDark), t = run.turns[i], said = speech.say(t.unit), s = run.spot(i), past = run.stage == .review
        let study = model.study(community)
        let shape = RoundedRectangle(cornerRadius: 15, style: .continuous)
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 8) {
                Text(verbatim: "\(i + 1)").font(.postText(size: 12.5, weight: .bold)).monospacedDigit().foregroundStyle(ink.lab)
                    .padding(.horizontal, 7).frame(minWidth: 26).frame(height: 26).background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(ink.soft))
                if let v = s.right { badge(v ? L("أصبت", "Right") : L("أخطأت", "Wrong"), v ? ink.good : ink.bad) } else if past { badge(L("لم تجب", "Not answered"), nil) }
            }
            ExamBlock(unit: said.unit, order: t.order, phase: s.phase, pick: s.pick, choices: past || run.settings.withOptions, zoom: zoom, inline: true, live: !past) { k in
                withAnimation(Motion.morph) { run.choose(k, at: i, study) }
            }
            if let l = said.from { MachineMark(from: l) }
            if !past, s.right == nil {
                HStack(spacing: 8) {
                    if t.unit.item.kind == .q {
                        if s.phase == .ask, !run.settings.withOptions { small(L("أظهر الخيارات", "Show choices"), nil) { run.reveal(at: i, study) } }
                    } else if s.phase == .show {
                        small(L("أصبت", "Right"), ink.good) { run.mark(true, at: i, study) }
                        small(L("أخطأت", "Wrong"), ink.bad) { run.mark(false, at: i, study) }
                    } else { small(L("أظهر الجواب", "Show answer"), nil) { run.reveal(at: i, study) } }
                }
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading)
        .overlay(shape.strokeBorder(s.right == nil ? ink.line : (s.right == true ? ink.good : ink.bad).opacity(0.45), lineWidth: 1))
    }

    private func badge(_ t: String, _ c: Color?) -> some View {
        let ink = ExamInk(theme.isDark)
        return Text(t).font(.postText(size: 12, weight: .semibold)).foregroundStyle(c ?? ink.lab).padding(.horizontal, 9).frame(height: 23).background(Capsule().fill(c?.opacity(0.14) ?? ink.soft)).transition(.opacity)
    }
    private func small(_ t: String, _ c: Color?, _ act: @escaping () -> Void) -> some View {
        let ink = ExamInk(theme.isDark)
        return Button { withAnimation(Motion.morph) { act() } } label: {
            Text(t).font(.postText(size: 13.5, weight: .semibold)).foregroundStyle(c ?? ink.text).padding(.horizontal, 17).frame(height: 36)
                .overlay(Capsule().strokeBorder(c?.opacity(0.5) ?? ink.line, lineWidth: 1)).contentShape(Capsule())
        }
        .buttonStyle(PressScale())
    }
}

/// «ملخص ما تُختبر فيه»: بطائقُ الاختبار مجموعةً، وجهُها فجوابُها
struct ExamDigest: View {
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    let units: [ExamUnit]

    var body: some View {
        let ink = ExamInk(theme.isDark)
        var seen = Set<String>()
        let items = units.map(\.item).filter { seen.insert($0.record).inserted }
        VStack(spacing: 0) {
            ZStack {
                Text(L("ملخص ما تُختبر فيه", "Summary of what's tested")).font(.display(size: 16, weight: .bold)).foregroundStyle(ink.strong)
                HStack {
                    Button { dismiss() } label: { Image(systemName: "xmark").font(.system(size: 14, weight: .bold)).foregroundStyle(ink.lab).frame(width: 44, height: 44).contentShape(Rectangle()) }.buttonStyle(.plain).accessibilityLabel(L("إغلاق", "Close"))
                    Spacer()
                }
            }
            .padding(.horizontal, 8).frame(height: 54).background(ink.bar).overlay(alignment: .bottom) { ink.line.frame(height: 1) }
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(Array(items.enumerated()), id: \.element.id) { n, it in
                        HStack(alignment: .top, spacing: 12) {
                            Text(verbatim: "\(n + 1)").font(.postText(size: 12.5, weight: .bold)).monospacedDigit().foregroundStyle(ink.lab)
                                .frame(minWidth: 26).frame(height: 26).background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(ink.soft))
                            VStack(alignment: .leading, spacing: 7) {
                                RichHTML(html: it.front, size: 15.5, weight: .semibold, ink: ink.strong)
                                if let c = it.correct, it.options.indices.contains(c) { RichHTML(html: it.options[c], size: 14.5, weight: .medium, ink: ink.ok) }
                                else if !it.back.isEmpty { RichHTML(html: it.back, size: 14.5, weight: .regular, ink: ink.text) }
                            }
                        }
                        .padding(.vertical, 14)
                        .overlay(alignment: .bottom) { ink.line.frame(height: 1) }
                    }
                }
                .padding(.horizontal, 18).frame(maxWidth: 760).frame(maxWidth: .infinity)
            }
        }
        .background(ink.field.ignoresSafeArea())
    }
}
