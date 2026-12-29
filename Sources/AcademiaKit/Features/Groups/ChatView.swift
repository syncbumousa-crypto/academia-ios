import SwiftUI

/// المحادثة: فقاعاتٌ ذيلُها عند صاحبها (‎.bb‎)، واليومُ سطرٌ في الوسط، والكتابةُ كبسولةٌ مكانَ الشريط. والجديدُ يُسحب كلَّ ٤ ثوانٍ
struct ChatView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    @Environment(\.horizontalSizeClass) private var hSize
    @Environment(\.page) private var page
    let community: Community
    let group: ChatGroup
    /// لوحٌ جنب القائمة (الآيباد): رأسُه فيه، لا في شريط التنقّل
    var panel = false
    /// زرُّ الرجوع في اللوح إذا لم تسع الشاشةُ القائمةَ معه
    var back: (() -> Void)?
    @State var messages: [ChatMessage] = []
    @State private var members: Int64?
    @State private var online: Int64?
    @State private var loaded = false
    @State private var text = ""
    @State private var replyTo: ChatMessage? = nil
    @State private var error: String? = nil

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 8) {
                    if messages.isEmpty && loaded {
                        Text(L("ابدأ المحادثة 👋", "Start the conversation 👋")).font(.postText(size: 15, weight: .medium)).foregroundStyle(theme.inkSoft).padding(40)
                    }
                    ForEach(Array(messages.enumerated()), id: \.element.id) { i, m in
                        let opens = i == 0 || !same(i, i - 1)
                        if i == 0 || !sameDay(i, i - 1) {
                            Text(dayLabel(m.date)).font(.postText(size: 12, weight: .medium)).foregroundStyle(theme.inkSoft).padding(.top, i == 0 ? 0 : 10).padding(.bottom, 4)
                        }
                        bubble(m, opens: opens, closes: i == messages.count - 1 || !same(i, i + 1)).id(m.id)
                    }
                }
                .padding(.horizontal, 14).padding(.top, 12).padding(.bottom, 10)
                .frame(maxWidth: 760).frame(maxWidth: .infinity)
            }
            .defaultScrollAnchor(.bottom)
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: messages.last?.id) { _, l in if let l { withAnimation { proxy.scrollTo(l, anchor: .bottom) } } }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { composer }
        .modifier(ChatDress(panel: panel, title: group.name, header: { header }, heading: { heading }))
        // بابٌ آخرُ فوقه الآن: لا يُسحب ولا يُعدّ مقروءًا
        .task(id: page.shown) {
            while page.shown, !Task.isCancelled {
                await poll()
                try? await Task.sleep(for: .seconds(4))
            }
        }
    }

    /// رأسُ اللوح: غلافُ المجموعة واسمُها وكم فيها
    private var header: some View {
        HStack(spacing: 12) {
            if let back {
                Button(action: back) { Image(systemName: "chevron.backward").font(.system(size: 16, weight: .semibold)).foregroundStyle(theme.ink).frame(width: 34, height: 44).contentShape(Rectangle()) }
                    .buttonStyle(.plain).accessibilityLabel(L("رجوع", "Back"))
            }
            ChatCover(community: community, group: group)
            VStack(alignment: .leading, spacing: 3) {
                Text(group.name).font(.display(size: 17, weight: .bold)).foregroundStyle(theme.ink)
                if let count { Text(count).font(.postText(size: 13, weight: .medium)).foregroundStyle(theme.inkSoft) }
            }
            .lineLimit(1)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16).frame(height: 78)
        .overlay(alignment: .bottom) { Rectangle().fill(theme.border.opacity(0.7)).frame(height: 1) }
        .accessibilityElement(children: .contain)
    }

    /// كم فيها، ومن المتّصلُ منهم
    private var count: String? {
        guard let n = members ?? group.n?.value, n > 0 else { return nil }
        let on = online ?? 0
        return L("\(n) عضو", "\(n) members") + (on > 0 ? L("، \(on) متصلين", ", \(on) online") : "")
    }

    /// (‎.tt‎) اسمُها، وتحته كم فيها
    private var heading: some View {
        VStack(spacing: 0) {
            Text(group.name).font(.postText(size: 15.5, weight: .bold)).foregroundStyle(theme.ink)
            if let count { Text(count).font(.postText(size: 11.5, weight: .medium)).foregroundStyle(theme.inkSoft) }
        }
        .lineLimit(1)
        .accessibilityElement(children: .combine)
    }

    // MARK: الفقاعات

    private func sameDay(_ i: Int, _ j: Int) -> Bool { Calendar.current.isDate(messages[i].date ?? .now, inSameDayAs: messages[j].date ?? .now) }
    /// قولٌ واحدٌ متّصل: صاحبُه واحدٌ ويومُه واحد
    private func same(_ i: Int, _ j: Int) -> Bool { messages[i].uid == messages[j].uid && sameDay(i, j) }

    private func bubble(_ m: ChatMessage, opens: Bool, closes: Bool) -> some View {
        let mine = m.uid == model.session.uid
        let shape = UnevenRoundedRectangle(topLeadingRadius: 18, bottomLeadingRadius: mine ? 18 : 4, bottomTrailingRadius: mine ? 4 : 18, topTrailingRadius: 18, style: .continuous)
        return HStack(alignment: .bottom, spacing: 8) {
            if mine { Spacer(minLength: 40) } else { face(m).opacity(closes ? 1 : 0) }
            VStack(alignment: .leading, spacing: 2) {
                if !mine && opens { Text(m.name ?? "").font(.postText(size: 12.5, weight: .bold)).foregroundStyle(hue(m.uid)).lineLimit(1) }
                if let rid = m.reply, let r = messages.first(where: { $0.id == rid }) { quote(r, mine) }
                if let url = m.imageURL {
                    RemoteImage(url: url) { Color.gray.opacity(0.2) }.frame(width: 220, height: 220).clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous)).padding(.vertical, 4)
                }
                HStack(alignment: .lastTextBaseline, spacing: 10) {
                    if m.deleted?.bool == true {
                        Text(L("حُذفت الرسالة", "Message deleted")).italic().font(.postText(size: 13.5, weight: .medium)).opacity(0.65)
                    } else if let t = m.txt, !t.isEmpty {
                        Text(t).font(.postText(size: 14.5, weight: .medium)).lineSpacing(3)
                    }
                    Text(ChatTime.clock(m.date)).font(.postText(size: 10.5, weight: .medium)).monospacedDigit().opacity(0.6).fixedSize()
                }
            }
            .foregroundStyle(mine ? Color.white : theme.ink)
            .padding(.horizontal, 14).padding(.vertical, 8)
            .background(shape.fill(mine ? theme.tint : ground))
            .contentShape(.contextMenuPreview, shape)
            .contextMenu {
                Button { replyTo = m } label: { Label(L("رد", "Reply"), systemImage: "arrowshape.turn.up.left") }
                if let t = m.txt, !t.isEmpty { Button { UIPasteboard.general.string = t } label: { Label(L("انسخ", "Copy"), systemImage: "doc.on.doc") } }
            }
            .frame(maxWidth: hSize == .compact ? 290 : 420, alignment: mine ? .trailing : .leading)
            if !mine { Spacer(minLength: 20) }
        }
        .accessibilityElement(children: .combine)
    }

    private var ground: Color { theme.isDark && community == .maslakh ? Color(hex: 0x1b2a30) : theme.ink.opacity(theme.isDark ? 0.1 : 0.07) }

    /// لكلّ واحدٍ لونُه: يُعرف من اسمه في المجموعة كلّها
    private func hue(_ uid: String?) -> Color {
        let i = (uid ?? "").unicodeScalars.reduce(0) { $0 &+ Int($1.value) } % 6
        return Color(hex: theme.isDark ? [0xf3dfa8, 0x8fd3c8, 0xf0a8a0, 0xbab5f2, 0xaed393, 0xe9aed2][i] : [0x8a6a1e, 0x1f7a6c, 0xb04a40, 0x5a52b8, 0x4c7a2c, 0xa0427c][i])
    }

    private func face(_ m: ChatMessage) -> some View {
        ZStack {
            Circle().fill(hue(m.uid).opacity(0.22))
            Text(verbatim: String((m.name ?? "").prefix(1))).font(.postText(size: 12.5, weight: .bold)).foregroundStyle(hue(m.uid))
            if let img = m.img, !img.isEmpty { RemoteImage(url: APIClient.assetURL(img)) { Color.clear }.frame(width: 28, height: 28) }
        }
        .frame(width: 28, height: 28).clipShape(Circle())
        .accessibilityHidden(true)
    }

    private func quote(_ r: ChatMessage, _ mine: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(r.name ?? "").font(.postText(size: 11.5, weight: .bold)).foregroundStyle(mine ? Color.white.opacity(0.9) : hue(r.uid))
            Text(r.txt ?? "").font(.postText(size: 12.5, weight: .medium)).opacity(0.75)
        }
        .lineLimit(1)
        .padding(.horizontal, 10).padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(theme.isDark || mine ? Color.black.opacity(0.2) : theme.ink.opacity(0.06)))
        .padding(.horizontal, -5).padding(.vertical, 3)
    }

    // MARK: الكتابة

    private var composer: some View {
        let empty = text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return VStack(spacing: 7) {
            if let error { Text(error).font(.postText(size: 12.5, weight: .medium)).foregroundStyle(Theme.danger).lineLimit(2) }
            VStack(spacing: 0) {
                if let r = replyTo {
                    HStack(spacing: 8) {
                        RoundedRectangle(cornerRadius: 2).fill(hue(r.uid)).frame(width: 3, height: 32)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(L("رد على ", "Replying to ") + (r.name ?? "")).font(.postText(size: 12, weight: .bold)).foregroundStyle(hue(r.uid))
                            Text(r.txt ?? "").font(.postText(size: 12.5, weight: .medium)).foregroundStyle(theme.inkSoft)
                        }
                        .lineLimit(1)
                        Spacer(minLength: 0)
                        Button { replyTo = nil } label: { GlyphIcon("nav-x", size: 13).foregroundStyle(theme.inkSoft).frame(width: 34, height: 34).contentShape(Rectangle()) }
                            .buttonStyle(.plain).accessibilityLabel(L("ألغِ الرد", "Cancel reply"))
                    }
                    .padding(.leading, 16).padding(.trailing, 8).padding(.top, 9)
                }
                HStack(alignment: .bottom, spacing: 8) {
                    TextField("", text: $text, prompt: Text(L("اكتب رسالة", "Write a message")).foregroundStyle(theme.inkSoft), axis: .vertical)
                        .fieldAlignment().font(.postText(size: 16, weight: .medium)).foregroundStyle(theme.ink).lineLimit(1...5)
                        .padding(.vertical, 9)
                        .frame(minHeight: 40)
                        .accessibilityLabel(L("اكتب رسالة", "Write a message"))
                    Button { Task { await send() } } label: {
                        GlyphIcon("nav-send", size: 18).foregroundStyle(theme.onAccent)
                            .frame(width: 40, height: 40).background(Circle().fill(theme.pill))
                            .opacity(empty ? 0.45 : 1)
                    }
                    .buttonStyle(PressScale())
                    .disabled(empty)
                    .accessibilityLabel(L("أرسل", "Send"))
                }
                .padding(.leading, 18).padding(.trailing, 6.5).padding(.vertical, 6.5)
            }
            .modifier(ComposerDress(panel: panel))
        }
        .frame(maxWidth: 732)
        .padding(.horizontal, 14).padding(.top, 6).padding(.bottom, 6)
        .animation(.smooth(duration: 0.2), value: replyTo?.id)
    }

    private func dayLabel(_ d: Date?) -> String {
        guard let d else { return "" }
        if Calendar.current.isDateInToday(d) { return L("اليوم", "Today") }
        if Calendar.current.isDateInYesterday(d) { return L("أمس", "Yesterday") }
        return ChatTime.day(d)
    }

    // MARK: الخادم

    private func poll() async {
        if let xs = Rehearsal.messages { messages = xs; loaded = true; return }
        do {
            let r = try await GroupsAPI.messages(community, gid: group.id, after: messages.last?.ts?.value)
            let known = Set(messages.map(\.id))
            messages += r.msgs.filter { !known.contains($0.id) }
            members = r.n?.value ?? members; online = r.online?.value
            loaded = true
            if let last = messages.last?.ts?.value { await GroupsAPI.read(community, gid: group.id, ts: last) }
            error = nil
        } catch { self.error = (error as? LocalizedError)?.errorDescription }
    }

    private func send() async {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        text = ""
        do { try await GroupsAPI.send(community, gid: group.id, text: String(t.prefix(4000)), reply: replyTo?.id); replyTo = nil; await poll() }
        catch { self.error = (error as? LocalizedError)?.errorDescription; text = t }
    }
}

/// ثوبُ المحادثة: صفحةٌ لها شريطُ تنقّلٍ وتُخفي شريطَ الجوال، أو لوحٌ رأسُه فيه
private struct ChatDress<H: View, T: View>: ViewModifier {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    let panel: Bool
    let title: String
    @ViewBuilder let header: () -> H
    @ViewBuilder let heading: () -> T
    func body(content: Content) -> some View {
        if panel {
            VStack(spacing: 0) { header(); content }
        } else {
            content
                .background(theme.bg.ignoresSafeArea())
                .navigationTitle(title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .principal) { heading() } }
                .onAppear { model.barOff = true }
                .onDisappear { model.barOff = false }
        }
    }
}

/// كبسولةُ الكتابة: زجاجُ الشريط في مكانه، وفي اللوح سطحٌ هادئٌ منه
private struct ComposerDress: ViewModifier {
    @Environment(\.theme) private var theme
    let panel: Bool
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 26.5, style: .continuous)
        if panel { content.background(shape.fill(theme.ink.opacity(0.07))) } else { content.modifier(BarGlass(shape: shape)) }
    }
}
