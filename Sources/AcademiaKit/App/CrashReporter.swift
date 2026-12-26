import SwiftUI
import Darwin

/// مُسجِّل الطيحات — لأنّ Swift Playgrounds لا يُظهر سبب الطيحة.
/// يحوّل مخرج الأخطاء (stderr) إلى ملفّ — ففيه نصّ `Fatal error: … file … line …` الذي تكتبه Swift —
/// ويلتقط الاستثناءات والإشارات (SIGABRT, SIGTRAP…) مع مكدّس الاستدعاء،
/// ويكتب «آخر خطوة» وصلها الإقلاع. وفي الفتحة التالية يعرض التقرير مع زرّ نسخ.
enum CrashReporter {
    private static let dir: URL = {
        let d = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("diag", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }()
    private static var logURL: URL { dir.appendingPathComponent("stderr.log") }
    private static var prevLogURL: URL { dir.appendingPathComponent("stderr.prev.log") }
    private static var crashURL: URL { dir.appendingPathComponent("crash.txt") }
    private static let runningKey = "ac.diag.running"
    private static let stepKey = "ac.diag.step"
    private static let earlyKey = "ac.diag.early"

    /// تقرير الطيحة السابقة (إن وُجدت) — يُقرأ مرة عند الإقلاع
    nonisolated(unsafe) private(set) static var lastReport: String?

    static func install() {
        let d = UserDefaults.standard
        let crashedBefore = d.bool(forKey: runningKey)
        let lastStep = d.string(forKey: stepKey) ?? "—"

        // ١ · احفظ سجلّ المرّة الماضية قبل أن يُكتب فوقه
        try? FileManager.default.removeItem(at: prevLogURL)
        try? FileManager.default.moveItem(at: logURL, to: prevLogURL)

        var parts: [String] = []
        if let c = try? String(contentsOf: crashURL, encoding: .utf8), !c.isEmpty { parts.append(c) }
        let prevLog = (try? String(contentsOf: prevLogURL, encoding: .utf8)) ?? ""
        let fatalInLog = prevLog.contains("Fatal error") || prevLog.contains("fatal error")
        // إيقاف Playgrounds يقتل التطبيق بلا خلفيّة — فلا يُعدّ طيحةً ما لم يكن دليل:
        // ملفّ إشارة/استثناء، أو «Fatal error» في السجلّ، أو توقّفٌ قبل اكتمال الإقلاع
        // وتوقّفٌ قبل اكتمال الإقلاع مرّةً واحدة غالبًا قتلُ Playgrounds له وهو يحدّث الحزمة (لا سجلّ فيه إلّا ملاحظات
        // الخطوط) — فلا يُعرض إلّا إن تكرّر في إقلاعين متتاليين
        let earlyStop = crashedBefore && lastStep != "ready" && lastStep != "—"
        let early = earlyStop ? d.integer(forKey: earlyKey) + 1 : 0
        d.set(early, forKey: earlyKey)
        let real = !parts.isEmpty || fatalInLog || early >= 2
        if real {
            parts.insert("آخر خطوة: \(lastStep)", at: 0)
            if let log = try? String(contentsOf: prevLogURL, encoding: .utf8) {
                let tail = log.split(separator: "\n", omittingEmptySubsequences: false).suffix(60).joined(separator: "\n")
                if !tail.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { parts.append("— stderr —\n" + tail) }
            }
            lastReport = parts.joined(separator: "\n\n")
        }
        try? FileManager.default.removeItem(at: crashURL)

        // ٢ · من الآن: stderr إلى ملفّ (رسائل Swift القاتلة تُكتب هنا)
        FileManager.default.createFile(atPath: logURL.path, contents: nil)
        if let fd = fopen(logURL.path, "a") { setvbuf(fd, nil, _IONBF, 0); dup2(fileno(fd), STDERR_FILENO) }

        // ٣ · الاستثناءات والإشارات
        NSSetUncaughtExceptionHandler { e in
            CrashReporter.writeCrash("استثناء: \(e.name.rawValue)\n\(e.reason ?? "")\n" + e.callStackSymbols.prefix(40).joined(separator: "\n"))
        }
        for sig in [SIGABRT, SIGILL, SIGSEGV, SIGBUS, SIGTRAP, SIGFPE] {
            signal(sig) { s in
                CrashReporter.writeCrash("إشارة \(s)\n" + Thread.callStackSymbols.prefix(40).joined(separator: "\n"))
                signal(s, SIG_DFL)
                raise(s)
            }
        }

        d.set(true, forKey: runningKey)
        step("install")
    }

    /// خطوةٌ وصلها التطبيق — ليُعرف أين وقف إن طاح
    static func step(_ s: String) { UserDefaults.standard.set(s, forKey: stepKey) }

    /// الإقلاع اكتمل: الواجهة ظهرت — فالطيحة بعدها ليست طيحة إقلاع
    static func launched() {
        step("ready")
        UserDefaults.standard.set(0, forKey: earlyKey)
        // نُبقي العلَم مرفوعًا ما دام التطبيق يعمل؛ يُنزل حين يذهب للخلفية بسلام
    }

    static func wentToBackground() { UserDefaults.standard.set(false, forKey: runningKey) }
    static func cameToForeground() { UserDefaults.standard.set(true, forKey: runningKey) }

    static func clearReport() { lastReport = nil }

    fileprivate static func writeCrash(_ text: String) {
        let s = "[\(Date())]\n" + text
        try? s.write(to: crashURL, atomically: false, encoding: .utf8)
    }
}

/// شاشة التقرير: تظهر مرة بعد الطيحة، بنسخٍ ومشاركة
struct CrashReportSheet: View {
    @Environment(\.dismiss) private var dismiss
    let report: String
    @State private var copied = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text("التطبيق طاح في المرّة الماضية. انسخ هذا وأرسله لي:")
                        .font(.headline)
                    Text(report)
                        .font(.system(.caption, design: .monospaced))
                        .textSelection(.enabled)
                        .environment(\.layoutDirection, .leftToRight)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(10)
                        .background(RoundedRectangle(cornerRadius: 10).fill(Color.gray.opacity(0.15)))
                }
                .padding()
            }
            .navigationTitle("تقرير الطيحة")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("إغلاق") { CrashReporter.clearReport(); dismiss() } }
                ToolbarItem(placement: .primaryAction) {
                    Button(copied ? "نُسخ ✓" : "انسخ") { UIPasteboard.general.string = report; copied = true }
                }
            }
        }
    }
}

/// شاشة البوّابة: التقرير بملء الشاشة، وزرّ نسخ، و«متابعة» تفتح التطبيق
struct CrashGate: View {
    let report: String
    var proceed: () -> Void
    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("التطبيق طاح في المرّة الماضية").font(.title2.bold())
            Text("انسخ التقرير وأرسله، ثم اضغط «متابعة».").font(.subheadline).foregroundStyle(.secondary)
            ScrollView {
                Text(report)
                    .font(.system(.caption, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .environment(\.layoutDirection, .leftToRight)
                    .padding(10)
            }
            .background(RoundedRectangle(cornerRadius: 12).fill(Color.gray.opacity(0.15)))
            HStack(spacing: 12) {
                Button(copied ? "نُسخ ✓" : "انسخ التقرير") { UIPasteboard.general.string = report; copied = true }
                    .buttonStyle(.borderedProminent)
                Button("متابعة", action: proceed).buttonStyle(.bordered)
            }
        }
        .padding(24)
        .environment(\.layoutDirection, .rightToLeft)
    }
}
