import SwiftUI
import AppKit

extension Color {
    static let bgInk = Color(red:0.069,green:0.085,blue:0.125)
    static let sheet = Color(red:0.094,green:0.118,blue:0.169)
    static let faint = Color(red:0.674,green:0.722,blue:0.79)
    static let accentIce = Color(red:0.37,green:0.827,blue:1.0)
    static let rule = Color.white.opacity(0.083)
}

private struct IconAction: View {
    let symbol: String
    let label: String
    var active = false
    let action: () -> Void
    @State private var hover = false
    var body: some View {
        Button(action:action) {
            Image(systemName:symbol).font(.system(size:14,weight:.medium))
                .foregroundStyle(active ? Color.accentIce : (hover ? .white : .faint))
                .frame(width:27,height:28).background(hover ? Color.white.opacity(0.09) : .clear, in:RoundedRectangle(cornerRadius:8))
                .contentShape(Rectangle())
        }.buttonStyle(.plain).onHover { hover = $0 }.help(label).accessibilityLabel(label)
    }
}

private struct EmailRow: View {
    let mail: MailItem
    let demo: Bool
    let action: () -> Void
    @State private var hover = false

    var tint: Color {
        let colors: [Color] = [.accentIce,Color(red:0.75,green:0.68,blue:1),Color(red:0.48,green:0.9,blue:0.76),
                                Color(red:1,green:0.71,blue:0.53),Color(red:1,green:0.64,blue:0.78)]
        return colors[mail.name.utf8.reduce(0) { ($0 + Int($1)) % colors.count }]
    }
    var stamp: String {
        let f = DateFormatter()
        f.locale = Locale(identifier:"es_EC")
        if Calendar.current.isDateInYesterday(mail.date) { return "Ayer" }
        f.dateFormat = Calendar.current.isDateInToday(mail.date) ? "HH:mm" : "dd MMM"
        return f.string(from:mail.date)
    }
    var body: some View {
        Button(action:action) {
            HStack(spacing:11) {
                ZStack(alignment:.bottomTrailing) {
                    Text(mail.initials).font(.system(size:11,weight:.bold,design:.rounded)).foregroundStyle(tint)
                        .frame(width:33,height:33).background(tint.opacity(0.14),in:Circle())
                    if mail.unread {
                        Circle().fill(Color.accentIce).frame(width:9,height:9)
                            .overlay(Circle().stroke(Color.bgInk,lineWidth:2)).offset(x:1,y:1)
                    }
                }.accessibilityHidden(true)
                VStack(alignment:.leading,spacing:3) {
                    HStack(spacing:6) {
                        Text(mail.name).font(.system(size:13.5,weight:mail.unread ? .bold : .medium)).foregroundStyle(Color.white.opacity(mail.unread ? 1 : 0.84))
                        Spacer(minLength:0)
                        Text(stamp).monospacedDigit().font(.system(size:11,weight:.medium)).foregroundStyle(mail.unread ? Color.accentIce : .faint).fixedSize()
                    }
                    Text(mail.subject).font(.system(size:12.5)).foregroundStyle(mail.unread ? Color.white.opacity(0.88) : .faint)
                }.lineLimit(1).truncationMode(.tail)
            }
            .padding(.horizontal,16).frame(height:51)
            .background(hover ? Color.white.opacity(0.075) : .clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).onHover { hover = $0 }
        .accessibilityLabel("\(mail.unread ? "Sin leer" : "Leído"), \(mail.name), \(mail.subject), \(stamp)")
        .help(demo ? "Ejemplo · Alternar leído y sin leer" : "\(mail.name)\n\(mail.subject)\nAbrir en Outlook web")
    }
}

struct InboxView: View {
    @ObservedObject var state: InboxState
    @State var page = 0
    let width: CGFloat = 356
    let listHeight: CGFloat = 255
    private var visible: [MailItem] {
        Array(state.messages.dropFirst(state.messages.count > 5 ? page * 5 : 0).prefix(5))
    }
    private var header: some View {
        HStack(spacing:10) {
            Image(systemName:"tray.full.fill").font(.system(size:19,weight:.medium))
                .foregroundStyle(Color.accentIce).frame(width:35,height:35)
                .background(Color.accentIce.opacity(0.11), in:RoundedRectangle(cornerRadius:11))
            VStack(alignment:.leading,spacing:3) {
                HStack(spacing:7) {
                    Text("Entrada").font(.system(size:17,weight:.bold))
                    if state.unread > 0 {
                        Text("\(state.unread)").font(.system(size:11,weight:.bold,design:.rounded)).padding(.horizontal,6).frame(height:17)
                            .background(Color.accentIce,in:Capsule()).foregroundStyle(Color.bgInk)
                            .help("Sin leer entre los últimos 10 correos")
                    }
                }
                HStack(spacing:6) {
                    Text("Outlook").font(.system(size:11.5,weight:.medium)).foregroundStyle(Color.faint)
                    if state.demo {
                        Text("DEMO").font(.system(size:9,weight:.bold)).tracking(0.65).foregroundStyle(Color.orange)
                            .padding(.horizontal,5).padding(.vertical,1.5).background(Color.orange.opacity(0.12),in:RoundedRectangle(cornerRadius:4))
                    } else {
                        Circle().fill(state.problem == nil ? Color.mint : .orange).frame(width:5,height:5)
                        Text(state.busy ? "Actualizando…" : state.getTime).font(.system(size:11)).foregroundStyle(Color.faint)
                    }
                }
            }
            Spacer(minLength:1)
            HStack(spacing:3) {
                if state.messages.count > 5 {
                    IconAction(symbol:"chevron.left",label:"Más recientes") { page = 0 }.disabled(page == 0).opacity(page == 0 ? 0.3 : 1)
                    Text("\(page+1)/2").font(.system(size:11,weight:.medium)).monospacedDigit().foregroundStyle(Color.faint)
                    IconAction(symbol:"chevron.right",label:"Ver correos anteriores") { page = 1 }.disabled(page == 1).opacity(page == 1 ? 0.3 : 1)
                }
                IconAction(symbol:"gearshape",label:"Ajustes de Buzón",action:state.openSettings)
            }
        }.padding(.leading,16).padding(.trailing,12).frame(height:66).background(Color.sheet)
    }
    private var items: some View {
        VStack(spacing:0) {
            ForEach(visible) { row in
                EmailRow(mail:row,demo:state.demo) { state.open(row) }
                    .overlay(alignment:.bottom) {
                        if row.id != visible.last?.id { Color.rule.frame(height:0.6).padding(.leading,60).padding(.trailing,16) }
                    }
            }
        }
    }
    @ViewBuilder private var list: some View {
        if state.messages.isEmpty {
            VStack(spacing:12) {
                Image(systemName:state.problem == nil ? "tray" : "exclamationmark.triangle").font(.title)
                Text(state.busy ? "Consultando la bandeja…" : (state.problem == nil ? "Tu bandeja está vacía" : "No se pudo actualizar")).font(.system(size:14,weight:.semibold))
            }.frame(maxWidth:.infinity,maxHeight:.infinity).foregroundStyle(Color.faint)
        } else { items }
    }
    private var footer: some View {
        HStack(spacing:8) {
            if state.demo {
                Button(action:state.simulate) { Label("Simular correo",systemImage:"bell.badge") }
                    .help("Agrega un mensaje ficticio y prueba las notificaciones de macOS")
            } else {
                Button(action:state.refresh) { Label("Actualizar",systemImage:"arrow.clockwise") }.disabled(state.busy)
            }
            Spacer(minLength:4)
            if state.demo {
                Button(action:state.openSettings) {
                    Text("Conectar Outlook").font(.system(size:12,weight:.semibold)).foregroundStyle(Color.bgInk)
                        .padding(.horizontal,13).frame(height:29).background(Color.accentIce,in:Capsule())
                }
            } else {
                Button(action:state.openOutlook) { Label("Abrir Outlook",systemImage:"arrow.up.right").foregroundStyle(Color.accentIce) }
            }
            IconAction(symbol:"power",label:"Salir de Buzón") { NSApp.terminate(nil) }
        }.buttonStyle(.plain).font(.system(size:12.5,weight:.medium)).padding(.horizontal,16).frame(height:51).background(Color.sheet)
    }
    var body: some View {
        VStack(spacing:0) {
            header
            Color.rule.frame(height:1)
            VStack(spacing:0) {
                if let problem = state.problem {
                    Button(action:state.openSettings) {
                        Text(problem).font(.system(size:12)).foregroundStyle(.orange).frame(maxWidth:.infinity,alignment:.leading).padding(10).background(Color.orange.opacity(0.1))
                    }.buttonStyle(.plain)
                }
                if state.problem != nil && !state.messages.isEmpty { ScrollView { items } } else { list }
            }.frame(height:listHeight,alignment:.top)
            Color.rule.frame(height:1)
            footer
        }
        .frame(width:width).foregroundStyle(.white).background(Color.bgInk)
        .clipShape(RoundedRectangle(cornerRadius:11,style:.continuous))
        .overlay(RoundedRectangle(cornerRadius:11,style:.continuous).strokeBorder(.white.opacity(0.12),lineWidth:1))
        .environment(\.colorScheme,.dark)
        .onChange(of:state.messages.first?.id) { _,_ in page = 0 }
        .onAppear { page = 0 }
    }
}

struct PreferencesView: View {
    @ObservedObject var state: InboxState
    @State private var copied = false
    static let note = """
    Hola, equipo de TI. ¿Pueden revisar y, si está permitido, registrar Buzón para mi cuenta de Microsoft 365? Es una app local para Mac que muestra los últimos 10 correos de la bandeja de entrada y avisa de nuevos mensajes.

    Registro de un solo inquilino en Microsoft Entra ID. Plataforma iOS/macOS, ID del paquete ec.jose.buzon y URI de redirección msauth.ec.jose.buzon://auth. Usa OAuth 2.0 como cliente público con PKCE. Solicita el permiso delegado Mail.ReadBasic de Microsoft Graph y offline_access para renovar la sesión. Consulta remitente, asunto, fecha, estado de lectura, identificador y enlace. No envía ni modifica correos.

    Para habilitar el widget con datos reales, la app y su extensión deben firmarse con la misma identidad de Apple y compartir un App Group. Los pasos están en Para-TI.txt.

    Solo necesito el identificador de aplicación (cliente) y el identificador de directorio (inquilino). Por favor, no envíen contraseñas, tokens ni secretos de cliente. Gracias.
    """
    var body: some View {
        VStack(alignment:.leading,spacing:11) {
            HStack {
                Text("Buzón").font(.system(size:24,weight:.bold))
                Spacer()
                Button("Listo") { state.settingsWindow?.orderOut(nil) }.keyboardShortcut(.defaultAction)
            }
            VStack(alignment:.leading,spacing:5) {
                HStack {
                    Label("Widget de escritorio · 0.3",systemImage:"rectangle.grid.2x2").font(.headline)
                    Spacer()
                    Button("Comprobar") { state.inspectWidget(reload:true) }
                }
                Text(state.desktopStatus).font(.callout).foregroundStyle(.secondary)
                Text("Haz clic derecho en el escritorio, elige «Editar widgets» y busca Buzón. Elige el tamaño grande o extragrande.").font(.callout)
                if SharedInbox.group == nil {
                    Text("Firma local. Si Buzón no aparece en la galería, usa el proyecto de Xcode para firmar la app y el widget con el mismo equipo de Apple.").font(.callout).foregroundStyle(.secondary)
                } else if let issue = state.widgetIssue {
                    Text(issue).font(.callout).foregroundStyle(.orange)
                }
            }
            Divider()
            if state.demo {
                Text("Conecta tu correo de trabajo").font(.headline)
                Text("Pide a TI los dos identificadores de Microsoft Entra. Luego iniciarás sesión en la página de Microsoft.").foregroundStyle(.secondary)
                HStack {
                    Button(copied ? "Mensaje copiado" : "Copiar solicitud para TI") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(Self.note,forType:.string)
                        copied = true
                    }
                    Link("Microsoft Entra",destination:URL(string:"https://entra.microsoft.com/")!)
                }
                VStack(alignment:.leading,spacing:7) {
                    Text("Id. de aplicación (cliente)").font(.callout.weight(.medium))
                    TextField("Identificador de la aplicación",text:$state.client)
                    Text("Id. de directorio (inquilino)").font(.callout.weight(.medium))
                    TextField("Identificador de tu organización",text:$state.tenant)
                    Toggle("Recordar la sesión en el Llavero de esta Mac",isOn:$state.remember).padding(.top,5)
                }.disabled(state.signing)
                Button(state.signing ? "Conectando…" : "Iniciar sesión con Microsoft",action:state.connect)
                    .buttonStyle(.borderedProminent).disabled(state.registration == nil || state.signing)
            } else {
                Text("Microsoft 365").font(.headline)
                Text("Bandeja de entrada · Consulta cada minuto").foregroundStyle(.secondary)
                if let problem = state.problem { Text(problem).foregroundStyle(.orange) }
                HStack {
                    Button("Actualizar ahora",action:state.refresh).disabled(state.busy)
                    Button("Desconectar",action:state.disconnect)
                }
            }
            if let msg = state.setupMessage { Text(msg).foregroundStyle(.orange) }
            Divider()
            Toggle("Avisarme de nuevos correos",isOn:Binding(get:{ state.notices },set:{ state.askAlerts($0) }))
            Text("Los avisos solo indican cuántos mensajes llegaron. El contador de la barra incluye los que están sin leer entre los últimos 10.").font(.callout).foregroundStyle(.secondary)
            if state.noticeDenied { Text("Activa Buzón en Configuración del Sistema → Notificaciones.").font(.callout).foregroundStyle(.orange) }
            HStack {
                Button("Probar aviso") { state.askAlerts(true,test:true) }
                Button("Abrir Outlook",action:state.openOutlook)
                Spacer()
                Button("Salir de Buzón") { NSApp.terminate(nil) }.keyboardShortcut("q")
            }
        }.padding(22).frame(width:440,alignment:.leading).fixedSize(horizontal:false,vertical:true).textFieldStyle(.roundedBorder)
    }
}
