import WidgetKit
import SwiftUI
import Security

// Widget med neste møte (Tor sa ja 20.12.2026). Appen skriver de neste møtene i en delt nøkkelring-gruppe
// (Mote/Snarveier.swift, NesteMoter); widgeten bare leser. Trykk åpner møtet (moter://mote/<id>).

// MARK: - Felles med appen (samme definisjon ligger i Mote/Snarveier.swift – hold dem like)

struct NesteMoter: Codable, Equatable {
    struct Rad: Codable, Equatable, Identifiable {
        var id: String
        var tittel: String
        var organ: String
        var start: Date
        var sted: String?
        var heldag: Bool
    }
    var moter: [Rad] = []

    static let gruppe = "58JTXHRBED.no.sparhell.mote.widget"
    static func les() -> NesteMoter {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "no.sparhell.mote.widget",
                                kSecAttrAccount as String: "neste", kSecAttrAccessGroup as String: gruppe,
                                kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitOne]
        var r: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &r) == errSecSuccess, let d = r as? Data,
              let v = try? JSONDecoder().decode(NesteMoter.self, from: d) else { return NesteMoter() }
        return v
    }
}

private let indigo = Color(red: 0.35, green: 0.34, blue: 0.84)

struct MoteEntry: TimelineEntry {
    let date: Date
    let moter: [NesteMoter.Rad]
}

struct MoteProvider: TimelineProvider {
    private func kommende(etter t: Date) -> [NesteMoter.Rad] {
        // Et møte står til det har vart en time (eller hele dagen for heldagsmøter)
        NesteMoter.les().moter.filter { $0.start.addingTimeInterval($0.heldag ? 86400 : 3600) > t }
    }
    func placeholder(in context: Context) -> MoteEntry {
        MoteEntry(date: .now, moter: [
            .init(id: "1", tittel: "Styremøte", organ: "Osloforeningen", start: .now.addingTimeInterval(86400), sted: "Kontoret", heldag: false),
            .init(id: "2", tittel: "FU-møte", organ: "Osloforeningen", start: .now.addingTimeInterval(3 * 86400), sted: nil, heldag: false),
        ])
    }
    func getSnapshot(in context: Context, completion: @escaping (MoteEntry) -> Void) {
        completion(context.isPreview ? placeholder(in: context) : MoteEntry(date: .now, moter: kommende(etter: .now)))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<MoteEntry>) -> Void) {
        // Ny oppføring når et møte er over, så det neste rykker opp. Appen ber om ny tegning når lista endres.
        var tider: [Date] = [.now]
        for m in kommende(etter: .now).prefix(3) { tider.append(m.start.addingTimeInterval(m.heldag ? 86400 : 3600)) }
        let oppforinger = tider.map { MoteEntry(date: $0, moter: kommende(etter: $0)) }
        completion(Timeline(entries: oppforinger, policy: .after(.now.addingTimeInterval(6 * 3600))))
    }
}

private func dag(_ m: NesteMoter.Rad) -> String {
    let kal = Calendar.current
    if kal.isDateInToday(m.start) { return "I dag" }
    if kal.isDateInTomorrow(m.start) { return "I morgen" }
    return m.start.formatted(.dateTime.weekday(.wide).day().month(.abbreviated)).capitalized
}
private func klokke(_ m: NesteMoter.Rad) -> String { m.heldag ? "Hele dagen" : m.start.formatted(.dateTime.hour().minute()) }

struct NesteMoteVisning: View {
    @Environment(\.widgetFamily) private var familie
    let entry: MoteEntry

    var body: some View {
        if let m = entry.moter.first {
            switch familie {
            case .accessoryRectangular:
                VStack(alignment: .leading, spacing: 1) {
                    Text("\(dag(m)) \(klokke(m))").font(.headline).widgetAccentable()
                    Text(m.tittel).font(.body).minimumScaleFactor(0.7).privacySensitive()
                }
                .widgetURL(URL(string: "moter://mote/\(m.id)"))
            case .systemMedium, .systemLarge:
                VStack(alignment: .leading, spacing: 8) {
                    Label("Neste møter", systemImage: "calendar").font(.caption.weight(.semibold)).foregroundStyle(indigo)
                    ForEach(entry.moter.prefix(familie == .systemLarge ? 6 : 3)) { r in
                        Link(destination: URL(string: "moter://mote/\(r.id)")!) {
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                VStack(alignment: .leading, spacing: 0) {
                                    Text(dag(r)).font(.caption.weight(.semibold))
                                    Text(klokke(r)).font(.caption).foregroundStyle(.secondary)
                                }
                                .frame(width: 84, alignment: .leading)
                                VStack(alignment: .leading, spacing: 0) {
                                    Text(r.tittel).font(.subheadline.weight(.semibold)).minimumScaleFactor(0.7).privacySensitive()
                                    Text([r.organ, r.sted ?? ""].filter { !$0.isEmpty }.joined(separator: " · "))
                                        .font(.caption).foregroundStyle(.secondary).minimumScaleFactor(0.7).privacySensitive()
                                }
                            }
                        }
                    }
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            default:
                VStack(alignment: .leading, spacing: 4) {
                    Label("Neste møte", systemImage: "calendar").font(.caption.weight(.semibold)).foregroundStyle(indigo)
                    Spacer(minLength: 0)
                    Text(dag(m)).font(.headline)
                    Text(klokke(m)).font(.title2.weight(.semibold)).foregroundStyle(indigo)
                    Text(m.tittel).font(.subheadline).minimumScaleFactor(0.6).privacySensitive()
                    if let s = m.sted, !s.isEmpty { Text(s).font(.caption).foregroundStyle(.secondary).minimumScaleFactor(0.6).privacySensitive() }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .widgetURL(URL(string: "moter://mote/\(m.id)"))
            }
        } else {
            VStack(alignment: .leading, spacing: 4) {
                Label("Neste møte", systemImage: "calendar").font(.caption.weight(.semibold)).foregroundStyle(indigo)
                Spacer(minLength: 0)
                Text("Ingen kommende møter").font(.subheadline).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

struct NesteMoteWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "NesteMote", provider: MoteProvider()) { entry in
            NesteMoteVisning(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Neste møte")
        .description("Når og hvor neste møte er. Trykk for å åpne møtet.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryRectangular])
    }
}

@main
struct MoteWidgetPakke: WidgetBundle {
    var body: some Widget { NesteMoteWidget() }
}
