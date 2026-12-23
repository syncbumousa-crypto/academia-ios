import SwiftUI

/// «المجموعات»: محادثات المادة داخل التطبيق (ليست تيليجرام ولا واتساب).
/// عامة (انضمام مباشر) أو خاصة (طلبٌ يوافق عليه المالك). المزامنة سحبٌ دوريّ — لا WebSocket في الخادم.
@MainActor
enum GroupsAPI {
    static func list(_ c: Community, code: String) async throws -> GroupsResponse {
        try await APIClient.shared.json(.init(path: "/groups", query: [.init(name: "code", value: code)], community: c))
    }
    static func mine(_ c: Community) async throws -> GroupsResponse {
        try await APIClient.shared.json(.init(path: "/groups/mine", community: c))
    }
    static func join(_ c: Community, gid: String) async throws {
        struct B: Encodable { let gid: String }
        _ = try await APIClient.shared.data(.init(method: .post, path: "/groups/join", body: APIClient.body(B(gid: gid)), community: c))
    }
    static func create(_ c: Community, code: String, name: String, descr: String, priv: Bool) async throws {
        struct B: Encodable { let code: String; let name: String; let descr: String; let vis: String }
        _ = try await APIClient.shared.data(.init(method: .post, path: "/groups", body: APIClient.body(B(code: code, name: name, descr: descr, vis: priv ? "priv" : "pub")), community: c))
    }
    static func messages(_ c: Community, gid: String, after: Int64?) async throws -> MessagesResponse {
        var q = [URLQueryItem(name: "gid", value: gid)]
        if let after { q.append(.init(name: "after", value: String(after))) }
        return try await APIClient.shared.json(.init(path: "/groups/msgs", query: q, community: c))
    }
    static func send(_ c: Community, gid: String, text: String, reply: String?) async throws {
        struct B: Encodable { let gid: String; let txt: String; let reply: String? }
        _ = try await APIClient.shared.data(.init(method: .post, path: "/groups/msgs", body: APIClient.body(B(gid: gid, txt: text, reply: reply)), community: c))
    }
    static func read(_ c: Community, gid: String, ts: Int64) async {
        struct B: Encodable { let gid: String; let ts: Int64 }
        _ = try? await APIClient.shared.data(.init(method: .post, path: "/groups/read", body: APIClient.body(B(gid: gid, ts: ts)), community: c))
    }
}

struct GroupsSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    let community: Community
    let course: Course
    @Binding var showAccount: Bool
    @State private var groups: [ChatGroup] = []
    @State private var loading = true
    @State private var query = ""
    @State private var creating = false
    @State private var open: ChatGroup? = nil
    @State private var error: String? = nil

    var body: some View {
        NavigationStack {
            List {
                if loading { ProgressView().frame(maxWidth: .infinity) }
                if !loading && groups.isEmpty {
                    EmptyHint(symbol: "bubble.left.and.bubble.right", title: L("لا مجموعات لهذه المادة بعد", "No groups for this course yet"),
                              action: (L("أنشئ المجموعة الأولى", "Create the first group"), { newGroup() }))
                        .listRowBackground(Color.clear)
                }
                ForEach(groups.filter { ArabicSearch.matches(query, in: $0.name) }) { g in
                    GroupRow(group: g) {
                        Task { await join(g) }
                    }
                    .contentShape(Rectangle())
                    .onTapGesture { if g.isMember { open = g } }
                    .listRowBackground(theme.surface)
                }
                if let error { Text(error).font(.plex(.footnote)).foregroundStyle(Theme.danger) }
            }
            .scrollContentBackground(.hidden)
            .background(theme.bg)
            .searchable(text: $query, prompt: L("ابحث عن مجموعة…", "Search groups…"))
            .navigationTitle(L("المجموعات", "Groups"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .primaryAction) { Button(L("جديدة", "New"), systemImage: "plus") { newGroup() } } }
            .navigationDestination(item: $open) { g in ChatView(community: community, group: g) }
            .sheet(isPresented: $creating) {
                NewGroupSheet(community: community, course: course) { Task { await load() } }.themed(.community(community))
            }
        }
        .task { await load() }
    }

    private func newGroup() {
        guard model.session.isSignedIn else { showAccount = true; return }
        creating = true
    }

    private func load() async {
        loading = true; defer { loading = false }
        do { groups = try await GroupsAPI.list(community, code: course.code).groups; error = nil }
        catch { self.error = (error as? LocalizedError)?.errorDescription }
    }

    private func join(_ g: ChatGroup) async {
        guard model.session.isSignedIn else { showAccount = true; return }
        do { try await GroupsAPI.join(community, gid: g.id); await load() }
        catch { self.error = (error as? LocalizedError)?.errorDescription }
    }
}

struct GroupRow: View {
    @Environment(\.theme) private var theme
    let group: ChatGroup
    var onJoin: () -> Void
    var body: some View {
        let color = Theme.folderColors[group.id.unicodeScalars.reduce(0) { $0 &+ Int($1.value) } % Theme.folderColors.count]
        HStack(spacing: 12) {
            Text(group.initials).font(.plex(.subheadline, weight: .bold)).foregroundStyle(.white)
                .frame(width: 44, height: 44).background(Circle().fill(color))
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 4) {
                    Text(group.name).font(.plex(.subheadline, weight: .bold)).foregroundStyle(theme.ink).lineLimit(1)
                    if group.isPrivate { Image(systemName: "lock.fill").font(.system(size: 10)).foregroundStyle(theme.inkSoft) }
                }
                if group.isMember, let last = group.last, let t = last.txt {
                    Text("\(last.name ?? ""): \(t)").font(.plex(.caption)).foregroundStyle(theme.inkSoft).lineLimit(1)
                } else {
                    Text(L("\(group.n?.value ?? 0) عضو · \(group.online?.value ?? 0) متصلين", "\(group.n?.value ?? 0) members · \(group.online?.value ?? 0) online"))
                        .font(.plex(.caption)).foregroundStyle(theme.inkSoft)
                }
            }
            Spacer()
            if group.isMember {
                if let u = group.unread?.value, u > 0 {
                    Text("\(u)").font(.plex(.caption2, weight: .bold)).foregroundStyle(theme.onAccent)
                        .padding(.horizontal, 7).frame(minWidth: 20, minHeight: 20).background(Capsule().fill(theme.pill))
                }
            } else if group.isPending {
                Text(L("بانتظار الموافقة", "Pending")).font(.plex(.caption2, weight: .bold)).foregroundStyle(theme.inkSoft)
            } else {
                Button(group.isPrivate ? L("اطلب", "Request") : L("انضم", "Join"), action: onJoin)
                    .font(.plex(.caption, weight: .bold)).buttonStyle(.borderedProminent).tint(theme.tint)
            }
        }
        .padding(.vertical, 4)
    }
}

struct NewGroupSheet: View {
    @Environment(\.dismiss) private var dismiss
    let community: Community
    let course: Course
    var done: () -> Void
    @State private var name = ""
    @State private var descr = ""
    @State private var priv = false
    @State private var error: String? = nil

    var body: some View {
        NavigationStack {
            Form {
                TextField(L("اسم المجموعة", "Group name"), text: $name).fieldAlignment().onChange(of: name) { _, v in name = String(v.prefix(60)) }
                TextField(L("وصف قصير (اختياري)", "Short description (optional)"), text: $descr, axis: .vertical).fieldAlignment().onChange(of: descr) { _, v in descr = String(v.prefix(300)) }
                Picker(L("من يقدر ينضم؟", "Who can join?"), selection: $priv) {
                    Text(L("عامة — ينضم مباشرة", "Public — join directly")).tag(false)
                    Text(L("خاصة — طلبات أوافق عليها", "Private — I approve requests")).tag(true)
                }
                .pickerStyle(.inline)
                if let error { Text(error).foregroundStyle(Theme.danger) }
            }
            .navigationTitle(L("مجموعة جديدة", "New group"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(L("إلغاء", "Cancel")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(L("أنشئ المجموعة", "Create")) {
                        Task {
                            do { try await GroupsAPI.create(community, code: course.code, name: name, descr: descr, priv: priv); done(); dismiss() }
                            catch { self.error = (error as? LocalizedError)?.errorDescription }
                        }
                    }
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }
}

/// نافذة المحادثة: فواصل الأيام («اليوم» · «أمس»)، والردّ، والسحب كل ٤ ثوانٍ في الواجهة
struct ChatView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    let community: Community
    let group: ChatGroup
    @State private var messages: [ChatMessage] = []
    @State private var text = ""
    @State private var replyTo: ChatMessage? = nil
    @State private var error: String? = nil

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 6) {
                    if messages.isEmpty { Text(L("ابدأ المحادثة 👋", "Start the conversation 👋")).font(.plex(.subheadline)).foregroundStyle(theme.inkSoft).padding(40) }
                    ForEach(Array(messages.enumerated()), id: \.element.id) { i, m in
                        if i == 0 || !Calendar.current.isDate(m.date ?? .now, inSameDayAs: messages[i - 1].date ?? .now) {
                            Text(dayLabel(m.date)).font(.plex(.caption2, weight: .bold)).foregroundStyle(theme.inkSoft)
                                .padding(.horizontal, 10).frame(height: 22).background(Capsule().fill(theme.ink.opacity(0.06))).padding(.vertical, 6)
                        }
                        bubble(m).id(m.id)
                            .contextMenu { Button { replyTo = m } label: { Label(L("رد", "Reply"), systemImage: "arrowshape.turn.up.left") } }
                    }
                }
                .padding(12)
            }
            .defaultScrollAnchor(.bottom)
            .onChange(of: messages.count) { _, _ in if let l = messages.last { withAnimation { proxy.scrollTo(l.id, anchor: .bottom) } } }
        }
        .safeAreaInset(edge: .bottom) { composer }
        .background(ScreenBackground())
        .navigationTitle(group.name)
        .navigationBarTitleDisplayMode(.inline)
        .task {
            while !Task.isCancelled {
                await poll()
                try? await Task.sleep(for: .seconds(4))
            }
        }
    }

    private func bubble(_ m: ChatMessage) -> some View {
        let mine = m.uid == model.session.uid
        return HStack {
            if mine { Spacer(minLength: 50) }
            VStack(alignment: .leading, spacing: 3) {
                if !mine { Text(m.name ?? "").font(.plex(.caption2, weight: .bold)).foregroundStyle(theme.gold) }
                if let rid = m.reply, let r = messages.first(where: { $0.id == rid }) {
                    Text(r.txt ?? "").font(.plex(.caption2)).lineLimit(1).padding(6)
                        .background(RoundedRectangle(cornerRadius: 8).fill(theme.ink.opacity(0.08))).foregroundStyle(theme.inkSoft)
                }
                if let url = m.imageURL { RemoteImage(url: url) { Color.gray.opacity(0.2) }.frame(maxWidth: 220, maxHeight: 220).clipShape(RoundedRectangle(cornerRadius: 10)) }
                if m.deleted?.bool == true {
                    Text(L("حُذفت الرسالة", "Message deleted")).italic().font(.plex(.footnote)).foregroundStyle(theme.inkSoft)
                } else if let t = m.txt, !t.isEmpty {
                    Text(t).font(.plex(.callout, weight: .regular)).foregroundStyle(mine ? theme.onAccent : theme.ink)
                }
                Text(m.date?.formatted(date: .omitted, time: .shortened) ?? "").font(.plex(size: 10)).foregroundStyle(mine ? theme.onAccent.opacity(0.6) : theme.inkSoft)
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(mine ? AnyShapeStyle(theme.pill) : AnyShapeStyle(theme.surface)))
            if !mine { Spacer(minLength: 50) }
        }
    }

    private var composer: some View {
        VStack(spacing: 6) {
            if let r = replyTo {
                HStack {
                    Text(L("رد على ", "Replying to ") + (r.name ?? "")).font(.plex(.caption, weight: .bold))
                    Spacer()
                    Button { replyTo = nil } label: { Image(systemName: "xmark") }
                }
                .foregroundStyle(theme.inkSoft).padding(.horizontal, 16)
            }
            HStack(spacing: 8) {
                TextField(L("اكتب رسالة…", "Write a message…"), text: $text, axis: .vertical).fieldAlignment().font(.plex(.body)).lineLimit(1...5)
                    .padding(.horizontal, 14).padding(.vertical, 10).glassRounded(20)
                Button { Task { await send() } } label: {
                    Image(systemName: "arrow.up").font(.system(size: 16, weight: .bold)).foregroundStyle(theme.onAccent)
                        .frame(width: 42, height: 42).background(Circle().fill(theme.pill))
                }
                .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .padding(.horizontal, 12)
            if let error { Text(error).font(.plex(.caption)).foregroundStyle(Theme.danger) }
        }
        .padding(.vertical, 8)
    }

    private func dayLabel(_ d: Date?) -> String {
        guard let d else { return "" }
        if Calendar.current.isDateInToday(d) { return L("اليوم", "Today") }
        if Calendar.current.isDateInYesterday(d) { return L("أمس", "Yesterday") }
        return d.formatted(date: .abbreviated, time: .omitted)
    }

    private func poll() async {
        do {
            let after = messages.last?.ts?.value
            let r = try await GroupsAPI.messages(community, gid: group.id, after: after)
            let known = Set(messages.map(\.id))
            messages += r.msgs.filter { !known.contains($0.id) }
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

/// «المحادثات» (المسلخ): مجموعات موادّك كلّها هنا
struct ChatsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    let community: Community
    @Binding var showAccount: Bool
    @State private var groups: [ChatGroup] = []
    @State private var open: ChatGroup? = nil

    var body: some View {
        NavigationStack {
            ZStack {
                ScreenBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        SpaceHeader(title: community.brand.now, showAccount: $showAccount)
                        Text(L("المحادثات", "Chats")).font(.plex(.largeTitle)).foregroundStyle(theme.ink).padding(.horizontal, 20)
                        if !model.session.isSignedIn {
                            EmptyHint(symbol: "bubble.left", title: L("سجّل دخولك عشان تشوف محادثاتك", "Sign in to see your chats"),
                                      action: (L("تسجيل الدخول", "Sign in"), { showAccount = true }))
                        } else if groups.isEmpty {
                            EmptyHint(symbol: "bubble.left", title: L("اختر محادثة لتبدأ", "Pick a chat to start"),
                                      subtitle: L("مجموعات موادّك كلّها هنا — انضم لمجموعة من «المجموعات» في أي مادة", "All your course groups live here — join one from «Groups» in any course"))
                        }
                        ForEach(groups) { g in
                            GroupRow(group: g) {}
                                .padding(.horizontal, 14).padding(.vertical, 4)
                                .surfaceCard(16).padding(.horizontal, 14)
                                .onTapGesture { open = g }
                        }
                    }
                }
                .refreshable { await load() }
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(item: $open) { g in ChatView(community: community, group: g).toolbar(.visible, for: .navigationBar) }
        }
        .task { await load() }
    }

    private func load() async {
        guard model.session.isSignedIn else { return }
        groups = (try? await GroupsAPI.mine(community).groups) ?? groups
    }
}
