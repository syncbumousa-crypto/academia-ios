import SwiftUI

/// المشهد كلّه — عامٌّ (public) ليُستعمل من حزمة `AcademiaKit` في Swift Playgrounds،
/// ومن الهدف الرئيسيّ في Xcode (`Main.swift`). نقطة الدخول `@main` خارجه.
public struct AcademiaScene: Scene {
    @State private var model: AppModel

    /// يُبنى مرّةً في عمر التطبيق: قد يعيد SwiftUI إنشاءَ المشهد (‎init‎) وهو يعمل — فكان كلُّ إنشاءٍ يصنع
    /// ‎AppModel‎ جديدًا يُرمى، وفي صنعه يكتب خطَّ المكان العامّ (‎Typeface.current‎) من مكان الإقلاع لا المكانِ الحاليّ
    /// (فيصير المسلخ بخطّ أكاديميا)، ويعيد خطوة «model» فيظنّ مسجّلُ الطيحات أنّ الإقلاع لم يكتمل
    nonisolated(unsafe) private static var shared: AppModel?

    public init() {
        if let m = Self.shared {
            _model = State(initialValue: m)
            return
        }
        CrashReporter.install()
        FontRegistrar.registerAll()
        CrashReporter.step("fonts")
        let m = AppModel()
        Self.shared = m
        _model = State(initialValue: m)
        CrashReporter.step("model")
    }
    @Environment(\.scenePhase) private var phase

    public var body: some Scene {
        WindowGroup {
            RootView()
                // نصوص `L()` تُحسب نصوصًا جاهزة — لا تتبع البيئة؛ فتبديل اللغة يعيد بناء الشجرة
                .id(model.language)
                .environment(model)
                .environment(\.layoutDirection, model.language.direction)
                .environment(\.locale, model.language.locale)
                .preferredColorScheme(model.appearance.scheme)
                .task { CrashReporter.step("boot"); LiveDesign.shared.start(); await model.boot(); CrashReporter.launched() }
                .onChange(of: model.session.isSignedIn) { _, signed in
                    if signed { Task { await model.signedInSync() } }
                }
                .onChange(of: phase) { _, p in
                    if p == .active { CrashReporter.cameToForeground(); LiveDesign.shared.start(); Task { await model.boot() } }
                    if p == .background { CrashReporter.wentToBackground(); LiveDesign.shared.stop(); Task { await model.signedInSync() } }
                }
                .onOpenURL { url in DeepLink.handle(url, model: model) }
        }
    }
}

/// المكان كلّه: الأساس «أكاديميا» أو مجتمعٌ بجلده. الانتقال بينهما تحوّلٌ لا قفزة.
struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.layoutDirection) private var dir
    @State private var showCrash = false
    @State private var crashText = ""
    /// إن طاح التطبيق في المرّة الماضية: يُعرض التقرير **وحده** أولًا — لا يُرسم شيءٌ قد يطيح ثانيةً قبله
    @State private var gate: String? = CrashReporter.lastReport

    var body: some View {
        if let r = gate {
            CrashGate(report: r) {
                CrashReporter.clearReport()
                gate = nil
            }
        } else {
            content
        }
    }

    private var content: some View {
        ZStack {
            switch model.space {
            case .hub:
                HubView()
                    .themed(.hub)
                    .transition(model.transitionStyle.transition(entering: model.entering, rtl: dir == .rightToLeft))
                    .zIndex(model.layer)
            case .community(let c):
                CommunityShell(community: c)
                    .themed(.community(c))
                    .id(c)
                    .transition(model.transitionStyle.transition(entering: model.entering, rtl: dir == .rightToLeft))
                    .zIndex(model.layer)
            }
        }
        .allowsHitTesting(model.choreo == .idle)
        .background(ScreenBackground())   // أرضٌ تحت الكلّ: لا أسود يظهر بين المكانين
        .sheet(isPresented: Binding(get: { model.session.pendingRecoveryCode != nil }, set: { if !$0 { model.session.pendingRecoveryCode = nil } })) {
            RecoveryCodeSheet(code: model.session.pendingRecoveryCode ?? "")
                .themed(model.space)
                .interactiveDismissDisabled()
        }
    }
}

/// الروابط العميقة: `acdemia.com/Almaslakh/…` و`academia://com/maslakh` و`#exam=`
enum DeepLink {
    @MainActor
    static func handle(_ url: URL, model: AppModel) {
        let path = url.path.lowercased() + "/" + (url.host ?? "").lowercased()
        if path.contains("almaslakh") || path.contains("maslakh") { model.enter(.maslakh) }
        else if path.contains("almudarraj") || path.contains("mudarraj") { model.enter(.mudarraj) }
        else if path.contains("thehive") || path.contains("hive") { model.enter(.hive) }
        else if path.contains("platform") || path.contains("expanitionplan") { model.leaveToHub() }
    }
}
