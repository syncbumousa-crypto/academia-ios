import SwiftUI
import Observation

/// جلسةُ اختبارٍ واحدة: دورُ كلّ سؤال، وما أُجيب، وما يعود منها
@MainActor
@Observable
final class ExamRun: Identifiable {
    struct Turn: Identifiable, Hashable {
        let id: Int
        let item: ExamItem
        /// الظهرُ يسأل والوجهُ يجيب
        let swapped: Bool
        /// ترتيبُ الخيارات على الشاشة
        let order: [Int]
        let again: Bool
    }

    let id = ExamRecord.newID()
    let title: String
    let items: [ExamItem]
    let settings: ExamSettings
    let code: String
    let postID: String

    private(set) var turns: [Turn] = []
    var index = 0
    private(set) var picks: [Int: Int] = [:]
    private(set) var shown: Set<Int> = []
    private(set) var verdicts: [Int: Bool] = [:]
    private(set) var finished = false
    private(set) var elapsed = 0
    private(set) var left = 0
    private var spent: [Int: Int] = [:]
    private var next = 0
    private var record: ExamRecord

    init(title: String, items: [ExamItem], settings: ExamSettings, code: String, postID: String) {
        self.title = title; self.items = items; self.settings = settings; self.code = code; self.postID = postID
        record = ExamRecord(id: id, code: code, postID: postID, title: title, started: .now, finished: nil, queue: items.map(\.id), answers: [])
        var out: [Turn] = []
        var flips: [Turn] = []
        for (i, it) in items.enumerated() {
            let twoSided = it.kind == .c && !it.back.isEmpty
            let swap = twoSided && (settings.side == .back || settings.side == .mixed && i % 2 == 1)
            out.append(turn(it, swapped: swap))
            if twoSided && settings.side == .both { flips.append(turn(it, swapped: true)) }
        }
        // الوجهان كلاهما: الثاني بعيدٌ عن الأوّل
        turns = out + (settings.random ? flips.shuffled() : flips)
        left = settings.timed ? (settings.perQuestion ? settings.seconds : settings.minutes * 60) : 0
        if turns.isEmpty { finished = true }
    }

    private func turn(_ it: ExamItem, swapped: Bool = false, again: Bool = false) -> Turn {
        next += 1
        let ids = Array(it.options.indices)
        return Turn(id: next, item: it, swapped: swapped, order: settings.randomOptions ? ids.shuffled() : ids, again: again)
    }

    var current: Turn? { turns.indices.contains(index) ? turns[index] : nil }
    var options: Bool { settings.withOptions }
    func answered(_ t: Turn) -> Bool { verdicts[t.id] != nil }
    /// خياراتٌ تُضغط، أو سؤالٌ يُكشف ثمّ تحكم أنت
    func chooses(_ t: Turn) -> Bool { t.item.choice && options }

    func pick(_ t: Turn, _ i: Int, study: StudyStore) {
        guard !answered(t), !shown.contains(t.id) else { return }
        picks[t.id] = i
        shown.insert(t.id)
        judge(t, i == t.item.correct, study: study)
    }

    func reveal(_ t: Turn, study: StudyStore) {
        guard !shown.contains(t.id) else { return }
        shown.insert(t.id)
        // كشف الخيارات بلا اختيار: خطأ
        if chooses(t) { judge(t, false, study: study) }
    }

    func judge(_ t: Turn, _ right: Bool, study: StudyStore) {
        guard verdicts[t.id] == nil else { return }
        verdicts[t.id] = right
        if settings.record { study.judge(t.item.record, right: right) }
        if !t.again && !t.swapped || !t.again && settings.side != .both {
            record.answers.append(.init(id: t.item.id, right: right, ms: (spent[t.id] ?? 0) * 1000))
            study.save(record)
        }
        // ما أخطأتَ فيه يعود بعد كذا بطاقة
        if !right && settings.repeatWrong && !settings.together {
            let at = settings.repeatAfter == 0 ? turns.count : min(turns.count, index + 1 + settings.repeatAfter)
            turns.insert(turn(t.item, swapped: t.swapped, again: true), at: at)
        }
    }

    func forward(study: StudyStore) {
        if index + 1 < turns.count {
            index += 1
            if settings.timed && settings.perQuestion { left = settings.seconds }
        } else { finish(study: study) }
    }

    func finish(study: StudyStore) {
        guard !finished else { return }
        record.finished = .now
        if !record.answers.isEmpty { study.save(record) }
        finished = true
        Activity.log(seconds: elapsed)
        Task { await study.sync() }
    }

    /// نبضةُ الثانية
    func tick(study: StudyStore) {
        guard !finished else { return }
        let paused = !settings.together && settings.pauseOnAnswer && current.map { shown.contains($0.id) } == true
        if paused { return }
        elapsed += 1
        if let t = current { spent[t.id, default: 0] += 1 }
        guard settings.timed else { return }
        if settings.perQuestion && !settings.together {
            guard let t = current, !shown.contains(t.id) else { return }
            left = max(0, left - 1)
            if left == 0 { shown.insert(t.id); judge(t, false, study: study) }
        } else {
            left = max(0, left - 1)
            if left == 0 { finish(study: study) }
        }
    }

    // MARK: النتيجة

    /// بلا إعادة: أوّلُ جوابٍ لكلّ سؤال · معها: كلُّ جواب
    func score(withRepeats: Bool) -> (total: Int, right: Int, wrong: Int) {
        let xs = turns.filter { withRepeats || !$0.again }
        let done = xs.compactMap { verdicts[$0.id] }
        let right = done.filter { $0 }.count
        let total = withRepeats ? done.count : xs.count
        return (total, right, total - right)
    }
    var missed: [ExamItem] {
        var seen = Set<String>()
        return turns.filter { !$0.again && verdicts[$0.id] != true && seen.insert($0.item.id).inserted }.map(\.item)
    }
}

// MARK: - الجلسة

struct ExamSession: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    let run: ExamRun
    let community: Community
    var close: () -> Void
    var restart: (ExamRun) -> Void
    @State private var zoom: Double = LocalPrefs.get("maydan.examZoom", as: Double.self) ?? 1
    @State private var map = false
    @State private var leaving = false
    @State private var withRepeats = false

    private var study: StudyStore { model.study(community) }

    var body: some View {
        let ink = ExamInk(theme.isDark)
        VStack(spacing: 0) {
            header(ink)
            if run.finished { result(ink) }
            else if run.settings.together { allTogether(ink) }
            else if let t = run.current { one(t, ink) }
            footer(ink)
        }
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                if Task.isCancelled { return }
                run.tick(study: study)
            }
        }
        .interactiveDismissDisabled(!run.finished)
        .confirmationDialog(L("تنهي الاختبار؟", "End the test?"), isPresented: $leaving, titleVisibility: .visible) {
            Button(L("أنهِ واعرض النتيجة", "End and show the result")) { withAnimation(Motion.settle) { run.finish(study: study) } }
            Button(L("اخرج بلا نتيجة", "Leave"), role: .destructive) { close() }
        }
    }

    private func header(_ ink: ExamInk) -> some View {
        let n = run.turns.count, i = min(run.index + 1, max(1, n))
        let done = run.finished ? 1 : Double(run.settings.together ? run.verdicts.count : run.index) / Double(max(1, n))
        return VStack(spacing: 0) {
            HStack(spacing: 10) {
                Button { if run.finished || run.verdicts.isEmpty { close() } else { leaving = true } } label: {
                    Image(systemName: "xmark").font(.system(size: 14, weight: .bold)).foregroundStyle(ink.text).frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .accessibilityLabel(L("إغلاق", "Close"))
                Spacer(minLength: 0)
                Text(run.title).font(.display(size: 14, weight: .bold)).foregroundStyle(ink.text).lineLimit(1)
                Spacer(minLength: 0)
                if run.settings.timed && !run.finished {
                    HStack(spacing: 5) { GlyphIcon("clock", size: 15); Text(verbatim: Clock.text(Double(run.left))).font(.postText(size: 13, weight: .bold)).monospacedDigit() }
                        .foregroundStyle(run.left <= 5 ? ink.no : ink.gold).frame(minWidth: 44, minHeight: 44)
                } else { Color.clear.frame(width: 44, height: 44) }
            }
            .buttonStyle(.plain).padding(.horizontal, 8)
            .background(ink.bar)
            // خطُّ التقدّم يمتلئ من البداية، وعددُه في وسطه
            ZStack {
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Rectangle().fill(ink.line)
                        Rectangle().fill(ink.gold).frame(width: g.size.width * CGFloat(min(1, done)))
                    }
                }
                .frame(height: 2.5)
                if !run.finished {
                    Text(verbatim: "\(run.settings.together ? run.verdicts.count : i)/\(n)").font(.postText(size: 12, weight: .bold)).monospacedDigit().foregroundStyle(ink.text)
                        .environment(\.layoutDirection, .leftToRight)
                        .padding(.horizontal, 12).background(ink.field)
                }
            }
            .frame(height: 18)
        }
    }

    // MARK: سؤالٌ في صفحة

    private func one(_ t: ExamRun.Turn, _ ink: ExamInk) -> some View {
        GeometryReader { g in
            ScrollView {
                ExamBlock(run: run, turn: t, community: community, zoom: zoom)
                    .padding(.horizontal, 18).padding(.vertical, 22)
                    .frame(maxWidth: 680)
                    .frame(maxWidth: .infinity, minHeight: g.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .id(t.id)
        .transition(.asymmetric(insertion: .opacity.combined(with: .offset(x: L10n.current == .ar ? -30 : 30)), removal: .opacity))
    }

    private func allTogether(_ ink: ExamInk) -> some View {
        ScrollView {
            LazyVStack(spacing: 30) {
                ForEach(Array(run.turns.enumerated()), id: \.element.id) { i, t in
                    VStack(alignment: .leading, spacing: 8) {
                        Text(verbatim: "\(i + 1)").font(.digits(size: 17)).foregroundStyle(ink.gold)
                        ExamBlock(run: run, turn: t, community: community, zoom: zoom, inline: true)
                    }
                }
            }
            .padding(.horizontal, 18).padding(.vertical, 20)
            .frame(maxWidth: 700).frame(maxWidth: .infinity)
        }
    }

    // MARK: القاع

    @ViewBuilder private func footer(_ ink: ExamInk) -> some View {
        HStack(spacing: 8) {
            if run.finished {
                HStack(spacing: 10) {
                    if !run.missed.isEmpty {
                        pill(L("أعد الخطأ", "Redo mistakes"), ink.gold, ink.onGold) { restart(ExamRun(title: run.title, items: run.missed, settings: run.settings, code: run.code, postID: run.postID)) }
                    }
                    pill(L("أعد الاختبار", "Redo all"), ink.soft, ink.text) { restart(ExamRun(title: run.title, items: run.settings.random ? run.items.shuffled() : run.items, settings: run.settings, code: run.code, postID: run.postID)) }
                }
                .frame(maxWidth: .infinity)
            } else if run.settings.together {
                zoomBar(ink)
                Spacer(minLength: 0)
                pill(L("النتيجة", "Result"), ink.gold, ink.onGold) { withAnimation(Motion.settle) { run.finish(study: study) } }
                Spacer(minLength: 0)
                Color.clear.frame(width: 96, height: 1)
            } else if let t = run.current {
                zoomBar(ink)
                Spacer(minLength: 0)
                action(t, ink)
                Spacer(minLength: 0)
                Button { map = true } label: { Image(systemName: "square.grid.3x3").font(.system(size: 17, weight: .semibold)).foregroundStyle(ink.text.opacity(0.85)).frame(width: 96, height: 46, alignment: .trailing).contentShape(Rectangle()) }
                    .buttonStyle(.plain).accessibilityLabel(L("خريطة الاختبار", "Test map"))
                    .popover(isPresented: $map) { mapView(ink).presentationCompactAdaptation(.popover) }
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 9)
        .background(ink.bar.ignoresSafeArea(edges: .bottom))
        .overlay(alignment: .top) { ink.line.frame(height: 1) }
    }

    @ViewBuilder private func action(_ t: ExamRun.Turn, _ ink: ExamInk) -> some View {
        if run.answered(t) {
            pill(run.index + 1 < run.turns.count ? L("التالي", "Next") : L("النتيجة", "Result"), ink.gold, ink.onGold) { withAnimation(.smooth(duration: 0.28)) { run.forward(study: study) } }
        } else if run.shown.contains(t.id) {
            HStack(spacing: 8) {
                pill(L("أخطأت", "Wrong"), ink.no, .white) { withAnimation(.smooth(duration: 0.28)) { run.judge(t, false, study: study); run.forward(study: study) } }
                pill(L("أصبت", "Right"), ink.ok, .white) { withAnimation(.smooth(duration: 0.28)) { run.judge(t, true, study: study); run.forward(study: study) } }
            }
        } else {
            pill(L("أظهر الجواب", "Show answer"), ink.soft, ink.text) { withAnimation(Motion.morph) { run.reveal(t, study: study) } }
        }
    }

    private func pill(_ t: String, _ bg: Color, _ fg: Color, _ act: @escaping () -> Void) -> some View {
        Button(action: act) {
            Text(t).font(.postText(size: 15, weight: .bold)).foregroundStyle(fg).lineLimit(1)
                .padding(.horizontal, 22).frame(minWidth: 96).frame(height: 46)
                .background(Capsule().fill(bg))
        }
        .buttonStyle(PressScale())
    }

    private func zoomBar(_ ink: ExamInk) -> some View {
        HStack(spacing: 0) {
            Button { setZoom(zoom - 0.1) } label: { Image(systemName: "minus").font(.system(size: 11, weight: .bold)).frame(width: 28, height: 46).contentShape(Rectangle()) }
            Text(verbatim: "\(Int((zoom * 100).rounded()))%").font(.postText(size: 11.5, weight: .bold)).monospacedDigit().frame(width: 40)
            Button { setZoom(zoom + 0.1) } label: { Image(systemName: "plus").font(.system(size: 11, weight: .bold)).frame(width: 28, height: 46).contentShape(Rectangle()) }
        }
        .buttonStyle(.plain).foregroundStyle(ink.text.opacity(0.8)).frame(width: 96)
    }

    private func setZoom(_ z: Double) { withAnimation(Motion.micro) { zoom = min(1.8, max(0.7, (z * 10).rounded() / 10)) }; LocalPrefs.set("maydan.examZoom", zoom) }

    private func mapView(_ ink: ExamInk) -> some View {
        ScrollView {
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(38), spacing: 6), count: 6), spacing: 6) {
                ForEach(Array(run.turns.enumerated()), id: \.element.id) { i, t in
                    let v = run.verdicts[t.id]
                    Text(verbatim: "\(i + 1)").font(.postText(size: 13, weight: .bold)).monospacedDigit()
                        .foregroundStyle(v == nil ? ink.text : .white)
                        .frame(width: 38, height: 34)
                        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(v == true ? ink.ok : v == false ? ink.no : ink.soft))
                        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(i == run.index ? ink.gold : .clear, lineWidth: 2))
                        .overlay(alignment: .topTrailing) { if t.again { Image(systemName: "arrow.uturn.backward").font(.system(size: 7, weight: .bold)).foregroundStyle(ink.gold).padding(3) } }
                }
            }
            .padding(14)
        }
        .frame(width: 288).frame(maxHeight: 320)
        .background(ink.bar)
    }

    // MARK: النتيجة

    private func result(_ ink: ExamInk) -> some View {
        let s = run.score(withRepeats: withRepeats)
        let pct = s.total == 0 ? 0 : Int((Double(s.right) / Double(s.total) * 100).rounded())
        return ScrollView {
            VStack(spacing: 0) {
                if run.turns.contains(where: \.again) {
                    HStack(spacing: 0) {
                        side(L("دون الإعادة", "First tries"), !withRepeats, ink) { withRepeats = false }
                        side(L("مع الإعادة", "With repeats"), withRepeats, ink) { withRepeats = true }
                    }
                    .background(Capsule().fill(ink.soft)).overlay(Capsule().strokeBorder(ink.line, lineWidth: 1))
                }
                Text(verbatim: "\(pct)%").font(.display(size: 76, weight: .bold)).foregroundStyle(ink.text).contentTransition(.numericText()).padding(.top, 16)
                Text(verbatim: String(format: "%02d:%02d", run.elapsed / 60, run.elapsed % 60)).font(.display(size: 34, weight: .regular)).kerning(5).foregroundStyle(ink.text.opacity(0.75))
                HStack(spacing: 30) {
                    count(s.total, L("أسئلة", "questions"), ink.text, ink); count(s.right, L("صواب", "right"), ink.ok, ink); count(s.wrong, L("خطأ", "wrong"), ink.no, ink)
                }
                .padding(.top, 34)
                if !run.missed.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(L("ما أخطأت فيه", "What you got wrong")).font(.postText(size: 13, weight: .bold)).foregroundStyle(ink.gold)
                        ForEach(run.missed) { it in MissedRow(item: it) }
                    }
                    .frame(maxWidth: 560, alignment: .leading).padding(.top, 40)
                }
            }
            .padding(.horizontal, 18).padding(.vertical, 30)
            .frame(maxWidth: .infinity)
        }
    }

    private func side(_ t: String, _ on: Bool, _ ink: ExamInk, _ act: @escaping () -> Void) -> some View {
        Button { withAnimation(Motion.morph) { act() } } label: {
            Text(t).font(.postText(size: 13, weight: .bold)).foregroundStyle(on ? ink.onGold : ink.text.opacity(0.8)).padding(.horizontal, 18).frame(height: 34)
                .background(Capsule().fill(on ? ink.gold : .clear)).contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    private func count(_ n: Int, _ t: String, _ c: Color, _ ink: ExamInk) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 7) {
            Text(verbatim: "\(n)").font(.display(size: 31, weight: .bold)).foregroundStyle(c).contentTransition(.numericText())
            Text(t).font(.postText(size: 14, weight: .semibold)).foregroundStyle(ink.text.opacity(0.7))
        }
    }
}

/// سؤالٌ واحد: متنُه في الوسط، وخياراتُه مرقّمة — والمختارُ أحمرُ إن أخطأ والصوابُ أخضر
struct ExamBlock: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    let run: ExamRun
    let turn: ExamRun.Turn
    let community: Community
    let zoom: Double
    var inline = false

    var body: some View {
        let ink = ExamInk(theme.isDark)
        let it = turn.item
        let open = run.shown.contains(turn.id)
        let ask = turn.swapped ? it.back : it.front
        let answer = turn.swapped ? it.front : it.back
        let z = CGFloat(zoom)
        let own = it.kind == .cloze || it.kind == .io
        VStack(spacing: 22) {
            RichHTML(html: ask, size: 18 * z, weight: .semibold, ink: ink.text, cloze: own && !open ? .hidden([]) : .shown, spacing: 9, center: !inline)
            if run.chooses(turn) {
                VStack(spacing: 9) {
                    ForEach(Array(turn.order.enumerated()), id: \.element) { n, i in option(n + 1, i, open, ink, z) }
                }
            } else if open {
                VStack(spacing: 14) {
                    ink.line.frame(height: 1)
                    if it.choice, let c = it.correct, it.options.indices.contains(c) {
                        RichHTML(html: it.options[c], size: 17 * z, weight: .bold, ink: ink.ok, center: true)
                    }
                    if !answer.isEmpty { RichHTML(html: answer, size: 17 * z, weight: .medium, ink: ink.text, spacing: 9, center: !inline) }
                }
                .transition(.opacity.combined(with: .offset(y: 14)))
            }
            if open, let note = it.note, !note.isEmpty {
                HStack(alignment: .top, spacing: 9) {
                    GlyphIcon("page", size: 17).foregroundStyle(ink.gold)
                    RichHTML(html: note, size: 14 * z, weight: .medium, ink: ink.text.opacity(0.85))
                }
                .padding(13)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(ink.soft))
                .transition(.opacity)
            }
            if inline && !run.answered(turn) && !run.chooses(turn) {
                HStack(spacing: 8) {
                    if open {
                        small(L("أخطأت", "Wrong"), ink.no, .white) { run.judge(turn, false, study: model.study(community)) }
                        small(L("أصبت", "Right"), ink.ok, .white) { run.judge(turn, true, study: model.study(community)) }
                    } else { small(L("أظهر الجواب", "Show answer"), ink.soft, ink.text) { run.reveal(turn, study: model.study(community)) } }
                }
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func small(_ t: String, _ bg: Color, _ fg: Color, _ act: @escaping () -> Void) -> some View {
        Button { withAnimation(Motion.morph) { act() } } label: { Text(t).font(.postText(size: 13.5, weight: .bold)).foregroundStyle(fg).padding(.horizontal, 18).frame(height: 38).background(Capsule().fill(bg)) }.buttonStyle(PressScale())
    }

    private func option(_ n: Int, _ i: Int, _ open: Bool, _ ink: ExamInk, _ z: CGFloat) -> some View {
        let right = open && i == turn.item.correct, wrong = open && run.picks[turn.id] == i && i != turn.item.correct
        let tone: Color = right ? ink.ok : wrong ? ink.no : ink.line
        let shape = RoundedRectangle(cornerRadius: 11, style: .continuous)
        return Button {
            withAnimation(Motion.morph) { run.pick(turn, i, study: model.study(community)) }
        } label: {
            HStack(spacing: 12) {
                Text(verbatim: "\(n)").font(.postText(size: 13, weight: .bold)).foregroundStyle(right || wrong ? .white : ink.text.opacity(0.75))
                    .frame(width: 25, height: 25)
                    .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(right || wrong ? tone : ink.soft))
                RichHTML(html: turn.item.options[i], size: 15.5 * z, weight: .medium, ink: ink.text)
            }
            .padding(.horizontal, 12).padding(.vertical, 11)
            .frame(minHeight: 48)
            .background(shape.fill(right ? ink.ok.opacity(0.1) : wrong ? ink.no.opacity(0.1) : .clear))
            .overlay(shape.strokeBorder(tone, lineWidth: right || wrong ? 1.7 : 1.1))
            .contentShape(shape)
        }
        .buttonStyle(PressScale())
        .allowsHitTesting(!open)
        .sensoryFeedback(trigger: run.picks[turn.id]) { (_: Int?, p: Int?) -> SensoryFeedback? in
            guard let p, p == i else { return nil }
            return i == turn.item.correct ? SensoryFeedback.success : SensoryFeedback.error
        }
    }
}

private struct MissedRow: View {
    @Environment(\.theme) private var theme
    let item: ExamItem
    @State private var open = false
    var body: some View {
        let ink = ExamInk(theme.isDark)
        VStack(alignment: .leading, spacing: 9) {
            RichHTML(html: item.front, size: 14, weight: .semibold, ink: ink.text, lineLimit: open ? nil : 2)
            if open {
                if let c = item.correct, item.options.indices.contains(c) { RichHTML(html: item.options[c], size: 14, weight: .bold, ink: ink.ok) }
                if !item.back.isEmpty { RichHTML(html: item.back, size: 14, weight: .medium, ink: ink.text.opacity(0.85)) }
                if let n = item.note, !n.isEmpty { RichHTML(html: n, size: 13, weight: .medium, ink: ink.text.opacity(0.7)) }
            }
        }
        .padding(12).frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(ink.soft))
        .contentShape(Rectangle())
        .onTapGesture { withAnimation(Motion.morph) { open.toggle() } }
    }
}

// MARK: - سجلّ الاختبارات (عرضُ البنك الثاني)

struct ExamLog: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    let entry: MaydanEntry
    let community: Community
    let size: CGSize
    let foot: CGFloat
    var again: (String, [ExamItem]) -> Void
    @State private var open: String?

    var body: some View {
        let study = model.study(community)
        let xs = study.exams.filter { $0.postID == entry.post.id }
        if xs.isEmpty {
            VStack(spacing: 10) {
                GlyphIcon("log", size: 34).foregroundStyle(theme.pack.soft.opacity(0.7))
                Text(L("لا اختبارات بعد", "No tests yet")).font(.postText(size: 16, weight: .bold)).foregroundStyle(theme.pack.name)
                Text(L("حدّد مجلدًا من البنك ثم «اختبر نفسك»", "Select a folder in the bank, then “Test yourself”")).font(.postText(size: 13, weight: .medium)).foregroundStyle(theme.pack.soft)
                    .multilineTextAlignment(.center)
            }
            .padding(20).frame(width: size.width, height: size.height)
        } else {
            ScrollView(.vertical, showsIndicators: false) {
                LazyVStack(spacing: 9) { ForEach(xs) { row($0, study) } }
                    .padding(.horizontal, 12).padding(.top, 44).padding(.bottom, foot)
            }
            .frame(width: size.width, height: size.height)
        }
    }

    private func row(_ e: ExamRecord, _ study: StudyStore) -> some View {
        let shape = RoundedRectangle(cornerRadius: 13, style: .continuous)
        let on = open == e.id
        let ink = ExamInk(theme.isDark)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                ZStack {
                    Circle().stroke(theme.pack.line, lineWidth: 4)
                    Circle().trim(from: 0, to: CGFloat(e.percent) / 100).stroke(e.percent >= 60 ? ink.ok : ink.no, style: StrokeStyle(lineWidth: 4, lineCap: .round)).rotationEffect(.degrees(-90))
                    Text(verbatim: "\(e.percent)").font(.digits(size: 14)).foregroundStyle(theme.pack.name)
                }
                .frame(width: 42, height: 42).environment(\.layoutDirection, .leftToRight)
                VStack(alignment: .leading, spacing: 3) {
                    Text(e.title).font(.display(size: 13.5, weight: .bold)).foregroundStyle(theme.pack.name).lineLimit(1)
                    HStack(spacing: 9) {
                        Text(verbatim: SiteDate.ago(e.started)).foregroundStyle(theme.pack.soft)
                        Text(verbatim: "\(e.right)").foregroundStyle(ink.ok)
                        Text(verbatim: "\(e.queue.count - e.right)").foregroundStyle(ink.no)
                    }
                    .font(.postText(size: 12, weight: .bold)).lineLimit(1)
                }
                Spacer(minLength: 0)
                TreeTriangle(open: on, rtl: L10n.current == .ar).fill(theme.pack.tri.opacity(0.7)).frame(width: 13, height: 13).environment(\.layoutDirection, .leftToRight)
            }
            .padding(11).contentShape(Rectangle())
            .onTapGesture { withAnimation(Motion.morph) { open = on ? nil : e.id } }
            if on {
                let items = items(e)
                let bad = items.filter { it in e.answers.first { $0.id == it.id }?.right != true }
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(items) { it in
                        let ok = e.answers.first { $0.id == it.id }?.right
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            RoundedRectangle(cornerRadius: 3).fill(ok == true ? ink.ok : ok == false ? ink.no : theme.pack.line).frame(width: 9, height: 9)
                            RichHTML(html: it.front, size: 12.5, weight: .medium, ink: theme.pack.name, lineLimit: 2, maxImage: 60)
                        }
                    }
                    FlowLayout(spacing: 8) {
                        if !bad.isEmpty { chip(L("أعد الخطأ", "Redo mistakes"), ink.gold, ink.onGold) { again(e.title, bad) } }
                        if !items.isEmpty { chip(L("أعد الاختبار", "Redo all"), theme.pack.line, theme.pack.name) { again(e.title, items) } }
                        chip(L("احذف", "Delete"), .clear, ink.no) { withAnimation(Motion.morph) { study.deleteExam(e.id) } }
                    }
                    .padding(.top, 4)
                }
                .padding(.horizontal, 12).padding(.bottom, 12)
                .transition(.opacity)
            }
        }
        .background(shape.fill(theme.isDark ? Color.white.opacity(0.045) : Color.white.opacity(0.8)))
        .overlay(shape.strokeBorder(theme.pack.line, lineWidth: 1))
    }

    private func items(_ e: ExamRecord) -> [ExamItem] {
        let want = Dictionary(e.queue.enumerated().map { ($1, $0) }, uniquingKeysWith: { a, _ in a })
        return (entry.pack.bank.leaves + entry.pack.summary.leaves).filter { want[$0.id] != nil }.compactMap(ExamItem.init).sorted { (want[$0.id] ?? 0) < (want[$1.id] ?? 0) }
    }

    private func chip(_ t: String, _ bg: Color, _ fg: Color, _ act: @escaping () -> Void) -> some View {
        Button(action: act) { Text(t).font(.postText(size: 12.5, weight: .bold)).foregroundStyle(fg).padding(.horizontal, 14).frame(height: 32).background(Capsule().fill(bg)) }.buttonStyle(PressScale())
    }
}
