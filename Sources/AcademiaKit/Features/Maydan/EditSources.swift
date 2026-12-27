import SwiftUI
import PDFKit
import CryptoKit
import UniformTypeIdentifiers

/// ملفّاتُ المصادر إلى المستودع كما يرفعها الموقع: الاسمُ بصمةُ المحتوى فلا يُرفع الملفُّ مرّتين،
/// والكتابُ المحميُّ إلى مستودعٍ خاصٍّ يتحقّق الخادمُ من بصمته بنفسه
enum BookUpload {
    enum Failure: Error { case refused, broken }

    static func hash(_ d: Data) -> String { SHA256.hash(data: d).map { String(format: "%02x", $0) }.joined() }

    private struct Grant: Decodable { let exists: Bool?; let upload: String?; let tmp: String? }

    static func send(_ d: Data, type: String = "application/pdf", secret: Bool) async throws -> String {
        let h = hash(d)
        var o: [String: JSONValue] = ["h": .string(h), "size": .number(Double(d.count)), "type": .string(type)]
        if secret { o["priv"] = .number(1) }
        let g: Grant = try await APIClient.shared.json(.init(method: .post, path: "/books", body: APIClient.body(JSONValue.object(o))))
        if g.exists == true { return h }
        guard let u = g.upload.flatMap(URL.init(string:)) else { throw Failure.refused }
        var r = URLRequest(url: u)
        r.httpMethod = "PUT"
        r.setValue(type, forHTTPHeaderField: "Content-Type")
        let (_, resp) = try await URLSession.shared.upload(for: r, from: d)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(code) || (!secret && code == 409) else { throw Failure.broken }
        if secret {
            let v: [String: JSONValue] = ["h": .string(h), "verify": .number(1), "tmp": .string(g.tmp ?? "")]
            _ = try await APIClient.shared.data(.init(method: .post, path: "/books", body: APIClient.body(JSONValue.object(v))))
        }
        return h
    }

    /// يعود الملفُّ عامًّا بعد أن كان كتابًا محميًّا
    static func open(_ h: String) async throws {
        let v: [String: JSONValue] = ["h": .string(h), "unpriv": .number(1)]
        _ = try await APIClient.shared.data(.init(method: .post, path: "/books", body: APIClient.body(JSONValue.object(v))))
    }

    /// ما يصنعه الطلّاب (بنوكٌ واختباراتٌ وشرائحُ وملازم) متاح، وغيرُه كتابٌ محميّ حتّى يغيّره صاحبُه
    static func kind(of name: String) -> String {
        let p = "bank|بنك|question|اسئلة|أسئلة|final|midterm|exam|quiz|اختبار|نهائي|ميد|slide|lecture|ppt|شرائح|محاضرة|note|ملزم|مذكر|summary|ملخص"
        return name.lowercased().range(of: p, options: .regularExpression) == nil ? "book" : "pub"
    }
}

extension MaydanDraft {
    var files: [JSONValue] { cards["src"]?["files"]?.array ?? [] }

    private func setFiles(_ fs: [JSONValue], dropping gone: String? = nil) {
        var c = cards
        if fs.isEmpty { c["src"] = nil } else {
            var o = c["src"]?.object ?? [:]
            let names = fs.map { $0["n"] ?? .string("") }
            o["pdf"] = names[0]
            o["all"] = fs.count > 1 ? .array(names) : nil
            o["files"] = .array(fs)
            c["src"] = .object(o)
        }
        // تظليلاتُ المحذوف تذهب معه: موضعُه يأخذه غيرُه
        if let gone, var hl = c["hl"]?.object, let ms = hl["marks"]?.array {
            hl["marks"] = .array(ms.filter { ($0["s"]?.string ?? "") != gone })
            c["hl"] = .object(hl)
        }
        commit(c, films, key: "")
    }

    /// ‎`replace`‎: موضعُ المصدر الذي يحلّ الملفُّ محلَّه
    func addSource(_ data: Data, name: String, replace: Int? = nil) async {
        guard let doc = PDFDocument(data: data), doc.pageCount > 0 else { sourceError = L("الملف ليس PDF صالحًا", "This isn't a valid PDF"); return }
        let old = replace.flatMap { files.indices.contains($0) ? files[$0] : nil }
        let kind = old?["t"]?.string ?? BookUpload.kind(of: name)
        uploading = name
        sourceError = nil
        defer { uploading = nil }
        do {
            let h = try await BookUpload.send(data, secret: kind == "book")
            BookShelf.shared.adopt(h, data)
            var fs = files
            let taken = Set(fs.map { $0["s"]?.string ?? "" })
            var suffix = ""
            if let s = old?["s"]?.string { suffix = s } else { var k = 2; while taken.contains(suffix), k < 100 { suffix = "~\(k)"; k += 1 } }
            let o: [String: JSONValue] = ["s": .string(suffix), "n": .string(name), "z": .number(Double(data.count)), "t": .string(kind), "p": .number(Double(doc.pageCount)), "h": .string(h)]
            var at = fs.count
            if let i = replace, fs.indices.contains(i) { fs[i] = .object(o); at = i } else { fs.append(.object(o)) }
            withAnimation(Motion.pane) {
                setFiles(fs)
                state.source = at; state.page = 0; state.bookOpen = false
                state.focus = .references
            }
        } catch {
            sourceError = (error as? LocalizedError)?.errorDescription ?? L("تعذّر رفع الملف", "Couldn't upload the file")
        }
    }

    func removeSource(_ i: Int) {
        var fs = files
        guard fs.indices.contains(i) else { return }
        let gone = fs.remove(at: i)["s"]?.string ?? ""
        withAnimation(Motion.pane) {
            setFiles(fs, dropping: gone)
            state.source = max(0, min(state.source, fs.count - 1)); state.page = 0; state.bookOpen = false
        }
    }

    /// «كتاب» محميٌّ لا يراه إلّا صاحبُه، أو «متاح للجميع» — والملفُّ ينتقل بين المستودعين
    func setRights(_ i: Int, _ kind: String) async {
        guard files.indices.contains(i), state.entry.pack.references.indices.contains(i), var o = files[i].object, let h = o["h"]?.string else { return }
        let f = state.entry.pack.references[i]
        uploading = f.title
        sourceError = nil
        defer { uploading = nil }
        do {
            if kind == "book" {
                guard let d = await BookShelf.shared.bytes(f) else { throw BookUpload.Failure.broken }
                _ = try await BookUpload.send(d, secret: true)
            } else if f.isProtected { try await BookUpload.open(h) }
            o["t"] = .string(kind)
            var fs = files
            guard fs.indices.contains(i), fs[i]["h"]?.string == h else { return }
            fs[i] = .object(o)
            setFiles(fs)
        } catch { sourceError = L("تعذّر تغيير حقوق المصدر", "Couldn't change the source rights") }
    }
}

/// كبسولةُ المصدر في التذييل: اسمُه، وقائمتُه (المصادرُ كلُّها · مصدرٌ آخر · حقوقُه · استبدالُه · حذفُه)
struct SourceTools: View {
    @Environment(\.theme) private var theme
    let draft: MaydanDraft
    @State private var menu = false
    @State private var picking = false
    @State private var target: Int?
    @State private var sure: Int?

    private var state: MaydanState { draft.state }

    var body: some View {
        let files = state.entry.pack.references
        Group {
            if let n = draft.uploading {
                HStack(spacing: 9) {
                    ProgressView().controlSize(.small)
                    Text(L("يُرفع «\(n)»", "Uploading “\(n)”")).font(.postText(size: 13, weight: .bold)).lineLimit(1).truncationMode(.middle).hug(240)
                }
                .foregroundStyle(theme.pack.soft).padding(.horizontal, 16).frame(height: 40).toolCapsule()
            } else if files.isEmpty {
                FirstPill(title: L("إضافة أول مصدر", "Add the first source")) { target = nil; picking = true }
            } else if let f = state.file {
                Button { menu = true } label: {
                    HStack(spacing: 8) {
                        GlyphIcon(f.isProtected ? "lock" : "unlock", size: 16).foregroundStyle(PackArea.references.tone(theme.isDark))
                        Text(f.title).font(.postText(size: 13, weight: .bold)).foregroundStyle(theme.pack.name).lineLimit(1).truncationMode(.middle).hug(240)
                        Image(systemName: "chevron.up").font(.system(size: 9, weight: .bold)).foregroundStyle(theme.pack.soft)
                    }
                    .padding(.horizontal, 15).frame(height: 40).toolCapsule()
                }
                .buttonStyle(PressScale())
                .popover(isPresented: $menu) { list(files).presentationCompactAdaptation(.popover) }
            }
        }
        .overlay(alignment: .top) {
            if let e = draft.sourceError {
                Text(e).font(.postText(size: 12, weight: .semibold)).foregroundStyle(Theme.danger).fixedSize().offset(y: -20)
            }
        }
        .fileImporter(isPresented: $picking, allowedContentTypes: [.pdf]) { r in
            guard case .success(let u) = r else { return }
            let scoped = u.startAccessingSecurityScopedResource()
            let d = try? Data(contentsOf: u)
            if scoped { u.stopAccessingSecurityScopedResource() }
            guard let d else { draft.sourceError = L("تعذّرت قراءة الملف", "Couldn't read the file"); return }
            let i = target
            Task { await draft.addSource(d, name: u.lastPathComponent, replace: i) }
        }
    }

    private func pick(_ i: Int?) {
        menu = false
        target = i
        // بعد أن تنغلق القائمة: لا نافذتان معًا
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { picking = true }
    }

    private func list(_ files: [ReferenceFile]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(files.enumerated()), id: \.offset) { i, f in
                let on = i == state.source || (files.count == 1)
                Button { menu = false; withAnimation(Motion.morph) { state.source = i; state.page = 0; state.bookOpen = false } } label: {
                    line(f.isProtected ? "lock" : "unlock", f.title, on ? theme.pack.gold : theme.pack.name, tick: on)
                }
                .buttonStyle(.plain)
            }
            Button { pick(nil) } label: { line("plus", L("إضافة مصدر آخر", "Add another source"), theme.pack.name) }.buttonStyle(.plain)
            Rectangle().fill(theme.pack.line).frame(height: 1).padding(.vertical, 5).padding(.horizontal, 6)
            if let f = state.file, let i = files.firstIndex(of: f) {
                Text(L("حقوق المصدر", "Source rights")).font(.postText(size: 11.5, weight: .bold)).foregroundStyle(theme.pack.soft).padding(.horizontal, 12).padding(.top, 4)
                PopSegment(options: [("book", L("كتاب محمي", "Protected book")), ("pub", L("متاح للجميع", "Open to everyone"))], value: f.isProtected ? "book" : "pub") { k in
                    guard (k == "book") != f.isProtected else { return }
                    menu = false
                    Task { await draft.setRights(i, k) }
                }
                .padding(6)
                Button { pick(i) } label: { line("e-swapf", L("استبدال الملف", "Replace file"), theme.pack.name) }.buttonStyle(.plain)
                Button {
                    if sure == i { menu = false; sure = nil; draft.removeSource(i) } else { withAnimation(Motion.micro) { sure = i } }
                } label: {
                    line("trash", sure == i ? L("اضغط مرة ثانية للتأكيد", "Press again to confirm") : L("حذف المصدر", "Delete source"), Theme.danger)
                        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.danger.opacity(sure == i ? 0.14 : 0)))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(8)
        .frame(width: 286)
        .background(theme.surface)
        .onDisappear { sure = nil }
    }

    private func line(_ g: String, _ t: String, _ c: Color, tick: Bool = false) -> some View {
        HStack(spacing: 11) {
            GlyphIcon(g, size: 17).frame(width: 20)
            Text(t).font(.postText(size: 13.5, weight: .bold)).lineLimit(1).truncationMode(.middle)
            Spacer(minLength: 0)
            if tick { Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)) }
        }
        .foregroundStyle(c)
        .padding(.horizontal, 10).frame(height: 42).contentShape(Rectangle())
    }
}
