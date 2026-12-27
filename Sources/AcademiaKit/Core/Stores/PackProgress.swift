import Foundation
import Observation

/// ما أنجزه القارئ في «الميدان» على جهازه: المفاهيمُ التي علّمها «أكملته» (`ktok`)، وما شوهد من كلّ شرح (`ac.watch`) وأين وقف (`ac.wpos`)
@MainActor
@Observable
final class PackProgress {
    static let shared = PackProgress()

    /// يزيد مع كلّ تغيّر — تُبنى عليه أعدادُ المجلدات من جديد
    private(set) var rev = 0
    private var done: Set<String>
    private var watch: [String: Double]
    /// خاناتٌ أخفاها القارئ ليتذكّرها: «المفهوم|f» أو «المفهوم|b» (`kthide`)
    private var covered: Set<String>
    @ObservationIgnored private var positions: [String: Double]
    @ObservationIgnored private var lastSave = Date.distantPast

    init() {
        done = Set(LocalPrefs.get("ktok", as: [String].self) ?? [])
        watch = LocalPrefs.get("watch", as: [String: Double].self) ?? [:]
        covered = Set(LocalPrefs.get("kthide", as: [String].self) ?? [])
        positions = LocalPrefs.get("wpos", as: [String: Double].self) ?? [:]
    }

    func isDone(_ id: String) -> Bool { done.contains(id) }

    func toggleDone(_ id: String) {
        if done.contains(id) { done.remove(id) } else { done.insert(id) }
        rev += 1
        LocalPrefs.set("ktok", Array(done))
    }

    func isCovered(_ cell: String) -> Bool { covered.contains(cell) }

    func cover(_ cells: [String], _ on: Bool) {
        if on { covered.formUnion(cells) } else { covered.subtract(cells) }
        LocalPrefs.set("kthide", Array(covered))
    }

    /// نصيبُ الشرح من المشاهدة ٠…١ — وما جاوز ٩٢٪ فقد تمّ
    func watched(_ id: String) -> Double { watch[id] ?? 0 }

    func position(_ id: String) -> Double {
        let p = positions[id] ?? 0
        return p > 3 ? max(0, p - 2) : 0
    }

    func track(_ id: String, at secs: Double, of total: Double) {
        guard total > 1 else { return }
        let raw = secs / total
        let v = raw > 0.92 ? 1 : max(watch[id] ?? 0, raw)
        if raw > 0.96 { positions[id] = nil } else { positions[id] = secs }
        // يُعاد الرسمُ كلَّ واحدٍ بالمئة لا مع كلّ نبضة
        if abs(v - (watch[id] ?? 0)) >= 0.01 || v == 1 && watch[id] != 1 { watch[id] = v; rev += 1 }
        if Date().timeIntervalSince(lastSave) > 4 { lastSave = .now; save() }
    }

    func toggleWatched(_ id: String) {
        if (watch[id] ?? 0) >= 1 { watch[id] = nil } else { watch[id] = 1 }
        positions[id] = nil
        rev += 1
        save()
    }

    func save() {
        LocalPrefs.set("watch", watch)
        LocalPrefs.set("wpos", positions)
    }
}
