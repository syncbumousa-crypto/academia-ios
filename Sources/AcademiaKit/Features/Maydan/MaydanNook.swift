import SwiftUI

/// «الميدان» في الركن: إطارٌ فيه خاناتُ المساحات الأربع، والخانةُ تصير مساحتَها في مكانها وأخواتُها يذهبن إلى الفجوات، وإقفالُ آخرها يعيدها
/// (‎ROADMAP-NOOK-MAYDAN‎). وهو ميدانُ صاحبه لا مساهمتُه: مفتاحُه ‎«ACCT 301::ركن»‎، يُكتب فيه مباشرةً ويُحفظ من نفسه (‎ROADMAP-NOOK-OWN‎)
struct NookField: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    @Environment(\.horizontalSizeClass) private var hSize
    @Environment(\.scenePhase) private var phase
    let community: Community
    let course: Course
    /// مفتاحُ المادة في الخادم (وللمعمل مفتاحُه)
    let key: String
    @Binding var showAccount: Bool

    @State private var width: CGFloat = 0
    @State private var draft: MaydanDraft?
    /// المادةُ المعروضةُ الآن: ما جاء متأخّرًا لغيرها لا يحلّ محلَّها
    @State private var here = ""
    /// خانةٌ ضُغطت وما فيها لم يصل بعد
    @State private var going: PackArea?
    @State private var failed = false
    /// لوحةٌ خاليةٌ تُعرض خاناتُها ريثما يصل ما فيها
    private static let idle = MaydanState(entry: MaydanEntry(id: "idle", post: Post(id: "idle", uid: nil, code: "", sec: .cards, data: .null, st: "priv"), videosPost: nil, pack: PackData(nil)))

    static func own(_ key: String) -> String { key + "::ركن" }
    private var store: CourseStore { CourseStoreCache.shared.store(community, Self.own(key)) }
    private var phone: Bool { hSize == .compact }
    private var pad: CGFloat { phone ? 9 : 10 }
    /// ميدانُ هذه المادة، لا ما بقي من التي قبلها
    private var live: MaydanDraft? { draft.flatMap { $0.key == Self.own(key) && $0.community == community ? $0 : nil } }

    var body: some View {
        let live = live, open = live?.state.isOpen == true
        VStack(spacing: 0) {
            // المتاحُ من العرض لا عرضُ اللوحة: فإن ضاقت النافذةُ ضاقت معها
            Color.clear.frame(height: 0).frame(maxWidth: .infinity).onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            if width > 0 {
                let state = live?.state ?? Self.idle
                MaydanBoard(entry: state.entry, state: state, store: store, community: community, course: course, width: max(200, width), compact: phone,
                            tiles: true, going: failed ? nil : going, onTile: { tap($0) }, showAccount: $showAccount)
                if let d = live, open {
                    EditFoot(draft: d, community: community, compact: phone, study: store.key)
                        // بعد أن يبلغها الإطارُ وهو يمتدّ
                        .transition(.asymmetric(insertion: .opacity.animation(.easeOut(duration: 0.2).delay(0.32)), removal: .opacity.animation(.easeIn(duration: 0.1))))
                }
            } else {
                Color.clear.frame(height: phone ? 128 : 230)
            }
            if failed {
                Button { failed = false; tap(going ?? .summary) } label: {
                    Label(L("تعذّر الوصول. اضغط لإعادة المحاولة", "Couldn't reach it. Tap to retry"), systemImage: "arrow.clockwise").font(.postText(size: 12.5, weight: .semibold)).foregroundStyle(Theme.danger)
                }
                .buttonStyle(.plain).padding(.top, 10)
            }
        }
        .padding(.horizontal, pad).padding(.top, open ? pad : phone ? 14 : 20).padding(.bottom, phone ? 26 : 28)
        .frame(maxWidth: .infinity)
        .background { NookFrame() }
        .overlay(alignment: .bottomTrailing) { keepMark.padding(.trailing, 14).padding(.bottom, phone ? 22 : 24).offset(y: 14) }
        .modifier(EditAsks(draft: live, store: store, community: community, course: course, live: true, steady: true))
        .task(id: "\(model.session.uid ?? "")|\(key)") { await arrive() }
        .onDisappear { leave() }
        .onChange(of: phase) { _, p in if p == .active { Task { await back() } } else { leave() } }
        .confirmationDialog(L("تغيّر ميدانك من جهاز ثاني", "Your field changed on another device"), isPresented: Binding(get: { live?.keep == .clash }, set: { if !$0 { let d = live; DispatchQueue.main.async { d?.setAside() } } }), titleVisibility: .visible) {
            Button(L("خذ الجديد", "Take the newer one")) { if let d = live { d.forget(); Task { await rebuild(d.state.open) } } }
            Button(L("أبقِ اللي هنا", "Keep what's here")) { if let d = live { Task { await d.keepNow(over: true) } } }
        } message: { Text(L("كتبت فيه من مكان آخر بعد ما فتحته هنا. أي النسختين تبقى؟", "You wrote in it elsewhere after opening it here. Which one stays?")) }
    }

    /// «يُحفظ» و«محفوظ»، وما تعذّر — على حافّة الإطار بجنب اسمه
    @ViewBuilder private var keepMark: some View {
        switch live?.keep ?? .still {
        case .still, .clash: EmptyView()
        case .waiting, .sending: mark(L("يُحفظ…", "Saving…"), theme.inkSoft)
        case .kept: mark(L("محفوظ", "Saved"), theme.inkSoft)
        case .failed(let t): Button { if let d = live { Task { await d.keepNow() } } } label: { mark(t, Theme.danger) }.buttonStyle(.plain)
        }
    }
    private func mark(_ t: String, _ c: Color) -> some View {
        Text(t).font(.postText(size: 11, weight: .semibold)).foregroundStyle(c).lineLimit(1).truncationMode(.tail).hug(phone ? 116 : 320)
            .padding(.horizontal, 7).background(theme.bg).transition(.opacity)
    }

    // MARK: الفتح

    private func tap(_ a: PackArea) {
        if let d = live { withAnimation(Motion.pane) { d.state.toggle(a) }; return }
        guard model.session.isSignedIn else { showAccount = true; return }
        going = a; failed = false
        Task { await rebuild([a]) }
    }

    /// أُضيفت المادةُ أو تبدّلت: يُجلب ميدانُها من الآن فلا يُنتظر عند الضغط — وما فُتح منه في هذه الجلسة يعود كما تُرك
    private func arrive() async {
        leave()
        here = key; going = nil; failed = false
        guard let me = model.session.uid else { draft = nil; return }
        draft = NookDrafts.of(store, me)
        if store.fetched == nil { await store.load(force: true) }
        if draft != nil { await back() }
        else if MaydanDraft.unsent(store, me) { await rebuild([]) }
        let seen = Rehearsal.areas
        if !seen.isEmpty, live == nil { await rebuild(seen) }
        if Rehearsal.part == "half", live == nil {
            await rebuild([])
            try? await Task.sleep(for: .seconds(1))
            withAnimation(.linear(duration: 26)) { live?.state.toggle(.summary) }
        }
    }

    private func leave() {
        guard let d = draft, d.changed else { return }
        Finishing.run { await d.keepNow() }
    }

    /// عاد إليه: ما لم يصل يُرفع، وما كتبه من جهازٍ آخر يظهر هنا
    private func back() async {
        guard let d = draft, model.session.isSignedIn, let s = d.keeps else { return }
        if d.changed { await d.keepNow(); return }
        if s.fetched.map({ Date.now.timeIntervalSince($0) > 60 }) ?? true { await s.reload() }
        if d === draft, d.behind { await rebuild(d.state.open) }
    }

    private func rebuild(_ areas: [PackArea]) async {
        let s = store, now = key
        // ما وصل من قبلُ يُفتح به من فوره، ثمّ يُسأل الخادمُ عن جديده
        let old = s.fetched.map { Date.now.timeIntervalSince($0) > 60 } ?? false
        if s.fetched == nil { await s.reload() }
        guard let user = model.session.user, here == now else { return }
        guard s.fetched != nil || !s.posts.isEmpty else { withAnimation(Motion.micro) { failed = true }; return }
        var entry = s.maydan(me: user.id, sort: .best).first { $0.post.uid == user.id }
        var born: (String?, String?) = (nil, nil)
        let nook = model.nook(community)
        if entry == nil, !nook.split(now) {
            // لم يُفصل ميدانُها عن مساهمته بعد: يبدأ بنسخةٍ منها، والأصلُ لا يُمسّ
            let base = CourseStoreCache.shared.store(community, now)
            if base.fetched == nil { await base.reload() }
            guard here == now else { return }
            guard base.fetched != nil else { withAnimation(Motion.micro) { failed = true }; return }
            let c = base.mine(.cards, me: user.id).flatMap { NookCopy.post($0, key: s.key, since: nook.splitAt) }
            let f = base.mine(.videos, me: user.id).flatMap { NookCopy.post($0, key: s.key, since: nook.splitAt) }
            born = (c?.id, f?.id)
            // صفحاتُه المبرمَجة كذلك
            var paged = false
            NodeTree.each(c?.data?["deck"]?.array ?? []) { if $0["sp"]?.string?.isEmpty == false { paged = true } }
            if paged { await SpacePane.fork(now, s.key, uid: user.id, community: community) }
            guard here == now else { return }
            if let main = c ?? f { entry = MaydanEntry(id: main.id, post: main, videosPost: c == nil ? nil : f, pack: PackData(nil)) }
        }
        let d = MaydanDraft(entry: entry, user: user, code: course.code, key: s.key, community: community)
        d.keepIn(s, cards: born.0, films: born.1)
        NookDrafts.put(d, s)
        going = nil
        draft = d
        withAnimation(Motion.pane) { for a in areas where !d.state.isOpen(a) { d.state.toggle(a) } }
        if old { await back() }
    }
}

/// ميادينُ ركنه التي فتحها في هذه الجلسة، بمفاتيحها — ولا يُبنى ثانٍ فوق ما لم يُرفع منها بعد
@MainActor private enum NookDrafts {
    private static var all: [(id: String, draft: MaydanDraft)] = []
    private static func id(_ s: CourseStore) -> String { s.community.rawValue + "|" + s.key }
    static func of(_ s: CourseStore, _ uid: String) -> MaydanDraft? {
        all.removeAll { $0.draft.uid != uid }
        return all.first { $0.id == id(s) }?.draft
    }
    static func put(_ d: MaydanDraft, _ s: CourseStore) {
        all.removeAll { $0.id == id(s) }
        all.append((id(s), d))
        while all.count > 6, let i = all.firstIndex(where: { !$0.draft.changed }) { all.remove(at: i) }
    }
}

/// إطارُ «الميدان»: خطٌّ رفيعٌ مدوّر، واسمُه في حافّته السفلى
private struct NookFrame: View {
    @Environment(\.theme) private var theme
    @Environment(\.horizontalSizeClass) private var hSize
    @State private var name: CGFloat = 70
    var body: some View {
        let phone = hSize == .compact, low: CGFloat = phone ? 11 : 13
        NookFrameLine(gap: name + 18, low: low, radius: phone ? 16 : 18).stroke(theme.ink.opacity(theme.isDark ? 0.14 : 0.12), lineWidth: 1)
            .overlay(alignment: .bottom) {
                Text(L("الميدان", "Maydan")).font(.display(size: phone ? 19 : 22, weight: .bold))
                    .foregroundStyle(LinearGradient(stops: theme.isDark ? [.init(color: Color(hex: 0x7d898f), location: 0), .init(color: Color(hex: 0x465057), location: 0.55), .init(color: Color(hex: 0x66737a), location: 1)]
                                                    : [.init(color: Color(hex: 0xa9b1b5), location: 0), .init(color: Color(hex: 0x7b858b), location: 0.55), .init(color: Color(hex: 0x9aa3a8), location: 1)], startPoint: .top, endPoint: .bottom))
                    .fixedSize()
                    .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { name = $0 }
                    .frame(height: low * 2)
            }
            .accessibilityHidden(true)
    }
}

private struct NookFrameLine: Shape {
    var gap: CGFloat
    let low: CGFloat
    let radius: CGFloat
    func path(in r: CGRect) -> Path {
        let b = CGRect(x: r.minX + 0.5, y: r.minY + 0.5, width: r.width - 1, height: r.height - low - 0.5), m = b.midX, h = min(b.width / 2 - radius, gap / 2)
        var p = Path()
        p.move(to: CGPoint(x: m + h, y: b.maxY))
        p.addArc(tangent1End: CGPoint(x: b.maxX, y: b.maxY), tangent2End: CGPoint(x: b.maxX, y: b.minY), radius: radius)
        p.addArc(tangent1End: CGPoint(x: b.maxX, y: b.minY), tangent2End: CGPoint(x: b.minX, y: b.minY), radius: radius)
        p.addArc(tangent1End: CGPoint(x: b.minX, y: b.minY), tangent2End: CGPoint(x: b.minX, y: b.maxY), radius: radius)
        p.addArc(tangent1End: CGPoint(x: b.minX, y: b.maxY), tangent2End: CGPoint(x: m, y: b.maxY), radius: radius)
        p.addLine(to: CGPoint(x: m - h, y: b.maxY))
        return p
    }
}

/// نسخةُ مساهمته لميدان ركنه، كما ينسخها الموقع (‎nkClone · nkCopy‎): عقدٌ بمعرّفاتٍ مشتقّةٍ من أصولها، وكلُّ إشارةٍ إليها تتبعها،
/// والبطاقةُ تحمل أصلَها فسجلُّ مذاكرتها واحد. ولا يُنقل ما يخصّ النشر: البيعُ وكلامُ غيره
enum NookCopy {
    private static let tail = "-nk"

    static func post(_ p: Post, key: String, since: Double?) -> Post? {
        guard var d = p.data?.object else { return nil }
        // مساهمةٌ كُتبت بعد أن فُصل ركنُه ليست منه
        if let since, since > 0, Double(p.ts ?? 0) >= since { return nil }
        if p.section == .videos { d = MaydanDraft.deck(d) }
        d["sale"] = nil
        var ids = Set<String>()
        for k in ["deck", "qb"] { NodeTree.each(d[k]?.array ?? []) { if let id = $0["id"]?.string { ids.insert(id) } } }
        let marks = d["hl"]?["marks"]?.array ?? []
        for m in marks { if let id = m["id"]?.string { ids.insert(id) } }
        guard !ids.isEmpty || !(d["src"]?["files"]?.array ?? []).isEmpty else { return nil }
        guard var o = follow(.object(d), ids).object else { return nil }
        o["frm"] = .object(["p": .string(p.id), "t": .number(since ?? Double(Stamp.ms()))])
        var out = Post(id: p.id + tail, uid: p.uid, code: key, sec: p.section ?? .cards, data: .object(o), st: "priv")
        out.ts = p.ts; out.u = p.u
        return out
    }

    private static func follow(_ v: JSONValue, _ ids: Set<String>) -> JSONValue {
        switch v {
        case .array(let xs):
            return .array(xs.map { x in if case .string(let s) = x { return ids.contains(s) ? .string(s + tail) : x }; return follow(x, ids) })
        case .object(var o):
            if let id = o["id"]?.string, ids.contains(id), let t = o["t"]?.string {
                if t != "f", (o["src"]?.string ?? "").isEmpty { o["src"] = .string(id) }
                for k in ["cs", "wl", "srvN", "srvP"] { o[k] = nil }
                if let c = o["cm"]?.array { let mine = c.filter { $0["me"]?.bool == true }; o["cm"] = mine.isEmpty ? nil : .array(mine) }
            }
            for (k, x) in o {
                if case .string(let s) = x { if k != "src", k != "ak", ids.contains(s) { o[k] = .string(s + tail) } } else { o[k] = follow(x, ids) }
            }
            return .object(o)
        default: return v
        }
    }
}
