import SwiftUI
import QuickLook
import UniformTypeIdentifiers

/// ملفّاتُ مادّتك في ركنك: على هذا الجهاز وحدَه، كما هي في الموقع على متصفّحه (‎nk4ShOf · nk4ShPut‎) — فهرسٌ لكلّ مادّة، والملفّاتُ بأسمائها بجنبه
@MainActor @Observable
final class NookShelf {
    static let shared = NookShelf()

    struct Folder: Codable, Identifiable, Hashable, Sendable { var id: String; var n: String; var ts: Double }
    struct File: Codable, Identifiable, Hashable, Sendable { var id: String; var n: String; var sz: Int; var fo: String; var ts: Double }
    struct Box: Codable, Sendable { var f: [Folder] = []; var x: [File] = [] }

    private var all: [String: Box] = DiskCache.kept([String: Box].self, key: "nook.shelf") ?? [:]
    private(set) var busy = false

    /// لصاحبه وحدَه، ولكلّ مجتمعٍ موادُّه
    static func key(_ uid: String?, _ c: Community, _ code: String) -> String { "\(uid ?? "")|\(c.rawValue)|\(code)" }

    func box(_ key: String) -> Box { all[key] ?? Box() }
    private func put(_ key: String, _ b: Box) { all[key] = b; DiskCache.keep(all, key: "nook.shelf") }

    private static let home: URL = {
        let d = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("academia/nook", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }()
    func url(_ f: File) -> URL { Self.home.appendingPathComponent(f.id, isDirectory: true).appendingPathComponent(f.n) }
    private static func newID(_ p: String) -> String { p + String(UInt64.random(in: 1...UInt64.max), radix: 36) }

    func addFolder(_ name: String, _ key: String) {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !n.isEmpty else { return }
        var b = box(key)
        b.f.append(Folder(id: Self.newID("f"), n: String(n.prefix(40)), ts: Date.now.timeIntervalSince1970))
        put(key, b)
    }

    /// تُنسخ خارج خيط الواجهة: قد تكون كبيرة. وتردّ أسماءَ ما تعذّر
    func add(_ urls: [URL], to folder: String?, _ key: String) async -> [String] {
        busy = true; defer { busy = false }
        var failed: [String] = []
        for u in urls {
            let id = Self.newID("x"), name = u.lastPathComponent.replacingOccurrences(of: "/", with: "-")
            let to = Self.home.appendingPathComponent(id, isDirectory: true)
            let size: Int? = await Task.detached(priority: .userInitiated) { () -> Int? in
                let open = u.startAccessingSecurityScopedResource(); defer { if open { u.stopAccessingSecurityScopedResource() } }
                do {
                    try FileManager.default.createDirectory(at: to, withIntermediateDirectories: true)
                    let file = to.appendingPathComponent(name)
                    try FileManager.default.copyItem(at: u, to: file)
                    return (try? FileManager.default.attributesOfItem(atPath: file.path)[.size] as? Int) ?? 0
                } catch { try? FileManager.default.removeItem(at: to); return nil }
            }.value
            guard let size else { failed.append(name); continue }
            var b = box(key)
            b.x.append(File(id: id, n: name, sz: size, fo: folder ?? "", ts: Date.now.timeIntervalSince1970))
            put(key, b)
        }
        return failed
    }

    func remove(_ f: File, _ key: String) {
        var b = box(key)
        b.x.removeAll { $0.id == f.id }
        put(key, b)
        try? FileManager.default.removeItem(at: Self.home.appendingPathComponent(f.id, isDirectory: true))
    }
    /// المجلدُ وما فيه
    func remove(_ d: Folder, _ key: String) {
        for f in box(key).x where f.fo == d.id { remove(f, key) }
        var b = box(key)
        b.f.removeAll { $0.id == d.id }
        put(key, b)
    }
}

/// «لا مصادر بعد»، أو عددُ مجلداتها وملفّاتها
struct NookShelfSum: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    let code: String
    let community: Community
    var body: some View {
        let b = NookShelf.shared.box(NookShelf.key(model.session.uid, community, code))
        Text(say(b)).font(.postText(size: 13, weight: .semibold)).foregroundStyle(theme.inkSoft).lineLimit(1)
    }
    private func say(_ b: NookShelf.Box) -> String {
        if b.f.isEmpty && b.x.isEmpty { return L("لا مصادر بعد", "No sources yet") }
        var out: [String] = []
        if !b.f.isEmpty { out.append(L10n.current == .ar ? ArabicPlural.count(b.f.count, one: "مجلد", two: "مجلدان", few: "مجلدات", many: "مجلدًا") : "\(b.f.count) folder\(b.f.count == 1 ? "" : "s")") }
        if !b.x.isEmpty { out.append(NookShelfSum.files(b.x.count)) }
        return out.joined(separator: " · ")
    }
    static func files(_ n: Int) -> String {
        if n == 0 { return L("فارغ", "Empty") }
        return L10n.current == .ar ? ArabicPlural.count(n, one: "ملف واحد", two: "ملفان", few: "ملفات", many: "ملفًا") : "\(n) file\(n == 1 ? "" : "s")"
    }
}

/// «+» المصادر: مجلدٌ جديد أو رفعُ ملفّات — في المجلد المفتوح إن كان
struct NookShelfAdd: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    let code: String
    let community: Community
    let folder: String?
    /// يُنشر المربّعُ ليُرى ما أُضيف
    let show: () -> Void
    @State private var picking = false
    @State private var naming = false
    @State private var name = ""
    @State private var failed: [String] = []

    private var key: String { NookShelf.key(model.session.uid, community, code) }

    var body: some View {
        Menu {
            Button { name = ""; naming = true } label: { Label(L("مجلد جديد", "New folder"), systemImage: "folder.badge.plus") }
            Button { picking = true } label: { Label(L("رفع ملفات", "Upload files"), systemImage: "arrow.up.doc") }
        } label: {
            Group { if NookShelf.shared.busy { ProgressView().controlSize(.mini) } else { Image(systemName: "plus").font(.system(size: 12, weight: .bold)).foregroundStyle(theme.inkSoft) } }
                .frame(width: 28, height: 28)
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(theme.inkSoft.opacity(0.15)))
                .frame(width: 36, height: 44).contentShape(Rectangle())
        }
        .menuStyle(.button).buttonStyle(.plain)
        .accessibilityLabel(L("إضافة مصدر", "Add a source"))
        .fileImporter(isPresented: $picking, allowedContentTypes: [.item], allowsMultipleSelection: true) { r in
            guard case .success(let urls) = r, !urls.isEmpty else { return }
            show()
            Task { failed = await NookShelf.shared.add(urls, to: folder, key) }
        }
        .alert(L("مجلد جديد", "New folder"), isPresented: $naming) {
            TextField(L("اسم المجلد", "Folder name"), text: $name).fieldAlignment()
            Button(L("أضف", "Add")) { NookShelf.shared.addFolder(name, key); show() }
            Button(L("إلغاء", "Cancel"), role: .cancel) {}
        }
        .alert(L("تعذّر حفظ بعض الملفات", "Some files could not be saved"), isPresented: Binding(get: { !failed.isEmpty }, set: { if !$0 { failed = [] } })) {
            Button(L("تمام", "OK"), role: .cancel) {}
        } message: { Text(verbatim: failed.joined(separator: "\n")) }
    }
}

/// جدولُها: الاسمُ وآخرُ تعديلٍ والحجم — المجلداتُ أوّلًا ثمّ الملفّات. اللمسةُ تفتح، والمطوّلةُ تحذف
struct NookShelfTable: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    @Environment(\.horizontalSizeClass) private var hSize
    let code: String
    let community: Community
    @Binding var folder: String?
    @AppStorage("nook.shelf.desc") private var desc = false
    @State private var preview: URL?
    @State private var dropping: NookShelf.Folder?
    @State private var dropFile: NookShelf.File?

    private var key: String { NookShelf.key(model.session.uid, community, code) }

    var body: some View {
        let b = NookShelf.shared.box(key)
        let into = b.f.first { $0.id == folder }
        let folders = into == nil ? sorted(b.f) { $0.n } : []
        let files = sorted(b.x.filter { f in into.map { $0.id == f.fo } ?? !b.f.contains { $0.id == f.fo } }) { $0.n }
        VStack(alignment: .leading, spacing: 0) {
            if let into {
                HStack(spacing: 5) {
                    Button { withAnimation(Motion.micro) { folder = nil } } label: { Text(L("المصادر", "Sources")).foregroundStyle(theme.tintText).contentShape(Rectangle()) }.buttonStyle(.plain)
                    Image(systemName: "chevron.forward").font(.system(size: 9, weight: .bold)).foregroundStyle(theme.inkSoft)
                    Text(into.n).foregroundStyle(theme.ink).lineLimit(1)
                }
                .font(.postText(size: 13, weight: .bold)).padding(.bottom, 8)
            }
            head
            ForEach(folders) { d in
                row(icon: FolderShape(color: Color(hex: 0xe1c172)), name: d.n, date: d.ts, size: NookShelfSum.files(b.x.filter { $0.fo == d.id }.count)) { withAnimation(Motion.micro) { folder = d.id } } remove: { dropping = d }
            }
            ForEach(files) { f in
                row(icon: FileGlyph(name: f.n, link: false), name: f.n, date: f.ts, size: SourceFile(id: f.id, name: f.n, url: nil, isLink: false, size: f.sz).sizeText) { preview = NookShelf.shared.url(f) } remove: { dropFile = f }
            }
            if folders.isEmpty && files.isEmpty {
                Text(into == nil ? L("لا مصادر بعد. اضغط + لإضافة مصدر", "No sources yet. Press + to add one") : L("المجلد فارغ. اضغط + لرفع ملفات فيه", "This folder is empty. Press + to upload files"))
                    .font(.postText(size: 12.5, weight: .medium)).foregroundStyle(theme.inkSoft).multilineTextAlignment(.center).lineSpacing(3)
                    .frame(maxWidth: .infinity).padding(.vertical, 22).padding(.horizontal, 8)
            }
        }
        .quickLookPreview($preview)
        .confirmationDialog(dropTitle(b), isPresented: Binding(get: { dropping != nil }, set: { if !$0 { dropping = nil } }), titleVisibility: .visible) {
            Button(L("حذف", "Delete"), role: .destructive) { if let d = dropping { withAnimation(Motion.morph) { NookShelf.shared.remove(d, key) } } }
        }
        .confirmationDialog(L("حذف «\(dropFile?.n ?? "")»؟", "Delete “\(dropFile?.n ?? "")”?"), isPresented: Binding(get: { dropFile != nil }, set: { if !$0 { dropFile = nil } }), titleVisibility: .visible) {
            Button(L("حذف", "Delete"), role: .destructive) { if let f = dropFile { withAnimation(Motion.morph) { NookShelf.shared.remove(f, key) } } }
        }
    }

    private func dropTitle(_ b: NookShelf.Box) -> String {
        guard let d = dropping else { return "" }
        let n = b.x.filter { $0.fo == d.id }.count
        return n > 0 ? L("حذف المجلد «\(d.n)» وما فيه؟", "Delete the folder “\(d.n)” and what's in it?") : L("حذف المجلد «\(d.n)»؟", "Delete the folder “\(d.n)”?")
    }

    private func sorted<T>(_ xs: [T], _ name: (T) -> String) -> [T] {
        xs.sorted { let r = name($0).localizedStandardCompare(name($1)); return desc ? r == .orderedDescending : r == .orderedAscending }
    }

    private var head: some View {
        HStack(spacing: 8) {
            Button { withAnimation(Motion.micro) { desc.toggle() } } label: {
                HStack(spacing: 5) {
                    Text(L("الاسم", "Name"))
                    Image(systemName: desc ? "arrow.down" : "arrow.up").font(.system(size: 9, weight: .bold))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Spacer(minLength: 0)
            Text(L("الحجم", "Size"))
        }
        .font(.postText(size: 11.5, weight: .semibold)).foregroundStyle(theme.inkSoft)
        .padding(.bottom, 7)
        .overlay(alignment: .bottom) { Rectangle().fill(theme.ink.opacity(0.12)).frame(height: 1) }
    }

    private func row<I: View>(icon: I, name: String, date: Double, size: String, open: @escaping () -> Void, remove: @escaping () -> Void) -> some View {
        Button(action: open) {
            HStack(spacing: 9) {
                icon.frame(width: 24, height: 24)
                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: name).font(.postText(size: 13, weight: .semibold)).foregroundStyle(theme.ink).lineLimit(1).truncationMode(.middle)
                    Text(Date(timeIntervalSince1970: date).formatted(.dateTime.day().month(.defaultDigits).year().locale(Locale(identifier: "en_GB")))).font(.postText(size: 10.5, weight: .medium)).foregroundStyle(theme.inkSoft)
                }
                Spacer(minLength: 4)
                Text(size).font(.postText(size: 11, weight: .medium)).foregroundStyle(theme.inkSoft).lineLimit(1).fixedSize()
            }
            .padding(.vertical, 7).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .overlay(alignment: .bottom) { Rectangle().fill(theme.ink.opacity(0.07)).frame(height: 1) }
        .contextMenu { Button(role: .destructive, action: remove) { Label(L("حذف", "Delete"), systemImage: "trash") } }
        .accessibilityAction(named: L("حذف", "Delete"), remove)
    }
}
