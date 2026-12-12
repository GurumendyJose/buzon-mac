import Foundation

// La sesión de prueba intercepta todas las peticiones sin conectarse a Internet.
final class SimulatedNetwork: URLProtocol, @unchecked Sendable {
    struct Step { let path: String; let status: Int; let data: String }
    nonisolated(unsafe) static var steps: [Step] = []
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        let step = Self.steps.removeFirst()
        precondition(request.url!.path.hasSuffix(step.path))
        if step.path == "/messages" {
            precondition(request.httpMethod == "GET" && request.url?.host == "graph.microsoft.com")
            precondition(request.value(forHTTPHeaderField:"Authorization") == "Bearer mock")
        } else {
            precondition(request.httpMethod == "POST" && request.url?.host == "login.microsoftonline.com")
        }
        let res = HTTPURLResponse(url:request.url!,statusCode:step.status,httpVersion:"HTTP/1.1",headerFields:["Retry-After":"61"])!
        client!.urlProtocol(self,didReceive:res,cacheStoragePolicy:.notAllowed)
        client!.urlProtocol(self,didLoad:Data(step.data.utf8))
        client!.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}
@main struct Verificar {
    static func main() async throws {
        let now = Date()
        let sample = MailItem.sample(now)
        var log = InboxLog()
        precondition(log.accept(sample.reversed()).isEmpty && log.items == sample)
        precondition(log.accept(sample).isEmpty)
        let new = MailItem(id:"new",name:"Lola",subject:"Hola",date:now,unread:true,link:nil)
        let second = MailItem(id:"new2",name:"Ana",subject:"Otro",date:now,unread:true,link:nil)
        precondition(log.accept([new,new,second] + sample) == [new,second])
        precondition(log.items.count == 10 && log.items.last == sample[7])
        var read = new
        read.unread = false
        precondition(log.accept([read,second]+sample).isEmpty && !log.items[0].unread)
        precondition(log.accept(sample).isEmpty)
        var empty = InboxLog()
        precondition(empty.accept([]).isEmpty && empty.accept([new]) == [new])
        print("OK · primera carga, orden, duplicados, diez filas, misma fecha, lectura y bandeja vacía")
        let json = #"{"value":[{"id":"1","sender":{"emailAddress":{"address":"prueba@example.org"}},"subject":" ","receivedDateTime":"2026-11-06T12:51:23.456Z","isRead":false,"webLink":"https://outlook.office.com/mail/1"},{"id":"2","receivedDateTime":"2026-11-06T12:51:20Z","isRead":true,"webLink":"https://outlook.office.com.example.org/1"}]}"#
        let mail = try InboxReply.parse(Data(json.utf8))
        precondition(mail[0].unread && mail[0].name == "prueba@example.org" && mail[0].subject == "Sin asunto" && mail[0].link != nil)
        precondition(!mail[1].unread && mail[1].link == nil && MailItem.outlookURL("file:///tmp/a") == nil)
        let proof = PKCE(verifier:"dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk")
        precondition(proof.challenge == "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM")
        let registration = Entra(UUID().uuidString,UUID().uuidString)!
        precondition(Entra("bad","test") == nil)
        precondition(registration.login(proof).absoluteString.contains(proof.challenge))
        let url = URL(string:Entra.callback+"?state=123&code=abcd")!
        precondition((try? Entra.code(url,expected:"123")) == "abcd")
        precondition((try? Entra.code(url,expected:"fake")) == nil)
        precondition(Entra.encode(["code":"a+b/c="]) == "code=a%2Bb%2Fc%3D")
        precondition(!Microsoft.messagesURL.absoluteString.lowercased().contains("body"))
        print("OK · fechas de Microsoft, enlaces permitidos, OAuth, PKCE y validación de estado")
        let token = #"{"access_token":"mock","expires_in":3600,"refresh_token":"mockrefresh"}"#
        SimulatedNetwork.steps = [
            .init(path:"/token",status:200,data:token),
            .init(path:"/messages",status:401,data:""),
            .init(path:"/token",status:200,data:token),
            .init(path:"/messages",status:200,data:json),
            .init(path:"/messages",status:403,data:""),
            .init(path:"/messages",status:429,data:"")
        ]
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [SimulatedNetwork.self]
        let graph = Microsoft(registration,testSession:URLSession(configuration:config))
        try await graph.signIn(code:"test", verifier:proof.verifier)
        let result = try await graph.inbox()
        precondition(result == mail)
        do { _ = try await graph.inbox(); fatalError() } catch ServiceError.denied {}
        for _ in 1...2 {
            do { _ = try await graph.inbox(); fatalError() } catch ServiceError.throttled(let seconds) { precondition(seconds > 58) }
        }
        precondition(SimulatedNetwork.steps.isEmpty)
        await graph.stop()
        print("OK · Microsoft simulado, renovación tras 401, bloqueo 403 y pausa tras 429")
    }
}
