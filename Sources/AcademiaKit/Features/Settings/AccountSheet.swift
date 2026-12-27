import SwiftUI
import PhotosUI

/// قرص الحساب: للزائر تسجيلٌ ودخول، وللعضو «الإعدادات» — الملف · المظهر · اللغة · الأيقونة · مكان الإقلاع · الخروج.
struct AccountSheet: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        if model.session.isSignedIn { SettingsView() } else { AuthView() }
    }
}

// MARK: - الدخول والتسجيل والاسترجاع

struct AuthView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    enum Mode { case login, join, recover }
    @State private var mode: Mode = .login
    @State private var name = ""
    @State private var email = ""
    @State private var password = ""
    @State private var code = ""
    @State private var busy = false
    @State private var error: String? = nil
    @State private var showSettings = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    AcademiaMark(size: 54).foregroundStyle(theme.mark).padding(.top, 20)
                    Text(title).font(.plex(.title)).foregroundStyle(theme.ink)
                    VStack(spacing: 12) {
                        if mode == .join { field(L("الاسم", "Name"), text: $name, content: .name) }
                        field(L("الإيميل", "Email"), text: $email, content: .emailAddress, keyboard: .emailAddress)
                        if mode == .recover {
                            field(L("رمز الاسترجاع", "Recovery code"), text: $code, content: .oneTimeCode, placeholder: "XXXXX-XXXXX-XXXXX-XXXXX")
                                .textInputAutocapitalization(.characters)
                        }
                        SecureField(mode == .recover ? L("كلمة المرور الجديدة", "New password") : L("كلمة المرور", "Password"), text: $password)
                            .textContentType(mode == .login ? .password : .newPassword)
                            .font(.plex(.body))
                            .padding(.horizontal, 14).frame(height: 50).glassRounded(14)
                    }
                    if let error {
                        Text(error).font(.plex(.footnote, weight: .semibold)).foregroundStyle(Theme.danger).multilineTextAlignment(.center)
                    }
                    Button { Task { await submit() } } label: {
                        ZStack {
                            if busy { ProgressView().tint(theme.onAccent) } else { Text(cta).font(.plex(.headline)) }
                        }
                        .frame(maxWidth: .infinity).frame(height: 52)
                        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(theme.pill))
                        .foregroundStyle(theme.onAccent)
                    }
                    .buttonStyle(PressScale())
                    .disabled(busy)

                    VStack(spacing: 10) {
                        if mode == .login {
                            Button(L("نسيت كلمة المرور؟", "Forgot password?")) { switchTo(.recover) }
                            Button(L("ما عندك حساب؟ أنشئ واحدًا", "No account? Create one")) { switchTo(.join) }
                        } else {
                            Button(L("عندك حساب؟ سجّل دخولك", "Have an account? Sign in")) { switchTo(.login) }
                        }
                    }
                    .font(.plex(.subheadline, weight: .semibold))
                    .foregroundStyle(theme.tintText)

                    Text(L("وأنت زائر تقدر تتصفّح المكتبة وتذاكر البطائق وتختبر.", "As a guest you can browse, study cards and take tests."))
                        .font(.plex(.footnote)).foregroundStyle(theme.inkSoft).multilineTextAlignment(.center).padding(.top, 10)
                }
                .padding(24)
            }
            .background(ScreenBackground())
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(L("إغلاق", "Close")) { dismiss() } }
                ToolbarItem(placement: .primaryAction) { Button { showSettings = true } label: { Image(systemName: "gearshape") } }
            }
            .navigationDestination(isPresented: $showSettings) { PreferencesForm() }
        }
    }

    private var title: String {
        switch mode {
        case .login: L("سجّل دخولك", "Sign in")
        case .join: L("أنشئ حسابك", "Create your account")
        case .recover: L("استرجع حسابك", "Recover your account")
        }
    }
    private var cta: String {
        switch mode {
        case .login: L("ادخل", "Sign in")
        case .join: L("أنشئ الحساب", "Create account")
        case .recover: L("استرجع", "Recover")
        }
    }

    private func switchTo(_ m: Mode) { withAnimation(Motion.morph) { mode = m; error = nil } }

    private func field(_ title: String, text: Binding<String>, content: UITextContentType, keyboard: UIKeyboardType = .default, placeholder: String? = nil) -> some View {
        TextField(placeholder ?? title, text: text).fieldAlignment()
            .textContentType(content)
            .keyboardType(keyboard)
            .autocorrectionDisabled()
            .textInputAutocapitalization(keyboard == .emailAddress ? .never : .words)
            .font(.plex(.body))
            .padding(.horizontal, 14).frame(height: 50).glassRounded(14)
            .accessibilityLabel(title)
    }

    private func submit() async {
        busy = true; defer { busy = false }
        error = nil
        do {
            switch mode {
            case .login: try await model.session.login(email: email, password: password)
            case .join:
                guard !name.trimmingCharacters(in: .whitespaces).isEmpty else { error = L("اكتب اسمك", "Write your name"); return }
                guard email.contains("@") else { error = L("اكتب إيميلًا صحيحًا", "Write a valid email"); return }
                try await model.session.join(name: name, email: email, password: password)
            case .recover: try await model.session.recover(email: email, code: code, newPassword: password)
            }
            dismiss()
        } catch {
            self.error = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
    }
}

/// «رمز الاسترجاع» — يُعرض مرّة واحدة. «حفظته» المخرج الوحيد.
struct RecoveryCodeSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    let code: String
    @State private var copied = false

    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: "key.fill").font(.system(size: 36)).foregroundStyle(theme.gold)
            Text(L("رمز الاسترجاع", "Recovery code")).font(.plex(.title)).foregroundStyle(theme.ink)
            Text(L("يُعرض مرة واحدة. احفظه — هو الطريق الوحيد لاسترجاع حسابك إن نسيت كلمة المرور.",
                   "Shown once. Save it — it's the only way to recover your account if you forget your password."))
                .font(.plex(.subheadline, weight: .medium)).foregroundStyle(theme.inkSoft).multilineTextAlignment(.center)
            Text(code).font(.system(size: 22, weight: .bold, design: .monospaced)).foregroundStyle(theme.ink)
                .padding(16).frame(maxWidth: .infinity).glassRounded(16)
                .textSelection(.enabled)
                .environment(\.layoutDirection, .leftToRight)
            HStack(spacing: 10) {
                Button { UIPasteboard.general.string = code; copied = true } label: {
                    Label(copied ? L("نُسخ ✓", "Copied ✓") : L("انسخ الرمز", "Copy code"), systemImage: "doc.on.doc")
                        .frame(maxWidth: .infinity).frame(height: 48).glassRounded(14)
                }
                ShareLink(item: code) {
                    Label(L("احفظه", "Save it"), systemImage: "square.and.arrow.up").frame(maxWidth: .infinity).frame(height: 48).glassRounded(14)
                }
            }
            .font(.plex(.subheadline, weight: .bold)).foregroundStyle(theme.ink)
            Button { model.session.pendingRecoveryCode = nil } label: {
                Text(L("حفظته", "I saved it")).font(.plex(.headline)).frame(maxWidth: .infinity).frame(height: 52)
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(theme.pill)).foregroundStyle(theme.onAccent)
            }
        }
        .padding(24)
        .presentationDetents([.medium, .large])
    }
}

// MARK: - الإعدادات (عضو)

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var photo: PhotosPickerItem? = nil
    @State private var current = ""
    @State private var newPassword = ""
    @State private var message: String? = nil
    @State private var confirmLogout = false

    var body: some View {
        NavigationStack {
            Form {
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
                    SecureField(L("الحالية", "Current"), text: $current).textContentType(.password)
                    SecureField(L("الجديدة (٦ أحرف على الأقل)", "New (6+ characters)"), text: $newPassword).textContentType(.newPassword)
                    Button(L("غيّر كلمة المرور", "Change password")) {
                        Task { await run { try await model.session.updateProfile(password: newPassword, current: current) }; current = ""; newPassword = "" }
                    }
                    .disabled(current.isEmpty || newPassword.count < 6)
                }
                PreferencesSections()
                SwiftUI.Section {
                    Button(L("تسجيل الخروج", "Sign out"), role: .destructive) { confirmLogout = true }
                }
                if let message { SwiftUI.Section { Text(message).font(.plex(.footnote)) } }
            }
            .font(.plex(.body))
            .navigationTitle(L("الإعدادات", "Settings"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(L("تم", "Done")) { dismiss() }.bold() } }
            .confirmationDialog(L("تسجيل الخروج من هذا الجهاز؟", "Sign out on this device?"), isPresented: $confirmLogout, titleVisibility: .visible) {
                Button(L("تسجيل الخروج", "Sign out"), role: .destructive) { Task { await model.session.logout(); dismiss() } }
            }
            .onAppear { name = model.session.user?.name ?? "" }
            .onChange(of: photo) { _, item in
                guard let item else { return }
                Task {
                    await run {
                        guard let data = try await item.loadTransferable(type: Data.self), let img = UIImage(data: data),
                              let jpeg = Self.shrink(img) else { return }
                        let url = try await model.session.uploadImage(jpeg)
                        try await model.session.updateProfile(img: url)
                    }
                }
            }
        }
    }

    private func run(_ op: () async throws -> Void) async {
        do { try await op(); message = L("حُفظ ✓", "Saved ✓") }
        catch { message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription }
    }

    /// الصورة ≤ ١ م.ب كما يشترط الخادم
    static func shrink(_ img: UIImage, side: CGFloat, quality: CGFloat) -> Data? {
        let scale = min(1, side / max(img.size.width, img.size.height))
        let size = CGSize(width: img.size.width * scale, height: img.size.height * scale)
        let fmt = UIGraphicsImageRendererFormat.default(); fmt.scale = 1
        let out = UIGraphicsImageRenderer(size: size, format: fmt).image { _ in img.draw(in: CGRect(origin: .zero, size: size)) }
        return out.jpegData(compressionQuality: quality)
    }

    static func shrink(_ img: UIImage) -> Data? {
        let side: CGFloat = 512
        let scale = min(1, side / max(img.size.width, img.size.height))
        let size = CGSize(width: img.size.width * scale, height: img.size.height * scale)
        // مقياس ١: ٥١٢ بكسلًا فعلًا (المقياس الافتراضي ٣× يضاعف الحجم ويقارب حدّ الخادم)
        let fmt = UIGraphicsImageRendererFormat.default()
        fmt.scale = 1
        let out = UIGraphicsImageRenderer(size: size, format: fmt).image { _ in img.draw(in: CGRect(origin: .zero, size: size)) }
        return out.jpegData(compressionQuality: 0.82)
    }
}

/// التفضيلات للزائر والعضو معًا
struct PreferencesForm: View {
    var body: some View {
        Form { PreferencesSections() }
            .navigationTitle(L("الإعدادات", "Settings"))
    }
}

struct PreferencesSections: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme

    var body: some View {
        @Bindable var m = model
        SwiftUI.Section(L("المظهر", "Appearance")) {
            Picker(selection: $m.appearance) {
                ForEach(Appearance.allCases) { Text($0.label.now).tag($0) }
            } label: { Label(L("الإضاءة", "Lighting"), systemImage: "sun.max.fill") }
            .pickerStyle(.segmented)
        }
        SwiftUI.Section(L("اللغة", "Language")) {
            Picker(selection: $m.language) {
                ForEach(AppLanguage.allCases) { Text($0.label).tag($0) }
            } label: { Label(L("لغة التطبيق", "App language"), systemImage: "globe") }
            .pickerStyle(.segmented)
            ContentLangs()
        }
        SwiftUI.Section {
            NavigationLink { AppIconPicker() } label: {
                HStack {
                    Label(L("أيقونة التطبيق", "App icon"), systemImage: "app.badge")
                    Spacer()
                    Text(model.icons.current.title.now).foregroundStyle(theme.inkSoft)
                }
            }
            Picker(selection: $m.launchDestination) {
                Text(L("آخر مكان كنت فيه", "Where I left off")).tag(LaunchDestination.lastPlace)
                Text(L("أكاديميا (الأساس)", "Academia (hub)")).tag(LaunchDestination.hub)
                ForEach(Community.allCases) { c in Text(c.name.now).tag(LaunchDestination.community(c)) }
            } label: { Label(L("يفتح التطبيق على", "Open the app on"), systemImage: "arrow.uturn.forward") }
            HStack {
                Label(L("النسخة \(BuildInfo.stamp)", "Version \(BuildInfo.stamp)"), systemImage: "number")
                Spacer()
                UpdateButton(compact: true)
            }
        } header: { Text(L("التطبيق", "App")) }
        SwiftUI.Section(L("منحنى إيقاع النسيان", "Forgetting curve")) {
            VStack(alignment: .leading, spacing: 6) {
                Text(L("نموذج أكاديميا", "Academia model")).font(.plex(.subheadline, weight: .bold))
                Text(L("المراحل: ", "Stages: ") + model.study(model.space.community ?? .maslakh).cycle.days.map { "\($0)" }.joined(separator: " · ") + L(" يوم، ثم المدى الطويل يتضاعف.", " days, then long term doubles."))
                    .font(.plex(.footnote)).foregroundStyle(theme.inkSoft)
            }
        }
    }
}

/// لغتا المحتوى: بينهما تتنقّل كبسولةُ اللغة في الملخّص والاختبار
private struct ContentLangs: View {
    @State private var mine = Langs.mine
    var body: some View {
        ForEach(0..<2, id: \.self) { i in
            Picker(selection: Binding(get: { mine[i] }, set: { Langs.choose($0, second: i == 1); mine = Langs.mine })) {
                ForEach(Langs.all) { Text($0.name).tag($0.code) }
            } label: { Label(i == 0 ? L("لغة المحتوى الأولى", "First content language") : L("لغة المحتوى الثانية", "Second content language"), systemImage: i == 0 ? "1.circle" : "2.circle") }
        }
    }
}

/// «أيقونة التطبيق»: معاينةٌ لكل أيقونة، والنقر يبدّلها (iOS يعرض تأكيده)
struct AppIconPicker: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme

    var body: some View {
        let groups = Dictionary(grouping: AppIconChoice.allCases, by: { $0.group.now })
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                ForEach(groups.keys.sorted(), id: \.self) { g in
                    Text(g).font(.plex(.headline)).foregroundStyle(theme.ink)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 90), spacing: 16)], spacing: 18) {
                        ForEach(groups[g] ?? []) { choice in
                            Button { Task { await model.icons.set(choice) } } label: {
                                VStack(spacing: 8) {
                                    Image(choice.previewAsset, bundle: .app).resizable().scaledToFit().frame(width: 72, height: 72)
                                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                                        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
                                            .strokeBorder(model.icons.current == choice ? theme.gold : .clear, lineWidth: 3).padding(-4))
                                        .shadow(color: .black.opacity(0.25), radius: 6, y: 3)
                                    Text(choice.title.now).font(.plex(.caption, weight: .bold)).foregroundStyle(theme.ink)
                                }
                            }
                            .buttonStyle(PressScale())
                            .accessibilityAddTraits(model.icons.current == choice ? .isSelected : [])
                        }
                    }
                }
                if let e = model.icons.error { Text(e).font(.plex(.footnote)).foregroundStyle(Theme.danger) }
                if !model.icons.supported { Text(L("هذا الجهاز لا يدعم تبديل الأيقونة", "This device doesn't support alternate icons")).font(.plex(.footnote)) }
            }
            .padding(20)
        }
        .background(theme.bg)
        .navigationTitle(L("أيقونة التطبيق", "App icon"))
    }
}
