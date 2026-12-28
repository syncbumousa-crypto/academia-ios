import SwiftUI

/// بابُ «الرسائل»: محادثاتُ موادّك في قائمةٍ واحدة. وفوقها الأصدقاءُ في أوّل السطر والمجموعاتُ في آخره، تطلع نافذةُ كلٍّ من زرّها.
/// في الجوال تُفتح المحادثةُ فوق القائمة، وفي الآيباد لوحان: القائمةُ وجنبها المحادثة
struct ChatsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    @Environment(\.space) private var space
    @Environment(\.horizontalSizeClass) private var hSize
    @Environment(\.pageShown) private var shown
    let communities: [Community]
    let home: String
    @Binding var showAccount: Bool
    @State private var rows: [Row] = Rehearsal.chats?.map { Row(community: .maslakh, group: $0) } ?? []
    @State private var loaded = false
    @State private var open: Row? = Rehearsal.part == "open" ? Rehearsal.chats?.first.map { Row(community: .maslakh, group: $0) } : nil
    @State private var pop: Pop? = Rehearsal.part.flatMap { Pop(rawValue: $0) }

    enum Pop: String { case friends, groups }
    struct Row: Identifiable, Hashable {
        let community: Community
        let group: ChatGroup
        var id: String { community.rawValue + group.id }
    }

    var body: some View {
        Group { if hSize == .compact { phone } else { desk } }
            .modifier(ClearsSidebar())
            .task(id: model.session.uid) { await load() }
            // رجع من محادثةٍ أو تبدّلت: قُرئ ما فيها (والمفتوحةُ تُمهل حتى يُكتب أنّها قُرئت)
            .onChange(of: open?.id) { _, id in
                Task { if id != nil { try? await Task.sleep(for: .seconds(1.5)) }; await load() }
            }
            // وما دام البابُ مفتوحًا يُسأل عن الجديد كلَّ نصف دقيقة
            .task(id: shown) {
                while shown, !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(30))
                    if !Task.isCancelled { await load() }
                }
            }
            .onChange(of: shown) { _, s in if s { Task { await load() } } }
    }

    private func load() async {
        guard model.session.isSignedIn else { rows = []; open = nil; loaded = false; return }
        if let xs = Rehearsal.chats { model.unread = [.maslakh: xs.waiting]; loaded = true; return }
        var out: [Row] = []
        for c in communities {
            let got = (try? await GroupsAPI.mine(c).groups)
            if let got { model.unread[c] = got.waiting }
            out += got.map { $0.filter(\.isMember).map { Row(community: c, group: $0) } } ?? rows.filter { $0.community == c }
            if out.contains(where: { $0.community == c }) { await model.catalog(c).refresh() }
        }
        rows = out.sorted { ($0.group.last_ts?.value ?? 0) > ($1.group.last_ts?.value ?? 0) }
        loaded = true
    }

    // MARK: الجوال

    private var phone: some View {
        NavigationStack {
            ZStack {
                ScreenBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(L("الرسائل", "Messages")).font(.display(size: 21, weight: .bold)).foregroundStyle(theme.ink)
                            .padding(.horizontal, 17).padding(.top, 15).padding(.bottom, 6)
                            .accessibilityAddTraits(.isHeader)
                        if rows.isEmpty { empty.padding(.top, 70) }
                        ForEach(rows) { x in
                            Button { open = x } label: { line(x).padding(.horizontal, 17) }.buttonStyle(.plain)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.bottom, PhoneBar.tail)
                    .returnsToTop()
                }
                .scrollIndicators(.hidden)
                .refreshable { await load() }
                .barsFollowScroll()
            }
            .overlay { PopLayer(card: pop, close: { pop = nil }) { card($0, 264).padding(.horizontal, 10).padding(.top, 4) } }
            .safeAreaInset(edge: .top, spacing: 0) {
                PhoneTop(home, lead: { friends }, trail: { groups })
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(item: $open) { x in
                // في أكاديميا: المحادثةُ بجلد مجتمعها
                ChatView(community: x.community, group: x.group).toolbar(.visible, for: .navigationBar).themed(.community(x.community))
            }
        }
    }

    // MARK: الآيباد

    /// لوحان جنبًا إلى جنب بعد دائرة القائمة الجانبيّة. وإذا ضاق المكانُ فواحد: القائمةُ أو المحادثةُ وفيها رجوع
    private var desk: some View {
        GeometryReader { g in
            let two = g.size.width >= 580
            HStack(spacing: 12) {
                if rows.isEmpty || two || open == nil {
                    panel { list }.frame(maxWidth: rows.isEmpty || !two ? .infinity : min(356, g.size.width * 0.42))
                }
                if !rows.isEmpty, two || open != nil {
                    panel { talk(back: !two) }
                }
            }
        }
        // دائرةُ القائمة في عمودها قبلهما
        .padding(.leading, space == .hub ? 16 : 14 + 54 + 12).padding(.trailing, 16)
        .padding(.top, Rail.top).padding(.bottom, 12)
        .background(ScreenBackground())
        .overlay(alignment: .top) { if space != .hub { PadTop { EmptyView() } } }
    }

    private func panel<C: View>(@ViewBuilder _ content: () -> C) -> some View {
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        return content()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(theme.isDark ? theme.surface : theme.glass.opacity(0.5))
            .clipShape(shape)
            .overlay(shape.strokeBorder(theme.border.opacity(0.7), lineWidth: 1))
    }

    private var list: some View {
        VStack(spacing: 0) {
            ZStack {
                Text(L("الرسائل", "Messages")).font(.display(size: 21, weight: .bold)).foregroundStyle(theme.ink).accessibilityAddTraits(.isHeader)
                HStack(spacing: 0) { friends; Spacer(minLength: 0); groups }.padding(.horizontal, 10)
            }
            .frame(height: 62)
            ScrollView {
                VStack(spacing: 2) {
                    if rows.isEmpty { empty.padding(.top, 90) }
                    ForEach(rows) { x in
                        let on = open?.id == x.id
                        Button { open = x } label: {
                            line(x).padding(.horizontal, 10)
                                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(theme.ink.opacity(on ? 0.08 : 0)))
                        }
                        .buttonStyle(.plain)
                        .hoverEffect(.highlight)
                        .accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
                .padding(.horizontal, 8).padding(.bottom, 12)
                .returnsToTop()
            }
            .scrollIndicators(.hidden)
            .refreshable { await load() }
        }
        .overlay { PopLayer(card: pop, close: { pop = nil }) { card($0, 276).padding(.horizontal, 12).padding(.top, 60) } }
    }

    @ViewBuilder private func talk(back: Bool) -> some View {
        if let x = open {
            ChatView(community: x.community, group: x.group, panel: true, back: back ? { open = nil } : nil)
                .id(x.id).themed(.community(x.community))
        } else {
            VStack(spacing: 10) {
                GlyphIcon("nav-ms", size: 34).foregroundStyle(theme.inkSoft.opacity(0.8))
                Text(L("اختر محادثة", "Pick a chat")).font(.postText(size: 15, weight: .semibold)).foregroundStyle(theme.inkSoft)
            }
        }
    }

    // MARK: الزرّان ونافذتاهما

    private var friends: some View {
        PhoneTopButton(icon: "nav-hd", label: L("الأصدقاء", "Friends"), full: "nav-hd-on", on: pop == .friends) { pop = pop == .friends ? nil : .friends }
    }
    private var groups: some View {
        PhoneTopButton(icon: "nav-gp", label: L("المجموعات", "Groups"), full: "nav-gp-on", on: pop == .groups) { pop = pop == .groups ? nil : .groups }
    }

    /// والخادمُ بلا صداقاتٍ بعد: فيُقال ذلك كما هو، ولا يُعرض ناسٌ ليسوا هنا
    private func card(_ p: Pop, _ width: CGFloat) -> some View {
        let far = p == .groups
        return PopCard(width: width, side: far ? .trailing : .leading) {
            VStack(alignment: .leading, spacing: 0) {
                if far {
                    PopTitle(L("مجموعات أصدقاءك", "Your friends' groups"))
                    PopEmpty(title: L("ما فيه مجموعات للحين", "No groups yet"),
                             text: L("إذا صار عندك أصدقاء، تطلع هنا المجموعات اللي هم داخلينها.", "Once you have friends, the groups they're in show here."))
                } else {
                    PopTitle(L("متصلين الحين", "Online now"))
                    PopEmpty(title: L("ما عندك أصدقاء للحين", "No friends yet"),
                             text: L("إضافة الأصدقاء لسى ما فتحت. أول ما تفتح، يطلع لك هنا المتصل منهم ووش يذاكر.", "Adding friends isn't open yet. Once it is, you'll see who's online here and what they're studying."))
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: far ? .trailing : .leading)
    }

    // MARK: القائمة

    @ViewBuilder private var empty: some View {
        if !model.session.isSignedIn {
            EmptyHint(symbol: "bubble.left", title: L("رسائلك تطلع هنا", "Your messages show here"),
                      subtitle: L("سجّل دخولك عشان تشوف محادثات موادك.", "Sign in to see your course chats."),
                      action: (L("تسجيل الدخول", "Sign in"), { showAccount = true }))
        } else if loaded {
            EmptyHint(symbol: "bubble.left", title: L("ما عندك رسائل للحين", "No messages yet"),
                      subtitle: L("محادثاتك تطلع هنا.", "Your chats show up here."))
        }
    }

    private func line(_ x: Row) -> some View {
        let g = x.group, u = open?.id == x.id ? 0 : Int(g.unread?.value ?? 0)
        return HStack(spacing: 12) {
            ChatCover(community: x.community, group: g)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    Text(g.name).font(.postText(size: 15, weight: .bold)).foregroundStyle(theme.ink).lineLimit(1)
                    if g.isPrivate { GlyphIcon("nav-lock", size: 12).foregroundStyle(theme.inkSoft) }
                }
                Text(last(g)).font(.postText(size: 13, weight: .medium)).foregroundStyle(theme.inkSoft).lineLimit(1)
            }
            Spacer(minLength: 6)
            VStack(alignment: .trailing, spacing: 5) {
                Text(ChatTime.brief(g.last_ts?.value ?? g.ts?.value)).font(.postText(size: 12, weight: .medium)).foregroundStyle(theme.inkSoft)
                if u > 0 { CountPill(n: u, size: 18) } else { Color.clear.frame(width: 1, height: 18) }
            }
            .fixedSize()
        }
        .padding(.vertical, 10)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private func last(_ g: ChatGroup) -> String {
        guard let m = g.last, let t = m.txt, !t.isEmpty else { return L("\(g.n?.value ?? 0) عضو", "\(g.n?.value ?? 0) members") }
        return m.name.map { "\($0): \(t)" } ?? t
    }
}

/// غلافُ مادة المجموعة، وإلّا فحروفُها. مربّعٌ مدوَّر: الدائرةُ للناس
struct ChatCover: View {
    @Environment(AppModel.self) private var model
    let community: Community
    let group: ChatGroup
    var size: CGFloat = 46
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.32, style: .continuous)
        let code = (group.code ?? "").components(separatedBy: "::")[0]
        let color = Theme.folderColors[group.id.unicodeScalars.reduce(0) { $0 &+ Int($1.value) } % Theme.folderColors.count]
        ZStack {
            shape.fill(color)
            Text(group.initials).font(.postText(size: size * 0.32, weight: .bold)).foregroundStyle(.white)
            if let url = model.catalog(community).coverURL(code) {
                RemoteImage(url: url) { Color.clear }.frame(width: size, height: size * 1.35).frame(width: size, height: size, alignment: .top)
            }
        }
        .frame(width: size, height: size)
        .clipShape(shape)
        .accessibilityHidden(true)
    }
}
