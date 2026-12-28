import SwiftUI

/// اختبارٌ من سجلّ مجتمع
struct ComExam: Identifiable { let community: Community; let exam: ExamRecord; var id: String { community.rawValue + exam.id } }

/// «الاختبارات»: كلُّ اختبارٍ بدأته — أكملته أو لم تكمله — وما يُفعل به: الإحصاءات أو أكمل، وأعد، واحذف
struct AllExamsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    @Binding var showAccount: Bool
    @State private var open: Opened?
    @State private var note: String?
    struct Opened: Identifiable { let id = UUID(); let launch: ExamLaunch; let community: Community }

    var body: some View {
        let all = Community.allCases.flatMap { c in model.study(c).exams.map { ComExam(community: c, exam: $0) } }.sorted { $0.exam.ts > $1.exam.ts }
        ZStack {
            ScreenBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    SpaceHeader(title: L("أكاديميا", "Academia"), showAccount: $showAccount)
                    Text(L("الاختبارات", "Exams")).font(.plex(.largeTitle)).foregroundStyle(theme.ink).padding(.horizontal, 20)
                    if all.isEmpty {
                        VStack(spacing: 7) {
                            Text(L("لم تبدأ اختبارا بعد.", "You haven't started an exam yet.")).font(.postText(size: 15, weight: .bold)).foregroundStyle(theme.ink)
                            Text(L("كل اختبار تبدؤه يظهر هنا، أكملته أو لم تكمله.", "Every exam you start shows here, finished or not.")).font(.postText(size: 12.5, weight: .medium)).foregroundStyle(theme.inkSoft)
                        }
                        .multilineTextAlignment(.center).frame(maxWidth: .infinity).padding(.horizontal, 20).padding(.top, 60)
                    }
                    LazyVStack(spacing: 12) {
                        ForEach(all) { x in ExamRow(exam: x.exam, community: x.community) { act($0, x) } }
                    }
                    .frame(maxWidth: 760).frame(maxWidth: .infinity).padding(.horizontal, 16)
                }
                .padding(.bottom, 30)
            }
            .refreshable { await pull() }
        }
        .task { await pull() }
        .sheet(item: $open) { o in ExamWindow(launch: o.launch, community: o.community).presentationDetents([.large]).themed(.community(o.community)) }
        .alert(note ?? "", isPresented: Binding(get: { note != nil }, set: { if !$0 { note = nil } })) { Button(L("حسنا", "OK")) {} }
    }

    private func pull() async { for c in Community.allCases { await model.study(c).pullExams() } }

    private func act(_ a: ExamRow.Act, _ x: ComExam) {
        let study = model.study(x.community)
        if a == .delete { withAnimation(Motion.morph) { study.deleteExam(x.exam.id) }; return }
        Task {
            // ما جاء خفيفًا يُجلب كاملًا قبل أن يُكمَل أو تُفتح إحصاءاتُه
            guard let r = a == .again ? x.exam : await study.full(x.exam.id) else {
                note = L("تعذر جلب هذا الاختبار من حسابك. تحقق من الاتصال وأعد المحاولة.", "Couldn't fetch this exam from your account. Check your connection and try again.")
                return
            }
            // الإحصاءاتُ من السجلّ لا من رزمةٍ قد ذهبت: تُفتح ولو حُذفت
            if a == .stats { open = Opened(launch: ExamLaunch(record: r, pool: [], start: .result(r)), community: x.community); return }
            let store = CourseStoreCache.shared.store(x.community, r.code)
            await store.load()
            guard let e = store.maydan(me: model.session.uid, sort: .best).first(where: { $0.post.id == r.pid }) else {
                note = L("هذه الرزمة لم تعد موجودة في «\(r.code)».", "This pack is no longer in “\(r.code)”.")
                return
            }
            let pool = ExamLaunch.pool(e.pack), want = Set(r.ids)
            if a == .again, !pool.contains(where: { want.contains($0.record) || want.contains($0.id) }) {
                note = L("لم يبق من بطائق هذا الاختبار شيء في الرزمة.", "None of this exam's cards are left in the pack.")
                return
            }
            open = Opened(launch: ExamLaunch(record: r, pool: pool, start: a == .again ? .again(r, go: false) : .resume(r)), community: x.community)
        }
    }
}

/// المادةُ وتاريخُه، ثمّ حصادُه (النسبة فالزمن فالأعداد)، ثمّ ما يُفعل به. والمكتملُ خيطٌ في حافّته
struct ExamRow: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    enum Act { case stats, resume, again, delete }
    let exam: ExamRecord
    let community: Community
    let act: (Act) -> Void

    var body: some View {
        let c = model.catalog(community).course(exam.code), s = exam.score()
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text([c?.displayName ?? exam.code, c?.full ?? ""].filter { !$0.isEmpty }.joined(separator: " — ")).font(.postText(size: 14.5, weight: .bold)).foregroundStyle(theme.ink).lineLimit(1)
                Spacer(minLength: 0)
                Text(SiteDate.moment(exam.ts)).font(.postText(size: 11.5, weight: .medium)).foregroundStyle(theme.inkSoft).fixedSize()
            }
            if !exam.who.isEmpty { Text(exam.who).font(.postText(size: 11.5, weight: .medium)).foregroundStyle(theme.inkSoft).padding(.top, -4) }
            HStack(alignment: .firstTextBaseline, spacing: 14) {
                Text(verbatim: "\(s.percent)%").font(.display(size: 24, weight: .bold)).foregroundStyle(theme.ink).environment(\.layoutDirection, .leftToRight)
                Text(verbatim: SiteDate.length(exam.spent)).font(.postText(size: 13, weight: .medium)).monospacedDigit().foregroundStyle(theme.inkSoft).environment(\.layoutDirection, .leftToRight)
                number(s.n, ExamInk.questions(s.n), theme.ink)
                number(s.ok, L("صواب", "right"), Color(hex: theme.isDark ? 0x4fae6a : 0x3f8a52))
                number(s.no, L("خطأ", "wrong"), Color(hex: theme.isDark ? 0xe5625e : 0xb03a52))
                Spacer(minLength: 0)
                if !exam.done { Text(verbatim: "\(exam.at)/\(exam.n)").font(.postText(size: 12, weight: .bold)).monospacedDigit().foregroundStyle(theme.gold).environment(\.layoutDirection, .leftToRight) }
            }
            .lineLimit(1).minimumScaleFactor(0.8)
            HStack(spacing: 8) {
                if exam.done { pill(L("الإحصاءات", "Stats")) { act(.stats) } } else { pill(L("أكمل", "Continue"), gold: true) { act(.resume) } }
                pill(L("أعد", "Again")) { act(.again) }
                Spacer(minLength: 0)
                Button { act(.delete) } label: { Image(systemName: "trash").font(.system(size: 14)).foregroundStyle(theme.inkSoft).frame(width: 36, height: 34).contentShape(Rectangle()) }
                    .buttonStyle(PressScale()).accessibilityLabel(L("حذف من القائمة", "Remove from list"))
            }
        }
        .padding(.horizontal, 16).padding(.top, 14).padding(.bottom, 10)
        .background(shape.fill(theme.surface))
        .overlay(alignment: .leading) { if exam.done { theme.gold.opacity(0.7).frame(width: 3) } }
        .clipShape(shape)
        .overlay(shape.strokeBorder(theme.ink.opacity(0.1), lineWidth: 1))
    }

    private func number(_ n: Int, _ t: String, _ c: Color) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(verbatim: "\(n)").font(.postText(size: 14, weight: .bold)).monospacedDigit().foregroundStyle(c)
            Text(t).font(.postText(size: 11.5, weight: .medium)).foregroundStyle(theme.inkSoft)
        }
    }
    private func pill(_ t: String, gold: Bool = false, _ act: @escaping () -> Void) -> some View {
        Button(action: act) {
            Text(t).font(.postText(size: 12.5, weight: .semibold)).foregroundStyle(gold ? Color(hex: 0x16272b) : theme.ink)
                .padding(.horizontal, 16).frame(height: 34)
                .background(Capsule().fill(gold ? theme.gold : .clear)).overlay(Capsule().strokeBorder(gold ? .clear : theme.ink.opacity(0.16), lineWidth: 1))
                .contentShape(Capsule())
        }
        .buttonStyle(PressScale())
    }
}

// MARK: - البستان

/// خانات: بطائق ذاكرتها · مساهمات · ساعات · أجوبة، ثم خريطة السنة (الأسبوع يبدأ السبت، تُقرأ من اليمين)
/// وسلسلة الأيام المتتابعة، و«أين وقع زمنُك».
struct StatsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    let community: Community?
    @Binding var showAccount: Bool

    var body: some View {
        let act = Activity.all()
        let answers = act.values.reduce(0) { $0 + ($1.first ?? 0) }
        let seconds = act.values.reduce(0) { $0 + ($1.dropFirst().first ?? 0) }
        let communities = community.map { [$0] } ?? Community.allCases
        let cards = communities.reduce(0) { $0 + model.study($1).records.count }
        let exams = communities.reduce(0) { $0 + model.study($1).exams.count }
        ZStack {
            ScreenBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    SpaceHeader(title: community?.brand.now ?? L("أكاديميا", "Academia"), showAccount: $showAccount)
                    Text(L("البستان", "The Garden")).font(.plex(.largeTitle)).foregroundStyle(theme.ink).padding(.horizontal, 20)
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                        cell("\(cards)", L("بطاقة ذاكرتَها", "cards studied"), "rectangle.on.rectangle")
                        cell("\(exams)", L("اختبارًا", "exams"), "checkmark.rectangle.portrait")
                        cell(String(format: "%.1f", Double(seconds) / 3600), L("ساعة جلستَها", "hours spent"), "clock")
                        cell("\(answers)", L("جوابًا", "answers"), "hand.tap")
                    }
                    .padding(.horizontal, 16)
                    YearHeatmap(activity: act).padding(.horizontal, 16)
                    HStack {
                        Image(systemName: "flame.fill").foregroundStyle(theme.gold)
                        Text(L("\(streak(act)) يومًا متتابعًا", "\(streak(act))-day streak")).font(.plex(.headline)).foregroundStyle(theme.ink)
                    }
                    .padding(.horizontal, 20)
                }
                .padding(.bottom, 30)
            }
        }
    }

    private func cell(_ v: String, _ t: String, _ sym: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: sym).foregroundStyle(theme.gold)
            Text(v).font(.plex(size: 28, weight: .bold)).monospacedDigit().foregroundStyle(theme.ink)
            Text(t).font(.plex(.caption, weight: .semibold)).foregroundStyle(theme.inkSoft)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .surfaceCard()
    }

    private func streak(_ act: [String: [Int]]) -> Int {
        var n = 0
        var d = Date()
        while let v: [Int] = act[Activity.day(d)] {
            let answers: Int = v.first ?? 0, seconds: Int = v.count > 1 ? v[1] : 0
            guard answers + seconds > 0 else { break }
            n += 1
            d = Calendar.current.date(byAdding: .day, value: -1, to: d) ?? d
        }
        return n
    }
}

struct YearHeatmap: View {
    @Environment(\.theme) private var theme
    let activity: [String: [Int]]

    /// درجةُ اليوم من ٠ إلى ٤ نسبةً إلى أنشط أيّامه
    private func level(_ day: Date, _ top: Int) -> Int {
        let v: Int = activity[Activity.day(day)]?.first ?? 0
        if v == 0 { return 0 }
        let part: Double = Double(v) / Double(top) * 3.99
        return min(4, 1 + Int(part))
    }

    var body: some View {
        let weeks = 53
        let cal: Calendar = {
            var c = Calendar(identifier: .gregorian)
            c.firstWeekday = 7 // السبت
            return c
        }()
        let today = cal.startOfDay(for: .now)
        let startOfWeek = cal.dateInterval(of: .weekOfYear, for: today)?.start ?? today
        let first = cal.date(byAdding: .weekOfYear, value: -(weeks - 1), to: startOfWeek) ?? today
        let maxV = max(1, activity.values.map { $0.first ?? 0 }.max() ?? 1)
        return VStack(alignment: .leading, spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 3) {
                    ForEach(0..<weeks, id: \.self) { w in
                        VStack(spacing: 3) {
                            ForEach(0..<7, id: \.self) { d in
                                let day: Date = cal.date(byAdding: .day, value: w * 7 + d, to: first) ?? today
                                let tint: Color = day > today ? Color.clear : theme.heat(level(day, maxV))
                                RoundedRectangle(cornerRadius: 2.5).fill(tint).frame(width: 11, height: 11)
                            }
                        }
                    }
                }
                .padding(.vertical, 4)
            }
            .defaultScrollAnchor(.trailing)
            HStack(spacing: 4) {
                Text(L("أقل", "Less")).font(.plex(.caption2)).foregroundStyle(theme.inkSoft)
                ForEach(0..<5, id: \.self) { RoundedRectangle(cornerRadius: 2).fill(theme.heat($0)).frame(width: 10, height: 10) }
                Text(L("أكثر", "More")).font(.plex(.caption2)).foregroundStyle(theme.inkSoft)
            }
        }
        .padding(14)
        .surfaceCard()
    }
}
