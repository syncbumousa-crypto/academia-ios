import UIKit

/// يُتمّ ما بدأه وإن خرج المستخدمُ من التطبيق في وسطه (حفظُ ركنه وميدانه)
@MainActor
enum Finishing {
    static func run(_ work: @escaping @MainActor () async -> Void) {
        let hold = Hold()
        hold.id = UIApplication.shared.beginBackgroundTask { hold.end() }
        Task { await work(); hold.end() }
    }

    @MainActor
    private final class Hold {
        var id = UIBackgroundTaskIdentifier.invalid
        func end() {
            guard id != .invalid else { return }
            UIApplication.shared.endBackgroundTask(id)
            id = .invalid
        }
    }
}
