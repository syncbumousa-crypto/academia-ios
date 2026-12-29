import SwiftUI
import WebKit

/// لوحُ الشروح: شجرتُها، والمشغّلُ بجانبها إن اتّسع اللوح وفوقَها إن ضاق
struct VideoPane: View {
    @Environment(\.theme) private var theme
    @Environment(\.openURL) private var openURL
    let entry: MaydanEntry
    let state: MaydanState
    let community: Community
    let size: CGSize
    let foot: CGFloat
    let touch: Bool

    private var current: PackNode.Video? {
        guard let id = state.playing else { return nil }
        for n in entry.pack.videos.leaves { if case .video(let v) = n, v.id == id { return v } }
        return nil
    }

    var body: some View {
        let v = current
        let beside = size.width >= 600
        let side: CGFloat = beside ? 250 : size.width
        let card = beside ? size.width - side - 12 : size.width - 16
        let film = min(card * 9 / 16, size.height * (beside ? 0.82 : 0.5))
        let layout = beside ? AnyLayout(HStackLayout(alignment: .top, spacing: 0)) : AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
        layout {
            if beside { tree(CGSize(width: v == nil ? size.width : side, height: size.height)) }
            if let v {
                VideoCard(video: v, width: card, film: film) { withAnimation(Motion.pane) { state.playing = nil } }
                    .padding(.horizontal, beside ? 0 : 8)
                    .padding(.top, beside ? 14 : 34)
                    .transition(.opacity.combined(with: .scale(scale: 0.94, anchor: .top)))
            }
            if !beside { tree(CGSize(width: size.width, height: v == nil ? size.height : max(80, size.height - film - 34 - 48)), head: v == nil ? 14 : 8) }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
    }

    private func tree(_ s: CGSize, head: CGFloat = 14) -> some View {
        PackTree(area: .videos, nodes: entry.pack.videos, state: state, community: community, size: s, touch: touch, foot: foot, head: head) { n in
            guard case .video(let v) = n else { return }
            if let page = VideoSource.outside(v.url) { openURL(page); return }      // صفحةٌ لا مقطع: تُفتح خارجًا كالموقع
            withAnimation(Motion.pane) { state.playing = state.playing == v.id ? nil : v.id }
        }
        .frame(width: s.width, height: s.height)
    }
}

/// بطاقةُ المشغّل: الفيديو واسمُه ومربّعُ «شاهدته»
struct VideoCard: View {
    @Environment(\.theme) private var theme
    let video: PackNode.Video
    let width: CGFloat
    let film: CGFloat
    var close: () -> Void

    var body: some View {
        let progress = PackProgress.shared
        let seen = progress.watched(video.id)
        VStack(alignment: .leading, spacing: 0) {
            Group {
                if let src = VideoSource(video.url) {
                    VideoStage(source: src, start: progress.position(video.id)) { t, d in progress.track(video.id, at: t, of: d) }
                        .id(video.id)
                } else {
                    VStack(spacing: 8) {
                        Image(systemName: "play.slash").font(.system(size: 22, weight: .semibold))
                        Text(L("تعذّر تشغيل هذا الشرح", "Can't play this explanation")).font(.postText(size: 13, weight: .semibold))
                    }
                    .foregroundStyle(.white.opacity(0.8)).frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .frame(width: width, height: film)
            .background(Color.black)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            HStack(spacing: 10) {
                Text(video.name).font(.display(size: 13.5, weight: .bold)).foregroundStyle(theme.pack.name).lineLimit(1)
                Spacer(minLength: 4)
                Button { withAnimation(Motion.micro) { progress.toggleWatched(video.id) } } label: {
                    HStack(spacing: 6) {
                        WatchBox(value: seen, size: 13)
                        Text(seen >= 1 ? L("شاهدته", "Watched") : seen > 0 ? "\(Int(seen * 100))%" : L("لم تشاهده", "Not watched")).font(.postText(size: 12, weight: .semibold))
                    }
                    .foregroundStyle(seen >= 1 ? theme.pack.gold : theme.pack.count)
                    .frame(height: 32).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                Button(action: close) {
                    Image(systemName: "xmark").font(.system(size: 11, weight: .bold)).foregroundStyle(theme.pack.count).frame(width: 32, height: 32).contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityLabel(L("إغلاق الفيديو", "Close video"))
            }
            .padding(.horizontal, 4).padding(.top, 5)
        }
        .frame(width: width)
        .onDisappear { progress.save() }
    }
}

/// من أين يُشغَّل: ‎YouTube‎ بمعرّفه أو ملفٌّ برابطه
enum VideoSource: Hashable {
    case youtube(String)
    case file(URL)

    init?(_ raw: String?) {
        guard let raw, !raw.isEmpty else { return nil }
        if let id = YouTube.id(raw) { self = .youtube(id); return }
        // معرّفٌ وحدَه
        if raw.count == 11, raw.range(of: #"^[A-Za-z0-9_-]{11}$"#, options: .regularExpression) != nil { self = .youtube(raw); return }
        guard let u = APIClient.assetURL(raw) else { return nil }
        self = .file(u)
    }

    /// رابطٌ ليس ليوتيوب ولا لملفّ مقطع: صفحةٌ لا يشغّلها المشغّل
    static func outside(_ raw: String?) -> URL? {
        guard case .file(let u)? = VideoSource(raw), u.scheme?.hasPrefix("http") == true, u.host != APIClient.site.host, !u.absoluteString.hasPrefix(APIClient.functionsRoot),
              !["mp4", "mov", "m4v", "webm", "m3u8", "mp3", "m4a"].contains(u.pathExtension.lowercased()) else { return nil }
        return u
    }
}

/// المشغّلُ في متصفّحٍ معزول، ويقول للتطبيق أين وصل كلَّ ثانية
struct VideoStage: UIViewRepresentable {
    let source: VideoSource
    let start: Double
    var onTime: (Double, Double) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onTime) }

    func makeUIView(context: Context) -> WKWebView {
        let c = WKWebViewConfiguration()
        c.allowsInlineMediaPlayback = true
        c.allowsPictureInPictureMediaPlayback = true
        c.mediaTypesRequiringUserActionForPlayback = []
        c.websiteDataStore = .nonPersistent()
        c.userContentController.add(context.coordinator, name: "v")
        let w = WKWebView(frame: .zero, configuration: c)
        w.isOpaque = false
        w.backgroundColor = .black
        w.scrollView.isScrollEnabled = false
        w.loadHTMLString(page, baseURL: URL(string: "https://acdemia.com/"))
        return w
    }

    func updateUIView(_ w: WKWebView, context: Context) { context.coordinator.onTime = onTime }

    static func dismantleUIView(_ w: WKWebView, coordinator: Coordinator) {
        w.configuration.userContentController.removeScriptMessageHandler(forName: "v")
        w.loadHTMLString("", baseURL: nil)
    }

    private var page: String {
        let s = Int(max(0, start))
        let head = """
        <!doctype html><html><head><meta name="viewport" content="width=device-width,initial-scale=1,maximum-scale=1">
        <style>html,body{margin:0;height:100%;background:#000;overflow:hidden}#p,iframe,video{position:absolute;inset:0;width:100%;height:100%;border:0}</style></head><body>
        <script>function say(t,d){try{webkit.messageHandlers.v.postMessage({t:t,d:d})}catch(e){}}</script>
        """
        switch source {
        case .youtube(let id):
            return head + """
            <div id="p"></div><script src="https://www.youtube.com/iframe_api"></script>
            <script>
            var P;function onYouTubeIframeAPIReady(){P=new YT.Player('p',{videoId:'\(id)',playerVars:{playsinline:1,rel:0,start:\(s),autoplay:1,cc_load_policy:0,origin:'https://acdemia.com'}});
            setInterval(function(){if(P&&P.getPlayerState&&P.getPlayerState()==1)say(P.getCurrentTime(),P.getDuration())},1000)}
            </script></body></html>
            """
        case .file(let u):
            return head + """
            <video id="p" src="\(u.absoluteString)#t=\(s)" controls playsinline autoplay></video>
            <script>var V=document.getElementById('p');V.addEventListener('timeupdate',function(){say(V.currentTime,V.duration||0)})</script></body></html>
            """
        }
    }

    @MainActor
    final class Coordinator: NSObject, WKScriptMessageHandler {
        var onTime: (Double, Double) -> Void
        init(_ f: @escaping (Double, Double) -> Void) { onTime = f }
        func userContentController(_ c: WKUserContentController, didReceive m: WKScriptMessage) {
            guard let b = m.body as? [String: Any], let t = (b["t"] as? NSNumber)?.doubleValue, let d = (b["d"] as? NSNumber)?.doubleValue else { return }
            onTime(t, d)
        }
    }
}
