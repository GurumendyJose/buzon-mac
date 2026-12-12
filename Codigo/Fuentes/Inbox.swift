import Foundation
import CryptoKit

struct MailItem: Identifiable, Equatable, Sendable {
    let id: String
    let name: String
    let subject: String
    let date: Date
    var unread: Bool
    let link: URL?

    var initials: String {
        name.split(whereSeparator: \.isWhitespace).prefix(2).compactMap(\.first).map { String($0) }.joined().uppercased()
    }

    static func outlookURL(_ raw: String?) -> URL? {
        guard let raw, let url = URL(string: raw), url.scheme == "https", url.user == nil,
              url.password == nil, url.port == nil, let host = url.host?.lowercased(),
              ["outlook.office365.com","outlook.office.com","outlook.live.com","outlook.cloud.microsoft"].contains(host)
        else { return nil }
        return url
    }

    static func sample(_ now: Date = Date()) -> [MailItem] {
        let rows: [(String, String, Int)] = [
            ("Camila Torres","Cambios para la campaña de diciembre",3),
            ("Diego Rivera","Revisión de artes para redes",11),
            ("Sofía León","Fotos aprobadas para el catálogo",26),
            ("Andrés Vera","Nueva propuesta de portada",42),
            ("Valeria Ruiz","Medidas finales de las lonas",59),
            ("Carlos Pérez","Confirmación de la sesión de fotos",84),
            ("Andrea Mora","Comentarios del cliente",112),
            ("Nicolás Ávila","Calendario de publicaciones",148),
            ("Paulina Castro","Archivos editables del proyecto",185),
            ("Mateo García","Resumen de la reunión del equipo",240)
        ]
        return rows.enumerated().map { n, row in
            MailItem(id: "demo-\(n)", name: row.0, subject: row.1, date: now.addingTimeInterval(Double(-row.2 * 60)), unread: [0,1,2,4].contains(n), link: nil)
        }
    }
}

struct InboxLog {
    private var known = Set<String>()
    private var newest: Date?
    private var initialized = false
    private(set) var items = [MailItem]()

    mutating func accept(_ results: [MailItem]) -> [MailItem] {
        var unique = Set<String>()
        let sorted = results.sorted { $0.date > $1.date }.filter { unique.insert($0.id).inserted }
        let fresh = sorted.filter { initialized && !known.contains($0.id) && $0.date >= (newest ?? .distantPast) }
        initialized = true
        if let first = sorted.first { newest = max(newest ?? .distantPast, first.date) }
        if known.count > 1500 { known = Set(items.map(\.id)) }
        known.formUnion(unique)
        items = Array(sorted.prefix(10))
        return fresh
    }
}

struct InboxReply: Decodable {
    struct Address: Decodable { var name: String?; var address: String? }
    struct Person: Decodable { let emailAddress: Address? }
    struct Entry: Decodable {
        let id: String
        let from: Person?
        let sender: Person?
        let subject: String?
        let receivedDateTime: String
        let isRead: Bool
        let webLink: String?
    }
    let value: [Entry]
    static func parse(_ data: Data) throws -> [MailItem] {
        let reply = try JSONDecoder().decode(Self.self, from: data)
        let simple = ISO8601DateFormatter(), fraction = ISO8601DateFormatter()
        fraction.formatOptions = [.withInternetDateTime,.withFractionalSeconds]
        func clean(_ text: String?) -> String? {
            guard let text else { return nil }
            let trimmed = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
            return trimmed.isEmpty ? nil : trimmed
        }
        return try reply.value.map { item in
            guard let date = simple.date(from: item.receivedDateTime) ?? fraction.date(from: item.receivedDateTime) else { throw ServiceError.invalid }
            let who = item.from?.emailAddress ?? item.sender?.emailAddress
            return MailItem(id: item.id, name: clean(who?.name) ?? clean(who?.address) ?? "Remitente desconocido",
                            subject: clean(item.subject) ?? "Sin asunto", date: date, unread: !item.isRead,
                            link: MailItem.outlookURL(item.webLink))
        }
    }
}

enum ServiceError: LocalizedError {
    case invalid, login, denied, unavailable, browser, wrongApp, throttled(TimeInterval)
    var errorDescription: String? {
        switch self {
        case .invalid: return "Microsoft devolvió una respuesta inesperada. Vuelve a intentar."
        case .login: return "Inicia sesión de nuevo en Microsoft."
        case .denied: return "Microsoft no concedió acceso. Revisa el permiso Mail.ReadBasic con TI."
        case .unavailable: return "No se pudo consultar la bandeja de entrada. Revisa la conexión y el buzón de Microsoft 365."
        case .browser: return "No se pudo completar el inicio de sesión en el navegador."
        case .wrongApp: return "Revisa los identificadores y la dirección de retorno con TI."
        case .throttled: return "Microsoft ha limitado las consultas. Se reintentará automáticamente."
        }
    }
}

struct Entra: Equatable, Sendable {
    static let scheme = "msauth.ec.jose.buzon"
    static let callback = scheme + "://auth"
    static let scopes = "https://graph.microsoft.com/Mail.ReadBasic offline_access"
    let client: String
    let tenant: String
    init?(_ client: String, _ tenant: String) {
        guard let app = UUID(uuidString: client.trimmingCharacters(in:.whitespacesAndNewlines)),
              let directory = UUID(uuidString: tenant.trimmingCharacters(in:.whitespacesAndNewlines)) else { return nil }
        self.client = app.uuidString.lowercased()
        self.tenant = directory.uuidString.lowercased()
    }
    var base: String { "https://login.microsoftonline.com/\(tenant)/oauth2/v2.0/" }
    static func encode(_ params: [String:String]) -> String {
        let safe = CharacterSet(charactersIn:"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")
        return params.sorted(by: { $0.key < $1.key }).map { key, value in
            key + "=" + (value.addingPercentEncoding(withAllowedCharacters: safe) ?? "")
        }.joined(separator:"&")
    }
    func login(_ proof: PKCE) -> URL {
        URL(string:base + "authorize?" + Self.encode([
            "client_id":client, "scope":Self.scopes, "redirect_uri":Self.callback,
            "response_type":"code", "response_mode":"query", "prompt":"select_account",
            "state":proof.state, "code_challenge":proof.challenge, "code_challenge_method":"S256"
        ]))!
    }
    static func code(_ url: URL, expected: String) throws -> String {
        guard let parts = URLComponents(url:url,resolvingAgainstBaseURL:false),
              parts.scheme == scheme, parts.host == "auth", parts.user == nil, parts.password == nil,
              parts.port == nil, parts.path.isEmpty || parts.path == "/",
              let params = parts.queryItems, params.filter({ $0.name == "state" }).count == 1,
              params.first(where: { $0.name == "state" })?.value == expected else { throw ServiceError.invalid }
        if params.contains(where: { $0.name == "error" }) { throw ServiceError.denied }
        guard let code = params.first(where: { $0.name == "code" })?.value, !code.isEmpty else { throw ServiceError.invalid }
        return code
    }
}
struct PKCE {
    var verifier: String = PKCE.random()
    var state: String = PKCE.random()
    static func random() -> String {
        var rng = SystemRandomNumberGenerator()
        return base64(Data((0..<32).map{ _ in UInt8.random(in:0...255,using:&rng) }))
    }
    static func base64(_ data: Data) -> String {
        data.base64EncodedString().replacingOccurrences(of:"+",with:"-").replacingOccurrences(of:"/",with:"_").replacingOccurrences(of:"=",with:"")
    }
    var challenge: String { Self.base64(Data(SHA256.hash(data:Data(verifier.utf8)))) }
}
