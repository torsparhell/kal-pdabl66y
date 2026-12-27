import SwiftUI
import WidgetKit

/// Ikonet på urskiven: trykk åpner klokkeappen, som åpner veggen.
@main
struct HjemKlokkeWidgets: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "hjem.vegg.opplas", provider: Fast()) { _ in
            ZStack {
                AccessoryWidgetBackground()
                Image(systemName: "lock.open.fill").font(.title3)
            }
            .widgetURL(URL(string: "hjemme://apne"))
            .containerBackground(.clear, for: .widget)
        }
        .configurationDisplayName("Åpne veggen")
        .description("Viser det skjulte på veggskjermen.")
        .supportedFamilies([.accessoryCircular, .accessoryCorner])
    }
}

private struct Punkt: TimelineEntry { let date: Date }

private struct Fast: TimelineProvider {
    func placeholder(in context: Context) -> Punkt { Punkt(date: .now) }
    func getSnapshot(in context: Context, completion: @escaping (Punkt) -> Void) { completion(Punkt(date: .now)) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<Punkt>) -> Void) {
        completion(Timeline(entries: [Punkt(date: .now)], policy: .never))
    }
}
