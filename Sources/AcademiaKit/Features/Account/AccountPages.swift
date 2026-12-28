import SwiftUI
import PhotosUI

/// نماذجُ الحساب بلون المكان لا برماديّ النظام
struct SkinnedForm<C: View>: View {
    @Environment(\.theme) private var theme
    @ViewBuilder let content: () -> C
    var body: some View {
        Form { Group { content() }.listRowBackground(theme.isDark ? theme.surface : theme.ink.opacity(0.05)) }
            .font(.plex(.body))
            .scrollContentBackground(.hidden)
            .background(ScreenBackground())
    }
}

/// «تعديل الملف»: الصورةُ والاسمُ وكلمةُ المرور
struct ProfilePage: View {
    var body: some View {
        SkinnedForm { ProfileSections() }
            .contentMargins(.bottom, PhoneBar.tail, for: .scrollContent)
            .navigationTitle(L("تعديل الملف", "Edit profile"))
            .navigationBarTitleDisplayMode(.inline)
    }
}

/// «الإعدادات» من ترس الحساب
struct SettingsPage: View {
    let left: () -> Void
    var body: some View {
        SkinnedForm {
            PreferencesSections()
            SignOutSection(done: left)
        }
        .contentMargins(.bottom, PhoneBar.tail, for: .scrollContent)
        .navigationTitle(L("الإعدادات", "Settings"))
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// «سجل الاختبارات»: أرقامُ مذاكرتك في التطبيق وخريطةُ سنتك، وتحتها كلُّ اختبارٍ بدأته
struct ExamsLog: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    var body: some View {
        let act = Activity.all()
        let answers = act.values.reduce(0) { $0 + ($1.first ?? 0) }
        let cards = Community.allCases.reduce(0) { $0 + model.study($1).records.count }
        let exams = Community.allCases.reduce(0) { $0 + model.study($1).exams.count }
        ScrollView {
            VStack(spacing: 14) {
                VStack(spacing: 14) {
                    HStack(spacing: 10) {
                        cell("\(cards)", L("بطاقة ذاكرتَها", "cards studied"))
                        cell("\(exams)", L("اختبارًا", "exams"))
                        cell("\(answers)", L("جوابًا", "answers"))
                    }
                    YearHeatmap(activity: act)
                }
                .padding(.horizontal, 16)
                ExamsBoard()
            }
            .padding(.top, 14).padding(.bottom, PhoneBar.tail)
            .frame(maxWidth: 720).frame(maxWidth: .infinity)
        }
        .background(ScreenBackground())
        .navigationTitle(L("سجل الاختبارات", "Exam history"))
        .navigationBarTitleDisplayMode(.inline)
        .task {
            guard model.session.isSignedIn, !Rehearsal.member else { return }
            for c in Community.allCases { await model.study(c).pullExams(); await model.catalog(c).refresh() }
        }
    }

    private func cell(_ v: String, _ t: String) -> some View {
        VStack(spacing: 2) {
            Text(verbatim: v).font(.postText(size: 19, weight: .bold)).monospacedDigit().foregroundStyle(theme.ink)
            Text(t).font(.postText(size: 12, weight: .medium)).foregroundStyle(theme.inkSoft).lineLimit(1).minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity).padding(.vertical, 12).padding(.horizontal, 6)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(theme.ink.opacity(0.06)))
        .accessibilityElement(children: .combine)
    }
}

struct ProfileSections: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    @State private var name = ""
    @State private var photo: PhotosPickerItem? = nil
    @State private var current = ""
    @State private var newPassword = ""
    @State private var message: String? = nil

    var body: some View {
        Group {
            SwiftUI.Section {
                HStack(spacing: 14) {
                    ProfileDisc(user: model.session.user, size: 60)
                    VStack(alignment: .leading) {
                        Text(model.session.user?.name ?? "").font(.plex(.headline))
                        Text(model.session.user?.email ?? "").font(.plex(.footnote)).foregroundStyle(theme.inkSoft)
                    }
                    Spacer()
                    PhotosPicker(selection: $photo, matching: .images) { Text(L("تغيير الصورة", "Change photo")).font(.plex(.footnote, weight: .bold)) }
                }
            }
            SwiftUI.Section(L("الملف الشخصي", "Profile")) {
                TextField(L("الاسم", "Name"), text: $name).fieldAlignment()
                Button(L("حفظ الاسم", "Save name")) { Task { await run { try await model.session.updateProfile(name: name) } } }
                    .disabled(name.isEmpty || name == model.session.user?.name)
            }
            SwiftUI.Section(L("كلمة المرور", "Password")) {
                SecureField(L("الحالية", "Current"), text: $current).fieldAlignment().textContentType(.password)
                SecureField(L("الجديدة (٦ أحرف على الأقل)", "New (6+ characters)"), text: $newPassword).fieldAlignment().textContentType(.newPassword)
                Button(L("غيّر كلمة المرور", "Change password")) {
                    Task { await run { try await model.session.updateProfile(password: newPassword, current: current) }; current = ""; newPassword = "" }
                }
                .disabled(current.isEmpty || newPassword.count < 6)
            }
            if let message { SwiftUI.Section { Text(message).font(.plex(.footnote)) } }
        }
        .onAppear { name = model.session.user?.name ?? "" }
        .onChange(of: photo) { _, item in
            guard let item else { return }
            Task {
                await run {
                    guard let data = try await item.loadTransferable(type: Data.self), let img = UIImage(data: data),
                          let jpeg = PhotoShrink.shrink(img) else { return }
                    let url = try await model.session.uploadImage(jpeg)
                    try await model.session.updateProfile(img: url)
                }
            }
        }
    }

    private func run(_ op: () async throws -> Void) async {
        do { try await op(); message = L("حُفظ ✓", "Saved ✓") }
        catch { message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription }
    }
}

struct SignOutSection: View {
    @Environment(AppModel.self) private var model
    let done: () -> Void
    @State private var ask = false
    var body: some View {
        SwiftUI.Section {
            Button(L("تسجيل الخروج", "Sign out"), role: .destructive) { ask = true }
                .confirmationDialog(L("تسجيل الخروج من هذا الجهاز؟", "Sign out on this device?"), isPresented: $ask, titleVisibility: .visible) {
                    Button(L("تسجيل الخروج", "Sign out"), role: .destructive) { Task { await model.session.logout(); done() } }
                }
        }
    }
}

/// «من يشوف وش»: الحالُ كما هو اليوم. لا صفحةَ عامّةً لأحدٍ بعد، فلا يُعرض مفتاحٌ لا يعمل
struct WhoSees: View {
    @Environment(\.theme) private var theme

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text(L("هذا اللي يشوفه غيرك من حسابك الحين.", "What others can see from your account today."))
                    .font(.postText(size: 14, weight: .medium)).foregroundStyle(theme.inkSoft).padding(.bottom, 14)
                row(L("مساهماتي المنشورة، ومعها اسمي وصورتي", "My published posts, with my name and photo"), open: true)
                row(L("مساهماتي غير المنشورة", "My unpublished posts"), open: false)
                row(L("الركن", "My nook"), open: false)
                row(L("البستان وساعات مذاكرتي", "My garden and study hours"), open: false)
                Text(L("إذا انفتحت الصداقات تختار بنفسك من يشوف كل واحد منها. وكلها تبدأ مقفلة.", "Once friends open, you'll choose who sees each one. They all start locked."))
                    .font(.postText(size: 13, weight: .medium)).foregroundStyle(theme.inkSoft).padding(.top, 16)
            }
            .padding(.horizontal, 20).padding(.top, 14).padding(.bottom, PhoneBar.tail)
            .frame(maxWidth: 720).frame(maxWidth: .infinity)
        }
        .background(ScreenBackground())
        .navigationTitle(L("من يشوف وش", "Who sees what"))
        .navigationBarTitleDisplayMode(.inline)
    }

    private func row(_ t: String, open: Bool) -> some View {
        HStack(spacing: 12) {
            Text(t).font(.postText(size: 14.5, weight: .semibold)).foregroundStyle(theme.ink).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            HStack(spacing: 6) {
                if !open { GlyphIcon("nav-lock", size: 15) }
                Text(open ? L("الكل", "Everyone") : L("أنت بس", "Only you")).font(.postText(size: 13, weight: .bold))
            }
            .foregroundStyle(open ? theme.ink : theme.inkSoft)
            .padding(.horizontal, 13).frame(height: 32)
            .background(Capsule().fill(theme.ink.opacity(open ? 0.13 : 0.06)))
            .fixedSize()
        }
        .padding(.vertical, 11)
        .overlay(alignment: .bottom) { Rectangle().fill(theme.ink.opacity(0.09)).frame(height: 1) }
        .accessibilityElement(children: .combine)
    }
}
