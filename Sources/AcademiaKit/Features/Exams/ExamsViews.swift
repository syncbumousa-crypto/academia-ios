import SwiftUI

/// «الاختبارات»: سجلّ كل اختبار بدأته — النسبة والمدّة والصواب والخطأ، و«أكمل» أو «أعد».
struct PastExamsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    let community: Community
    @Binding var showAccount: Bool

    var body: some View {
        let study = model.study(community)
        ZStack {
            ScreenBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    SpaceHeader(title: community.brand.now, showAccount: $showAccount)
                    Text(L("الاختبارات", "Exams")).font(.plex(.largeTitle)).foregroundStyle(theme.ink).padding(.horizontal, 20)
                    if study.exams.isEmpty {
                        EmptyHint(symbol: "checkmark.rectangle.portrait", title: L("لم تبدأ اختبارًا بعد.", "You haven't started an exam yet."),
                                  subtitle: L("افتح «الميدان» في أي مادة واختر «اختبر نفسك».", "Open «The Field» in any course and choose «Test yourself»."))
                    }
                    ForEach(study.exams) { e in ExamRow(exam: e, community: community).padding(.horizontal, 16) }
                }
                .padding(.bottom, 30)
            }
            .refreshable { await study.sync() }
        }
    }
}

struct ExamRow: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    let exam: ExamRecord
    let community: Community
    @State private var confirm = false

    var body: some View {
        let course = model.catalog(community).course(exam.code)
        HStack(spacing: 14) {
            ZStack {
                Circle().stroke(theme.ink.opacity(0.1), lineWidth: 5)
                Circle().trim(from: 0, to: CGFloat(exam.percent) / 100).stroke(exam.percent >= 60 ? Theme.ok : Theme.warn, style: StrokeStyle(lineWidth: 5, lineCap: .round)).rotationEffect(.degrees(-90))
                Text("\(exam.percent)%").font(.plex(.caption, weight: .bold)).monospacedDigit().foregroundStyle(theme.ink)
            }
            .frame(width: 52, height: 52)
            VStack(alignment: .leading, spacing: 3) {
                Text(course?.displayName ?? exam.code).font(.plex(.subheadline, weight: .bold)).foregroundStyle(theme.ink)
                Text(exam.title).font(.plex(.caption)).foregroundStyle(theme.inkSoft).lineLimit(1)
                HStack(spacing: 10) {
                    Text("✓ \(exam.right) " + L("صواب", "right")).foregroundStyle(Theme.ok)
                    Text("✗ \(exam.wrong) " + L("خطأ", "wrong")).foregroundStyle(Theme.danger)
                    Text(exam.started.formatted(.relative(presentation: .named))).foregroundStyle(theme.inkSoft)
                }
                .font(.plex(.caption2, weight: .semibold))
            }
            Spacer()
            Text(exam.isComplete ? L("مكتمل", "Complete") : L("لم يكتمل", "Incomplete"))
                .font(.plex(size: 10, weight: .bold)).padding(.horizontal, 8).frame(height: 22)
                .background(Capsule().fill((exam.isComplete ? Theme.ok : Theme.warn).opacity(0.18))).foregroundStyle(theme.ink)
        }
        .padding(14)
        .surfaceCard()
        .contextMenu {
            Button(role: .destructive) { confirm = true } label: { Label(L("حذف من القائمة", "Remove from list"), systemImage: "trash") }
        }
        .confirmationDialog(L("حذف هذا الاختبار من القائمة؟", "Remove this exam from the list?"), isPresented: $confirm, titleVisibility: .visible) {
            Button(L("حذف", "Delete"), role: .destructive) { model.study(community).deleteExam(exam.id) }
        }
    }
}

struct ComExam: Identifiable { let community: Community; let exam: ExamRecord; var id: String { community.rawValue + exam.id } }

/// في الأساس: اختبارات كل المجتمعات معًا
struct AllExamsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    @Binding var showAccount: Bool
    var body: some View {
        ZStack {
            ScreenBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    SpaceHeader(title: L("أكاديميا", "Academia"), showAccount: $showAccount)
                    Text(L("الاختبارات", "Exams")).font(.plex(.largeTitle)).foregroundStyle(theme.ink).padding(.horizontal, 20)
                    let all = Community.allCases.flatMap { c in model.study(c).exams.map { ComExam(community: c, exam: $0) } }.sorted { $0.exam.started > $1.exam.started }
                    if all.isEmpty {
                        EmptyHint(symbol: "checkmark.rectangle.portrait", title: L("لم تبدأ اختبارًا بعد.", "You haven't started an exam yet."))
                    }
                    ForEach(all) { pair in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(pair.community.name.now).font(.plex(.caption, weight: .bold)).foregroundStyle(theme.inkSoft).padding(.horizontal, 20)
                            ExamRow(exam: pair.exam, community: pair.community).padding(.horizontal, 16)
                        }
                    }
                }
                .padding(.bottom, 30)
            }
        }
    }
}

// MARK: - إحصائياتي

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
                    Text(L("إحصائياتي", "My stats")).font(.plex(.largeTitle)).foregroundStyle(theme.ink).padding(.horizontal, 20)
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
        while let v = act[Activity.day(d)], (v.first ?? 0) + (v.dropFirst().first ?? 0) > 0 {
            n += 1
            d = Calendar.current.date(byAdding: .day, value: -1, to: d) ?? d
        }
        return n
    }
}

struct YearHeatmap: View {
    @Environment(\.theme) private var theme
    let activity: [String: [Int]]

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
                                let day = cal.date(byAdding: .day, value: w * 7 + d, to: first) ?? today
                                let v = activity[Activity.day(day)]?.first ?? 0
                                let lvl = v == 0 ? 0 : min(4, 1 + Int(Double(v) / Double(maxV) * 3.99))
                                RoundedRectangle(cornerRadius: 2.5).fill(day > today ? Color.clear : theme.heat(lvl)).frame(width: 11, height: 11)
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
