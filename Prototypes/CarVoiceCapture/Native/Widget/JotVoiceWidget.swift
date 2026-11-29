import SwiftUI
import WidgetKit
struct JotVoiceEntry: TimelineEntry { var date: Date }
struct JotVoiceProvider: TimelineProvider {
    func placeholder(in context: Context) -> JotVoiceEntry { JotVoiceEntry(date: .now) }
    func getSnapshot(in context: Context, completion: @escaping (JotVoiceEntry) -> Void) { completion(JotVoiceEntry(date: .now)) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<JotVoiceEntry>) -> Void) { completion(Timeline(entries: [JotVoiceEntry(date: .now)], policy: .never)) }
}
@main struct JotVoiceWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "JotCarVoicePreview", provider: JotVoiceProvider()) { _ in
            CarWidgetFace().widgetURL(URL(string: "jotcarpreview://start"))
                .containerBackground(Color(red: 0.09, green: 0.075, blue: 0.12), for: .widget)
        }
        .configurationDisplayName("Jot Voice Preview")
        .description("Fixture preview of Jot’s voice-only car widget. Microphone off.")
        .supportedFamilies([.systemSmall])
        .contentMarginsDisabled()
    }
}
