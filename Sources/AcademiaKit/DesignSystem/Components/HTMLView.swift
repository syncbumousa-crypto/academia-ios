import SwiftUI
import WebKit

/// متن البطاقة HTML (صور، قوائم، اتجاهٌ مختلط) — يُعرض في WKWebView خفيفٍ بارتفاعٍ يتبع المحتوى.
/// الصور النسبية `../assets/cards/original/…` تُقرأ من جذر الموقع، وتُبدَّل إلى `light/` أو `dark/` حسب الجلد
/// (الصور «مخبوزة» ثلاثًا: لا حساب بكسلات وقت العرض).
struct HTMLView: UIViewRepresentable {
    let html: String
    var theme: Theme
    var fontSize: CGFloat = 17
    var lang: String? = nil
    @Binding var height: CGFloat

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> WKWebView {
        let cfg = WKWebViewConfiguration()
        cfg.websiteDataStore = .nonPersistent()      // لا وصول لرموز التطبيق ولا ذاكرة بين البطائق
        cfg.userContentController.add(context.coordinator, name: "h")
        cfg.defaultWebpagePreferences.allowsContentJavaScript = true
        let wv = WKWebView(frame: .zero, configuration: cfg)
        wv.isOpaque = false
        wv.backgroundColor = .clear
        wv.scrollView.isScrollEnabled = false
        wv.scrollView.backgroundColor = .clear
        wv.navigationDelegate = context.coordinator
        return wv
    }

    func updateUIView(_ wv: WKWebView, context: Context) {
        context.coordinator.parent = self
        let doc = Self.document(html, theme: theme, fontSize: fontSize, lang: lang)
        if context.coordinator.last != doc {
            context.coordinator.last = doc
            wv.loadHTMLString(doc, baseURL: URL(string: "https://acdemia.com/Almaslakh/"))
        }
    }

    static func document(_ body: String, theme: Theme, fontSize: CGFloat, lang: String?) -> String {
        let html = APIClient.cardImageVariant(body, dark: theme.isDark)
        let dir = lang == "en" ? "ltr" : (lang == "ar" ? "rtl" : "auto")
        let ink = theme.isDark ? "#eef5f6" : "#35455c"
        return """
        <!doctype html><html dir="\(dir)"><head><meta name="viewport" content="width=device-width,initial-scale=1,maximum-scale=1">
        <style>
        html,body{margin:0;padding:0;background:transparent;color:\(ink);font:500 \(Int(fontSize))px -apple-system,'IBM Plex Sans Arabic',sans-serif;line-height:1.55;-webkit-text-size-adjust:none;word-wrap:break-word}
        img{max-width:100%;height:auto;border-radius:10px;display:block;margin:6px auto}
        ul,ol{padding-inline-start:1.3em} li{margin:.2em 0}
        b,strong{font-weight:700} a{color:\(theme.isDark ? "#e1c172" : "#2c5e65")}
        table{border-collapse:collapse;width:100%} td,th{border:1px solid rgba(127,127,127,.3);padding:4px 6px}
        .cz{background:rgba(225,193,114,.25);border-radius:6px;padding:0 4px}
        </style></head><body><div id="c">\(html)</div>
        <script>
        function h(){window.webkit.messageHandlers.h.postMessage(document.getElementById('c').getBoundingClientRect().height)}
        new ResizeObserver(h).observe(document.getElementById('c'));
        document.querySelectorAll('img').forEach(function(i){i.addEventListener('load',h);i.addEventListener('error',function(){
          if(i.src.indexOf('/cards/light/')>0||i.src.indexOf('/cards/dark/')>0){i.src=i.src.replace(/\\/cards\\/(light|dark)\\//,'/cards/original/')}})});
        h();
        </script></body></html>
        """
    }

    /// بروتوكولا WebKit معزولان على الخيط الرئيس في SDK iOS 18 — فالمنسّق كذلك صراحةً
    @MainActor
    final class Coordinator: NSObject, WKScriptMessageHandler, WKNavigationDelegate {
        var parent: HTMLView
        var last: String?
        init(_ p: HTMLView) { parent = p }

        func userContentController(_ c: WKUserContentController, didReceive m: WKScriptMessage) {
            guard let h = (m.body as? NSNumber)?.doubleValue ?? (m.body as? Double) else { return }
            let v = max(20, CGFloat(h) + 4)
            if abs(v - parent.height) > 1 {
                let binding = parent.$height
                DispatchQueue.main.async { binding.wrappedValue = v }
            }
        }

        // الروابط تُفتح خارج البطاقة — الصيغة غير المتزامنة تتجنّب اختلاف توقيع `decisionHandler` بين نسخ SDK
        func webView(_ w: WKWebView, decidePolicyFor a: WKNavigationAction) async -> WKNavigationActionPolicy {
            if a.navigationType == .linkActivated, let url = a.request.url {
                _ = await UIApplication.shared.open(url)
                return .cancel
            }
            return .allow
        }
    }
}

/// متنٌ HTML بارتفاعٍ ذاتيّ — الغلاف الذي تستعمله الشاشات
struct CardHTML: View {
    @Environment(\.theme) private var theme
    let html: String
    var fontSize: CGFloat = 17
    var lang: String? = nil
    @State private var height: CGFloat = 40

    var body: some View {
        if Self.isPlain(html) {
            Text(HTMLText.plain(html) ?? "")
                .font(.plex(size: fontSize, weight: .medium))
                .foregroundStyle(theme.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
                .environment(\.layoutDirection, lang == "en" ? .leftToRight : (lang == "ar" ? .rightToLeft : .rightToLeft))
        } else {
            HTMLView(html: html, theme: theme, fontSize: fontSize, lang: lang, height: $height)
                .frame(height: height)
        }
    }

    /// نصٌّ بلا صور ولا جداول ⇐ Text أصيل (أسرع وأوضح لقارئ الشاشة)
    static func isPlain(_ s: String) -> Bool {
        !(s.contains("<img") || s.contains("<table") || s.contains("<ul") || s.contains("<ol") || s.contains("<span style") || s.contains("<sub") || s.contains("<sup") || s.contains("class=\"cz\""))
    }
}
