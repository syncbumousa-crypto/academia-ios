import SwiftUI

/// «الفقاعة»: تعليقات بطاقةٍ بعينها داخل المساهمة (تُجلب مرّة لكل مساهمة ثم تُوزَّع على عُقدها بـ`nid`).
/// الردود بـ`parent`، والإعجاب بالتعليق تبديل، وحذف تعليقي.
@MainActor
@Observable
final class CommentsStore {
    let community: Community
    let postID: String
    private(set) var all: [Comment] = []
    private(set) var loaded = false

    init(community: Community, postID: String) { self.community = community; self.postID = postID }

    func load() async {
        if DemoPosts.owns(postID) {      // تعليقاتُ العيّنة في متنها، وما يُضاف إليها يبقى هنا
            if !loaded { all = DemoPosts.comments(postID); loaded = true }
            return
        }
        do {
            let r: CommentsResponse = try await APIClient.shared.json(.init(path: "/comments", query: [.init(name: "pid", value: postID)], community: community))
            all = r.comments
            loaded = true
        } catch { loaded = true }
    }

    func count(_ nid: String) -> Int { all.filter { $0.nid == nid }.count }
    func thread(_ nid: String) -> [Comment] { all.filter { $0.nid == nid }.sorted { ($0.ts?.value ?? 0) < ($1.ts?.value ?? 0) } }

    func post(nid: String, text: String, parent: String?, by me: PublicUser?) async throws {
        if DemoPosts.owns(postID) {
            all.append(Comment(id: "demo-c\(all.count)", nid: nid, parent: parent, uid: me?.id, txt: String(text.prefix(2000)), ts: FlexInt(Stamp.ms()), name: me?.name, img: me?.img))
            return
        }
        struct B: Encodable { let id: String; let pid: String; let nid: String; let txt: String; let parent: String? }
        let id = "c" + String(UInt64.random(in: 1...UInt64.max), radix: 36)
        _ = try await APIClient.shared.data(.init(method: .post, path: "/comments",
                                                   body: APIClient.body(B(id: id, pid: postID, nid: nid, txt: String(text.prefix(2000)), parent: parent)),
                                                   community: community))
        await load()
    }

    func toggleLike(_ c: Comment) async {
        if DemoPosts.owns(postID) {
            guard let i = all.firstIndex(where: { $0.id == c.id }) else { return }
            let on = all[i].mine?.bool != true
            all[i].mine = .bool(on)
            all[i].lk = .number(Double(max(0, (all[i].lk?.int ?? 0) + (on ? 1 : -1))))
            return
        }
        struct B: Encodable { let id: String }
        _ = try? await APIClient.shared.data(.init(method: .post, path: "/comments/like", body: APIClient.body(B(id: c.id)), community: community))
        await load()
    }

    func delete(_ c: Comment) async {
        if !DemoPosts.owns(postID) { _ = try? await APIClient.shared.data(.init(method: .delete, path: "/comments", query: [.init(name: "id", value: c.id)], community: community)) }
        all.removeAll { $0.id == c.id || $0.parent == c.id }
    }
}

struct CommentsSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    let store: CommentsStore
    let nid: String
    let title: String
    @State private var text = ""
    @State private var replyTo: Comment? = nil
    @State private var error: String? = nil

    var body: some View {
        let thread = store.thread(nid)
        let roots = thread.filter { $0.parent == nil }
        NavigationStack {
            List {
                if roots.isEmpty {
                    Text(L("لا تعليقات بعد — ابدأ النقاش", "No comments yet — start the discussion"))
                        .font(.plex(.subheadline)).foregroundStyle(theme.inkSoft).listRowBackground(Color.clear)
                }
                ForEach(roots) { c in
                    commentRow(c)
                    ForEach(thread.filter { $0.parent == c.id }) { r in commentRow(r).padding(.leading, 28) }
                }
                if let error { Text(error).font(.plex(.footnote)).foregroundStyle(Theme.danger) }
            }
            .scrollContentBackground(.hidden)
            .background(theme.bg)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .bottom) { composer }
        }
        .presentationDetents([.medium, .large])
    }

    private func commentRow(_ c: Comment) -> some View {
        let mine = c.uid != nil && c.uid == model.session.uid
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                AvatarView(name: c.name, img: c.img, size: 24)
                Text(c.name ?? "").font(.plex(.caption, weight: .bold)).foregroundStyle(theme.ink)
                if let d = c.date { Text(verbatim: SiteDate.ago(d)).font(.plex(.caption2)).foregroundStyle(theme.inkSoft) }
                Spacer()
                Button { Task { await store.toggleLike(c) } } label: {
                    Label("\(c.lk?.int ?? 0)", systemImage: c.mine?.bool == true ? "heart.fill" : "heart")
                        .font(.plex(.caption2, weight: .bold)).foregroundStyle(c.mine?.bool == true ? Color(hex: 0xe88f8f) : theme.inkSoft)
                }
                .buttonStyle(.plain)
                .disabled(!model.session.isSignedIn || mine)
            }
            Text(c.txt).font(.plex(.subheadline, weight: .regular)).foregroundStyle(theme.ink)
        }
        .listRowBackground(theme.surface)
        .swipeActions(edge: .trailing) {
            if mine { Button(L("حذف", "Delete"), role: .destructive) { Task { await store.delete(c) } } }
            if model.session.isSignedIn, c.parent == nil { Button(L("رد", "Reply")) { replyTo = c }.tint(theme.tint) }
        }
    }

    @ViewBuilder private var composer: some View {
        if model.session.isSignedIn {
            VStack(spacing: 4) {
                if let r = replyTo {
                    HStack {
                        Text(L("رد على ", "Replying to ") + (r.name ?? "")).font(.plex(.caption, weight: .bold))
                        Spacer()
                        Button { replyTo = nil } label: { Image(systemName: "xmark") }
                    }
                    .foregroundStyle(theme.inkSoft).padding(.horizontal, 16)
                }
                HStack(spacing: 8) {
                    TextField(L("اكتب تعليقًا…", "Write a comment…"), text: $text, axis: .vertical).fieldAlignment().font(.plex(.body)).lineLimit(1...4)
                        .padding(.horizontal, 14).padding(.vertical, 10).glassRounded(20)
                    Button {
                        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !t.isEmpty else { return }
                        text = ""
                        Task {
                            do { try await store.post(nid: nid, text: t, parent: replyTo?.id, by: model.session.user); replyTo = nil; error = nil }
                            catch { self.error = (error as? LocalizedError)?.errorDescription; text = t }
                        }
                    } label: {
                        Image(systemName: "arrow.up").font(.system(size: 15, weight: .bold)).foregroundStyle(theme.onAccent)
                            .frame(width: 40, height: 40).background(Circle().fill(theme.pill))
                    }
                }
                .padding(.horizontal, 12).padding(.vertical, 8)
            }
        } else {
            Text(L("التعليق للأعضاء — أنشئ حسابك", "Commenting is for members — create an account"))
                .font(.plex(.footnote, weight: .semibold)).foregroundStyle(theme.inkSoft).padding(12)
        }
    }
}
