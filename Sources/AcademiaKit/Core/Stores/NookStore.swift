import Foundation
import Observation

/// «الركن»: أترام المستخدم وموادّ كل ترم وتاريخاه — `udoc kind=nook` في كل مجتمع.
///
/// المزامنة **بالعمليات لا بالنُّسخ**: نجذب المستند الخام، ونطبّق العملية عليه وحدها
/// (فلا تضيع حقولٌ لا يعرفها التطبيق: picks، libBin…)، ونكتب بـ`base`.
/// وعند ٤٠٩ `stale` نجذب ثانيةً ونعيد تطبيق العملية نفسها. وشواهد الترم كما في المحرّك:
/// `termAt[t]` متى تبدّل، و`termsGone[t]` متى حُذف — والحذف صريحٌ لا يُستنتج.
@MainActor
@Observable
final class NookStore {
    let community: Community
    private(set) var raw: [String: JSONValue] = [:]
    private(set) var rev: Int = 0
    private(set) var loading = false
    private(set) var error: String?

    struct Term: Identifiable, Hashable {
        var id: String { name }
        var name: String
        var start: Date?
        var end: Date?
        var codes: [String]

        var isCurrent: Bool {
            guard let start, let end else { return false }
            let now = Date()
            return start <= now && now <= end.addingTimeInterval(86_400)
        }
        var progress: Double? {
            guard let start, let end, end > start else { return nil }
            return min(1, max(0, Date().timeIntervalSince(start) / end.timeIntervalSince(start)))
        }
    }

    enum Op {
        case addTerm(String)
        case deleteTerm(String)
        case renameTerm(String, String)
        case setDates(String, Date?, Date?)
        case addCourse(String, String)
        case removeCourse(String, String)
    }

    init(community: Community) {
        self.community = community
        if let cached = DiskCache.load([String: JSONValue].self, key: "nook.\(community.rawValue)") { raw = cached }
        rev = LocalPrefs.get("nookrev.\(community.rawValue)", as: Int.self) ?? 0
    }

    /// للفحص التلقائيّ (‎Rehearsal‎)
    func pretend(_ json: String) { raw = (try? JSONDecoder().decode([String: JSONValue].self, from: Data(json.utf8))) ?? raw }

    var terms: [Term] {
        let names = raw["terms"]?.array?.compactMap(\.string) ?? []
        return names.map { n in
            let d = raw["termDates"]?[n]
            let codes = (raw["libs"]?[n]?.array ?? []).compactMap { $0["code"]?.string }
            return Term(name: n, start: Self.day(d?["s"]?.string), end: Self.day(d?["e"]?.string), codes: codes)
        }
    }

    /// الترم الحاليّ: الذي يحوي اليوم، وإلا آخر ترمٍ فيه مواد
    var currentTerm: Term? { terms.first(where: \.isCurrent) ?? terms.last(where: { !$0.codes.isEmpty }) ?? terms.last }

    func pull() async {
        loading = true; defer { loading = false }
        do {
            let r: UDocResponse = try await APIClient.shared.json(.init(path: "/udoc", query: [.init(name: "kind", value: "nook")], community: community))
            raw = r.data?.object ?? [:]
            rev = r.revision
            persist()
            error = nil
        } catch let e as APIError where e.isAuth {
            error = nil
        } catch {
            self.error = (error as? LocalizedError)?.errorDescription
        }
    }

    func apply(_ op: Op) async {
        // تفاؤليًّا محلّيًّا أولًا
        var local = raw
        Self.patch(&local, op)
        raw = local
        persist()

        for attempt in 0..<3 {
            var doc = raw
            if attempt > 0 {
                await pull()
                doc = raw
                Self.patch(&doc, op)
            }
            do {
                let body = UDocWrite(kind: "nook", data: .object(doc), base: rev, force: nil)
                let r: UDocWriteResult = try await APIClient.shared.json(.init(method: .put, path: "/udoc", body: APIClient.body(body), community: community))
                raw = doc
                rev = Int(r.rev?.value ?? Int64(rev + 1))
                persist()
                error = nil
                return
            } catch let e as APIError where e.code == "stale" {
                continue
            } catch {
                self.error = (error as? LocalizedError)?.errorDescription
                return
            }
        }
    }

    // MARK: تطبيق العملية على المستند الخام

    static func patch(_ d: inout [String: JSONValue], _ op: Op) {
        let now = JSONValue.number(Double(Int(Date().timeIntervalSince1970)))
        var terms = d["terms"]?.array?.compactMap(\.string) ?? []
        var libs = d["libs"]?.object ?? [:]
        var dates = d["termDates"]?.object ?? [:]
        var at = d["termAt"]?.object ?? [:]
        var gone = d["termsGone"]?.object ?? [:]

        switch op {
        case .addTerm(let n):
            guard !terms.contains(n) else { break }
            terms.append(n); at[n] = now; gone[n] = nil
        case .deleteTerm(let n):
            terms.removeAll { $0 == n }; libs[n] = nil; dates[n] = nil; gone[n] = now
        case .renameTerm(let a, let b):
            guard let i = terms.firstIndex(of: a), !terms.contains(b) else { break }
            terms[i] = b
            libs[b] = libs[a]; libs[a] = nil
            dates[b] = dates[a]; dates[a] = nil
            gone[a] = now; at[b] = now
        case .setDates(let n, let s, let e):
            var o = dates[n]?.object ?? [:]
            o["s"] = s.map { JSONValue.string(dayString($0)) } ?? JSONValue.null
            o["e"] = e.map { JSONValue.string(dayString($0)) } ?? JSONValue.null
            dates[n] = .object(o); at[n] = now
        case .addCourse(let n, let code):
            var xs = libs[n]?.array ?? []
            if !xs.contains(where: { $0["code"]?.string == code }) { xs.append(.object(["code": .string(code)])) }
            libs[n] = .array(xs); at[n] = now
            if !terms.contains(n) { terms.append(n) }
        case .removeCourse(let n, let code):
            var xs = libs[n]?.array ?? []
            xs.removeAll { $0["code"]?.string == code }
            libs[n] = .array(xs); at[n] = now
        }
        d["terms"] = .array(terms.map { .string($0) })
        d["libs"] = .object(libs)
        d["termDates"] = .object(dates)
        d["termAt"] = .object(at)
        d["termsGone"] = .object(gone)
    }

    private func persist() {
        DiskCache.save(raw, key: "nook.\(community.rawValue)")
        LocalPrefs.set("nookrev.\(community.rawValue)", rev)
    }

    private static let dayFmt: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()
    static func day(_ s: String?) -> Date? { s.flatMap { dayFmt.date(from: String($0.prefix(10))) } }
    static func dayString(_ d: Date) -> String { dayFmt.string(from: d) }

    // MARK: سجلّ الغياب الشخصي (محلّيّ في هذه النسخة)

    func myAbsence(_ code: String) -> (abs: Int, late: Int) {
        let v = LocalPrefs.get("abs.\(community.rawValue).\(code)", as: [Int].self) ?? [0, 0]
        return (v.first ?? 0, v.dropFirst().first ?? 0)
    }
    func setMyAbsence(_ code: String, abs: Int, late: Int) {
        LocalPrefs.set("abs.\(community.rawValue).\(code)", [max(0, abs), max(0, late)])
    }
}
