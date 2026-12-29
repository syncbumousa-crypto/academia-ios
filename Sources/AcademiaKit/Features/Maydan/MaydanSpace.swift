import SwiftUI
import WebKit

/// المجلدُ المبرمَج: صفحةٌ بناها صاحبُها تملأ مساحةَ الملخّص. تعمل في مشغّل الموقع نفسِه (نطاقٌ منفصل، وإطارٌ مقيَّد)،
/// وكلُّ ما تطلبه يمرّ بالجسر هنا كما في الموقع: التقدّمُ والبنكُ والمصدرُ وما تحفظه
struct SpacePane: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    let entry: MaydanEntry
    let state: MaydanState
    let page: String
    let community: Community
    /// مفتاحُها على الخادم: للمعمل مفتاحُه، ولميدان الركن مفتاحُه
    let code: String
    let size: CGSize
    let foot: CGFloat
    @Binding var showAccount: Bool
    @State private var bundle: String?
    @State private var failed = false
    @State private var shown = false

    var body: some View {
        ZStack {
            if !model.session.isSignedIn {
                note(L("هذا المجلد صفحةٌ تفاعليّة", "This folder is an interactive page"), L("سجّل دخولك لتظهر لك", "Sign in to see it"), L("تسجيل الدخول", "Sign in")) { showAccount = true }
            } else if failed {
                note(L("تعذّر تحميل الصفحة", "Couldn't load the page"), nil, L("أعد المحاولة", "Try again")) { failed = false; Task { await load() } }
            } else {
                if let bundle {
                    SpaceWeb(bundle: bundle, page: page, dark: theme.isDark, entry: entry, state: state, scope: scope) { withAnimation(.easeOut(duration: 0.35)) { shown = true } }
                        .opacity(shown ? 1 : 0)
                }
                if !shown { SpaceSkeleton().transition(.opacity) }
            }
        }
        .frame(width: size.width, height: size.height - (foot > 20 ? 38 : 0), alignment: .top)
        .frame(height: size.height, alignment: .top)
        .task(id: "\(model.session.isSignedIn)") { if model.session.isSignedIn { await load() } }
    }

    private var uid: String { entry.post.uid ?? "" }
    private var scope: String { uid + "|" + code }

    private func load() async {
        guard bundle == nil else { return }
        let mine = entry.post.uid != nil && entry.post.uid == model.session.uid
        let q: [URLQueryItem] = [.init(name: "code", value: code), .init(name: "uid", value: uid), .init(name: "v", value: mine ? "draft" : "pub")]
        do {
            let (d, r) = try await APIClient.shared.data(.init(path: "/space/bundle", query: q, community: community))
            guard r.statusCode == 200, let t = String(data: d, encoding: .utf8), t.contains("\"files\"") else { failed = true; return }
            bundle = t
        } catch { failed = true }
    }

    private func note(_ t: String, _ s: String?, _ b: String, _ act: @escaping () -> Void) -> some View {
        VStack(spacing: 10) {
            Text(t).font(.postText(size: 16, weight: .bold)).foregroundStyle(theme.pack.name)
            if let s { Text(s).font(.postText(size: 13, weight: .medium)).foregroundStyle(theme.pack.soft) }
            Button(action: act) {
                Text(b).font(.postText(size: 13.5, weight: .bold)).foregroundStyle(theme.isDark ? Color(hex: 0x16262a) : .white)
                    .padding(.horizontal, 20).frame(height: 38).background(Capsule().fill(PackArea.summary.tone(theme.isDark)))
            }
            .buttonStyle(PressScale()).padding(.top, 4)
        }
        .multilineTextAlignment(.center).padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

extension SpacePane {
    /// ميدانُ الركن يبدأ من صفحات مساهمته: رأسٌ له وحدَه على الملفّات نفسِها، وتقدّمُه فيها يبقى (‎nkFork‎ — والخادمُ لا يصنعه مرّتين)
    static func fork(_ from: String, _ to: String, uid: String, community: Community) async {
        for k in ["done", "store", "time"] {
            let a = "sp.\(k).\(uid)|\(from)", b = "sp.\(k).\(uid)|\(to)"
            if LocalPrefs.get(b, as: JSONValue.self) == nil, let v = LocalPrefs.get(a, as: JSONValue.self) { LocalPrefs.set(b, v) }
        }
        _ = try? await APIClient.shared.data(.init(method: .post, path: "/space/fork", body: APIClient.body(["code": from, "to": to]), community: community))
    }
}

/// هيكلُ صفحةٍ ينبض ريثما تصل
private struct SpaceSkeleton: View {
    @Environment(\.theme) private var theme
    @State private var on = false
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            bar(0.45, 26); bar(1, 92); bar(1, 92)
            bar(0.9, 13); bar(0.75, 13); bar(0.6, 13)
        }
        .padding(18)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .opacity(on ? 0.45 : 1)
        .animation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true), value: on)
        .onAppear { on = true }
        .accessibilityLabel(L("جارٍ التحميل", "Loading"))
    }
    private func bar(_ w: CGFloat, _ h: CGFloat) -> some View {
        GeometryReader { g in RoundedRectangle(cornerRadius: min(12, h / 2), style: .continuous).fill(theme.pack.line.opacity(0.7)).frame(width: g.size.width * w) }.frame(height: h)
    }
}

/// الإطارُ والجسر
private struct SpaceWeb: UIViewRepresentable {
    let bundle: String
    let page: String
    let dark: Bool
    let entry: MaydanEntry
    let state: MaydanState
    let scope: String
    var onShown: () -> Void

    private static let runner = "https://syncbumousa-crypto.github.io/acdemia-artifacts/run.html"
    private static let origin = "https://syncbumousa-crypto.github.io"

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> WKWebView {
        let c = WKWebViewConfiguration()
        c.allowsInlineMediaPlayback = true
        c.websiteDataStore = .nonPersistent()      // لا وصول لجلسة التطبيق؛ وما تحفظه الصفحة يمرّ بالجسر
        c.userContentController.add(context.coordinator, name: "sp")
        let w = WKWebView(frame: .zero, configuration: c)
        w.isOpaque = false
        w.backgroundColor = .clear
        w.scrollView.isScrollEnabled = false
        w.scrollView.backgroundColor = .clear
        w.uiDelegate = context.coordinator
        w.navigationDelegate = context.coordinator
        context.coordinator.web = w
        w.loadHTMLString(Self.host, baseURL: URL(string: "https://acdemia.com/"))
        return w
    }

    func updateUIView(_ w: WKWebView, context: Context) {
        let c = context.coordinator
        let was = c.parent
        c.parent = self
        if was.dark != dark { c.send(["t": .string("ac:ev"), "n": .string("theme"), "d": .string(dark ? "dark" : "light")]) }
        if was.page != page { c.load() }
    }

    static func dismantleUIView(_ w: WKWebView, coordinator: Coordinator) {
        w.configuration.userContentController.removeScriptMessageHandler(forName: "sp")
        w.loadHTMLString("", baseURL: nil)
    }

    /// صفحةُ المضيف: إطارٌ واحدٌ مقيَّدٌ كما في الموقع، ورسائلُه تُمرَّر إلى التطبيق
    private static var host: String {
        """
        <!doctype html><html><head><meta name="viewport" content="width=device-width,initial-scale=1,maximum-scale=1">
        <style>html,body{margin:0;height:100%;background:transparent;overflow:hidden}iframe{position:absolute;inset:0;width:100%;height:100%;border:0;background:transparent}</style></head><body>
        <iframe id="f" sandbox="allow-scripts allow-same-origin allow-popups allow-popups-to-escape-sandbox allow-forms allow-pointer-lock allow-downloads allow-presentation"
          allow="fullscreen; autoplay; clipboard-write; encrypted-media; picture-in-picture" src="\(runner)"></iframe>
        <script>
        var F=document.getElementById('f');
        function toFrame(m){try{F.contentWindow.postMessage(m,'\(origin)')}catch(e){}}
        function acLoad(b,entry,ctx){var fs=b.files||{};toFrame({t:'ac:load',entry:fs[entry]!=null?entry:'index.html',files:fs,ctx:ctx})}
        window.addEventListener('message',function(e){if(e.origin!=='\(origin)'||e.source!==F.contentWindow)return;var d=e.data;if(!d||typeof d!=='object'||typeof d.t!=='string'||d.t==='ac:hb')return;
          try{webkit.messageHandlers.sp.postMessage(JSON.stringify(d))}catch(x){}});
        </script></body></html>
        """
    }

    @MainActor
    final class Coordinator: NSObject, WKScriptMessageHandler, WKUIDelegate, WKNavigationDelegate {
        var parent: SpaceWeb
        weak var web: WKWebView?
        private var folder: String?
        private var scroll: [String: Double] = [:]
        private var timer: Date?
        private var count = 0
        private var second = Date.distantPast

        init(_ p: SpaceWeb) { parent = p }

        /// رابطٌ يفتح نافذةً جديدة: خارج التطبيق
        func webView(_ w: WKWebView, createWebViewWith c: WKWebViewConfiguration, for a: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
            leave(a.request.url)
            return nil
        }

        /// الصفحةُ لا تُبدّل المضيف: ما قصد الإطارَ الرئيس يُفتح خارجًا
        func webView(_ w: WKWebView, decidePolicyFor a: WKNavigationAction) async -> WKNavigationActionPolicy {
            guard a.targetFrame?.isMainFrame == true, a.navigationType != .other else { return .allow }
            leave(a.request.url)
            return .cancel
        }

        private func leave(_ u: URL?) {
            guard let u, u.scheme == "https" || u.scheme == "http" else { return }
            UIApplication.shared.open(u)
        }

        func userContentController(_ c: WKUserContentController, didReceive m: WKScriptMessage) {
            // حدُّ المعدّل كما في الموقع: ثمانون رسالةً في الثانية
            let now = Date()
            if now.timeIntervalSince(second) > 1 { second = now; count = 0 }
            count += 1
            guard count <= 80, m.frameInfo.isMainFrame, let t = m.body as? String, let d = try? JSONDecoder().decode(JSONValue.self, from: Data(t.utf8)) else { return }
            switch d["t"]?.string {
            case "ac:runner": load()
            case "ac:shown", "ac:ready": parent.onShown()
            case "ac:page": after(6) { [weak self] in self?.parent.onShown() }
            case "ac:scroll": if let y = d["y"]?.double { scroll[parent.page] = y }
            case "ac:call":
                parent.onShown()
                if let id = d["id"]?.string, let m = d["m"]?.string { call(id, m, d["a"]) }
            default: break
            }
        }

        private func after(_ s: Double, _ f: @escaping () -> Void) { DispatchQueue.main.asyncAfter(deadline: .now() + s, execute: f) }

        func load() {
            let ctx: [String: JSONValue] = ["theme": .string(parent.dark ? "dark" : "light"), "lang": .string(L10n.current.rawValue), "title": .string(L("مساحة الملخّص", "Summary space")),
                                            "view": .string(parent.state.summaryView.rawValue), "zoom": .number(1), "scroll": .number(scroll[parent.page] ?? 0)]
            run("acLoad(\(parent.bundle),\(js(.string(parent.page))),\(js(.object(ctx))))")
        }

        func send(_ o: [String: JSONValue]) { run("toFrame(\(js(.object(o))))") }

        private func run(_ s: String) { web?.evaluateJavaScript(s, completionHandler: nil) }
        private func js(_ v: JSONValue) -> String { (try? JSONEncoder().encode(v)).flatMap { String(data: $0, encoding: .utf8) } ?? "null" }
        private func reply(_ id: String, _ data: JSONValue, ok: Bool = true, err: String? = nil) {
            var o: [String: JSONValue] = ["t": .string("ac:res"), "id": .string(id), "ok": .bool(ok), "data": data]
            if let err { o["err"] = .string(err) }
            send(o)
        }
        private func key(_ v: JSONValue?) -> String { String((v?.string ?? "").prefix(120)) }

        // MARK: ما أُكمل في الصفحة

        private var doneName: String { "sp.done." + parent.scope }
        private var storeName: String { "sp.store." + parent.scope }
        /// بطاقةٌ حقيقيّةٌ في المجلد مفتاحُها ‎`ak`‎: إكمالُها إكمالُ التطبيق نفسُه
        private func record(_ k: String) -> String? {
            for n in parent.entry.pack.summary.leaves { if case .card(let c) = n, c.key == k { return c.recordID } }
            return nil
        }
        private var done: [String] {
            var out = Set(LocalPrefs.get(doneName, as: [String].self) ?? [])
            for n in parent.entry.pack.summary.leaves { if case .card(let c) = n, let k = c.key, PackProgress.shared.isDone(c.recordID) { out.insert(k) } }
            return Array(out)
        }

        private func call(_ id: String, _ m: String, _ a: JSONValue?) {
            let pack = parent.entry.pack
            let questions = pack.bank.questions
            func about(_ ks: [String]) -> [PackNode.Question] { questions.filter { q in ks.contains { q.links.contains($0) || q.key == $0 } } }
            switch m {
            case "folders.set":
                if folder == nil { folder = a?.array?.first?["key"]?.string }
                reply(id, .bool(true))
            case "folders.current": reply(id, folder.map { .string($0) } ?? .null)
            case "progress.items": reply(id, .bool(true))
            case "progress.get": reply(id, .object(["done": .array(done.map { .string($0) })]))
            case "progress.done":
                let k = key(a?["key"]), on = a?["v"]?.bool ?? ((a?["v"]?.int ?? 0) != 0)
                guard !k.isEmpty else { reply(id, .null, ok: false, err: "key"); return }
                if let r = record(k) { if PackProgress.shared.isDone(r) != on { PackProgress.shared.toggleDone(r) } }
                else {
                    var s = Set(LocalPrefs.get(doneName, as: [String].self) ?? [])
                    if on { s.insert(k) } else { s.remove(k) }
                    LocalPrefs.set(doneName, Array(s.prefix(2000)))
                }
                send(["t": .string("ac:ev"), "n": .string("progress"), "d": .object(["done": .array(done.map { .string($0) })])])
                reply(id, .bool(true))
            case "store.get":
                let s = LocalPrefs.get(storeName, as: [String: JSONValue].self) ?? [:]
                reply(id, s[key(a)] ?? .null)
            case "store.set":
                guard let v = a?["v"] else { reply(id, .null, ok: false, err: "bad value"); return }
                if js(v).count > 16_000 { reply(id, .null, ok: false, err: "too big"); return }
                var s = LocalPrefs.get(storeName, as: [String: JSONValue].self) ?? [:]
                s[key(a?["k"])] = v
                if js(.object(s)).count > 64_000 { reply(id, .null, ok: false, err: "store full"); return }
                LocalPrefs.set(storeName, s)
                reply(id, .bool(true))
            case "bank.count":
                var o: [String: JSONValue] = [:]
                for k in (a?.array ?? []).prefix(300) { let t = key(k); o[t] = .number(Double(about([t]).count)) }
                reply(id, .object(o))
            case "bank.open", "bank.quiz":
                let ks = a?.array.map { $0.prefix(50).map { key($0) } } ?? [key(a)]
                let qs = about(ks)
                parent.state.openBank(qs.map(\.id))
                reply(id, .number(Double(qs.count)))
            case "source.list":
                reply(id, .array(pack.references.enumerated().map { i, f in
                    .object(["key": .string(i == 0 ? "book" : "book\(i + 1)"), "name": .string(f.title), "pages": .number(Double(f.pages ?? 0))])
                }))
            case "source.open":
                let k = a?["src"]?.string ?? "book"
                let i = k == "book" ? 0 : (Int(k.dropFirst(4)) ?? 1) - 1
                guard pack.references.indices.contains(i) else { reply(id, .null, ok: false, err: "no source"); return }
                parent.state.openSource(i, page: max(1, a?["page"]?.int ?? 1))
                reply(id, .bool(true))
            case "timer.start":
                if timer == nil { timer = .now }
                reply(id, .number(Double((LocalPrefs.get("sp.time." + parent.scope, as: Int.self) ?? 0) / 60)))
            case "timer.stop":
                var t = LocalPrefs.get("sp.time." + parent.scope, as: Int.self) ?? 0
                if let s = timer { t += min(4 * 3600, Int(Date().timeIntervalSince(s))); timer = nil; LocalPrefs.set("sp.time." + parent.scope, t) }
                reply(id, .number(Double(t / 60)))
            default: reply(id, .null, ok: false, err: "unknown: " + m.prefix(40))
            }
        }
    }
}

extension MaydanState {
    /// صفحةُ المجلد تطلب أسئلتها: يُفتح البنكُ على مجلدها
    func openBank(_ ids: [String]) {
        guard let first = ids.first else { return }
        func path(_ ns: [PackNode], _ trail: [String]) -> [String]? {
            for n in ns {
                if n.id == first { return trail }
                if case .folder(let f) = n, let hit = path(f.children, trail + [f.id]) { return hit }
            }
            return nil
        }
        withAnimation(Motion.pane) {
            if !isOpen(.bank) { toggle(.bank) }
            bankTab = .bank
            for f in path(entry.pack.bank, []) ?? [] where isFolded(.bank, f) { toggleFold(.bank, f) }
            picked = Set(ids)
            focus = .bank
        }
    }

    func openSource(_ i: Int, page p: Int) {
        withAnimation(Motion.pane) {
            if !isOpen(.references) { toggle(.references) }
            source = i; page = max(0, p - 1); bookOpen = true; focus = .references
        }
    }
}
