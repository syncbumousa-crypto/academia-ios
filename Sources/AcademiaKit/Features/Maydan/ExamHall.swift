import SwiftUI
import WebKit

/// كرّاسةُ الأسئلة كما تنتظرها القاعة: لكلّ سؤالٍ نوعُه ونصُّه الخالص، وخياراتُه أو صورتُه وأقنعتُه — والجوابُ لا يُرسَل
struct HallPaper: Identifiable {
    let id = UUID()
    let json: String

    init(units: [ExamUnit], code: String, minutes: Int) {
        let qs: [JSONValue] = units.enumerated().map { i, u in Self.one(u, i + 1) }
        let o: [String: JSONValue] = ["code": .string(code), "when": .number(Double(Stamp.ms())), "qs": .array(qs), "min": .number(Double(minutes))]
        json = (try? JSONEncoder().encode(JSONValue.object(o))).flatMap { String(data: $0, encoding: .utf8) } ?? "null"
    }

    private static func one(_ u: ExamUnit, _ n: Int) -> JSONValue {
        let it = u.item
        var o: [String: JSONValue] = ["n": .number(Double(n)), "k": .string(it.kind.rawValue)]
        o["t"] = .string(RichDoc.of(u.ask).plain(blank: it.kind == .cloze ? (u.number.map { Set([$0]) } ?? []) : nil))
        switch it.kind {
        case .q: o["opts"] = .array(it.options.map { JSONValue.string(RichDoc.of($0).plain(blank: nil)) })
        case .io:
            o["t"] = .string(L("اكتب ما تحت كل مربع مرقم", "Write what is under each numbered box"))
            for b in RichDoc.of(it.front).blocks {
                guard case .image(let src, let xs) = b else { continue }
                o["img"] = .string(CardImage.url(src, variant: "light")?.absoluteString ?? "")
                o["masks"] = .array(xs.filter { $0.fixed || u.number == nil || $0.index == u.number }.map { m in
                    var d: [String: JSONValue] = ["l": .number(m.left), "t": .number(m.top), "w": .number(m.width), "h": .number(m.height)]
                    d["ell"] = .bool(m.oval); d["ask"] = .bool(!m.fixed); d["no"] = .number(Double(m.index))
                    return .object(d)
                })
                break
            }
        default: break
        }
        return .object(o)
    }
}

extension RichDoc {
    /// نصُّه الخالص، ومكانَ الفراغ المسؤول عنه شَرَطة (‎`[]`‎: كلُّها)
    func plain(blank: Set<Int>?) -> String {
        blocks.compactMap { b -> String? in
            guard case .text(let runs, let marker, _) = b else { return nil }
            let t = runs.map { r in
                if let k = r.cloze, let blank, blank.isEmpty || blank.contains(k) { return " ________ " }
                return r.text
            }.joined()
            return (marker.map { $0 + " " } ?? "") + t
        }.joined(separator: "\n")
    }
}

/// «ورقي بالمسلخ»: قاعةُ الاختبار ثلاثيّةُ الأبعاد من الموقع نفسِه، تملأ الشاشة وفيها كرّاستُك
struct ExamHall: View {
    @Environment(\.dismiss) private var dismiss
    let paper: HallPaper
    @State private var ready = false
    @State private var failed = false

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color(hex: 0x151b1e).ignoresSafeArea()
            HallWeb(json: paper.json, ready: { withAnimation(.easeOut(duration: 0.4)) { ready = true } }, failed: { failed = true })
                .ignoresSafeArea()
                .opacity(ready ? 1 : 0)
            if !ready {
                VStack(spacing: 14) {
                    if failed { Text(L("تعذّر فتح القاعة. تحقّق من الاتصال وأعد المحاولة.", "Couldn't open the hall. Check your connection and try again.")).font(.postText(size: 14, weight: .semibold)).multilineTextAlignment(.center) }
                    else { ProgressView().tint(.white); Text(L("تُجهَّز القاعة", "Preparing the hall")).font(.postText(size: 14, weight: .semibold)) }
                }
                .foregroundStyle(.white).padding(30).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            Button { dismiss() } label: {
                Image(systemName: "xmark").font(.system(size: 15, weight: .bold)).foregroundStyle(.white).frame(width: 42, height: 42)
                    .background(Circle().fill(Color(hex: 0x12191c).opacity(0.82))).overlay(Circle().strokeBorder(.white.opacity(0.12), lineWidth: 1)).contentShape(Circle())
            }
            .buttonStyle(PressScale()).padding(14)
            .accessibilityLabel(L("الخروج من القاعة", "Leave the hall"))
        }
        // صفحةُ القاعة تضع رقمَ المقعد يمينًا: فالخروجُ يسارًا
        .environment(\.layoutDirection, .leftToRight)
        .preferredColorScheme(.dark)
    }
}

private struct HallWeb: UIViewRepresentable {
    let json: String
    let ready: () -> Void
    let failed: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> WKWebView {
        let c = WKWebViewConfiguration()
        c.allowsInlineMediaPlayback = true
        c.mediaTypesRequiringUserActionForPlayback = []
        let w = WKWebView(frame: .zero, configuration: c)
        w.isOpaque = false
        w.backgroundColor = .clear
        w.scrollView.isScrollEnabled = false
        w.scrollView.contentInsetAdjustmentBehavior = .never
        w.navigationDelegate = context.coordinator
        if let u = URL(string: "https://acdemia.com/assets/hall/index.html") { w.load(URLRequest(url: u)) }
        return w
    }
    func updateUIView(_ w: WKWebView, context: Context) { context.coordinator.parent = self }
    /// يتوقّف المشهدُ وصوتُه مع الخروج
    static func dismantleUIView(_ w: WKWebView, coordinator: Coordinator) { w.loadHTMLString("", baseURL: nil) }

    @MainActor
    final class Coordinator: NSObject, WKNavigationDelegate {
        var parent: HallWeb
        init(_ p: HallWeb) { parent = p }
        func webView(_ w: WKWebView, didFinish n: WKNavigation!) {
            w.evaluateJavaScript("window.postMessage({type:'acad-exam',exam:\(parent.json)},location.origin)", completionHandler: nil)
            parent.ready()
        }
        func webView(_ w: WKWebView, didFail n: WKNavigation!, withError e: Error) { parent.failed() }
        func webView(_ w: WKWebView, didFailProvisionalNavigation n: WKNavigation!, withError e: Error) { parent.failed() }
    }
}
