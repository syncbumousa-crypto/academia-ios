import SwiftUI
import PhotosUI

/// المرحلة ٧ · محرّر «الميدان»: الطالب يبني ملخّصه وبنكه من جواله.
/// يعمل على المستند الخام لمساهمته (`sec: cards`) فلا تضيع حقولٌ لا يعرفها التطبيق
/// (المراجع، البيع، الرحلة، الروابط…)، ويكتب الشجرة بصيغة الموقع نفسها:
/// مجلد `{t:'f', name, ci, ch}` · بطاقة `{t:'c', f, b, ctype}` · سؤال `{t:'q', ctype:'basic', f, b:<ul><li>…, ok}`.
@MainActor
@Observable
final class PackDraft {
    var raw: [String: JSONValue]
    var title: String

    init(post: Post?) {
        // محلّيٌّ أولًا: لا يُقرأ `self.raw` قبل تهيئة كل الخصائص (المراقَبة)
        let r = post?.data?.object ?? [:]
        raw = r
        title = r["title"]?.string ?? ""
    }

    func tree(_ area: PackArea) -> [JSONValue] { raw[key(area)]?.array ?? [] }
    func setTree(_ area: PackArea, _ t: [JSONValue]) { raw[key(area)] = .array(t) }
    private func key(_ a: PackArea) -> String { a == .bank ? "qb" : "deck" }

    static func newID() -> String { "i" + String(UInt64.random(in: 1...UInt64.max), radix: 36) }

    // MARK: عمليات الشجرة (بالمعرّف، في أي عمق)

    func children(of folderID: String?, in area: PackArea) -> [JSONValue] {
        guard let folderID else { return tree(area) }
        return Self.find(folderID, in: tree(area))?["ch"]?.array ?? []
    }

    func insert(_ node: JSONValue, into folderID: String?, area: PackArea) {
        var t = tree(area)
        if let folderID { _ = Self.mutate(folderID, in: &t) { f in
            var ch = f["ch"]?.array ?? []; ch.append(node); f["ch"] = .array(ch)
        } } else { t.append(node) }
        setTree(area, t)
    }

    func replace(_ id: String, with node: JSONValue, area: PackArea) {
        var t = tree(area)
        Self.replaceNode(id, node, in: &t)
        setTree(area, t)
    }

    func remove(_ id: String, area: PackArea) {
        var t = tree(area)
        Self.removeNode(id, in: &t)
        setTree(area, t)
    }

    static func find(_ id: String, in nodes: [JSONValue]) -> JSONValue? {
        for n in nodes {
            if n["id"]?.string == id { return n }
            if let f = find(id, in: n["ch"]?.array ?? []) { return f }
        }
        return nil
    }

    @discardableResult
    static func mutate(_ id: String, in nodes: inout [JSONValue], _ f: (inout [String: JSONValue]) -> Void) -> Bool {
        for i in nodes.indices {
            guard var o = nodes[i].object else { continue }
            if o["id"]?.string == id { f(&o); nodes[i] = .object(o); return true }
            if var ch = o["ch"]?.array, mutate(id, in: &ch, f) { o["ch"] = .array(ch); nodes[i] = .object(o); return true }
        }
        return false
    }

    static func replaceNode(_ id: String, _ new: JSONValue, in nodes: inout [JSONValue]) {
        for i in nodes.indices {
            if nodes[i]["id"]?.string == id { nodes[i] = new; return }
            if var o = nodes[i].object, var ch = o["ch"]?.array {
                replaceNode(id, new, in: &ch); o["ch"] = .array(ch); nodes[i] = .object(o)
            }
        }
    }

    static func removeNode(_ id: String, in nodes: inout [JSONValue]) {
        nodes.removeAll { $0["id"]?.string == id }
        for i in nodes.indices {
            if var o = nodes[i].object, var ch = o["ch"]?.array {
                removeNode(id, in: &ch); o["ch"] = .array(ch); nodes[i] = .object(o)
            }
        }
    }

    var payload: JSONValue {
        var o = raw
        o["title"] = .string(title)
        return .object(o)
    }

    /// حجم المساهمة — الخادم يرفض ما فوق ٤٠٠ ك.ب
    var byteSize: Int { (try? JSONEncoder().encode(payload).count) ?? 0 }
}

struct PackEditorView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    let community: Community
    let course: Course
    let store: CourseStore

    @State private var draft: PackDraft
    @State private var area: PackArea = .summary
    @State private var path: [(id: String, name: String)] = []
    @State private var editing: EditTarget? = nil
    @State private var newFolder = false
    @State private var folderName = ""
    @State private var askVisibility = false
    @State private var sending = false
    @State private var error: String? = nil

    struct EditTarget: Identifiable { let id: String; let node: JSONValue?; let kind: CardKind }

    init(community: Community, course: Course, store: CourseStore, me: String?) {
        self.community = community
        self.course = course
        self.store = store
        _draft = State(initialValue: PackDraft(post: store.mine(.cards, me: me)))
    }

    private var here: String? { path.last?.id }

    var body: some View {
        NavigationStack {
            List {
                SwiftUI.Section {
                    TextField(L("عنوان المساهمة", "Contribution title"), text: $draft.title).fieldAlignment()
                        .font(.plex(.headline))
                    Picker("", selection: $area) {
                        Text(PackArea.summary.title.now).tag(PackArea.summary)
                        Text(PackArea.bank.title.now).tag(PackArea.bank)
                    }
                    .pickerStyle(.segmented)
                    .onChange(of: area) { _, _ in path = [] }
                }

                if !path.isEmpty {
                    SwiftUI.Section {
                        Button { path.removeLast() } label: {
                            Label(path.count > 1 ? path[path.count - 2].name : L("الجذر", "Root"), systemImage: "chevron.backward")
                        }
                    } header: { Text(path.map { $0.name }.joined(separator: " › ")) }
                }

                SwiftUI.Section {
                    let items = draft.children(of: here, in: area)
                    if items.isEmpty {
                        Text(area == .bank ? L("بنك الأسئلة فارغ", "The bank is empty") : L("هنا يظهر الملخص", "The summary appears here"))
                            .font(.plex(.subheadline)).foregroundStyle(theme.inkSoft)
                    }
                    ForEach(Array(items.enumerated()), id: \.offset) { _, n in row(n) }
                } footer: {
                    Text(L("الحجم \(draft.byteSize / 1024) ك.ب من ٤٠٠", "Size \(draft.byteSize / 1024) KB of 400"))
                        .foregroundStyle(draft.byteSize > 400_000 ? Theme.danger : theme.inkSoft)
                }

                SwiftUI.Section {
                    Button { newFolder = true } label: { Label(L("مجلد جديد", "New folder"), systemImage: "folder.badge.plus") }
                    if area == .summary {
                        Button { editing = .init(id: PackDraft.newID(), node: nil, kind: .basic) } label: { Label(L("بطاقة الوجهين", "Two-sided card"), systemImage: "rectangle.on.rectangle") }
                        Button { editing = .init(id: PackDraft.newID(), node: nil, kind: .cloze) } label: { Label(L("بطاقة الفراغ", "Cloze card"), systemImage: "text.badge.minus") }
                    }
                    Button { editing = .init(id: PackDraft.newID(), node: nil, kind: .choice) } label: { Label(L("سؤال متعدّد", "Multiple choice"), systemImage: "list.bullet.circle") }
                    if area == .bank {
                        Button { editing = .init(id: PackDraft.newID(), node: nil, kind: .basic) } label: { Label(L("سؤال بوجهين", "Two-sided question"), systemImage: "rectangle.on.rectangle") }
                    }
                }

                if let error { SwiftUI.Section { Text(error).foregroundStyle(Theme.danger).font(.plex(.footnote)) } }
            }
            .scrollContentBackground(.hidden)
            .background(theme.bg)
            .navigationTitle(L("مساهمتي في الميدان", "My Field contribution"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(L("إلغاء", "Cancel")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(L("نشر", "Publish")) { askVisibility = true }
                        .bold().disabled(sending || draft.byteSize > 400_000)
                }
            }
            .alert(L("مجلد جديد", "New folder"), isPresented: $newFolder) {
                TextField(L("اسم المجلد", "Folder name"), text: $folderName).fieldAlignment()
                Button(L("أضف", "Add")) { addFolder() }
                Button(L("إلغاء", "Cancel"), role: .cancel) {}
            }
            .sheet(item: $editing) { t in
                CardEditorSheet(target: t, community: community) { node in
                    if t.node == nil { draft.insert(node, into: here, area: area) } else { draft.replace(t.id, with: node, area: area) }
                }
                .themed(.community(community))
            }
            .confirmationDialog(L("من يرى مساهمتك؟", "Who sees your contribution?"), isPresented: $askVisibility, titleVisibility: .visible) {
                ForEach(Visibility.allCases) { v in
                    Button(v.title.now + " — " + v.detail.now) { Task { await publish(v) } }
                }
            }
        }
    }

    /// خارج بانيّ الواجهة: قاموسٌ بأنواعٍ صريحة لا يُثقل المدقّق
    private func addFolder() {
        let n = folderName.trimmingCharacters(in: .whitespaces)
        folderName = ""
        let ci: Double = Double(Int.random(in: 0..<8))
        let o: [String: JSONValue] = [
            "id": .string(PackDraft.newID()), "t": .string("f"), "name": .string(n.isEmpty ? L("مجلد", "Folder") : n),
            "ci": .number(ci), "open": .bool(true), "ch": .array([])
        ]
        draft.insert(.object(o), into: here, area: area)
    }

    @ViewBuilder private func row(_ n: JSONValue) -> some View {
        let id = n["id"]?.string ?? ""
        let t = n["t"]?.string ?? "c"
        if t == "f" {
            Button { path.append((id: id, name: n["name"]?.string ?? "")) } label: {
                HStack {
                    Image(systemName: "folder.fill").foregroundStyle(Theme.folderColors[((n["ci"]?.int ?? 0) % 8 + 8) % 8])
                    Text(n["name"]?.string ?? "").font(.plex(.subheadline, weight: .bold)).foregroundStyle(theme.ink)
                    Spacer()
                    Text("\(n["ch"]?.array?.count ?? 0)").font(.digits(size: 15)).foregroundStyle(theme.inkSoft)
                    Image(systemName: "chevron.forward").foregroundStyle(theme.inkSoft)
                }
            }
            .swipeActions { Button(L("حذف", "Delete"), role: .destructive) { draft.remove(id, area: area) } }
        } else {
            Button {
                let kind: CardKind = t == "q" ? (HTMLText.listItems(n["b"]?.string).count > 1 ? .choice : .basic) : (n["ctype"]?.string == "cloze" ? .cloze : .basic)
                editing = .init(id: id, node: n, kind: kind)
            } label: {
                VStack(alignment: .leading, spacing: 3) {
                    Text(HTMLText.plain(n["f"]?.string) ?? L("(صورة)", "(image)")).font(.plex(.subheadline, weight: .semibold)).foregroundStyle(theme.ink).lineLimit(2)
                    Text(t == "q" ? L("سؤال", "Question") : (n["ctype"]?.string == "cloze" ? L("فراغ", "Cloze") : L("وجهين", "Two-sided")))
                        .font(.plex(.caption2, weight: .bold)).foregroundStyle(theme.inkSoft)
                }
            }
            .swipeActions { Button(L("حذف", "Delete"), role: .destructive) { draft.remove(id, area: area) } }
        }
    }

    private func publish(_ v: Visibility) async {
        guard let uid = model.session.uid else { return }
        sending = true; defer { sending = false }
        do {
            try await store.publish(sec: .cards, data: draft.payload, visibility: v, me: uid)
            dismiss()
        } catch {
            self.error = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
    }
}

enum CardKind: String { case basic, cloze, choice }

/// محرّر البطاقة/السؤال: الوجه والظهر نصًّا، وصورة تُرفع إلى `/api/media` قبل الحفظ
/// («لا نصّ بلا صوره»)، والفراغ بـ`{{c1::…}}`، والمتعدّد بخياراتٍ تُضاف ويُعلَّم صحيحها.
struct CardEditorSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    let target: PackEditorView.EditTarget
    let community: Community
    var save: (JSONValue) -> Void

    @State private var front = ""
    @State private var back = ""
    @State private var options: [String] = ["", "", "", ""]
    @State private var correct = 0
    @State private var explanation = ""
    @State private var lang = "ar"
    @State private var image: PhotosPickerItem? = nil
    @State private var imageURL: String? = nil
    @State private var uploading = false
    @State private var error: String? = nil

    var body: some View {
        NavigationStack {
            Form {
                SwiftUI.Section(target.kind == .choice ? L("السؤال", "Question") : L("الوجه", "Front")) {
                    TextField(target.kind == .cloze ? L("اكتب النص وضع الفراغ هكذا {{c1::الجواب}}", "Write the text with blanks like {{c1::answer}}") : L("الوجه", "Front"),
                              text: $front, axis: .vertical).fieldAlignment().lineLimit(3...10)
                    if target.kind == .cloze {
                        Button { front += front.isEmpty ? "{{c1::}}" : " {{c\(nextCloze)::}}" } label: { Label(L("أضف فراغًا", "Add a blank"), systemImage: "plus.square.dashed") }
                    }
                    Picker(L("لغة البطاقة", "Card language"), selection: $lang) { Text(L("عربي", "Arabic")).tag("ar"); Text(L("إنجليزي", "English")).tag("en") }
                        .pickerStyle(.segmented)
                }
                switch target.kind {
                case .choice:
                    SwiftUI.Section(L("الخيارات — المس الصحيح", "Options — tap the right one")) {
                        ForEach(options.indices, id: \.self) { i in
                            HStack {
                                Button { correct = i } label: {
                                    Image(systemName: correct == i ? "checkmark.circle.fill" : "circle").foregroundStyle(correct == i ? Theme.ok : theme.inkSoft)
                                }
                                .buttonStyle(.plain)
                                TextField(L("خيار \(i + 1)", "Option \(i + 1)"), text: optionBinding(i)).fieldAlignment()
                            }
                        }
                        .onDelete { idx in
                            // الصحيح يتبع خياره: يُزاح بعدد المحذوف قبله، ويرجع للأول إن حُذف هو
                            let removedBefore = idx.filter { $0 < correct }.count
                            let removedCorrect = idx.contains(correct)
                            options.remove(atOffsets: idx)
                            correct = removedCorrect ? 0 : correct - removedBefore
                            correct = min(max(0, correct), max(0, options.count - 1))
                        }
                        if options.count < 6 { Button { options.append("") } label: { Label(L("خيار آخر", "Another option"), systemImage: "plus") } }
                    }
                    SwiftUI.Section(L("الشرح (اختياري)", "Explanation (optional)")) {
                        TextField(L("لماذا هذا هو الصحيح؟", "Why is this right?"), text: $explanation, axis: .vertical).fieldAlignment()
                    }
                default:
                    SwiftUI.Section(L("الظهر", "Back")) {
                        TextField(target.kind == .cloze ? L("إضافة تظهر مع الجواب (اختياري)", "Extra shown with the answer (optional)") : L("الظهر", "Back"),
                                  text: $back, axis: .vertical).fieldAlignment().lineLimit(3...10)
                    }
                }
                SwiftUI.Section(L("صورة", "Image")) {
                    PhotosPicker(selection: $image, matching: .images) {
                        Label(imageURL == nil ? L("أرفق صورة", "Attach an image") : L("بدّل الصورة", "Replace image"), systemImage: "photo")
                    }
                    if uploading { ProgressView() }
                    if let u = imageURL, let url = APIClient.assetURL(u) {
                        RemoteImage(url: url, contentMode: .fit) { Color.gray.opacity(0.2) }.frame(maxHeight: 160)
                        Button(L("أزل الصورة", "Remove image"), role: .destructive) { imageURL = nil }
                    }
                }
                if let error { SwiftUI.Section { Text(error).foregroundStyle(Theme.danger) } }
            }
            .navigationTitle(target.node == nil ? L("جديدة", "New") : L("تعديل", "Edit"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(L("إلغاء", "Cancel")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button(L("تم", "Done")) { done() }.bold().disabled(!valid || uploading) }
            }
            .onAppear { prefill() }
            .onChange(of: image) { _, item in
                guard let item else { return }
                Task { await upload(item) }
            }
        }
    }

    /// ربطٌ آمن: `$options[i]` ينهار إن حُذف الخيار والصفّ ما زال يُرسم
    private func optionBinding(_ i: Int) -> Binding<String> {
        Binding(get: { options.indices.contains(i) ? options[i] : "" },
                set: { if options.indices.contains(i) { options[i] = $0 } })
    }

    private var nextCloze: Int {
        let nums = front.matches(of: #/\{\{c(\d+)::/#).compactMap { Int($0.1) }
        return (nums.max() ?? 0) + 1
    }

    private var valid: Bool {
        switch target.kind {
        case .choice: return !front.isEmpty && options.filter { !$0.isEmpty }.count >= 2 && !options[safe: correct].isEmptyOrNil
        case .cloze: return front.contains("{{c")
        case .basic: return (!front.isEmpty || imageURL != nil) && !back.isEmpty
        }
    }

    private func html(_ text: String, withImage: Bool) -> String {
        let esc = text.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\n", with: "<br>")
        guard withImage, let u = imageURL else { return esc }
        return esc + "<img src=\"\(u)\">"
    }

    private func done() {
        var o = target.node?.object ?? [:]
        o["id"] = .string(target.id)
        o["lang"] = .string(lang)
        switch target.kind {
        case .choice:
            let opts = options.filter { !$0.isEmpty }
            let right = options[safe: correct] ?? ""
            o["t"] = .string("q"); o["ctype"] = .string("basic")
            o["f"] = .string(html(front, withImage: true))
            o["b"] = .string("<ul>" + opts.map { "<li>\(html($0, withImage: false))</li>" }.joined() + "</ul>")
            o["ok"] = .number(Double(opts.firstIndex(of: right) ?? 0))
            o["ex"] = explanation.isEmpty ? nil : .string(explanation)
        case .cloze:
            o["t"] = .string("c"); o["ctype"] = .string("cloze")
            o["f"] = .string(html(front, withImage: true)); o["b"] = .string(html(back, withImage: false))
        case .basic:
            o["t"] = .string(target.node?["t"]?.string == "q" ? "q" : "c"); o["ctype"] = .string("basic")
            o["f"] = .string(html(front, withImage: true)); o["b"] = .string(html(back, withImage: false))
        }
        save(.object(o))
        dismiss()
    }

    private func prefill() {
        guard let n = target.node else { return }
        let f = n["f"]?.string ?? ""
        front = HTMLText.plain(f.replacingOccurrences(of: "<img[^>]*>", with: "", options: .regularExpression)) ?? ""
        if let r = f.range(of: #"<img[^>]*src="([^"]+)""#, options: .regularExpression) {
            imageURL = String(f[r]).components(separatedBy: "src=\"").last?.dropLast().description
        }
        lang = n["lang"]?.string ?? "ar"
        if target.kind == .choice {
            options = HTMLText.listItems(n["b"]?.string).map { HTMLText.plain($0) ?? $0 }
            if options.count < 2 { options += Array(repeating: "", count: 2 - options.count) }
            correct = n["ok"]?.int ?? 0
            explanation = n["ex"]?.string ?? ""
        } else {
            back = HTMLText.plain(n["b"]?.string) ?? ""
        }
    }

    private func upload(_ item: PhotosPickerItem) async {
        uploading = true; defer { uploading = false }
        do {
            guard let data = try await item.loadTransferable(type: Data.self), let img = UIImage(data: data) else { return }
            var q: CGFloat = 0.85
            var jpeg = SettingsView.shrink(img, side: 1400, quality: q)
            while let j = jpeg, j.count > 1_000_000, q > 0.3 { q -= 0.15; jpeg = SettingsView.shrink(img, side: 1400, quality: q) }
            guard let bytes = jpeg else { return }
            imageURL = try await model.session.uploadImage(bytes)
            error = nil
        } catch {
            self.error = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
    }
}

extension Array {
    subscript(safe i: Int) -> Element? { indices.contains(i) ? self[i] : nil }
}

extension Optional where Wrapped == String {
    var isEmptyOrNil: Bool { self?.isEmpty ?? true }
}
