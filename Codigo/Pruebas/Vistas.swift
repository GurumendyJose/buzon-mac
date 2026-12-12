import AppKit
import SwiftUI
import WidgetKit

@main struct Verify {
    @MainActor static func main() throws {
        let now = Date()
        let sample = MailItem.sample(now)
        var extended = sample
        extended += Array(sample.prefix(3))
        let desktop = DesktopSnapshot(extended,.ready,now)
        precondition(desktop.rows.count == 10 && desktop.unread == 4)
        for (i,row) in desktop.rows.enumerated() {
            precondition(Destination(row.link) == .mail(DesktopRow.key(sample[i].id)))
        }
        precondition(Destination(DesktopSnapshot.menu) == .menu)
        precondition(Destination(URL(string:"buzonmac://correo/not-an-email")!) == nil)
        precondition(Destination(URL(string:"https://entrada")!) == nil)
        precondition(Destination(URL(string:"buzonmac://correo/<test>?redirect=example.com")!) == nil)
        precondition(DesktopSnapshot(extended,.ready,now.addingTimeInterval(60)).changed(from:desktop) == false)
        precondition(DesktopSnapshot(extended,.demo,now).changed(from:desktop))
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:temp) }
        try SharedInbox.save(desktop,to:temp)
        let text = try String(contentsOf:temp,encoding:.utf8)
        precondition(!text.contains("webLink") && !text.contains("demo-") && !text.contains("refresh_token"))
        let decoded = SharedInbox.read(temp,at:now)
        precondition(decoded.rows.map(\.id) == desktop.rows.map(\.id))
        precondition(SharedInbox.read(temp,at:now.addingTimeInterval(1900)).rows.isEmpty)
        try Data("incorrecto".utf8).write(to:temp)
        precondition(SharedInbox.read(temp,at:now).mode == .idle)
        print("OK · límite de 10, enlaces por mensaje, caducidad, rechazo de datos inválidos y cambios de estado")
        _ = NSApplication.shared
        let model = InboxState()
        let pop = NSHostingView(rootView:InboxView(state:model))
        let prefs = NSHostingView(rootView:PreferencesView(state:model))
        print("Menú y ajustes",pop.fittingSize,prefs.fittingSize)
        precondition(pop.fittingSize == NSSize(width:356,height:374))
        model.open(model.messages[0])
        precondition(model.unread == 3)
        model.demo = false
        model.updated = Date()
        precondition(pop.fittingSize == NSSize(width:356,height:374))
        let snaps: [DesktopSnapshot] = [.sample(), desktop, DesktopSnapshot([],.ready), DesktopSnapshot([sample[0]],.ready), DesktopSnapshot([],.waiting),DesktopSnapshot([],.idle)]
        for entry in snaps {
            for width:CGFloat in [320, 344, 680, 720] {
                let view = EntradaView(data:entry,wide:width > 500,preview:true)
                    .frame(width:width,height:width == 320 ? 320 : 344).background(EntradaView.surface)
                let r = ImageRenderer(content:view)
                guard let cg = r.cgImage else { fatalError() }
                precondition(cg.width == Int(width))
            }
        }
        print("OK · 24 vistas en cuatro tamaños, con y sin mensajes")
    }
}
