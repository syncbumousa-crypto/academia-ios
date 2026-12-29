import SwiftUI

/// ما يُكتب في مربّعٍ من مربّعات الركن
struct NookEdit: Identifiable {
    let cell: NookCell
    let draft: EditDraft
    var id: String { cell.rawValue }
}

/// نافذةُ البنود: مساهمتي في القسم تُكتب فوق، وتحتها ما كتبه غيري فيه — تُؤخذ بنودُه بلمسة (‎openNookPicker‎)
struct NookEditor: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    let edit: NookEdit
    let facts: NookFacts

    var body: some View {
        let d = edit.draft, others = theirs
        VStack(spacing: 0) {
            HStack {
                Text(edit.cell.invite).font(.display(size: 18, weight: .bold)).foregroundStyle(theme.ink)
                Spacer()
                Button { close() } label: { GlyphIcon("nav-x", size: 18).foregroundStyle(theme.inkSoft).frame(width: 40, height: 40).contentShape(Rectangle()) }
                    .buttonStyle(PressScale()).accessibilityLabel(L("إغلاق", "Close"))
            }
            .padding(.leading, 20).padding(.trailing, 10).padding(.top, 14)
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    EditCard(draft: d, store: facts.store, asks: false, done: { finished() }) { dismiss() }
                        .padding(.horizontal, 14).zIndex(5)
                    if !others.isEmpty {
                        Text(L("كتبه غيرك", "What others wrote")).font(.postText(size: 13.5, weight: .bold)).foregroundStyle(theme.inkSoft).padding(.horizontal, 20).padding(.top, 6)
                        VStack(spacing: 10) { ForEach(others) { p in NookOther(cell: edit.cell, post: p, course: facts.course, entry: entry(p)) { take(p) } } }.padding(.horizontal, 14)
                    } else if edit.cell == .doc, facts.store.teachers.isEmpty == false, d.text("n").isEmpty {
                        Text(L("اختر الدكتور من البند الأول، وتظهر لك هنا مساهماته.", "Pick the instructor in the first field and what others wrote about them shows here."))
                            .font(.postText(size: 13, weight: .medium)).foregroundStyle(theme.inkSoft).padding(.horizontal, 20)
                    }
                }
                .padding(.bottom, 30)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .background(theme.bg.ignoresSafeArea())
    }

    /// في الدكتور: مساهماتُ المختار وحدَه
    private var theirs: [Post] {
        let me = facts.me, all = facts.store.posts(for: edit.cell.tab, me: me).filter { $0.uid != me && !DemoPosts.owns($0.id) }
        return edit.cell == .doc ? all.filter { entry($0) != nil } : all
    }
    private func entry(_ p: Post) -> DoctorEntry? {
        guard edit.cell == .doc else { return nil }
        let k = DoctorEntry.key(edit.draft.text("n"))
        guard !k.isEmpty else { return nil }
        let rows = p.data?["docs"]?.array ?? []
        return rows.enumerated().first { DoctorEntry.key($0.element["n"]?.string ?? "") == k && !EditDraft.emptyDoctor($0.element) }.map { DoctorEntry($0.element, fallbackID: "\(p.id)-\($0.offset)") }
    }

    private func take(_ p: Post) {
        var from = p.data
        if edit.cell == .doc {
            let k = DoctorEntry.key(edit.draft.text("n"))
            from = (p.data?["docs"]?.array ?? []).first { DoctorEntry.key($0["n"]?.string ?? "") == k }
        }
        withAnimation(Motion.morph) { edit.draft.borrow(from) }
    }

    private func close() {
        if !edit.draft.canFinish { edit.draft.forget() }
        dismiss()
    }

    /// والدكتورُ الذي كتبتَ بنودَه هو دكتورُ ترمك
    private func finished() {
        guard edit.cell == .doc else { return }
        let k = DoctorEntry.key(edit.draft.text("n"))
        let rows = facts.store.mine(.doc, me: facts.me)?.data?["docs"]?.array ?? []
        if let id = rows.first(where: { DoctorEntry.key($0["n"]?.string ?? "") == k })?["id"]?.string { facts.mark(["docDr"], .string(id), now: true) }
    }
}

/// مساهمةُ غيري في البند، وزرُّ أخذها
private struct NookOther: View {
    @Environment(\.theme) private var theme
    let cell: NookCell
    let post: Post
    let course: Course
    let entry: DoctorEntry?
    let take: () -> Void
    @State private var expanded = false
    @State private var taken = 0
    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 8) {
                AvatarView(name: post.authorName, img: post.u?.img, size: 26)
                Text(verbatim: post.authorName).font(.postText(size: 13, weight: .bold)).foregroundStyle(theme.ink).lineLimit(1)
                Spacer(minLength: 0)
                Button { taken += 1; take() } label: {
                    Text(taken > 0 ? L("أخذتها", "Taken") : L("خذ بنودها", "Use these")).font(.postText(size: 12.5, weight: .bold)).foregroundStyle(theme.isDark ? theme.gold : Color(hex: 0x8a6a1f))
                        .padding(.horizontal, 13).frame(height: 30).background(Capsule().fill(theme.gold.opacity(0.16))).contentShape(Capsule().inset(by: -6))
                }
                .buttonStyle(PressScale())
                .sensoryFeedback(.success, trigger: taken)
            }
            switch cell {
            case .info: InfoPeek(data: InfoData(post.data), course: course, expanded: $expanded)
            case .abs: AbsPeek(data: AbsView(post.data))
            case .grade: GradePeek(data: GradeData(post.data))
            case .doc: if let entry { NookDoctorTags(entry: entry) }
            case .src: EmptyView()
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(theme.surface))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(theme.border.opacity(0.8), lineWidth: 0.8))
    }
}

extension EditDraft {
    /// بنودُ مساهمةٍ أخرى تحلّ محلَّ ما عندي — وما خلا فيها لا يمحو شيئًا
    func borrow(_ d: JSONValue?) {
        guard let d = d?.object else { return }
        let keys: [String]
        switch tab {
        case .info: keys = ["book", "bookImg", "type", "lang", "rel", "topics", "desc", "descH"]
        case .abs: keys = ["free", "dedFrom", "dedAmt", "dn", "late"]
        case .grade: keys = ["method", "base", "items", "note", "noteH"]
        case .doc: keys = ["e", "bld", "room", "hours", "teach", "grade", "d", "dH"]
        default: keys = []
        }
        var f = fields
        for k in keys {
            guard let v = d[k], !v.isNull, v.string?.isEmpty != true, v.array?.isEmpty != true else { continue }
            f[k] = v
        }
        fields = f
    }
}
