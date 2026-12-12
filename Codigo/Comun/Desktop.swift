import Foundation
import CryptoKit

struct DesktopRow: Identifiable, Codable, Sendable, Equatable {
    let id: String
    let name: String
    let subject: String
    let date: Date
    let unread: Bool
    init(_ mail: MailItem) {
        id = Self.key(mail.id)
        name = String(mail.name.prefix(80))
        subject = String(mail.subject.prefix(180))
        date = mail.date
        unread = mail.unread
    }
    static func key(_ id: String) -> String {
        SHA256.hash(data:Data(id.utf8)).map { String(format:"%02x",$0) }.joined()
    }
    var link: URL { URL(string:"buzonmac://correo/\(id)")! }
}
enum Destination: Equatable {
    case menu, settings, mail(String)
    init?(_ url: URL) {
        guard url.scheme == "buzonmac", url.query == nil, url.fragment == nil,
              url.port == nil, url.user == nil, url.password == nil else { return nil }
        switch url.host {
        case "entrada" where url.path.isEmpty: self = .menu
        case "ajustes" where url.path.isEmpty: self = .settings
        case "correo":
            let token = String(url.path.dropFirst())
            guard token.count == 64, token.allSatisfy(\.isHexDigit) else { return nil }
            self = .mail(token.lowercased())
        default: return nil
        }
    }
}

struct DesktopSnapshot: Codable, Equatable, Sendable {
    enum Mode: String, Codable, Sendable { case demo, ready, waiting, offline, idle }
    static let kind = "ec.jose.buzon.widget.entrada"
    static let menu = URL(string:"buzonmac://entrada")!
    static let settings = URL(string:"buzonmac://ajustes")!
    let rows: [DesktopRow]
    let stamp: Date
    let mode: Mode
    var unread: Int { rows.filter(\.unread).count }
    init(_ rows: [MailItem], _ mode:Mode, _ stamp: Date = .now) {
        self.mode = mode
        self.stamp = stamp
        self.rows = mode == .waiting || mode == .idle ? [] : rows.prefix(10).map(DesktopRow.init)
    }
    static func sample(_ date: Date = .now) -> Self { Self(MailItem.sample(date),.demo,date) }
    func fresh(at date:Date) -> Self {
        if date.timeIntervalSince(stamp) > 1800 && mode != .demo { return Self([],.idle,date) }
        return self
    }
    func changed(from previous: Self?) -> Bool {
        guard let previous else { return true }
        return previous.rows != rows || previous.mode != mode
    }
}

enum SharedInbox {
    static var group: String? {
        guard let name = Bundle.main.object(forInfoDictionaryKey:"BuzonAppGroup") as? String, !name.isEmpty else { return nil }
        return name
    }
    static var file: URL? {
        guard let group else { return nil }
        return FileManager.default.containerURL(forSecurityApplicationGroupIdentifier:group)?.appendingPathComponent("entrada-v2.json")
    }
    static func save(_ snapshot:DesktopSnapshot, to url: URL) throws {
        let data = try JSONEncoder().encode(snapshot)
        try data.write(to:url,options:.atomic)
        try FileManager.default.setAttributes([.posixPermissions:0o600],ofItemAtPath:url.path)
        var local = url
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? local.setResourceValues(values)
    }
    static func read(_ url:URL, at date:Date) -> DesktopSnapshot {
        guard let data = try? Data(contentsOf:url),
              let snapshot = try? JSONDecoder().decode(DesktopSnapshot.self,from:data), snapshot.rows.count <= 10,
              snapshot.rows.allSatisfy({ $0.id.count == 64 && $0.id.allSatisfy(\.isHexDigit) }) else {
            return DesktopSnapshot([],.idle,date)
        }
        return snapshot.fresh(at:date)
    }
    static func current() -> DesktopSnapshot {
        guard group != nil else { return .sample() }
        guard let file else { return DesktopSnapshot([],.idle) }
        return read(file,at:.now)
    }
}
