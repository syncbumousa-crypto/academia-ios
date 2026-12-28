import SwiftUI
import PDFKit

/// صورُ الصفحات: تُرسم خارج خيط الواجهة، وتبقى ما اتّسعت لها الذاكرة
final class PageArt: @unchecked Sendable {
    static let shared = PageArt()
    private let cache = NSCache<NSString, UIImage>()
    private let queue = DispatchQueue(label: "academia.pages", qos: .userInitiated)
    private init() { cache.totalCostLimit = 140_000_000 }

    /// العرضُ بالبكسل إلى أقرب درجة: فلا تُرسم الصفحةُ لكلّ نقطةِ فرق
    static func step(_ px: CGFloat) -> Int { min(2560, max(256, Int((px / 256).rounded(.up)) * 256)) }

    private func key(_ d: PDFDocument, _ i: Int, _ w: Int) -> NSString { NSString(string: "\(ObjectIdentifier(d).hashValue)·\(i)·\(w)") }

    func ready(_ d: PDFDocument, _ i: Int, _ w: Int) -> UIImage? { cache.object(forKey: key(d, i, w)) }

    func fetch(_ d: PDFDocument, _ i: Int, _ w: Int, _ done: @escaping @MainActor @Sendable (UIImage) -> Void) {
        guard let p = d.page(at: i) else { return }
        let k = key(d, i, w)
        queue.async { [cache] in
            let art: UIImage
            if let m = cache.object(forKey: k) { art = m } else {
                art = Self.draw(p, w)
                cache.setObject(art, forKey: k, cost: w * Int(art.size.height) * 4)
            }
            DispatchQueue.main.async { MainActor.assumeIsolated { done(art) } }
        }
    }

    /// مقاسُ الصفحة كما تُرى (المُدارةُ تتبادل ضلعيها)
    static func size(_ p: PDFPage) -> CGSize {
        let b = p.bounds(for: .cropBox)
        return p.rotation % 180 == 0 ? b.size : CGSize(width: b.height, height: b.width)
    }

    private static func draw(_ p: PDFPage, _ w: Int) -> UIImage {
        let s = size(p)
        let k = CGFloat(w) / max(1, s.width)
        let px = CGSize(width: CGFloat(w), height: max(1, (s.height * k).rounded()))
        let f = UIGraphicsImageRendererFormat()
        f.scale = 1
        f.opaque = true
        f.preferredRange = .standard
        return UIGraphicsImageRenderer(size: px, format: f).image { c in
            UIColor.white.setFill()
            c.fill(CGRect(origin: .zero, size: px))
            let g = c.cgContext
            g.translateBy(x: 0, y: px.height)
            g.scaleBy(x: k, y: -k)
            p.draw(with: .cropBox, to: g)
        }
    }
}

/// وجهُ ورقة: صفحتُها وتظليلاتُها حبرًا عليها، وظلُّ الكعب — وما قبل الأولى وبعد الأخيرة بطانةُ الغلاف
final class SheetView: UIView {
    let slot: Int
    /// صفحتُه من الملفّ (من صفر) — ‎nil‎: بطانة
    let index: Int?
    private let document: PDFDocument
    private let page: PDFPage?
    private let lining: UIColor
    /// الكعبُ عن يمينها (‎true‎) أو عن يسارها — ‎nil‎: صفحةٌ وحدَها
    private let spineRight: Bool?
    var marks: [HighlightMark] = [] { didSet { if oldValue != marks { setNeedsDisplay() } } }
    var framed: Set<String> = [] { didSet { if oldValue != framed { setNeedsDisplay() } } }
    private var art: UIImage?
    private var asked = 0
    private var seen: CGSize = .zero
    private var turn = 0

    init(_ d: PDFDocument, slot: Int, index: Int?, lining: UIColor, spineRight: Bool?) {
        document = d
        self.slot = slot
        self.index = index
        page = index.flatMap { d.page(at: $0) }
        self.lining = lining
        self.spineRight = spineRight
        super.init(frame: .zero)
        contentMode = .scaleToFill
        isOpaque = true
        backgroundColor = page == nil ? lining : .white
    }
    required init?(coder: NSCoder) { fatalError("init(coder:)") }

    /// أين الصفحةُ من الورقة: كلُّها داخلها بنسبتها
    var pageFrame: CGRect {
        guard let page, bounds.width > 0, bounds.height > 0 else { return bounds }
        let s = PageArt.size(page)
        guard s.width > 0, s.height > 0 else { return bounds }
        let k: CGFloat = min(bounds.width / s.width, bounds.height / s.height)
        let w: CGFloat = s.width * k, h: CGFloat = s.height * k
        return CGRect(x: (bounds.width - w) / 2, y: (bounds.height - h) / 2, width: w, height: h)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.width > 4, bounds.height > 4, bounds.size != seen else { return }
        let first = seen == .zero
        seen = bounds.size
        if first { sharpen(); return }
        // واللوحُ يتّسع أو يضيق: تُمطّ صورتُها، وتُعاد حين يستقرّ
        turn += 1
        let t = turn
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 140_000_000)
            guard let self, self.turn == t else { return }
            self.sharpen()
        }
    }

    /// تُرسم بدقّة مقاسها الآن
    func sharpen() {
        setNeedsDisplay()
        guard let index, page != nil, bounds.width > 4 else { return }
        let w = PageArt.step(pageFrame.width * contentScaleFactor)
        guard w > asked else { return }
        asked = w
        if let m = PageArt.shared.ready(document, index, w) { art = m; return }
        PageArt.shared.fetch(document, index, w) { [weak self] m in
            guard let self, self.asked == w else { return }
            self.art = m
            self.setNeedsDisplay()
        }
    }

    override func draw(_ rect: CGRect) {
        guard let c = UIGraphicsGetCurrentContext() else { return }
        (page == nil ? lining : UIColor.white).setFill()
        c.fill(bounds)
        if page != nil {
            let f = pageFrame
            art?.draw(in: f)
            func at(_ b: HighlightMark.Bar) -> CGRect { b.rect(in: f.size).offsetBy(dx: f.minX, dy: f.minY) }
            // الحبرُ يضرب في الورق كما في الموقع: الكلامُ تحته بيّن
            c.setBlendMode(.multiply)
            for m in marks { UIColor(m.tint.color).setFill(); for b in m.bars { c.fill(at(b)) } }
            c.setBlendMode(.normal)
            for m in marks where m.isBox || framed.contains(m.id) {
                let on = framed.contains(m.id), t = m.tint
                let edge = on ? UIColor(red: 0.79, green: 0.58, blue: 0.06, alpha: 1) : UIColor(red: CGFloat(t.r) * 0.4, green: CGFloat(t.g) * 0.4, blue: CGFloat(t.b) * 0.4, alpha: 0.5)
                edge.setStroke()
                c.setLineWidth(on ? 1.8 : 1)
                for b in m.bars { c.stroke(on ? at(b).insetBy(dx: -2, dy: -2) : at(b)) }
            }
        }
        // ظلُّ الكعب
        if let spineRight {
            for i in 0..<16 {
                let k = 1 - CGFloat(i) / 16
                UIColor.black.withAlphaComponent(0.15 * k * k).setFill()
                c.fill(CGRect(x: spineRight ? bounds.maxX - CGFloat(i + 1) : CGFloat(i), y: 0, width: 1, height: bounds.height))
            }
        }
    }
}

final class SheetController: UIViewController {
    let sheet: SheetView
    init(_ s: SheetView) { sheet = s; super.init(nibName: nil, bundle: nil) }
    required init?(coder: NSCoder) { fatalError("init(coder:)") }
    override func loadView() { view = sheet }
}

/// ما تحت الورقتين: ظلُّ الكتاب، وحوافُّ ما قُرئ عن اليمين وما بقي عن اليسار
final class BookBody: UIView {
    var read: CGFloat = 0
    var left: CGFloat = 0
    static let side: CGFloat = 8

    override init(frame: CGRect) {
        super.init(frame: frame)
        isOpaque = false
        backgroundColor = .clear
        contentMode = .redraw
        isUserInteractionEnabled = false
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0.3
        layer.shadowRadius = 14
        layer.shadowOffset = CGSize(width: 0, height: 8)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:)") }

    override func layoutSubviews() {
        super.layoutSubviews()
        layer.shadowPath = CGPath(rect: bounds.insetBy(dx: Self.side, dy: 0), transform: nil)
    }

    override func draw(_ rect: CGRect) {
        guard let c = UIGraphicsGetCurrentContext() else { return }
        let page = bounds.insetBy(dx: Self.side, dy: 1.5)
        func edge(_ r: CGRect, _ n: CGFloat, _ x: (CGFloat) -> CGFloat) {
            UIColor(red: 0.93, green: 0.91, blue: 0.85, alpha: 1).setFill()
            c.fill(r)
            UIColor(red: 0.72, green: 0.69, blue: 0.61, alpha: 0.7).setFill()
            var i: CGFloat = 1
            while i < n { c.fill(CGRect(x: x(i), y: r.minY, width: 0.5, height: r.height)); i += 1.6 }
        }
        if read > 0.5 { edge(CGRect(x: page.maxX, y: page.minY, width: read, height: page.height), read) { page.maxX + $0 } }
        if left > 0.5 { edge(CGRect(x: page.minX - left, y: page.minY, width: left, height: page.height), left) { page.minX - $0 } }
    }
}

/// الكتابُ مفتوحًا بأوراقٍ تُثنى باليد: صفحتان أو صفحة.
/// وهو عربيُّ الكعب كما في الموقع: وجهُه ٠ بطانةُ الغلاف يمينًا، والصفحةُ الأولى عن يسارها — فالزوجيُّ يمينًا والفرديُّ يسارًا
struct CurlBook: UIViewControllerRepresentable {
    let document: PDFDocument
    let tone: UIColor
    /// الغلافُ صفحةُ الملفّ الأولى (‎1‎): لا تتكرّر داخلَه، فالكتابُ يبدأ بالثانية
    let skip: Int
    let two: Bool
    let marks: [HighlightMark]
    let framed: Set<String>
    let tool: MarkTool?
    let ink: MarkInk
    /// من صفر
    let page: Int
    var onPage: (Int) -> Void
    var onMark: (HighlightMark) -> Void
    var onDraw: (NewMark) -> Void
    var onBlank: () -> Void
    /// رُجع إلى ما قبل أوّله
    var onShut: () -> Void

    func makeUIViewController(context: Context) -> CurlHost { CurlHost(self) }
    func updateUIViewController(_ h: CurlHost, context: Context) { h.take(self) }
}

final class CurlHost: UIViewController, UIPageViewControllerDataSource, UIPageViewControllerDelegate, UIScrollViewDelegate {
    private var book: CurlBook
    private let pager: UIPageViewController
    private let scroll = UIScrollView()
    /// ما يُكبَّر: جسمُ الكتاب وأوراقُه، ولوحُ التظليل فوقها
    private let desk = UIView()
    private let body = BookBody(frame: .zero)
    private let pad = InkPad(frame: .zero)
    private let press = UITapGestureRecognizer()
    /// الوجهُ المعروض: يمينُ الفتحة، أو الصفحة
    private var shown = -1
    private var busy = false
    /// ورقةٌ تطير بأمرٍ لا بيد: لا تُمسَك أخرى حتى تنزل
    private var flying = false
    private var waiting: Int?
    private var told = -1
    private var laid: CGSize = .zero
    /// قلبَ النظامُ ترتيبَ الورقتين (واجهةٌ عربيّة): فيُعطى مقلوبًا ليخرج صحيحًا
    private var mirrored = false

    // MARK: الأوجه

    private var pages: Int { max(1, book.document.pageCount - book.skip) }
    private var first: Int { book.two ? 0 : 1 }
    /// في الصفحتين آخرُها يسارٌ دائمًا: بطانةٌ إن لم تكن صفحة
    private var last: Int { book.two && pages % 2 == 0 ? pages + 1 : pages }
    private var stride: Int { book.two ? 2 : 1 }
    private func head(_ v: Int) -> Int { book.two ? v - v % 2 : v }
    private func slot(of page: Int) -> Int { head(min(max(first, page + 1 - book.skip), pages)) }
    private func page(of slot: Int) -> Int { max(1, slot) + book.skip - 1 }

    private var sheets: [SheetController] { (pager.viewControllers ?? []).compactMap { $0 as? SheetController } }

    init(_ b: CurlBook) {
        book = b
        let spine: UIPageViewController.SpineLocation = b.two ? .mid : .max
        pager = UIPageViewController(transitionStyle: .pageCurl, navigationOrientation: .horizontal, options: [.spineLocation: NSNumber(value: spine.rawValue)])
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:)") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear
        scroll.delegate = self
        scroll.minimumZoomScale = 1
        scroll.maximumZoomScale = 4
        scroll.showsVerticalScrollIndicator = false
        scroll.showsHorizontalScrollIndicator = false
        scroll.clipsToBounds = false
        scroll.contentInsetAdjustmentBehavior = .never
        view.addSubview(scroll)
        scroll.addSubview(desk)
        desk.addSubview(body)
        addChild(pager)
        pager.view.backgroundColor = .clear
        desk.addSubview(pager.view)
        pager.didMove(toParent: self)
        pager.dataSource = self
        pager.delegate = self
        // نقرةُ النصفين من عندنا: نقرةُ النظام لا تعرف التظليل
        for g in pager.gestureRecognizers {
            if g is UITapGestureRecognizer { g.isEnabled = false }
            if let p = g as? UIPanGestureRecognizer { p.maximumNumberOfTouches = 1 }
        }
        press.addTarget(self, action: #selector(tapped(_:)))
        scroll.addGestureRecognizer(press)
        pad.locate = { [weak self] p in self?.locate(p) }
        pad.done = { [weak self] m in self?.book.onDraw(m) }
        pad.touched = { [weak self] p in self?.pick(p) }
        desk.addSubview(pad)
        told = book.page
        turn(to: slot(of: book.page), animated: false)
        tell()
        pad.sync(book.tool, book.ink)
        lock()
        straighten(view)
    }

    /// التطبيقُ يفرض اليمينَ على كلّ لوحٍ فيه، والكتابُ يُرتَّب هنا بيده: يمينُه يمينٌ ويسارُه يسار
    private func straighten(_ v: UIView) {
        if v.semanticContentAttribute != .forceLeftToRight { v.semanticContentAttribute = .forceLeftToRight }
        for x in v.subviews { straighten(x) }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        straighten(view)
        guard view.bounds.size != laid, view.bounds.width > 20, view.bounds.height > 20 else { return }
        laid = view.bounds.size
        if scroll.zoomScale != 1 { scroll.setZoomScale(1, animated: false) }
        scroll.frame = view.bounds
        desk.frame = CGRect(origin: .zero, size: laid)
        scroll.contentSize = laid
        pad.frame = desk.bounds
        let s = book.document.page(at: min(book.skip, max(0, book.document.pageCount - 1))).map(PageArt.size) ?? CGSize(width: 3, height: 4)
        let one: CGFloat = min(2.4, max(0.4, s.width / max(1, s.height)))
        let ar: CGFloat = book.two ? one * 2 : one
        let w0: CGFloat = laid.width - 2 * BookBody.side, h0: CGFloat = laid.height - 4
        let half: CGFloat = min(w0, h0 * ar) / 2
        let w: CGFloat = half.rounded() * 2, h: CGFloat = (w / ar).rounded()
        let x: CGFloat = (laid.width - w) / 2, y: CGFloat = (laid.height - h) / 2
        let f = CGRect(x: x.rounded(), y: max(0, y.rounded()), width: w, height: h)
        pager.view.frame = f
        body.frame = f.insetBy(dx: -BookBody.side, dy: 0)
        pager.view.layoutIfNeeded()
        if sheets.count == 2, !mirrored, sheets[0].sheet.convert(sheets[0].sheet.bounds, to: desk).minX > sheets[1].sheet.convert(sheets[1].sheet.bounds, to: desk).minX + 1 {
            mirrored = true
            pager.setViewControllers(faces(shown), direction: .forward, animated: false)
        }
        settle()
    }

    /// ما تغيّر من خارجه: التظليلاتُ والأداةُ والصفحة
    func take(_ b: CurlBook) {
        book = b
        guard isViewLoaded else { return }
        for s in sheets { dress(s.sheet) }
        pad.sync(b.tool, b.ink)
        lock()
        guard b.page != told else { return }
        told = b.page
        let to = slot(of: b.page)
        if to != waiting ?? shown { turn(to: to, animated: true) }
        // ورقمُ الفتحة رقمُ يُمناها
        if !busy { tell() }
    }

    // MARK: التقليب

    private func dress(_ s: SheetView) {
        s.marks = s.index.map { i in book.marks.filter { $0.page == i + 1 } } ?? []
        s.framed = book.framed
    }

    private func sheet(_ v: Int) -> SheetController {
        let s = SheetView(book.document, slot: v, index: v >= 1 && v <= pages ? v + book.skip - 1 : nil, lining: book.tone, spineRight: book.two ? v % 2 == 1 : nil)
        dress(s)
        return SheetController(s)
    }

    /// اليسرى ثمّ اليمنى
    private func faces(_ v: Int) -> [UIViewController] {
        guard book.two else { return [sheet(v)] }
        return mirrored ? [sheet(v), sheet(v + 1)] : [sheet(v + 1), sheet(v)]
    }

    private func turn(to v: Int, animated: Bool) {
        if busy { waiting = v; return }
        guard v != shown else { return }
        let ahead = v > shown, on = animated && view.window != nil && shown >= 0
        shown = v
        busy = on
        flying = on
        if on { lock() }
        // والتقدّمُ من اليسار إلى اليمين
        pager.setViewControllers(faces(v), direction: ahead != mirrored ? .reverse : .forward, animated: on) { [weak self] _ in
            Task { @MainActor [weak self] in self?.rest() }
        }
        settle()
    }

    private func rest() {
        busy = false
        if flying { flying = false; lock() }
        guard let w = waiting else { return }
        waiting = nil
        turn(to: w, animated: true)
        tell()
    }

    /// حوافُّ الورق بما قُرئ وما بقي، وصورُ الجيران قبل أن تُطلب
    private func settle() {
        let whole: CGFloat = book.two ? min(6, CGFloat(pages) / 40) : 0
        let k: CGFloat = CGFloat(shown) / CGFloat(max(1, pages))
        body.read = whole * k
        body.left = whole - whole * k
        body.setNeedsDisplay()
        guard let s = sheets.first?.sheet, s.bounds.width > 4 else { return }
        let w = PageArt.step(s.pageFrame.width * s.contentScaleFactor), d = book.document
        for away: Int in [2, 3, -1, -2, 1] {
            let v: Int = shown + away
            guard v >= 1, v <= pages else { continue }
            let i: Int = v + book.skip - 1
            if PageArt.shared.ready(d, i, w) == nil { PageArt.shared.fetch(d, i, w) { _ in } }
        }
    }

    private func tell() {
        let p = page(of: shown)
        guard p != told else { return }
        told = p
        Task { @MainActor [weak self] in self?.book.onPage(p) }
    }

    private func step(_ v: UIViewController, _ d: Int) -> UIViewController? {
        guard let i = (v as? SheetController)?.sheet.slot else { return nil }
        let k = i + d
        return k >= first && k <= last ? sheet(k) : nil
    }
    // عن يسارها ما بعدها، وعن يمينها ما قبلها
    func pageViewController(_ p: UIPageViewController, viewControllerBefore v: UIViewController) -> UIViewController? { step(v, mirrored ? -1 : 1) }
    func pageViewController(_ p: UIPageViewController, viewControllerAfter v: UIViewController) -> UIViewController? { step(v, mirrored ? 1 : -1) }

    func pageViewController(_ p: UIPageViewController, willTransitionTo pending: [UIViewController]) { busy = true }
    func pageViewController(_ p: UIPageViewController, didFinishAnimating finished: Bool, previousViewControllers: [UIViewController], transitionCompleted done: Bool) {
        if done, let v = sheets.map(\.sheet.slot).min() {
            shown = v
            settle()
            tell()
        }
        rest()
    }

    // MARK: اللمس

    /// الورقةُ تحت نقطة، ومستطيلُ صفحتها على اللوح
    private func locate(_ p: CGPoint) -> (PDFPage, Int, CGRect)? {
        for s in sheets {
            guard let i = s.sheet.index, let page = book.document.page(at: i) else { continue }
            let f = s.sheet.convert(s.sheet.pageFrame, to: desk)
            if f.contains(p) { return (page, i, f) }
        }
        return nil
    }

    @objc private func tapped(_ g: UITapGestureRecognizer) { pick(g.location(in: desk)) }

    private func pick(_ p: CGPoint) {
        if let (_, i, f) = locate(p), f.width > 0, f.height > 0 {
            let x = Double((p.x - f.minX) / f.width), y = Double((p.y - f.minY) / f.height)
            let hit = book.marks.first { m in m.page == i + 1 && m.bars.contains { x >= $0.left - 0.01 && x <= $0.right + 0.01 && y >= $0.top - 0.01 && y <= $0.bottom + 0.01 } }
            if let hit { book.onMark(hit); return }
        }
        // وتظليلٌ مؤطّر: النقرةُ ترفع الإطار ولا تقلّب
        if !book.framed.isEmpty { book.onBlank(); return }
        guard book.tool == nil, scroll.zoomScale < 1.02 else { return }
        // النصفُ الأيسرُ يتقدّم والأيمنُ يعود — وما قبل أوّله غلافُه
        let at = waiting ?? shown, to = p.x < pager.view.frame.midX ? at + stride : at - stride
        if to < first { book.onShut(); return }
        guard to <= last else { return }
        turn(to: to, animated: true)
        tell()
    }

    /// والقلمُ مختارٌ أو الصفحةُ مكبّرة: لا تُقلَّب. والقلمُ بإصبع، فالتحريكُ باثنتين
    private func lock() {
        let zoomed = scroll.zoomScale > 1.02, inking = book.tool != nil
        let free = !inking && !zoomed && !flying
        for g in pager.gestureRecognizers where !(g is UITapGestureRecognizer) && g.isEnabled != free { g.isEnabled = free }
        let pan = scroll.panGestureRecognizer
        if pan.isEnabled != zoomed { pan.isEnabled = zoomed }
        let fingers = inking ? 2 : 1
        if pan.minimumNumberOfTouches != fingers { pan.minimumNumberOfTouches = fingers }
        if press.isEnabled == inking { press.isEnabled = !inking }
    }

    func viewForZooming(in s: UIScrollView) -> UIView? { desk }
    func scrollViewDidZoom(_ s: UIScrollView) { lock() }
    func scrollViewDidEndZooming(_ s: UIScrollView, with v: UIView?, atScale k: CGFloat) {
        // تُعاد الصفحةُ حادّةً بمقاسها الجديد
        let base = view.traitCollection.displayScale
        if base > 0 {
            for x in sheets {
                x.sheet.contentScaleFactor = base * min(2.5, max(1, k))
                x.sheet.sharpen()
            }
        }
        lock()
    }
}
