import SwiftUI

/// التحديث من GitHub: التطبيق يقارن رقمه برقم `version.txt` في المستودع العام،
/// وزرّ «حدّث» يشغّل اختصار iOS اسمه «تحديث أكاديميا» — ينزّل `Academia.swiftpm.zip`
/// ويستبدل به مشروع Swift Playgrounds. ثم ▶︎ في Playgrounds يبني الكود الجديد.
@MainActor
@Observable
final class Updater {
    static let shared = Updater()
    static let shortcutName = "تحديث أكاديميا"
    static let versionURL = "https://raw.githubusercontent.com/syncbumousa-crypto/academia-ios/main/version.txt"
    static let zipURL = "https://raw.githubusercontent.com/syncbumousa-crypto/academia-ios/main/Academia.swiftpm.zip"

    private(set) var remote: String?
    var current: String { BuildInfo.stamp }
    var hasUpdate: Bool { remote.map { $0 != current && $0 > current } ?? false }

    func check() async {
        guard var c = URLComponents(string: Self.versionURL) else { return }
        c.queryItems = [URLQueryItem(name: "t", value: String(Int(Date().timeIntervalSince1970)))]   // يتجاوز الخبء
        guard let url = c.url else { return }
        var req = URLRequest(url: url)
        req.cachePolicy = .reloadIgnoringLocalCacheData
        if let (data, resp) = try? await URLSession.shared.data(for: req),
           (resp as? HTTPURLResponse)?.statusCode == 200,
           let s = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty {
            remote = s
        }
    }

    /// يشغّل الاختصار — وإن لم يُفتح تطبيق الاختصارات يرجع false
    func runShortcut() async -> Bool {
        let name = Self.shortcutName.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        guard let url = URL(string: "shortcuts://run-shortcut?name=\(name)") else { return false }
        return await UIApplication.shared.open(url)
    }
}

/// شريط «فيه تحديث» أعلى «استكشاف»
struct UpdateBanner: View {
    @Environment(\.theme) private var theme
    @State private var updater = Updater.shared

    var body: some View {
        Group {
            if updater.hasUpdate {
                HStack(spacing: 10) {
                    Image(systemName: "arrow.down.circle.fill").font(.title3).foregroundStyle(theme.gold)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L("فيه تحديث جديد", "A new update is available")).font(.plex(.subheadline, weight: .bold)).foregroundStyle(theme.ink)
                        Text(L("النسخة \(updater.remote ?? "")", "Version \(updater.remote ?? "")")).font(.plex(.caption)).foregroundStyle(theme.inkSoft)
                    }
                    Spacer()
                    UpdateButton(compact: true)
                }
                .padding(12)
                .glassRounded(18)
                .padding(.horizontal, 16)
            }
        }
        .task { await updater.check() }
    }
}

/// زرّ «حدّث» — يشغّل الاختصار، ويعرض طريقة إعداده إن لم يوجد
struct UpdateButton: View {
    @Environment(\.theme) private var theme
    var compact = false
    @State private var showHelp = false
    @State private var ran = false

    var body: some View {
        Button {
            Task {
                let ok = await Updater.shared.runShortcut()
                if ok { ran = true } else { showHelp = true }
            }
        } label: {
            Label(L("حدّث", "Update"), systemImage: "arrow.triangle.2.circlepath")
                .font(.plex(compact ? .footnote : .subheadline, weight: .bold))
                .padding(.horizontal, 14).frame(height: compact ? 34 : 44)
                .background(Capsule().fill(theme.pill))
                .foregroundStyle(theme.onAccent)
        }
        .buttonStyle(.plain)
        .sheet(isPresented: $showHelp) { ShortcutHelpSheet() }
        .alert(L("بعد ما يخلص الاختصار", "When the shortcut finishes"), isPresented: $ran) {
            Button(L("تمام", "OK")) {}
        } message: {
            Text(L("ارجع لـ Swift Playgrounds، اقفل المشروع وافتحه، واضغط ▶︎.", "Go back to Swift Playgrounds, close and reopen the project, then press ▶︎."))
        }
    }
}

/// طريقة إعداد الاختصار — مرّة واحدة
struct ShortcutHelpSheet: View {
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    @State private var copied = false

    var body: some View {
        NavigationStack {
            List {
                Section(L("مرّة واحدة: سوِّ الاختصار", "Once: create the shortcut")) {
                    step(1, L("افتح تطبيق «الاختصارات» واضغط +", "Open the Shortcuts app and tap +"))
                    step(2, L("سمّه «\(Updater.shortcutName)» بالضبط", "Name it «\(Updater.shortcutName)» exactly"))
                    step(3, L("أضف «الحصول على محتويات URL» والصق الرابط تحت", "Add «Get Contents of URL» and paste the link below"))
                    step(4, L("أضف «استخراج الأرشيف»", "Add «Extract Archive»"))
                    step(5, L("أضف «حفظ الملف»: أطفئ «اسأل عن مكان الحفظ»، واختر مجلد Playgrounds في «على الآيباد»، وشغّل «الاستبدال»", "Add «Save File»: turn off «Ask Where to Save», pick the Playgrounds folder, turn on «Overwrite If File Exists»"))
                }
                Section(L("الرابط", "Link")) {
                    Text(Updater.zipURL).font(.system(.caption, design: .monospaced)).textSelection(.enabled)
                        .environment(\.layoutDirection, .leftToRight)
                    Button(copied ? L("نُسخ ✓", "Copied ✓") : L("انسخ الرابط", "Copy link")) {
                        UIPasteboard.general.string = Updater.zipURL; copied = true
                    }
                }
                Section {
                    Text(L("بعدها زرّ «حدّث» يشغّله: ينزّل آخر نسخة ويستبدل المشروع. ثم في Playgrounds: اقفل المشروع وافتحه، واضغط ▶︎.",
                           "Then «Update» runs it: it downloads the latest version and replaces the project. In Playgrounds: close and reopen the project, then press ▶︎."))
                        .font(.footnote)
                }
            }
            .navigationTitle(L("زرّ التحديث", "Update button"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(L("تم", "Done")) { dismiss() } } }
        }
    }

    private func step(_ n: Int, _ t: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text("\(n)").font(.headline).frame(width: 26, height: 26).background(Circle().fill(theme.pill)).foregroundStyle(theme.onAccent)
            Text(t).font(.subheadline)
        }
    }
}
