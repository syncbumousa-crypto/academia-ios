import SwiftUI

/// ما يُكتب في إطار المساحة: عددُها البطل وتفصيلان تحته
struct AreaFacts: Hashable {
    var hero = 0
    var first = ("", "")
    var second = ("", "")
    /// هل للمساحة عمودُ تفاعل (المراجعُ بلا عمود)
    var social = true
    /// من نبّه على خطأٍ في شيءٍ منها
    var warns = 0

    static func == (a: Self, b: Self) -> Bool { a.hero == b.hero && a.first == b.first && a.second == b.second && a.social == b.social && a.warns == b.warns }
    func hash(into h: inout Hasher) { h.combine(hero) }

    init(_ a: PackArea, _ p: PackData) {
        func n(_ v: Int, _ w: String) -> (String, String) { ("\(v)", w) }
        let folder = L("مجلد", "folders")
        switch a {
        case .videos:
            let vs = p.videos.videos
            let secs = vs.reduce(0.0) { $0 + ($1.duration ?? 0) }
            hero = vs.count
            first = n(p.videos.folders, folder)
            second = (Clock.text(secs), L("ساعة", "hours"))
        case .references:
            hero = p.references.count
            first = n(p.references.reduce(0) { $0 + ($1.pages ?? 0) }, L("صفحة", "pages"))
            second = n(p.marks.count, L("تظليل", "highlights"))
            social = false
        case .summary:
            let cards = p.summary.leaves
            hero = cards.count
            warns = cards.reduce(0) { if case .card(let c) = $1 { return $0 + c.seal.warns }; return $0 }
            first = n(p.summary.folders, folder)
            second = n(Set(p.marks.flatMap(\.concepts)).count, L("مربوطة", "linked"))
        case .bank:
            let leaves = p.bank.leaves
            hero = leaves.count
            warns = leaves.reduce(0) { if case .question(let q) = $1 { return $0 + q.seal.warns }; return $0 }
            first = n(p.bank.folders, folder)
            second = n(leaves.filter { if case .question(let q) = $0 { return !q.links.isEmpty || q.key != nil }; return false }.count, L("مربوطة", "linked"))
        }
    }
}

extension PackArea {
    /// اسمُ أيقونته في ‎SiteIcon‎
    var site: String {
        switch self {
        case .videos: return "vid"
        case .references: return "ref"
        case .summary: return "sum"
        case .bank: return "bank"
        }
    }
}

/// رمزُ الريال السعوديّ الرسميّ — مسارُه من الموقع
struct RiyalMark: Shape {
    private static let d = "M750,1119C730,1163,716,1211,711,1262L1136,1172C1156,1127,1169,1079,1174,1028ZM1136,901C1156,857,1169,809,1174,758L843,828L843,693L1136,631C1156,587,1169,538,1174,488L843,558L843,72C793,100,748,138,711,183L711,586L579,614L579,6C528,34,483,72,447,117L447,642L151,705C131,750,117,798,112,849L447,777L447,948L88,1024C68,1068,55,1117,50,1167L425,1088C456,1081,482,1063,499,1038L568,936C575,926,579,913,579,899L579,749L711,721L711,992Z"
    func path(in r: CGRect) -> Path {
        let k = min(r.width / 1150, r.height / 1270)
        return Glyph.path(Self.d[...]).applying(CGAffineTransform(translationX: -40, y: 0).concatenating(CGAffineTransform(scaleX: k, y: k)))
            .applying(CGAffineTransform(translationX: r.minX, y: r.minY))
    }
}
