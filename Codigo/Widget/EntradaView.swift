import SwiftUI
import WidgetKit

struct EntradaView: View {
    let data: DesktopSnapshot
    let wide: Bool
    var preview = false
    @Environment(\.widgetRenderingMode) private var rendering
    static let surface = Color(red:0.065,green:0.087,blue:0.137)
    private var ice: Color { rendering == .fullColor ? Color(red:0.39,green:0.83,blue:1) : .primary }
    private var ink: Color { rendering == .fullColor ? .white : .primary }
    private var sub: Color { ink.opacity(0.73) }

    @ViewBuilder func target<Body:View>(_ url:URL, @ViewBuilder body: () -> Body) -> some View {
        if preview { body() } else { Link(destination:url,label:body).buttonStyle(.plain) }
    }
    private func time(_ date:Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier:"es_EC")
        if Calendar.current.isDateInYesterday(date) { return "Ayer" }
        formatter.dateFormat = Calendar.current.isDateInToday(date) ? "HH:mm" : "dd MMM"
        return formatter.string(from:date)
    }
    private var header: some View {
        target(DesktopSnapshot.menu) {
            HStack(spacing:7) {
                Image(systemName:"tray.full.fill").font(.system(size:16,weight:.medium)).foregroundStyle(ice).widgetAccentable()
                Text("Entrada").font(.system(size:16,weight:.bold)).foregroundStyle(ink)
                if data.unread > 0 {
                    Text("\(data.unread)").font(.system(size:11,weight:.bold,design:.rounded))
                        .foregroundStyle(ice).padding(.horizontal,6).frame(height:17).background(ice.opacity(0.16),in:Capsule())
                        .accessibilityLabel("\(data.unread) sin leer entre los diez recientes")
                }
                Spacer(minLength:2)
                if wide { Text("Outlook").font(.system(size:11.5,weight:.medium)).foregroundStyle(sub) }
                switch data.mode {
                case .demo:
                    Text("DEMO").font(.system(size:9,weight:.bold)).tracking(0.65).foregroundStyle(rendering == .fullColor ? .orange : ink)
                        .padding(.horizontal,6).padding(.vertical,2).background(.orange.opacity(0.13),in:RoundedRectangle(cornerRadius:4))
                case .ready:
                    Text(time(data.stamp)).font(.system(size:11,weight:.medium)).monospacedDigit().foregroundStyle(sub)
                        .accessibilityLabel("Actualizado a las \(time(data.stamp))")
                case .offline:
                    Image(systemName:"wifi.slash").foregroundStyle(.orange).accessibilityLabel("Sin actualizar")
                default: EmptyView()
                }
            }.lineLimit(1).contentShape(Rectangle())
        }
    }
    private func row(_ item:DesktopRow) -> some View {
        target(item.link) {
            HStack(spacing:wide ? 10 : 6) {
                if wide {
                    let initials = item.name.split(whereSeparator:\.isWhitespace).prefix(2).compactMap(\.first).map{String($0)}.joined().uppercased()
                    let colors: [Color] = [ice,.mint,Color(red:1,green:0.69,blue:0.76),Color(red:0.78,green:0.71,blue:1),Color(red:1,green:0.77,blue:0.55)]
                    let tint = colors[item.name.utf8.reduce(0) { ($0 + Int($1)) % colors.count }]
                    Text(initials).font(.system(size:11,weight:.semibold,design:.rounded)).foregroundStyle(rendering == .fullColor ? tint : ink)
                        .frame(width:32,height:32).background(tint.opacity(0.16),in:Circle())
                        .overlay(alignment:.bottomTrailing) { if item.unread { Circle().fill(ice).frame(width:8,height:8) } }.accessibilityHidden(true)
                    VStack(alignment:.leading,spacing:3) {
                        HStack {
                            Text(item.name).font(.system(size:13.5,weight:item.unread ? .bold : .medium)).foregroundStyle(ink)
                            Spacer(minLength:2)
                            Text(time(item.date)).font(.system(size:11)).monospacedDigit().foregroundStyle(item.unread ? ice : sub).fixedSize()
                        }
                        Text(item.subject).font(.system(size:12)).foregroundStyle(item.unread ? ink.opacity(0.91) : sub)
                    }
                } else {
                    Circle().fill(item.unread ? ice : .clear).frame(width:5,height:5)
                    Text(item.name).font(.system(size:11.5,weight:item.unread ? .bold : .medium))
                        .foregroundStyle(ink).frame(maxWidth:.infinity,alignment:.leading)
                    Text(item.subject).font(.system(size:11.5)).foregroundStyle(sub)
                        .frame(maxWidth:.infinity,alignment:.leading).layoutPriority(0)
                    Text(time(item.date)).font(.system(size:10.5)).monospacedDigit()
                        .foregroundStyle(item.unread ? ice : sub).frame(width:39,alignment:.trailing).minimumScaleFactor(0.84)
                }
            }.frame(maxWidth:.infinity,maxHeight:.infinity)
                .lineLimit(1).contentShape(Rectangle()).privacySensitive()
                .accessibilityElement(children:.ignore)
                .accessibilityLabel("\(item.unread ? "Sin leer" : "Leído"), \(item.name), \(item.subject), \(time(item.date))")
        }
    }
    private func column(_ start:Int, _ count:Int) -> some View {
        VStack(spacing:0) {
            ForEach(0..<count,id:\.self) { i in
                if start+i < data.rows.count {
                    let item = data.rows[start+i]
                    row(item).overlay(alignment:.bottom) {
                        if i+1 < count && start+i+1 < data.rows.count { ink.opacity(0.09).frame(height:0.65) }
                    }
                } else { Color.clear.frame(maxHeight:.infinity) }
            }
        }.frame(maxWidth:.infinity,maxHeight:.infinity)
    }
    var body: some View {
        VStack(alignment:.leading,spacing:0) {
            header.frame(height:wide ? 38 : 31)
            ink.opacity(0.15).frame(height:0.7)
            if data.rows.isEmpty {
                target(data.mode == .idle ? DesktopSnapshot.settings : DesktopSnapshot.menu) {
                    VStack(spacing:10) {
                        Image(systemName:"envelope").font(.title).foregroundStyle(ice)
                        Text(data.mode == .idle ? "Abre Buzón para actualizar" : (data.mode == .waiting ? "Consultando la bandeja…" : (data.mode == .offline ? "Revisa la conexión" : "Sin correos en la bandeja")))
                            .font(.system(size:13,weight:.medium)).foregroundStyle(ink)
                    }.frame(maxWidth:.infinity,maxHeight:.infinity)
                }
            } else if wide && data.rows.count > 5 {
                HStack(spacing:15) {
                    column(0,5)
                    ink.opacity(0.12).frame(width:0.7).padding(.vertical,10)
                    column(5,5)
                }
            } else { column(0,wide ? 5 : 10) }
        }.padding(.horizontal,wide ? 18 : 13).padding(.top,wide ? 8 : 7).padding(.bottom,9)
            .frame(maxWidth:.infinity,maxHeight:.infinity)
    }
}
