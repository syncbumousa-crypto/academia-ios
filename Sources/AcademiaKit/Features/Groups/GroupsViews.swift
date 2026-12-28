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

// MARK: - الرسائل

extension [ChatGroup] {
    /// كم لم يُقرأ في مجموعاته — والمكتومةُ لا تُنادي
    var waiting: Int { filter { $0.isMember && $0.muted?.bool != true }.reduce(0) { $0 + Int($1.unread?.value ?? 0) } }
}

extension AppModel {
    /// للشارة قبل أن يفتح الباب
    func countUnread(_ cs: [Community]) async {
        guard session.isSignedIn else { unread = [:]; return }
        if let xs = Rehearsal.chats { unread = [.maslakh: xs.waiting]; return }
        for c in cs { if let got = try? await GroupsAPI.mine(c).groups { unread[c] = got.waiting } }
    }
}

/// بابُ «الرسائل»: مجموعاتُ موادّك في قائمةٍ واحدة — غلافُ المادة، واسمُ المجموعة، وآخرُ ما قيل، ومتى، وكم لم تقرأ
struct ChatsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    @Environment(\.space) private var space
    @Environment(\.horizontalSizeClass) private var hSize
    let communities: [Community]
    let home: String
    @Binding var showAccount: Bool
    let explore: () -> Void
    @State private var rows: [Row] = []
    @State private var loaded = false
    @State private var open: Row? = nil

    struct Row: Identifiable, Hashable {
        let community: Community
        let group: ChatGroup
        var id: String { community.rawValue + group.id }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                ScreenBackground()
                ScrollView {
                    VStack(spacing: 0) {
                        if hSize != .compact {
                            // جنب زرّ القائمة على سطره
                            Text(L("الرسائل", "Messages")).font(.display(size: 28, weight: .bold)).foregroundStyle(theme.ink)
                                .frame(maxWidth: .infinity, alignment: .leading).frame(height: 54)
                                .padding(.leading, space == .hub ? 18 : 84).padding(.top, Live.num("mast.top", 18) - 8).padding(.bottom, 12)
                        }
                        if !model.session.isSignedIn {
                            EmptyHint(symbol: "bubble.left", title: L("رسائلك تطلع هنا", "Your messages show here"),
                                      subtitle: L("سجّل دخولك عشان تشوف مجموعات موادك.", "Sign in to see your course groups."),
                                      action: (L("تسجيل الدخول", "Sign in"), { showAccount = true })).padding(.top, 70)
                        } else if rows.isEmpty && loaded {
                            EmptyHint(symbol: "bubble.left", title: L("ما عندك رسائل للحين", "No messages yet"),
                                      subtitle: L("افتح أي مادة واضغط دائرة المحادثة، وانضم لمجموعتها.", "Open any course, tap the chat circle and join its group."),
                                      action: (L("تصفّح المواد", "Browse courses"), explore)).padding(.top, 70)
                        }
                        VStack(spacing: 0) {
                            ForEach(rows) { x in
                                Button { open = x } label: { line(x) }.buttonStyle(.plain)
                            }
                        }
                        .frame(maxWidth: 760)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 8).padding(.bottom, PhoneBar.tail)
                    .returnsToTop()
                }
                .refreshable { await load() }
                .barsFollowScroll()
            }
            .phoneTop(home)
            .overlay(alignment: .top) { if hSize != .compact { PadTop { EmptyView() } } }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(item: $open) { x in
                // في أكاديميا: المحادثةُ بجلد مجتمعها
                ChatView(community: x.community, group: x.group).toolbar(.visible, for: .navigationBar).themed(.community(x.community))
            }
        }
        .modifier(ClearsSidebar())
        .task(id: model.session.uid) {
            await load()
            if Rehearsal.part == "open" { open = rows.first }
        }
        // رجع من محادثة: قُرئ ما فيها
        .onChange(of: open) { _, x in if x == nil { Task { await load() } } }
    }

    private func load() async {
        guard model.session.isSignedIn else { rows = []; loaded = false; return }
        var out: [Row] = []
        for c in communities {
            let got = (try? await GroupsAPI.mine(c).groups)
            if let got { model.unread[c] = got.waiting }
            out += got.map { $0.filter(\.isMember).map { Row(community: c, group: $0) } } ?? rows.filter { $0.community == c }
            if out.contains(where: { $0.community == c }) { await model.catalog(c).refresh() }
        }
        rows = Rehearsal.chats.map { $0.map { Row(community: .maslakh, group: $0) } } ?? out.sorted { ($0.group.last_ts?.value ?? 0) > ($1.group.last_ts?.value ?? 0) }
        loaded = true
    }

    private func line(_ x: Row) -> some View {
        let g = x.group, u = g.unread?.value ?? 0
        return HStack(spacing: 13) {
            ChatCover(community: x.community, group: g)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    Text(g.name).font(.postText(size: 15, weight: .bold)).foregroundStyle(theme.ink).lineLimit(1)
                    if g.isPrivate { GlyphIcon("nav-lock", size: 12).foregroundStyle(theme.inkSoft) }
                }
                Text(last(g)).font(.postText(size: 13, weight: .medium)).foregroundStyle(theme.inkSoft).lineLimit(1)
            }
            Spacer(minLength: 6)
            VStack(spacing: 5) {
                Text(ChatTime.brief(g.last_ts?.value ?? g.ts?.value)).font(.postText(size: 11.5, weight: .medium)).foregroundStyle(theme.inkSoft)
                if u > 0 {
                    Text(verbatim: u > 99 ? "+99" : "\(u)").font(.postText(size: 11.5, weight: .bold)).monospacedDigit().foregroundStyle(theme.onAccent)
                        .padding(.horizontal, 6).frame(minWidth: 20, minHeight: 20).background(Capsule().fill(theme.pill))
                }
            }
            .fixedSize()
        }
        .padding(.vertical, 10).padding(.horizontal, 16)
        .overlay(alignment: .bottom) { Rectangle().fill(theme.ink.opacity(0.08)).frame(height: 1).padding(.leading, 81).padding(.trailing, 16) }
        .contentShape(Rectangle())
    }

    private func last(_ g: ChatGroup) -> String {
        guard let m = g.last, let t = m.txt, !t.isEmpty else { return L("\(g.n?.value ?? 0) عضو", "\(g.n?.value ?? 0) members") }
        return m.name.map { "\($0): \(t)" } ?? t
    }
}

/// غلافُ مادة المجموعة، وإلّا فحروفُها
private struct ChatCover: View {
    @Environment(AppModel.self) private var model
    let community: Community
    let group: ChatGroup
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        let code = (group.code ?? "").components(separatedBy: "::")[0]
        let color = Theme.folderColors[group.id.unicodeScalars.reduce(0) { $0 &+ Int($1.value) } % Theme.folderColors.count]
        ZStack {
            shape.fill(color)
            Text(group.initials).font(.postText(size: 16, weight: .bold)).foregroundStyle(.white)
            if let url = model.catalog(community).coverURL(code) {
                RemoteImage(url: url) { Color.clear }.frame(width: 52, height: 70).frame(width: 52, height: 52, alignment: .top)
            }
        }
        .frame(width: 52, height: 52)
        .clipShape(shape)
        .accessibilityHidden(true)
    }
}

/// متى قيل: الساعةُ اليوم، ثمّ «أمس»، ثمّ اسمُ اليوم في الأسبوع، ثمّ التاريخ
enum ChatTime {
    static func brief(_ ts: Int64?, now: Date = .now) -> String {
        guard let d = Stamp.date(ts) else { return "" }
        let days = cal.dateComponents([.day], from: cal.startOfDay(for: d), to: cal.startOfDay(for: now)).day ?? 0
        if days <= 0 { return clock(d) }
        if days == 1 { return L("أمس", "Yesterday") }
        if days < 7 {
            let i = cal.component(.weekday, from: d) - 1
            return L(["الأحد", "الاثنين", "الثلاثاء", "الأربعاء", "الخميس", "الجمعة", "السبت"][i], ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"][i])
        }
        return day(d)
    }
    static func clock(_ d: Date?) -> String {
        guard let d else { return "" }
        let p = cal.dateComponents([.hour, .minute], from: d), h = p.hour ?? 0
        return String(format: "%d:%02d", h % 12 == 0 ? 12 : h % 12, p.minute ?? 0)
    }
    static func day(_ d: Date) -> String {
        let p = cal.dateComponents([.month, .day], from: d)
        return "\(p.day ?? 0)/\(p.month ?? 0)"
    }
    /// ميلاديٌّ بتوقيت الجهاز
    private static var cal: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = .current; return c }
}
