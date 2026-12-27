import SwiftUI

struct StudyLaunch: Identifiable {
    let id = UUID()
    let title: String
    let nodes: [PackNode]
    let mode: Mode
    var options = ExamOptions()
    enum Mode { case cards, quiz }
}

/// إعدادات «اختبر نفسك» — مختصرةً من نافذة الموقع: النطاق · العدد · الترتيب · المؤقّت · السجلّ
struct ExamOptions: Hashable {
    enum Scope: String, CaseIterable, Identifiable { case all, unseen, wrong
        var id: String { rawValue }
        var label: L10n.Pair {
            switch self {
            case .all: .init("كل الأسئلة", "All questions")
            case .unseen: .init("ما لم أره", "Not seen yet")
            case .wrong: .init("ما أخطأت فيه", "Ones I got wrong")
            }
        }
    }
    var scope: Scope = .all
    var limit: Int = 20
    var random = true
    var timer = false
    var secondsPerQuestion = 45
    var record = true
}

struct ExamSetupSheet: View {
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    let launch: StudyLaunch
    var start: (StudyLaunch) -> Void
    @State private var o = ExamOptions()

    var body: some View {
        let total = launch.mode == .quiz ? launch.nodes.questions.count : launch.nodes.cards.count
        NavigationStack {
            Form {
                SwiftUI.Section(L("البطائق المحددة", "Selected items")) {
                    Picker(L("النطاق", "Scope"), selection: $o.scope) { ForEach(ExamOptions.Scope.allCases) { Text($0.label.now).tag($0) } }
                    Stepper(L("العدد: \(min(o.limit, total)) من \(total)", "Count: \(min(o.limit, total)) of \(total)"), value: $o.limit, in: 1...max(1, total))
                    Toggle(L("ترتيب عشوائي", "Random order"), isOn: $o.random)
                }
                SwiftUI.Section(L("المؤقت", "Timer")) {
                    Toggle(L("مؤقّت لكل سؤال", "Timer per question"), isOn: $o.timer)
                    if o.timer { Stepper(L("\(o.secondsPerQuestion) ثانية", "\(o.secondsPerQuestion) s"), value: $o.secondsPerQuestion, in: 10...300, step: 5) }
                }
                SwiftUI.Section {
                    Toggle(L("سجّل في منحنى الذاكرة", "Record into memory curve"), isOn: $o.record)
                } header: { Text(L("السجل", "Record")) } footer: { Text(L("ما لم تُجب عنه يُحسب خطأً.", "Unanswered counts as wrong.")) }
            }
            .navigationTitle(L("اختبر نفسك", "Test yourself"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(L("إلغاء", "Cancel")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(L("ابدأ", "Start")) { var l = launch; l.options = o; dismiss(); start(l) }.bold()
                }
            }
        }
        .onAppear { o.limit = min(20, max(1, total)) }
    }
}

extension PackNode.Video: Identifiable {}
