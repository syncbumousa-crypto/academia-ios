import SwiftUI
import UIKit
import Observation

/// حال التطبيق العامّة: أين المستخدم (الأساس أو مجتمع)، ولغته، ومظهره، وحسابه، وأيقونته.
@MainActor
@Observable
final class AppModel {
    // MARK: المكان
    var space: Space {
        didSet { Typeface.current = Typeface.forSpace(space); LocalPrefs.set("space", space) }
    }
    /// ما يفتحه التطبيق عند الإقلاع: الأساس، أو آخر مجتمع (الموقع يفتح المسلخ على الجذر)
    var launchDestination: LaunchDestination {
        didSet { LocalPrefs.set("launch", launchDestination) }
    }
    /// «مجتمعاتي» — محلّيّة كما في الموقع (لا مسار لها في الخادم بعد)
    var myCommunities: [Community] {
        didSet { LocalPrefs.set("coms", myCommunities) }
    }

    // MARK: المظهر واللغة
    var language: AppLanguage {
        didSet { L10n.current = language; LocalPrefs.set("lang", language); AppModel.applyTextDirection(language) }
    }
    /// الداكن افتراضيٌّ لكل زائرٍ جديد («أي غريب يفتح الموقع يبدأ معه بنسخة داكنة»)
    var appearance: Appearance {
        didSet { LocalPrefs.set("appearance", appearance) }
    }

    /// طريقة الانتقال بين الأساس والمجتمعات (تُجرَّب من «استكشاف»)
    var transitionStyle: SpaceTransition {
        didSet { LocalPrefs.set("transition", transitionStyle) }
    }
    /// اتجاه آخر انتقال: داخلٌ إلى مجتمع أم خارجٌ إلى الأساس
    private(set) var entering = true
    /// طور «لكلٍّ حركته» الجاري، والورقة المضغوطة، وترتيب الطبقات
    private(set) var choreo: ChoreoPhase = .idle
    private(set) var choreoTarget: Community?
    private(set) var layer: Double = 0
    /// التمرير للأسفل في المكتبة يُخفي الشريط الجانبيّ للآيباد مع الكبسولة
    var railHidden = false
    /// الجوال: نزل القارئ فغاب الاسمُ فوق والشريطُ تحت
    var barsGone = false
    /// صفحةٌ لها كتابتُها أسفلَها (المحادثة): لا شريط
    var barOff = false
    /// بُعدُ الشريط عن أسفل المنطقة الآمنة
    var barLift: CGFloat = -8
    /// كم رسالةً لم تُقرأ في مجموعات كلّ مجتمع (شارةُ «الرسائل»)
    var unread: [Community: Int] = [:]
    /// كم ضُغط بابُ الصفحة المفتوحة: ترجع إلى أوّلها
    var toTop = 0
    /// إزاحة الصفحة الرسوميّة أثناء انسحاب الشريط الجانبي (الكبسولة تعاكسها فتبقى ثابتةً أفقيًّا)
    var pageShift: CGFloat = 0
    /// هامش الصفحة بعد الانسحاب (يتبدّل مع ‎pageShift‎ في نفس اللحظة)
    var railCollapsed = false

    let session = SessionStore()
    let icons = AppIconManager()

    @ObservationIgnored private var catalogs: [Community: CatalogStore] = [:]
    @ObservationIgnored private var nooks: [Community: NookStore] = [:]
    @ObservationIgnored private var studies: [Community: StudyStore] = [:]
    @ObservationIgnored private var mines: [Community: MineStore] = [:]

    init() {
        let lang = LocalPrefs.get("lang", as: AppLanguage.self)
            ?? (Locale.preferredLanguages.first?.hasPrefix("ar") == false ? .en : .ar)
        L10n.current = lang
        language = lang
        AppModel.applyTextDirection(lang)
        appearance = LocalPrefs.get("appearance", as: Appearance.self) ?? .dark
        transitionStyle = LocalPrefs.get("transition", as: SpaceTransition.self) ?? .choreo
        let launch = LocalPrefs.get("launch", as: LaunchDestination.self) ?? .lastPlace
        launchDestination = launch
        myCommunities = LocalPrefs.get("coms", as: [Community].self) ?? []
        switch launch {
        case .hub: space = .hub
        case .community(let c): space = .community(c)
        case .lastPlace: space = LocalPrefs.get("space", as: Space.self) ?? .hub
        }
        // بعد طيحةٍ: ابدأ من الأساس (المكان المحفوظ قد يكون سببها)
        if CrashReporter.lastReport != nil { space = .hub }
        if let s = Rehearsal.space { space = s; APIClient.readOnly = true }
        Typeface.current = Typeface.forSpace(space)
        if Rehearsal.light { appearance = .light }
        if Rehearsal.space != nil { UserDefaults.standard.set(Rehearsal.wide, forKey: "sidebarOpen") }
        if Rehearsal.member { rehearse() }
    }

    private func rehearse() {
        session.pretend(Rehearsal.user)
        nook(.maslakh).pretend(Rehearsal.nook)
        for (key, js) in Rehearsal.study {
            if let xs = try? JSONDecoder().decode([Post].self, from: Data(js.utf8)) { CourseStoreCache.shared.store(.maslakh, key).pretend(xs) }
        }
        var xs = (try? JSONDecoder().decode([MineStore.Item].self, from: Data(Rehearsal.posts.utf8))) ?? []
        // للنزول في الصفحة: ما يملؤها
        if Rehearsal.down { xs = (0..<8).flatMap { k in xs.map { var x = $0; x.id += "\(k)"; return x } } }
        for c in Community.allCases { mine(c).pretend(Rehearsal.user.id, c == .maslakh ? xs : [], seconds: c == .maslakh ? 763_200 : 0) }
    }

    func catalog(_ c: Community) -> CatalogStore {
        if let s = catalogs[c] { return s }
        let s = CatalogStore(community: c); catalogs[c] = s; return s
    }
    func nook(_ c: Community) -> NookStore {
        if let s = nooks[c] { return s }
        let s = NookStore(community: c, uid: { [weak self] in self?.session.uid }); nooks[c] = s; return s
    }
    func study(_ c: Community) -> StudyStore {
        if let s = studies[c] { return s }
        let s = StudyStore(community: c); studies[c] = s; return s
    }
    func mine(_ c: Community) -> MineStore {
        if let s = mines[c] { return s }
        let s = MineStore(community: c); mines[c] = s; return s
    }

    func enter(_ c: Community) {
        guard space != .community(c), choreo == .idle else { return }
        entering = true
        if transitionStyle == .choreo { choreograph(to: .community(c), target: c); return }
        layer += 1
        withAnimation(transitionStyle.animation) { space = .community(c) }
    }
    func leaveToHub() {
        guard space != .hub, choreo == .idle else { return }
        entering = false
        if transitionStyle == .choreo { choreograph(to: .hub, target: nil); return }
        layer += 1
        withAnimation(transitionStyle.animation) { space = .hub }
    }

    /// الخروج عنصرًا عنصرًا ← صبغ الأرض بالمكان الجديد ← الدخول عنصرًا عنصرًا
    private func choreograph(to s: Space, target: Community?) {
        choreoTarget = target
        choreo = .exit
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(Live.dbl("choreo.exit", 0.42)))
            choreo = .arrive
            layer += 1
            withAnimation(.easeInOut(duration: Live.dbl("choreo.wash", 0.34))) { space = s }
            try? await Task.sleep(for: .seconds(Live.dbl("choreo.gap", 0.12)))
            choreo = .idle
            choreoTarget = nil
        }
    }

    func toggleMine(_ c: Community) {
        if let i = myCommunities.firstIndex(of: c) { myCommunities.remove(at: i) } else { myCommunities.append(c) }
    }

    /// عند الإقلاع وعند العودة للواجهة
    func boot() async {
        icons.refresh()
        await session.reconcile()
        if let c = space.community { await catalog(c).refresh() }
    }

    func signedInSync() async {
        guard session.isSignedIn, !Rehearsal.member else { return }
        for c in Community.allCases {
            await nook(c).pull()
            await study(c).sync()
        }
    }

    /// حقول الكتابة من UIKit تحاذي «طبيعيًّا» بلغة الجهاز لا بلغة التطبيق — فجوالٌ إنجليزيّ يضع «ابحث عن مادة…» يسارًا.
    /// فيُفرض اتّجاهُ التطبيق على عناصر UIKit كلّها قبل أن تُبنى (الجذر يُعاد بناؤه مع تبدّل اللغة)
    static func applyTextDirection(_ lang: AppLanguage) {
        let attr: UISemanticContentAttribute = lang == .ar ? .forceRightToLeft : .forceLeftToRight
        UIView.appearance().semanticContentAttribute = attr
        UITextField.appearance().semanticContentAttribute = attr
        UITextView.appearance().semanticContentAttribute = attr
    }
}

enum Appearance: String, Codable, CaseIterable, Identifiable {
    case dark, light, system
    var id: String { rawValue }
    var scheme: ColorScheme? {
        switch self {
        case .dark: .dark
        case .light: .light
        case .system: nil
        }
    }
    var label: L10n.Pair {
        switch self {
        case .dark: .init("داكن", "Dark")
        case .light: .init("فاتح", "Light")
        case .system: .init("حسب الجهاز", "System")
        }
    }
}

enum LaunchDestination: Codable, Hashable {
    case hub, community(Community), lastPlace

}
