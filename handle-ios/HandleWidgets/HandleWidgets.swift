import SwiftUI
import WidgetKit

/// Handlelista på låst skjerm, i StandBy og i Smart-stabelen. Trykk åpner Handle.
@main
struct HandleWidgets: WidgetBundle {
    var body: some Widget { HandleListeWidget() }
}

struct HandleListeWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "handle.liste", provider: Kilde()) { Visning(innlegg: $0) }
            .configurationDisplayName("Handlelista")
            .description("Det som står på lista.")
            .supportedFamilies([.accessoryRectangular, .accessoryCircular, .accessoryInline,
                                .systemSmall, .systemMedium, .systemLarge])
    }
}

struct Innlegg: TimelineEntry, Sendable {
    let date: Date
    var varer: [String] = []
    var hentet: Date?
    /// Står i stedet for lista når den ikke kan vises
    var beskjed: String?
}

struct Kilde: TimelineProvider {
    private static let eksempel = Innlegg(date: .now, varer: ["Melk", "Egg", "Kaffe"], hentet: .now)

    func placeholder(in context: Context) -> Innlegg { Self.eksempel }

    func getSnapshot(in context: Context, completion: @escaping @Sendable (Innlegg) -> Void) {
        if context.isPreview { completion(Self.eksempel); return }
        Task { completion(await Self.les()) }
    }

    func getTimeline(in context: Context, completion: @escaping @Sendable (Timeline<Innlegg>) -> Void) {
        Task {
            let innlegg = await Self.les()
            completion(Timeline(entries: [innlegg], policy: .after(Date().addingTimeInterval(15 * 60))))
        }
    }

    /// Widgetens egen kopi av det den sist hentet, så lista ikke går bakover når tilgangsnøkkelen er gått ut
    private struct Hentet: Codable { var varer: [String]; var tid: Date }
    private static let nokkel = "handle.widget.hentet"

    private static func les() async -> Innlegg {
        guard let b = HandleWidgetBilde.les() else { return Innlegg(date: .now, beskjed: "Åpne Handle én gang") }
        guard b.innlogget else {
            UserDefaults.standard.removeObject(forKey: nokkel)
            return Innlegg(date: .now, beskjed: "Logg inn i Handle")
        }
        var ut = Innlegg(date: .now, varer: b.varer, hentet: b.hentet)
        if b.venter { return ut }
        if let d = UserDefaults.standard.data(forKey: nokkel), let h = try? JSONDecoder().decode(Hentet.self, from: d), h.tid > b.skrevet {
            ut.varer = h.varer; ut.hentet = h.tid
        }
        // Den andre kan ha lagt til noe mens appen har vært lukket
        if Date().timeIntervalSince(b.skrevet) > 60, let varer = await hent(b) {
            ut.varer = varer; ut.hentet = .now
            if let d = try? JSONEncoder().encode(Hentet(varer: varer, tid: .now)) { UserDefaults.standard.set(d, forKey: nokkel) }
        }
        return ut
    }

    private static func hent(_ b: HandleWidgetBilde) async -> [String]? {
        guard let adresse = b.adresse, let apinokkel = b.apinokkel, let tilgang = b.tilgang,
              var deler = URLComponents(url: adresse.appendingPathComponent("rest/v1/hjem_liste"), resolvingAgainstBaseURL: false) else { return nil }
        deler.queryItems = [URLQueryItem(name: "select", value: "tekst"), URLQueryItem(name: "liste", value: "eq.handle"),
                            URLQueryItem(name: "done", value: "eq.false"), URLQueryItem(name: "order", value: "created_at")]
        guard let url = deler.url else { return nil }
        var req = URLRequest(url: url)
        req.timeoutInterval = 10
        req.setValue(apinokkel, forHTTPHeaderField: "apikey")
        req.setValue("Bearer \(tilgang)", forHTTPHeaderField: "Authorization")
        struct Rad: Decodable { let tekst: String }
        guard let (data, svar) = try? await URLSession.shared.data(for: req), (svar as? HTTPURLResponse)?.statusCode == 200,
              let rader = try? JSONDecoder().decode([Rad].self, from: data) else { return nil }
        return rader.map { b.lenker[$0.tekst] ?? kort($0.tekst) }
    }

    /// En lenke appen ikke har sett ennå, vises med navnet på nettstedet, aldri hele adressen
    private static func kort(_ tekst: String) -> String {
        guard tekst.contains("://") else { return tekst }
        return tekst.split(separator: " ").map { del in
            URL(string: String(del))?.host()?.replacingOccurrences(of: "www.", with: "") ?? String(del)
        }.joined(separator: " ")
    }
}

private let gronn = Color(red: 0x3F / 255, green: 0xA6 / 255, blue: 0x6B / 255)

struct Visning: View {
    let innlegg: Innlegg
    @Environment(\.widgetFamily) private var slag

    private var antall: Int { innlegg.varer.count }
    private var tittel: String { antall == 0 ? "Handle" : "Handle · \(antall)" }

    var body: some View {
        Group {
            switch slag {
            case .accessoryInline:
                Label(innlegg.beskjed ?? (antall == 0 ? "Ingenting å handle" : "\(antall) å handle"), systemImage: "cart")
            case .accessoryCircular:
                ZStack {
                    AccessoryWidgetBackground()
                    VStack(spacing: 0) {
                        Image(systemName: "cart.fill").font(.caption)
                        Text(innlegg.beskjed == nil ? "\(antall)" : "–").font(.title2.weight(.bold))
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(innlegg.beskjed ?? "\(antall) å handle")
            case .accessoryRectangular:
                rektangel
            default:
                liste
            }
        }
        .containerBackground(.fill.tertiary, for: .widget)
    }

    /// Varene etter hverandre: så mange hele navn som får plass, og «og N til»
    private var rektangel: some View {
        VStack(alignment: .leading, spacing: 1) {
            Label(tittel, systemImage: "cart.fill").font(.headline).widgetAccentable()
            if let b = innlegg.beskjed ?? (antall == 0 ? "Ingenting å handle" : nil) {
                Text(b).font(.subheadline)
            } else {
                ViewThatFits(in: .vertical) {
                    ForEach((1...antall).reversed(), id: \.self) { n in
                        Text(innlegg.varer.prefix(n).joined(separator: ", ") + (n < antall ? " og \(antall - n) til" : ""))
                            .font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text("Åpne for å se lista").font(.subheadline)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var liste: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(tittel, systemImage: "cart.fill").font(.headline).foregroundStyle(gronn).widgetAccentable()
            if let b = innlegg.beskjed ?? (antall == 0 ? "Ingenting å handle" : nil) {
                Text(b).font(.subheadline).foregroundStyle(.secondary)
            } else {
                let kolonner = slag == .systemSmall ? 1 : 2
                ViewThatFits(in: .vertical) {
                    ForEach((1...((antall + kolonner - 1) / kolonner)).reversed(), id: \.self) { rader in
                        rutenett(min(antall, rader * kolonner), kolonner)
                    }
                    Text("Åpne for å se lista").font(.subheadline)
                }
            }
            Spacer(minLength: 0)
            // Så han ser hvor gammel lista er. Ikke på den lille: der går plassen til varene.
            if slag != .systemSmall, innlegg.beskjed == nil, let t = innlegg.hentet {
                Text("Hentet \(Self.naar(t))")
                    .font(.caption2).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    /// Bare klokkeslettet i dag, ellers med datoen
    private static func naar(_ t: Date) -> String {
        let klokke = Date.FormatStyle.dateTime.hour().minute()
        return t.formatted(Calendar.current.isDateInToday(t) ? klokke : klokke.day().month())
    }

    private func rutenett(_ n: Int, _ kolonner: Int) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10, alignment: .topLeading), count: kolonner),
                      alignment: .leading, spacing: 4) {
                ForEach(Array(innlegg.varer.prefix(n).enumerated()), id: \.offset) { _, v in
                    HStack(alignment: .firstTextBaseline, spacing: 5) {
                        Image(systemName: "circle").font(.caption2).foregroundStyle(.secondary)
                        Text(v).font(.subheadline).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            if n < antall { Text("og \(antall - n) til").font(.caption).foregroundStyle(.secondary) }
        }
    }
}
