import WidgetKit
import SwiftUI

struct Entry: TimelineEntry {
    var date: Date
    let snapshot: DesktopSnapshot
}
struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> Entry { Entry(date:.now,snapshot:.sample()) }
    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) {
        completion(Entry(date:.now,snapshot:context.isPreview ? .sample() : SharedInbox.current()))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
        let now = Date()
        let snapshot = SharedInbox.current()
        var entries = [Entry(date:now,snapshot:snapshot)]
        if snapshot.mode == .ready || snapshot.mode == .offline {
            let expiration = max(now.addingTimeInterval(15),snapshot.stamp.addingTimeInterval(1800))
            entries.append(Entry(date:expiration,snapshot:DesktopSnapshot([],.idle,expiration)))
        }
        completion(Timeline(entries:entries,policy:.after(now.addingTimeInterval(15*60))))
    }
}
struct WidgetBody: View {
    let entry: Entry
    @Environment(\.widgetFamily) private var family
    var body: some View {
        EntradaView(data:entry.snapshot,wide:family == .systemExtraLarge)
            .containerBackground(for:.widget) { EntradaView.surface }
            .widgetURL(DesktopSnapshot.menu)
    }
}
@main struct BuzonWidgets: WidgetBundle {
    var body: some Widget { EntradaWidget() }
}
struct EntradaWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind:DesktopSnapshot.kind,provider:Provider()) { WidgetBody(entry:$0) }
            .configurationDisplayName("Buzón")
            .description("Los últimos diez correos de tu bandeja de entrada.")
            .supportedFamilies([.systemLarge,.systemExtraLarge])
            .contentMarginsDisabled()
    }
}
