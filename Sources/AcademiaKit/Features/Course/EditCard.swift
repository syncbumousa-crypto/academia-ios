import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

/// المساهمة وهي تُكتب، في مكانها من القائمة وبشكل المنشورة — كالموقع على الحاسب (‎.pk--edit‎):
/// الصورة عمودٌ جانبيّ، ثمّ الاسم والحقول كبسولاتٍ والنصّ على الأرض، ثمّ الأدوات و«إلغاء» و«تمّ»
struct EditCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    @Environment(\.horizontalSizeClass) private var hSize
    let draft: EditDraft
    let store: CourseStore
    /// يُسأل «من يرى مساهمتك؟» عند «تمّ» (وفي الركن لا يُسأل: ما يُكتب فيه لصاحبه إلى أن ينشره)
    var asks = true
    /// بُعثت وحُفظت
    var done: () -> Void = {}
    let close: () -> Void

    @State private var rich = RichController()
    @State private var asking: AskKind?
    @State private var sending = false
    @State private var error: String?

    enum AskKind: Int, Identifiable { case finish, status; var id: Int { rawValue } }

    private var compact: Bool { hSize == .compact }

    var body: some View {
        HStack(alignment: .top, spacing: compact ? 10 : 14) {
            AvatarView(name: model.session.user?.name, img: model.session.user?.img, size: compact ? 40 : 46)
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Text(model.session.user?.name ?? "").font(.display(size: compact ? 15 : 16, weight: .bold))
                        .foregroundStyle(theme.ink).lineLimit(1)
                    if compact {
                        Spacer(minLength: 0)
                        marks
                    }
                }
                Group {
                    switch draft.tab {
                    case .info: InfoEdit(draft: draft, rich: rich)
                    case .abs: AbsenceEdit(draft: draft)
                    case .grade: GradeEdit(draft: draft, rich: rich)
                    case .src: SourcesEdit(draft: draft, rich: rich)
                    case .doc: DoctorEdit(draft: draft, rich: rich, store: store)
                    case .maydan: EmptyView()
                    }
                }
                footer
                if let error { Text(error).font(.plex(.caption)).foregroundStyle(Theme.danger) }
            }
            .frame(maxWidth: compact ? .infinity : 820, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.trailing, compact ? 0 : 76)
        .overlay(alignment: .trailing) { if !compact { marks } }
        .padding(.vertical, compact ? 10 : 22)
        .padding(.horizontal, 4)
        .background { ScrollIntoView() }
        .disabled(sending)
        .fullScreenCover(item: $asking) { kind in
            VisibilityAsk(title: kind == .finish ? L("من يرى مساهمتك؟", "Who sees your contribution?") : L("وضع المساهمة", "Contribution status"),
                          current: draft.status) { v in
                draft.setStatus(v)
                if kind == .finish { send() }
            }
            .presentationBackground(Color.black.opacity(0.45))
        }
    }

    /// دائرة الاكتمال وأيقونة الوضع
    private var marks: some View {
        HStack(spacing: 8) {
            CompletenessDot(value: draft.completeness).opacity(compact ? 1 : 0.6)
            Button { ask(.status) } label: {
                StatusGlyph(status: draft.status, size: 15).frame(width: 30, height: 30).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L("وضع المساهمة: ", "Status: ") + draft.status.title.now)
        }
    }

    private var footer: some View {
        let ink = EditInk(dark: theme.isDark, ink: theme.ink)
        return HStack(spacing: 6) {
            if draft.tab == .src {
                Text(verbatim: "\(draft.text("title").count)/60").font(.postText(size: 10.5, weight: .semibold)).monospacedDigit()
                    .foregroundStyle(ink.label).environment(\.layoutDirection, .leftToRight)
            }
            if draft.tab != .abs {
                tool("bold", rich.bold, L("عريض", "Bold")) { rich.toggleBold() }
                tool("italic", rich.italic, L("مائل", "Italic")) { rich.toggleItalic() }
                tool("list.bullet", rich.list, L("قائمة", "List")) { rich.toggleList() }
                Rectangle().fill(theme.ink.opacity(0.18)).frame(width: 1, height: 14).padding(.horizontal, 3)
            }
            Button { draft.forget(); close() } label: {
                Text(L("إلغاء", "Cancel")).font(.postText(size: 13, weight: .bold)).foregroundStyle(theme.ink.opacity(0.5))
                    .padding(.horizontal, 6).frame(height: 32).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Button(action: finish) {
                Group {
                    if sending { ProgressView().controlSize(.small) }
                    else { Text(L("تمّ", "Done")).font(.postText(size: 13, weight: .bold)).foregroundStyle(ink.gold) }
                }
                .padding(.horizontal, 14).frame(height: 28)
                .background(Capsule().fill(ink.gold.opacity(0.15)))
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .disabled(!draft.canFinish)
            .opacity(draft.canFinish ? 1.0 : 0.4)
        }
    }

    private func tool(_ symbol: String, _ on: Bool, _ label: String, _ act: @escaping () -> Void) -> some View {
        Button(action: act) {
            Image(systemName: symbol).font(.system(size: 13, weight: .semibold))
                .foregroundStyle(theme.ink.opacity(on ? 1.0 : 0.75))
                .frame(width: 30, height: 28)
                .background(RoundedRectangle(cornerRadius: 6).fill(theme.ink.opacity(on ? 0.14 : 0.0)))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private func ask(_ k: AskKind) {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        var t = Transaction(); t.disablesAnimations = true
        withTransaction(t) { asking = k }
    }

    /// العامّة تُحفظ فورًا، وغيرُها يُسأل صاحبها من يراها
    private func finish() {
        if draft.status == .pub || !asks { send() } else { ask(.finish) }
    }

    private func send() {
        guard let uid = model.session.uid, !sending else { return }
        sending = true
        error = nil
        Task {
            defer { sending = false }
            do {
                try await store.publish(sec: draft.sec, data: draft.payload, visibility: draft.status, me: uid)
                draft.forget()
                done()
                close()
            } catch {
                self.error = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            }
        }
    }
}

// MARK: - القطع المشتركة

/// ألوان المحرّر كما قيست من الموقع: كبسولةٌ محايدة (لا ذهبيّة) وعنوانٌ خافت وقيمةٌ واضحة، والذهب للأرقام
struct EditInk {
    let dark: Bool
    let ink: Color
    var fill: Color { dark ? Color.white.opacity(0.055) : ink.opacity(0.04) }
    var line: Color { dark ? Color.white.opacity(0.12) : ink.opacity(0.14) }
    var field: Color { dark ? Color.white.opacity(0.09) : Color.white.opacity(0.8) }
    var fieldLine: Color { dark ? Color.white.opacity(0.22) : ink.opacity(0.2) }
    var label: Color { ink.opacity(0.52) }
    var gold: Color { dark ? Color(hex: 0xe1c172) : Color(hex: 0x9a7424) }
}

private struct EditChip<C: View>: View {
    @Environment(\.theme) private var theme
    var label: String? = nil
    @ViewBuilder var content: C
    var body: some View {
        let ink = EditInk(dark: theme.isDark, ink: theme.ink)
        HStack(spacing: 6) {
            if let label { Text(label).font(.postText(size: 12, weight: .semibold)).foregroundStyle(ink.label).lineLimit(1) }
            content
        }
        .font(.postText(size: 12.5, weight: .bold))
        .foregroundStyle(theme.ink)
        .padding(.horizontal, 12)
        .frame(minHeight: 34)
        .background(RoundedRectangle(cornerRadius: 17, style: .continuous).fill(ink.fill))
        .overlay(RoundedRectangle(cornerRadius: 17, style: .continuous).strokeBorder(ink.line, lineWidth: 1).allowsHitTesting(false))
    }
}

/// حقلٌ داخل كبسولة، بعرض ما كُتب فيه
private struct GrowField: View {
    @Environment(\.theme) private var theme
    let hint: String
    @Binding var text: String
    var low: CGFloat = 60
    var high: CGFloat = 190
    var ltr = false
    var body: some View {
        Group {
            if ltr { field.environment(\.layoutDirection, .leftToRight) } else { field.fieldAlignment() }
        }
        .frame(width: width, height: 30)
    }
    /// يُقاس العرض بالخطّ نفسه: فيكبر الحقل مع ما يُكتب
    private var width: CGFloat {
        let size = 12.5 * CGFloat(Live.num("font.scale", 1))
        let font = UIFont(name: Typeface.plex.body(.bold), size: size) ?? .boldSystemFont(ofSize: size)
        let w = ((text.isEmpty ? hint : text) as NSString).size(withAttributes: [.font: font]).width + 10
        return min(high, max(low, w))
    }
    private var field: some View {
        TextField("", text: $text, prompt: Text(hint).foregroundStyle(theme.ink.opacity(0.35)))
            .textFieldStyle(.plain).autocorrectionDisabled().submitLabel(.done)
    }
}

/// السهمان ▲▼ بجانب الرقم — الضغطُ المطوّل يعيد
private struct Arrows: View {
    @Environment(\.theme) private var theme
    var up = true
    var down = true
    let act: (Double) -> Void
    var body: some View {
        VStack(spacing: 0) {
            arrow("arrowtriangle.up.fill", up, L("زيادة", "Increase")) { act(1) }
            arrow("arrowtriangle.down.fill", down, L("إنقاص", "Decrease")) { act(-1) }
        }
    }
    private func arrow(_ s: String, _ on: Bool, _ label: String, _ f: @escaping () -> Void) -> some View {
        Button(action: f) {
            Image(systemName: s).font(.system(size: 8)).foregroundStyle(theme.ink.opacity(on ? 0.85 : 0.25))
                .frame(width: 26, height: 17).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .buttonRepeatBehavior(.enabled)
        .disabled(!on)
        .accessibilityLabel(label)
    }
}

private struct StepChip: View {
    @Environment(\.theme) private var theme
    let label: String
    let draft: EditDraft
    let key: String
    var step: Double = 1
    var range: ClosedRange<Double> = 0...99
    var unit = ""
    var body: some View {
        let v = draft.number(key)
        EditChip(label: label) {
            Text(verbatim: v.formatted(.number.precision(.fractionLength(0...1)).locale(Locale(identifier: "en_US_POSIX"))) + unit)
                .font(.postText(size: 13, weight: .heavy)).monospacedDigit()
                .padding(.bottom, 1)
                .overlay(alignment: .bottom) { Rectangle().fill(EditInk(dark: theme.isDark, ink: theme.ink).gold.opacity(0.8)).frame(height: 2) }
                .environment(\.layoutDirection, .leftToRight)
            Arrows(up: v < range.upperBound, down: v > range.lowerBound) { d in draft.step(key, by: d * step, in: range) }
        }
    }
}

private struct PickChip: View {
    @Environment(\.theme) private var theme
    let label: String
    let options: [(String, String)]
    let value: String
    let pick: (String) -> Void
    var body: some View {
        Menu {
            ForEach(options, id: \.0) { o in
                Button { pick(o.0) } label: {
                    if o.0 == value { Label(o.1, systemImage: "checkmark") } else { Text(o.1) }
                }
            }
        } label: {
            EditChip(label: label) {
                Text(options.first { $0.0 == value }?.1 ?? "—").lineLimit(1)
                Image(systemName: "chevron.down").font(.system(size: 8, weight: .bold)).foregroundStyle(theme.ink.opacity(0.5))
            }
        }
        .buttonStyle(.plain)
    }
}

private struct IconTap: View {
    @Environment(\.theme) private var theme
    let symbol: String
    var color: Color? = nil
    var size: CGFloat = 11
    let label: String
    let act: () -> Void
    var body: some View {
        Button(action: act) {
            Image(systemName: symbol).font(.system(size: size, weight: .bold)).foregroundStyle(color ?? theme.ink.opacity(0.5))
                .frame(width: 28, height: 30).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

/// ‎pst‎: قفلٌ بلون النصّ (خاصّة) · رابطٌ أخضر (غير مدرجة) · كرةٌ زرقاء (عامّة)
struct StatusGlyph: View {
    @Environment(\.theme) private var theme
    let status: PostVisibility
    var size: CGFloat = 14
    var body: some View {
        Image("pst-\(status.rawValue)", bundle: .app).renderingMode(.template).resizable().frame(width: size, height: size)
            .foregroundStyle(status == .unlist ? Color(hex: 0x48a05e) : status == .pub ? Color(hex: 0x3f8fb8) : theme.ink.opacity(0.8))
    }
}

/// «من يرى مساهمتك؟»: ثلاث بلاطاتٍ في صفّ وسط الشاشة، واللمسُ خارجها يغلق
struct VisibilityAsk: View {
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    let title: String
    let current: PostVisibility
    let pick: (PostVisibility) -> Void
    @State private var shown = false

    var body: some View {
        ZStack {
            Color.clear.contentShape(Rectangle()).onTapGesture { leave(nil) }
            VStack(spacing: 16) {
                Text(title).font(.display(size: 18, weight: .bold)).foregroundStyle(theme.ink)
                HStack(alignment: .top, spacing: 10) {
                    ForEach([PostVisibility.unlist, .pub, .priv]) { v in tile(v) }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            .padding(20)
            .frame(maxWidth: 440)
            .background {
                RoundedRectangle(cornerRadius: 26, style: .continuous).fill(.ultraThinMaterial)
                    .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(theme.surface.opacity(0.84)))
            }
            .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(.white.opacity(theme.isDark ? 0.08 : 0.5), lineWidth: 1))
            .shadow(color: .black.opacity(0.4), radius: 25, y: 16)
            .padding(20)
            .scaleEffect(shown ? 1 : 0.92)
            .opacity(shown ? 1 : 0)
        }
        .onAppear { withAnimation(.spring(response: 0.26, dampingFraction: 0.75)) { shown = true } }
        .environment(\.layoutDirection, L10n.current == .ar ? .rightToLeft : .leftToRight)
    }

    private func tile(_ v: PostVisibility) -> some View {
        let on = v == current
        return Button { leave(v) } label: {
            VStack(spacing: 8) {
                StatusGlyph(status: v, size: 24).frame(height: 30)
                Text(v.title.now).font(.postText(size: 14, weight: .bold)).foregroundStyle(theme.ink)
                Text(v.detail.now).font(.postText(size: 11, weight: .medium)).foregroundStyle(theme.ink.opacity(0.6))
                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 8).padding(.vertical, 14)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(theme.ink.opacity(on ? 0.12 : 0.05)))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(theme.ink.opacity(on ? 0.35 : 0.1), lineWidth: 1))
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private func leave(_ v: PostVisibility?) {
        withAnimation(.easeIn(duration: 0.14)) { shown = false }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) {
            var t = Transaction(); t.disablesAnimations = true
            withTransaction(t) { dismiss() }
            if let v { pick(v) }
        }
    }
}

/// حين يُفتح المحرّر والصفحة ممرَّرة: تُرجَع إلى أوّله
struct ScrollIntoView: UIViewRepresentable {
    final class Probe: UIView {
        private var done = false
        override func didMoveToWindow() {
            super.didMoveToWindow()
            guard window != nil, !done else { return }
            done = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { [weak self] in
                guard let self else { return }
                var v: UIView? = self.superview
                while let x = v, !(x is UIScrollView) { v = x.superview }
                guard let sc = v as? UIScrollView else { return }
                let top = self.convert(self.bounds, to: sc).minY
                let seen = top - sc.contentOffset.y
                guard seen < 130 || seen > sc.bounds.height * 0.6 else { return }
                let least = -sc.adjustedContentInset.top
                sc.setContentOffset(CGPoint(x: sc.contentOffset.x, y: max(least, top - 170)), animated: true)
            }
        }
    }
    func makeUIView(context: Context) -> Probe {
        let v = Probe()
        v.isUserInteractionEnabled = false
        return v
    }
    func updateUIView(_ v: Probe, context: Context) {}
}

/// النصّ المنسَّق للقسم: يحفظ الوسوم والنصّ معًا في حقلَيهما
private struct DraftText: View {
    let draft: EditDraft
    let rich: RichController
    let html: String
    var plain: String? = nil
    let hint: String
    var body: some View {
        RichField(controller: rich, html: draft.text(html), plain: plain.map { draft.text($0) } ?? "", placeholder: hint) { h, t in
            var f = draft.fields
            f[html] = .string(h)
            if let plain { f[plain] = .string(t) }
            draft.fields = f
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// صورٌ تُرفع إلى المستودع قبل الحفظ، بحدّه (١ م.ب)
@MainActor
enum EditUpload {
    static func image(_ data: Data, side: CGFloat, _ session: SessionStore) async throws -> String? {
        guard let img = UIImage(data: data) else { return nil }
        var q: CGFloat = 0.85
        var out = PhotoShrink.shrink(img, side: side, quality: q)
        while let j = out, j.count > 1_000_000, q > 0.3 { q -= 0.15; out = PhotoShrink.shrink(img, side: side, quality: q) }
        guard let bytes = out else { return nil }
        return try await session.uploadImage(bytes)
    }
}

// MARK: - المادة

private struct InfoEdit: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    let draft: EditDraft
    let rich: RichController
    @State private var picked: PhotosPickerItem?
    @State private var uploading = false
    @State private var failed = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            FlowLayout(spacing: 6) {
                book
                PickChip(label: L("لغة المادة", "Language"),
                         options: [("", "—"), ("ar", L("عربي", "Arabic")), ("en", L("إنجليزي", "English"))],
                         value: draft.text("lang")) { draft.set("lang", .string($0)) }
                PickChip(label: L("نوعية المادة", "Course type"),
                         options: [("", "—"), ("none", L("لا تحتاج مذاكرة", "Needs no study")), ("theory", L("نظرية فقط", "Theory only")),
                                   ("practical", L("عملية فقط", "Practical only")), ("both", L("نظرية وعملية", "Theory & practical"))],
                         value: draft.text("type")) { draft.set("type", .string($0)) }
                StepChip(label: L("نسبة الترابط بالمنهج", "Curriculum connection"), draft: draft, key: "rel", step: 5, range: 0...100, unit: "%")
                TopicsEdit(draft: draft)
            }
            if failed { Text(L("تعذّرت الصورة", "Couldn't add the image")).font(.plex(.caption)).foregroundStyle(Theme.danger) }
            DraftText(draft: draft, rich: rich, html: "descH", plain: "desc", hint: L("اكتب وصف المادة…", "Describe the course…"))
        }
        .onChange(of: picked) { _, item in
            guard let item else { return }
            uploading = true
            failed = false
            Task {
                defer { uploading = false; picked = nil }
                do {
                    if let d = try await item.loadTransferable(type: Data.self), let u = try await EditUpload.image(d, side: 320, model.session) {
                        draft.set("bookImg", .string(u))
                    } else { failed = true }
                } catch { failed = true }
            }
        }
    }

    private var book: some View {
        EditChip {
            PhotosPicker(selection: $picked, matching: .images) {
                Group {
                    if uploading {
                        ProgressView().controlSize(.mini)
                    } else if let u = APIClient.assetURL(draft.text("bookImg")), !draft.text("bookImg").isEmpty {
                        RemoteImage(url: u) { Color.clear }.frame(width: 18, height: 24).clipShape(RoundedRectangle(cornerRadius: 3))
                    } else {
                        Image(systemName: "book.closed").font(.system(size: 13, weight: .semibold)).foregroundStyle(theme.ink.opacity(0.7))
                    }
                }
                .frame(width: 24, height: 30).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L("صورة غلاف الكتاب", "Book cover image"))
            GrowField(hint: L("اسم الكتاب", "Book title"), text: draft.bind("book", max: 60), low: 70)
        }
    }
}

/// «مواضيع المادة»: موضوعٌ واحدٌ ظاهر، والسهمان يتنقّلان، و«+» يضيف بعده
private struct TopicsEdit: View {
    @Environment(\.theme) private var theme
    @Environment(\.horizontalSizeClass) private var hSize
    let draft: EditDraft
    @State private var at = 0

    var body: some View {
        let ink = EditInk(dark: theme.isDark, ink: theme.ink)
        let xs = draft.list("topics")
        let i = min(at, max(0, xs.count - 1))
        if xs.isEmpty {
            Button(action: add) {
                EditChip(label: L("مواضيع المادة", "Course topics")) {
                    Image(systemName: "plus").font(.system(size: 13, weight: .heavy)).foregroundStyle(ink.gold)
                }
            }
            .buttonStyle(.plain)
        } else {
            EditChip {
                // على الشاشة الضيّقة سطران: رقمه، ثمّ اسمه
                if hSize == .compact {
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(spacing: 6) { lead(i, xs.count, ink); Spacer(minLength: 0); drop(i) }
                        GrowField(hint: L("اسم الموضوع", "Topic name"), text: cell(i, "name", 80), low: 190, high: 230).frame(height: 34)
                    }
                    .fixedSize(horizontal: true, vertical: false)
                } else {
                    lead(i, xs.count, ink)
                    GrowField(hint: L("اسم الموضوع", "Topic name"), text: cell(i, "name", 80), low: 74, high: 260)
                    drop(i)
                }
            }
        }
    }

    @ViewBuilder private func lead(_ i: Int, _ n: Int, _ ink: EditInk) -> some View {
        IconTap(symbol: "plus", color: ink.gold, size: 13, label: L("موضوع جديد", "New topic"), act: add)
        Arrows(up: i > 0, down: i < n - 1) { d in at = min(n - 1, max(0, i - Int(d))) }
        Text(verbatim: "\(i + 1)").font(.postText(size: 11, weight: .heavy)).foregroundStyle(ink.gold)
            .frame(minWidth: 20, minHeight: 20).overlay(Circle().strokeBorder(ink.gold.opacity(0.7), lineWidth: 1))
        Text(L("فـ", "Ch")).foregroundStyle(ink.label)
        GrowField(hint: L("رقم", "No."), text: cell(i, "num", 6), low: 30, high: 48)
            .keyboardType(.numbersAndPunctuation)
    }

    private func drop(_ i: Int) -> some View {
        IconTap(symbol: "xmark", label: L("حذف الموضوع", "Remove topic")) {
            var a = draft.list("topics")
            if a.indices.contains(i) { a.remove(at: i); draft.set("topics", .array(a)) }
            at = max(0, i - 1)
        }
    }

    private func add() {
        var a = draft.list("topics")
        a.append(.object(["num": .string(""), "name": .string("")]))
        draft.set("topics", .array(a))
        at = a.count - 1
    }

    private func cell(_ i: Int, _ k: String, _ max: Int) -> Binding<String> {
        Binding(get: { draft.list("topics")[safe: i]?[k]?.string ?? "" }, set: { v in
            var a = draft.list("topics")
            guard a.indices.contains(i), var o = a[i].object else { return }
            o[k] = .string(String(v.prefix(max)))
            a[i] = .object(o)
            draft.set("topics", .array(a))
        })
    }
}

// MARK: - الغياب والتأخير

private struct AbsenceEdit: View {
    let draft: EditDraft
    var body: some View {
        FlowLayout(spacing: 6) {
            StepChip(label: L("غيابات مجانية", "Free absences"), draft: draft, key: "free")
            StepChip(label: L("الخصم يبدأ في الغياب", "Deduction starts at absence"), draft: draft, key: "dedFrom")
            StepChip(label: L("الخصم لكل غياب", "Deduction per absence"), draft: draft, key: "dedAmt", unit: "%")
            StepChip(label: L("DN عند الغياب رقم", "DN at absence no."), draft: draft, key: "dn")
            StepChip(label: L("كم تأخير يعادل غيابًا", "Lates per absence"), draft: draft, key: "late")
        }
    }
}

// MARK: - توزيع الدرجات

private struct GradeEdit: View {
    @Environment(\.theme) private var theme
    @Environment(\.horizontalSizeClass) private var hSize
    let draft: EditDraft
    let rich: RichController

    private var items: [JSONValue] { draft.list("items") }
    private func pct(_ i: Int) -> Double { items[safe: i]?["pct"]?.double ?? items[safe: i]?["w"]?.double ?? 0 }
    private var total: Double { items.indices.reduce(0.0) { $0 + pct($1) } }
    private func color(_ i: Int) -> Color { Color(hex: GradePeek.colors[i % GradePeek.colors.count]) }

    var body: some View {
        let ink = EditInk(dark: theme.isDark, ink: theme.ink)
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Text(L("توزيع الدرجة", "Grade breakdown")).font(.postText(size: 13, weight: .bold)).foregroundStyle(theme.ink)
                    Button(action: add) {
                        Image(systemName: "plus").font(.system(size: 11, weight: .heavy)).foregroundStyle(ink.gold)
                            .frame(width: 22, height: 22)
                            .overlay(Circle().strokeBorder(ink.gold, style: StrokeStyle(lineWidth: 1.2, dash: [3, 2.5])))
                            .padding(5).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(total >= 100)
                    .opacity(total >= 100 ? 0.35 : 1.0)
                    .accessibilityLabel(L("إضافة عنصر", "Add item"))
                    if total >= 100 {
                        Text(L("اكتمل", "Complete")).font(.postText(size: 11.5, weight: .bold)).foregroundStyle(ink.gold)
                    }
                }
                bar(ink)
                ForEach(Array(items.indices), id: \.self) { i in row(i, ink) }
            }
            .padding(.horizontal, 16).padding(.vertical, 12)
            .background(RoundedRectangle(cornerRadius: 28, style: .continuous).fill(ink.fill))
            .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(ink.line, lineWidth: 1).allowsHitTesting(false))
            PickChip(label: L("طريقة التقييم", "Grading method"),
                     options: [("avg", "Average"), ("std", "Standard")],
                     value: draft.text("method").isEmpty ? "avg" : draft.text("method")) { draft.set("method", .string($0)) }
            DraftText(draft: draft, rich: rich, html: "noteH", plain: "note",
                      hint: L("اكتب المزيد عن توزيع الدرجات مما تعرفه..", "Write more about the grading you know.."))
        }
    }

    private func bar(_ ink: EditInk) -> some View {
        let left = max(0.0, 100 - total)
        let whole = max(100.0, total)
        return GeometryReader { g in
            HStack(spacing: 0) {
                ForEach(Array(items.indices), id: \.self) { i in
                    color(i)
                        .frame(width: g.size.width * CGFloat(pct(i) / whole))
                        .overlay {
                            if pct(i) >= 8 {
                                Text(verbatim: "\(Int(pct(i)))%").font(.postText(size: 10, weight: .heavy)).foregroundStyle(Color(hex: 0x14233f))
                                    .fixedSize()
                            }
                        }
                }
                if left > 0 {
                    Hatch().stroke(theme.ink.opacity(0.1), lineWidth: 2)
                        .frame(maxWidth: .infinity).clipped()
                        .overlay {
                            if left >= 25 {
                                Text(L("المتبقي \(Int(left))%", "\(Int(left))% left")).font(.postText(size: 10, weight: .semibold))
                                    .foregroundStyle(theme.ink.opacity(0.6)).fixedSize()
                            }
                        }
                }
            }
        }
        .frame(height: 20)
        .background(theme.ink.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        .animation(.smooth(duration: 0.2), value: total)
    }

    /// على الشاشة الضيّقة ينزل المنزلق تحت الاسم فيأخذ عرضه
    @ViewBuilder private func row(_ i: Int, _ ink: EditInk) -> some View {
        if hSize == .compact {
            VStack(spacing: 2) {
                HStack(spacing: 8) { nameField(i, ink); value(i, ink) }
                slider(i)
            }
        } else {
            HStack(spacing: 8) { nameField(i, ink); slider(i); value(i, ink) }
        }
    }

    @ViewBuilder private func nameField(_ i: Int, _ ink: EditInk) -> some View {
            Circle().fill(color(i)).frame(width: 9, height: 9)
            TextField("", text: name(i), prompt: Text(hint(i)).foregroundStyle(theme.ink.opacity(0.35)))
                .textFieldStyle(.plain).fieldAlignment()
                .font(.postText(size: 12.5, weight: .semibold)).foregroundStyle(theme.ink)
                .padding(.horizontal, 9).frame(height: 32)
                .background(RoundedRectangle(cornerRadius: 9).fill(ink.field))
                .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(ink.fieldLine, lineWidth: 1).allowsHitTesting(false))
    }

    private func slider(_ i: Int) -> some View {
        let v = pct(i)
        let top = max(1.0, min(100.0, v + max(0.0, 100 - total)))
        return Slider(value: Binding(get: { min(v, top) }, set: { put(i, "pct", .number($0.rounded())) }), in: 0...top)
            .tint(color(i))
            .frame(minWidth: 70)
            .accessibilityLabel(L("النسبة", "Percentage"))
    }

    @ViewBuilder private func value(_ i: Int, _ ink: EditInk) -> some View {
            Text(verbatim: "\(Int(pct(i)))%").font(.postText(size: 12.5, weight: .bold)).monospacedDigit().foregroundStyle(ink.gold)
                .frame(width: 38)
            IconTap(symbol: "xmark", label: L("حذف العنصر", "Remove item")) {
                var a = items
                if a.indices.contains(i) { a.remove(at: i); draft.set("items", .array(a)) }
            }
    }

    private func hint(_ i: Int) -> String {
        let ar = ["الأول", "الثاني", "الثالث", "الرابع", "الخامس", "السادس", "السابع", "الثامن", "التاسع", "العاشر"]
        return L("عنصر التقييم " + (ar[safe: i] ?? "\(i + 1)"), "Item \(i + 1)")
    }

    private func add() {
        let p = min(10.0, max(0.0, 100 - total))
        draft.set("items", .array(items + [.object(["name": .string(""), "pct": .number(p)])]))
    }

    private func put(_ i: Int, _ k: String, _ v: JSONValue) {
        var a = items
        guard a.indices.contains(i), var o = a[i].object else { return }
        o[k] = v
        a[i] = .object(o)
        draft.set("items", .array(a))
    }

    private func name(_ i: Int) -> Binding<String> {
        Binding(get: { items[safe: i]?["name"]?.string ?? "" }, set: { put(i, "name", .string(String($0.prefix(60)))) })
    }
}

/// خطوطٌ مائلة لما بقي من الدرجة
private struct Hatch: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        var x = r.minX - r.height
        while x < r.maxX {
            p.move(to: CGPoint(x: x, y: r.maxY))
            p.addLine(to: CGPoint(x: x + r.height, y: r.minY))
            x += 8
        }
        return p
    }
}

// MARK: - الدكاترة

private struct DoctorEdit: View {
    @Environment(\.theme) private var theme
    let draft: EditDraft
    let rich: RichController
    let store: CourseStore

    var body: some View {
        let groups = store.teachers
        VStack(alignment: .leading, spacing: 8) {
            FlowLayout(spacing: 6) {
                if groups.isEmpty {
                    EditChip(label: L("الدكتور", "Instructor")) {
                        GrowField(hint: L("اكتب اسمه", "Type the name"), text: draft.bind("n", max: 60), low: 74)
                    }
                } else {
                    picker(groups)
                }
                EditChip(label: L("إيميل الدكتور", "Instructor's email")) {
                    GrowField(hint: "name@…", text: draft.bind("e", max: 80), low: 70, high: 160, ltr: true)
                        .keyboardType(.emailAddress).textInputAutocapitalization(.never)
                }
                EditChip(label: L("المبنى", "Building")) {
                    GrowField(hint: "—", text: draft.bind("bld", max: 12), low: 28, high: 70)
                    Rectangle().fill(theme.ink.opacity(0.18)).frame(width: 1, height: 16)
                    Text(L("المكتب", "Office")).font(.postText(size: 12, weight: .semibold))
                        .foregroundStyle(EditInk(dark: theme.isDark, ink: theme.ink).label)
                    GrowField(hint: "—", text: draft.bind("room", max: 12), low: 28, high: 70)
                }
                HoursEdit(draft: draft)
                StepChip(label: L("الشرح", "Teaching"), draft: draft, key: "teach", range: 0...10, unit: "/10")
                StepChip(label: L("سخاء وعدل تصحيحه", "Grading fairness"), draft: draft, key: "grade", range: 0...10, unit: "/10")
            }
            DraftText(draft: draft, rich: rich, html: "dH", plain: "d", hint: L("انطباعك عن الدكتور…", "Your impression of the instructor…"))
                .id(draft.text("id"))
        }
    }

    private func picker(_ groups: [DoctorGroup]) -> some View {
        let key = DoctorEntry.key(draft.text("n"))
        let now = groups.first { $0.key == key }
        return Menu {
            ForEach(groups) { g in
                Button { draft.pick(g.key, identity: Self.identity(g)) } label: {
                    let star = g.averageRating.map { "  ★ " + String(format: "%.1f", $0) } ?? ""
                    if g.key == key { Label(g.name + star, systemImage: "checkmark") } else { Text(g.name + star) }
                }
            }
        } label: {
            EditChip(label: L("الدكتور", "Instructor")) {
                AvatarView(name: now?.name ?? draft.text("n"), img: now?.img, size: 22, flat: true)
                Text(now?.name ?? draft.text("n")).lineLimit(1)
                Image(systemName: "chevron.down").font(.system(size: 8, weight: .bold)).foregroundStyle(theme.ink.opacity(0.5))
            }
        }
        .buttonStyle(.plain)
    }

    /// هويّة الدكتور كما هي في المساهمات الأخرى عنه: لتُجمَع مساهمتي معها
    static func identity(_ g: DoctorGroup) -> [String: JSONValue] {
        var o: [String: JSONValue] = ["n": .string(g.name)]
        if let e = g.entries.first?.entry {
            o["id"] = .string(e.id)
            if let en = e.nameEn { o["en"] = .string(en) }
        }
        if let i = g.img { o["img"] = .string(i) }
        return o
    }
}

extension EditDraft {
    func pick(_ g: DoctorGroup) { pick(g.key, identity: DoctorEdit.identity(g)) }
}

/// «ساعات مكتبية»: موعدٌ واحدٌ ظاهر (اليوم، من، إلى) والسهمان يتنقّلان
private struct HoursEdit: View {
    @Environment(\.theme) private var theme
    @Environment(\.horizontalSizeClass) private var hSize
    let draft: EditDraft
    @State private var at = 0

    var body: some View {
        let ink = EditInk(dark: theme.isDark, ink: theme.ink)
        let xs = draft.list("hours")
        let i = min(at, max(0, xs.count - 1))
        if xs.isEmpty {
            Button(action: add) {
                EditChip {
                    Image(systemName: "plus").font(.system(size: 12, weight: .heavy)).foregroundStyle(ink.gold)
                    Text(L("إضافة ساعات مكتبية", "Add office hours"))
                }
            }
            .buttonStyle(.plain)
        } else {
            EditChip {
                // على الشاشة الضيّقة سطران: اليوم، ثمّ الوقتان
                if hSize == .compact {
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(spacing: 6) { lead(i, xs.count, ink); day(i, xs); Spacer(minLength: 0); drop(i) }
                        HStack(spacing: 6) { times(i, ink) }.frame(height: 32)
                    }
                    .fixedSize(horizontal: true, vertical: false)
                } else {
                    lead(i, xs.count, ink)
                    day(i, xs)
                    times(i, ink)
                    drop(i)
                }
            }
        }
    }

    @ViewBuilder private func lead(_ i: Int, _ n: Int, _ ink: EditInk) -> some View {
        IconTap(symbol: "plus", color: ink.gold, size: 13, label: L("موعد جديد", "New slot"), act: add)
        if n > 1 {
            Arrows(up: i > 0, down: i < n - 1) { d in at = min(n - 1, max(0, i - Int(d))) }
            Text(verbatim: "\(i + 1)/\(n)").font(.postText(size: 11, weight: .heavy)).foregroundStyle(ink.gold)
                .environment(\.layoutDirection, .leftToRight)
        }
    }

    private func day(_ i: Int, _ xs: [JSONValue]) -> some View {
        let names = L10n.current == .ar ? OfficeHour.daysAr : OfficeHour.daysEn
        let d = xs[safe: i]?["day"]?.int ?? 0
        return Menu {
            ForEach(Array(names.enumerated()), id: \.offset) { k, n in Button(n) { put(i, "day", .number(Double(k))) } }
        } label: {
            HStack(spacing: 4) {
                Text(names[safe: d] ?? "—")
                Image(systemName: "chevron.down").font(.system(size: 8, weight: .bold)).foregroundStyle(theme.ink.opacity(0.5))
            }
            .frame(height: 30).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder private func times(_ i: Int, _ ink: EditInk) -> some View {
        Text(L("من", "from")).foregroundStyle(ink.label)
        time(i, "from", ink)
        Text(L("إلى", "to")).foregroundStyle(ink.label)
        time(i, "to", ink)
    }

    private func drop(_ i: Int) -> some View {
        IconTap(symbol: "xmark", label: L("حذف الموعد", "Remove slot")) {
            var a = draft.list("hours")
            if a.indices.contains(i) { a.remove(at: i); draft.set("hours", .array(a)) }
            at = max(0, i - 1)
        }
    }

    private func time(_ i: Int, _ k: String, _ ink: EditInk) -> some View {
        let pm = part(i, k, "ap").wrappedValue == "pm"
        return HStack(spacing: 5) {
            HStack(spacing: 1) {
                digits(part(i, k, "h"), "--", L("الساعة", "Hour"))
                Text(verbatim: ":").foregroundStyle(ink.label)
                digits(part(i, k, "m"), "00", L("الدقيقة", "Minute"))
            }
            .environment(\.layoutDirection, .leftToRight)
            Button { part(i, k, "ap").wrappedValue = pm ? "am" : "pm" } label: {
                Text(pm ? L("م", "PM") : L("ص", "AM")).font(.postText(size: 12, weight: .heavy)).foregroundStyle(ink.gold)
                    .frame(minWidth: 22, minHeight: 30).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    private func digits(_ b: Binding<String>, _ hint: String, _ label: String) -> some View {
        TextField("", text: b, prompt: Text(verbatim: hint).foregroundStyle(theme.ink.opacity(0.35)))
            .textFieldStyle(.plain).keyboardType(.numbersAndPunctuation).submitLabel(.done).monospacedDigit()
            .multilineTextAlignment(.center).frame(width: 24, height: 30)
            .accessibilityLabel(label)
    }

    private func add() {
        var a = draft.list("hours")
        a.append(.object(["day": .number(0), "from": .string(""), "to": .string("")]))
        draft.set("hours", .array(a))
        at = a.count - 1
    }

    private func put(_ i: Int, _ k: String, _ v: JSONValue) {
        var a = draft.list("hours")
        guard a.indices.contains(i), var o = a[i].object else { return }
        o[k] = v
        a[i] = .object(o)
        draft.set("hours", .array(a))
    }

    /// الوقت كما يحفظه الموقع ‎{h, m, ap}‎ — وما كان نصًّا «13:30» يُحوَّل إليه
    private static func parts(_ v: JSONValue?) -> [String: JSONValue] {
        if let o = v?.object { return o }
        let p = (v?.string ?? "").split(separator: ":")
        guard p.count >= 2, let H = Int(p[0]) else { return ["h": .string(""), "m": .string(""), "ap": .string("am")] }
        return ["h": .string("\(H % 12 == 0 ? 12 : H % 12)"), "m": .string(String(p[1].prefix(2))), "ap": .string(H >= 12 ? "pm" : "am")]
    }

    private func part(_ i: Int, _ side: String, _ k: String) -> Binding<String> {
        Binding(get: { Self.parts(draft.list("hours")[safe: i]?[side])[k]?.string ?? "" }, set: { v in
            var o = Self.parts(draft.list("hours")[safe: i]?[side])
            if k == "ap" {
                o[k] = .string(v)
            } else {
                // أرقامٌ في حدّها، والعربيّة تُقرأ
                let s = String(v.compactMap { $0.wholeNumberValue }.map { String($0) }.joined().suffix(2))
                if let n = Int(s), n > (k == "h" ? 12 : 59) { return }
                o[k] = .string(s)
            }
            put(i, side, .object(o))
        })
    }
}

// MARK: - المصادر

private struct SourcesEdit: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    @Environment(\.horizontalSizeClass) private var hSize
    let draft: EditDraft
    let rich: RichController
    @State private var folder: String?
    @State private var importing = false
    @State private var linking = false
    @State private var link = ""
    @State private var renaming: String?
    @State private var newName = ""
    @State private var painting: String?
    @State private var busy = false
    @State private var error: String?
    @FocusState private var focus: Spot?
    private enum Spot: Hashable { case link, name }
    private static let limit = 3 * 1024 * 1024

    var body: some View {
        let data = SourcesData(.object(["tree": .array(draft.list("tree")), "files": draft.fields["files"] ?? .object([:])]), channel: draft.sec)
        VStack(alignment: .leading, spacing: 8) {
            drawer(data)
            if let error { Text(error).font(.plex(.caption)).foregroundStyle(Theme.danger) }
            TextField("", text: draft.bind("title", max: 60), prompt: Text(L("اكتب العنوان هنا", "Write the title here")).foregroundStyle(theme.ink.opacity(0.35)))
                .textFieldStyle(.plain).fieldAlignment()
                .font(.postText(size: 17, weight: .bold)).foregroundStyle(theme.ink)
                .frame(height: 34)
            DraftText(draft: draft, rich: rich, html: "html", hint: L("اكتب الوصف هنا", "Write the description here"))
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.item], allowsMultipleSelection: true) { r in
            if case .success(let urls) = r { take(urls) }
        }
    }

    private var cap: (bg: Color, line: Color, tx: Color, mut: Color) {
        theme.isDark
            ? (Color(hex: 0x142a2f), Color(red: 127/255, green: 179/255, blue: 187/255).opacity(0.2), Color(hex: 0xe3ecee), Color(hex: 0x8ea2a6))
            : (.white, Color(red: 44/255, green: 94/255, blue: 101/255).opacity(0.22), Color(hex: 0x14233f), Color(hex: 0x6b7a86))
    }

    private func drawer(_ data: SourcesData) -> some View {
        let c = cap
        let inside: SourceNode? = folder.flatMap { SourceNode.find($0, in: data.tree) }
        let list = inside?.children ?? data.tree
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Text(L("المصادر", "Sources")).font(.postText(size: 13.5, weight: .bold)).foregroundStyle(c.tx)
                addMenu(root: inside == nil, c.tx)
                if busy { ProgressView().controlSize(.small) }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 15).frame(height: 44)
            .background(Color.black.opacity(theme.isDark ? 0.18 : 0.04))
            if let inside, case .folder(_, let name, _, _, _) = inside {
                HStack(spacing: 6) {
                    Button { withAnimation(Motion.morph) { folder = nil } } label: {
                        Text(L("المصادر", "Sources")).foregroundStyle(c.mut).frame(height: 34).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    Image(systemName: "chevron.forward").font(.system(size: 9, weight: .bold)).foregroundStyle(c.mut)
                    Text(name).foregroundStyle(c.tx).lineLimit(1)
                }
                .font(.postText(size: 12, weight: .semibold))
                .padding(.horizontal, 16)
            }
            if linking { linkRow(c.tx) }
            if list.isEmpty && !linking {
                VStack(spacing: 6) {
                    Image(systemName: "tray").font(.system(size: 22, weight: .light)).foregroundStyle(c.mut.opacity(0.6))
                    Text(L("هنا تظهر المصادر، يمكنك إضافتها من + بالأعلى", "Sources appear here — add them from + above"))
                        .font(.postText(size: 12, weight: .medium)).foregroundStyle(c.mut).multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity).padding(.horizontal, 16).padding(.vertical, 16)
            } else if !list.isEmpty {
                VStack(spacing: 1) { ForEach(list) { n in row(n, c.tx, c.mut) } }.padding(6)
            }
        }
        .frame(maxWidth: 380, alignment: .leading)
        .background(c.bg)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(c.line, lineWidth: 1).allowsHitTesting(false))
    }

    private func addMenu(root: Bool, _ tx: Color) -> some View {
        Menu {
            Button { importing = true } label: { Label(L("رفع ملفّات", "Upload files"), systemImage: "arrow.up.doc") }
            if root {
                Button {
                    draft.addFolder(L("مجلد جديد", "New folder"))
                    if let id = draft.list("tree").first?["id"]?.string { rename(id, L("مجلد جديد", "New folder")) }
                } label: { Label(L("مجلد جديد", "New folder"), systemImage: "folder.badge.plus") }
            }
            Button { linking = true; link = ""; later(.link) } label: { Label(L("إضافة رابط", "Add a link"), systemImage: "link") }
        } label: {
            Image(systemName: "plus").font(.system(size: 11, weight: .heavy)).foregroundStyle(tx)
                .frame(width: 24, height: 24).overlay(Circle().strokeBorder(tx.opacity(0.25), lineWidth: 1))
                .padding(6).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(L("إضافة مصدر", "Add a source"))
    }

    private func later(_ s: Spot) { DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { focus = s } }

    private func linkRow(_ tx: Color) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "link").font(.system(size: 12, weight: .semibold)).foregroundStyle(tx.opacity(0.6))
            TextField("", text: $link, prompt: Text(verbatim: "https://…").foregroundStyle(tx.opacity(0.35)))
                .textFieldStyle(.plain).keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                .submitLabel(.done).focused($focus, equals: .link).onSubmit(addLink)
                .font(.postText(size: 13, weight: .semibold)).foregroundStyle(tx)
                .environment(\.layoutDirection, .leftToRight)
            IconTap(symbol: "checkmark", color: EditInk(dark: theme.isDark, ink: theme.ink).gold, label: L("إضافة", "Add"), act: addLink)
            IconTap(symbol: "xmark", label: L("إلغاء", "Cancel")) { linking = false }
        }
        .padding(.horizontal, 16).frame(height: 42)
    }

    /// كالموقع: يُكمَل ‎https://‎، ويُسمّى باسم موقعه ومساره، ومقطعُ يوتيوب باسمه
    private func addLink() {
        var s = link.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { linking = false; return }
        if s.range(of: "^[a-z][a-z0-9+.-]*://", options: [.regularExpression, .caseInsensitive]) == nil { s = "https://" + s }
        guard let u = URL(string: s), let host = u.host(), host.contains("."), ["http", "https"].contains(u.scheme?.lowercased() ?? "") else {
            error = L("الرابط غير صحيح", "That link isn't valid")
            return
        }
        error = nil
        var name = host.replacingOccurrences(of: "www.", with: "")
        if name.contains("youtube.") || name == "youtu.be" { name = L("فيديو يوتيوب", "YouTube video") }
        else if u.path().count > 1 { name += u.path(percentEncoded: false) }
        draft.addFile(["name": .string(String(name.prefix(60))), "v": .string(s), "k": .string("link")], in: folder)
        linking = false
    }

    private func rename(_ id: String, _ name: String) { newName = name; renaming = id; later(.name) }

    private func row(_ n: SourceNode, _ tx: Color, _ mut: Color) -> some View {
        var name = "", side = ""
        switch n {
        case .folder(_, let t, _, _, _): name = t; side = n.fileCount == 0 ? L("فارغ", "Empty") : "\(n.fileCount)"
        case .file(let f): name = f.name; side = f.isLink ? "" : f.sizeText
        }
        return HStack(spacing: 6) {
            nodeMenu(n, name)
            if renaming == n.id {
                TextField("", text: $newName)
                    .textFieldStyle(.plain).fieldAlignment().submitLabel(.done).focused($focus, equals: .name)
                    .font(.postText(size: 13, weight: .bold)).foregroundStyle(tx)
                    .onSubmit { commit(n) }
                IconTap(symbol: "checkmark", color: EditInk(dark: theme.isDark, ink: theme.ink).gold, label: L("تم", "Done")) { commit(n) }
            } else {
                HStack(spacing: 6) {
                    Text(name).font(.postText(size: 13, weight: .bold)).foregroundStyle(tx).lineLimit(1).truncationMode(.middle)
                    Spacer(minLength: 4)
                    Text(side).font(.postText(size: 11.5, weight: .medium)).foregroundStyle(mut).fixedSize()
                    if n.isFolder { Image(systemName: "chevron.forward").font(.system(size: 9, weight: .bold)).foregroundStyle(mut) }
                }
                .frame(height: 40).contentShape(Rectangle())
                .onTapGesture { if n.isFolder { withAnimation(Motion.morph) { folder = n.id } } }
            }
        }
        .padding(.horizontal, 6).frame(height: 40)
        .popover(isPresented: Binding(get: { painting == n.id }, set: { if !$0 { painting = nil } })) {
            FolderPaint { c, e in draft.paint(n.id, color: c, emoji: e); painting = nil }
                .presentationCompactAdaptation(.popover)
        }
    }

    private func commit(_ n: SourceNode) {
        let s = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !s.isEmpty { draft.rename(n, to: s) }
        renaming = nil
    }

    /// ضغطُ الأيقونة يفتح قائمتها كالموقع
    private func nodeMenu(_ n: SourceNode, _ name: String) -> some View {
        Menu {
            Button { rename(n.id, name) } label: { Label(n.isFolder ? L("تعديل اسم المجلد", "Rename folder") : L("تعديل الاسم", "Rename"), systemImage: "pencil") }
            if n.isFolder {
                Button { DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { painting = n.id } } label: { Label(L("أيقونة المجلد", "Folder icon"), systemImage: "paintpalette") }
            }
            Menu {
                Button(role: .destructive) { withAnimation(Motion.morph) { draft.remove(n) } } label: { Label(L("تأكيد الحذف", "Confirm delete"), systemImage: "trash") }
            } label: { Label(n.isFolder ? L("حذف المجلد", "Delete folder") : L("حذف", "Delete"), systemImage: "trash") }
        } label: {
            SourceGlyph(node: n).frame(width: 32, height: 38).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(L("خيارات ", "Options for ") + name)
    }

    /// الصور تُرفع إلى المستودع، وغيرُها يُحفظ في المساهمة نفسها كالموقع (حتّى ٣ م.ب)
    private func take(_ urls: [URL]) {
        busy = true
        error = nil
        let into = folder
        Task {
            defer { busy = false }
            for u in urls {
                let read = await Task.detached(priority: .userInitiated) { () -> (Data, String)? in
                    let ok = u.startAccessingSecurityScopedResource()
                    defer { if ok { u.stopAccessingSecurityScopedResource() } }
                    let size = (try? u.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
                    guard size <= 40 * 1024 * 1024, let d = try? Data(contentsOf: u) else { return nil }
                    return (d, UTType(filenameExtension: u.pathExtension)?.preferredMIMEType ?? "application/octet-stream")
                }.value
                guard let (d, mime) = read else { error = L("تعذّر فتح «\(u.lastPathComponent)»", "Couldn't open “\(u.lastPathComponent)”"); continue }
                var file: [String: JSONValue] = ["name": .string(u.lastPathComponent), "sz": .number(Double(d.count))]
                if mime.hasPrefix("image/"), mime != "image/svg+xml", mime != "image/gif" {
                    do {
                        guard let v = try await EditUpload.image(d, side: 2000, model.session) else { throw CocoaError(.fileReadCorruptFile) }
                        file["v"] = .string(v)
                    } catch { self.error = L("تعذّر رفع «\(u.lastPathComponent)»", "Couldn't upload “\(u.lastPathComponent)”"); continue }
                } else {
                    guard d.count <= Self.limit else { error = L("«\(u.lastPathComponent)» أكبر من 3 م.ب", "“\(u.lastPathComponent)” is over 3 MB"); continue }
                    file["v"] = .string("data:\(mime);base64," + d.base64EncodedString())
                }
                draft.addFile(file, in: into)
            }
        }
    }
}

/// «أيقونة المجلد»: لونٌ أو إيموجي
struct FolderPaint: View {
    let pick: (Int?, String?) -> Void
    private let cols = Array(repeating: GridItem(.fixed(36), spacing: 4), count: 5)
    var body: some View {
        VStack(spacing: 10) {
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(36), spacing: 4), count: 4), spacing: 4) {
                ForEach(Array(SourcesData.folderColors.enumerated()), id: \.offset) { i, c in
                    Button { pick(i, nil) } label: { FolderShape(color: Color(hex: c)).frame(width: 28, height: 28).frame(width: 36, height: 36) }
                        .buttonStyle(.plain)
                        .accessibilityLabel(L("لون \(i + 1)", "Color \(i + 1)"))
                }
            }
            Divider()
            LazyVGrid(columns: cols, spacing: 4) {
                ForEach(FolderEmoji.choices, id: \.slug) { e in
                    Button { pick(nil, e.slug) } label: { Text(verbatim: e.char).font(.system(size: 22)).frame(width: 36, height: 36) }
                        .buttonStyle(.plain)
                }
            }
        }
        .padding(14)
        .frame(width: 230)
    }
}
