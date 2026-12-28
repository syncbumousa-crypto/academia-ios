import SwiftUI
import PDFKit

/// ملفّاتُ المراجع: تُجلب مرّةً وتُحفظ على الجهاز بمفتاحها، ونسخةُ القارئ من المصدر المحميّ تُحفظ له وحدَه
@MainActor
@Observable
final class BookShelf {
    static let shared = BookShelf()

    enum Phase { case waiting, loading, ready(PDFDocument), failed }
    private(set) var phases: [String: Phase] = [:]

    private static let dir: URL = {
        let d = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("books", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }()
    /// نسخُ القارئ: لا يمحوها النظام
    private static let own: URL = {
        let d = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("sources", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }()

    func phase(_ f: ReferenceFile) -> Phase { phases[f.id] ?? .waiting }

    func document(_ f: ReferenceFile) -> PDFDocument? { if case .ready(let d) = phase(f) { return d }; return nil }

    /// محميٌّ ولم يرفع القارئُ نسختَه
    func isHidden(_ f: ReferenceFile) -> Bool {
        guard f.isProtected else { return false }
        if case .ready = phase(f) { return false }
        return !FileManager.default.fileExists(atPath: Self.own.appendingPathComponent(f.id + ".pdf").path)
    }

    func load(_ f: ReferenceFile) async {
        switch phase(f) { case .loading, .ready: return; default: break }
        let mine = Self.own.appendingPathComponent(f.id + ".pdf")
        if let d = PDFDocument(url: mine) { phases[f.id] = .ready(d); return }
        if f.isProtected { await unlock(f, into: mine); return }
        guard let url = f.url else { return }
        let local = Self.dir.appendingPathComponent(f.id + ".pdf")
        if let d = PDFDocument(url: local) { phases[f.id] = .ready(d); return }
        phases[f.id] = .loading
        do {
            let (data, resp) = try await URLSession.shared.data(from: url)
            if (resp as? HTTPURLResponse)?.statusCode == 200, let d = PDFDocument(data: data) {
                try? data.write(to: local, options: .atomic)
                phases[f.id] = .ready(d)
            } else { phases[f.id] = .failed }
        } catch { phases[f.id] = .failed }
    }

    /// كتابٌ محميٌّ لمن له حقٌّ فيه (صاحبُه، أو من رفع نسختَه من قبل): الخادمُ يعطيه رابطًا يعيش دقيقة
    private func unlock(_ f: ReferenceFile, into mine: URL) async {
        struct R: Decodable { let url: String }
        guard let h = f.hash, TokenStore.shared.token != nil else { return }
        guard let r: R = try? await APIClient.shared.json(.init(path: "/books", query: [.init(name: "h", value: h)])), let u = URL(string: r.url) else { return }
        phases[f.id] = .loading
        guard let (data, _) = try? await URLSession.shared.data(from: u), let d = PDFDocument(data: data) else { phases[f.id] = .waiting; return }
        try? data.write(to: mine, options: .atomic)
        phases[f.id] = .ready(d)
    }

    /// ملفٌّ أضافه صاحبُ المساهمة للتوّ: يُفتح من جهازه بلا انتظار
    func adopt(_ id: String, _ data: Data) {
        guard let d = PDFDocument(data: data) else { return }
        try? data.write(to: Self.own.appendingPathComponent(id + ".pdf"), options: .atomic)
        phases[id] = .ready(d)
    }

    func bytes(_ f: ReferenceFile) async -> Data? {
        await load(f)
        for u in [Self.own.appendingPathComponent(f.id + ".pdf"), Self.dir.appendingPathComponent(f.id + ".pdf")] { if let d = try? Data(contentsOf: u) { return d } }
        return document(f)?.dataRepresentation()
    }

    /// يحفظ نسخةَ القارئ — ‎false‎: ليس ‎PDF‎
    func keep(_ f: ReferenceFile, from url: URL) -> Bool {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url), let d = PDFDocument(data: data) else { return false }
        try? data.write(to: Self.own.appendingPathComponent(f.id + ".pdf"), options: .atomic)
        phases[f.id] = .ready(d)
        return true
    }
}
