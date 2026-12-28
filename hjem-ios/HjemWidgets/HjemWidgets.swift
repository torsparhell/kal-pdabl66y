import WidgetKit
import SwiftUI
import Security

// HjemWidgetData ligger i Delt/HjemWidgetData.swift, felles for appen og widgeten (gk-hjem-27, 21.12.2026).

// MARK: - Widgeter for Hjem (design-review 30.11.2026): handlelista og det dere må huske i dag

struct HjemEntry: TimelineEntry {
    let date: Date
    let data: HjemWidgetData
}

struct HjemProvider: TimelineProvider {
    func placeholder(in context: Context) -> HjemEntry {
        HjemEntry(date: .now, data: HjemWidgetData(handle: ["Melk", "Egg", "Kaffe", "Brød"], huske: ["Søppel ut"], beskjed: nil, beskjedFra: nil))
    }
    func getSnapshot(in context: Context, completion: @escaping (HjemEntry) -> Void) {
        completion(context.isPreview ? placeholder(in: context) : HjemEntry(date: .now, data: HjemWidgetData.les()))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<HjemEntry>) -> Void) {
        // Appen ber om ny oppdatering når lista endres; ellers en gang i timen
        // «Husk i dag» følger datoen, også når appen ikke er åpnet: et bilde nå og ett ved midnatt (kontroll 22.12.2026)
        let naa = Date.now, d = HjemWidgetData.les(), kal = Calendar.current
        let midnatt = kal.date(byAdding: .day, value: 1, to: kal.startOfDay(for: naa)) ?? naa.addingTimeInterval(86_400)
        completion(Timeline(entries: [naa, midnatt].map { HjemEntry(date: $0, data: d) }, policy: .after(naa.addingTimeInterval(3600))))
    }
}

struct HandleView: View {
    let data: HjemWidgetData
    let antall: Int
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Label("Handle", systemImage: "cart.fill").font(.caption.weight(.semibold)).foregroundStyle(.green)
                Spacer()
                Text("\(data.handle.count)").font(.title3.weight(.bold)).foregroundStyle(.green).monospacedDigit()
            }
            if data.handle.isEmpty {
                Text("Ingenting å handle").font(.subheadline).foregroundStyle(.secondary)
            }
            ForEach(Array(data.handle.prefix(antall).enumerated()), id: \.offset) { _, v in
                Text(v).font(.subheadline).lineLimit(1)   // kutt-ok: widgeten har fast høyde og er en forhåndsvisning; trykk åpner hele lista i appen
            }
            if data.handle.count > antall {
                Text("og \(data.handle.count - antall) til").font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
    }
}

struct HuskView: View {
    let data: HjemWidgetData
    let dato: Date
    private var dag: String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: dato)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }
    var body: some View {
        let huske = data.husk(dag)
        VStack(alignment: .leading, spacing: 4) {
            Label("Husk i dag", systemImage: "checklist").font(.caption.weight(.semibold)).foregroundStyle(.orange)
            if huske.isEmpty {
                Text("Ingenting å huske").font(.subheadline).foregroundStyle(.secondary)
            }
            ForEach(Array(huske.prefix(4).enumerated()), id: \.offset) { _, v in
                Text(v).font(.subheadline).lineLimit(1)   // kutt-ok: widgeten har fast høyde og er en forhåndsvisning; trykk åpner hele lista i appen
            }
            if huske.count > 4 {
                Text("og \(huske.count - 4) til").font(.caption).foregroundStyle(.secondary)
            }
            if let b = data.beskjed {
                Spacer(minLength: 2)
                Label { Text(b).lineLimit(1) } icon: { Image(systemName: "heart.fill").foregroundStyle(.pink) }   // kutt-ok: widgeten har fast høyde og er en forhåndsvisning; trykk åpner hele lista i appen
                    .font(.caption)
            }
            Spacer(minLength: 0)
        }
    }
}

struct HjemWidgetView: View {
    @Environment(\.widgetFamily) var family
    let entry: HjemEntry
    var body: some View {
        switch family {
        case .systemMedium:
            HStack(alignment: .top, spacing: 16) {
                HandleView(data: entry.data, antall: 4)
                Divider()
                HuskView(data: entry.data, dato: entry.date)
            }
        case .systemLarge:
            VStack(alignment: .leading, spacing: 14) {
                HandleView(data: entry.data, antall: 8)
                Divider()
                HuskView(data: entry.data, dato: entry.date)
            }
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 1) {
                Label("Handle · \(entry.data.handle.count)", systemImage: "cart").font(.caption.weight(.semibold))
                Text(entry.data.handle.prefix(4).joined(separator: ", ")).font(.caption).lineLimit(2)
            }
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                VStack(spacing: 0) {
                    Image(systemName: "cart")
                    Text("\(entry.data.handle.count)").font(.headline)
                }
            }
        default:
            HandleView(data: entry.data, antall: 4)
        }
    }
}

struct HjemWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "HjemOversikt", provider: HjemProvider()) { entry in
            HjemWidgetView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Hjem")
        .description("Handlelista og det dere må huske i dag.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryRectangular, .accessoryCircular])
    }
}

@main
struct HjemWidgets: WidgetBundle {
    var body: some Widget {
        HjemWidget()
        EgenWidget()
    }
}
