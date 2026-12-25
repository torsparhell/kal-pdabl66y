import SwiftUI

/// Svar på et møte du er invitert til, rett i Google Kalender (Tor 11.12.2026).
/// Knappene er de samme som i invitasjonskortet i Brev – én side, ett design (CLAUDE.md).
enum MoteSvar: String, CaseIterable, Identifiable, Sendable {
    case ja = "accepted", kanskje = "tentative", nei = "declined"

    var id: String { rawValue }

    var tittel: String {
        switch self {
        case .ja: return "Ja"
        case .kanskje: return "Kanskje"
        case .nei: return "Nei"
        }
    }

    var farge: Color {
        switch self {
        case .ja: return .green
        case .kanskje: return .orange
        case .nei: return .red
        }
    }
}

/// Ja / Kanskje / Nei som i Brev: tre like store knapper, valgt svar i sin farge med ramme.
struct SvarKnapper: View {
    let markert: MoteSvar?
    let sender: MoteSvar?
    let velg: (MoteSvar) -> Void

    var body: some View {
        // Med svært stor skrift under hverandre, så kortet ikke blir bredere enn skjermen (25.12.2026)
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) { knapper }
            VStack(spacing: 8) { knapper }
        }
    }

    private var knapper: some View {
            ForEach(MoteSvar.allCases) { valg in
                Button {
                    velg(valg)
                } label: {
                    ZStack {
                        Text(valg.tittel)
                            .fixedSize()
                            .opacity(sender == valg ? 0 : 1)
                        if sender == valg { ProgressView().controlSize(.small) }
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
                // Før svaret er knappene blå – grå så de avslått ut (25.12.2026). Etterpå står bare valget i farge.
                .tint(markert == valg ? valg.farge : (markert == nil ? Color.accentColor : .secondary))
                .overlay {
                    if markert == valg {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(valg.farge, lineWidth: 2)
                    }
                }
                .disabled(sender != nil)
                .accessibilityLabel("Svar \(valg.tittel)")
                .accessibilityAddTraits(markert == valg ? .isSelected : [])
            }
    }
}

extension CalEvent {
    /// Deg selv i deltakerlista, når du er invitert og ikke er arrangør
    var megSomGjest: Attendee? {
        attendees.first { $0.isSelf && !$0.organizer }
    }

    /// Svaret ditt slik Google har det
    var mittSvar: MoteSvar? { megSomGjest?.status.flatMap(MoteSvar.init(rawValue:)) }
}

extension CalendarStore {
    /// Skal Ja, Kanskje og Nei vises? «Deg selv» hos Google er den som eier kalenderen, så i en kollegas jobbkalender er det
    /// kollegaens svar knappene ville endret (feilregisteret 25.12.2026).
    func kanSvare(_ event: CalEvent) -> Bool { event.megSomGjest != nil && kanEndres(event) }

    /// Setter svaret ditt på møtet i Google Kalender. Kortet viser svaret med en gang;
    /// går det ikke, settes det gamle tilbake og feilen kastes. Ingen e-post til de andre gjestene.
    func svarPaaMote(_ event: CalEvent, _ svar: MoteSvar) async throws {
        guard let cal = calendar(event.calendarKey) else {
            throw CalendarAPIError.server("fant ikke kalenderen til møtet")
        }
        guard kanEndres(event) else { throw CalendarAPIError.server("svaret i denne kalenderen er ikke ditt") }
        var nye = event.attendees
        for i in nye.indices where nye[i].isSelf { nye[i].status = svar.rawValue }
        var vist = event
        vist.attendees = nye
        allEvents[event.id] = vist
        rebuild()
        let felt: [String: Any] = ["attendees": nye.map { a -> [String: Any] in
            var item: [String: Any] = ["email": a.email]
            if let name = a.name, !name.isEmpty { item["displayName"] = name }
            if let status = a.status { item["responseStatus"] = status }
            return item
        }]
        do {
            let lagret = try await GoogleCalendarAPI.patch(event.eventID, in: cal, fields: felt, send: false)
            settLagret(lagret)
            rebuild()
        } catch {
            allEvents[event.id] = event
            rebuild()
            throw error
        }
    }
}

/// «Invitert av …» og svarknappene på hendelseskortet i Almanakk (iPhone og Mac), rett under tittel og tid
/// (Tor 12.12.2026). Vises bare når du er invitert og ikke arrangør.
struct SvarPaaMotet: View {
    let event: CalEvent
    @EnvironmentObject var calendar: CalendarStore
    @State private var sender: MoteSvar?
    @State private var feil: String?

    var body: some View {
        if calendar.kanSvare(event) {
            VStack(alignment: .leading, spacing: 6) {
                // Hvem som inviterte, rett over knappene (Tor 12.12.2026)
                if let arrangor = event.attendees.first(where: { $0.organizer && !$0.isSelf }) {
                    Label("Invitert av \(arrangor.displayName)", systemImage: "envelope.open")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                SvarKnapper(markert: event.mittSvar, sender: sender) { valg in
                    guard valg != event.mittSvar else { return }
                    sender = valg
                    feil = nil
                    Task {
                        do {
                            try await calendar.svarPaaMote(event, valg)
                        } catch {
                            // Banner øverst med tjeneste, feilkode og «Prøv igjen», ikke rød tekst (gjennomgang 21.12.2026)
                            calendar.meldFeil("Svaret ble ikke lagret: " + KalenderApp.beskriv(error), feil: error,
                                              sted: "svar-paa-mote")
                        }
                        sender = nil
                    }
                }
            }
            .sensoryFeedback(.selection, trigger: event.mittSvar)
        }
    }
}
