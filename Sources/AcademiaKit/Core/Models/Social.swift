import Foundation

// MARK: - الحساب

struct PublicUser: Codable, Hashable, Sendable {
    var id: String
    var name: String
    var email: String?
    var img: String?
}

struct MeResponse: Codable, Sendable { var user: PublicUser? }
struct AuthResponse: Codable, Sendable {
    var user: PublicUser
    var tok: String
    /// رمز الاسترجاع — يُعرض مرة واحدة بعد الإنشاء أو الاسترجاع. لا طريق غيره لاستعادة الحساب.
    var recovery: String?
}

// MARK: - التعليقات (تتعلّق بعقدةٍ داخل المساهمة)

struct Comment: Codable, Identifiable, Hashable, Sendable {
    var id: String
    var nid: String?
    var parent: String?
    var uid: String?
    var face: FlexInt?
    var txt: String
    var ts: FlexInt?
    var name: String?
    var img: String?
    var lk: JSONValue?
    var mine: JSONValue?

    var date: Date? { Stamp.date(ts?.value) }
}

struct CommentsResponse: Codable, Sendable { var pid: String?; var comments: [Comment] }

// MARK: - المجموعات (محادثات المواد) — الطوابع هنا أجزاء ألف

struct GroupLast: Codable, Hashable, Sendable {
    var name: String?
    var uid: String?
    var txt: String?
    var del: JSONValue?
    var ts: FlexInt?
}

struct ChatGroup: Codable, Identifiable, Hashable, Sendable {
    var id: String
    var code: String?
    var name: String
    var descr: String?
    var vis: String?           // pub | priv
    var ts: FlexInt?
    var last_ts: FlexInt?
    var n: FlexInt?
    var online: FlexInt?
    var my: String?            // "" | owner | member | pending
    var unread: FlexInt?
    var muted: JSONValue?
    var pinned: JSONValue?
    var last: GroupLast?

    var isPrivate: Bool { vis == "priv" }
    var isMember: Bool { my == "owner" || my == "member" }
    var isPending: Bool { my == "pending" }
    var initials: String {
        let w = name.split(separator: " ")
        let a = w.first.map { String($0.prefix(1)) } ?? ""
        let b = w.dropFirst().first.map { String($0.prefix(1)) } ?? ""
        return a + b
    }
}

struct GroupsResponse: Codable, Sendable { var groups: [ChatGroup]; var me: String? }

struct ChatMessage: Codable, Identifiable, Hashable, Sendable {
    var id: String
    var uid: String?
    var txt: String?
    var reply: String?
    var ts: FlexInt?
    var kind: String?          // txt | img | file | sys
    var meta: JSONValue?
    var edited: JSONValue?
    var deleted: JSONValue?
    var name: String?
    var img: String?

    var date: Date? { Stamp.date(ts?.value) }
    var imageURL: URL? { kind == "img" ? APIClient.assetURL(meta?["url"]?.string) : nil }
}

struct MessagesResponse: Codable, Sendable {
    var msgs: [ChatMessage]
    var me: String?
    var owner: String?
    var n: FlexInt?
    var online: FlexInt?
    var more: JSONValue?
}

struct GroupSync: Codable, Sendable {
    var now: FlexInt
    var groups: [ChatGroup]?
    var chg: [String: FlexInt]?
}

// MARK: - مستندات المستخدم (udoc) — تزامن تفاؤلي بـ`base`

struct UDocResponse: Codable, Sendable {
    var kind: String
    var data: JSONValue?
    var rev: FlexInt?
    var updated: FlexInt?
}

struct UDocWrite: Codable, Sendable {
    var kind: String
    var data: JSONValue
    var base: Int?
    var force: Bool?
}

struct UDocWriteResult: Codable, Sendable { var ok: Bool?; var kind: String?; var rev: FlexInt?; var updated: FlexInt? }

extension UDocResponse { var revision: Int { Int(rev?.value ?? 0) } }
