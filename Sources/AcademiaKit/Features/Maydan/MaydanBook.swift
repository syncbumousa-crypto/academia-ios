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
                                   dark: theme.isDark) { m in state.show(mark: m) }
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
    var onMark: (HighlightMark) -> Void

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
        if v.document !== document { v.document = document; c.paint(v); c.shown = nil }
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
        c.shown = nil
    }

    @MainActor
    final class Coordinator: NSObject {
        var parent: BookReader
        var mode: MaydanState.BookMode?
        var shown: Int?
        private weak var view: PDFView?
        private nonisolated(unsafe) var token: NSObjectProtocol?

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
        }

        /// التظليلاتُ تُضاف على الصفحة في الذاكرة لا في الملفّ
        func paint(_ v: PDFView) {
            guard let d = v.document else { return }
            for m in parent.marks {
                guard let p = d.page(at: m.page - 1) else { continue }
                if p.annotations.contains(where: { $0.userName == "ac:" + m.id }) { continue }
                let b = p.bounds(for: .cropBox)
                for bar in m.bars {
                    let r = CGRect(x: b.minX + CGFloat(bar.left) * b.width, y: b.minY + CGFloat(1 - bar.bottom) * b.height,
                                   width: CGFloat(bar.right - bar.left) * b.width, height: CGFloat(bar.bottom - bar.top) * b.height)
                    let a = PDFAnnotation(bounds: r, forType: .highlight, withProperties: nil)
                    let c = m.tint
                    a.color = UIColor(red: CGFloat(c.r), green: CGFloat(c.g), blue: CGFloat(c.b), alpha: 0.75)
                    a.userName = "ac:" + m.id
                    p.addAnnotation(a)
                }
            }
        }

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

        @objc func tapped(_ g: UITapGestureRecognizer) {
            guard let v = view, let d = v.document else { return }
            let at = g.location(in: v)
            guard let p = v.page(for: at, nearest: false) else { return }
            let q = v.convert(at, to: p), b = p.bounds(for: .cropBox)
            guard b.width > 0, b.height > 0 else { return }
            let x = Double((q.x - b.minX) / b.width), y = 1 - Double((q.y - b.minY) / b.height)
            let k = d.index(for: p) + 1
            if let m = parent.marks.first(where: { $0.page == k && $0.bars.contains { x >= $0.left - 0.01 && x <= $0.right + 0.01 && y >= $0.top - 0.01 && y <= $0.bottom + 0.01 } }) {
                parent.onMark(m)
            } else if mode == .two {
                // نصفا الكتاب يقلبانه
                if at.x > v.bounds.width * 0.8 { v.goToNextPage(nil) } else if at.x < v.bounds.width * 0.2 { v.goToPreviousPage(nil) }
            }
        }
    }
}
