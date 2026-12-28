import SwiftUI

/// ورقةُ الحساب: للزائر تسجيلٌ ودخول، وللعضو «الإعدادات» — الملف · المظهر · اللغة · الأيقونة · مكان الإقلاع · الخروج.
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
    @Environment(\.horizontalSizeClass) private var hSize
    @Environment(\.space) private var space
    /// بابٌ في الشريط لا ورقة: اسمُ المكان فوقه في الجوال، ولا «إغلاق» له
    var home: String?
    enum Mode { case login, join, recover }
    @State private var mode: Mode = .login
    @State private var name = ""
    @State private var email = ""
    @State private var password = ""
    @State private var code = ""
    @State private var busy = false
    @State private var error: String? = nil
    @State private var showSettings = false
    /// لوحةُ الترس (الجوال)
    @State private var gear = Rehearsal.part == "settings"

    var body: some View {
        NavigationStack {
            page
                .toolbar(home == nil ? .automatic : .hidden, for: .navigationBar)
                .toolbar {
                    if home == nil { ToolbarItem(placement: .cancellationAction) { Button(L("إغلاق", "Close")) { dismiss() } } }
                    ToolbarItem(placement: .primaryAction) { Button { showSettings = true } label: { Image(systemName: "gearshape") } }
                }
                .navigationDestination(isPresented: $showSettings) { PreferencesForm() }
        }
        .modifier(ClearsSidebar(on: home != nil))
    }

    @ViewBuilder private var page: some View {
        if let home {
            form.phoneTop(home, icon: "nav-gear", label: L("الإعدادات", "Settings"), open: $gear) { SettingsCard { gear = false; showSettings = true } }
                .safeAreaInset(edge: .top, spacing: 0) { if hSize != .compact { PadTop { if space == .hub { GearDisc { showSettings = true } } } } }
        } else { form }
    }

    private var form: some View {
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
                        .fieldAlignment()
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

                Text(home == nil ? L("وأنت زائر تقدر تتصفّح المكتبة وتذاكر البطائق وتختبر.", "As a guest you can browse, study cards and take tests.")
                                 : L("إذا سجلت دخولك تطلع لك هنا مساهماتك وأرقامك. وأنت زائر تقدر تتصفّح المكتبة وتذاكر البطائق وتختبر.",
                                     "Sign in and your posts and numbers live here. As a guest you can browse, study cards and take tests."))
                    .font(.plex(.footnote)).lineSpacing(5).foregroundStyle(theme.inkSoft).multilineTextAlignment(.center).padding(.top, 10)
            }
            .padding(24)
            .frame(maxWidth: 508).frame(maxWidth: .infinity)
            .padding(.bottom, home != nil && hSize == .compact ? PhoneBar.tail : 0)
            .returnsToTop()
        }
        .barsFollowScroll()
        .background(ScreenBackground())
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

// MARK: - الإعدادات

/// لوحةُ الترس: ما يُغيَّر بلمسة، وبابُ الباقي
struct SettingsCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    /// الإعداداتُ كلُّها
    let all: () -> Void

    var body: some View {
        @Bindable var m = model
        VStack(alignment: .leading, spacing: 0) {
            PopTitle(L("الإعدادات", "Settings"), size: 20)
            Menu {
                Picker(L("اللغة", "Language"), selection: $m.language) { ForEach(AppLanguage.allCases) { Text($0.label).tag($0) } }
            } label: { row(L("اللغة", "Language"), model.language.label) }
            Menu {
                Picker(L("المظهر", "Appearance"), selection: $m.appearance) { ForEach(Appearance.allCases) { Text($0.label.now).tag($0) } }
            } label: { row(L("المظهر", "Appearance"), model.appearance.label.now) }
            Button(action: all) { row(L("كل الإعدادات", "All settings"), nil) }.buttonStyle(.plain)
        }
        .padding(.bottom, 6)
    }

    private func row(_ title: String, _ value: String?) -> some View {
        HStack(spacing: 10) {
            Text(title).font(.postText(size: 15, weight: .bold)).foregroundStyle(theme.ink)
            Spacer(minLength: 8)
            if let value { Text(value).font(.postText(size: 13, weight: .medium)).foregroundStyle(theme.isDark ? theme.ink.opacity(0.7) : theme.inkSoft) }
            else { Image(systemName: "chevron.forward").font(.system(size: 11, weight: .bold)).foregroundStyle(theme.inkSoft) }
        }
        .lineLimit(1)
        .padding(.horizontal, 10).frame(height: 44)
        .contentShape(Rectangle())
    }
}

/// ورقةُ الإعدادات كلِّها: للعضو ملفُّه معها
struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let member = model.session.isSignedIn
        NavigationStack {
            SkinnedForm {
                if member { ProfileSections() }
                PreferencesSections()
                if member { SignOutSection { dismiss() } }
            }
            .navigationTitle(L("الإعدادات", "Settings"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(L("تم", "Done")) { dismiss() }.bold() } }
        }
    }
}

/// التفضيلات للزائر والعضو معًا
struct PreferencesForm: View {
    var body: some View {
        SkinnedForm { PreferencesSections() }
            .contentMargins(.bottom, PhoneBar.tail, for: .scrollContent)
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
        SwiftUI.Section(L("مذاكرتك", "Your study")) {
            NavigationLink { ExamsLog() } label: { door(L("سجل الاختبارات", "Exam history"), "nav-past") }
            if model.session.isSignedIn { NavigationLink { WhoSees() } label: { door(L("من يشوف وش", "Who sees what"), "nav-lock") } }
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

private func door(_ title: String, _ icon: String) -> some View { Label { Text(title) } icon: { GlyphIcon(icon, size: 21) } }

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
