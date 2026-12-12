import Foundation

private final class NoRedirect: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

actor Microsoft {
    struct Tokens: Decodable {
        let access_token: String
        let refresh_token: String?
        let expires_in: Int
    }
    private let registration: Entra
    private let session: URLSession
    private var access = ""
    private var renewal: String?
    private var expires = Date.distantPast
    private var retryAfter = Date.distantPast

    init(_ registration: Entra, refresh: String? = nil, testSession: URLSession? = nil) {
        self.registration = registration
        self.renewal = refresh
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 20
        config.timeoutIntervalForResource = 35
        config.httpShouldSetCookies = false
        config.urlCache = nil
        config.urlCredentialStorage = nil
        self.session = testSession ?? URLSession(configuration:config, delegate:NoRedirect(), delegateQueue:nil)
    }
    func stop() {
        session.invalidateAndCancel()
        access = ""
        renewal = nil
    }
    func refreshSecret() -> String? { renewal }

    private func perform(_ request: URLRequest) async throws -> Data {
        guard Date() >= retryAfter else { throw ServiceError.throttled(retryAfter.timeIntervalSinceNow) }
        let (data,response) = try await session.data(for:request)
        guard let http = response as? HTTPURLResponse else { throw ServiceError.invalid }
        switch http.statusCode {
        case 200: return data
        case 400:
            if let obj = try? JSONSerialization.jsonObject(with:data) as? [String:Any],
               let reason = obj["error"] as? String, reason == "invalid_grant" || reason == "interaction_required" { throw ServiceError.login }
            throw ServiceError.wrongApp
        case 401: throw ServiceError.login
        case 403: throw ServiceError.denied
        case 429, 503:
            let wait = max(10, TimeInterval(http.value(forHTTPHeaderField:"Retry-After") ?? "") ?? 60)
            retryAfter = Date().addingTimeInterval(wait)
            throw ServiceError.throttled(wait)
        default: throw ServiceError.unavailable
        }
    }

    private func exchange(_ fields: [String:String]) async throws {
        var params = fields
        params["client_id"] = registration.client
        params["scope"] = Entra.scopes
        var request = URLRequest(url: URL(string:registration.base + "token")!)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded",forHTTPHeaderField:"Content-Type")
        request.httpBody = Data(Entra.encode(params).utf8)
        let data = try await perform(request)
        try Task.checkCancellation()
        let token = try JSONDecoder().decode(Tokens.self,from:data)
        access = token.access_token
        renewal = token.refresh_token ?? renewal
        expires = Date().addingTimeInterval(TimeInterval(token.expires_in - 120))
    }

    func signIn(code: String, verifier: String) async throws {
        try await exchange(["grant_type":"authorization_code", "code":code, "code_verifier":verifier, "redirect_uri":Entra.callback])
    }
    private func refresh() async throws {
        guard let renewal else { throw ServiceError.login }
        try await exchange(["grant_type":"refresh_token","refresh_token":renewal])
    }

    static let messagesURL: URL = {
        var url = URLComponents(string:"https://graph.microsoft.com/v1.0/me/mailFolders/inbox/messages")!
        url.queryItems = [
            .init(name:"$select",value:"id,from,sender,subject,receivedDateTime,isRead,webLink"),
            .init(name:"$orderby",value:"receivedDateTime desc"),
            .init(name:"$top",value:"50")
        ]
        return url.url!
    }()

    private func fetch() async throws -> [MailItem] {
        var request = URLRequest(url:Self.messagesURL,cachePolicy:.reloadIgnoringLocalCacheData)
        request.setValue("Bearer " + access, forHTTPHeaderField:"Authorization")
        request.setValue("IdType=\"ImmutableId\"", forHTTPHeaderField:"Prefer")
        let data = try await perform(request)
        return try InboxReply.parse(data)
    }

    func inbox() async throws -> [MailItem] {
        if access.isEmpty || Date() >= expires { try await refresh() }
        do { return try await fetch() }
        catch ServiceError.login { try await refresh(); return try await fetch() }
    }
}
