import SwiftUI

/// مساهمة «الميدان» مفتوحة. على سطح المكتب المساحات جنبًا إلى جنب؛ على الجوال مساحةٌ واحدة في المرّة
/// ومبدّلٌ بأيقونات المساحات الأربع (مراجع · ملخصات · بنوك · شروح) — نفس مفاتيح «الشقوق» في الموقع.
struct PackView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    let post: Post
    let course: Course
    let community: Community
    let store: CourseStore

    @State private var area: PackArea = .summary
    @State private var study: StudyLaunch? = nil
    @State private var setup: StudyLaunch? = nil
    @State private var pdf: ReferenceFile? = nil
    @State private var comments: CommentsStore? = nil

    private var pack: PackData { PackData(post.data, videosPost: post.section == .videos ? post.data : nil) }

    var body: some View {
        let p = pack
        NavigationStack {
            ZStack {
                ScreenBackground()
                VStack(spacing: 0) {
                    areaBar(p)
                    Group {
                        switch area {
                        case .references: ReferencesArea(files: p.references) { pdf = $0 }
                        case .summary: NodeTreeArea(nodes: p.summary, kind: .summary, community: community) { nodes, title in
                            study = StudyLaunch(title: title, nodes: nodes, mode: PackData.studiesAsCards(nodes, summary: true) ? .cards : .quiz)
                        }
                        case .bank: NodeTreeArea(nodes: p.bank, kind: .bank, community: community) { nodes, title in
                            setup = StudyLaunch(title: title, nodes: nodes, mode: PackData.studiesAsCards(nodes, summary: false) ? .cards : .quiz)
                        }
                        case .videos: VideosArea(videos: p.videos.videos)
                        }
                    }
                    .transition(.asymmetric(insertion: .move(edge: .bottom).combined(with: .opacity), removal: .opacity))
                    .id(area)
                }
            }
            .navigationTitle(p.title ?? course.displayName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Image(systemName: "xmark") }.accessibilityLabel(L("إغلاق", "Close"))
                }
                ToolbarItem(placement: .principal) {
                    HStack(spacing: 6) {
                        AvatarView(name: post.u?.name, img: post.u?.img, size: 22)
                        Text(post.authorName).font(.plex(.footnote, weight: .bold)).foregroundStyle(theme.ink)
                    }
                }
            }
            .environment(\.commentsStore, comments)
            .task {
                if comments == nil { let c = CommentsStore(community: community, postID: post.id); comments = c; await c.load() }
            }
            .onAppear {
                if p.summary.isEmpty, !p.bank.isEmpty { area = .bank }
                else if p.summary.isEmpty, p.bank.isEmpty, !p.videos.isEmpty { area = .videos }
            }
            .sheet(item: $setup) { l in
                ExamSetupSheet(launch: l) { ready in
                    Task { try? await Task.sleep(for: .milliseconds(350)); study = ready }
                }
                .presentationDetents([.medium, .large])
                .themed(.community(community))
            }
            .fullScreenCover(item: $study) { s in
                StudySessionView(launch: s, community: community, code: course.code, postID: post.id)
                    .themed(.community(community))
            }
            .sheet(item: $pdf) { f in PDFSheet(file: f).themed(.community(community)) }
        }
    }

    private func areaBar(_ p: PackData) -> some View {
        HStack(spacing: 8) {
            ForEach(PackArea.allCases) { a in
                let n = Self.count(a, in: p)
                Button { withAnimation(Motion.pane) { area = a } } label: {
                    VStack(spacing: 3) {
                        Image(systemName: a.symbol).font(.system(size: 15, weight: .bold))
                        Text(a.title.now).font(.plex(size: 11, weight: .bold))
                        Text("\(n)").font(.plex(size: 10, weight: .semibold)).monospacedDigit().opacity(0.7)
                    }
                    .foregroundStyle(area == a ? theme.ink : theme.inkSoft)
                    .frame(maxWidth: .infinity).frame(height: 62)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(area == a ? Theme.color(a).opacity(0.22) : .clear))
                    .overlay(alignment: .bottom) { if area == a { Capsule().fill(Theme.color(a)).frame(width: 28, height: 3) } }
                }
                .buttonStyle(.plain)
                .opacity(n == 0 ? 0.45 : 1)
            }
        }
        .padding(8)
        .glassRounded(20)
        .padding(.horizontal, 12)
        .padding(.top, 6)
    }

    /// عدد كل مساحة — خارج بانيّ الواجهة (لا تعبير `switch` داخل `ForEach`)
    static func count(_ a: PackArea, in p: PackData) -> Int {
        switch a {
        case .references: return p.references.count
        case .summary: return p.summaryCount
        case .bank: return p.bankCount
        case .videos: return p.videos.videos.count
        }
    }
}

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

// MARK: - شجرة المجلدات (ملخصات/بنوك)

/// المجلدات كبسولاتٌ زجاجية بلونها (٨ ألوان) أو وجهها (إيموجي)، وتحتها أبناؤها.
/// من أيّ مجلد: «ذاكر هذه الرزمة» أو «اختبر نفسك».
struct NodeTreeArea: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    let nodes: [PackNode]
    let kind: Kind
    let community: Community
    var start: ([PackNode], String) -> Void
    enum Kind { case summary, bank }

    @State private var path: [PackNode.Folder] = []

    private var level: [PackNode] { path.last?.children ?? nodes }

    var body: some View {
        if nodes.isEmpty {
            EmptyHint(symbol: kind == .summary ? "doc.text" : "questionmark.square",
                      title: kind == .summary ? L("هنا يظهر الملخص", "The summary appears here") : L("بنك الأسئلة فارغ", "The question bank is empty"))
            Spacer()
        } else {
            ScrollView {
                // كسولٌ: كل بطاقةٍ بصورٍ WKWebView — لا تُبنى مئاتٌ منها دفعةً واحدة
                LazyVStack(alignment: .leading, spacing: 12) {
                    breadcrumb
                    startButton
                    let folders: [PackNode.Folder] = level.compactMap { n -> PackNode.Folder? in
                        if case .folder(let f) = n { return f }
                        return nil
                    }
                    if !folders.isEmpty {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 10)], spacing: 10) {
                            ForEach(folders, id: \.id) { f in folderCapsule(f) }
                        }
                    }
                    let leaves = level.filter { !$0.isFolder }
                    ForEach(leaves) { leaf in LeafRow(node: leaf, community: community) }
                }
                .padding(14)
            }
        }
    }

    private var breadcrumb: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                Button(L("الكل", "All")) { withAnimation(Motion.morph) { path.removeAll() } }
                    .font(.plex(.caption, weight: .bold)).foregroundStyle(path.isEmpty ? theme.ink : theme.tintText)
                ForEach(Array(path.enumerated()), id: \.offset) { i, f in
                    Image(systemName: "chevron.forward").font(.system(size: 9, weight: .bold)).foregroundStyle(theme.inkSoft)
                    Button(f.name) { withAnimation(Motion.morph) { path = Array(path.prefix(i + 1)) } }
                        .font(.plex(.caption, weight: .bold)).foregroundStyle(i == path.count - 1 ? theme.ink : theme.tintText).lineLimit(1)
                }
            }
        }
    }

    private var startButton: some View {
        let scope = path.last.map { [PackNode.folder($0)] } ?? nodes
        let asCards = PackData.studiesAsCards(scope, summary: kind == .summary)
        let n = asCards ? scope.cards.count : scope.questions.count
        let study = model.study(community)
        let due = scope.cards.filter { study.record($0.recordID).isDue && !study.record($0.recordID).isNew }.count
        let subtitle: String
        if asCards {
            let dueText: String = due > 0 ? " · " + L("مستحقة \(due)", "\(due) due") : ""
            subtitle = ArabicPlural.cards(n) + dueText
        } else {
            subtitle = ArabicPlural.questions(n)
        }
        return Button { start(scope, path.last?.name ?? L("الكل", "All")) } label: {
            HStack {
                Image(systemName: kind == .summary ? "rectangle.on.rectangle.angled" : "chart.pie.fill")
                VStack(alignment: .leading, spacing: 1) {
                    Text(kind == .summary ? L("ذاكر هذه الرزمة", "Study this pack") : L("اختبر نفسك", "Test yourself"))
                        .font(.plex(.subheadline, weight: .bold))
                    Text(subtitle)
                        .font(.plex(.caption, weight: .medium)).opacity(0.8)
                }
                Spacer()
                Image(systemName: "play.fill")
            }
            .padding(.horizontal, 16).frame(height: 56)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(theme.isDark ? AnyShapeStyle(Theme.pillGold) : AnyShapeStyle(theme.tint)))
            .foregroundStyle(theme.isDark ? Theme.pillInk : .white)
        }
        .buttonStyle(PressScale())
        .disabled(n == 0)
    }

    private func folderCapsule(_ f: PackNode.Folder) -> some View {
        let color = Theme.folderColors[(f.colorIndex ?? 0) % Theme.folderColors.count]
        let kids = [PackNode.folder(f)]
        let asCards = PackData.studiesAsCards(kids, summary: kind == .summary)
        let count = asCards ? kids.cards.count : kids.questions.count
        let study = model.study(community)
        let done = asCards ? kids.cards.filter { !study.record($0.recordID).isNew }.count : kids.questions.filter { !study.record($0.recordID).isNew }.count
        return Button { withAnimation(Motion.morph) { path.append(f) } } label: {
            HStack(spacing: 10) {
                ZStack {
                    Circle().trim(from: 0, to: count == 0 ? 0 : CGFloat(done) / CGFloat(count))
                        .stroke(color, style: StrokeStyle(lineWidth: 3, lineCap: .round)).rotationEffect(.degrees(-90))
                    Circle().stroke(color.opacity(0.2), lineWidth: 3)
                    if let e = f.emoji, e.count <= 2 { Text(e).font(.system(size: 16)) }
                    else { Image(systemName: "folder.fill").font(.system(size: 14)).foregroundStyle(color) }
                }
                .frame(width: 34, height: 34)
                VStack(alignment: .leading, spacing: 2) {
                    Text(f.name).font(.plex(.footnote, weight: .bold)).foregroundStyle(theme.ink).lineLimit(2).multilineTextAlignment(.leading)
                    Text("\(count)").font(.digits(size: 14)).monospacedDigit().foregroundStyle(theme.inkSoft)
                }
                Spacer(minLength: 0)
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(color.opacity(theme.isDark ? 0.16 : 0.12)))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(color.opacity(0.35), lineWidth: 0.8))
        }
        .buttonStyle(PressScale())
    }
}

/// بطاقة/سؤال/فيديو في القائمة — البطاقة تُقلب بالنقر
struct LeafRow: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    let node: PackNode
    let community: Community
    @Environment(\.commentsStore) private var comments
    @State private var flipped = false
    @State private var showComments = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            switch node {
            case .card(let c):
                HStack(alignment: .top) {
                    StageDot(record: model.study(community).record(c.recordID))
                    CardHTML(html: flipped ? c.displayBack : c.displayFront, fontSize: 15, lang: c.lang)
                }
            case .question(let q):
                Text(HTMLText.plain(q.stem) ?? "").font(.plex(.subheadline, weight: .semibold)).foregroundStyle(theme.ink)
                if flipped {
                    ForEach(Array(q.options.enumerated()), id: \.offset) { i, o in
                        HStack(alignment: .top, spacing: 6) {
                            Image(systemName: i == q.correct ? "checkmark.circle.fill" : "circle").foregroundStyle(i == q.correct ? Theme.ok : theme.inkSoft)
                            Text(HTMLText.plain(o) ?? o).font(.plex(.footnote)).foregroundStyle(theme.ink)
                        }
                    }
                    if let ex = q.explanation { Text(ex).font(.plex(.caption)).foregroundStyle(theme.inkSoft) }
                }
            default:
                Text(node.title).font(.plex(.subheadline)).foregroundStyle(theme.ink)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .surfaceCard(14)
        .contentShape(Rectangle())
        .onTapGesture { withAnimation(Motion.morph) { flipped.toggle() } }
        .overlay(alignment: .bottomTrailing) {
            if let comments {
                let n = comments.count(node.id)
                Button { showComments = true } label: {
                    Label("\(n)", systemImage: n > 0 ? "bubble.left.fill" : "bubble.left")
                        .font(.plex(.caption2, weight: .bold)).foregroundStyle(n > 0 ? theme.gold : theme.inkSoft)
                        .padding(8)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L("التعليقات", "Comments"))
            }
        }
        .sheet(isPresented: $showComments) {
            if let comments { CommentsSheet(store: comments, nid: node.id, title: node.title).themed(.community(community)) }
        }
        .accessibilityHint(L("انقر لقلب البطاقة", "Tap to flip"))
    }
}

struct StageDot: View {
    @Environment(\.theme) private var theme
    let record: SRSRecord
    var body: some View {
        Circle().fill(theme.stage(AcademiaModel.stage(record))).frame(width: 10, height: 10).padding(.top, 6)
            .accessibilityLabel(AcademiaModel.stage(record).label.now)
    }
}

// MARK: - المراجع والشروح

struct ReferencesArea: View {
    @Environment(\.theme) private var theme
    let files: [ReferenceFile]
    var open: (ReferenceFile) -> Void
    var body: some View {
        if files.isEmpty {
            EmptyHint(symbol: "quote.opening", title: L("لا مراجع في هذه المساهمة", "No references in this contribution"))
            Spacer()
        } else {
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 110), spacing: 14)], spacing: 18) {
                    ForEach(files) { f in
                        Button { open(f) } label: {
                            VStack(spacing: 6) {
                                RemoteImage(url: f.thumbURL) {
                                    ZStack { theme.tint.opacity(0.25); Image(systemName: "doc.richtext").font(.largeTitle).foregroundStyle(theme.tintText) }
                                }
                                .frame(width: 104, height: 140).clipShape(RoundedRectangle(cornerRadius: 6))
                                .shadow(color: .black.opacity(0.3), radius: 6, y: 4)
                                Text(f.name).font(.plex(.caption, weight: .bold)).foregroundStyle(theme.ink).lineLimit(2)
                                Text(f.kindLabel + (f.pages.map { " · \($0) " + L("صفحة", "p.") } ?? "")).font(.plex(.caption2)).foregroundStyle(theme.inkSoft)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(16)
            }
        }
    }
}

struct VideosArea: View {
    @Environment(\.theme) private var theme
    @Environment(\.openURL) private var openURL
    let videos: [PackNode.Video]
    @State private var playing: PackNode.Video? = nil
    var body: some View {
        if videos.isEmpty {
            EmptyHint(symbol: "play.rectangle", title: L("لا شروح بعد", "No explanations yet"))
            Spacer()
        } else {
            List(videos, id: \.id) { v in
                Button { playing = v } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "play.circle.fill").font(.title2).foregroundStyle(Theme.color(PackArea.videos))
                        VStack(alignment: .leading) {
                            Text(v.name).font(.plex(.subheadline, weight: .bold)).foregroundStyle(theme.ink)
                            if let d = v.duration { Text(Duration.seconds(d).formatted(.time(pattern: .minuteSecond))).font(.plex(.caption)).foregroundStyle(theme.inkSoft) }
                        }
                    }
                }
                .listRowBackground(theme.surface)
            }
            .scrollContentBackground(.hidden)
            .sheet(item: $playing) { v in VideoSheet(video: v) }
        }
    }
}

extension PackNode.Video: Identifiable {}



private struct CommentsStoreKey: EnvironmentKey { static let defaultValue: CommentsStore? = nil }
extension EnvironmentValues {
    var commentsStore: CommentsStore? {
        get { self[CommentsStoreKey.self] }
        set { self[CommentsStoreKey.self] = newValue }
    }
}
