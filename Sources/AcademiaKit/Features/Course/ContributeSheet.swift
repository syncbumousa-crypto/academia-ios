import SwiftUI

/// «ساهم»: محرّرات الأقسام النصّية. عند الإرسال تُسأل «من يرى مساهمتك؟» (عامة · غير مدرجة · خاصة).
/// مساهمةٌ واحدة لكل قسم — فإن كانت لك مساهمة فُتحت للتعديل.
struct ContributeSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    let community: Community
    let course: Course
    let tab: CourseTab
    let store: CourseStore

    // المادة
    @State private var book = ""
    @State private var desc = ""
    @State private var type = "both"
    @State private var lang = "en"
    @State private var rel = 70.0
    // الغياب
    @State private var policy = AbsencePolicy()
    // الدرجات
    @State private var items: [EditableItem] = [EditableItem(name: "", pct: 0)]
    @State private var method = "avg"
    @State private var note = ""
    // المصادر
    @State private var channel: PostSection = .srcU
    @State private var srcTitle = ""
    @State private var srcText = ""
    @State private var links: [EditableLink] = [EditableLink()]
    /// متنُ مساهمة المصادر كما جاء: ملفّاتُها ومجلداتُها تبقى عند الحفظ (هنا تُحرَّر الروابط وحدها)
    @State private var srcOriginal: [String: JSONValue] = [:]
    // الدكتور
    @State private var doctorName = ""
    @State private var teach = 7.0
    @State private var gradeFair = 7.0
    @State private var review = ""
    @State private var email = ""

    @State private var visibility: Visibility = .pub
    @State private var askVisibility = false
    @State private var sending = false
    @State private var error: String? = nil

    struct EditableItem: Identifiable { let id = UUID(); var name: String; var pct: Double }
    struct EditableLink: Identifiable { let id = UUID(); var name = ""; var url = ""; var fid: String? = nil }

    var body: some View {
        NavigationStack {
            Form {
                switch tab {
                case .info: infoForm
                case .abs: absForm
                case .grade: gradeForm
                case .src: srcForm
                case .doc: docForm
                case .maydan:
                    SwiftUI.Section {
                        Label(L("«الميدان» له محرّره الخاص — افتحه من «ساهم» في تبويب الميدان.", "The Field has its own editor — open it from «Contribute» on the Field tab."),
                              systemImage: "hammer")
                            .font(.plex(.subheadline))
                    }
                }
                if let error { SwiftUI.Section { Text(error).foregroundStyle(Theme.danger).font(.plex(.footnote)) } }
            }
            .scrollContentBackground(.hidden)
            .background(theme.bg)
            .navigationTitle(tab.title(community).now)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(L("إلغاء", "Cancel")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(L("تم", "Done")) { askVisibility = true }
                        .bold()
                        .disabled(!canSend || sending || tab == .maydan)
                }
            }
            .confirmationDialog(L("من يرى مساهمتك؟", "Who sees your contribution?"), isPresented: $askVisibility, titleVisibility: .visible) {
                ForEach(Visibility.allCases) { v in
                    Button(v.title.now + " — " + v.detail.now) { visibility = v; Task { await send() } }
                }
            }
            .onAppear { prefill() }
        }
        .font(.plex(.body))
    }

    // MARK: النماذج

    @ViewBuilder private var infoForm: some View {
        SwiftUI.Section(L("الكتاب", "Book")) {
            TextField(L("اسم الكتاب", "Book title"), text: $book).fieldAlignment().onChange(of: book) { _, v in book = String(v.prefix(60)) }
        }
        SwiftUI.Section(L("نوعية المادة", "Course type")) {
            Picker(L("النوعية", "Type"), selection: $type) {
                Text(L("لا تحتاج مذاكرة", "Needs no study")).tag("none")
                Text(L("نظرية فقط", "Theory only")).tag("theory")
                Text(L("عملية فقط", "Practical only")).tag("practical")
                Text(L("نظرية وعملية", "Theory & practical")).tag("both")
            }
            Picker(L("لغة المادة", "Course language"), selection: $lang) {
                Text(L("عربي", "Arabic")).tag("ar"); Text(L("إنجليزي", "English")).tag("en")
            }
            .pickerStyle(.segmented)
            VStack(alignment: .leading) {
                Text(L("نسبة الترابط بالمنهج: \(Int(rel))%", "Syllabus match: \(Int(rel))%")).font(.plex(.footnote))
                Slider(value: $rel, in: 0...100, step: 5)
            }
        }
        SwiftUI.Section(L("الوصف", "Description")) {
            TextField(L("اكتب وصف المادة…", "Describe the course…"), text: $desc, axis: .vertical).fieldAlignment().lineLimit(5...12)
        }
    }

    @ViewBuilder private var absForm: some View {
        SwiftUI.Section(L("سياسة الغياب", "Absence policy")) {
            Stepper(L("غيابات مجانية: \(policy.free)", "Free absences: \(policy.free)"), value: $policy.free, in: 0...30)
            Stepper(L("الخصم يبدأ في الغياب: \(policy.dedFrom)", "Deduction starts at: \(policy.dedFrom)"), value: $policy.dedFrom, in: 1...30)
            Stepper(L("الخصم لكل غياب: \(policy.dedAmt.formatted())%", "Deduction per absence: \(policy.dedAmt.formatted())%"), value: $policy.dedAmt, in: 0...20, step: 0.5)
            Stepper(L("DN عند الغياب رقم: \(policy.dn)", "DN at absence #\(policy.dn)"), value: $policy.dn, in: 1...40)
            Stepper(L("كم تأخير يعادل غيابًا: \(policy.late)", "Lates per absence: \(policy.late)"), value: $policy.late, in: 1...10)
        }
        SwiftUI.Section { AbsenceBeads(policy: policy, used: 0) }
    }

    @ViewBuilder private var gradeForm: some View {
        let total = items.reduce(0) { $0 + $1.pct }
        SwiftUI.Section {
            ForEach($items) { $it in
                HStack {
                    TextField(L("اسم البند…", "Item name…"), text: $it.name).fieldAlignment()
                    TextField("%", value: $it.pct, format: .number).keyboardType(.decimalPad).frame(width: 56).multilineTextAlignment(.center)
                }
            }
            .onDelete { items.remove(atOffsets: $0) }
            Button { items.append(.init(name: "", pct: 0)) } label: { Label(L("إضافة بند", "Add item"), systemImage: "plus") }
        } header: {
            Text(L("توزيع الدرجة (100%)", "Grade breakdown (100%)"))
        } footer: {
            Text(total >= 99.5 ? L("اكتمل التوزيع ✓", "Complete ✓") : L("المتبقي \(Int(100 - total))%", "\(Int(100 - total))% left"))
                .foregroundStyle(total >= 99.5 ? Theme.ok : Theme.warn)
        }
        SwiftUI.Section(L("طريقة التقييم", "Grading method")) {
            Picker("", selection: $method) { Text(L("متوسط", "Average")).tag("avg"); Text(L("ستاندرد", "Standard")).tag("std") }.pickerStyle(.segmented)
            TextField(L("اكتب المزيد عن توزيع الدرجات مما تعرفه..", "Write more about the grading you know.."), text: $note, axis: .vertical).fieldAlignment()
        }
    }

    @ViewBuilder private var srcForm: some View {
        SwiftUI.Section {
            Picker("", selection: $channel) { Text(L("للفهم", "To understand")).tag(PostSection.srcU); Text(L("للممارسة", "To practise")).tag(PostSection.srcP) }
                .pickerStyle(.segmented)
            TextField(L("اكتب العنوان هنا", "Write the title here"), text: $srcTitle).fieldAlignment().onChange(of: srcTitle) { _, v in srcTitle = String(v.prefix(60)) }
            TextField(L("الوصف", "Description"), text: $srcText, axis: .vertical).fieldAlignment().lineLimit(3...8)
        }
        SwiftUI.Section(L("روابط", "Links")) {
            ForEach($links) { $l in
                VStack {
                    TextField(L("الاسم", "Name"), text: $l.name).fieldAlignment()
                    TextField("https://", text: $l.url).keyboardType(.URL).textInputAutocapitalization(.never)
                }
            }
            Button { links.append(.init()) } label: { Label(L("رابط آخر", "Another link"), systemImage: "plus") }
        }
    }

    @ViewBuilder private var docForm: some View {
        SwiftUI.Section(L("الدكتور", "Instructor")) {
            let names = store.doctors.map(\.name)
            if !names.isEmpty {
                Picker(L("اختر الدكتور", "Pick instructor"), selection: $doctorName) {
                    Text("—").tag("")
                    ForEach(names, id: \.self) { Text($0).tag($0) }
                }
            }
            TextField(L("أو اكتب اسمه", "Or type the name"), text: $doctorName).fieldAlignment()
            TextField(L("إيميل الدكتور", "Instructor's email"), text: $email).fieldAlignment().keyboardType(.emailAddress).textInputAutocapitalization(.never)
        }
        SwiftUI.Section(L("التقييم", "Rating")) {
            VStack(alignment: .leading) { Text(L("الشرح: \(Int(teach))", "Teaching: \(Int(teach))")); Slider(value: $teach, in: 0...10, step: 1) }
            VStack(alignment: .leading) { Text(L("سخاء وعدل تصحيحه: \(Int(gradeFair))", "Grading fairness: \(Int(gradeFair))")); Slider(value: $gradeFair, in: 0...10, step: 1) }
        }
        SwiftUI.Section(L("انطباعك", "Your impression")) {
            TextField(L("انطباعك عن الدكتور…", "Your impression of the instructor…"), text: $review, axis: .vertical).fieldAlignment().lineLimit(4...12)
        }
    }

    // MARK: الإرسال

    private var canSend: Bool {
        switch tab {
        case .info: !desc.isEmpty || !book.isEmpty
        case .abs: true
        case .grade: items.contains { !$0.name.isEmpty && $0.pct > 0 }
        case .src: !srcTitle.isEmpty
        case .doc: !doctorName.trimmingCharacters(in: .whitespaces).isEmpty
        case .maydan: false
        }
    }

    private var payload: (PostSection, JSONValue) {
        switch tab {
        case .info:
            return (.info, .object(["book": .string(book), "desc": .string(desc), "type": .string(type), "lang": .string(lang), "rel": .number(rel)]))
        case .abs:
            return (.abs, .object(["free": .number(Double(policy.free)), "dedFrom": .number(Double(policy.dedFrom)), "dedAmt": .number(policy.dedAmt),
                                   "dn": .number(Double(policy.dn)), "late": .number(Double(policy.late))]))
        case .grade:
            let xs = items.filter { !$0.name.isEmpty }.map { JSONValue.object(["name": .string($0.name), "pct": .number($0.pct)]) }
            return (.grade, .object(["method": .string(method), "items": .array(xs), "note": .string(note)]))
        case .src:
            var out = srcOriginal
            var files = srcOriginal["files"]?.object ?? [:]
            for (k, v) in files where v["k"]?.string == "link" && !links.contains(where: { $0.fid == k && !$0.url.isEmpty }) { files[k] = nil }
            for l in links where !l.url.isEmpty {
                var f = l.fid.flatMap { files[$0]?.object } ?? [:]
                f["name"] = .string(l.name.isEmpty ? l.url : l.name)
                f["v"] = .string(l.url)
                f["k"] = .string("link")
                files[l.fid ?? "l" + l.id.uuidString.prefix(8).lowercased()] = .object(f)
            }
            out["title"] = .string(srcTitle)
            out["html"] = .string(srcText.replacingOccurrences(of: "\n", with: "<br>"))
            out["files"] = .object(files)
            return (channel, .object(out))
        case .doc, .maydan:
            let d: JSONValue = .object(["id": .string("dr-" + DoctorEntry.key(doctorName)), "n": .string(doctorName), "e": .string(email),
                                        "teach": .number(teach), "grade": .number(gradeFair), "d": .string(review)])
            return (.doc, .object(["docs": .array([d])]))
        }
    }

    private func send() async {
        guard let uid = model.session.uid else { return }
        sending = true; defer { sending = false }
        let (sec, data) = payload
        do {
            try await store.publish(sec: sec, data: data, visibility: visibility, me: uid)
            dismiss()
        } catch {
            self.error = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
    }

    private func prefill() {
        let me = model.session.uid
        switch tab {
        case .info:
            if let p = store.mine(.info, me: me) { let d = InfoData(p.data); book = d.book ?? ""; desc = d.desc ?? ""; type = d.type ?? "both"; lang = d.lang ?? "en"; rel = Double(d.rel ?? 70) }
        case .abs:
            if let p = store.mine(.abs, me: me) { policy = AbsencePolicy(p.data) }
        case .grade:
            if let p = store.mine(.grade, me: me) {
                let g = GradeData(p.data); method = g.method; note = g.note ?? ""
                items = g.items.map { .init(name: $0.name, pct: $0.pct) }
                if items.isEmpty { items = [.init(name: "", pct: 0)] }
            }
        case .src:
            if let p = store.mine(.srcU, me: me) ?? store.mine(.srcP, me: me) {
                let s = SourcesData(p.data, channel: p.section ?? .srcU); channel = s.channel; srcTitle = s.title ?? ""; srcText = s.text ?? ""
                srcOriginal = p.data?.object ?? [:]
                links = s.files.filter(\.isLink).map { .init(name: $0.name, url: $0.url ?? "", fid: $0.id) }
                if links.isEmpty { links = [.init()] }
            }
        case .doc:
            if let p = store.mine(.doc, me: me), let d = p.data?["docs"]?.array?.first {
                let e = DoctorEntry(d, fallbackID: p.id); doctorName = e.name; email = e.email ?? ""; review = e.review ?? ""
                teach = e.teach ?? 7; gradeFair = e.grade ?? 7
            }
        case .maydan: break
        }
    }
}
