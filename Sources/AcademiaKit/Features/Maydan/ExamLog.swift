import SwiftUI

/// سجلُّ الاختبارات في مساحة البنك: اختباراتُ هذه المساهمة المكتملة، الأحدثُ أوّلًا — نسبةٌ ثمّ «ك من ن» ثمّ متى ثمّ مجلداتُها. وضغطُ السطر يراجعها
struct ExamLog: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    let entry: MaydanEntry
    let community: Community
    let size: CGSize
    let foot: CGFloat
    let open: (ExamRecord) -> Void

    var body: some View {
        let study = model.study(community)
        let xs = study.exams.filter { $0.pid == entry.post.id && $0.done && !$0.ans.isEmpty }
        Group {
            if xs.isEmpty {
                VStack(spacing: 11) {
                    GlyphIcon("x-hist", size: 36).foregroundStyle(PackArea.bank.tone(theme.isDark).opacity(0.85))
                    Text(L("ما اختبرت نفسك بعد", "You haven't tested yourself yet")).font(.postText(size: 14, weight: .medium)).foregroundStyle(theme.pack.soft)
                }
                .frame(width: size.width, height: size.height)
            } else {
                let tops = tops
                ScrollView(.vertical, showsIndicators: false) {
                    LazyVStack(spacing: 2) { ForEach(xs) { e in row(e, tops) } }
                        .padding(.horizontal, 6).padding(.top, 44).padding(.bottom, foot)
                }
                .frame(width: size.width, height: size.height)
            }
        }
        .task { await study.pullExams() }
    }

    /// مجلداتُ الصفّ الأوّل بترتيبها، وما في كلٍّ منها من بطائق
    private var tops: [(folder: PackNode.Folder, ids: Set<String>)] {
        (entry.pack.bank + entry.pack.summary).compactMap { n in
            guard case .folder(let f) = n else { return nil }
            var ids = Set<String>()
            for l in n.flatLeaves {
                ids.insert(l.id)
                if case .card(let c) = l { ids.insert(c.recordID) }
            }
            return (f, ids)
        }
    }

    private func row(_ e: ExamRecord, _ tops: [(folder: PackNode.Folder, ids: Set<String>)]) -> some View {
        let s = e.score(whole: true)
        let seen = Set(e.ans.map(\.cid))
        let fs = tops.filter { !$0.ids.isDisjoint(with: seen) }.map(\.folder)
        return Button { open(e) } label: {
            HStack(spacing: 9) {
                ScoreFill(score: s)
                ScoreBox(text: s.text, strong: true)
                ScoreBox(text: SiteDate.when(e.ts))
                // وإن ضاق السطرُ بأسمائها بقيت أيقوناتُها
                ViewThatFits(in: .horizontal) {
                    chips(fs, named: true)
                    if fs.count > 1 { chips(fs, named: false) }
                    chips(fs, named: true, cut: true)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8).padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading).clipped()
            .contentShape(Rectangle())
        }
        .buttonStyle(PressScale())
        .contextMenu {
            Button(role: .destructive) { withAnimation(Motion.morph) { model.study(community).deleteExam(e.id) } } label: { Label(L("حذف من القائمة", "Remove from list"), systemImage: "trash") }
        }
    }

    private func chips(_ fs: [PackNode.Folder], named: Bool, cut: Bool = false) -> some View {
        HStack(spacing: 5) {
            ForEach(fs.count > 3 ? Array(fs.prefix(2)) : fs, id: \.id) { f in chip(f, named: named, cut: cut) }
            if fs.count > 3 { ScoreBox(text: "+\(fs.count - 2)") }
        }
    }
    private func chip(_ f: PackNode.Folder, named: Bool, cut: Bool) -> some View {
        HStack(spacing: 5) {
            FolderMark(color: Theme.folder(f), size: 16)
            if named {
                Text(f.name.trimmingCharacters(in: .whitespaces)).font(.postText(size: 12.5, weight: .medium)).foregroundStyle(ExamInk(theme.isDark).text).lineLimit(1)
                    .fixedSize(horizontal: !cut, vertical: false)
            }
        }
        .padding(.horizontal, 9).frame(height: 28)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(ExamInk(theme.isDark).box))
    }
}
