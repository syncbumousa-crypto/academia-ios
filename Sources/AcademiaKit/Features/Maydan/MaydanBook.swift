import SwiftUI
import PDFKit
import UniformTypeIdentifiers

/// ملفّاتُ المراجع: تُجلب مرّةً وتُحفظ على الجهاز بمفتاحها، ونسخةُ القارئ من المصدر المحميّ تُحفظ له وحدَه
@MainActor
@Observable
final class BookShelf {
    static let shared = BookShelf()

    enum Phase { case waiting, loading, ready(PDFDocument), failed }
    private(set) var phases: [String: Phase] = [:]

    private static let dir: URL = {
        let d = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("books", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }()
    /// نسخُ القارئ: لا يمحوها النظام
    private static let own: URL = {
        let d = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("sources", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }()

    func phase(_ f: ReferenceFile) -> Phase { phases[f.id] ?? .waiting }

    func document(_ f: ReferenceFile) -> PDFDocument? { if case .ready(let d) = phase(f) { return d }; return nil }

    /// محميٌّ ولم يرفع القارئُ نسختَه
    func isHidden(_ f: ReferenceFile) -> Bool {
        guard f.isProtected else { return false }
        if case .ready = phase(f) { return false }
        return !FileManager.default.fileExists(atPath: Self.own.appendingPathComponent(f.id + ".pdf").path)
    }

    func load(_ f: ReferenceFile) async {
        switch phase(f) { case .loading, .ready: return; default: break }
        let mine = Self.own.appendingPathComponent(f.id + ".pdf")
        if let d = PDFDocument(url: mine) { phases[f.id] = .ready(d); return }
        if f.isProtected { await unlock(f, into: mine); return }
        guard let url = f.url else { return }
        let local = Self.dir.appendingPathComponent(f.id + ".pdf")
        if let d = PDFDocument(url: local) { phases[f.id] = .ready(d); return }
        phases[f.id] = .loading
        do {
            let (data, resp) = try await URLSession.shared.data(from: url)
            if (resp as? HTTPURLResponse)?.statusCode == 200, let d = PDFDocument(data: data) {
                try? data.write(to: local, options: .atomic)
                phases[f.id] = .ready(d)
            } else { phases[f.id] = .failed }
        } catch { phases[f.id] = .failed }
    }

    /// كتابٌ محميٌّ لمن له حقٌّ فيه (صاحبُه، أو من رفع نسختَه من قبل): الخادمُ يعطيه رابطًا يعيش دقيقة
    private func unlock(_ f: ReferenceFile, into mine: URL) async {
        struct R: Decodable { let url: String }
        guard let h = f.hash, TokenStore.shared.token != nil else { return }
        guard let r: R = try? await APIClient.shared.json(.init(path: "/books", query: [.init(name: "h", value: h)])), let u = URL(string: r.url) else { return }
        phases[f.id] = .loading
        guard let (data, _) = try? await URLSession.shared.data(from: u), let d = PDFDocument(data: data) else { phases[f.id] = .waiting; return }
        try? data.write(to: mine, options: .atomic)
        phases[f.id] = .ready(d)
    }

    /// ملفٌّ أضافه صاحبُ المساهمة للتوّ: يُفتح من جهازه بلا انتظار
    func adopt(_ id: String, _ data: Data) {
        guard let d = PDFDocument(data: data) else { return }
        try? data.write(to: Self.own.appendingPathComponent(id + ".pdf"), options: .atomic)
        phases[id] = .ready(d)
    }

    func bytes(_ f: ReferenceFile) async -> Data? {
        await load(f)
        for u in [Self.own.appendingPathComponent(f.id + ".pdf"), Self.dir.appendingPathComponent(f.id + ".pdf")] { if let d = try? Data(contentsOf: u) { return d } }
        return document(f)?.dataRepresentation()
    }

    /// يحفظ نسخةَ القارئ — ‎false‎: ليس ‎PDF‎
    func keep(_ f: ReferenceFile, from url: URL) -> Bool {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url), let d = PDFDocument(data: data) else { return false }
        try? data.write(to: Self.own.appendingPathComponent(f.id + ".pdf"), options: .atomic)
        phases[f.id] = .ready(d)
        return true
    }
}

extension HighlightMark {
    var tint: RGB {
        switch color {
        case "g": return RGB(169 / 255, 220 / 255, 176 / 255)
        case "b": return RGB(168 / 255, 205 / 255, 238 / 255)
        case "p": return RGB(244 / 255, 182 / 255, 200 / 255)
        default: return RGB(246 / 255, 214 / 255, 120 / 255)
        }
    }
}

// MARK: - لوحُ المراجع

struct BookPane: View {
    @Environment(\.theme) private var theme
    let entry: MaydanEntry
    let state: MaydanState
    let size: CGSize
    let foot: CGFloat
    let touch: Bool
    @State private var picking = false
    @State private var bad = false

    var body: some View {
        let shelf = BookShelf.shared
        Group {
            if let f = state.file {
                let hidden = shelf.isHidden(f)
                ZStack {
                    if state.bookOpen, let doc = shelf.document(f) {
                        BookReader(document: doc, marks: entry.pack.marks.filter { $0.source == f.suffix }, mode: state.bookMode, page: Binding(get: { state.page }, set: { state.page = $0 }),
                                   dark: theme.isDark, framed: state.framed, tool: state.editing ? state.tool : nil, ink: state.ink(state.tool ?? .pen),
                                   onMark: { m in
                                       state.focus = .references
                                       if let d = state.draft { withAnimation(Motion.micro) { d.toggleMark(m) } } else { state.show(mark: m) }
                                   },
                                   onDraw: { n in withAnimation(Motion.micro) { state.draft?.addMark(n) } },
                                   onBlank: { if !state.framed.isEmpty { withAnimation(Motion.micro) { state.framed = [] } } })
                            .padding(.top, 34).padding(.horizontal, 6)
                            .padding(.bottom, foot > 20 ? 40 : 10)
                            .overlay(alignment: .bottom) { pager(doc).padding(.bottom, foot > 20 ? 9 : 12) }
                            .transition(.asymmetric(insertion: .opacity.combined(with: .scale(scale: 0.86)), removal: .opacity))
                    } else {
                        closed(f, hidden: hidden).transition(.asymmetric(insertion: .opacity, removal: .opacity.combined(with: .scale(scale: 1.2))))
                    }
                    if hidden { protection(f).padding(.bottom, foot > 20 ? 46 : 14).frame(maxHeight: .infinity, alignment: .bottom) }
                }
                .task(id: f.id) { await shelf.load(f) }
                .overlay(alignment: .top) {
                    if state.bookOpen, state.editing, let t = state.tool, shelf.document(f) != nil {
                        Text(t == .pen ? L("اسحب على النص لتظلّله", "Drag over the text to highlight it") : L("اسحب مستطيلًا حول ما تريد", "Drag a box around the area"))
                            .font(.postText(size: 11.5, weight: .bold)).foregroundStyle(theme.pack.soft).lineLimit(1)
                            .padding(.top, 11).padding(.horizontal, 44)
                            .allowsHitTesting(false).transition(.opacity)
                    }
                }
            } else {
                Text(L("لا مصادر في هذه المساهمة", "No sources in this contribution")).font(.postText(size: 14, weight: .semibold)).foregroundStyle(theme.pack.soft)
            }
        }
        .frame(width: size.width, height: size.height)
        .fileImporter(isPresented: $picking, allowedContentTypes: [.pdf]) { r in
            guard case .success(let u) = r, let f = state.file else { return }
            bad = !shelf.keep(f, from: u)
            if !bad { withAnimation(Motion.pane) { state.bookOpen = true } }
        }
    }

    private func closed(_ f: ReferenceFile, hidden: Bool) -> some View {
        let k = min(1.7, max(0.72, min((size.width - 40) / 262, (size.height - foot - 70) / 205)))
        return Button {
            if hidden { picking = true; return }
            withAnimation(Motion.pane) { state.bookOpen = true }
            Task { await BookShelf.shared.load(f) }
        } label: {
            VStack(spacing: 16) {
                ClosedBook(file: f, faded: hidden).scaleEffect(k).frame(width: 262 * k, height: 196 * k)
                if case .loading = BookShelf.shared.phase(f), state.bookOpen { ProgressView().controlSize(.small) }
                else if case .failed = BookShelf.shared.phase(f) {
                    Text(L("تعذّر فتح الملف", "Couldn't open the file")).font(.postText(size: 12.5, weight: .semibold)).foregroundStyle(theme.pack.soft)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PressScale())
        .padding(.bottom, hidden ? 90 : foot * 0.5)
        .accessibilityLabel(L("افتح \(f.title)", "Open \(f.title)"))
    }

    private func pager(_ doc: PDFDocument) -> some View {
        HStack(spacing: 4) {
            Text(verbatim: "\(min(state.page + 1, max(1, doc.pageCount))) / \(doc.pageCount)").font(.postText(size: 12, weight: .bold)).monospacedDigit()
        }
        .foregroundStyle(theme.pack.count)
        .padding(.horizontal, 10).frame(height: 24)
        .background(Capsule().fill(theme.pack.pane.opacity(0.92)))
        .environment(\.layoutDirection, .leftToRight)
        .allowsHitTesting(false)
    }

    /// قفلٌ فالرسالةُ فالزرّ — كما في الموقع
    private func protection(_ f: ReferenceFile) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 9) {
                GlyphIcon("lock", size: 17).foregroundStyle(theme.pack.gold).padding(.top, 1)
                Text(bad ? L("الملف ليس PDF", "Not a PDF file")
                     : L("المصدر مخفي لحقوق الطبع، حمّل نسختك ليظهر وتظهر معه التظليلات.", "The source is hidden for copyright — upload your copy to show it, with the highlights."))
                    .font(.postText(size: 12.5, weight: .semibold)).foregroundStyle(theme.pack.name).lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Button { picking = true } label: {
                HStack(spacing: 7) { GlyphIcon("upload", size: 16); Text(L("ارفع الملف PDF", "Upload the PDF")).font(.postText(size: 13, weight: .bold)) }
                    .foregroundStyle(theme.isDark ? Color(hex: 0x16262a) : .white)
                    .frame(maxWidth: .infinity).frame(height: 38)
                    .background(Capsule().fill(PackArea.references.tone(theme.isDark)))
            }
            .buttonStyle(PressScale())
        }
        .padding(13)
        .frame(maxWidth: 330)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(theme.isDark ? Color(hex: 0x323d40) : .white).shadow(color: .black.opacity(0.22), radius: 12, y: 6))
        .padding(.horizontal, 12)
    }
}

/// كتابٌ مغلقٌ على الطاولة كما في الموقع: غلافُه الصفحةُ الأولى، وحوافُّ ورقه، وظلُّه
struct ClosedBook: View {
    @Environment(\.theme) private var theme
    let file: ReferenceFile
    var faded = false

    // محاورُ الغلاف في الرسم: عرضُه يصعد يمينًا، وطولُه ينزل يمينًا
    private struct Axis { let dx: CGFloat; let dy: CGFloat }
    private let ex = Axis(dx: 0.724, dy: -0.689), ey = Axis(dx: 0.872, dy: 0.487)
    private let w: CGFloat = 113, h: CGFloat = 187, t: CGFloat = 9
    private let o = CGPoint(x: 12, y: 86)

    private func at(_ x: CGFloat, _ y: CGFloat, _ drop: CGFloat = 0) -> CGPoint {
        CGPoint(x: o.x + x * ex.dx + y * ey.dx, y: o.y + x * ex.dy + y * ey.dy + drop)
    }

    private var tone: Color {
        // ‎rgb(29,63,73)‎ من بيانات الملفّ
        if let c = file.color {
            let n = c.split(whereSeparator: { !$0.isNumber }).compactMap { Double($0) }
            if n.count >= 3 { return Color(.sRGB, red: n[0] / 255, green: n[1] / 255, blue: n[2] / 255, opacity: 1) }
        }
        return Color(hex: 0x1d3f49)
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Canvas { ctx, _ in
                func quad(_ a: CGPoint, _ b: CGPoint, _ c: CGPoint, _ d: CGPoint) -> Path {
                    var p = Path(); p.move(to: a); p.addLine(to: b); p.addLine(to: c); p.addLine(to: d); p.closeSubpath(); return p
                }
                var s = ctx
                s.addFilter(.blur(radius: 5))
                s.fill(quad(at(-3, -14, t), at(w, -14, t), at(w, h * 0.93, t + 14), at(-14, h * 0.93, t + 14)), with: .color(.black.opacity(0.42)))
                // الغلافُ السفليّ ثمّ الورق
                ctx.fill(quad(at(-2, -1, t + 3), at(w + 2, -1, t + 3), at(w + 2, h + 2, t + 3), at(-2, h + 2, t + 3)), with: .color(tone))
                ctx.fill(quad(at(-2, -1, t + 3), at(w + 2, -1, t + 3), at(w + 2, h + 2, t + 3), at(-2, h + 2, t + 3)), with: .color(.black.opacity(0.28)))
                ctx.fill(quad(at(0, 0), at(0, h), at(0, h, t), at(0, 0, t)), with: .color(Color(hex: 0xd6cfbf)))
                ctx.fill(quad(at(0, h), at(w, h), at(w, h, t), at(0, h, t)), with: .color(Color(hex: 0xe9e4d4)))
            }
            cover
                .frame(width: w + 3, height: h + 3)
                .clipped()
                .overlay(LinearGradient(colors: [.white.opacity(0.1), .clear, .black.opacity(0.12)], startPoint: .topLeading, endPoint: .bottomTrailing))
                .overlay(Rectangle().strokeBorder(.white.opacity(0.08), lineWidth: 0.7))
                .overlay { if faded { Rectangle().fill(theme.pack.pane.opacity(0.45)) } }
                .transformEffect(CGAffineTransform(a: ex.dx, b: ex.dy, c: ey.dx, d: ey.dy, tx: at(-1.5, -1.5).x, ty: at(-1.5, -1.5).y))
        }
        .frame(width: 262, height: 196, alignment: .topLeading)
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }

    private var cover: some View {
        // غلافُ المحميّ من ملفّ غلافه، وغيرُه من صفحته الأولى
        let hash = file.coverHash ?? (file.isProtected ? nil : file.hash)
        return RemoteImage(url: hash.flatMap { URL(string: APIClient.storagePublic + "pv/\($0).webp") }, contentMode: .fill) {
            ZStack {
                tone
                VStack(spacing: 6) {
                    Text(file.title).font(.postText(size: 11, weight: .bold)).foregroundStyle(Color(hex: 0xd4b36a)).multilineTextAlignment(.center).lineLimit(4)
                    Text(file.kindLabel).font(.postText(size: 7.5, weight: .semibold)).foregroundStyle(Color(hex: 0xd4b36a).opacity(0.75))
                }
                .padding(8)
            }
        }
    }
}

/// صفحاتُ المصدر بـ‎PDFKit‎: صفحتان أو صفحةٌ أو متتالية، والتظليلاتُ بألوانها فوقها
struct BookReader: UIViewRepresentable {
    let document: PDFDocument
    let marks: [HighlightMark]
    let mode: MaydanState.BookMode
    @Binding var page: Int
    var dark: Bool
    /// ما أُشير إليه أو حُدِّد: بإطار
    var framed: Set<String> = []
    /// في التحرير: القلمُ أو المربّعُ وحبرُه
    var tool: MarkTool? = nil
    var ink: MarkInk = .y
    var onMark: (HighlightMark) -> Void
    var onDraw: (NewMark) -> Void = { _ in }
    var onBlank: () -> Void = {}

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> PDFView {
        let v = PDFView(frame: .zero)
        v.backgroundColor = .clear
        v.pageShadowsEnabled = true
        v.document = document
        context.coordinator.attach(v)
        apply(v, context.coordinator, first: true)
        return v
    }

    func updateUIView(_ v: PDFView, context: Context) {
        let c = context.coordinator
        c.parent = self
        if v.document !== document { v.document = document; c.painted = nil; c.shown = nil }
        c.paint(v)
        c.pad.sync(tool, ink)
        if c.mode != mode { apply(v, c, first: false) }
        if c.shown != page, let p = document.page(at: min(page, max(0, document.pageCount - 1))) { c.shown = page; v.go(to: p) }
    }

    private func apply(_ v: PDFView, _ c: Coordinator, first: Bool) {
        c.mode = mode
        switch mode {
        case .two:
            v.usePageViewController(false, withViewOptions: nil)
            v.displayMode = .twoUp
            v.displaysAsBook = true
        case .one:
            v.displayMode = .singlePage
            v.usePageViewController(true, withViewOptions: nil)
        case .scroll:
            v.usePageViewController(false, withViewOptions: nil)
            v.displayMode = .singlePageContinuous
            v.displayDirection = .vertical
        }
        v.autoScales = true
        if first { c.paint(v) }
        // الصفحاتُ يُعاد بناؤها فوقه: يبقى لوحُ التظليل أعلاها
        v.bringSubviewToFront(c.pad)
        c.shown = nil
    }

    @MainActor
    final class Coordinator: NSObject {
        var parent: BookReader
        var mode: MaydanState.BookMode?
        var shown: Int?
        private weak var view: PDFView?
        private nonisolated(unsafe) var token: NSObjectProtocol?
        let pad = InkPad(frame: .zero)
        /// ما رُسم على الصفحات الآن
        struct Painted: Equatable { let marks: [HighlightMark]; let framed: Set<String> }
        var painted: Painted?

        init(_ p: BookReader) { parent = p }
        deinit { if let token { NotificationCenter.default.removeObserver(token) } }

        func attach(_ v: PDFView) {
            view = v
            token = NotificationCenter.default.addObserver(forName: .PDFViewPageChanged, object: v, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.changed() }
            }
            let next = UISwipeGestureRecognizer(target: self, action: #selector(forward)); next.direction = .left
            let prev = UISwipeGestureRecognizer(target: self, action: #selector(backward)); prev.direction = .right
            v.addGestureRecognizer(next); v.addGestureRecognizer(prev)
            let tap = UITapGestureRecognizer(target: self, action: #selector(tapped(_:)))
            tap.cancelsTouchesInView = false
            v.addGestureRecognizer(tap)
            pad.frame = v.bounds
            pad.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            pad.book = v
            pad.done = { [weak self] n in self?.parent.onDraw(n) }
            pad.touched = { [weak self] p in self?.pick(p) }
            v.addSubview(pad)
        }

        /// التظليلاتُ على الصفحة في الذاكرة لا في الملفّ — ويُعاد رسمُ ما تغيّر من الصفحات وحدَه
        func paint(_ v: PDFView) {
            guard let d = v.document else { return }
            let now = Painted(marks: parent.marks, framed: parent.framed)
            guard now != painted else { return }
            let was = painted
            painted = now
            func on(_ p: Painted?, _ k: Int) -> [String] { (p?.marks ?? []).filter { $0.page == k }.map { "\($0.hashValue)·\(p!.framed.contains($0.id))" } }
            for k in Set((was?.marks ?? []).map(\.page) + now.marks.map(\.page)) where was == nil || on(was, k) != on(now, k) {
                guard let p = d.page(at: k - 1) else { continue }
                for a in p.annotations where a.userName?.hasPrefix("ac:") == true { p.removeAnnotation(a) }
                for m in now.marks where m.page == k { lay(m, on: p, framed: now.framed.contains(m.id)) }
                v.annotationsChanged(on: p)
            }
        }

        private func lay(_ m: HighlightMark, on p: PDFPage, framed: Bool) {
            let b = p.bounds(for: .cropBox)
            for bar in m.bars {
                let r = CGRect(x: b.minX + CGFloat(bar.left) * b.width, y: b.minY + CGFloat(1 - bar.bottom) * b.height,
                               width: CGFloat(bar.right - bar.left) * b.width, height: CGFloat(bar.bottom - bar.top) * b.height)
                let c = m.tint, tint = UIColor(red: CGFloat(c.r), green: CGFloat(c.g), blue: CGFloat(c.b), alpha: 0.75)
                add(PDFAnnotation(bounds: r, forType: .highlight, withProperties: nil), p, tint)
                // المربّعُ منطقةٌ لا سطر: له حدٌّ رفيع — والمحدَّدُ بإطارٍ ذهبيّ
                if m.isBox || framed {
                    let a = PDFAnnotation(bounds: framed ? r.insetBy(dx: -2, dy: -2) : r, forType: .square, withProperties: nil)
                    let e = PDFBorder()
                    e.lineWidth = framed ? 1.6 : 0.8
                    a.border = e
                    add(a, p, framed ? UIColor(red: 0.79, green: 0.58, blue: 0.06, alpha: 1) : UIColor(red: CGFloat(c.r) * 0.45, green: CGFloat(c.g) * 0.45, blue: CGFloat(c.b) * 0.45, alpha: 0.6))
                }
            }
        }
        private func add(_ a: PDFAnnotation, _ p: PDFPage, _ c: UIColor) { a.color = c; a.userName = "ac:"; p.addAnnotation(a) }

        private func changed() {
            guard let v = view, let p = v.currentPage, let d = v.document else { return }
            let i = d.index(for: p)
            guard i != parent.page else { return }
            shown = i
            let b = parent.$page
            DispatchQueue.main.async { b.wrappedValue = i }
        }
        @objc func forward() { if mode == .two { view?.goToNextPage(nil) } }
        @objc func backward() { if mode == .two { view?.goToPreviousPage(nil) } }

        @objc func tapped(_ g: UITapGestureRecognizer) { if parent.tool == nil, let v = view { pick(g.location(in: v)) } }

        private func pick(_ at: CGPoint) {
            guard let v = view, let d = v.document else { return }
            guard let p = v.page(for: at, nearest: false) else { parent.onBlank(); return }
            let q = v.convert(at, to: p), b = p.bounds(for: .cropBox)
            guard b.width > 0, b.height > 0 else { return }
            let x = Double((q.x - b.minX) / b.width), y = 1 - Double((q.y - b.minY) / b.height)
            let k = d.index(for: p) + 1
            if let m = parent.marks.first(where: { $0.page == k && $0.bars.contains { x >= $0.left - 0.01 && x <= $0.right + 0.01 && y >= $0.top - 0.01 && y <= $0.bottom + 0.01 } }) {
                parent.onMark(m)
                return
            }
            if !parent.framed.isEmpty { parent.onBlank() }
            if mode == .two, parent.tool == nil {
                // نصفا الكتاب يقلبانه
                if at.x > v.bounds.width * 0.8 { v.goToNextPage(nil) } else if at.x < v.bounds.width * 0.2 { v.goToPreviousPage(nil) }
            }
        }
    }
}

/// لوحٌ شفّافٌ فوق الكتاب ما دامت أداةُ تظليلٍ مختارة: إصبعٌ واحدةٌ تظلّل، ولمسةٌ تحدّد تظليلًا قائمًا
final class InkPad: UIView {
    weak var book: PDFView?
    var done: (NewMark) -> Void = { _ in }
    var touched: (CGPoint) -> Void = { _ in }
    private var tool: MarkTool?
    private var ink: MarkInk = .y
    private var start: CGPoint = .zero
    private weak var page: PDFPage?
    private var lines: [PDFSelection] = []
    private var words = ""
    private let paper = CAShapeLayer()

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isHidden = true
        layer.addSublayer(paper)
        let pan = UIPanGestureRecognizer(target: self, action: #selector(drag(_:)))
        pan.maximumNumberOfTouches = 1
        addGestureRecognizer(pan)
        addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tap(_:))))
    }
    required init?(coder: NSCoder) { fatalError("init(coder:)") }

    func sync(_ t: MarkTool?, _ i: MarkInk) {
        tool = t; ink = i
        if isHidden != (t == nil) { isHidden = t == nil; superview?.bringSubviewToFront(self) }
    }

    @objc private func tap(_ g: UITapGestureRecognizer) { touched(g.location(in: self)) }

    @objc private func drag(_ g: UIPanGestureRecognizer) {
        guard let v = book, let tool else { return }
        let at = g.location(in: self)
        switch g.state {
        case .began:
            let t = g.translation(in: self)
            start = CGPoint(x: at.x - t.x, y: at.y - t.y)
            page = v.page(for: start, nearest: true)
            lines = []; words = ""
            show(tool, at)
        case .changed: show(tool, at)
        case .ended:
            show(tool, at)
            finish(tool, at)
            clear()
        default: clear()
        }
    }

    private func clear() { lines = []; page = nil; paper.path = nil }

    /// صندوقٌ من نقطة البداية إلى الإصبع، لا يخرج من صفحته
    private func frame(_ at: CGPoint, _ v: PDFView, _ p: PDFPage) -> CGRect {
        let whole = v.convert(p.bounds(for: .cropBox), from: p)
        return CGRect(x: min(start.x, at.x), y: min(start.y, at.y), width: abs(at.x - start.x), height: abs(at.y - start.y)).intersection(whole)
    }

    private func show(_ t: MarkTool, _ at: CGPoint) {
        guard let v = book, let p = page else { return }
        let c = UIColor(ink.color)
        let path = CGMutablePath()
        switch t {
        case .box:
            let r = frame(at, v, p)
            if !r.isNull { path.addRect(r) }
            paper.strokeColor = c.cgColor; paper.lineWidth = 1.6
            paper.fillColor = c.withAlphaComponent(0.3).cgColor
        case .pen:
            if let s = p.selection(from: v.convert(start, to: p), to: v.convert(at, to: p)) {
                lines = s.selectionsByLine()
                words = s.string ?? ""
                for l in lines { path.addRect(v.convert(l.bounds(for: p), from: p)) }
            }
            paper.strokeColor = nil; paper.lineWidth = 0
            paper.fillColor = c.withAlphaComponent(0.5).cgColor
        }
        CATransaction.begin(); CATransaction.setDisableActions(true)
        paper.path = path
        CATransaction.commit()
    }

    private func finish(_ t: MarkTool, _ at: CGPoint) {
        guard let v = book, let p = page, let d = v.document else { return }
        let b = p.bounds(for: .cropBox)
        guard b.width > 0, b.height > 0 else { return }
        func bar(_ r: CGRect) -> HighlightMark.Bar {
            func cut(_ x: CGFloat) -> Double { Double(min(1, max(0, x))) }
            return .init(left: cut((r.minX - b.minX) / b.width), right: cut((r.maxX - b.minX) / b.width), top: cut(1 - (r.maxY - b.minY) / b.height), bottom: cut(1 - (r.minY - b.minY) / b.height))
        }
        let k = d.index(for: p) + 1
        switch t {
        case .box:
            let r = frame(at, v, p)
            guard !r.isNull, r.width > 10, r.height > 10 else { return }
            done(NewMark(page: k, bars: [bar(v.convert(r, to: p))], text: "", box: true))
        case .pen:
            let text = words.split(whereSeparator: \.isWhitespace).joined(separator: " ")
            let bars = lines.map { $0.bounds(for: p) }.filter { $0.width > 1 && $0.height > 1 }.map(bar)
            guard !text.isEmpty, !bars.isEmpty else { return }
            done(NewMark(page: k, bars: bars, text: text, box: false))
        }
    }
}
