import WidgetKit
import SwiftUI
import UserNotifications
import AppKit

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate, UNUserNotificationCenterDelegate {
    private let state = InboxState()
    private var item: NSStatusItem!
    private let popover = NSPopover()
    private var lastSnapshot: DesktopSnapshot?
    private var pending: Destination?
    private var launched = false
    private var prefs: NSWindow!
    private var timer: Timer?

    func applicationDidFinishLaunching(_ note: Notification) {
        NSApp.setActivationPolicy(.accessory)
        UNUserNotificationCenter.current().delegate = self
        let editingMenu = NSMenu()
        let main = editingMenu.addItem(withTitle:"Buzón",action:nil,keyEquivalent:"")
        let appCommands = NSMenu(title:"Buzón")
        appCommands.addItem(withTitle:"Salir de Buzón",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q")
        main.submenu = appCommands
        let top = editingMenu.addItem(withTitle:"Edición",action:nil,keyEquivalent:"")
        let commands = NSMenu(title:"Edición")
        commands.addItem(withTitle:"Cortar",action:#selector(NSText.cut(_:)),keyEquivalent:"x")
        commands.addItem(withTitle:"Copiar",action:#selector(NSText.copy(_:)),keyEquivalent:"c")
        commands.addItem(withTitle:"Pegar",action:#selector(NSText.paste(_:)),keyEquivalent:"v")
        commands.addItem(withTitle:"Seleccionar todo",action:#selector(NSText.selectAll(_:)),keyEquivalent:"a")
        top.submenu = commands
        NSApp.mainMenu = editingMenu

        item = NSStatusBar.system.statusItem(withLength:NSStatusItem.variableLength)
        item.button?.target = self
        item.button?.action = #selector(togglePopover)
        item.button?.imagePosition = .imageLeading
        item.button?.font = NSFont.monospacedDigitSystemFont(ofSize:12,weight:.medium)
        let popView = NSHostingController(rootView: InboxView(state:state))
        popView.sizingOptions = []
        popover.contentViewController = popView
        popover.contentSize = NSSize(width:356,height:374)
        popover.appearance = NSAppearance(named:.darkAqua)
        popover.behavior = .transient
        let config = NSHostingController(rootView:PreferencesView(state:state))
        config.sizingOptions = [.preferredContentSize]
        prefs = NSWindow(contentViewController:config)
        prefs.title = "Ajustes de Buzón"
        prefs.styleMask = [.titled,.closable]
        prefs.isReleasedWhenClosed = false
        prefs.collectionBehavior = [.moveToActiveSpace,.fullScreenAuxiliary]
        state.settingsWindow = prefs
        state.updateBadge = { [weak self] in self?.badge() }
        state.openSettings = { [weak self] in self?.settings() }
        state.closeMenu = { [weak self] in self?.popover.performClose(nil) }
        state.start()
        launched = true
        badge()
        state.inspectWidget(reload:true)
        if let action = pending { pending = nil; route(action) }
        else if !UserDefaults.standard.bool(forKey:"desktopIntroV3") {
            UserDefaults.standard.set(true,forKey:"desktopIntroV3")
            settings()
        }
        timer = Timer.scheduledTimer(withTimeInterval:60,repeats:true) { [weak self] _ in
            Task { @MainActor in self?.state.refresh() }
        }
        timer?.tolerance = 3
        NSWorkspace.shared.notificationCenter.addObserver(self,selector:#selector(wake),name:NSWorkspace.didWakeNotification,object:nil)
    }
    @objc func wake() { state.refresh() }
    func applicationShouldHandleReopen(_ sender:NSApplication, hasVisibleWindows flag:Bool) -> Bool {
        if launched && !popover.isShown { togglePopover() }
        return true
    }
    func application(_ application:NSApplication, open urls:[URL]) {
        guard let target = urls.compactMap(Destination.init).first else { return }
        if !launched { pending = target } else { route(target) }
    }
    func route(_ action:Destination) {
        switch action {
        case .menu: if !popover.isShown { togglePopover() }
        case .settings: settings()
        case .mail(let key):
            if SharedInbox.group == nil {
                if !popover.isShown { togglePopover() }
                return
            }
            if state.busy && state.messages.isEmpty { pending = action; return }
            if let mail = state.messages.first(where:{ DesktopRow.key($0.id) == key }) {
                state.open(mail)
                if state.demo && !popover.isShown { togglePopover() }
            } else if !popover.isShown { togglePopover() }
        }
    }
    func applicationWillTerminate(_ notice:Notification) {
        guard let file = SharedInbox.file else { return }
        try? FileManager.default.removeItem(at:file)
        WidgetCenter.shared.reloadTimelines(ofKind:DesktopSnapshot.kind)
    }
    func publish() {
        guard SharedInbox.group != nil else { return }
        guard let file = SharedInbox.file else {
            state.widgetIssue = "El grupo compartido para el widget no está disponible."
            return
        }
        let mode: DesktopSnapshot.Mode = state.demo ? .demo : (state.problem != nil ? .offline : (state.updated == nil ? .waiting : .ready))
        let entry = DesktopSnapshot(state.messages,mode,state.updated ?? Date())
        do {
            try SharedInbox.save(entry,to:file)
            state.widgetIssue = nil
            if entry.changed(from:lastSnapshot) {
                WidgetCenter.shared.reloadTimelines(ofKind:DesktopSnapshot.kind)
            }
            lastSnapshot = entry
        } catch {
            try? FileManager.default.removeItem(at:file)
            lastSnapshot = nil
            WidgetCenter.shared.reloadTimelines(ofKind:DesktopSnapshot.kind)
            state.widgetIssue = "No se pudo actualizar el widget. Revisa los permisos del grupo compartido."
        }
    }
    func badge() {
        if launched { publish() }
        if launched, let action = pending, !state.messages.isEmpty || state.problem != nil || state.updated != nil {
            pending = nil
            if !state.messages.isEmpty { route(action) }
            else if !popover.isShown { togglePopover() }
        }
        let count = state.unread
        let symbol = state.problem != nil ? "exclamationmark.envelope" : (count > 0 ? "envelope.badge" : "envelope")
        let image = NSImage(systemSymbolName:symbol,accessibilityDescription:"Buzón") ?? NSImage(systemSymbolName:"envelope",accessibilityDescription:"Buzón")
        image?.isTemplate = true
        item.button?.image = image
        item.button?.title = state.demo ? " Demo" : (state.problem != nil ? " !" : (count > 0 ? " \(count)" : ""))
        item.button?.toolTip = state.demo ? "Buzón · Mensajes de ejemplo" : (state.problem ?? "\(count) sin leer de los últimos 10 correos")
    }
    func settings() {
        state.inspectWidget()
        popover.performClose(nil)
        prefs.setContentSize(prefs.contentView!.fittingSize)
        prefs.center()
        NSApp.activate(ignoringOtherApps:true)
        prefs.makeKeyAndOrderFront(nil)
    }
    @objc func togglePopover() {
        guard let button = item.button else { return }
        if popover.isShown { popover.performClose(nil); return }
        popover.show(relativeTo:button.bounds,of:button,preferredEdge:.minY)
        if let updated = state.updated, -updated.timeIntervalSinceNow > 45 { state.refresh() }
    }
    nonisolated func userNotificationCenter(_ center:UNUserNotificationCenter,willPresent notification:UNNotification,withCompletionHandler completionHandler:@escaping @Sendable (UNNotificationPresentationOptions)->Void) {
        completionHandler([.banner,.sound,.list])
    }
    nonisolated func userNotificationCenter(_ center:UNUserNotificationCenter,didReceive response:UNNotificationResponse,withCompletionHandler completionHandler:@escaping @Sendable ()->Void) {
        Task { @MainActor in
            if !self.popover.isShown { self.togglePopover() }
            completionHandler()
        }
    }
}

@main struct Buzon {
    @MainActor static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }

}
