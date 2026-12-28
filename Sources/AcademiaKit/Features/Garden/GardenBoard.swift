import SwiftUI
import WebKit

/// «البستان» في الحساب: مشهدُه بآخر أشجاره، وعددُ ما زُرع وساعاتُه، وتحته أرقامُ المذاكرة وخريطةُ السنة.
/// ضغطُ المشهد يفتح بستانَ الموقع كاملًا بأيّامه وتقويمه
struct GardenBoard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    /// ‎nil‎: أكاديميا كلُّها
    let community: Community?
    @State private var full = Rehearsal.full

    var body: some View {
        let log = GardenLog.of(model.session.uid)
        let act = Activity.all()
        let answers = act.values.reduce(0) { $0 + ($1.first ?? 0) }
        let communities = community.map { [$0] } ?? Community.allCases
        let cards = communities.reduce(0) { $0 + model.study($1).records.count }
        let exams = communities.reduce(0) { $0 + model.study($1).exams.count }
        VStack(spacing: 0) {
            Button { full = true } label: {
                GardenScene(trees: log.latest)
                    .overlay { if log.latest.isEmpty { waiting } }
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L("افتح البستان كاملًا", "Open the full garden"))

            HStack(spacing: 0) {
                AccountNumber(value: "\(log.planted)", label: L("زرعة", "plants"))
                AccountNumber(value: "\(log.hours)", label: L("ساعة", "hours"))
                AccountNumber(value: "\(log.streak)", label: L("يوم ورا بعض", "day streak"))
            }
            .padding(.vertical, 16).padding(.horizontal, 16)

            VStack(alignment: .leading, spacing: 14) {
                Text(L("مذاكرتك في التطبيق", "Your study in the app")).font(.postText(size: 15.5, weight: .bold)).foregroundStyle(theme.ink).padding(.horizontal, 2)
                HStack(spacing: 10) {
                    cell("\(cards)", L("بطاقة ذاكرتَها", "cards studied"))
                    cell("\(exams)", L("اختبارًا", "exams"))
                    cell("\(answers)", L("جوابًا", "answers"))
                }
                YearHeatmap(activity: act)
            }
            .padding(.horizontal, 16)
        }
        .fullScreenCover(isPresented: $full) { GardenFull(demo: log.planted > 0).themed(community.map { Space.community($0) } ?? .hub) }
    }

    /// لا شجرةَ وعدًا: يُقال ما سيكون
    private var waiting: some View {
        VStack(spacing: 5) {
            Text(L("بستانك ينتظر أول شجرة", "Your garden awaits its first tree")).font(.postText(size: 17, weight: .bold))
            Text(L("الأشجار بتنزرع من مذاكرتك، وهذا يجي قريبًا", "Trees will grow from your studying. Coming soon")).font(.postText(size: 13, weight: .medium)).opacity(0.92)
        }
        .foregroundStyle(.white).shadow(color: .black.opacity(0.35), radius: 6, y: 1)
        .multilineTextAlignment(.center).padding(.horizontal, 24).padding(.bottom, 40)
    }

    private func cell(_ v: String, _ t: String) -> some View {
        VStack(spacing: 2) {
            Text(verbatim: v).font(.postText(size: 19, weight: .bold)).monospacedDigit().foregroundStyle(theme.ink)
            Text(t).font(.postText(size: 12, weight: .medium)).foregroundStyle(theme.inkSoft).lineLimit(1).minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity).padding(.vertical, 12).padding(.horizontal, 6)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(theme.ink.opacity(0.06)))
    }
}

/// رقمٌ وتحته اسمُه (‎.st‎)
struct AccountNumber: View {
    @Environment(\.theme) private var theme
    let value: String
    let label: String
    var body: some View {
        VStack(spacing: 1) {
            Text(verbatim: value).font(.postText(size: 19, weight: .bold)).monospacedDigit().foregroundStyle(theme.ink).lineLimit(1)
            Text(label).font(.postText(size: 12.5, weight: .medium)).foregroundStyle(theme.inkSoft).lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

/// بستانُ الموقع نفسُه ملءَ الشاشة: الأيّامُ والرجوعُ بالزمن والتقويمُ والمواقيت (‎platform/bustan.js‎ من الموقع)
struct GardenFull: View {
    @Environment(\.dismiss) private var dismiss
    let demo: Bool
    @State private var failed = false

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color(hex: 0x3f86c0).ignoresSafeArea()
            if failed {
                VStack(spacing: 10) {
                    Text(L("تعذّر فتح البستان. تحقق من اتصالك.", "The garden couldn't open. Check your connection.")).font(.postText(size: 15, weight: .bold)).foregroundStyle(.white)
                    Button(L("حاول مرة ثانية", "Try again")) { failed = false }.font(.postText(size: 14, weight: .bold)).foregroundStyle(Color(hex: 0xf3dfa8))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                GardenWeb(demo: demo, failed: $failed).ignoresSafeArea()
            }
            Button { dismiss() } label: {
                GlyphIcon("nav-x", size: 15).foregroundStyle(.white)
                    .frame(width: 38, height: 38).background(Circle().fill(.black.opacity(0.35)))
                    .frame(width: 46, height: 46).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.leading, 10).padding(.top, 2)
            .accessibilityLabel(L("إغلاق", "Close"))
        }
        .statusBarHidden()
    }
}

private struct GardenWeb: UIViewRepresentable {
    let demo: Bool
    @Binding var failed: Bool

    func makeCoordinator() -> Coordinator { Coordinator(failed: $failed) }
    func makeUIView(context: Context) -> WKWebView {
        let c = WKWebViewConfiguration()
        c.userContentController.add(context.coordinator, name: "garden")
        let v = WKWebView(frame: .zero, configuration: c)
        v.isOpaque = false
        v.backgroundColor = .clear
        v.scrollView.isScrollEnabled = false
        v.scrollView.contentInsetAdjustmentBehavior = .never
        v.navigationDelegate = context.coordinator
        v.loadHTMLString(page, baseURL: APIClient.site)
        return v
    }
    func updateUIView(_ v: WKWebView, context: Context) {}
    static func dismantleUIView(_ v: WKWebView, coordinator: Coordinator) { v.configuration.userContentController.removeScriptMessageHandler(forName: "garden") }

    private var page: String {
        let ar = L10n.current == .ar
        return """
        <!doctype html><html lang="\(ar ? "ar" : "en")" dir="\(ar ? "rtl" : "ltr")" data-lang="\(ar ? "ar" : "en")"><head><meta charset="utf-8">
        <meta name="viewport" content="width=device-width,initial-scale=1,maximum-scale=1,viewport-fit=cover">
        <style>html,body{margin:0;height:100%;overflow:hidden;background:#3f86c0}#g{position:fixed;inset:0}#t{position:fixed;top:env(safe-area-inset-top)}</style></head>
        <body><i id="t"></i><div id="g"></div><script type="module">
        const say = m => webkit.messageHandlers.garden.postMessage(m);
        try {
          const m = await import('/platform/bustan.js');
          await m.open(document.getElementById('g'), { demo: \(demo), busy: () => false, warm: () => false,
            inset: () => ({ left: 0, right: 0, top: document.getElementById('t').getBoundingClientRect().top + 46 }) });
          say('ok');
        } catch (e) { say('fail ' + e); }
        </script></body></html>
        """
    }

    final class Coordinator: NSObject, WKScriptMessageHandler, WKNavigationDelegate {
        @Binding var failed: Bool
        init(failed: Binding<Bool>) { _failed = failed }
        func userContentController(_ c: WKUserContentController, didReceive m: WKScriptMessage) { if (m.body as? String)?.hasPrefix("fail") == true { failed = true } }
        func webView(_ v: WKWebView, didFail n: WKNavigation!, withError e: Error) { failed = true }
        func webView(_ v: WKWebView, didFailProvisionalNavigation n: WKNavigation!, withError e: Error) { failed = true }
    }
}
