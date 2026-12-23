import SwiftUI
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
        didSet { L10n.current = language; LocalPrefs.set("lang", language) }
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
    /// «البوّابة» الجارية الآن (إن وُجدت)
    var portal: PortalState?
    /// مواضع أوراق المجتمعات في «استكشاف» والعنوان — لتنطلق البوّابة منها وتعود إليها
    @ObservationIgnored var cardFrames: [Community: CGRect] = [:]
    @ObservationIgnored var headerFrame = CGRect(x: 40, y: 50, width: 160, height: 40)

    let session = SessionStore()
    let icons = AppIconManager()

    @ObservationIgnored private var catalogs: [Community: CatalogStore] = [:]
    @ObservationIgnored private var nooks: [Community: NookStore] = [:]
    @ObservationIgnored private var studies: [Community: StudyStore] = [:]

    init() {
        let lang = LocalPrefs.get("lang", as: AppLanguage.self)
            ?? (Locale.preferredLanguages.first?.hasPrefix("ar") == false ? .en : .ar)
        L10n.current = lang
        language = lang
        appearance = LocalPrefs.get("appearance", as: Appearance.self) ?? .dark
        transitionStyle = LocalPrefs.get("transition", as: SpaceTransition.self) ?? .portal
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
        Typeface.current = Typeface.forSpace(space)
    }

    func catalog(_ c: Community) -> CatalogStore {
        if let s = catalogs[c] { return s }
        let s = CatalogStore(community: c); catalogs[c] = s; return s
    }
    func nook(_ c: Community) -> NookStore {
        if let s = nooks[c] { return s }
        let s = NookStore(community: c); nooks[c] = s; return s
    }
    func study(_ c: Community) -> StudyStore {
        if let s = studies[c] { return s }
        let s = StudyStore(community: c); studies[c] = s; return s
    }

    func enter(_ c: Community) {
        guard space != .community(c), portal == nil else { return }
        entering = true
        if transitionStyle == .portal { PortalDirector.enter(c, model: self); return }
        withAnimation(transitionStyle.animation) { space = .community(c) }
    }
    func leaveToHub() {
        guard space != .hub, portal == nil else { return }
        entering = false
        if transitionStyle == .portal { PortalDirector.leave(model: self); return }
        withAnimation(transitionStyle.animation) { space = .hub }
    }

    /// تبديل المكان بلا انتقالٍ معلن — البوّابة تتولّى الحركة
    func setSpaceSilently(_ s: Space) { space = s }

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
        guard session.isSignedIn else { return }
        for c in Community.allCases {
            await nook(c).pull()
            await study(c).sync()
        }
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
