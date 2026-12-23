import SwiftUI

/// رأس كل شاشة رئيسية: العلامة واسم المكان (وهو نفسه مبدّل المجتمعات)، وقرص الحساب.
/// هذا مقابلُ `#side-com` المخفيّ في الموقع — هنا ظاهرٌ دائمًا: منه تخرج إلى «أكاديميا» أو تدخل مجتمعًا آخر.
struct SpaceHeader: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    @Environment(\.space) private var space
    var title: String
    @Binding var showAccount: Bool

    var body: some View {
        HStack(spacing: 10) {
            Menu {
                Section(L("أنت الآن في", "You're in")) {
                    Button {
                        model.leaveToHub()
                    } label: {
                        Label(L("أكاديميا — بلا مجتمع", "Academia — no community"), systemImage: space == .hub ? "checkmark" : "sparkles")
                    }
                    ForEach(Community.allCases) { c in
                        Button {
                            model.enter(c)
                        } label: {
                            Label(c.name.now, systemImage: space == .community(c) ? "checkmark" : "building.columns")
                        }
                    }
                }
            } label: {
                HStack(spacing: 8) {
                    AcademiaMark(size: 26).foregroundStyle(theme.mark)
                    Text(title).font(.display(size: 20, weight: .bold)).foregroundStyle(theme.ink).lineLimit(1)
                        .choreo(.name)
                    Image(systemName: "chevron.down").font(.system(size: 11, weight: .bold)).foregroundStyle(theme.inkSoft)
                }
                .contentShape(Rectangle())
            }
            .accessibilityLabel(L("بدّل المجتمع", "Switch community"))
            Spacer()
            Button { showAccount = true } label: { ProfileDisc(user: model.session.user) }
                .buttonStyle(.plain)
                .accessibilityLabel(model.session.isSignedIn ? L("حسابي والإعدادات", "Account & settings") : L("تسجيل الدخول", "Sign in"))
        }
        .padding(.horizontal, 18)
        .padding(.top, 6)
        .padding(.bottom, 8)
    }
}


/// قرص الحساب في الزاوية السفلى من جهة البداية (يمينًا بالعربي) — فوق الشريط على الآيفون، وفي الزاوية على الآيباد
struct ProfileCorner: ViewModifier {
    @Environment(AppModel.self) private var model
    @Environment(\.horizontalSizeClass) private var size
    @Binding var showAccount: Bool
    func body(content: Content) -> some View {
        content.overlay(alignment: .bottomLeading) {
            Button { showAccount = true } label: {
                ProfileDisc(user: model.session.user)
                    .padding(4)
                    .glass(Circle())
            }
            .buttonStyle(.plain)
            .padding(.leading, 18)
            .padding(.bottom, size == .compact ? 64 : 22)
            .accessibilityLabel(model.session.isSignedIn ? L("حسابي والإعدادات", "Account & settings") : L("تسجيل الدخول", "Sign in"))
        }
    }
}


/// الشريط الأساسيّ بهويّةٍ محايدة كالموقع: المختار بحبر الصفحة لا بلون المجتمع
struct NeutralTabs: ViewModifier {
    @Environment(\.theme) private var theme
    func body(content: Content) -> some View { content.tint(theme.ink) }
}

/// ومحتوى كلّ تبويبٍ يستعيد لون مجتمعه (الشريط وحده محايد)
struct ContentTint: ViewModifier {
    @Environment(\.theme) private var theme
    func body(content: Content) -> some View { content.tint(theme.isDark ? theme.tintText : theme.tint) }
}
