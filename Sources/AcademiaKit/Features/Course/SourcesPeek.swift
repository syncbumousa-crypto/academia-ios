import SwiftUI
import QuickLook

/// درجٌ واحدٌ مفتوحٌ في الصفحة كالموقع: فتحُ غيره يطويه
@MainActor @Observable
final class SourcesDrawer {
    static let shared = SourcesDrawer()
    private(set) var open: String?
    /// آخرُ ما طُوي: يبقى فوق جيرانه حتّى يتمّ انطواؤه
    private var last: String?

    func set(_ id: String, _ on: Bool) {
        if on {
            if open != id { last = open }
            open = id
        } else if open == id {
            last = id
            open = nil
        }
    }
    func level(_ id: String) -> Double { open == id ? 10 : last == id ? 5 : 0 }
}

/// «المصادر» في المساهمة: كبسولةُ الدرج تبيّن ما فيها (مجلداتُه بألوانها وعددُه)، ثمّ العنوان، ثمّ الوصف.
/// تنفتح نافذةً فوق ما تحتها: المجلدات ثمّ الملفّات والروابط، ويُدخل المجلد ويُرجع منه بمساره
struct SourcesPeek: View {
    @Environment(\.theme) private var theme
    @Environment(\.horizontalSizeClass) private var hSize
    @Environment(\.openURL) private var openURL
    let data: SourcesData
    @Binding var expanded: Bool
    @Binding var open: Bool
    /// المجلد المفتوح داخل الدرج (‎nil‎ الجذر)
    @State private var folder: String?
    @State private var preview: URL?
    /// عرض النافذة: عرضُ العمود، ولا يزيد على ٣٤٠. وعرضُ الكبسولة المطويّة: قدرُ محتواها
    @State private var column: CGFloat = 260
    @State private var chip: CGFloat = 0
    private static let motion = Animation.spring(response: 0.42, dampingFraction: 0.9)

    private var title: String { (data.title ?? "").trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !data.tree.isEmpty { capsule.zIndex(10) }
            if !title.isEmpty {
                Text(title).font(.postText(size: hSize == .compact ? 16 : 17, weight: .bold)).foregroundStyle(theme.ink)
            }
            if !data.words.isEmpty {
                ClampedText(text: data.words, lines: 2, size: hSize == .compact ? 15 : 17, lineSpacing: hSize == .compact ? 5 : 12, expanded: $expanded)
            } else if title.isEmpty && data.tree.isEmpty {
                Text(L("لا توجد معلومات بعد", "No information yet")).font(.postText(size: 14)).foregroundStyle(theme.inkSoft)
            }
        }
        .quickLookPreview($preview)
    }

    private var cap: (bg: Color, line: Color, open: Color, tx: Color, mut: Color) {
        theme.isDark
            ? (Color(hex: 0x142a2f), Color(red: 127/255, green: 179/255, blue: 187/255).opacity(0.2), Color(hex: 0x17313a).opacity(0.84), Color(hex: 0xe3ecee), Color(hex: 0x8ea2a6))
            : (.white, Color(red: 44/255, green: 94/255, blue: 101/255).opacity(0.22), .white, Color(hex: 0x14233f), Color(hex: 0x6b7a86))
    }

    /// الكبسولة بقدر محتواها، وتحجز قدَّها المطويّ وحده: النافذةُ فوق ما تحتها — فلا يتحرّك شيءٌ حولها
    private var capsule: some View {
        header(false).hidden()
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { chip = $0 }
            .frame(maxWidth: 340, alignment: .leading)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { column = $0 }
            .overlay(alignment: .topLeading) { panel }
    }

    /// سطرُ الكبسولة. هو نفسُه مطويّةً ومفتوحة (الخطّ والأيقونات بقدٍّ واحد): لا يتبدّل إلّا ارتفاعُه وحشوتُه ولونُه — فلا قفزة
    private func header(_ on: Bool) -> some View {
        let c = cap
        return HStack(spacing: 7) {
            HStack(spacing: -4) {
                ForEach(data.tree.prefix(4)) { n in SourceGlyph(node: n, size: 18) }
            }
            .opacity(on ? 1 : 0.88)
            Text(summary).font(.postText(size: 12.5, weight: .semibold))
                .foregroundStyle(on ? c.tx : c.mut).lineLimit(1).truncationMode(.middle)
            Image(systemName: "chevron.down").font(.system(size: 8.5, weight: .bold)).foregroundStyle(c.mut)
                .rotationEffect(.degrees(on ? 180 : 0))
        }
        .padding(.horizontal, on ? 15 : 11)
        .frame(height: on ? 44 : 30)
    }

    /// ارتفاع ما تحت السطر، محسوبًا (لا مقيسًا) ليتحرّك من أوّل إطار
    private var windowHeight: CGFloat {
        let inside: SourceNode? = folder.flatMap { SourceNode.find($0, in: data.tree) }
        let n = (inside?.children ?? data.tree).count
        let rows: CGFloat = n == 0 ? 42 : min(206, CGFloat(n) * 39 + 11)
        return rows + (inside == nil ? 0 : 34)
    }

    private func toggle() {
        if !open { folder = nil }
        withAnimation(Self.motion) { open.toggle() }
    }

    /// صندوقٌ واحدٌ يكبر من قدّ الكبسولة إلى قدّ النافذة: عرضُه وارتفاعُه وزاويتُه ولونُه معًا بنابضٍ واحد، وما فيه ثابتٌ ينكشف
    private var panel: some View {
        let c = cap
        let shape = RoundedRectangle(cornerRadius: open ? 24 : 15, style: .continuous)
        return VStack(alignment: .leading, spacing: 0) {
            Button(action: toggle) {
                header(open)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.black.opacity(open ? (theme.isDark ? 0.18 : 0.04) : 0))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L("المصادر: ", "Sources: ") + summary)
            if open {
                VStack(spacing: 0) { window(c.tx, c.mut) }
                    .frame(width: column, height: windowHeight, alignment: .top)
                    .transition(.opacity)
            }
        }
        .frame(width: open ? column : (chip > 0 ? chip : nil), height: open ? 44 + windowHeight : 30, alignment: .topLeading)
        .background {
            ZStack {
                if open && theme.isDark { shape.fill(.ultraThinMaterial).transition(.opacity) }
                shape.fill(open ? c.open : c.bg)
            }
        }
        .overlay { shape.strokeBorder(c.line, lineWidth: 1).allowsHitTesting(false) }
        .clipShape(shape)
        .shadow(color: .black.opacity(open ? 0.35 : 0), radius: 14, y: 8)
    }

    @ViewBuilder
    private func window(_ tx: Color, _ mut: Color) -> some View {
        let inside: SourceNode? = folder.flatMap { SourceNode.find($0, in: data.tree) }
        let list = inside?.children ?? data.tree
        if let inside, case .folder(_, let name, _, _, _) = inside {
            // المسار: اسم الدرج يرجع إلى أوّله
            HStack(spacing: 6) {
                Button { go(nil) } label: {
                    Text(title.isEmpty ? L("المصادر", "Sources") : title).foregroundStyle(mut).lineLimit(1)
                        .frame(height: 34).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                Image(systemName: "chevron.forward").font(.system(size: 9, weight: .bold)).foregroundStyle(mut)
                Text(name).foregroundStyle(tx).lineLimit(1).layoutPriority(1)
                Spacer(minLength: 0)
            }
            .font(.postText(size: 12, weight: .semibold))
            .padding(.horizontal, 16)
        }
        if list.isEmpty {
            Text(L("فارغ", "Empty")).font(.postText(size: 12)).foregroundStyle(mut)
                .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 16).frame(height: 42)
        } else {
            ScrollView {
                VStack(spacing: 1) { ForEach(list) { n in row(n, tx, mut) } }.padding(6)
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(height: min(206, CGFloat(list.count) * 39 + 11))      // حدُّ الموقع، وما زاد يُمرَّر
            .id(folder ?? "root")
            .transition(.opacity)
        }
    }

    private func row(_ n: SourceNode, _ tx: Color, _ mut: Color) -> some View {
        var name = "", side = ""
        switch n {
        case .folder(_, let t, _, _, _): name = t; side = n.fileCount == 0 ? L("فارغ", "Empty") : Self.files(n.fileCount)
        case .file(let f): name = f.name; side = f.isLink ? "" : f.sizeText
        }
        return Button { tap(n) } label: {
            HStack(spacing: 9) {
                SourceGlyph(node: n)
                Text(name).font(.postText(size: 13, weight: .bold)).foregroundStyle(tx).lineLimit(1).truncationMode(.middle)
                Spacer(minLength: 4)
                Text(side).font(.postText(size: 11.5, weight: .medium)).foregroundStyle(mut).fixedSize()
            }
            .padding(.horizontal, 10).frame(height: 38)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func go(_ id: String?) { withAnimation(Self.motion) { folder = id } }

    private func tap(_ n: SourceNode) {
        guard case .file(let f) = n else { go(n.id); return }
        guard let raw = f.url else { return }
        if raw.hasPrefix("data:") {
            // ملفٌّ محفوظٌ في المتن نفسه: يُكتب مؤقّتًا باسمه ويُعرض (ومن العرض يُحفظ أو يُشارك)
            let name = f.name
            Task {
                let u = await Task.detached(priority: .userInitiated) { Self.write(raw, name) }.value
                if let u { preview = u }
            }
        } else if let u = APIClient.assetURL(raw) {
            openURL(u)
        }
    }

    nonisolated private static func write(_ raw: String, _ name: String) -> URL? {
        guard let comma = raw.firstIndex(of: ","),
              let d = Data(base64Encoded: String(raw[raw.index(after: comma)...]), options: .ignoreUnknownCharacters) else { return nil }
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let u = dir.appendingPathComponent(name.replacingOccurrences(of: "/", with: "-"))
        do { try d.write(to: u); return u } catch { return nil }
    }

    // MARK: ما على الكبسولة

    /// الملفُّ الواحد باسمه، وإلّا «٣ مجلدات وملفين»
    private var summary: String {
        if data.tree.count == 1 {
            switch data.tree[0] {
            case .file(let f): return f.name
            case .folder(_, let name, _, _, _): return name
            }
        }
        let folders = data.tree.filter(\.isFolder).count, loose = data.tree.count - folders
        var parts: [String] = []
        if folders > 0 {
            let ar: String
            switch folders {
            case 1: ar = "مجلد"
            case 2: ar = "مجلدين"
            case 3...10: ar = "\(folders) مجلدات"
            default: ar = "\(folders) مجلد"
            }
            parts.append(L(ar, folders == 1 ? "1 folder" : "\(folders) folders"))
        }
        if loose > 0 { parts.append(Self.files(loose)) }
        return parts.joined(separator: L(" و", ", "))
    }

    private static func files(_ n: Int) -> String {
        let ar: String
        switch n {
        case 1: ar = "ملف"
        case 2: ar = "ملفين"
        case 3...10: ar = "\(n) ملفات"
        default: ar = "\(n) ملف"
        }
        return L(ar, n == 1 ? "1 file" : "\(n) files")
    }
}

/// أيقونة عقدة الدرج: المجلد بلونه أو إيموجيه، والملفّ بنوعه
struct SourceGlyph: View {
    let node: SourceNode
    var size: CGFloat = 21
    var body: some View { glyph.frame(width: size, height: size) }

    @ViewBuilder private var glyph: some View {
        switch node {
        case .folder(_, _, let color, let emoji, _):
            if let emoji {
                Text(verbatim: emoji).font(.system(size: size * 0.76)).fixedSize()
            } else {
                FolderShape(color: Color(hex: color))
            }
        case .file(let f):
            FileGlyph(name: f.name, link: f.isLink, youtube: f.isYouTube)
        }
    }
}

/// مجلد الموقع (‎PK_IC.folderFill‎): لسانٌ وظهرٌ بنصف اللون ووجهٌ أماميّ — واللسانُ جهة البداية
struct FolderShape: View {
    @Environment(\.layoutDirection) private var dir
    let color: Color
    var body: some View {
        Canvas { ctx, size in
            let s = min(size.width, size.height) / 24
            ctx.scaleBy(x: s, y: s)
            var back = Path()
            back.addRoundedRect(in: CGRect(x: 3, y: 6.4, width: 18, height: 13.4), cornerSize: CGSize(width: 2.2, height: 2.2))
            back.addRoundedRect(in: CGRect(x: 3, y: 4.5, width: 8.2, height: 8), cornerSize: CGSize(width: 2.2, height: 2.2))
            ctx.fill(back, with: .color(color.opacity(0.5)))
            var front = Path()
            front.addRoundedRect(in: CGRect(x: 3, y: 10.6, width: 18, height: 9.1), cornerSize: CGSize(width: 2.2, height: 2.2))
            front.addRect(CGRect(x: 3, y: 10.6, width: 18, height: 4))
            ctx.fill(front, with: .color(color))
        }
        .scaleEffect(x: dir == .rightToLeft ? -1 : 1, y: 1)
    }
}
