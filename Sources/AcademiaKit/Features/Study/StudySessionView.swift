import SwiftUI

/// المذاكرة على طريقة أنكي: الوجه ← «أظهر الإجابة» ← أربعة تقييمات تحت كلٍّ موعدُه القادم.
/// «مرة أخرى» تُعيد البطاقة إلى آخر الطابور. والاختبار: أسئلة «المتعدّد» واحدًا واحدًا بمؤقّت، ونتيجةٌ تُسجَّل.
struct StudySessionView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    let launch: StudyLaunch
    let community: Community
    let code: String
    let postID: String

    @State private var queue: [PackNode] = []
    @State private var index = 0
    @State private var revealed = false
    @State private var picked: Int? = nil
    @State private var startedAt = Date()
    @State private var questionStart = Date()
    @State private var exam: ExamRecord? = nil
    @State private var finished = false
    @State private var shuffled = false
    @State private var remaining = 0

    private var study: StudyStore { model.study(community) }

    var body: some View {
        NavigationStack {
            ZStack {
                ScreenBackground()
                if finished { summary } else if queue.indices.contains(index) { card(queue[index]) } else { ProgressView() }
            }
            .navigationTitle(launch.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L("إنهاء", "End")) { finish() }
                }
                ToolbarItem(placement: .principal) {
                    if !finished {
                        Text("\(min(index + 1, queue.count)) / \(queue.count)").font(.plex(.subheadline, weight: .bold)).monospacedDigit()
                    }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button { reshuffle() } label: { Label(L("خلط", "Shuffle"), systemImage: "shuffle") }
                        .disabled(finished)
                }
            }
        }
        .onAppear { setup() }
    }

    private func setup() {
        guard queue.isEmpty else { return }
        switch launch.mode {
        case .cards:
            // المستحقّ أولًا، ثم الجديد
            let cards = launch.nodes.cards
            let due = cards.filter { study.record($0.recordID).isDue && !study.record($0.recordID).isNew }
            let rest = cards.filter { !due.map(\.id).contains($0.id) }
            queue = (due + rest).map { PackNode.card($0) }
        case .quiz:
            let o = launch.options
            var qs = launch.nodes.questions.filter { q in
                let r = study.record(q.recordID)
                switch o.scope {
                case .all: return true
                case .unseen: return r.isNew
                case .wrong: return r.no > 0 || r.last == false
                }
            }
            if o.random { qs.shuffle() }
            queue = qs.prefix(max(1, o.limit)).map { PackNode.question($0) }
            exam = ExamRecord(id: ExamRecord.newID(), code: code, postID: postID, title: launch.title, started: .now,
                              finished: nil, queue: queue.map(\.id), answers: [])
        }
        startedAt = .now; questionStart = .now
        // نطاقٌ بلا عناصر (مثل «ما لم أره» وقد رأيت الكل) — النتيجة بدل مؤشّر تحميلٍ أبديّ
        if queue.isEmpty { finished = true }
    }

    // MARK: البطاقة

    @ViewBuilder private func card(_ node: PackNode) -> some View {
        VStack(spacing: 16) {
            ProgressView(value: Double(index), total: Double(max(1, queue.count))).tint(theme.gold).padding(.horizontal)
            if launch.mode == .quiz && launch.options.timer && picked == nil {
                Label("\(remaining)", systemImage: "timer").font(.plex(.subheadline, weight: .bold)).monospacedDigit()
                    .foregroundStyle(remaining <= 5 ? Theme.danger : theme.inkSoft)
                    .task(id: index) { await countdown(node) }
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    switch node {
                    case .card(let c):
                        CardHTML(html: c.displayFront, fontSize: 19, lang: c.lang)
                        if revealed {
                            Divider().overlay(theme.border)
                            CardHTML(html: c.displayBack, fontSize: 18, lang: c.lang)
                                .transition(.move(edge: .bottom).combined(with: .opacity))
                        }
                    case .question(let q):
                        Text(HTMLText.plain(q.stem) ?? "").font(.plex(size: 19, weight: .semibold)).foregroundStyle(theme.ink)
                        if q.options.isEmpty {
                            if revealed, let ex = q.explanation { Text(ex).font(.plex(.subheadline)).foregroundStyle(theme.inkSoft) }
                        } else {
                            ForEach(Array(q.options.enumerated()), id: \.offset) { i, o in optionRow(q, i, o) }
                            if picked != nil, let ex = q.explanation {
                                Label(ex, systemImage: "lightbulb").font(.plex(.footnote)).foregroundStyle(theme.inkSoft)
                            }
                        }
                    default: EmptyView()
                    }
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
                .surfaceCard(22)
                .padding(.horizontal, 16)
            }
            controls(node)
        }
        .padding(.vertical, 10)
        .animation(Motion.morph, value: revealed)
    }

    private func optionRow(_ q: PackNode.Question, _ i: Int, _ o: String) -> some View {
        let state: Int = {
            guard let p = picked else { return 0 }
            if i == q.correct { return 1 }
            if i == p { return 2 }
            return 0
        }()
        return Button {
            guard picked == nil else { return }
            picked = i
            let right = i == q.correct
            record(q.id, right: right)
        } label: {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: state == 1 ? "checkmark.circle.fill" : state == 2 ? "xmark.circle.fill" : "circle")
                    .foregroundStyle(state == 1 ? Theme.ok : state == 2 ? Theme.danger : theme.inkSoft)
                Text(HTMLText.plain(o) ?? o).font(.plex(.callout, weight: .medium)).foregroundStyle(theme.ink).multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(
                state == 1 ? Theme.ok.opacity(0.15) : state == 2 ? Theme.danger.opacity(0.15) : theme.ink.opacity(0.05)))
        }
        .buttonStyle(.plain)
        .sensoryFeedback(trigger: picked) { (_: Int?, new: Int?) -> SensoryFeedback? in
            guard let new else { return nil }
            return new == q.correct ? SensoryFeedback.success : SensoryFeedback.error
        }
    }

    @ViewBuilder private func controls(_ node: PackNode) -> some View {
        switch node {
        case .card(let c):
            if revealed {
                let r = study.record(c.recordID)
                HStack(spacing: 8) {
                    ForEach(SRSGrade.allCases) { g in
                        Button { grade(c, g) } label: {
                            VStack(spacing: 2) {
                                Text(g.label.now).font(.plex(.subheadline, weight: .bold))
                                Text(AcademiaModel.preview(r, grade: g)).font(.plex(.caption2, weight: .semibold)).opacity(0.75)
                            }
                            .frame(maxWidth: .infinity).frame(height: 56)
                            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(gradeColor(g).opacity(0.2)))
                            .foregroundStyle(theme.ink)
                        }
                        .buttonStyle(PressScale())
                    }
                }
                .padding(.horizontal, 16)
            } else {
                primary(L("أظهر الإجابة", "Show answer")) { revealed = true }
            }
        case .question(let q):
            if q.options.isEmpty && !revealed {
                primary(L("أظهر الإجابة", "Show answer")) { revealed = true }
            } else if q.options.isEmpty {
                HStack(spacing: 10) {
                    primary(L("أخطأت", "Wrong"), color: Theme.danger) { record(q.id, right: false); next() }
                    primary(L("أصبت", "Right"), color: Theme.ok) { record(q.id, right: true); next() }
                }
            } else {
                primary(index + 1 < queue.count ? L("التالي", "Next") : L("النتيجة", "Result")) { next() }
                    .disabled(picked == nil).opacity(picked == nil ? 0.5 : 1)
            }
        default: EmptyView()
        }
    }

    private func primary(_ t: String, color: Color? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(t).font(.plex(.headline))
                .frame(maxWidth: .infinity).frame(height: 54)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(color.map { AnyShapeStyle($0) } ?? AnyShapeStyle(Theme.pillGold)))
                .foregroundStyle(color == nil ? Theme.pillInk : .white)
        }
        .buttonStyle(PressScale())
        .padding(.horizontal, 16)
    }

    private func gradeColor(_ g: SRSGrade) -> Color {
        switch g {
        case .again: return Theme.danger
        case .hard: return Theme.warn
        case .good: return Theme.ok
        case .easy: return Color(hex: 0x5b9cf0)
        }
    }

    // MARK: المنطق

    private func grade(_ c: PackNode.Card, _ g: SRSGrade) {
        study.grade(c.recordID, g)
        if g == .again { queue.append(.card(c)) }   // «مرة أخرى» إلى آخر الطابور
        next()
    }

    private func record(_ id: String, right: Bool) {
        if launch.options.record { study.judge(id, right: right) }
        guard var e = exam else { return }
        e.answers.removeAll { $0.id == id }
        e.answers.append(.init(id: id, right: right, ms: Int(Date().timeIntervalSince(questionStart) * 1000)))
        exam = e
        study.save(e)
    }

    /// المؤقّت: ما لم يُجب عنه حين ينتهي يُحسب خطأً
    private func countdown(_ node: PackNode) async {
        remaining = launch.options.secondsPerQuestion
        while remaining > 0 {
            try? await Task.sleep(for: .seconds(1))
            if Task.isCancelled || picked != nil { return }
            remaining -= 1
        }
        if picked == nil, case .question(let q) = node {
            picked = -1
            record(q.id, right: false)
        }
    }

    private func next() {
        revealed = false; picked = nil; questionStart = .now
        if index + 1 < queue.count { withAnimation(Motion.morph) { index += 1 } } else { finish() }
    }

    private func reshuffle() {
        let head = Array(queue.prefix(index + 1))
        queue = head + queue.dropFirst(index + 1).shuffled()
        shuffled = true
    }

    private func finish() {
        Activity.log(seconds: Int(Date().timeIntervalSince(startedAt)))
        if var e = exam { e.finished = .now; exam = e; study.save(e) }
        if index == 0 && !revealed && picked == nil && exam?.answers.isEmpty != false { dismiss(); return }
        withAnimation(Motion.settle) { finished = true }
        Task { await study.sync() }
    }

    private var summary: some View {
        VStack(spacing: 16) {
            Text("🎉").font(.system(size: 54))
            if let e = exam {
                Text("\(e.percent)%").font(.plex(size: 54, weight: .bold)).monospacedDigit().foregroundStyle(theme.ink)
                HStack(spacing: 18) {
                    Label("\(e.right) " + L("صواب", "right"), systemImage: "checkmark").foregroundStyle(Theme.ok)
                    Label("\(e.wrong) " + L("خطأ", "wrong"), systemImage: "xmark").foregroundStyle(Theme.danger)
                    Label(Duration.seconds(e.duration).formatted(.time(pattern: .minuteSecond)), systemImage: "clock").foregroundStyle(theme.inkSoft)
                }
                .font(.plex(.subheadline, weight: .bold))
                Text(L("سُجِّل في «الاختبارات»", "Saved to «Exams»")).font(.plex(.footnote)).foregroundStyle(theme.inkSoft)
            } else {
                Text(L("أنهيت الرزمة", "Pack finished")).font(.plex(.title)).foregroundStyle(theme.ink)
                Text(ArabicPlural.cards(Set(queue.map(\.id)).count)).font(.plex(.subheadline)).foregroundStyle(theme.inkSoft)
            }
            HStack(spacing: 10) {
                primary(L("أعدها 🔁", "Again 🔁")) {
                    queue = []; index = 0; finished = false; exam = nil; setup()
                }
                primary(L("إنهاء ↩", "Done ↩"), color: theme.tint) { dismiss() }
            }
        }
        .padding(24)
    }
}
