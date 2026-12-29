import SwiftUI
import WebKit

/// بابُ «البستان»: بستانُ الموقع نفسُه ملءَ الشاشة بأيّامه وتقويمه ومواقيته (‎platform/bustan.js‎)، والاسمُ والشريطُ فوقه.
/// وفي الآيباد يمتدّ من وراء الشريط الجانبيّ وما يُضغط منه يتنحّى عنه. وإلى أن يصل تُرى سماءُ الساعة نفسُها وأرضُها في مكانها
struct GardenTab: View {
    @Environment(AppModel.self) private var model
    @Environment(\.horizontalSizeClass) private var hSize
    @Environment(\.space) private var space
    @Environment(\.page) private var page
    @AppStorage("sidebarOpen") private var open = false
    let home: String
    @State private var edges = EdgeInsets()
    @State private var wide: CGFloat = 0
    @State private var ready = false
    @State private var failed = false
    /// فُتح مرّةً: قبلها لا يُحمَّل شيء
    @State private var woken = false

    private var phone: Bool { hSize == .compact }
    /// تحته الشريطُ الجانبيّ
    private var rail: Bool { !phone && space != .hub }

    /// ما يُفسح من المشهد: فوق للاسم وتحت للشريط، والتربةُ تكمل من ورائه
    private var room: GardenRoom {
        var r = GardenRoom(top: phone ? edges.top + 6 : edges.top, bottom: phone ? (edges.bottom > 0 ? 68 : 54) : edges.bottom > 0 ? 10 : 0)
        if rail {
            // عريضًا يضيق المشهدُ به فلا يقع شيءٌ تحته. وصندوقُ المشهد على ‎18‎ من الفسحة، ودائرةُ القائمة ‎54‎ وهامشُها ‎14‎
            let side: CGFloat = Rail.page + (open ? Rail.grow : 0), disc: CGFloat = 60
            if L10n.current == .ar { r.right = side; r.handleR = disc } else { r.left = side; r.handleL = disc }
        }
        return r
    }

    var body: some View {
        let log = GardenLog.of(model.session.uid)
        let depth: CGFloat = wide <= 720 ? 192 : wide <= 1150 ? 158 : 172
        ZStack {
            GardenGround(sky: GardenSky(), depth: depth + room.bottom)
            if failed { offline(log, depth + room.bottom) } else if woken {
                GardenWeb(demo: log.kept, awake: page.shown, room: room, ready: $ready, failed: $failed)
                    .id("\(log.kept)\(L10n.current.rawValue)")
                    .opacity(ready ? 1 : 0).animation(.easeOut(duration: 0.3), value: ready)
                // شبكةٌ بطيئة: يُرى أنّه قادم
                if !ready { GardenComing() }
            }
        }
        .overlay(alignment: .top) { TopVeil(height: phone ? 0 : edges.top + 8) }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { wide = $0 }
        .onChange(of: page.shown, initial: true) { _, s in if s { woken = true } }
        .padding(.leading, rail ? -Rail.page : 0)
        .ignoresSafeArea()
        .background { Color.clear.onGeometryChange(for: EdgeInsets.self) { $0.safeAreaInsets } action: { edges = $0 } }
        .overlay(alignment: .top) { if rail { PadTop { EmptyView() }.modifier(ClearsSidebar()) } }
        .phoneTop(home)
    }

    /// بلا اتّصال: المشهدُ مرسومٌ هنا بآخر أشجاره
    private func offline(_ log: GardenLog, _ depth: CGFloat) -> some View {
        ZStack(alignment: .bottom) {
            HStack(alignment: .bottom, spacing: 0) {
                let xs = log.latest(phone ? 3 : 7)
                ForEach(xs.indices, id: \.self) { i in GardenTreeView(tree: xs[i], tall: 190).frame(minWidth: 0, maxWidth: .infinity, alignment: .bottom) }
            }
            .padding(.bottom, depth)
            VStack(spacing: 10) {
                Text(L("تعذّر فتح البستان. تحقق من اتصالك.", "The garden couldn't open. Check your connection.")).font(.postText(size: 15, weight: .bold)).foregroundStyle(.white)
                Button { failed = false; ready = false } label: {
                    Text(L("حاول مرة ثانية", "Try again")).font(.postText(size: 14, weight: .bold)).foregroundStyle(Color(hex: 0x2a1c0c))
                        .padding(.horizontal, 18).frame(height: 40).background(Capsule().fill(Color(hex: 0xf3dfa8)))
                }
                .buttonStyle(PressScale())
            }
            .shadow(color: .black.opacity(0.25), radius: 6, y: 1)
            .padding(.horizontal, 24).padding(.bottom, max(24, depth - 96))
        }
    }
}

/// دائرةُ الانتظار، تظهر إذا طال: من فتحه وشبكتُه سريعةٌ لا يراها
private struct GardenComing: View {
    @State private var late = false
    var body: some View {
        ProgressView().tint(.white).controlSize(.large).opacity(late ? 0.9 : 0)
            .animation(.easeOut(duration: 0.4), value: late)
            .task { try? await Task.sleep(for: .seconds(1.2)); late = true }
            .accessibilityLabel(L("يفتح البستان", "Opening the garden"))
    }
}

/// الفاتحُ في الآيباد: ساعةُ النظام وبطّاريتُه سوداوان، فيُفتح أعلى المشهد تحتهما
struct TopVeil: View {
    @Environment(\.theme) private var theme
    let height: CGFloat
    var body: some View {
        if !theme.isDark, height > 0 {
            LinearGradient(colors: [Color.white.opacity(0.78), Color.white.opacity(0.5), Color.white.opacity(0)], startPoint: .top, endPoint: .bottom)
                .frame(height: height).allowsHitTesting(false)
        }
    }
}

/// فسحاتُ المشهد بنقاط الشاشة كما يقرؤها الموقع (‎opt.inset‎)، ومعها ما يُقصّ من أسفله
struct GardenRoom: Equatable {
    var left: CGFloat = 0, right: CGFloat = 0, top: CGFloat = 0, bottom: CGFloat = 0
    /// بروزُ دائرة القائمة عن الفسحة
    var handleL: CGFloat = 0, handleR: CGFloat = 0
    var js: String { "{left:\(left),right:\(right),top:\(top),bottom:\(bottom),handleL:\(handleL),handleR:\(handleR)}" }
}

private struct GardenWeb: UIViewRepresentable {
    let demo: Bool
    /// بابُه مفتوحٌ الآن: وإلّا وقفت حركتُه
    let awake: Bool
    let room: GardenRoom
    @Binding var ready: Bool
    @Binding var failed: Bool

    func makeCoordinator() -> Coordinator { Coordinator(ready: $ready, failed: $failed) }
    func makeUIView(context: Context) -> WKWebView {
        let c = WKWebViewConfiguration()
        c.userContentController.add(context.coordinator, name: "garden")
        let v = WKWebView(frame: .zero, configuration: c)
        v.isOpaque = false
        v.backgroundColor = .clear
        v.scrollView.isScrollEnabled = false
        v.scrollView.contentInsetAdjustmentBehavior = .never
        v.navigationDelegate = context.coordinator
        context.coordinator.told = (room, awake)
        v.loadHTMLString(page, baseURL: APIClient.site)
        return v
    }
    func updateUIView(_ v: WKWebView, context: Context) {
        let was = context.coordinator.told
        if was.room != room { v.evaluateJavaScript("window.room&&room(\(room.js))", completionHandler: nil) }
        if was.awake != awake { v.evaluateJavaScript("window.awake&&awake(\(awake))", completionHandler: nil) }
        context.coordinator.told = (room, awake)
    }
    static func dismantleUIView(_ v: WKWebView, coordinator: Coordinator) { v.configuration.userContentController.removeScriptMessageHandler(forName: "garden") }

    private var page: String {
        let ar = L10n.current == .ar
        return """
        <!doctype html><html lang="\(ar ? "ar" : "en")" dir="\(ar ? "rtl" : "ltr")" data-lang="\(ar ? "ar" : "en")"><head><meta charset="utf-8">
        <meta name="viewport" content="width=device-width,initial-scale=1,maximum-scale=1,viewport-fit=cover">
        <style>html,body{margin:0;height:100%;overflow:hidden;background:transparent}#g{position:fixed;inset:0}</style></head>
        <body><div id="g"></div><script>
        let I = \(room.js), on = \(awake), G = null;
        const host = document.getElementById('g'), fit = () => { host.style.bottom = I.bottom + 'px'; }; fit();
        window.room = x => { I = x; fit(); if (G) { G.resize(); G.edge(true); } };
        window.awake = v => { on = v; if (G) v ? G.show() : G.hide(); };
        </script><script type="module">
        const say = m => webkit.messageHandlers.garden.postMessage(m);
        try {
          const m = await import('/platform/bustan.js');
          say('ok');
          await m.open(host, { demo: \(demo), busy: () => !on, warm: () => false, inset: () => I, made: g => { G = g; on ? g.show() : g.hide(); } });
        } catch (e) { say('fail ' + e); }
        </script></body></html>
        """
    }

    final class Coordinator: NSObject, WKScriptMessageHandler, WKNavigationDelegate {
        @Binding var ready: Bool
        @Binding var failed: Bool
        /// آخرُ ما قيل للصفحة
        var told = (room: GardenRoom(), awake: true)
        init(ready: Binding<Bool>, failed: Binding<Bool>) { _ready = ready; _failed = failed }
        func userContentController(_ c: WKUserContentController, didReceive m: WKScriptMessage) {
            guard let s = m.body as? String else { return }
            if s == "ok" { ready = true } else if s.hasPrefix("fail") { failed = true }
        }
        func webView(_ v: WKWebView, didFail n: WKNavigation!, withError e: Error) { failed = true }
        func webView(_ v: WKWebView, didFailProvisionalNavigation n: WKNavigation!, withError e: Error) { failed = true }
    }
}
