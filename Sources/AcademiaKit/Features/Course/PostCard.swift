import SwiftUI
import CryptoKit

/// بطاقة المساهمة: الصورة والاسم والتاريخ (نسبيّ ⇄ رقميّ)، وشارة «منقولة»، و👍/👎، و⋮،
/// ثم المتن بحسب القسم. مطويّة افتراضيًّا وتتوسّع.
struct PostCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.horizontalSizeClass) private var hSize
    @Environment(\.theme) private var theme
    let post: Post
    let store: CourseStore
    let course: Course
    let community: Community
    @Binding var showAccount: Bool

    @State private var expanded = false
    @State private var absoluteDate = false
    @State private var reported = false
    @State private var openPack = false
    @State private var error: String? = nil
    @State private var confirmDelete = false

    private var isMine: Bool { post.uid != nil && post.uid == model.session.uid }

    var body: some View {
        // «المادة» و«الغياب والتأخير» صفٌّ على الخلفية مباشرةً كالموقع (‎.post-yt‎) — لا مربّع
        if let sec = post.section, [PostSection.info, .abs, .grade, .srcU, .srcP].contains(sec) { infoRow } else { card }
    }

    // MARK: «المادة» كالموقع: على أرض الصفحة مباشرةً بلا مستطيل (‎.post.pk--info .post-yt‎)
    //   الصورة عمودٌ جانبيّ · [الاسم · التاريخ · مثبّتة] ثمّ الكبسولات الذهبيّة والوصف المقصوص بسهمه، ثمّ الإبهامان
    //   · وفي الطرف الآخر دائرة الاكتمال والنقاط الثلاث

    private var infoRow: some View {
        let d = InfoData(post.data)
        let absD = AbsView(post.data)
        let gD = GradeData(post.data)
        let sD = SourcesData(post.data, channel: post.section ?? .srcU)
        let isSrc = post.section == .srcU || post.section == .srcP
        // ‎srcCompleteness‎: نصٌّ مكتوب (٥٠٪) + ملفٌّ مرفق (٥٠٪)
        let done = post.section == .abs ? absD.completeness : post.section == .grade ? min(100, gD.total) / 100
            : isSrc ? (sD.text?.isEmpty == false ? 0.5 : 0) + (sD.files.isEmpty ? 0 : 0.5) : d.completeness
        // قواعد الموقع (عمود القراءة): الصورة ٤٦ والفجوة ١٤ والحشوة ٢٢ على الآيباد — ٤٠ و١٦ على الآيفون
        return HStack(alignment: .top, spacing: compact ? 10 : 14) {
            PostAvatar(post: post, size: compact ? 40 : 46)
            VStack(alignment: .leading, spacing: compact ? 6 : 5) {
                if post.isPinned {
                    HStack(spacing: 3) {
                        Image(systemName: "pin.fill").font(.system(size: 8, weight: .bold))
                        Text(L("مثبّتة", "Pinned")).font(.postText(size: 10.5, weight: .heavy))
                    }
                    .foregroundStyle(theme.gold)
                    .padding(.horizontal, 7).frame(height: 18)
                    .background(RoundedRectangle(cornerRadius: 7).fill(theme.gold.opacity(0.16)))
                }
                meta
                switch post.section ?? .info {
                case .abs: AbsPeek(data: absD)
                case .grade: GradePeek(data: gD)
                case .srcU, .srcP: SourcesPeek(data: sD, expanded: $expanded)
                default: InfoPeek(data: d, course: course, expanded: $expanded)
                }
                reactRow(completeness: compact ? done : nil)
                    .padding(.top, compact ? 0 : 4)
                if let error { Text(error).font(.plex(.caption)).foregroundStyle(Theme.danger) }
            }
            .frame(maxWidth: compact ? .infinity : 820, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.trailing, compact ? 0 : 76)
        // الآيباد: دائرة الاكتمال (٢٠ باهتة) والنقاط في الطرف، بمحاذاة منتصف المساهمة كالموقع (‎top:50%‎)
        .overlay(alignment: .trailing) {
            if !compact {
                HStack(spacing: 10) {
                    CompletenessDot(value: done).frame(width: 20, height: 20).opacity(0.4)
                    menu(vertical: true)
                }
            }
        }
        .padding(.vertical, compact ? 10 : 22)
        .padding(.horizontal, 4)
        .confirmationDialog(L("حذف مشاركتي؟", "Delete my contribution?"), isPresented: $confirmDelete, titleVisibility: .visible) {
            Button(L("حذف", "Delete"), role: .destructive) { Task { do { try await store.delete(post) } catch { self.error = error.localizedDescription } } }
        }
    }

    /// الاسم ثمّ «• قبل …» (يُبدَّل بالتاريخ الكامل بالضغط)
    private var meta: some View {
        HStack(alignment: .firstTextBaseline, spacing: compact ? 6 : 7) {
            // شارة الوضع قبل الاسم لصاحب المساهمة وحده — أيقونة الموقع بلونها (‎pstPostBadge‎): غير مدرجة خضراء،
            // عامّة زرقاء، خاصّة بلون النصّ الثانويّ — وبلا وضعٍ مسجَّل فهي خاصّة كالموقع
            if isMine {
                let v = Visibility(rawValue: post.st ?? "") ?? .priv
                Image("pst-\(v.rawValue)", bundle: .app).renderingMode(.template).resizable().frame(width: 12, height: 12)
                    .foregroundStyle(v == .unlist ? Color(hex: 0x48a05e) : v == .pub ? Color(hex: 0x3f8fb8) : theme.inkSoft)
                    .padding(.horizontal, 2)
                    .padding(.trailing, -4.5)
                    .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + 4 }
                    .accessibilityLabel(v.title.now)
            }
            Text(post.authorName).font(.display(size: compact ? 15 : 16, weight: .bold)).foregroundStyle(theme.ink).lineLimit(1)
            if let date = post.date {
                Button { absoluteDate.toggle() } label: {
                    HStack(spacing: 4) {
                        Circle().strokeBorder(theme.inkSoft, lineWidth: 1).frame(width: 5, height: 5)
                        Text(verbatim: absoluteDate ? SiteDate.absolute(date) : SiteDate.ago(date))
                            .font(.postText(size: compact ? 11 : 12.5, weight: .medium)).foregroundStyle(theme.inkSoft.opacity(compact ? 1 : 0.8))
                    }
                }
                .buttonStyle(.plain)
            }
            // على الآيفون: النقاط الثلاث أفقيّةً صغيرةً بعد الوقت
            if compact { menu(vertical: false, small: true) }
        }
    }

    private var compact: Bool { hSize == .compact }

    /// إبهاما مفيد/غير مفيد: أيقونةٌ مباشرة بلا مربّع وعددها جنبها (ودائرة الاكتمال بعدهما على الآيفون)
    private func reactRow(completeness: Double?) -> some View {
        HStack(spacing: 18) {
            Button {
                guard model.session.isSignedIn else { showAccount = true; return }
                Task { do { try await store.toggleLike(post) } catch { self.error = error.localizedDescription } }
            } label: {
                HStack(spacing: 5) {
                    // إبهام الموقع نفسه (خطّيّ ١٫٧)، والعدد بوزنٍ هادئ — باهتان حتى يُختارا
                    Image("thumb-up", bundle: .app).renderingMode(.template).resizable().frame(width: 16, height: 16).opacity(0.8)
                    Text(verbatim: "\(post.likes ?? 0)").font(.postText(size: 12, weight: .medium)).monospacedDigit()
                }
                .foregroundStyle(post.liked ? (theme.isDark ? Color(hex: 0x9fd0d8) : Color(hex: 0x2c5e65)).opacity(0.8) : theme.inkSoft.opacity(0.55))
            }
            .buttonStyle(.plain)
            .disabled(isMine)
            .accessibilityLabel(L("مفيد", "Helpful"))
            .sensoryFeedback(.impact(weight: .light), trigger: post.liked)
            let down = store.dislikes.contains(post.id)
            Button { store.toggleDislike(post) } label: {
                HStack(spacing: 5) {
                    Image("thumb-down", bundle: .app).renderingMode(.template).resizable().frame(width: 16, height: 16).opacity(0.8)
                    Text(verbatim: "\(down ? 1 : 0)").font(.postText(size: 12, weight: .medium)).monospacedDigit()
                }
                .foregroundStyle(down ? (theme.isDark ? Color(hex: 0xeaa3ae) : Color(hex: 0xc2596a)).opacity(0.8) : theme.inkSoft.opacity(0.55))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L("غير مفيد", "Not helpful"))
            if let completeness { CompletenessDot(value: completeness) }
        }
        .padding(.top, 3)
    }

    private func menu(vertical: Bool, small: Bool = false) -> some View {
        Menu {
            if isMine {
                Button(role: .destructive) { confirmDelete = true } label: { Label(L("حذف مشاركتي", "Delete my contribution"), systemImage: "trash") }
            } else {
                Button { reported = true } label: { Label(reported ? L("تم الإبلاغ ✓", "Reported ✓") : L("إبلاغ", "Report"), systemImage: "flag") }
                    .disabled(reported)
            }
        } label: {
            Image(systemName: "ellipsis").font(.system(size: small ? 12 : 16, weight: .bold))
                .rotationEffect(.degrees(vertical ? 90 : 0))
                .foregroundStyle(theme.inkSoft).frame(width: small ? 24 : 28, height: small ? 20 : 32)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(L("خيارات", "Options"))
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 10) {
            header
            bodyView
            footer
            if let error { Text(error).font(.plex(.caption)).foregroundStyle(Theme.danger) }
        }
        .padding(14)
        .surfaceCard()
        .overlay(alignment: .topLeading) {
            if post.isPinned {
                Image(systemName: "pin.fill").font(.system(size: 11)).foregroundStyle(theme.gold).padding(8)
            }
        }
        .fullScreenCover(isPresented: $openPack) {
            PackView(post: post, course: course, community: community, store: store)
                .themed(.community(community))
        }
        .confirmationDialog(L("حذف مشاركتي؟", "Delete my contribution?"), isPresented: $confirmDelete, titleVisibility: .visible) {
            Button(L("حذف", "Delete"), role: .destructive) { Task { do { try await store.delete(post) } catch { self.error = error.localizedDescription } } }
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            AvatarView(name: post.u?.name, img: post.u?.img, size: 36)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(post.authorName).font(.plex(.subheadline, weight: .bold)).foregroundStyle(theme.ink).lineLimit(1)
                    if post.isImported {
                        Text(L("منقولة", "Imported")).font(.plex(size: 10, weight: .bold)).padding(.horizontal, 6).frame(height: 18)
                            .background(Capsule().fill(theme.ink.opacity(0.08))).foregroundStyle(theme.inkSoft)
                    }
                    if isMine, let st = post.st, let v = Visibility(rawValue: st), v != .pub {
                        Text(v.title.now).font(.plex(size: 10, weight: .bold)).padding(.horizontal, 6).frame(height: 18)
                            .background(Capsule().fill(theme.gold.opacity(0.2))).foregroundStyle(theme.ink)
                    }
                }
                if let d = post.date {
                    Button { absoluteDate.toggle() } label: {
                        Text(verbatim: absoluteDate ? SiteDate.absolute(d) : SiteDate.ago(d))
                            .font(.plex(.caption)).foregroundStyle(theme.inkSoft)
                    }
                    .buttonStyle(.plain)
                }
            }
            Spacer()
            Menu {
                if isMine {
                    Button(role: .destructive) { confirmDelete = true } label: { Label(L("حذف مشاركتي", "Delete my contribution"), systemImage: "trash") }
                } else {
                    Button { reported = true } label: { Label(reported ? L("تم الإبلاغ ✓", "Reported ✓") : L("إبلاغ", "Report"), systemImage: "flag") }
                        .disabled(reported)
                }
                ShareLink(item: URL(string: "https://acdemia.com/\(community == .maslakh ? "Almaslakh" : community == .mudarraj ? "Almudarraj" : "TheHive")/")!) {
                    Label(L("مشاركة", "Share"), systemImage: "square.and.arrow.up")
                }
            } label: {
                Image(systemName: "ellipsis").font(.system(size: 15, weight: .bold)).foregroundStyle(theme.inkSoft).frame(width: 32, height: 32)
            }
            .accessibilityLabel(L("خيارات", "Options"))
        }
    }

    @ViewBuilder private var bodyView: some View {
        switch post.section {
        case .info: InfoBody(data: InfoData(post.data), expanded: $expanded)
        case .abs: AbsenceBody(policy: AbsencePolicy(post.data))
        case .grade: GradeBody(data: GradeData(post.data))
        case .srcU, .srcP: SourcesBody(data: SourcesData(post.data, channel: post.section!), expanded: $expanded)
        case .cards, .videos: PackSummaryBody(pack: PackData(post.data, videosPost: post.section == .videos ? post.data : nil)) { openPack = true }
        case .lessons:
            ForEach(Array((post.data?["items"]?.array ?? []).enumerated()), id: \.offset) { _, it in
                Text("\(it["num"]?.string ?? "") · \(it["name"]?.string ?? "")").font(.plex(.subheadline)).foregroundStyle(theme.ink)
            }
        default: EmptyView()
        }
    }

    private var footer: some View {
        HStack(spacing: 14) {
            Button {
                guard model.session.isSignedIn else { showAccount = true; return }
                Task { do { try await store.toggleLike(post) } catch { self.error = error.localizedDescription } }
            } label: {
                Label("\(post.likes ?? 0)", systemImage: post.liked ? "hand.thumbsup.fill" : "hand.thumbsup")
                    .font(.plex(.footnote, weight: .bold)).monospacedDigit()
                    .foregroundStyle(post.liked ? theme.gold : theme.inkSoft)
            }
            .buttonStyle(.plain)
            .disabled(isMine)
            .accessibilityLabel(L("مفيد", "Helpful"))
            .sensoryFeedback(.impact(weight: .light), trigger: post.liked)

            Button { store.toggleDislike(post) } label: {
                Image(systemName: store.dislikes.contains(post.id) ? "hand.thumbsdown.fill" : "hand.thumbsdown")
                    .font(.plex(.footnote, weight: .bold)).foregroundStyle(theme.inkSoft)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L("غير مفيد", "Not helpful"))
            Spacer()
            if post.section == .info || post.section == .srcU || post.section == .srcP {
                Button(expanded ? L("طيّ", "Collapse") : L("توسيع", "Expand")) { withAnimation(Motion.morph) { expanded.toggle() } }
                    .font(.plex(.caption, weight: .bold)).foregroundStyle(theme.tintText)
            }
        }
    }
}

// MARK: - متون الأقسام

struct InfoBody: View {
    @Environment(\.theme) private var theme
    let data: InfoData
    @Binding var expanded: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            FlowLayout(spacing: 6) {
                if let t = data.typeLabel { tag(t, "brain.head.profile") }
                if let l = data.langLabel { tag(l, "character.bubble") }
                if let r = data.rel { tag(L("الترابط بالمنهج \(r)%", "Syllabus match \(r)%"), "link") }
                if let b = data.book, !b.isEmpty { tag(b, "book.closed") }
            }
            if let d = data.desc {
                Text(d).font(.plex(.subheadline, weight: .regular)).foregroundStyle(theme.ink)
                    .lineLimit(expanded ? nil : 5)
                    .multilineTextAlignment(.leading)
            }
        }
    }
    private func tag(_ s: String, _ sym: String) -> some View {
        Label(s, systemImage: sym).font(.plex(.caption, weight: .semibold)).padding(.horizontal, 8).frame(height: 24)
            .background(Capsule().fill(theme.ink.opacity(0.06))).foregroundStyle(theme.ink)
    }
}

struct AbsenceBody: View {
    @Environment(\.theme) private var theme
    let policy: AbsencePolicy
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 6) {
                row(L("غيابات مجانية", "Free absences"), "\(policy.free)")
                row(L("الخصم يبدأ في الغياب", "Deduction starts at absence"), "\(policy.dedFrom)")
                row(L("الخصم لكل غياب", "Deduction per absence"), "\(policy.dedAmt.formatted())%")
                row(L("DN عند الغياب رقم", "DN at absence #"), "\(policy.dn)")
                row(L("كم تأخير يعادل غيابًا", "Lates per absence"), "\(policy.late)")
            }
            AbsenceBeads(policy: policy, used: 0)
        }
    }
    private func row(_ k: String, _ v: String) -> some View {
        GridRow {
            Text(k).font(.plex(.footnote, weight: .medium)).foregroundStyle(theme.inkSoft)
            Text(v).font(.plex(.subheadline, weight: .bold)).monospacedDigit().foregroundStyle(theme.ink)
        }
    }
}

/// شريط الخرز: مجانيّ ⇐ خصم ⇐ حرمان، ويُشطب ما استُهلك
struct AbsenceBeads: View {
    @Environment(\.theme) private var theme
    let policy: AbsencePolicy
    let used: Int
    var body: some View {
        HStack(spacing: 4) {
            ForEach(1...max(1, policy.dn), id: \.self) { i in
                let color: Color = i >= policy.dn ? Theme.danger : (i >= policy.dedFrom ? Theme.warn : Color(hex: 0x2fdcbf))
                Circle().fill(color.opacity(i <= used ? 0.25 : 0.9)).frame(width: 12, height: 12)
                    .overlay { if i <= used { Image(systemName: "xmark").font(.system(size: 7, weight: .black)).foregroundStyle(theme.ink) } }
            }
        }
        .accessibilityLabel(L("خرز الغياب", "Absence beads"))
    }
}

struct GradeBody: View {
    @Environment(\.theme) private var theme
    let data: GradeData
    static let colors: [Color] = ([0xe57fc4, 0x5b9cf0, 0xe7c66f, 0x5cc08a, 0xa98bf5, 0xee6a7b, 0x2fdcbf, 0xb5d46a] as [UInt32]).map { Color(hex: $0) }
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            GeometryReader { g in
                HStack(spacing: 2) {
                    ForEach(data.items) { it in
                        let w: CGFloat = g.size.width * CGFloat(it.pct / max(100, data.total))
                        Rectangle().fill(Self.colors[it.id % Self.colors.count]).frame(width: max(2, w))
                    }
                }
            }
            .frame(height: 12).clipShape(Capsule())
            ForEach(data.items) { it in
                HStack {
                    Circle().fill(Self.colors[it.id % Self.colors.count]).frame(width: 8, height: 8)
                    Text(it.name).font(.plex(.footnote, weight: .medium)).foregroundStyle(theme.ink)
                    Spacer()
                    Text("\(it.pct.formatted())%").font(.plex(.footnote, weight: .bold)).monospacedDigit().foregroundStyle(theme.ink)
                }
            }
            HStack {
                Text(L("طريقة التقييم", "Grading")).font(.plex(.caption)).foregroundStyle(theme.inkSoft)
                Text(data.methodLabel).font(.plex(.caption, weight: .bold)).foregroundStyle(theme.ink)
                Spacer()
                Text(data.total >= 99.5 ? L("اكتمل التوزيع ✓", "Complete ✓") : L("المتبقي \(Int(100 - data.total))%", "\(Int(100 - data.total))% left"))
                    .font(.plex(.caption, weight: .bold)).foregroundStyle(data.total >= 99.5 ? Theme.ok : Theme.warn)
            }
            if let n = data.note { Text(n).font(.plex(.footnote)).foregroundStyle(theme.inkSoft) }
        }
    }
}

struct SourcesBody: View {
    @Environment(\.theme) private var theme
    @Environment(\.openURL) private var openURL
    let data: SourcesData
    @Binding var expanded: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text(data.channel == .srcU ? L("للفهم", "To understand") : L("للممارسة", "To practise"))
                    .font(.plex(size: 10, weight: .bold)).padding(.horizontal, 6).frame(height: 18)
                    .background(Capsule().fill(Color(hex: 0x5cc08a).opacity(0.2))).foregroundStyle(theme.ink)
                if let t = data.title { Text(t).font(.plex(.subheadline, weight: .bold)).foregroundStyle(theme.ink) }
            }
            if let t = data.text { Text(t).font(.plex(.subheadline, weight: .regular)).foregroundStyle(theme.ink).lineLimit(expanded ? nil : 4) }
            ForEach(data.files) { f in
                Button {
                    if let u = APIClient.assetURL(f.url) { openURL(u) }
                } label: {
                    Label(f.name, systemImage: f.isLink ? "link" : "doc")
                        .font(.plex(.footnote, weight: .semibold)).lineLimit(1)
                        .padding(.horizontal, 10).frame(height: 32)
                        .background(Capsule().fill(theme.ink.opacity(0.06)))
                }
                .buttonStyle(.plain)
                .foregroundStyle(theme.ink)
                .disabled(f.url == nil || (f.url ?? "").hasPrefix("data:"))
            }
        }
    }
}

/// صفّ «الميدان» المطويّ: إطارٌ لكل مساحة بعددها البطل، ومنه تُفتح المساهمة
struct PackSummaryBody: View {
    @Environment(\.theme) private var theme
    let pack: PackData
    var open: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(pack.title ?? L("ملخصات وبنوك", "Summaries & banks")).font(.plex(.headline)).foregroundStyle(theme.ink)
                Spacer()
                Text(pack.price.map { $0 > 0 ? "\(Int($0)) ر.س" : L("مجانية", "Free") } ?? L("مجانية", "Free"))
                    .font(.plex(.caption, weight: .bold)).padding(.horizontal, 8).frame(height: 22)
                    .background(Capsule().fill(Theme.ok.opacity(0.18))).foregroundStyle(theme.ink)
            }
            HStack(spacing: 8) {
                frame(.references, hero: pack.references.count, detail: pack.references.reduce(0) { $0 + ($1.pages ?? 0) }.description + " " + L("صفحة", "pages"))
                frame(.summary, hero: pack.summaryCount, detail: "\(pack.summary.folders) " + L("مجلد", "folders"))
                frame(.bank, hero: pack.bankCount, detail: "\(pack.bank.folders) " + L("مجلد", "folders"))
                frame(.videos, hero: pack.videos.videos.count, detail: L("فيديو", "videos"))
            }
            Button(action: open) {
                Text(L("افتح المساهمة", "Open contribution")).font(.plex(.subheadline, weight: .bold))
                    .frame(maxWidth: .infinity).frame(height: 42)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(theme.tint))
                    .foregroundStyle(.white)
            }
            .pressable()
        }
    }

    private func frame(_ a: PackArea, hero: Int, detail: String) -> some View {
        VStack(spacing: 4) {
            SiteIcon(name: a.siteIcon, size: 16).foregroundStyle(Theme.color(a))
            Text("\(hero)").font(.plex(.headline)).monospacedDigit().foregroundStyle(theme.ink)
            Text(a.title.now).font(.plex(size: 10, weight: .bold)).foregroundStyle(theme.inkSoft)
            Text(detail).font(.plex(size: 9, weight: .medium)).foregroundStyle(theme.inkSoft).lineLimit(1)
        }
        .frame(maxWidth: .infinity).padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 12).fill(Theme.color(a).opacity(0.10)))
        .opacity(hero == 0 ? 0.5 : 1)
    }
}

// MARK: - الدكاترة

/// «الدكاترة»: المساهمات نفسها تحت القسم (كالمادة: على الأرض بلا مستطيل) — واختيار الدكتور والترم والبحث في ورقة الفلاتر.
/// بلا دكتورٍ مختار تظهر مساهمات الدكاترة كلّهم
struct DoctorsList: View {
    @Environment(\.theme) private var theme
    @Environment(AppModel.self) private var model
    let store: CourseStore
    let course: Course
    let sort: CourseStore.Sort
    @Binding var query: String
    @Binding var term: String?
    @Binding var doctor: String?

    static func entries(_ store: CourseStore, sort: CourseStore.Sort, query: String, term: String?, doctor: String?) -> [(group: DoctorGroup, post: Post, entry: DoctorEntry)] {
        let groups = store.doctors.filter { g in
            (doctor == nil || g.key == doctor) && ArabicSearch.matches(query, in: g.name)
                && (term.map { DoctorTerms.teaches(store.key, doctor: g.name, term: $0) } ?? true)
        }
        let xs = groups.flatMap { g in g.entries.map { (group: g, post: $0.post, entry: $0.entry) } }
        return xs.sorted { a, b in
            if a.post.isPinned != b.post.isPinned { return a.post.isPinned }
            switch sort {
            case .best: return (a.post.likes ?? 0) != (b.post.likes ?? 0) ? (a.post.likes ?? 0) > (b.post.likes ?? 0) : (a.post.ts ?? 0) > (b.post.ts ?? 0)
            case .newest: return (a.post.ts ?? 0) > (b.post.ts ?? 0)
            }
        }
    }

    var body: some View {
        let xs = Self.entries(store, sort: sort, query: query, term: term, doctor: doctor)
        LazyVStack(spacing: 4) {
            if xs.isEmpty {
                EmptyHint(symbol: "person.crop.rectangle", title: L("لا مساهمات بهذه الفلاتر", "No contributions match"))
            }
            ForEach(Array(xs.enumerated()), id: \.offset) { _, x in
                DoctorEntryRow(group: x.group, post: x.post, entry: x.entry, store: store,
                               onDoctor: { withAnimation(Motion.morph) { doctor = (doctor == x.group.key ? nil : x.group.key) } })
            }
        }
        .padding(.horizontal, 14)
    }
}

/// مساهمةٌ عن دكتور: الكاتب وتاريخه، ثمّ كبسولة الدكتور (اسمه وتقييمه — ضغطُها يقصر القائمة عليه)،
/// ثمّ التقييمان والإيميل، والانطباع مقصوصًا بسهمه، والإبهامان
struct DoctorEntryRow: View {
    @Environment(\.theme) private var theme
    @Environment(\.horizontalSizeClass) private var hSize
    let group: DoctorGroup
    let post: Post
    let entry: DoctorEntry
    let store: CourseStore
    var onDoctor: () -> Void
    @State private var expanded = false
    @State private var absoluteDate = false
    /// كلّ كبسولةٍ تفتح منبثقة الدكتور الجامعة لمعلوماته كلّها (كالموقع: ‎data-dri‎) — لا فلترًا
    @State private var drPop = false
    /// الفترة المكتبيّة المعروضة الآن في كبسولتها (كالموقع: ‎hourIdx‎)
    @State private var hourIdx = 0

    @Environment(AppModel.self) private var model
    private var isMine: Bool { post.uid != nil && post.uid == model.session.uid }

    private func openDr() { var t = Transaction(); t.disablesAnimations = true; withTransaction(t) { drPop = true } }

    var body: some View {
        // قواعد عمود القراءة نفسها التي في «المادة» (كلّ ما هو مشترك واحد): الصورة ٤٦ والفجوة ١٤ والحشوة ٢٢ على الآيباد
        let compact = hSize == .compact
        return HStack(alignment: .top, spacing: compact ? 10 : 14) {
            PostAvatar(post: post, size: compact ? 40 : 46)
            VStack(alignment: .leading, spacing: compact ? 6 : 5) {
                HStack(alignment: .firstTextBaseline, spacing: compact ? 6 : 7) {
                    if isMine {
                        let v = Visibility(rawValue: post.st ?? "") ?? .priv
                        Image("pst-\(v.rawValue)", bundle: .app).renderingMode(.template).resizable().frame(width: 12, height: 12)
                            .foregroundStyle(v == .unlist ? Color(hex: 0x48a05e) : v == .pub ? Color(hex: 0x3f8fb8) : theme.inkSoft)
                            .padding(.horizontal, 2).padding(.trailing, -4.5)
                            .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + 4 }
                            .accessibilityLabel(v.title.now)
                    }
                    Text(post.authorName).font(.display(size: compact ? 15 : 16, weight: .bold)).foregroundStyle(theme.ink).lineLimit(1)
                    if let d = post.date {
                        Button { absoluteDate.toggle() } label: {
                            HStack(spacing: 4) {
                                Circle().strokeBorder(theme.inkSoft, lineWidth: 1).frame(width: 5, height: 5)
                                Text(verbatim: absoluteDate ? SiteDate.absolute(d) : SiteDate.ago(d))
                                    .font(.postText(size: compact ? 11 : 12.5, weight: .medium)).foregroundStyle(theme.inkSoft.opacity(compact ? 1 : 0.8))
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
                FlowLayout(spacing: 6) {
                    Button(action: openDr) {
                        // الدكتور: صورته الدائريّة الصغيرة يمين اسمه داخل الكبسولة (‎.dr-badge‎)
                        HStack(spacing: 5) {
                            AvatarView(name: group.name, img: group.img, size: 17)
                            Text(group.name).font(.postText(size: 11, weight: .heavy)).foregroundStyle(cs.value).lineLimit(1)
                        }
                        .calmChip(dark: theme.isDark)
                    }
                    .buttonStyle(.plain)
                    // ترتيب الموقع: الإيميل ← الساعات المكتبيّة ← المكتب ← الشرح ← التصحيح
                    if let em = entry.email, !em.isEmpty {
                        pill(Image(systemName: "envelope"), em).contentShape(Capsule()).onTapGesture(perform: openDr)
                    }
                    if !entry.hours.isEmpty { hoursChip }
                    Group {
                        let office = [entry.building, entry.room].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
                        if !office.isEmpty { field(L("المكتب", "Office"), office) }
                        if let t = entry.teach { mini(L("الشرح", "Teaching"), t) }
                        if let g = entry.grade { mini(L("التصحيح", "Grading"), g) }
                    }
                    .contentShape(Capsule())
                    .onTapGesture(perform: openDr)
                }
                .fullScreenCover(isPresented: $drPop) {
                    DoctorPopup(name: group.name, img: group.img, entry: entry)
                        .presentationBackground(Color.black.opacity(0.45))
                }
                if let rv = entry.review, !rv.isEmpty {
                    ClampedText(text: rv, lines: 2, size: compact ? 15 : 17, lineSpacing: compact ? 5 : 12, expanded: $expanded)
                }
                HStack(spacing: 18) {
                    Button { Task { try? await store.toggleLike(post) } } label: {
                        HStack(spacing: 5) {
                            Image("thumb-up", bundle: .app).renderingMode(.template).resizable().frame(width: 16, height: 16).opacity(0.8)
                            Text(verbatim: "\(post.likes ?? 0)").font(.postText(size: 12, weight: .medium)).monospacedDigit()
                        }
                        .foregroundStyle(post.liked ? (theme.isDark ? Color(hex: 0x9fd0d8) : Color(hex: 0x2c5e65)).opacity(0.8) : theme.inkSoft.opacity(0.55))
                    }
                    .buttonStyle(.plain)
                    let down = store.dislikes.contains(post.id)
                    Button { store.toggleDislike(post) } label: {
                        HStack(spacing: 5) {
                            Image("thumb-down", bundle: .app).renderingMode(.template).resizable().frame(width: 16, height: 16).opacity(0.8)
                            Text(verbatim: "\(down ? 1 : 0)").font(.postText(size: 12, weight: .medium)).monospacedDigit()
                        }
                        .foregroundStyle(down ? (theme.isDark ? Color(hex: 0xeaa3ae) : Color(hex: 0xc2596a)).opacity(0.8) : theme.inkSoft.opacity(0.55))
                    }
                    .buttonStyle(.plain)
                }
                .padding(.top, compact ? 3 : 4)
            }
            .frame(maxWidth: compact ? .infinity : 820, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.trailing, compact ? 0 : 76)
        .padding(.vertical, compact ? 10 : 22)
        .padding(.horizontal, 4)
    }

    private var cs: CalmChipStyle { CalmChipStyle(dark: theme.isDark) }

    private func mini(_ k: String, _ v: Double) -> some View {
        HStack(spacing: 4) {
            Text(k).font(.postText(size: 11, weight: .semibold)).foregroundStyle(cs.label)
            Text(verbatim: v.formatted(.number.precision(.fractionLength(0...1))) + "/10").font(.postText(size: 11, weight: .heavy)).foregroundStyle(cs.value)
        }
        .calmChip(dark: theme.isDark)
    }

    private func field(_ k: String, _ v: String) -> some View {
        HStack(spacing: 4) {
            Text(k).font(.postText(size: 11, weight: .semibold)).foregroundStyle(cs.label)
            Text(verbatim: v).font(.postText(size: 11, weight: .heavy)).foregroundStyle(cs.value).lineLimit(1)
        }
        .calmChip(dark: theme.isDark)
    }

    /// «الساعات المكتبيّة»: فترةٌ واحدة، وإن تعدّدت فسهمان وعدّاد (كالموقع ‎.hbadge‎)
    private var hoursChip: some View {
        let total = entry.hours.count
        let i = hourIdx % total
        return HStack(spacing: 4) {
            Text(L("الساعات المكتبيّة", "Office hours")).font(.postText(size: 11, weight: .semibold)).foregroundStyle(cs.label)
                .lineLimit(1).onTapGesture(perform: openDr)
            if total > 1 {
                HStack(spacing: 0) {
                    arrow("arrowtriangle.up.fill") { hourIdx = (i + 1) % total }
                    arrow("arrowtriangle.down.fill") { hourIdx = (i + total - 1) % total }
                }
                HStack(spacing: 1) {
                    Text(verbatim: "\(i + 1)")
                    Text(verbatim: "/")
                    Text(verbatim: "\(total)")
                }
                .font(.postText(size: 10, weight: .semibold)).monospacedDigit().foregroundStyle(cs.label)
            }
            Text(verbatim: entry.hours[i].label).font(.postText(size: 11, weight: .heavy)).foregroundStyle(cs.value)
                .lineLimit(1).onTapGesture(perform: openDr)
        }
        .calmChip(dark: theme.isDark)
    }

    private func arrow(_ symbol: String, _ step: @escaping () -> Void) -> some View {
        Button(action: step) {
            Image(systemName: symbol).font(.system(size: 7, weight: .bold)).foregroundStyle(cs.value)
                .frame(width: 18, height: 24).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func pill(_ i: Image, _ t: String) -> some View {
        HStack(spacing: 4) {
            Text(L("الإيميل", "Email")).font(.postText(size: 11, weight: .semibold)).foregroundStyle(cs.label)
            Text(t).font(.postText(size: 11, weight: .heavy)).foregroundStyle(cs.value).lineLimit(1)
                .environment(\.layoutDirection, .leftToRight)
        }
        .calmChip(dark: theme.isDark)
    }
}

/// ملخّص «المادة» كالموقع: كبسولاتٌ ذهبيّة (الكتاب بغلافه · لغة المادة · نوعيّتها · نسبة الترابط · المواضيع)
/// ثمّ الوصف مقصوصًا عند ‎150‎ حرفًا على حدّ كلمة بـ«…» وسهمٌ صغيرٌ لصقه يوسّعه
struct InfoPeek: View {
    @Environment(\.theme) private var theme
    @Environment(\.horizontalSizeClass) private var hSize
    let data: InfoData
    let course: Course
    @Binding var expanded: Bool
    /// منبثقتا الموقع (‎openChip‎): «الكتاب» كتابٌ كبيرٌ واسمه ونسخه، و«المواضيع» قائمتها كاملة
    @State private var pop: InfoPopKind?

    private var chips: [(String?, String, String?)] {
        var c: [(String?, String, String?)] = []
        if data.book?.isEmpty == false || data.bookImg?.isEmpty == false { c.append((nil, data.book ?? "", data.bookImg)) }
        if let l = data.langLabel { c.append((L("لغة المادة", "Language"), l, nil)) }
        if let t = data.typeLabel { c.append((L("نوعية المادة", "Course type"), t, nil)) }
        if let r = data.rel, r > 0 { c.append((L("نسبة الترابط بالمنهج", "Curriculum connection"), "\(r)%", nil)) }
        if data.topics > 0 { c.append((L("مواضيع المادة", "Course topics"), L("\(data.topics) موضوع", "\(data.topics) topics"), nil)) }
        return c
    }

    var body: some View {
        content
            .fullScreenCover(item: $pop) { k in
                InfoPopup(kind: k, data: data, course: course)
                    .presentationBackground(Color.black.opacity(0.45))
            }
    }

    @ViewBuilder private var content: some View {
        let full = data.desc ?? ""
        VStack(alignment: .leading, spacing: 6) {
            if !chips.isEmpty {
                FlowLayout(spacing: 6) {
                    ForEach(Array(chips.enumerated()), id: \.offset) { _, c in
                        // الكتاب والمواضيع يُضغطان (منبثقة)، واللغة والنوعيّة والترابط كلمةٌ تُقرأ في مكانها كالموقع
                        let kind: InfoPopKind? = c.0 == nil ? .book : (c.0 == L("مواضيع المادة", "Course topics") ? .topics : nil)
                        if let kind {
                            Button { var t = Transaction(); t.disablesAnimations = true; withTransaction(t) { pop = kind } } label: { chip(c.0, c.1, c.2) }
                                .buttonStyle(.plain)
                        } else {
                            chip(c.0, c.1, c.2)
                        }
                    }
                }
            }
            if !full.isEmpty {
                // القصّ بالأسطر لا بعدد الحروف: يُقاس النصّ على عرضه الفعليّ ويوقَف عند آخر كلمةٍ تتّسع
                // مع «…» والسهم في السطر الأخير — سطران على الآيباد (كالموقع) وثلاثة على الآيفون
                ClampedText(text: full, lines: 2,   // سطرا الكمبيوتر، في كلّ جهاز
                            size: hSize == .compact ? 15 : 17, lineSpacing: hSize == .compact ? 5 : 12, expanded: $expanded)
            } else if chips.isEmpty {
                Text(L("لا توجد معلومات بعد", "No information yet")).font(.postText(size: 14)).foregroundStyle(theme.inkSoft)
            }
        }
    }

    /// الكبسولة الذهبيّة (‎.peek-chip--mat‎): ذهبٌ بحبرٍ كحليّ، عنوانٌ خفيفٌ وقيمةٌ عريضة
    private func chip(_ label: String?, _ value: String, _ img: String?) -> some View {
        HStack(spacing: 5) {
            if let img, let url = APIClient.assetURL(img) {
                RemoteImage(url: url) { Color(hex: 0x2c5e65) }
                    .frame(width: 13, height: 17).clipShape(RoundedRectangle(cornerRadius: 1.5))
                    .shadow(color: .black.opacity(0.25), radius: 1.5, y: 1)
            } else if label == nil {
                Image(systemName: "book.closed.fill").font(.system(size: 10))
            }
            if let label { Text(label).font(.postText(size: 11, weight: .semibold)).foregroundStyle(CalmChipStyle(dark: theme.isDark).label) }
            if !value.isEmpty { Text(value).font(.postText(size: 11, weight: .heavy)).foregroundStyle(CalmChipStyle(dark: theme.isDark).value).lineLimit(1).truncationMode(.tail) }
        }
        .foregroundStyle(CalmChipStyle(dark: theme.isDark).value)
        .calmChip(dark: theme.isDark)
    }
}

/// دائرة الاكتمال كالموقع (‎.cc-liquid‎): مسارٌ خافتٌ بحدٍّ رفيع، والسائل يرتفع فيها بقدر ما اكتمل بحافّةٍ مويهة،
/// وهي كلّها خافتةٌ (‎opacity .4‎) لا تزاحم المحتوى — بألوان كلّ مجتمعٍ وجلده
struct CompletenessDot: View {
    @Environment(\.theme) private var theme
    @Environment(\.space) private var space
    @Environment(\.horizontalSizeClass) private var hSize
    let value: Double

    private var colors: (track: Color, line: Color, fill: Color) {
        let dark = theme.isDark
        let com = space.community
        let fill: Color = {
            switch com {
            case .hive: return Color(hex: 0xffcc33)
            case .mudarraj: return dark ? theme.gold : Color(hex: 0x5fb0cc)
            default: return dark ? Color(hex: 0xe1c172) : Color(hex: 0xd4a72c)
            }
        }()
        if dark { return (.white.opacity(0.12), .white.opacity(0.22), fill) }
        switch com {
        case .hive: return (Color(hex: 0xf8f4fb), Color(hex: 0xe6dcee), fill)
        case .mudarraj: return (Color(hex: 0xf2f7fa), Color(hex: 0xd3e0e8), fill)
        default: return (Color(hex: 0xf2f5f5), Color(hex: 0xd3dbdb), fill)
        }
    }

    var body: some View {
        let d: CGFloat = hSize == .regular ? 20 : 16
        let c = colors
        let h = d * value
        ZStack(alignment: .bottom) {
            c.track
            if value > 0 {
                ZStack(alignment: .top) {
                    Rectangle().fill(c.fill).frame(height: h)
                    Ellipse().fill(c.fill).frame(height: 4).offset(y: -2)      // حافّة السائل
                }
                .frame(height: h, alignment: .bottom)
            }
        }
        .frame(width: d, height: d)
        .clipShape(Circle())
        .overlay(Circle().strokeBorder(c.line, lineWidth: 1.5))
        .opacity(0.4)
        .accessibilityLabel(L("اكتمال المساهمة \(Int(value * 100))٪", "\(Int(value * 100))% complete"))
    }
}


/// نصٌّ يُقصّ عند عددٍ من الأسطر على عرضه الفعليّ، فيُختم بـ«…» وسهمٍ لصقه يوسّعه (ويطويه)
struct ClampedText: View {
    @Environment(\.theme) private var theme
    @Environment(\.layoutDirection) private var dir
    let text: String
    let lines: Int
    let size: CGFloat
    let lineSpacing: CGFloat
    @Binding var expanded: Bool
    @State private var width: CGFloat = 0

    /// القصّ بمقياس الكمبيوتر لا الجهاز: كمّيّة الكلام الظاهرة هي نفسها في الآيفون والآيباد والموقع —
    /// ما يسعه سطران في عمود القراءة على الكمبيوتر (‎.post-ytmain‎: عرض ٨٢٠ وخطّ ١٧) — ثمّ يلتفّ على عرض الجهاز كيف شاء
    private static var refWidth: CGFloat { Live.num("clamp.width", 820) }
    private static var refSize: CGFloat { Live.num("clamp.size", 17) }
    private var uiFont: UIFont {
        UIFont(name: Typeface.plex.body(.regular), size: size) ?? .systemFont(ofSize: size)
    }

    private func height(_ s: String, _ w: CGFloat) -> CGFloat {
        let p = NSMutableParagraphStyle()
        // القياس بلا تباعد: تكسير الأسطر لا يتعلّق به — وكان القياس يضيف التباعد بعد السطر الأخير أيضًا، فيظنّ السطرين
        // أطول من حدّهما (مع تباعد ١٢ على الآيباد) فيقصّ النصّ إلى كلماتٍ قليلة
        p.lineSpacing = 0
        p.baseWritingDirection = dir == .rightToLeft ? .rightToLeft : .leftToRight
        let r = (s as NSString).boundingRect(with: CGSize(width: w, height: .greatestFiniteMagnitude),
                                              options: [.usesLineFragmentOrigin, .usesFontLeading],
                                              attributes: [.font: uiFont, .paragraphStyle: p], context: nil)
        return ceil(r.height)
    }

    /// عدد الأسطر كما يرصّها النصّ فعلًا (‎TextKit‎) — لا بالارتفاع: سطرٌ عربيّ بحروفٍ إنجليزيّة أو إيموجي أطولُ من
    /// ‎lineHeight‎ فكان القياسُ بالارتفاع يظنّ السطرين ثلاثةً فيقصّ مبكّرًا («Term 132…» وحدها)
    nonisolated private static func lineCount(_ s: String, _ w: CGFloat, font: UIFont, rtl: Bool) -> Int {
        let p = NSMutableParagraphStyle()
        p.baseWritingDirection = rtl ? .rightToLeft : .leftToRight
        let storage = NSTextStorage(string: s, attributes: [.font: font, .paragraphStyle: p])
        let lm = NSLayoutManager()
        let tc = NSTextContainer(size: CGSize(width: w, height: .greatestFiniteMagnitude))
        tc.lineFragmentPadding = 0
        lm.addTextContainer(tc)
        storage.addLayoutManager(lm)
        lm.ensureLayout(for: tc)
        var n = 0, idx = 0
        let g = lm.numberOfGlyphs
        while idx < g {
            var r = NSRange()
            lm.lineFragmentRect(forGlyphAt: idx, effectiveRange: &r)
            idx = max(idx + 1, NSMaxRange(r)); n += 1
        }
        return n
    }

    nonisolated(unsafe) private static let fitCache = NSCache<NSString, NSString>()

    private var fitKey: String { "\(lines)|\(Int(width))|\(size)|\(dir == .rightToLeft)|\(text)" }
    /// القصّ المحسوب: ‎.some(nil)‎ = يتّسع كلّه، ‎nil‎ = لم يُحسب بعد
    private var cachedFit: String?? {
        guard let hit = Self.fitCache.object(forKey: fitKey as NSString) else { return nil }
        return .some(hit.length == 0 ? nil : hit as String)
    }

    /// أطول بدايةٍ (على حدّ كلمة) تتّسع مع «… ⌄» في الأسطر المسموحة — أو nil إن اتّسع النصّ كلّه.
    /// يُحسب خارج الخيط الرئيسيّ: كان قياسُه (عدّةُ رصّاتٍ كاملة لكلّ مساهمة) في رسم الصفحة نفسه، فيعلق فتحُ القسم
    nonisolated private static func fitCompute(_ text: String, _ w: CGFloat, lines: Int, font: UIFont, rtl: Bool) -> String? {
        func bidi(_ s: String) -> String { rtl ? "\u{200F}" + s.replacingOccurrences(of: "\n", with: "\n\u{200F}") : s }
        // لا يُقاس من الطويل إلّا ما قد يسعه السطران (مع سعة): فالنصّ الطويل جدًّا لا يُرصّ كلّه مرّاتٍ
        let perLine = max(40, Int(w / max(1, font.pointSize * 0.3)))
        let cap = perLine * (lines + 2)
        let head = text.count > cap ? String(text.prefix(cap)) : text
        if head.count == text.count, lineCount(bidi(text), w, font: font, rtl: rtl) <= lines { return nil }
        // في المطويّ وحده: الأسطر الفارغة لا تأكل السطرين — والأسطرُ المكتوبة تبقى أسطرًا
        let src = head.split(separator: "\n", omittingEmptySubsequences: false)
            .filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }.joined(separator: "\n")
        var chunks: [Substring] = []
        var start = src.startIndex, inSpace = false
        for idx in src.indices {
            let ws = src[idx].isWhitespace || src[idx].isNewline
            if inSpace && !ws { chunks.append(src[start..<idx]); start = idx }
            inSpace = ws
        }
        chunks.append(src[start...])
        let prefix: (Int) -> String = { n in
            var s = String(chunks.prefix(n).joined())
            while let l = s.last, l.isWhitespace || l.isNewline { s.removeLast() }
            return s
        }
        var lo = 1, hi = chunks.count, best = 1
        let tail = "… oo"
        while lo <= hi {
            let mid = (lo + hi) / 2
            if lineCount(bidi(prefix(mid) + tail), w, font: font, rtl: rtl) <= lines { best = mid; lo = mid + 1 } else { hi = mid - 1 }
        }
        return prefix(best) + "… "
    }

    /// كلّ سطرٍ يبدأ بعلامة اتّجاهٍ يمينيّة في العربيّة: السطرُ الذي يبدأ بحرفٍ إنجليزيّ («Term 132») كان يُعدّ سطرًا
    /// يساريًّا فيقع «…» والسهم في أوّله لا في آخره
    private func bidi(_ s: String) -> String {
        dir == .rightToLeft ? "\u{200F}" + s.replacingOccurrences(of: "\n", with: "\n\u{200F}") : s
    }

    @State private var computed = ""

    var body: some View {
        // سطران على عرض الجهاز نفسه — فكلُّ مساهمةٍ مطويّةٍ بالقدر نفسه، والسهمُ آخرَ السطر الثاني دائمًا
        // قبل أن يُحسب القصّ: سطران بحدّ النظام (نفس الارتفاع تقريبًا) — فلا يعلق شيءٌ ولا تقفز الصفحة
        let _ = computed            // يُقرأ ليُعاد الرسم حين يصل القصّ المحسوب
        let fitted = cachedFit
        let pending = !expanded && fitted == nil
        let cut = expanded ? nil : (fitted ?? nil)
        let long = expanded || cut != nil
        let base = Text(bidi(cut ?? text)).foregroundStyle(theme.ink)
        let line = long
            ? base + Text(verbatim: expanded ? " " : "") + Text(Image(systemName: expanded ? "chevron.up" : "chevron.down")).font(.system(size: 11, weight: .bold)).foregroundStyle(theme.inkSoft)
            : base
        Button { if long { withAnimation(Motion.morph) { expanded.toggle() } } } label: {
            line
                .font(.postText(size: size, weight: .regular))
                .lineSpacing(lineSpacing)
                .lineLimit(pending ? lines : nil)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(.plain)
        .background { Color.clear.onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 } }
        .task(id: fitKey) {
            guard width > 0, cachedFit == nil else { return }
            let key = fitKey, t = text, w = width, n = lines, f = uiFont, rtl = dir == .rightToLeft
            let r = await Task.detached(priority: .userInitiated) { Self.fitCompute(t, w, lines: n, font: f, rtl: rtl) }.value
            Self.fitCache.setObject((r ?? "") as NSString, forKey: key as NSString)
            if !Task.isCancelled { computed = key }
        }
    }
}


/// ورقة فلاتر الدكاترة (من زرّ «الأفضل»): الترتيب · الترم · البحث — بجلد ورقة فلاتر المواد نفسه
struct DoctorFiltersSheet: View {
    @Environment(\.theme) private var theme
    let store: CourseStore
    @Binding var sort: CourseStore.Sort
    @Binding var query: String
    @Binding var term: String?
    @Binding var doctor: String?
    @State private var showTerms = false

    var body: some View {
        let terms = Array(DoctorTerms.terms(store.key).prefix(6))
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                HStack {
                    Text(L("الفلاتر", "Filters")).font(.postText(size: 20, weight: .bold)).foregroundStyle(theme.ink)
                    Spacer()
                    ClearButton(skin: .rose, enabled: sort != .best || !query.isEmpty || term != nil || doctor != nil) {
                        sort = .best; query = ""; term = nil; doctor = nil
                    }
                }
                .padding(.top, 6)

                section(L("الترتيب", "Sort")) {
                    row {
                        ForEach(CourseStore.Sort.allCases) { o in
                            Chip(title: o.label.now, selected: sort == o) { sort = o }
                        }
                    }
                }
                VStack(alignment: .leading, spacing: 10) {
                    // الدكتور: العنوان والبحث على سطر، ثمّ قائمة الدكاترة — اختيارُ أحدهم يقصر المساهمات عليه
                    HStack(spacing: 10) {
                        Text(L("الدكتور", "Instructor")).font(.postText(size: 14, weight: .bold)).foregroundStyle(theme.inkSoft).fixedSize()
                        HStack(spacing: 6) {
                            Image(systemName: "magnifyingglass").font(.system(size: 12, weight: .semibold)).foregroundStyle(theme.inkSoft)
                            TextField(L("ابحث…", "Search…"), text: $query).font(.postText(size: 14)).fieldAlignment()
                        }
                        .padding(.horizontal, 12).frame(height: 34).background(Capsule().fill(theme.ink.opacity(0.06)))
                        if !terms.isEmpty {
                            // أيقونة الفلاتر يسار البحث: تُظهر الأترام تحته
                            Button { withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { showTerms.toggle() } } label: {
                                Image(systemName: "line.3.horizontal.decrease").font(.system(size: 13, weight: .bold))
                                    .foregroundStyle(term != nil || showTerms ? Color(hex: 0xe1c172) : theme.ink)
                                    .frame(width: 34, height: 34)
                                    .background(Circle().fill(term != nil ? Color(hex: 0xe1c172).opacity(0.18) : theme.ink.opacity(0.06)))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(L("الأترام", "Terms"))
                        }
                    }
                    if showTerms && !terms.isEmpty {
                        row {
                            Chip(title: L("كل الأترام", "All terms"), selected: term == nil) { term = nil }
                            ForEach(terms, id: \.self) { t in
                                Chip(title: L("ترم \(t)", "Term \(t)"), selected: term == t) { term = (term == t ? nil : t) }
                            }
                        }
                        .transition(.opacity.combined(with: .move(edge: .top)))
                    }
                    let docs = store.doctors.filter { g in
                        ArabicSearch.matches(query, in: g.name) && (term.map { DoctorTerms.teaches(store.key, doctor: g.name, term: $0) } ?? true)
                    }
                    LazyVStack(spacing: 2) {
                        doctorRow(nil, name: L("كلّ الدكاترة", "All instructors"), img: nil, rating: nil, n: docs.reduce(0) { $0 + $1.entries.count })
                        ForEach(docs) { g in doctorRow(g.key, name: g.name, img: g.img, rating: g.averageRating, n: g.entries.count) }
                    }
                }
            }
            .padding(20)
        }
        .scrollContentBackground(.hidden)
    }

    private func doctorRow(_ key: String?, name: String, img: String?, rating: Double?, n: Int) -> some View {
        let on = doctor == key
        return Button { withAnimation(Motion.micro) { doctor = key } } label: {
            HStack(spacing: 10) {
                if key == nil {
                    Image(systemName: "person.2.fill").font(.system(size: 13)).foregroundStyle(theme.inkSoft).frame(width: 32, height: 32)
                        .background(Circle().fill(theme.ink.opacity(0.08)))
                } else {
                    AvatarView(name: name, img: img, size: 32)
                }
                Text(name).font(.postText(size: 14, weight: on ? .bold : .semibold)).foregroundStyle(theme.ink).lineLimit(1)
                // التقييم لمن عليه مساهمةٌ فيها تقييم وحده
                if let rating, n > 0 { Text(verbatim: "★ " + String(format: "%.1f", rating)).font(.postText(size: 12, weight: .bold)).foregroundStyle(Color(hex: 0xe1c172)) }
                Spacer(minLength: 6)
                Image(systemName: on ? "checkmark.circle.fill" : "circle").font(.system(size: 17))
                    .foregroundStyle(on ? Color(hex: 0xe1c172) : theme.inkSoft.opacity(0.5))
            }
            .padding(.horizontal, 10).frame(height: 46)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(on ? Color(hex: 0xe1c172).opacity(0.14) : .clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func section<C: View>(_ title: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.postText(size: 14, weight: .bold)).foregroundStyle(theme.inkSoft)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func row<C: View>(@ViewBuilder _ content: () -> C) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) { content() }.padding(.horizontal, 20)
        }
        .padding(.horizontal, -20)
    }
}


/// صورة الكاتب كالموقع: صورته تملأ الدائرة، ومن لا صورة له شخصٌ مسطّحٌ يقف على قاع الدائرة مقصوصًا من تحت (‎FLAT_AVATAR‎)؛
/// والمنقولة تلبس علامة مصدرها (STKFUPM · تيليقرام) على زاوية الدائرة السفلى من جهة النهاية (‎.imp-mark‎)
struct PostAvatar: View {
    @Environment(\.theme) private var theme
    let post: Post
    var size: CGFloat = 40
    @State private var impOpen = false

    private var source: String? {
        if let s = post.data?["imp"]?["src"]?.string { return s }
        return (post.uid ?? "").hasPrefix("stk-") ? "stkfupm" : nil
    }

    var body: some View {
        ZStack {
            Circle().fill(theme.ink.opacity(theme.isDark ? 0.10 : 0.08))
            if let ch = letter {
                // حرفُ من لا صورة له (صور الحروف من المنتدى): دائرةٌ بلونٍ ثابتٍ للحرف وحرفٌ أبيض واقف — كالموقع
                Circle().fill(Color(hex: PostAvatar.letterColors[Int(ch.unicodeScalars.first!.value) % PostAvatar.letterColors.count]))
                Text(verbatim: ch).font(.plex(size: size * 0.41, weight: .semibold)).foregroundStyle(.white)
            } else if let img = post.u?.img, !img.hasPrefix("data:"), let url = APIClient.assetURL(img) {
                // صور المنتدى: المحفوظة في التطبيق أوّلًا (أُنقذت والمنتدى لا يردّ)، ثمّ نسختنا (‎/api/avatar‎)، ثمّ أصلها
                if let local = BundledAvatar.image(url) {
                    Image(uiImage: local).resizable().scaledToFill()
                } else if let mirror = APIClient.avatarMirror(url) {
                    RemoteImage(url: mirror, fallback: url) { flat }
                } else {
                    RemoteImage(url: url) { flat }
                }
            } else {
                flat
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        // تشخيص الصور: الضغط المطوّل يعرض الرابط وسبب تعثّره (مؤقّتًا لمعرفة سبب غياب صور المساهمين)
        .contextMenu {
            if let img = post.u?.img, let url = APIClient.assetURL(img) {
                Text(verbatim: url.absoluteString)
                Text(verbatim: ImageLoader.cached(url) != nil ? "OK — loaded" : (ImageLoader.failures[url] ?? "no result yet"))
                if let m = APIClient.avatarMirror(url) {
                    Text(verbatim: "mirror: " + (ImageLoader.cached(m) != nil ? "OK — loaded" : (ImageLoader.failures[m] ?? "no result yet")))
                }
                Button { UIPasteboard.general.string = url.absoluteString + "\n" + (ImageLoader.failures[url] ?? "ok") + "\nmirror: " + (APIClient.avatarMirror(url).flatMap { ImageLoader.failures[$0] } ?? "ok/none") } label: { Label("نسخ التشخيص", systemImage: "doc.on.doc") }
            } else {
                Text(verbatim: "no img: " + (post.u?.img ?? "nil"))
            }
        }
        .overlay(alignment: .bottomTrailing) {
            if let source {
                // ضغطُ العلامة يفتح منبثقة «منقولة» كالموقع (‎impPop‎)
                Button { var t = Transaction(); t.disablesAnimations = true; withTransaction(t) { impOpen = true } } label: {
                    ImportMark(source: source, size: size >= 44 ? 13 : size * 0.33).padding(6).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(-6)
                .offset(x: 2, y: 2)
                .fullScreenCover(isPresented: $impOpen) {
                    ImportPopup(source: source, user: post.data?["imp"]?["user"]?.string, url: post.data?["imp"]?["url"]?.string)
                        .presentationBackground(Color.black.opacity(0.45))
                }
            }
        }
    }

    static let letterColors: [UInt32] = [0x2c5e65, 0x3f7fb8, 0x8a5bb0, 0xb9803a, 0x3f8f55, 0xb85a78, 0x5a68b8, 0x4b949a]
    /// ‎letter_avatar_proxy/vN/letter/X/‎ ⇐ الحرف
    private var letter: String? {
        guard let img = post.u?.img, let r = img.range(of: #"letter_avatar_proxy/v\d+/letter/([^/])/"#, options: .regularExpression) else { return nil }
        let seg = img[r].split(separator: "/")
        guard seg.count >= 4 else { return nil }
        return String(seg[3]).uppercased()
    }

    /// الشخص المسطّح: رأسٌ وكتفان، يقف على القاع فيُقصّ من تحت
    private var flat: some View {
        Image(systemName: "person.fill")
            .resizable().scaledToFit()
            .foregroundStyle(theme.inkSoft.opacity(0.75))
            .frame(width: size * 0.78, height: size * 0.78)
            .offset(y: size * 0.16)
            .frame(width: size, height: size)
    }
}

/// علامة المصدر: مربّعٌ مدوّرٌ بلونه يُقصّ منه شعاره (STKFUPM)، أو ممتلئٌ بشعارٍ أبيض (تيليقرام)
struct ImportMark: View {
    @Environment(\.theme) private var theme
    let source: String
    let size: CGFloat
    var body: some View {
        let solid = source == "telegram"
        let color = solid ? Color(hex: 0x2aabee) : Color(hex: 0x2b8f97)
        let card = theme.isDark ? Color(hex: 0x131b20) : theme.surface
        let logo = Image(source == "telegram" ? "imp-telegram" : "imp-stkfupm", bundle: .app).renderingMode(.template)
            .resizable().scaledToFit().frame(width: size * (solid ? 1 : 0.7), height: size * (solid ? 1 : 0.7))
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.3, style: .continuous).fill(card)
            if solid {
                RoundedRectangle(cornerRadius: size * 0.3, style: .continuous).fill(color)
                logo.foregroundStyle(.white).padding(size * 0.12)
            } else {
                ZStack {
                    RoundedRectangle(cornerRadius: size * 0.3, style: .continuous).fill(color)
                    logo.foregroundStyle(.black).blendMode(.destinationOut)
                }
                .compositingGroup()
            }
        }
        .frame(width: size, height: size)
        .background(RoundedRectangle(cornerRadius: size * 0.3, style: .continuous).fill(card).padding(-1.5))
        .accessibilityLabel(source == "telegram" ? L("منقولة من قروب تيليقرام", "Imported from a Telegram group") : L("منقولة من مجتمع STKFUPM", "Imported from the STKFUPM community"))
    }
}


/// كبسولات المساهمات المنشورة كالموقع: «بتروليّ هادئ» — سطحٌ متشبّعٌ قليلًا بحدٍّ رقيق،
/// التسمية خفيفةٌ بلون أهدأ والقيمة أعرض (‎.peek-chip / .peek-badges .v-badge--g‎)
struct CalmChipStyle {
    let dark: Bool
    var fill: Color { dark ? Color(red: 66/255, green: 134/255, blue: 147/255).opacity(0.19) : Color(hex: 0xdbeaed) }
    var line: Color { dark ? Color(red: 145/255, green: 205/255, blue: 214/255).opacity(0.24) : Color(hex: 0xa9ccd1) }
    var label: Color { dark ? Color(hex: 0x9dc3ca) : Color(hex: 0x33606a) }
    var value: Color { dark ? Color(hex: 0xeef7f8) : Color(hex: 0x0f303a) }
}

extension View {
    func calmChip(dark: Bool) -> some View {
        let st = CalmChipStyle(dark: dark)
        return self
            .padding(.horizontal, 10).frame(minHeight: 24)
            .background(Capsule().fill(st.fill))
            .overlay(Capsule().strokeBorder(st.line, lineWidth: 1))
    }
}


// MARK: منبثقتا «المادة» (كالموقع: ‎.cmt-book‎ و‎.cmt-topics‎ بزجاج المنبثقات)

enum InfoPopKind: Int, Identifiable { case book, topics; var id: Int { rawValue } }

struct InfoPopup: View {
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    let kind: InfoPopKind
    let data: InfoData
    let course: Course
    @State private var shown = false

    var body: some View {
        ZStack {
            // لا تُغلق إلّا بلمسةٍ خارج اللوح
            Color.clear.contentShape(Rectangle()).onTapGesture { close() }
            Group {
                switch kind {
                case .book: bookCard
                case .topics: topicsCard
                }
            }
            .scaleEffect(shown ? 1 : 0.9)
            .opacity(shown ? 1 : 0)
        }
        .onAppear { withAnimation(.spring(response: 0.26, dampingFraction: 0.72)) { shown = true } }
        // المنبثقة تُعرض فوق ما قد يكون مقلوبًا يسارًا (عناصر هندسيّة) — فاتّجاهها من لغة التطبيق صراحةً
        .environment(\.layoutDirection, L10n.current == .ar ? .rightToLeft : .leftToRight)
    }

    private func close() {
        withAnimation(.easeIn(duration: 0.14)) { shown = false }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) {
            var t = Transaction(); t.disablesAnimations = true
            withTransaction(t) { dismiss() }
        }
    }

    /// لوح الزجاج: صبغة السطح ‎84%‎ وتمويه ما خلفه وحرفٌ شعريّ وظلٌّ ناعم وزاوية ٢٦
    private func glass<V: View>(_ v: V) -> some View {
        v.background {
            RoundedRectangle(cornerRadius: 26, style: .continuous).fill(.ultraThinMaterial)
                .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(theme.surface.opacity(0.84)))
        }
        .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(.white.opacity(theme.isDark ? 0.08 : 0.5), lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .shadow(color: .black.opacity(0.4), radius: 25, y: 16)
    }

    // «الكتاب»: كتابٌ كبيرٌ ثلاثيّ الأبعاد، وتحته اسمه رقاقةً ويمينه زرّ النسخ
    private var bookCard: some View {
        let name = data.book ?? ""
        return glass(
            VStack(spacing: 20) {
                BookCover(course: course, imageURL: APIClient.assetURL(data.bookImg), width: 150)
                    .padding(.horizontal, 10)
                HStack(spacing: 8) {
                    CopyButton(text: name, size: .large)
                    Text(name.isEmpty ? "—" : name)
                        .font(.postText(size: 14.5, weight: .bold)).foregroundStyle(theme.ink)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 16).padding(.vertical, 10)
                        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(theme.ink.opacity(0.08)))
                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(.white.opacity(theme.isDark ? 0.08 : 0.4), lineWidth: 1))
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 34).padding(.top, 30).padding(.bottom, 26)
        )
        .frame(maxWidth: 560)
        .padding(.horizontal, 24)
    }

    // «مواضيع المادة» كالموقع (‎shared/glass.css › .cmt-topics‎): لوحٌ زجاجيّ واحد، عنوانٌ بحبر الثيم وعددٌ رقاقةً
    // بتروليّة، وكلّ موضوعٍ صفّ: رقمه الذهبيّ · وسم الفصل رقاقةً صغيرة · الاسم · زرّ نسخٍ بلا خلفيّة
    private var topicsCard: some View {
        let list = data.topicList
        let k = Live.dbl("topics.scale", 1.15)
        let dark = theme.isDark
        let ink = dark ? Color.white : Color(hex: 0x1b1a18)
        let tint = dark ? Color(hex: 0x252525) : Color(hex: 0xf1f0ee)
        let edge = Color.white.opacity(dark ? 0.09 : 0.85)
        let shape = RoundedRectangle(cornerRadius: 26, style: .continuous)
        let rows = VStack(spacing: 2) {
            if list.isEmpty {
                Text(L("لا توجد معلومات", "No data")).font(.postText(size: 12.5 * k)).foregroundStyle(ink.opacity(0.6))
                    .frame(maxWidth: .infinity, alignment: .leading).padding(8)
            }
            ForEach(Array(list.enumerated()), id: \.offset) { i, x in
                HStack(spacing: 10) {
                    Text(verbatim: "\(i + 1)").font(.postText(size: 9.5 * k, weight: .heavy)).foregroundStyle(Color(hex: 0x14233f))
                        .frame(width: 17 * k, height: 17 * k).background(Circle().fill(Color(hex: 0xe1c172)))
                    if !x.num.isEmpty {
                        HStack(spacing: 3) {
                            Text(L("فـ", "Ch")).font(.postText(size: 11 * k, weight: .bold)).foregroundStyle(ink.opacity(0.7))
                            Text(verbatim: x.num).font(.postText(size: 11 * k, weight: .heavy)).foregroundStyle(ink)
                        }
                        .padding(.horizontal, 8).padding(.vertical, 2)
                        .background(Capsule().fill(ink.opacity(0.08)))
                        .fixedSize()
                    }
                    Text(x.name.isEmpty ? "—" : x.name).font(.postText(size: 13 * k, weight: .bold)).foregroundStyle(ink)
                        .lineLimit(1).truncationMode(.tail)
                    Spacer(minLength: 0)
                    if !x.name.isEmpty { TopicCopy(text: x.name, side: 34, ink: ink) }
                }
                .padding(.horizontal, 8).padding(.vertical, 7)
            }
        }
        .padding(.top, 6).padding(.bottom, 6).padding(.leading, 10).padding(.trailing, 8)
        return VStack(spacing: 2) {
            HStack(spacing: 10) {
                Text(L("مواضيع المادة", "Course topics")).font(.display(size: 15 * k, weight: .bold)).foregroundStyle(ink)
                Spacer(minLength: 0)
                Text(verbatim: "\(list.count)").font(.postText(size: 12 * k, weight: .bold)).foregroundStyle(.white)
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .background(Capsule().fill(Color(hex: 0x2c5e65)))
            }
            .padding(.horizontal, 14).padding(.top, 12).padding(.bottom, 10)
            .overlay(alignment: .bottom) { Rectangle().fill(ink.opacity(0.1)).frame(height: 1) }
            .padding(.horizontal, 6)
            // بطول القائمة ما وسعتها النافذة، وإلّا تُمرَّر
            ViewThatFits(in: .vertical) {
                rows
                ScrollView { rows }
            }
            .frame(maxHeight: min(520, UIScreen.main.bounds.height * 0.58))
        }
        .padding(6)
        .background {
            shape.fill(.ultraThinMaterial).overlay(shape.fill(tint.opacity(0.84)))
        }
        .overlay(shape.strokeBorder(edge, lineWidth: 1))
        .clipShape(shape)
        .shadow(color: .black.opacity(dark ? 0.3 : 0.1), radius: 25, y: 22)
        .frame(maxWidth: 440)
        .padding(.horizontal, 20)
    }
}

/// زرّ النسخ الصغير في صفّ الموضوع (‎.cmt-copy--sm‎ في الزجاج): ٣٤ بزاوية ١٢ بلا خلفيّة، ويصير ذهبيًّا بـ✓ لحظةً
struct TopicCopy: View {
    let text: String
    let side: CGFloat
    let ink: Color
    @State private var copied = false
    var body: some View {
        Button {
            UIPasteboard.general.string = text
            withAnimation(.easeOut(duration: 0.15)) { copied = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { withAnimation(.easeOut(duration: 0.15)) { copied = false } }
        } label: {
            Image(copied ? "ic-ok" : "ic-copy", bundle: .app).renderingMode(.template).resizable()
                .frame(width: 16, height: 16)
                .foregroundStyle(copied ? Color(hex: 0x14233f) : ink.opacity(0.6))
                .frame(width: side, height: side)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(copied ? Color(hex: 0xe1c172) : Color.clear))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.success, trigger: copied)
        .accessibilityLabel(L("نسخ", "Copy"))
    }
}

/// زرّ النسخ: ينسخ ويصير ذهبيًّا بعلامة ✓ لحظةً (‎.cmt-copy.is-copied‎)
struct CopyButton: View {
    enum Size { case large, small }
    @Environment(\.theme) private var theme
    let text: String
    var size: Size = .large
    @State private var copied = false

    var body: some View {
        Button {
            UIPasteboard.general.string = text
            withAnimation(.easeOut(duration: 0.15)) { copied = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { withAnimation(.easeOut(duration: 0.15)) { copied = false } }
        } label: {
            Image(copied ? "ic-ok" : "ic-copy", bundle: .app).renderingMode(.template).resizable()
                .frame(width: size == .large ? 18 : 16, height: size == .large ? 18 : 16)
                .foregroundStyle(copied ? Color(hex: 0x14233f) : theme.ink.opacity(size == .large ? 1 : 0.6))
                .frame(width: size == .large ? 42 : 34)
                .frame(maxHeight: size == .large ? .infinity : 34)
                .frame(minHeight: size == .large ? 42 : 34)
                .background(RoundedRectangle(cornerRadius: size == .large ? 14 : 12, style: .continuous)
                    .fill(copied ? Color(hex: 0xe1c172) : theme.ink.opacity(size == .large ? 0.08 : 0)))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(.white.opacity(size == .large && !copied ? (theme.isDark ? 0.08 : 0.4) : 0), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.success, trigger: copied)
        .accessibilityLabel(L("نسخ", "Copy"))
    }
}


/// منبثقة «منقولة» (‎.cmt-book.cmt-imp‎): شعار المصدر كبيرًا بلونه، وجملةٌ تقول إنّها منقولة، ومن كتبها هناك،
/// وزرٌّ إلى المساهمة الأصليّة إن عُرف رابطها
struct ImportPopup: View {
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    let source: String
    let user: String?
    let url: String?
    @State private var shown = false

    private var tg: Bool { source == "telegram" }

    var body: some View {
        ZStack {
            Color.clear.contentShape(Rectangle()).onTapGesture { close() }
            VStack(spacing: 8) {
                HStack(spacing: 9) {
                    Text(verbatim: tg ? "Telegram" : "STKFUPM").font(.system(size: 22, weight: .bold)).tracking(0.2)
                        .foregroundStyle(Color(hex: tg ? 0x2aabee : 0x2b8f97))
                    Image(tg ? "brand-telegram" : "brand-stkfupm", bundle: .app).resizable().scaledToFit().frame(width: 34, height: 34)
                }
                .environment(\.layoutDirection, .leftToRight)
                .brightness(theme.isDark ? 0.08 : 0).saturation(theme.isDark ? 0.9 : 1)
                .padding(.bottom, 6)
                Text(L(tg ? "منقولة من قروب تيليقرام" : "منقولة من مجتمع STKFUPM", tg ? "Imported from a Telegram group" : "Imported from the STKFUPM community"))
                    .font(.postText(size: 16, weight: .bold)).foregroundStyle(theme.ink).multilineTextAlignment(.center)
                if let user, !user.isEmpty {
                    HStack(spacing: 6) {
                        Text(L("كتبها", "Written by"))
                        Text(verbatim: "@" + user).environment(\.layoutDirection, .leftToRight)
                    }
                    .font(.postText(size: 13, weight: .semibold)).foregroundStyle(theme.ink.opacity(0.72))
                }
                if let u = url, u.hasPrefix("https://"), let link = URL(string: u) {
                    Button { openURL(link) } label: {
                        HStack(spacing: 7) {
                            Text(L("افتح المصدر الأصلي", "Open the original source")).font(.postText(size: 14, weight: .bold))
                            Image(systemName: "arrow.up.forward.square").font(.system(size: 15, weight: .semibold))
                        }
                        .foregroundStyle(theme.ink)
                        .padding(.horizontal, 18).frame(height: 40)
                        .background(Capsule().fill(theme.ink.opacity(0.08)))
                        .overlay(Capsule().strokeBorder(.white.opacity(theme.isDark ? 0.08 : 0.4), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 10)
                }
            }
            .padding(.horizontal, 30).padding(.top, 26).padding(.bottom, 24)
            .frame(maxWidth: 340)
            .background {
                RoundedRectangle(cornerRadius: 26, style: .continuous).fill(.ultraThinMaterial)
                    .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(theme.surface.opacity(0.62)))
            }
            .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(.white.opacity(theme.isDark ? 0.08 : 0.5), lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
            .shadow(color: .black.opacity(0.4), radius: 25, y: 16)
            .scaleEffect(shown ? 1 : 0.9)
            .opacity(shown ? 1 : 0)
            .padding(.horizontal, 22)
        }
        .onAppear { withAnimation(.spring(response: 0.26, dampingFraction: 0.72)) { shown = true } }
        .environment(\.layoutDirection, L10n.current == .ar ? .rightToLeft : .leftToRight)
    }

    private func close() {
        withAnimation(.easeIn(duration: 0.14)) { shown = false }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) {
            var t = Transaction(); t.disablesAnimations = true
            withTransaction(t) { dismiss() }
        }
    }
}


/// منبثقة الدكتور (‎.cmt-book.cmt-dr‎): صورته دائرةً كبيرة، واسمه رقاقةً يمينها زرّ نسخه، ثمّ صفوفٌ لما عُبّئ وحده:
/// الإيميل (ونسخه) · الساعات المكتبيّة · المكتب · وتقييما الشرح والتصحيح جنبًا إلى جنب
struct DoctorPopup: View {
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    let name: String
    let img: String?
    let entry: DoctorEntry
    @State private var shown = false

    var body: some View {
        // العرضُ محسوبٌ من النافذة نفسها لا مقترحًا: كانت المنبثقة تتمدّد حتّى تملأ النافذة الضيّقة من حافّةٍ لحافّة
        GeometryReader { g in
        ZStack {
            Color.clear.contentShape(Rectangle()).onTapGesture { close() }
            VStack(spacing: 16) {
                avatar
                HStack(spacing: 8) {
                    CopyButton(text: name, size: .large).frame(width: 44)
                    Text(name).font(.postText(size: 15, weight: .bold)).foregroundStyle(theme.ink)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 18).padding(.vertical, 10)
                        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(theme.ink.opacity(0.08)))
                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(.white.opacity(theme.isDark ? 0.08 : 0.4), lineWidth: 1))
                        .environment(\.layoutDirection, .leftToRight)
                }
                .fixedSize(horizontal: false, vertical: true)
                VStack(spacing: 4) {
                    if let e = entry.email, !e.isEmpty {
                        row(L("الإيميل", "Email")) {
                            Text(verbatim: e).environment(\.layoutDirection, .leftToRight)
                                .frame(maxWidth: .infinity, alignment: .trailing)
                        } trailing: { CopyButton(text: e, size: .small).frame(width: 32, height: 32) }
                    }
                    if !entry.hours.isEmpty {
                        row(L("الساعات المكتبيّة", "Office hours"), top: true) {
                            VStack(alignment: .leading, spacing: 3) { ForEach(entry.hours, id: \.self) { Text(verbatim: $0.label) } }
                        } trailing: { EmptyView() }
                    }
                    let office = [entry.building, entry.room].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
                    if !office.isEmpty {
                        row(L("المكتب", "Office")) { Text(verbatim: office) } trailing: { EmptyView() }
                    }
                    if entry.teach != nil || entry.grade != nil {
                        HStack(spacing: 6) {
                            if let t = entry.teach { rate(L("الشرح", "Teaching"), t) }
                            if let g = entry.grade { rate(L("سخاء وعدل تصحيحه", "Grading"), g) }
                        }
                    }
                }
                .padding(.top, 2)
            }
            .padding(.horizontal, 24).padding(.top, 28).padding(.bottom, 24)
            .frame(width: max(240, min(400, g.size.width - 44)))
            .background {
                RoundedRectangle(cornerRadius: 26, style: .continuous).fill(.ultraThinMaterial)
                    .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(theme.surface.opacity(0.84)))
            }
            .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(.white.opacity(theme.isDark ? 0.08 : 0.5), lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
            .shadow(color: .black.opacity(0.4), radius: 25, y: 16)
            .scaleEffect(shown ? 1 : 0.9)
            .opacity(shown ? 1 : 0)
        }
        .frame(width: g.size.width, height: g.size.height)
        }
        .onAppear { withAnimation(.spring(response: 0.26, dampingFraction: 0.72)) { shown = true } }
        .environment(\.layoutDirection, L10n.current == .ar ? .rightToLeft : .leftToRight)
    }

    private var avatar: some View {
        ZStack {
            Circle().fill(theme.ink.opacity(0.08))
            if let url = APIClient.assetURL(img), !(img ?? "").hasPrefix("data:") {
                RemoteImage(url: url) { flat }
            } else { flat }
        }
        .frame(width: 96, height: 96)
        .clipShape(Circle())
        .overlay(Circle().strokeBorder(.white.opacity(theme.isDark ? 0.08 : 0.4), lineWidth: 1))
        .shadow(color: .black.opacity(0.3), radius: 14, y: 10)
    }

    private var flat: some View {
        Image(systemName: "person.fill").resizable().scaledToFit()
            .foregroundStyle(theme.ink.opacity(0.55))
            .frame(width: 70, height: 70).offset(y: 14)
    }

    private func row<V: View, T: View>(_ k: String, top: Bool = false, @ViewBuilder value: () -> V, @ViewBuilder trailing: () -> T) -> some View {
        HStack(alignment: top ? .top : .center, spacing: 10) {
            Text(k).font(.postText(size: 12, weight: .semibold)).foregroundStyle(theme.ink.opacity(0.58))
                .frame(minWidth: 90, alignment: .leading)
            value().font(.postText(size: 13.5, weight: .bold)).foregroundStyle(theme.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
            trailing()
        }
        .padding(.leading, 12).padding(.trailing, 8).padding(.vertical, top ? 10 : 6)
        .frame(minHeight: 42)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(theme.ink.opacity(0.05)))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(.white.opacity(theme.isDark ? 0.06 : 0.35), lineWidth: 1))
    }

    /// «10/3» كالموقع (‎rateVal‎: الكلّ ثمّ الشرطة ثمّ الدرجة، يسارًا إلى يمين بالعربيّ)
    private func rate(_ k: String, _ v: Double) -> some View {
        let n = v.formatted(.number.precision(.fractionLength(0...1)))
        return HStack(spacing: 8) {
            Text(k).font(.postText(size: 12, weight: .semibold)).foregroundStyle(theme.ink.opacity(0.58))
            Spacer(minLength: 0)
            Text(verbatim: L10n.current == .ar ? "10/\(n)" : "\(n)/10").font(.postText(size: 14, weight: .heavy)).foregroundStyle(theme.ink)
                .environment(\.layoutDirection, .leftToRight)
        }
        .padding(.horizontal, 12).frame(minHeight: 42)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(theme.ink.opacity(0.05)))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(.white.opacity(theme.isDark ? 0.06 : 0.35), lineWidth: 1))
    }

    private func close() {
        withAnimation(.easeIn(duration: 0.14)) { shown = false }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) {
            var t = Transaction(); t.disablesAnimations = true
            withTransaction(t) { dismiss() }
        }
    }
}


// MARK: «الغياب والتأخير» كالموقع (‎postPeek('abs')‎): كبسولة الشريط ودلالاته، وكبسولة التأخير — بلا نصّ

/// قيم المساهمة كما حُفظت (صفرٌ = لم يُكتب) — لا افتراضات المحرّر
struct AbsView: Hashable {
    var free = 0, dedFrom = 0, dn = 0, late = 0
    var dedAmt: Double = 0
    init(_ j: JSONValue?) {
        free = j?["free"]?.int ?? 0
        dedFrom = j?["dedFrom"]?.int ?? 0
        dedAmt = j?["dedAmt"]?.double ?? 0
        dn = j?["dn"]?.int ?? 0
        late = j?["late"]?.int ?? 0
    }
    /// طول الشريط = أقصى رقمٍ ذي معنى (المجّانيّ/بداية الخصم/DN)
    var length: Int { max(free, dedFrom, dn) }
    /// ‎absCompleteness‎: خمسة بنود
    var completeness: Double { Double([free > 0, dedFrom > 0, dedAmt > 0, dn > 0, late > 0].filter { $0 }.count) / 5 }
}

struct AbsPeek: View {
    @Environment(\.theme) private var theme
    let data: AbsView
    @State private var pop: Int?   // ٠ الشريط · ١ التأخير
    private var cs: CalmChipStyle { CalmChipStyle(dark: theme.isDark) }

    var body: some View {
        Group {
            if data.length > 0 || data.late > 0 {
                FlowLayout(spacing: 6) {
                    if data.length > 0 { Button { open(0) } label: { stripChip(big: false) }.buttonStyle(.plain) }
                    if data.late > 0 { Button { open(1) } label: { lateChip }.buttonStyle(.plain) }
                }
            } else {
                Text(L("لا توجد معلومات", "No data")).font(.postText(size: 13)).foregroundStyle(theme.inkSoft)
            }
        }
        .fullScreenCover(item: Binding(get: { pop.map { PopID(id: $0) } }, set: { pop = $0?.id })) { p in
            ChipPopup { Group { if p.id == 0 { stripChip(big: true) } else { lateChip.scaleEffect(1.5).padding(.horizontal, 40).padding(.vertical, 8) } } }
                .presentationBackground(Color.black.opacity(0.45))
        }
    }

    private struct PopID: Identifiable { let id: Int }
    private func open(_ i: Int) { var t = Transaction(); t.disablesAnimations = true; withTransaction(t) { pop = i } }

    private func label(_ s: String) -> some View {
        Text(s).font(.postText(size: 11, weight: .semibold)).foregroundStyle(cs.label.opacity(0.85))
    }

    /// الخرز: أخضر مجّانيّ · رماديّ بينهما · أحمر الخصم · أسود DN برقم أبيض — وفي كلّ خرزةٍ رقمها
    private func strip(_ d: CGFloat) -> some View {
        HStack(spacing: d > 14 ? 4 : 2) {
            ForEach(1...min(data.length, 20), id: \.self) { i in
                let dn = data.dn > 0 && i >= data.dn
                let ded = !dn && data.dedFrom > 0 && i >= data.dedFrom
                let ok = !dn && !ded && i <= data.free
                let fill: Color = dn ? Color(hex: 0x1f232b) : ded ? Color(hex: 0xd98181) : ok ? Color(hex: 0x8fd0a0)
                    : (theme.isDark ? Color.white.opacity(0.35) : Color(hex: 0xc9d6da))
                Text(verbatim: "\(i)").font(.display(size: d * 0.58, weight: .bold))
                    .foregroundStyle(dn ? .white : Color(hex: 0x14233f))
                    .frame(width: d, height: d).background(Circle().fill(fill))
            }
        }
        .environment(\.layoutDirection, .leftToRight)
    }

    private func legend(_ big: Bool) -> some View {
        HStack(spacing: big ? 14 : 8) {
            if data.free > 0 { leg(Color(hex: 0x8fd0a0), L("مجاني", "Free"), big) }
            if data.dedFrom > 0 {
                leg(Color(hex: 0xd98181), L("خصم", "Deduct") + (data.dedAmt > 0 ? " (−\(data.dedAmt.formatted(.number.precision(.fractionLength(0...2))))%)" : ""), big)
            }
            if data.dn > 0 { leg(Color(hex: 0x1f232b), "DN", big) }
        }
        .padding(.horizontal, 9).padding(.vertical, 3)
        .background(RoundedRectangle(cornerRadius: 6).fill(theme.isDark ? Color.black.opacity(0.24) : Color(red: 15/255, green: 48/255, blue: 58/255).opacity(0.13)))
    }

    private func leg(_ c: Color, _ t: String, _ big: Bool) -> some View {
        HStack(spacing: 4) {
            Circle().fill(c).frame(width: big ? 11 : 8, height: big ? 11 : 8)
            Text(t).font(.postText(size: big ? 11 : 9.5, weight: .semibold)).foregroundStyle(cs.value).lineLimit(1)
        }
    }

    /// الدلالاتُ لا تُقصّ أبدًا: إن لم يتّسع السطرُ للخرز ودلالاتها معًا نزلت الدلالاتُ سطرًا تحت الخرز
    /// (كانت تُضغط إلى «…» حين يطول الشريط بتسع خرزاتٍ أو أكثر في النافذة الضيّقة)
    private func stripChip(big: Bool) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                label(L("الغياب", "Absence"))
                strip(big ? 24 : 13)
                legend(big).fixedSize()
            }
            .fixedSize()
            .padding(.vertical, big ? 8 : 2)
            .calmChip(dark: theme.isDark)
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 8) {
                    label(L("الغياب", "Absence"))
                    strip(big ? 24 : 13)
                }
                legend(big).fixedSize()
            }
            .fixedSize()
            .padding(.horizontal, 10).padding(.vertical, big ? 12 : 6)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(cs.fill))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(cs.line, lineWidth: 1))
        }
    }

    private var lateChip: some View {
        HStack(spacing: 5) {
            label(L("التأخير", "Lateness"))
            Text(L("كل \(data.late) تأخير = غياب واحد", "\(data.late) lates = 1 absence"))
                .font(.postText(size: 11, weight: .heavy)).foregroundStyle(cs.value).lineLimit(1)
        }
        .calmChip(dark: theme.isDark)
    }
}

/// المنبثقة العامّة: الكبسولة نفسها مكبّرةً بمحتواها كاملًا فوق ستارٍ معتم (‎.cmt-chip‎)
struct ChipPopup<C: View>: View {
    @Environment(\.dismiss) private var dismiss
    @ViewBuilder var content: () -> C
    @State private var shown = false
    var body: some View {
        ZStack {
            Color.clear.contentShape(Rectangle()).onTapGesture { close() }
            // تتّسع الشاشة لها؟ في وسطها — وإلّا تمرّ أفقيًّا
            ViewThatFits(in: .horizontal) {
                content().padding(20)
                ScrollView(.horizontal, showsIndicators: false) { content().padding(20) }.fixedSize(horizontal: false, vertical: true)
            }
            .scaleEffect(shown ? 1 : 0.9).opacity(shown ? 1 : 0)
        }
        .onAppear { withAnimation(.spring(response: 0.26, dampingFraction: 0.72)) { shown = true } }
        .environment(\.layoutDirection, L10n.current == .ar ? .rightToLeft : .leftToRight)
    }
    private func close() {
        withAnimation(.easeIn(duration: 0.14)) { shown = false }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) {
            var t = Transaction(); t.disablesAnimations = true
            withTransaction(t) { dismiss() }
        }
    }
}


// MARK: «توزيع الدرجات» كالموقع: كبسولة «توزيع الدرجة» ببارها ودلالاتها فوقه وتحته متناوبةً،
// وكبسولة «طريقة التقييم»، ثمّ الملاحظة نصًّا كما كُتبت

struct GradePeek: View {
    @Environment(\.theme) private var theme
    @Environment(\.layoutDirection) private var dir
    @Environment(\.horizontalSizeClass) private var hSize
    let data: GradeData
    @State private var pop: Int?
    private var cs: CalmChipStyle { CalmChipStyle(dark: theme.isDark) }
    static let colors: [UInt32] = [0x6fb094, 0xe1c172, 0x7ea8d8, 0xc98a8a, 0x9b8ec4, 0x5fb7c0, 0xd8a06a, 0x8aa0b4]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // البار يأخذ السطرَ كلّه، و«طريقة التقييم» لصقه إن اتّسع السطرُ لهما — وإلّا تحته:
            // كانت تشاركه سطرَ النافذة الضيّقة فيُضغط البار وتتراكب أسماؤه
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .center, spacing: 6) {
                    Button { open(0) } label: { distChip(width: nil) }.buttonStyle(.plain)
                        .frame(minWidth: 380)
                    if data.methodSet { Button { open(1) } label: { methodChip }.buttonStyle(.plain).fixedSize() }
                }
                VStack(alignment: .leading, spacing: 6) {
                    Button { open(0) } label: { distChip(width: nil) }.buttonStyle(.plain)
                    if data.methodSet { Button { open(1) } label: { methodChip }.buttonStyle(.plain).fixedSize() }
                }
            }
            if let n = data.note, !n.isEmpty {
                Text(n).font(.postText(size: hSize == .compact ? 14 : 15.5, weight: .regular)).foregroundStyle(theme.ink)
                    .lineSpacing(hSize == .compact ? 5 : 8)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .fullScreenCover(item: Binding(get: { pop.map { PopID(id: $0) } }, set: { pop = $0?.id })) { p in
            GeometryReader { g in ChipPopup { Group { if p.id == 0 { distChip(width: min(520, g.size.width - 60)) } else { methodChip.scaleEffect(1.5).padding(.horizontal, 30).padding(.vertical, 8) } } } }
                .presentationBackground(Color.black.opacity(0.45))
        }
    }

    private struct PopID: Identifiable { let id: Int }
    private func open(_ i: Int) { var t = Transaction(); t.disablesAnimations = true; withTransaction(t) { pop = i } }

    private func distChip(width: CGFloat?) -> some View {
        HStack(spacing: 10) {
            Text(L("توزيع الدرجة", "Distribution")).font(.postText(size: 11, weight: .semibold)).foregroundStyle(cs.label.opacity(0.85))
            if data.items.isEmpty {
                Text(verbatim: "—").font(.postText(size: 11, weight: .heavy)).foregroundStyle(cs.value)
            } else {
                GradeBar(rtl: dir == .rightToLeft, items: data.items, labelColor: cs.value, dark: theme.isDark)
                    .frame(maxWidth: .infinity)
            }
        }
        .padding(.horizontal, 20)
        .frame(width: width)
        .frame(maxWidth: width == nil ? .infinity : nil)
        .calmChip(dark: theme.isDark)
    }

    private var methodChip: some View {
        HStack(spacing: 5) {
            Text(L("طريقة التقييم", "Grading method")).font(.postText(size: 11, weight: .semibold)).foregroundStyle(cs.label.opacity(0.85))
            Text(verbatim: data.method == "std" ? "Standard" : "Average").font(.postText(size: 11, weight: .heavy)).foregroundStyle(cs.value)
        }
        .padding(.horizontal, 4)
        .frame(minHeight: 30)
        .calmChip(dark: theme.isDark)
    }
}

/// البار: شرائح بألوان الموقع ونسبها داخلها (٤٪ فأكثر)، والباقي من المئة فارغ — والأسماء خارجه بخطّ الهويّة،
/// الأوّل والثالث… تحته، والثاني والرابع… فوقه، كلٌّ في منتصف شريحته بعمودٍ صغيرٍ بلونها
struct GradeBar: View {
    let rtl: Bool       // يُمرَّر من الخارج: البار نفسه يُرسم بإحداثيّات يساريّة ثابتة
    let items: [GradeItem]
    let labelColor: Color
    let dark: Bool

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let starts: [Double] = items.indices.map { i in items.prefix(i).reduce(0) { $0 + max(0, $1.pct) } }
            ZStack(alignment: .topLeading) {
                // البار
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 5).fill((dark ? Color.white : Color(hex: 0x14233f)).opacity(0.1))
                    ForEach(items.indices, id: \.self) { i in
                        let x = items[i]
                        let segW = w * min(1, max(0, x.pct) / 100)
                        let x0 = w * min(1, starts[i] / 100)
                        Text(verbatim: x.pct >= 4 ? "\(x.pct.formatted(.number.precision(.fractionLength(0...1))))%" : "")
                            .font(.display(size: 10, weight: .bold)).foregroundStyle(Color(hex: 0x14233f)).lineLimit(1)
                            .frame(width: segW, height: 14)
                            .background(Rectangle().fill(Color(hex: GradePeek.colors[i % GradePeek.colors.count])))
                            .offset(x: rtl ? w - x0 - segW : x0)
                    }
                }
                .frame(width: w, height: 14)
                .clipShape(RoundedRectangle(cornerRadius: 5))
                .offset(y: 21)
                // الدلالات: كلُّ اسمٍ في الصفّ (تحت/فوق) الذي لا يصطدم فيه بسابقه — لا تناوبًا أعمى
                let lanes = Self.lanes(items, starts: starts, w: w)
                ForEach(items.indices, id: \.self) { i in
                    let x = items[i]
                    let c = w * min(1, (starts[i] + max(0, x.pct) / 2) / 100)
                    let cx = rtl ? w - c : c
                    let top = lanes[i]
                    VStack(spacing: 1) {
                        if !top { stem(i) }
                        Text(x.name.isEmpty ? "—" : x.name).font(.display(size: 10, weight: .bold)).foregroundStyle(labelColor)
                            .lineLimit(1).fixedSize()
                        if top { stem(i) }
                    }
                    .frame(width: 200)
                    .position(x: cx, y: top ? 21 - 10 : 21 + 14 + 10)
                }
            }
        }
        .frame(height: 21 + 14 + 21)
        .environment(\.layoutDirection, .leftToRight)
    }

    private func stem(_ i: Int) -> some View {
        RoundedRectangle(cornerRadius: 2).fill(Color(hex: GradePeek.colors[i % GradePeek.colors.count])).opacity(0.85).frame(width: 2, height: 6)
    }

    /// صفُّ كلّ اسم (‎true‎ فوق): يبدأ تحت، فإن صدم آخرَ اسمٍ تحته صعد، وإن صدم هناك أيضًا أخذ الأبعدَ عن الصدام
    static func lanes(_ items: [GradeItem], starts: [Double], w: CGFloat) -> [Bool] {
        let font = UIFont(name: Typeface.current.display(.bold), size: 10) ?? .boldSystemFont(ofSize: 10)
        var lastEnd: [CGFloat] = [-.infinity, -.infinity]   // ٠ تحت · ١ فوق
        var out: [Bool] = []
        for (i, x) in items.enumerated() {
            let c = w * min(1, (starts[i] + max(0, x.pct) / 2) / 100)
            let tw = ((x.name.isEmpty ? "—" : x.name) as NSString).size(withAttributes: [.font: font]).width + 8
            let lo = c - tw / 2
            let lane: Int
            if lo >= lastEnd[0] { lane = 0 }
            else if lo >= lastEnd[1] { lane = 1 }
            else { lane = lastEnd[0] <= lastEnd[1] ? 0 : 1 }
            lastEnd[lane] = c + tw / 2
            out.append(lane == 1)
        }
        return out
    }
}


// MARK: «المصادر» كالموقع: سطر العنوان وكبسولة «المصادر» لصقه (لمساهمةٍ فيها ملفّات)، تنفتح لوحًا بملفّاتها،
// ثمّ الوصف بقانون القصّ نفسه

struct SourcesPeek: View {
    @Environment(\.theme) private var theme
    @Environment(\.horizontalSizeClass) private var hSize
    @Environment(\.openURL) private var openURL
    let data: SourcesData
    @Binding var expanded: Bool
    @State private var open = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            let title = (data.title ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if !title.isEmpty || !data.files.isEmpty {
                FlowLayout(spacing: 14) {
                    if !title.isEmpty {
                        Text(title).font(.postText(size: hSize == .compact ? 16 : 17, weight: .bold)).foregroundStyle(theme.ink)
                    }
                    if !data.files.isEmpty { capsule }
                }
            }
            if let t = data.text, !t.isEmpty {
                ClampedText(text: t, lines: 2, size: hSize == .compact ? 15 : 17, lineSpacing: hSize == .compact ? 5 : 12, expanded: $expanded)
            } else if title.isEmpty && data.files.isEmpty {
                Text(L("لا توجد معلومات", "No data")).font(.postText(size: 13)).foregroundStyle(theme.inkSoft)
            }
        }
    }

    private var cap: (bg: Color, line: Color, open: Color, tx: Color, mut: Color) {
        theme.isDark
            ? (Color(hex: 0x142a2f), Color(red: 127/255, green: 179/255, blue: 187/255).opacity(0.2), Color(hex: 0x17313a).opacity(0.84), Color(hex: 0xe3ecee), Color(hex: 0x8ea2a6))
            : (.white, Color(red: 44/255, green: 94/255, blue: 101/255).opacity(0.22), .white, Color(hex: 0x14233f), Color(hex: 0x6b7a86))
    }

    /// الكبسولة ٢٦٠×٤٦: أيقونة «المصادر» واسمها والسهم لصقه — وضغطها يفتحها لوحًا بملفّاتها
    private var capsule: some View {
        let c = cap
        return VStack(spacing: 0) {
            Button { withAnimation(.spring(response: 0.34, dampingFraction: 0.86)) { open.toggle() } } label: {
                HStack(spacing: 10) {
                    SiteIcon(name: "src", filled: true, size: 18)
                    Text(L("المصادر", "Sources")).font(.postText(size: 14, weight: .bold))
                    Image(systemName: "chevron.down").font(.system(size: 11, weight: .bold))
                        .rotationEffect(.degrees(open ? 180 : 0))
                    Spacer(minLength: 0)
                    Text(verbatim: "\(data.files.count)").font(.postText(size: 12, weight: .bold)).foregroundStyle(c.mut)
                }
                .foregroundStyle(c.tx)
                .padding(.horizontal, 16).frame(height: 46)
                .background(open ? Color.black.opacity(theme.isDark ? 0.18 : 0.04) : .clear)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if open {
                VStack(spacing: 1) {
                    ForEach(data.files) { f in
                        Button {
                            if let u = APIClient.assetURL(f.url) { openURL(u) }
                        } label: {
                            HStack(spacing: 9) {
                                FileGlyph(name: f.name, link: f.isLink).frame(width: 22, height: 22)
                                Text(f.name).font(.postText(size: 13, weight: .bold)).foregroundStyle(c.tx).lineLimit(1).truncationMode(.middle)
                                Spacer(minLength: 0)
                            }
                            .padding(.horizontal, 10).frame(height: 38)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .disabled(f.url == nil || (f.url ?? "").hasPrefix("data:"))
                    }
                }
                .padding(6)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .frame(width: 260)
        .background(RoundedRectangle(cornerRadius: open ? 26 : 23, style: .continuous).fill(open ? c.open : c.bg))
        .overlay(RoundedRectangle(cornerRadius: open ? 26 : 23, style: .continuous).strokeBorder(c.line, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: open ? 26 : 23, style: .continuous))
        .shadow(color: .black.opacity(open ? 0.25 : 0), radius: 14, y: 8)
    }
}

/// أيقونة الملفّ كالموقع (‎SCAP_FIC‎): ورقةٌ بلون نوعها وزاويةٌ مطويّة وحروفُ النوع — وصورةٌ ورابط
struct FileGlyph: View {
    let name: String
    let link: Bool
    private var kind: (UInt32, UInt32, String)? {
        let e = (name as NSString).pathExtension.lowercased()
        switch e {
        case "pdf": return (0xe5675e, 0xf2a29b, "PDF")
        case "ppt", "pptx", "key": return (0xe8874a, 0xf4b98f, "PPT")
        case "doc", "docx", "pages", "txt", "rtf": return (0x4f8fe0, 0x9cc0f0, "DOC")
        case "xls", "xlsx", "csv", "numbers": return (0x3f9a63, 0x9fd3b2, "XLS")
        default: return nil
        }
    }
    private var isImage: Bool { ["png", "jpg", "jpeg", "gif", "webp", "heic", "svg"].contains((name as NSString).pathExtension.lowercased()) }

    var body: some View {
        GeometryReader { g in
            let s = g.size.width / 24
            if link {
                Image(systemName: "link").font(.system(size: 13 * s * 1.1, weight: .bold)).foregroundStyle(Color(hex: 0x5fb7c0))
                    .frame(width: g.size.width, height: g.size.height)
            } else if isImage {
                ZStack {
                    RoundedRectangle(cornerRadius: 2.5 * s).fill(Color(hex: 0x5cc08a)).frame(width: 18 * s, height: 16 * s)
                    Image(systemName: "photo").font(.system(size: 10 * s)).foregroundStyle(Color(hex: 0xdff5e8))
                }
                .frame(width: g.size.width, height: g.size.height)
            } else {
                let k = kind ?? (0x7d8f94, 0xb9c6c9, "")
                ZStack(alignment: .topLeading) {
                    Path { p in
                        p.move(to: CGPoint(x: 6 * s, y: 3 * s)); p.addLine(to: CGPoint(x: 14 * s, y: 3 * s))
                        p.addLine(to: CGPoint(x: 19 * s, y: 8 * s)); p.addLine(to: CGPoint(x: 19 * s, y: 20 * s))
                        p.addQuadCurve(to: CGPoint(x: 18 * s, y: 21 * s), control: CGPoint(x: 19 * s, y: 21 * s))
                        p.addLine(to: CGPoint(x: 6 * s, y: 21 * s))
                        p.addQuadCurve(to: CGPoint(x: 5 * s, y: 20 * s), control: CGPoint(x: 5 * s, y: 21 * s))
                        p.addLine(to: CGPoint(x: 5 * s, y: 4 * s))
                        p.addQuadCurve(to: CGPoint(x: 6 * s, y: 3 * s), control: CGPoint(x: 5 * s, y: 3 * s))
                    }.fill(Color(hex: k.0))
                    Path { p in
                        p.move(to: CGPoint(x: 14 * s, y: 3 * s)); p.addLine(to: CGPoint(x: 14 * s, y: 8 * s)); p.addLine(to: CGPoint(x: 19 * s, y: 8 * s))
                    }.fill(Color(hex: k.1))
                    if !k.2.isEmpty {
                        Text(verbatim: k.2).font(.system(size: 5.2 * s, weight: .bold)).foregroundStyle(.white)
                            .frame(width: 24 * s).position(x: 12 * s, y: 15.6 * s)
                    }
                }
            }
        }
        .environment(\.layoutDirection, .leftToRight)
    }
}


/// صور مساهمي STKFUPM المحفوظة داخل التطبيق: أُنقذت من ذاكرة متصفّحٍ والمنتدى لا يردّ —
/// اسمُ الملفّ ‎sha1‎ رابطها الأصليّ (نفسُ تسمية ‎assets/avatars/‎ في الموقع)
enum BundledAvatar {
    nonisolated(unsafe) private static var memo: [String: UIImage?] = [:]
    static func image(_ url: URL) -> UIImage? {
        guard url.host == "community.stkfupm.com" else { return nil }
        let name = Insecure.SHA1.hash(data: Data(url.absoluteString.utf8)).map { String(format: "%02x", $0) }.joined()
        if let hit = memo[name] { return hit }
        // المجلّد قد يُسطَّح عند البناء أو يبقى — فيُبحث في الموضعين
        let u = Bundle.app.url(forResource: name, withExtension: "png")
            ?? Bundle.app.url(forResource: name, withExtension: "png", subdirectory: "avatars")
            ?? Bundle.app.url(forResource: name, withExtension: "png", subdirectory: "Resources/avatars")
        let img = u.flatMap { UIImage(contentsOfFile: $0.path) }
        memo[name] = img
        return img
    }
}
