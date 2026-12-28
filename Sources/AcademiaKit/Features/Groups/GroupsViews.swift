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
    /// بابُها في أقسام المادة مغلقٌ كالموقع إلى أن تكتمل (‎app.js · GROUPS‎)، وما وراءه كلُّه باقٍ. والمحادثاتُ من باب «الرسائل»
    static let shown = false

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
