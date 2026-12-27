import SwiftUI
import PhotosUI

// رأسُ المساهمة وهي تُكتب، كما في الكمبيوتر: غلافٌ يُختار، وعنوانٌ يُكتب في مكانه، وكبسولةُ سعر، و«إلغاء» و«تمّ» تحت الغلاف

/// شريطُ خياراتٍ في النوافذ الصغيرة: كبسولةٌ تضيء تحت المختار
struct PopSegment<T: Hashable>: View {
    @Environment(\.theme) private var theme
    let options: [(T, String)]
    let value: T
    let pick: (T) -> Void
    @Namespace private var ns
    var body: some View {
        HStack(spacing: 0) {
            ForEach(options, id: \.0) { o in
                let on = o.0 == value
                Button { withAnimation(Motion.micro) { pick(o.0) } } label: {
                    Text(o.1).font(.postText(size: 13, weight: .bold)).foregroundStyle(on ? theme.pack.name : theme.pack.soft)
                        .lineLimit(1).minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity).frame(height: 36)
                        .background { if on { Capsule().fill(theme.isDark ? Color.white.opacity(0.16) : .white).shadow(color: .black.opacity(0.12), radius: 3, y: 1).matchedGeometryEffect(id: "on", in: ns) } }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(4)
        .background(Capsule().fill(theme.isDark ? Color.white.opacity(0.06) : Color(hex: 0x14233f).opacity(0.06)))
    }
}

// MARK: - الغلاف

/// مكانُ الغلاف: فارغٌ يدعوك لتختار، أو الغلافُ وعلى أسفله «تغيير الغلاف»
struct EditCover: View {
    @Environment(\.theme) private var theme
    let draft: MaydanDraft
    let entry: MaydanEntry
    let width: CGFloat
    @State private var open = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: width * 0.107, style: .continuous)
        Button { open = true } label: {
            ZStack(alignment: .bottom) {
                if entry.pack.art == nil { empty(shape) } else {
                    PackCoverView(entry: entry, community: draft.community, width: width)
                    HStack(spacing: 5) {
                        GlyphIcon("e-image", size: 14)
                        Text(L("تغيير الغلاف", "Change cover")).font(.postText(size: 11.5, weight: .bold)).lineLimit(1)
                    }
                    .foregroundStyle(.white)
                    .frame(width: width, height: 27)
                    .background(Color.black.opacity(0.5))
                }
            }
            .frame(width: width, height: width * 2 / 3)
            .clipShape(shape)
            .overlay { if entry.pack.art == nil { shape.inset(by: 1).stroke(theme.pack.gold.opacity(open ? 1 : 0.75), style: StrokeStyle(lineWidth: 1.8, dash: [6, 4.5])) } }
            .contentShape(shape)
        }
        .buttonStyle(PressScale())
        .accessibilityLabel(L("غلاف المساهمة", "Contribution cover"))
        .popover(isPresented: $open) {
            CoverPicker(draft: draft, state: draft.state).presentationCompactAdaptation(.popover)
        }
    }

    private func empty(_ shape: RoundedRectangle) -> some View {
        VStack(spacing: width * 0.05) {
            GlyphIcon("e-image", size: width * 0.17)
            Text(L("غلاف المساهمة", "Contribution cover")).font(.postText(size: width < 150 ? 12.5 : 14.5, weight: .bold)).lineLimit(1).minimumScaleFactor(0.7)
        }
        .foregroundStyle(theme.pack.gold)
        .frame(width: width, height: width * 2 / 3)
        .background(LinearGradient(colors: [theme.pack.gold.opacity(theme.isDark ? 0.1 : 0.12), theme.pack.gold.opacity(theme.isDark ? 0.15 : 0.2)], startPoint: .top, endPoint: .bottom))
    }
}

/// ثلاثةُ أبواب: اثنتا عشرة رسمةً بخمسة ألوان · صورةٌ من جهازك · شريحةٌ من غلاف كتاب المادة
struct CoverPicker: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    let draft: MaydanDraft
    let state: MaydanState

    private enum Tab { case shapes, photo, book }
    @State private var tab: Tab = .shapes
    @State private var color = "teal"
    @State private var photo: PhotosPickerItem?
    @State private var busy = false
    @State private var failed = false
    @State private var y = 50.0

    private static let colors: [(String, UInt32)] = [("teal", 0x2c5e65), ("navy", 0x14233f), ("gold", 0xa8842e), ("paper", 0xefe9dc), ("slate", 0x46626b)]

    var body: some View {
        VStack(spacing: 14) {
            PopSegment(options: [(Tab.shapes, L("أشكال", "Shapes")), (.photo, L("صورة", "Photo")), (.book, L("الكتاب", "Book"))], value: tab) { tab = $0 }
            switch tab {
            case .shapes: shapes
            case .photo: upload
            case .book: book
            }
        }
        .padding(12)
        .frame(width: 330)
        .background(theme.surface)
        .onAppear {
            switch state.entry.pack.art {
            case .scene(_, let c)?: color = c
            case .image?: tab = .photo
            case .book(let v)?: tab = .book; y = v ?? 50
            case nil: break
            }
        }
    }

    private var chosen: (Int, String)? { if case .scene(let n, let c)? = state.entry.pack.art { return (n, c) }; return nil }
    private var ring: Color { theme.isDark ? Color(hex: 0x8fc9c9) : Color(hex: 0x2c5e65) }

    private var shapes: some View {
        VStack(spacing: 12) {
            HStack(spacing: 10) {
                ForEach(Self.colors, id: \.0) { c in
                    Button {
                        color = c.0
                        // الشكلُ المختار يتبع اللون
                        if let k = chosen { draft.setCover(["k": .string("sc"), "n": .number(Double(k.0)), "c": .string(c.0)]) }
                    } label: {
                        Circle().fill(Color(hex: c.1)).frame(width: 24, height: 24)
                            .overlay(Circle().strokeBorder(Color.white.opacity(0.18), lineWidth: 1))
                            .overlay { if color == c.0 { Circle().inset(by: -3).stroke(ring, lineWidth: 2) } }
                            .frame(width: 34, height: 34).contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(c.0)
                }
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 6) {
                ForEach(1...12, id: \.self) { n in
                    let on = chosen?.0 == n && chosen?.1 == color
                    Button { draft.setCover(["k": .string("sc"), "n": .number(Double(n)), "c": .string(color)]) } label: {
                        PackScene(n: n, palette: color).aspectRatio(1.5, contentMode: .fit)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .overlay { if on { RoundedRectangle(cornerRadius: 9.5, style: .continuous).inset(by: -2).stroke(ring, lineWidth: 2) } }
                    }
                    .buttonStyle(PressScale())
                    .accessibilityLabel(L("شكل \(n)", "Shape \(n)"))
                }
            }
        }
    }

    private var upload: some View {
        VStack(spacing: 8) {
            PhotosPicker(selection: $photo, matching: .images) {
                ZStack {
                    if case .image(let s)? = state.entry.pack.art {
                        RemoteImage(url: APIClient.assetURL(s)) { Color.clear }.frame(width: 306, height: 204).clipped()
                        Color.black.opacity(0.4)
                    }
                    VStack(spacing: 10) {
                        if busy { ProgressView() } else { GlyphIcon("e-image", size: 30) }
                        Text(L("اختر صورة من جهازك", "Choose a photo")).font(.postText(size: 13.5, weight: .bold))
                    }
                    .foregroundStyle(isPhoto ? .white : theme.pack.gold)
                }
                .frame(width: 306, height: 204)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(theme.pack.gold.opacity(isPhoto ? 0 : 0.6), style: StrokeStyle(lineWidth: 1.5, dash: [6, 4.5])))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(busy)
            if failed { Text(L("تعذّر رفع الصورة", "Couldn't upload the photo")).font(.postText(size: 12, weight: .medium)).foregroundStyle(Theme.danger) }
        }
        .onChange(of: photo) { _, item in
            guard let item else { return }
            busy = true; failed = false
            Task {
                defer { busy = false; photo = nil }
                guard let d = try? await item.loadTransferable(type: Data.self), let s = try? await EditUpload.image(d, side: 640, model.session) else { failed = true; return }
                draft.setCover(["k": .string("img")], image: s)
            }
        }
    }

    private var isPhoto: Bool { if case .image? = state.entry.pack.art { return true }; return false }
    private var isBook: Bool { if case .book? = state.entry.pack.art { return true }; return false }

    @ViewBuilder private var book: some View {
        if let u = model.catalog(draft.community).coverURL(draft.code) {
            HStack(alignment: .top, spacing: 14) {
                BookCrop(url: u, width: 130, y: y, on: isBook) { v, done in
                    y = v
                    if done { draft.setCover(["k": .string("book"), "y": .number(v.rounded())]) }
                }
                VStack(alignment: .leading, spacing: 12) {
                    Text(L("اسحب الإطار على غلاف الكتاب لتختار الجزء اللي يطلع في غلاف مساهمتك.", "Drag the frame over the book cover to choose the part that shows on yours."))
                        .font(.postText(size: 12.5, weight: .medium)).foregroundStyle(theme.pack.soft).lineSpacing(3)
                        .fixedSize(horizontal: false, vertical: true)
                    if !isBook {
                        Button { draft.setCover(["k": .string("book"), "y": .number(y.rounded())]) } label: {
                            Text(L("استخدم غلاف الكتاب", "Use the book cover")).font(.postText(size: 12.5, weight: .bold)).foregroundStyle(theme.pack.gold)
                                .padding(.horizontal, 12).frame(height: 34).background(Capsule().fill(theme.pack.gold.opacity(0.15))).contentShape(Capsule())
                        }
                        .buttonStyle(PressScale())
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        } else {
            Text(L("ما لهذه المادة غلاف كتاب.", "This course has no book cover.")).font(.postText(size: 13, weight: .medium)).foregroundStyle(theme.pack.soft).padding(.vertical, 26)
        }
    }
}

/// نافذةٌ بنسبة الغلاف تُسحب على كتاب المادة صعودًا ونزولًا
private struct BookCrop: View {
    @Environment(\.theme) private var theme
    let url: URL
    let width: CGFloat
    let y: Double
    let on: Bool
    /// (الموضع، انتهى السحب)
    let move: (Double, Bool) -> Void
    @State private var tall: CGFloat = 0

    var body: some View {
        let h = width * 2 / 3
        let room = max(0, tall - h)
        let top = room * CGFloat(y / 100)
        RemoteImage(url: url, contentMode: .fit) { Rectangle().fill(theme.pack.line).frame(height: width * 1.35) }
            .frame(width: width)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { tall = $0 }
            .overlay(alignment: .top) {
                VStack(spacing: 0) {
                    Color.black.opacity(0.5).frame(height: top)
                    Rectangle().fill(.clear).frame(height: min(h, max(1, tall)))
                        .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(on ? theme.pack.gold : .white, lineWidth: 2.5))
                    Color.black.opacity(0.5).frame(height: max(0, room - top))
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .contentShape(Rectangle())
            .highPriorityGesture(DragGesture(minimumDistance: 0)
                .onChanged { v in move(at(v.location.y, h, room), false) }
                .onEnded { v in move(at(v.location.y, h, room), true) })
            .accessibilityElement()
            .accessibilityLabel(L("موضع غلاف الكتاب", "Book cover position"))
            .accessibilityValue("\(Int(y))%")
            .accessibilityAdjustableAction { d in move(min(100, max(0, y + (d == .increment ? 10 : -10))), true) }
    }

    private func at(_ p: CGFloat, _ h: CGFloat, _ room: CGFloat) -> Double {
        guard room > 0 else { return 50 }
        return Double(min(1, max(0, (p - h / 2) / room))) * 100
    }
}

// MARK: - العنوان

struct EditTitle: View {
    @Environment(\.theme) private var theme
    let draft: MaydanDraft
    let size: CGFloat
    @FocusState private var typing: Bool
    var body: some View {
        TextField("", text: Binding(get: { draft.title.wrappedValue }, set: { v in
            // سطرٌ واحد في المعنى ولو التفّ في الرسم: «عودة» تُنهي
            if v.contains(where: \.isNewline) { typing = false }
            draft.title.wrappedValue = v.filter { !$0.isNewline }
        }), prompt: Text(L("العنوان", "Title")).foregroundStyle(theme.pack.soft.opacity(0.8)), axis: .vertical)
            .font(.postText(size: size, weight: .bold)).foregroundStyle(theme.pack.name)
            .textFieldStyle(.plain).lineLimit(1...2).submitLabel(.done).autocorrectionDisabled()
            .focused($typing)
            .fieldAlignment()
            .frame(minHeight: 25, alignment: .top)
            .accessibilityLabel(L("العنوان", "Title"))
    }
}

// MARK: - السعر

/// السعرُ كما يكتبه الموقع: مجانيّة · سعرٌ واحد · أو بمجلداتها، ومنها ما يُهدى معاينة
struct SaleEdit {
    enum Mode: String, CaseIterable { case free, one, per }
    struct Section: Identifiable { let id: String; let area: PackArea; let nodes: [PackNode] }
    var mode: Mode = .free
    var total = 0.0
    var prices: [String: Double] = [:]
    var gifts: Set<String> = []

    init(_ sale: JSONValue?) {
        guard let s = sale, let p = s["price"]?.double, p > 0 else { return }
        if let fp = s["fp"]?.object { mode = .per; for (k, v) in fp { prices[k] = v.double ?? 0 } } else { mode = .one; total = p }
        gifts = Set((s["pv"]?.array ?? []).compactMap(\.string))
    }

    static func sections(_ p: PackData) -> [Section] {
        (p.videos.isEmpty ? [] : [Section(id: "path", area: .videos, nodes: p.videos)])
            + [Section(id: "mid", area: .summary, nodes: p.summary), Section(id: "bank", area: .bank, nodes: p.bank)]
    }

    func under(_ ns: [PackNode]) -> Double {
        ns.reduce(0.0) { t, n in
            guard n.isFolder, !gifts.contains(n.id) else { return t }
            let v = prices[n.id] ?? 0
            return t + (v > 0 ? v : under(n.children))
        }
    }
    func sum(_ s: Section) -> Double { let w = prices["@" + s.id] ?? 0; return w > 0 ? w : under(s.nodes) }

    func json(_ secs: [Section]) -> JSONValue? {
        switch mode {
        case .free: return nil
        case .one:
            let v = max(0, total.rounded())
            return v == 0 ? nil : .object(["m": .string("lock"), "price": .number(v)])
        case .per:
            var fp: [String: JSONValue] = [:]
            var pv: [JSONValue] = []
            var sum = 0.0
            func walk(_ ns: [PackNode], _ inside: Bool) {
                for n in ns where n.isFolder {
                    let gift = !inside && gifts.contains(n.id)
                    let v = gift ? 0 : (prices[n.id] ?? 0).rounded()
                    if gift { pv.append(.string(n.id)) } else if !inside && v > 0 { fp[n.id] = .number(v); sum += v }
                    walk(n.children, inside || v > 0 || gift)
                }
            }
            for s in secs {
                let w = (prices["@" + s.id] ?? 0).rounded()
                if w > 0 { fp["@" + s.id] = .number(w); sum += w } else { walk(s.nodes, false) }
            }
            guard sum > 0 else { return nil }
            var o: [String: JSONValue] = ["m": .string(pv.isEmpty ? "lock" : "part"), "price": .number(sum), "fp": .object(fp)]
            if !pv.isEmpty { o["pv"] = .array(pv) }
            return .object(o)
        }
    }
}

/// كبسولةٌ ذهبيّة بالسعر، ضغطُها يفتح خياراته
struct PriceChip: View {
    @Environment(\.theme) private var theme
    let draft: MaydanDraft
    let entry: MaydanEntry
    @State private var open = false
    var body: some View {
        let gold = theme.pack.gold
        Button { open = true } label: {
            HStack(spacing: 7) {
                Image(systemName: "chevron.down").font(.system(size: 9.5, weight: .heavy)).rotationEffect(.degrees(open ? 180 : 0))
                if let p = entry.pack.price, p > 0 {
                    HStack(spacing: 4) {
                        Text(verbatim: "\(Int(p.rounded()))").font(.postText(size: 13.5, weight: .bold)).monospacedDigit()
                        RiyalMark().fill(gold).frame(width: 11, height: 12).environment(\.layoutDirection, .leftToRight)
                    }
                } else { Text(L("مجانية", "Free")).font(.postText(size: 13, weight: .bold)) }
                GlyphIcon("e-tag", size: 14.5)
            }
            .foregroundStyle(gold)
            .padding(.horizontal, 12).frame(height: 29)
            .background(Capsule().fill(gold.opacity(theme.isDark ? 0.08 : 0.1)))
            .overlay(Capsule().strokeBorder(gold.opacity(0.65), lineWidth: 1.2))
            .contentShape(Rectangle().inset(by: -6))
        }
        .buttonStyle(PressScale())
        .animation(Motion.micro, value: open)
        .accessibilityLabel(L("سعر المساهمة", "Contribution price"))
        .popover(isPresented: $open) {
            PricePicker(draft: draft, pack: entry.pack).presentationCompactAdaptation(.popover)
        }
    }
}

struct PricePicker: View {
    @Environment(\.theme) private var theme
    let draft: MaydanDraft
    let pack: PackData
    @State private var edit: SaleEdit
    @State private var open: Set<String> = []

    init(draft: MaydanDraft, pack: PackData) {
        self.draft = draft
        self.pack = pack
        _edit = State(initialValue: SaleEdit(draft.cards["sale"]))
    }

    private var sections: [SaleEdit.Section] { SaleEdit.sections(pack) }
    private func change(_ f: (inout SaleEdit) -> Void) {
        f(&edit)
        draft.set("sale", edit.json(sections), key: "sale")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            PopSegment(options: [(SaleEdit.Mode.free, L("مجانية", "Free")), (.one, L("سعر واحد", "One price")), (.per, L("بتحديد معين", "Specific"))], value: edit.mode) { m in change { $0.mode = m } }
            switch edit.mode {
            case .free:
                Text(L("يقرأها الجميع بلا مقابل", "Everyone reads it for free")).font(.postText(size: 13.5, weight: .semibold))
                    .foregroundStyle(theme.isDark ? Color(hex: 0x8fc9c9) : Color(hex: 0x2c5e65)).padding(.horizontal, 8).padding(.bottom, 6)
            case .one: one
            case .per: per
            }
        }
        .padding(12)
        .frame(width: 340)
        .background(theme.surface)
    }

    private var one: some View {
        HStack(spacing: 14) {
            step("plus", 5)
            PriceField(value: edit.total, big: true) { v in change { $0.total = v } }
            step("minus", -5)
        }
        .frame(maxWidth: .infinity).padding(.vertical, 6)
        .environment(\.layoutDirection, L10n.current.direction)
    }

    private func step(_ s: String, _ d: Double) -> some View {
        Button { change { $0.total = max(0, $0.total + d) } } label: {
            Image(systemName: s).font(.system(size: 15, weight: .bold)).foregroundStyle(theme.pack.name)
                .frame(width: 42, height: 42).background(Circle().fill(theme.pack.line.opacity(0.7))).contentShape(Circle())
        }
        .buttonStyle(PressScale()).buttonRepeatBehavior(.enabled)
        .accessibilityLabel(d > 0 ? "+5" : "−5")
    }

    private var per: some View {
        VStack(alignment: .leading, spacing: 10) {
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(sections) { s in
                        section(s)
                        if open.contains("@" + s.id) {
                            if s.nodes.contains(where: \.isFolder) { ForEach(rows(s)) { r in row(r) } }
                            else { Text(L("لا مجلدات بعد", "No folders yet")).font(.postText(size: 12.5, weight: .medium)).foregroundStyle(theme.pack.soft).padding(.leading, 30).padding(.vertical, 8) }
                        }
                    }
                }
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(maxHeight: 300)
            .fixedSize(horizontal: false, vertical: true)
            Rectangle().fill(theme.pack.line).frame(height: 1)
            HStack {
                Text(L("المجموع", "Total")).font(.postText(size: 13.5, weight: .bold)).foregroundStyle(theme.pack.soft)
                Spacer()
                amount(sections.reduce(0.0) { $0 + edit.sum($1) }, size: 16)
            }
            .padding(.horizontal, 6).padding(.bottom, 2)
        }
    }

    private func amount(_ v: Double, size: CGFloat) -> some View {
        HStack(spacing: 4) {
            Text(verbatim: "\(Int(v))").font(.postText(size: size, weight: .bold)).monospacedDigit()
            RiyalMark().fill(theme.pack.gold).frame(width: size * 0.8, height: size * 0.88).environment(\.layoutDirection, .leftToRight)
        }
        .foregroundStyle(theme.pack.gold)
    }

    private struct Row: Identifiable {
        let node: PackNode
        let depth: Int
        /// تحت مسعَّرٍ أو معاينة
        let inside: Bool
        let gift: Bool
        var id: String { node.id }
    }

    private func rows(_ s: SaleEdit.Section) -> [Row] {
        var out: [Row] = []
        func walk(_ ns: [PackNode], _ d: Int, _ inside: Bool, _ gift: Bool) {
            for n in ns where n.isFolder {
                out.append(Row(node: n, depth: d, inside: inside, gift: gift))
                let g = !inside && edit.gifts.contains(n.id), v = g ? 0 : edit.prices[n.id] ?? 0
                if open.contains(n.id) { walk(n.children, d + 1, inside || g || v > 0, gift || g) }
            }
        }
        walk(s.nodes, 1, (edit.prices["@" + s.id] ?? 0) > 0, false)
        return out
    }

    private func fold(_ id: String, _ has: Bool) -> some View {
        Button { withAnimation(.smooth(duration: 0.25)) { if open.contains(id) { open.remove(id) } else { open.insert(id) } } } label: {
            Image(systemName: "chevron.down").font(.system(size: 10, weight: .heavy)).foregroundStyle(theme.pack.tri.opacity(has ? 1 : 0))
                .rotationEffect(.degrees(open.contains(id) ? 0 : L10n.current == .ar ? 90 : -90))
                .frame(width: 24, height: 38).contentShape(Rectangle())
        }
        .buttonStyle(.plain).disabled(!has)
        .accessibilityLabel(L("طيّ أو بسط", "Fold or unfold"))
    }

    private func section(_ s: SaleEdit.Section) -> some View {
        HStack(spacing: 6) {
            fold("@" + s.id, true)
            SiteIcon(name: s.area.site, filled: true, size: 17).foregroundStyle(s.area.tone(theme.isDark)).frame(width: 22)
            Text(s.id == "path" ? L("مسار الشرح", "Explanation path") : s.area.name).font(.postText(size: 13.5, weight: .bold)).foregroundStyle(theme.pack.name).lineLimit(1)
            Spacer(minLength: 6)
            PriceField(value: edit.prices["@" + s.id] ?? 0, hint: edit.under(s.nodes)) { v in change { $0.prices["@" + s.id] = v } }
        }
        .frame(minHeight: 42)
    }

    private func row(_ r: Row) -> some View {
        let gift = !r.inside && edit.gifts.contains(r.id)
        return HStack(spacing: 6) {
            fold(r.id, r.node.children.contains(where: \.isFolder))
            FolderMark(color: Theme.folder(r.node), size: 16)
            VStack(alignment: .leading, spacing: 0) {
                Text(r.node.title).font(.postText(size: 12.5, weight: .semibold)).foregroundStyle(theme.pack.name).lineLimit(1)
                if gift { Text(L("معاينة مجانية", "Free preview")).font(.postText(size: 10, weight: .bold)).foregroundStyle(theme.isDark ? Color(hex: 0x8fc9c9) : Color(hex: 0x2c5e65)) }
            }
            Spacer(minLength: 6)
            if r.inside {
                Text(r.gift ? L("ضمن المعاينة", "In the preview") : L("ضمن السعر", "Included")).font(.postText(size: 11.5, weight: .medium)).foregroundStyle(theme.pack.soft)
            } else {
                PriceField(value: gift ? 0 : edit.prices[r.id] ?? 0) { v in change { $0.prices[r.id] = v } }.disabled(gift).opacity(gift ? 0.45 : 1)
                Button { change { if $0.gifts.contains(r.id) { $0.gifts.remove(r.id) } else { $0.gifts.insert(r.id) } } } label: {
                    VStack(spacing: 3) {
                        GlyphIcon(gift ? "gift" : "lock", size: 15)
                        HStack(spacing: 3) { ForEach([false, true], id: \.self) { d in Circle().frame(width: 3, height: 3).opacity(d == gift ? 1 : 0.3) } }
                    }
                    .foregroundStyle(gift ? (theme.isDark ? Color(hex: 0x8fc9c9) : Color(hex: 0x2c5e65)) : theme.pack.soft)
                    .frame(width: 32, height: 38).contentShape(Rectangle())
                }
                .buttonStyle(PressScale())
                .accessibilityLabel(gift ? L("معاينة مجانية", "Free preview") : L("مدفوع", "Paid"))
            }
        }
        .padding(.leading, CGFloat(r.depth) * 14)
        .frame(minHeight: 40)
    }
}

/// خانةُ سعر: أرقامٌ وحدَها ورمزُ الريال
private struct PriceField: View {
    @Environment(\.theme) private var theme
    let value: Double
    var hint: Double = 0
    var big = false
    let change: (Double) -> Void
    @State private var text = ""
    @FocusState private var typing: Bool
    var body: some View {
        HStack(spacing: 4) {
            TextField("", text: $text, prompt: Text(verbatim: "\(Int(hint))").foregroundStyle(theme.pack.soft.opacity(0.6)))
                .font(.postText(size: big ? 26 : 13.5, weight: .bold)).foregroundStyle(theme.pack.name).monospacedDigit()
                .keyboardType(.numberPad).multilineTextAlignment(.center).textFieldStyle(.plain)
                .focused($typing)
                .frame(width: big ? 96 : 42)
            RiyalMark().fill(theme.pack.gold).frame(width: big ? 19 : 11, height: big ? 21 : 12)
        }
        .environment(\.layoutDirection, .leftToRight)
        .padding(.horizontal, big ? 14 : 8).frame(height: big ? 52 : 32)
        .background(RoundedRectangle(cornerRadius: big ? 16 : 10, style: .continuous).fill(theme.isDark ? Color.white.opacity(0.07) : Color(hex: 0x14233f).opacity(0.05)))
        .overlay(RoundedRectangle(cornerRadius: big ? 16 : 10, style: .continuous).strokeBorder(typing ? theme.pack.gold : theme.pack.line, lineWidth: 1))
        .contentShape(Rectangle()).onTapGesture { typing = true }
        .onAppear { text = value > 0 ? "\(Int(value))" : "" }
        .onChange(of: value) { _, v in if Int(text) ?? 0 != Int(v) { text = v > 0 ? "\(Int(v))" : "" } }
        .onChange(of: text) { _, t in
            // أرقامٌ عربيّةٌ أو لاتينيّة سواء
            let d = String(t.compactMap { $0.wholeNumberValue.map(String.init) }.joined().prefix(6))
            if d != t { text = d; return }
            let v = Double(d) ?? 0
            if v != value { change(v) }
        }
        .accessibilityLabel(L("السعر", "Price"))
    }
}

// MARK: - «إلغاء» و«تمّ» والقفل

struct EditActions: View {
    @Environment(\.theme) private var theme
    let draft: MaydanDraft
    let store: CourseStore
    var body: some View {
        HStack(spacing: 6) {
            Button { draft.cancel() } label: {
                Text(L("إلغاء", "Cancel")).font(.postText(size: 13, weight: .bold)).foregroundStyle(theme.pack.soft)
                    .padding(.horizontal, 8).frame(height: 32).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Button { draft.finish(store) } label: {
                Group {
                    if draft.sending { ProgressView().controlSize(.small) }
                    else { Text(L("تمّ", "Done")).font(.postText(size: 13, weight: .bold)).foregroundStyle(theme.pack.gold) }
                }
                .padding(.horizontal, 16).frame(height: 28)
                .background(Capsule().fill(theme.pack.gold.opacity(0.16)))
                .contentShape(Rectangle().inset(by: -4))
            }
            .buttonStyle(PressScale())
            .disabled(!draft.canFinish || draft.sending)
            .opacity(draft.canFinish ? 1 : 0.4)
        }
        .fixedSize()
    }
}

/// حالُ المساهمة: قفلٌ أو رابطٌ أو كرة — ضغطُها يبدّلها
struct EditStatus: View {
    let draft: MaydanDraft
    var body: some View {
        Button {
            UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
            var t = Transaction(); t.disablesAnimations = true
            withTransaction(t) { draft.asking = .status }
        } label: {
            StatusGlyph(status: draft.status, size: 17).frame(width: 40, height: 40).contentShape(Rectangle())
        }
        .buttonStyle(PressScale())
        .accessibilityLabel(L("وضع المساهمة: ", "Status: ") + draft.status.title.now)
    }
}
