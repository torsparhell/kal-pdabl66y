import WidgetKit
import SwiftUI
import AppIntents

@main
struct AlmanakkWidgetBundle: WidgetBundle {
    var body: some Widget {
        EventListWidget()
        #if os(iOS)
        NextEventWidget()   // låseskjermen finnes bare på iPhone
        #endif
    }
}

// MARK: - Innstillinger for widgeten (trykk lenge → Rediger widget)

struct CalendarSetEntity: AppEntity {
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Kalendersett"
    static var defaultQuery = CalendarSetQuery()

    var id: String
    var name: String

    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }

    static let mirror = CalendarSetEntity(id: "app", name: "Som i appen")
    static let all = CalendarSetEntity(id: "all", name: "Alle kalendere")
}

struct CalendarSetQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [CalendarSetEntity] {
        options().filter { identifiers.contains($0.id) }
    }

    func suggestedEntities() async throws -> [CalendarSetEntity] { options() }

    func defaultResult() async -> CalendarSetEntity? { .mirror }

    private func options() -> [CalendarSetEntity] {
        let sets = WidgetSnapshot.load()?.sets ?? []
        return [.mirror, .all] + sets.map { CalendarSetEntity(id: $0.id, name: $0.name.isEmpty ? "Uten navn" : $0.name) }
    }
}

struct CalendarWidgetIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Kalender"
    static var description = IntentDescription("Velg kalendersett og om været skal vises.")

    @Parameter(title: "Kalendersett")
    var calendarSet: CalendarSetEntity?

    @Parameter(title: "Vis vær", default: true)
    var showWeather: Bool
}

// MARK: - Tidslinje (dataene og hva som får plass: WidgetData.swift)

struct CalendarProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> CalendarEntry {
        let now = Date()
        let item = WidgetItem(id: "1", title: "Styremøte", color: .blue, kind: .timed,
                              start: now, end: now.addingTimeInterval(3600), location: "Asylet")
        return CalendarEntry(date: now, days: [WidgetDay(day: now, items: [item], weather: nil)], next: item, hasData: true)
    }

    func snapshot(for configuration: CalendarWidgetIntent, in context: Context) async -> CalendarEntry {
        EntryBuilder.entry(at: Date(), settID: configuration.calendarSet?.id, visVaer: configuration.showWeather)
    }

    func timeline(for configuration: CalendarWidgetIntent, in context: Context) async -> Timeline<CalendarEntry> {
        let now = Date()
        let snap = WidgetSnapshot.load()
        let entries = EntryBuilder.refreshPoints(after: now, snap: .some(snap))
            .map { EntryBuilder.entry(at: $0, settID: configuration.calendarSet?.id, visVaer: configuration.showWeather, snap: .some(snap)) }
        return Timeline(entries: entries, policy: .after(now.addingTimeInterval(3600)))
    }
}

// MARK: - Hendelsesliste (hjemskjermen)

struct EventListWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: WidgetSnapshot.kind, intent: CalendarWidgetIntent.self, provider: CalendarProvider()) { entry in
            #if os(macOS)
            MacHendelsesliste(entry: entry)
                .containerBackground(for: .widget) { Color(nsColor: .textBackgroundColor) }
            #else
            EventListView(entry: entry)
                .containerBackground(for: .widget) { Color(.systemBackground) }
            #endif
        }
        .configurationDisplayName("Hendelsesliste")
        .description("Dagens og de neste dagenes hendelser, med vær.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

#if os(iOS)
struct EventListView: View {
    let entry: CalendarEntry
    @Environment(\.widgetFamily) private var family

    /// Hvor mange linjer det er plass til
    private var budget: Int {
        switch family {
        case .systemSmall: return 6
        case .systemMedium: return 7
        default: return 17
        }
    }

    private var twoLineItems: Bool { family == .systemLarge }

    var body: some View {
        if !entry.hasData {
            VStack(alignment: .leading, spacing: 6) {
                Image(systemName: "calendar").font(.title2).foregroundStyle(.blue)
                Text("Åpne Almanakk én gang, så vises kalenderen her.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        } else {
            let layout = fit()
            let forste = layout.days.lazy.flatMap(\.items).first
            ZStack(alignment: .bottomTrailing) {
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(Array(layout.days.enumerated()), id: \.offset) { index, section in
                        if index > 0 { Divider().padding(.vertical, 1) }
                        headerLink(section.day)
                        if section.day.items.isEmpty {
                            Text("Ingen hendelser")
                                .font(.subheadline)
                                .foregroundStyle(.blue)
                        }
                        ForEach(section.items) { item in
                            row(item)
                        }
                    }
                    if layout.hidden > 0 {
                        Text(layout.hidden == 1 ? "1 hendelse til" : "\(layout.hidden) hendelser til")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

                if family != .systemSmall {
                    Link(destination: Kalenderlenke.ny.url) {
                        Image(systemName: "plus")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(.red)
                            .frame(width: 34, height: 34)
                            .background(Color(.tertiarySystemFill), in: Circle())
                            // Samme utseende, men trykkflaten er 44 pt (gjennomgang 7.12.2026)
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel("Ny hendelse")
                }
            }
            // Trykk et annet sted enn på en hendelse: i dag. Liten widget: første hendelse.
            .widgetURL(family == .systemSmall ? (forste?.lenke ?? URL(string: "almanakk://today")) : URL(string: "almanakk://today"))
        }
    }

    // MARK: Plass

    /// Fyller opp linjene ovenfra og teller det som ikke får plass (regnet likt på Mac, `Widgetliste`)
    private func fit() -> (days: [Widgetliste.Del], hidden: Int) {
        Widgetliste.fyll(entry.days, plass: budget) { twoLineItems && $0.kind != .allDay ? 2 : 1 }
    }

    // MARK: Deler

    /// Dagsoverskriften er sin egen lenke med stor trykkflate (Tor 8.12.2026: traff første hendelse i stedet).
    /// Trykkflaten strekker seg 12 pt opp og ned uten å flytte noe, og ligger over raden under (zIndex),
    /// så den øverste delen av første hendelse går til overskriften. Liten widget: uendret.
    @ViewBuilder
    private func headerLink(_ day: WidgetDay) -> some View {
        if family == .systemSmall {
            dayHeader(day)
        } else {
            Link(destination: URL(string: "almanakk://today")!) {
                dayHeader(day)
                    .padding(.vertical, 12)
                    .contentShape(Rectangle())
            }
            .padding(.vertical, -12)
            .zIndex(1)
        }
    }

    private func dayHeader(_ day: WidgetDay) -> some View {
        // «I dag» regnes fra tidspunktet oppføringen gjelder for, ikke fra da den ble tegnet: widgeten tegnes på
        // forhånd, så rett etter midnatt sto dagens hendelser under «I MORGEN» (feiljakt 13.12.2026)
        let cal = WidgetFormat.cal
        let isToday = cal.isDate(day.day, inSameDayAs: entry.date)
        let prefix = isToday ? "I DAG " : cal.isDate(day.day, inSameDayAs: cal.date(byAdding: .day, value: 1, to: entry.date) ?? entry.date.addingTimeInterval(86400)) ? "I MORGEN " : ""
        let small = family == .systemSmall
        return HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(prefix + WidgetFormat.weekday.string(from: day.day).uppercased())
                .font(.system(size: small ? 11 : 13, weight: .bold))
                .foregroundStyle(isToday ? Color.blue : Color.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            if !small {
                Text(WidgetFormat.date.string(from: day.day))
                    .font(.system(size: 13))
                    .foregroundStyle(isToday ? Color.blue : Color.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 2)
            if let w = day.weather {
                if !small {
                    Text("\(Int(w.high.rounded()))°/\(Int(w.low.rounded()))°")
                        .font(.system(size: 12, weight: .semibold))
                        .monospacedDigit()
                }
                WidgetVaerIkon(navn: w.icon)
                    .font(.system(size: 12))
            }
        }
    }

    /// Hver hendelse er en lenke som åpner den i appen (Tor 7.12.2026). Den lille widgeten kan ikke ha
    /// lenker per rad (iOS), så der åpner trykket første hendelse som vises.
    @ViewBuilder
    private func row(_ item: WidgetItem) -> some View {
        if family == .systemSmall {
            rowContent(item)
        } else {
            Link(destination: item.lenke) { rowContent(item) }
        }
    }

    @ViewBuilder
    private func rowContent(_ item: WidgetItem) -> some View {
        if item.kind == .allDay {
            Text(item.title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white)
                .utenEllipse()
                .padding(.horizontal, 6)
                .padding(.vertical, 1)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(item.color.opacity(0.85), in: RoundedRectangle(cornerRadius: 4))
        } else if twoLineItems {
            HStack(alignment: .top, spacing: 8) {
                Circle().fill(item.color).frame(width: 9, height: 9).padding(.top, 3)
                VStack(alignment: .leading, spacing: 0) {
                    Text(item.timeText)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                    Text(item.title)
                        .font(.system(size: 14, weight: .medium))
                        .utenEllipse()
                }
            }
        } else {
            HStack(spacing: 6) {
                Circle().fill(item.color).frame(width: 7, height: 7)
                if family != .systemSmall || item.kind == .timed {
                    Text(item.kind == .timed ? WidgetFormat.time.string(from: item.start) : item.timeText)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                        .lineLimit(1)
                        .fixedSize()
                }
                Text(item.title)
                    .font(.system(size: 13, weight: .medium))
                    .utenEllipse()
            }
        }
    }
}

// MARK: - Låseskjermen

struct NextEventWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "AlmanakkNextEvent", intent: CalendarWidgetIntent.self, provider: CalendarProvider()) { entry in
            NextEventView(entry: entry)
                .containerBackground(for: .widget) { Color.clear }

        }
        .configurationDisplayName("Neste hendelse")
        .description("Neste avtale, dagens dato eller kort oversikt på låseskjermen.")
        .supportedFamilies([.accessoryRectangular, .accessoryInline, .accessoryCircular])
    }
}

struct NextEventView: View {
    let entry: CalendarEntry
    @Environment(\.widgetFamily) private var family

    private var todayCount: Int {
        entry.days.first.map { $0.items.count } ?? 0
    }

    var body: some View {
        // Neste hendelse åpnes direkte (Tor 7.12.2026); datowidgeten (runden) åpner i dag
        innhold
            .widgetURL(family == .accessoryCircular ? URL(string: "almanakk://today") : (entry.next?.lenke ?? URL(string: "almanakk://today")))
    }

    @ViewBuilder
    private var innhold: some View {
        switch family {
        case .accessoryInline:
            if let next = entry.next {
                Label("\(whenShort(next)) \(next.title)", systemImage: "calendar")
            } else {
                Label("Ingen flere avtaler", systemImage: "calendar")
            }

        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                VStack(spacing: -2) {
                    Text(WidgetFormat.shortWeekday.string(from: entry.date).uppercased())
                        .font(.system(size: 11, weight: .semibold))
                    Text("\(WidgetFormat.cal.component(.day, from: entry.date))")
                        .font(.system(size: 22, weight: .bold, design: .rounded))
                    if todayCount > 0 {
                        Text("\(todayCount)")
                            .font(.system(size: 9, weight: .bold))
                    }
                }
            }
            .widgetAccentable()

        default:
            if let next = entry.next {
                VStack(alignment: .leading, spacing: 1) {
                    Text(whenLong(next))
                        .font(.system(size: 12, weight: .semibold))
                        .widgetAccentable()
                    Text(next.title)
                        .font(.system(size: 15, weight: .bold))
                        .utenEllipse()
                    if let loc = next.location, !loc.isEmpty {
                        Text(loc).font(.system(size: 12)).utenEllipse()
                    } else {
                        Text(next.timeText).font(.system(size: 12)).utenEllipse()
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                VStack(alignment: .leading, spacing: 1) {
                    Text(entry.hasData ? "Ingen flere avtaler" : "Åpne Almanakk")
                        .font(.system(size: 14, weight: .semibold))
                    Text("den neste uka").font(.system(size: 12))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func whenShort(_ item: WidgetItem) -> String {
        if item.start <= entry.date { return "Nå" }
        let cal = WidgetFormat.cal
        let time = WidgetFormat.time.string(from: item.start)
        if cal.isDate(item.start, inSameDayAs: entry.date) { return time }
        return WidgetFormat.shortWeekday.string(from: item.start) + " " + time
    }

    private func whenLong(_ item: WidgetItem) -> String {
        let cal = WidgetFormat.cal
        if item.start <= entry.date { return "Nå · til " + WidgetFormat.time.string(from: item.end) }
        let time = WidgetFormat.time.string(from: item.start)
        if cal.isDate(item.start, inSameDayAs: entry.date) { return "I dag " + time }
        if cal.isDate(item.start, inSameDayAs: cal.date(byAdding: .day, value: 1, to: entry.date) ?? entry.date.addingTimeInterval(86400)) { return "I morgen " + time }
        return WidgetFormat.weekday.string(from: item.start).capitalized + " " + time
    }
}
#endif


/// Aldri «…» (Tor 11.12.2026): teksten krympes litt først, og det som fortsatt ikke får plass, klippes uten
/// ellipse – trykk åpner hendelseskortet med hele teksten (gjennomgang 21.12.2026).
extension View {
    func utenEllipse(_ krymp: CGFloat = 0.8) -> some View {
        self.lineLimit(1) // kutt-ok: ingen «…» – fixedSize + clipped under klipper uten ellipse
            .minimumScaleFactor(krymp)
            .fixedSize(horizontal: true, vertical: false)
            .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
            .clipped()
    }
}

/// Samme regel som VaerIkon i appen: i lys modus er skyen i `.multicolor` hvit på hvit (25.12.2026)
private struct WidgetVaerIkon: View {
    let navn: String
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        if scheme == .dark || !navn.hasPrefix("cloud") {
            Image(systemName: navn).symbolRenderingMode(.multicolor)
        } else {
            let varm = navn.contains("sun") || navn.contains("moon") || navn.contains("bolt")
            Image(systemName: navn)
                .symbolRenderingMode(.palette)
                .foregroundStyle(Color.gray, varm ? Color.orange : (navn.contains("fog") ? Color.gray : Color.blue), Color.blue)
        }
    }
}
