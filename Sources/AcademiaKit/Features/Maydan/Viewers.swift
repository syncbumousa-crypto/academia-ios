import SwiftUI
import PDFKit
import WebKit

/// قارئ المراجع: PDFKit من اليمين إلى اليسار للعربي، صفحةً أو صفحتين، وتكبير.
/// (كتاب الموقع ثلاثيّ الأبعاد بقلب الصفحات يأتي لاحقًا — المرحلة ٧)
struct PDFSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) private var theme
    let file: ReferenceFile
    @State private var doc: PDFDocument? = nil
    @State private var failed = false

    var body: some View {
        NavigationStack {
            ZStack {
                theme.bg.ignoresSafeArea()
                if let doc { PDFKitView(document: doc) }
                else if failed { EmptyHint(symbol: "lock.doc", title: L("هذا المرجع محميّ أو غير متاح", "This reference is protected or unavailable")) }
                else { ProgressView() }
            }
            .navigationTitle(file.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(L("إغلاق", "Close")) { dismiss() } }
                if let url = file.url { ToolbarItem(placement: .primaryAction) { ShareLink(item: url) } }
            }
        }
        .task {
            guard let url = file.url else { failed = true; return }
            do {
                let (data, resp) = try await URLSession.shared.data(from: url)
                if (resp as? HTTPURLResponse)?.statusCode == 200, let d = PDFDocument(data: data) { doc = d } else { failed = true }
            } catch { failed = true }
        }
    }
}

struct PDFKitView: UIViewRepresentable {
    let document: PDFDocument
    func makeUIView(context: Context) -> PDFView {
        let v = PDFView()
        v.document = document
        v.autoScales = true
        v.displayMode = .singlePageContinuous
        v.displayDirection = .vertical
        v.backgroundColor = .clear
        return v
    }
    func updateUIView(_ v: PDFView, context: Context) { if v.document !== document { v.document = document } }
}

/// الشروح: يوتيوب مضمّنٌ، أو ملفّ فيديو مباشر — في متصفّحٍ معزول
struct VideoSheet: View {
    @Environment(\.dismiss) private var dismiss
    let video: PackNode.Video
    var body: some View {
        NavigationStack {
            Group {
                if let url = Self.embedURL(video.url) {
                    WebPlayer(url: url).aspectRatio(16 / 9, contentMode: .fit).frame(maxHeight: .infinity, alignment: .top)
                } else {
                    EmptyHint(symbol: "play.slash", title: L("تعذّر تشغيل هذا الشرح", "Can't play this explanation"))
                }
            }
            .background(Color.black)
            .navigationTitle(video.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(L("إغلاق", "Close")) { dismiss() } } }
        }
        .onAppear { Activity.log(seconds: 60) }
    }

    static func embedURL(_ raw: String?) -> URL? {
        guard let raw, let u = APIClient.assetURL(raw) else { return nil }
        let s = u.absoluteString
        if let id = youtubeID(s) { return URL(string: "https://www.youtube-nocookie.com/embed/\(id)?playsinline=1&rel=0") }
        return u
    }

    static func youtubeID(_ s: String) -> String? {
        let patterns = [#"youtu\.be/([A-Za-z0-9_-]{6,})"#, #"[?&]v=([A-Za-z0-9_-]{6,})"#, #"/embed/([A-Za-z0-9_-]{6,})"#, #"/shorts/([A-Za-z0-9_-]{6,})"#]
        for p in patterns {
            if let r = s.range(of: p, options: .regularExpression) {
                let m = String(s[r])
                return m.components(separatedBy: CharacterSet(charactersIn: "/=")).last
            }
        }
        return nil
    }
}

struct WebPlayer: UIViewRepresentable {
    let url: URL
    func makeUIView(context: Context) -> WKWebView {
        let c = WKWebViewConfiguration()
        c.allowsInlineMediaPlayback = true
        c.websiteDataStore = .nonPersistent()
        let w = WKWebView(frame: .zero, configuration: c)
        w.load(URLRequest(url: url))
        return w
    }
    func updateUIView(_ w: WKWebView, context: Context) {}
}
