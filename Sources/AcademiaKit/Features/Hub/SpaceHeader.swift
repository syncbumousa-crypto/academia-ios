import SwiftUI

/// رأس كل شاشة رئيسية: العلامة واسم المكان (وهو نفسه مبدّل المجتمعات)، وقرص الحساب.
/// هذا مقابلُ `#side-com` المخفيّ في الموقع — هنا ظاهرٌ دائمًا: منه تخرج إلى «أكاديميا» أو تدخل مجتمعًا آخر.
struct SpaceHeader: View {
    var title: String
    @Binding var showAccount: Bool

    var body: some View {
        // العلامة والاسم في الوسط، ترويسةً للموقع
        HStack(spacing: 10) {
            Spacer(minLength: 0)
            SpaceSwitcher(title: title, markSize: 26, titleSize: 20)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 18)
        .padding(.top, 6)
        .padding(.bottom, 8)
    }
}

/// العلامة واسم المكان، وهو نفسه مبدّل المجتمعات (سهمه على يمين العلامة)
struct SpaceSwitcher: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    @Environment(\.space) private var space
    var title: String
    var markSize: CGFloat = 26
    var titleSize: CGFloat = 20
    /// العلامة وحدها والسهم على يمينها (العمود الضيّق)
    var compact = false
    /// الاسم ظاهر — يذوب ويتقلّص عرضه حين يضيق الشريط (فالمبدّل نفسه يتحوّل، لا يُستبدل)
    var titleShown = true

    var body: some View {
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
            if compact {
                // السهم على يمين العلامة (جهة البداية بالعربي) — لا تحتها
                AcademiaMark(size: markSize).foregroundStyle(theme.mark)
                .contentShape(Rectangle())
            } else {
                HStack(spacing: titleShown ? 7 : 0) {
                    // الشريط الضيّق: العلامة وحدها — السهم يذوب مع الاسم
                    Image(systemName: "chevron.down").font(.system(size: 10, weight: .bold)).foregroundStyle(theme.inkSoft)
                        .opacity(titleShown ? 1 : 0)
                        .frame(width: titleShown ? nil : 0)
                        .clipped()
                    AcademiaMark(size: markSize).foregroundStyle(theme.mark)
                    Text(title).font(.display(size: titleSize, weight: .bold)).foregroundStyle(theme.ink).lineLimit(1).fixedSize()
                        .choreo(.name)
                        .opacity(titleShown ? 1 : 0)
                        .frame(width: titleShown ? nil : 0, alignment: .leading)
                        .clipped()
                }
                .contentShape(Rectangle())
            }
        }
        .accessibilityLabel(L("بدّل المجتمع", "Switch community"))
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


/// الشريط السفليّ يصغر بالنزول (أيقوناتٌ بلا أسماء، ينخفض) ويكبر بالصعود — iOS 26
struct MinimizingTabBar: ViewModifier {
    @Environment(\.horizontalSizeClass) private var hSize
    func body(content: Content) -> some View {
        #if compiler(>=6.2)
        // على الآيفون وحده: على الآيباد يقع الشريط أعلى الشاشة، وتصغيرُه بالنزول يُغيّبه كلّه
        if #available(iOS 26.0, *), hSize == .compact {
            content.tabBarMinimizeBehavior(.onScrollDown)
        } else {
            content
        }
        #else
        content
        #endif
    }
}
