import SwiftUI

/// قائمةُ المجلد كما في الكمبيوتر: اسمُه · أيقونتُه · زمنُ مفاهيمه (في الملخّص) · حذفُه بضغطتين
struct FolderMenu: View {
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    let folder: PackNode.Folder
    let area: PackArea
    let draft: MaydanDraft

    private enum Page { case main, look, time }
    @State private var page: Page = .main
    @State private var sure = false
    @State private var faces = false
    @State private var query = ""

    /// ما في المسوّدة الآن: فاللونُ المختار يُرى في مكانه
    private var now: PackNode.Folder {
        if case .folder(let f)? = draft.node(folder.id, area).flatMap(PackNode.parseOne) { return f }
        return folder
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            switch page {
            case .main: main
            case .look: look
            case .time: time
            }
        }
        .padding(8)
        .frame(width: page == .look ? 292 : 262)
        .background(theme.surface)
        .animation(.smooth(duration: 0.22), value: page)
        .onAppear { faces = now.emoji != nil }
    }

    private var main: some View {
        VStack(alignment: .leading, spacing: 0) {
            row("e-pen", L("تعديل اسم المجلد", "Rename folder")) {
                dismiss()
                draft.state.focus = area
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { draft.state.naming = folder.id }
            }
            row("e-pal", L("أيقونة المجلد", "Folder icon"), more: true, dot: Theme.folder(now)) { page = .look }
            if area == .summary { row("q-time", L("زمن مفاهيم المجلد", "Folder concepts time"), more: true) { page = .time } }
            Rectangle().fill(theme.pack.line).frame(height: 1).padding(.vertical, 5).padding(.horizontal, 6)
            Button {
                if sure { dismiss(); withAnimation(Motion.morph) { draft.remove([folder.id], area) } } else { withAnimation(Motion.micro) { sure = true } }
            } label: {
                line("trash", sure ? L("اضغط ثانية للتأكيد", "Press again to confirm") : L("حذف المجلد", "Delete folder"), Theme.danger)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.danger.opacity(sure ? 0.14 : 0)))
            }
            .buttonStyle(.plain)
        }
    }

    private func line(_ g: String, _ t: String, _ c: Color) -> some View {
        HStack(spacing: 11) {
            GlyphIcon(g, size: 17).frame(width: 20)
            Text(t).font(.postText(size: 13.5, weight: .bold)).lineLimit(1)
            Spacer(minLength: 0)
        }
        .foregroundStyle(c)
        .padding(.horizontal, 10).frame(height: 42).contentShape(Rectangle())
    }

    private func row(_ g: String, _ t: String, more: Bool = false, dot: Color? = nil, _ act: @escaping () -> Void) -> some View {
        Button(action: act) {
            HStack(spacing: 8) {
                line(g, t, theme.pack.name)
                if let dot { RoundedRectangle(cornerRadius: 4, style: .continuous).fill(dot).frame(width: 14, height: 14) }
                if more { Image(systemName: "chevron.forward").font(.system(size: 11, weight: .bold)).foregroundStyle(theme.pack.soft).padding(.trailing, 10) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func head(_ t: String) -> some View {
        HStack(spacing: 6) {
            Button { page = .main } label: {
                Image(systemName: "chevron.backward").font(.system(size: 13, weight: .bold)).foregroundStyle(theme.pack.soft).frame(width: 34, height: 36).contentShape(Rectangle())
            }
            .buttonStyle(.plain).accessibilityLabel(L("رجوع", "Back"))
            Text(t).font(.postText(size: 14, weight: .bold)).foregroundStyle(theme.pack.name)
            Spacer(minLength: 0)
        }
    }

    private var look: some View {
        let f = now
        return VStack(spacing: 10) {
            head(L("أيقونة المجلد", "Folder icon"))
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(32), spacing: 3), count: 8), spacing: 3) {
                ForEach(Array(SourcesData.folderColors.enumerated()), id: \.offset) { i, c in
                    let on = Theme.folderHex(f) == c
                    Button { draft.paint(folder.id, area, color: i, emoji: nil) } label: {
                        Circle().fill(Color(hex: c)).frame(width: 22, height: 22)
                            .overlay { if on { Circle().inset(by: -3).stroke(Color(hex: c), lineWidth: 2) } }
                            .frame(width: 32, height: 32).contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(L("لون \(i + 1)", "Color \(i + 1)"))
                }
            }
            PopSegment(options: [(false, L("مجلد", "Folder")), (true, L("إيموجي", "Emoji"))], value: faces) { faces = $0 }
            if faces { emoji } else {
                Button { draft.paint(folder.id, area, color: f.colorIndex ?? SourcesData.folderColors.firstIndex(of: Theme.folderHex(f)) ?? 0, emoji: nil) } label: {
                    HStack(spacing: 10) {
                        FolderMark(color: Theme.folder(f), size: 34)
                        Text(f.name).font(.display(size: 15, weight: .bold)).foregroundStyle(theme.pack.name).lineLimit(1)
                    }
                    .frame(maxWidth: .infinity).frame(height: 64)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(theme.pack.line.opacity(0.35)))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.bottom, 4)
    }

    private var emoji: some View {
        let found = FolderEmoji.search(query)
        let xs = query.isEmpty ? FolderEmoji.choices : found
        return VStack(spacing: 8) {
            HStack(spacing: 7) {
                Image(systemName: "magnifyingglass").font(.system(size: 12, weight: .semibold)).foregroundStyle(theme.pack.soft)
                TextField("", text: $query, prompt: Text(L("ابحث بالإنجليزية أو اكتب الإيموجي", "Search, or type an emoji")).foregroundStyle(theme.pack.soft.opacity(0.7)))
                    .font(.postText(size: 13, weight: .medium)).textFieldStyle(.plain).autocorrectionDisabled().textInputAutocapitalization(.never).fieldAlignment()
            }
            .padding(.horizontal, 10).frame(height: 36)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(theme.pack.line.opacity(0.45)))
            ScrollView(.vertical, showsIndicators: false) {
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(40), spacing: 4), count: 6), spacing: 4) {
                    ForEach(xs, id: \.slug) { e in
                        Button { draft.paint(folder.id, area, color: nil, emoji: e.slug) } label: {
                            Text(verbatim: e.char).font(.system(size: 24)).frame(width: 40, height: 38)
                                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(now.emoji == e.slug ? theme.pack.gold.opacity(0.3) : .clear))
                        }
                        .buttonStyle(.plain)
                    }
                }
                if xs.isEmpty { Text(L("لا نتائج", "No results")).font(.postText(size: 13, weight: .medium)).foregroundStyle(theme.pack.soft).padding(.top, 20) }
            }
            .frame(height: 170)
        }
    }

    // MARK: الزمن

    private var time: some View {
        let f = now
        let mode = f.timeMode ?? "fill"
        let v = f.timeValue ?? 60
        let modes: [(String, String)] = [("own", L("زمن كل مفهوم كما حدد", "Each concept as set")), ("fill", L("زمن كل مفهوم، ويكمل الفارغ", "Each concept, fill the empty")),
                                         ("each", L("زمن موحد لكل المفاهيم", "One time for all concepts"))]
        return VStack(alignment: .leading, spacing: 2) {
            head(L("زمن مفاهيم المجلد", "Folder concepts time"))
            ForEach(modes, id: \.0) { k in
                let on = mode == k.0
                Button { draft.pace(folder.id, mode: k.0, seconds: v) } label: {
                    HStack(spacing: 10) {
                        Circle().strokeBorder(on ? theme.pack.gold : theme.pack.soft.opacity(0.6), lineWidth: on ? 5.5 : 1.5).frame(width: 17, height: 17)
                        Text(k.1).font(.postText(size: 13, weight: .semibold)).foregroundStyle(theme.pack.name)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 10).frame(height: 40).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                if on && k.0 != "own" {
                    HStack(spacing: 8) {
                        Text(k.0 == "each" ? L("لكل مفهوم", "Per concept") : L("للمفهوم الفارغ", "Per empty concept")).font(.postText(size: 12, weight: .medium)).foregroundStyle(theme.pack.soft)
                        Spacer(minLength: 0)
                        step("plus") { draft.pace(folder.id, mode: k.0, seconds: min(5999, v + 10)) }
                        Text(verbatim: "\(Int(v)) \(L("ث", "s"))").font(.postText(size: 13.5, weight: .bold)).monospacedDigit().foregroundStyle(theme.pack.name).frame(minWidth: 46)
                        step("minus") { draft.pace(folder.id, mode: k.0, seconds: max(10, v - 10)) }
                    }
                    .padding(.leading, 37).padding(.trailing, 8).padding(.bottom, 6)
                }
            }
        }
    }

    private func step(_ s: String, _ act: @escaping () -> Void) -> some View {
        Button(action: act) {
            Image(systemName: s).font(.system(size: 11, weight: .bold)).foregroundStyle(theme.pack.name)
                .frame(width: 32, height: 32).background(Circle().fill(theme.pack.line.opacity(0.7))).contentShape(Circle())
        }
        .buttonStyle(PressScale()).buttonRepeatBehavior(.enabled)
        .accessibilityLabel(s == "plus" ? L("زيادة", "Increase") : L("إنقاص", "Decrease"))
    }
}
