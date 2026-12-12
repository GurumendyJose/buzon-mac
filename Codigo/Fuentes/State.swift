import SwiftUI
import UserNotifications
import WidgetKit
import AuthenticationServices
import Security

private enum Vault {
    static var base: [CFString:Any] { [
        kSecClass:kSecClassGenericPassword, kSecAttrService:"ec.jose.buzon.microsoft",
        kSecAttrAccount:"sesion-institucional", kSecAttrSynchronizable:false
    ] }
    static func get() -> String? {
        var query = base
        query[kSecReturnData] = true
        query[kSecMatchLimit] = kSecMatchLimitOne
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary,&result) == errSecSuccess, let data = result as? Data else { return nil }
        return String(data:data,encoding:.utf8)
    }
    static func put(_ token:String) -> Bool {
        let update = [kSecValueData:Data(token.utf8)]
        let status = SecItemUpdate(base as CFDictionary,update as CFDictionary)
        if status == errSecSuccess { return true }
        guard status == errSecItemNotFound else { return false }
        var query = base
        query[kSecValueData] = Data(token.utf8)
        query[kSecAttrLabel] = "Buzón · inicio de sesión de Microsoft"
        return SecItemAdd(query as CFDictionary,nil) == errSecSuccess
    }
    static func clear() -> Bool {
        let result = SecItemDelete(base as CFDictionary)
        return result == errSecSuccess || result == errSecItemNotFound
    }
}

@MainActor final class InboxState: NSObject, ObservableObject, ASWebAuthenticationPresentationContextProviding {
    @Published var messages = MailItem.sample()
    @Published var demo = true
    @Published var notices = false
    @Published var noticeDenied = false
    @Published var busy = false
    @Published var signing = false
    @Published var updated: Date?
    @Published var problem: String?
    @Published var setupMessage: String?
    @Published var client = ""
    @Published var tenant = ""
    @Published var remember = false
    var unread: Int { messages.filter(\.unread).count }
    var registration: Entra? { Entra(client,tenant) }
    private var log = InboxLog()
    private var service: Microsoft?
    private var web: ASWebAuthenticationSession?
    private var sync: Task<Void,Never>?
    private var lastKey: String?
    private var mockCount = 0
    weak var settingsWindow: NSWindow?
    @Published var widgetIssue: String?
    @Published var desktopStatus = "Consultando a macOS…"
    func inspectWidget(reload:Bool = false) {
        if reload { WidgetCenter.shared.reloadTimelines(ofKind:DesktopSnapshot.kind) }
        WidgetCenter.shared.getCurrentConfigurations { [weak self] result in
            let status: String
            switch result {
            case .success(let widgets):
                let installed = widgets.filter { $0.kind == DesktopSnapshot.kind }
                status = installed.isEmpty ? "macOS aún no informa de widgets añadidos." : "macOS confirma que el widget está añadido."
            case .failure: status = "macOS no pudo consultar los widgets añadidos."
            }
            Task { @MainActor in self?.desktopStatus = status }
        }
    }
    var updateBadge: () -> Void = {}
    var openSettings: () -> Void = {}
    var closeMenu: () -> Void = {}
    var getTime: String {
        guard let updated else { return "En espera" }
        return updated.formatted(date:.omitted,time:.shortened)
    }
    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        settingsWindow ?? NSApp.keyWindow ?? NSWindow()
    }

    func start() {
        let prefs = UserDefaults.standard
        client = prefs.string(forKey:"client") ?? ""
        tenant = prefs.string(forKey:"tenant") ?? ""
        notices = prefs.bool(forKey:"notices")
        if prefs.bool(forKey:"save"), let registration {
            guard let secret = Vault.get() else { setupMessage = "No se pudo recuperar la sesión del Llavero. Vuelve a conectarte."; return }
            lastKey = secret
            remember = true
            attach(Microsoft(registration,refresh:secret))
        }
    }
    func askAlerts(_ enabled: Bool, test: Bool = false) {
        if !enabled {
            notices = false
            UserDefaults.standard.set(false,forKey:"notices")
            return
        }
        Task {
            let granted = (try? await UNUserNotificationCenter.current().requestAuthorization(options:[.alert,.sound])) ?? false
            noticeDenied = !granted
            notices = granted
            UserDefaults.standard.set(granted,forKey:"notices")
            if granted && test { notify(1, test:true) }
        }
    }
    private func notify(_ count: Int, test: Bool = false) {
        guard notices, count > 0 else { return }
        let content = UNMutableNotificationContent()
        content.title = test ? "Buzón · Prueba" : "Buzón · Outlook"
        content.body = count == 1 ? "Recibiste un correo nuevo." : "Recibiste \(count) correos nuevos."
        content.sound = .default
        content.threadIdentifier = "buzon-entrada"
        let req = UNNotificationRequest(identifier:UUID().uuidString,content:content,trigger:nil)
        UNUserNotificationCenter.current().add(req) { _ in }
    }
    func simulate() {
        guard demo else { return }
        mockCount += 1
        let row = MailItem(id:UUID().uuidString,name:"Daniela López",subject:"Prueba \(mockCount) · Nueva revisión de campaña",date:Date(),unread:true,link:nil)
        messages = [row] + Array(messages.prefix(9))
        updateBadge()
        if notices { notify(1,test:true) } else { askAlerts(true,test:true) }
    }
    func open(_ item: MailItem) {
        if demo {
            if let i = messages.firstIndex(where: { $0.id == item.id }) { messages[i].unread.toggle() }
            updateBadge()
        } else if let link = item.link {
            closeMenu()
            NSWorkspace.shared.open(link)
        } else { openOutlook() }
    }
    func openOutlook() {
        closeMenu()
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier:"com.microsoft.Outlook") {
            NSWorkspace.shared.openApplication(at:url,configuration:NSWorkspace.OpenConfiguration(),completionHandler:nil)
        } else { NSWorkspace.shared.open(URL(string:"https://outlook.office.com/mail/")!) }
    }
    func connect() {
        guard demo, !signing, let config = registration else { return }
        signing = true
        setupMessage = nil
        let proof = PKCE()
        let session = ASWebAuthenticationSession(url:config.login(proof), callback:.customScheme(Entra.scheme)) { [weak self] url,_ in
            Task { @MainActor in
                guard let self, self.signing else { return }
                self.web = nil
                guard let url else { self.signing = false; self.setupMessage = "Se canceló el inicio de sesión."; return }
                do {
                    let code = try Entra.code(url,expected:proof.state)
                    let connection = Microsoft(config)
                    try await connection.signIn(code:code,verifier:proof.verifier)
                    guard self.signing else { await connection.stop(); return }
                    self.signing = false
                    UserDefaults.standard.set(config.client,forKey:"client")
                    UserDefaults.standard.set(config.tenant,forKey:"tenant")
                    self.attach(connection)
                    self.settingsWindow?.orderOut(nil)
                    if !self.notices { self.askAlerts(true) }
                } catch {
                    self.signing = false
                    self.setupMessage = (error as? ServiceError)?.errorDescription ?? "Falló la conexión con Microsoft. Comprueba la red."
                }
            }
        }
        session.presentationContextProvider = self
        web = session
        if !session.start() { web = nil; signing = false; setupMessage = ServiceError.browser.errorDescription }
    }

    private func attach(_ connection: Microsoft) {
        service = connection
        demo = false
        messages = []
        log = InboxLog()
        updated = nil
        problem = nil
        updateBadge()
        refresh()
    }
    func refresh() {
        guard let connection = service, !busy else { return }
        busy = true
        sync = Task {
            defer { if service === connection { busy = false } }
            do {
                let rows = try await connection.inbox()
                guard !Task.isCancelled, service === connection else { return }
                let news = log.accept(rows)
                messages = log.items
                updated = Date()
                problem = nil
                updateBadge()
                notify(news.count)
                if remember, let key = await connection.refreshSecret(), lastKey != key, service === connection {
                    if Vault.put(key) {
                        lastKey = key
                        UserDefaults.standard.set(true, forKey:"save")
                    } else {
                        remember = false
                        UserDefaults.standard.set(false,forKey:"save")
                        setupMessage = "El Llavero no permitió guardar la sesión. Solo permanecerá activa mientras Buzón esté abierto."
                        problem = "Sesión temporal. Revisa los ajustes."
                    }
                }
            } catch {
                guard !Task.isCancelled, service === connection else { return }
                problem = (error as? ServiceError)?.errorDescription ?? "Sin conexión. Se volverá a intentar."
                updateBadge()
            }
        }
    }
    func disconnect() {
        sync?.cancel()
        if let service { Task { await service.stop() } }
        service = nil
        signing = false
        web?.cancel()
        web = nil
        busy = false
        setupMessage = nil
        if lastKey != nil || UserDefaults.standard.bool(forKey:"save") {
            if !Vault.clear() { setupMessage = "No se pudo borrar la sesión. Elimina la entrada «Buzón» en Acceso a Llaveros." }
        }
        lastKey = nil
        UserDefaults.standard.set(false,forKey:"save")
        remember = false
        problem = nil
        updated = nil
        log = InboxLog()
        messages = MailItem.sample()
        demo = true
        updateBadge()
        UNUserNotificationCenter.current().removeAllDeliveredNotifications()
    }
}
