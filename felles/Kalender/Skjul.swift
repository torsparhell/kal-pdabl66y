// FELLES KALENDER (felles/Kalender) – se felles/README.md.
// «Skjul» i slettedialogen (Tor 3.12.2026): fjerner en hendelse bare fra Tors egen kalendervisning,
// uten å slette den hos Google og uten å sende avlysning til deltakerne. Nyttig for møter han
// har arrangert men ikke deltar på selv. Skjulte hendelser vises igjen fra Innstillinger.
import SwiftUI

/// Det som ble slettet sist, for angre-boblen (designgjennomgang 20.12.2026)
struct SlettetHendelse: Identifiable, Equatable {
    let id = UUID()
    let tittel: String
    let opId: UUID
    let fjernet: [CalEvent]
    static func == (a: Self, b: Self) -> Bool { a.id == b.id }
}

/// Det som ble flyttet sist, for angre-boblen (feiljakt 25.12.2026)
struct FlyttetHendelse: Identifiable, Equatable {
    let id = UUID()
    let hendelse: String
    let kalender: String
    let tittel: String
    /// Tiden i skjemaet før og etter (heldags: siste dag, ikke dagen etter)
    let fra: Date, fraSlutt: Date
    let til: Date
    static func == (a: Self, b: Self) -> Bool { a.id == b.id }
}

/// Det som ble skjult sist, for angre-boblen
struct SkjultHendelse: Identifiable, Equatable {
    let id = UUID()
    let tittel: String
    let nøkkel: String
}

extension CalendarStore {
    /// Om hendelsen (eller hele serien den hører til) er skjult
    func erSkjult(_ event: CalEvent) -> Bool {
        let skjulte = settings.hiddenEvents
        guard !skjulte.isEmpty else { return false }
        if skjulte.contains(event.eventID) { return true }
        if let serie = event.recurringEventID, skjulte.contains(serie) { return true }
        return false
    }

    /// Skjuler hendelsen. `serie: true` skjuler alle forekomstene i en gjentakende serie.
    func skjul(_ event: CalEvent, serie: Bool = false) {
        let nøkkel = serie ? (event.recurringEventID ?? event.eventID) : event.eventID
        settings.hiddenEvents.insert(nøkkel)
        sistSkjult = SkjultHendelse(tittel: event.title, nøkkel: nøkkel)
        KalenderApp.oppdatert()
        if settings.eventAlerts { Task { await scheduleAlerts() } }
    }

    /// Angrer siste «Skjul»
    func angreSkjul() {
        guard let s = sistSkjult else { return }
        settings.hiddenEvents.remove(s.nøkkel)
        sistSkjult = nil
        KalenderApp.oppdatert()
        if settings.eventAlerts { Task { await scheduleAlerts() } }
    }

    /// Flytter hendelsen til en ny tid med en gang, med angre-boble. Tidene er som i skjemaet (heldags: siste dag).
    @discardableResult
    func flytt(_ event: CalEvent, start: Date, slutt: Date, send: Bool = false) -> FlyttetHendelse? {
        guard kanEndres(event), let kal = calendar(event.calendarKey) else { return nil }
        var d = EventDraft.editing(event)
        let (fra, fraSlutt) = (d.start, d.end)
        d.start = start
        d.end = slutt
        // Samme vei som skjemaet: vises med en gang, og en feil havner i calendar.error i stedet for å forsvinne stille
        let id = lagreIBakgrunnen(d, in: kal, scope: .this, send: send)
        // Har deltakerne fått beskjed, må de få en ny: det gjør Tor i skjemaet
        melding.sistFlyttet = send ? nil : FlyttetHendelse(hendelse: id, kalender: event.calendarKey, tittel: event.title,
                                                           fra: fra, fraSlutt: fraSlutt, til: start)
        return melding.sistFlyttet
    }

    /// Samme klokkeslett dagen etter den hendelsen står på
    @discardableResult
    func flyttTilDagenEtter(_ event: CalEvent) -> FlyttetHendelse? {
        let d = EventDraft.editing(event)
        return flytt(event, start: CalendarMath.add(.day, 1, to: d.start), slutt: CalendarMath.add(.day, 1, to: d.end))
    }

    /// Angrer siste flytting. En ny hendelse kan ha fått id fra Google imens; da finnes den på kalender, tittel og tid.
    func angreFlytt() {
        guard let f = melding.sistFlyttet else { return }
        angreFlytt(f)
    }
    /// Angrer akkurat denne flyttingen. false: hendelsen er borte, eller flyttet igjen siden.
    @discardableResult
    func angreFlytt(_ f: FlyttetHendelse) -> Bool {
        if melding.sistFlyttet == f { melding.sistFlyttet = nil }
        guard let e = event(f.hendelse)
                ?? allEvents.values.first(where: { $0.calendarKey == f.kalender && $0.title == f.tittel && $0.start == f.til }),
              let kal = calendar(e.calendarKey) else { return false }
        var d = EventDraft.editing(e)
        guard d.start == f.til else { return false }
        d.start = f.fra
        d.end = f.fraSlutt
        _ = lagreIBakgrunnen(d, in: kal, scope: .this, send: false)
        return true
    }

    /// Viser alle skjulte hendelser igjen
    func visAlleSkjulte() {
        settings.hiddenEvents = []
        sistSkjult = nil
        KalenderApp.oppdatert()
        if settings.eventAlerts { Task { await scheduleAlerts() } }
    }
}

/// Liten boble nederst med «Angre», som i Mail (CLAUDE.md: angre-boble, Tor 1.12.2026)
struct SkjulAngreBoble: ViewModifier {
    let calendar: CalendarStore
    @ObservedObject var melding: KalenderMelding

    init(calendar: CalendarStore) {
        self.calendar = calendar
        melding = calendar.melding
    }

    func body(content: Content) -> some View {
        content.overlay(alignment: .bottom) {
            if let s = melding.sistSkjult {
                AngreKapsel(tekst: "«\(s.tittel)» er skjult") { calendar.angreSkjul() }
                .task(id: s.id) {
                    try? await Task.sleep(for: .seconds(6))
                    if melding.sistSkjult?.id == s.id {
                        withAnimation(.spring) { melding.sistSkjult = nil }
                    }
                }
            }
        }
        .animation(.spring, value: melding.sistSkjult)
        // Sletting: samme boble, gjøres med en gang og kan angres (designgjennomgang 20.12.2026)
        .overlay(alignment: .bottom) {
            if let s = melding.sistSlettet, melding.sistSkjult == nil {
                AngreKapsel(tekst: "Hendelsen er slettet") { calendar.angreSlett() }
                .id(s.id)
            }
        }
        .animation(.spring, value: melding.sistSlettet)
        .overlay(alignment: .bottom) {
            if let f = melding.sistFlyttet, melding.sistSkjult == nil, melding.sistSlettet == nil {
                AngreKapsel(tekst: "Flyttet til " + KalFmt.nb("EEEE d. MMMM").string(from: f.til)) { calendar.angreFlytt() }
                    .task(id: f.id) {
                        try? await Task.sleep(for: .seconds(6))
                        if melding.sistFlyttet?.id == f.id { melding.sistFlyttet = nil }
                    }
            }
        }
        .animation(.spring, value: melding.sistFlyttet)
    }
}

/// Selve boblen, lik for skjult, slettet og flyttet
private struct AngreKapsel: View {
    let tekst: String
    let angre: () -> Void

    var body: some View {
        HStack(spacing: 14) {
            Text(tekst)
                .font(.subheadline)
                .fixedSize(horizontal: false, vertical: true)   // hele navnet, brytes heller enn å kuttes
            Button("Angre") { withAnimation(.spring) { angre() } }
                .font(.subheadline.weight(.semibold))
                .buttonStyle(.borderless)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        // Avrundet rektangel, ikke kapsel: med flere linjer stakk teksten utenfor (25.12.2026)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .padding(.bottom, 24)
        .padding(.horizontal, 16)
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }
}

extension View {
    /// Angre-boblen etter «Skjul». Legg den på kalenderens hovedvisning.
    func skjulAngreBoble(_ calendar: CalendarStore) -> some View {
        modifier(SkjulAngreBoble(calendar: calendar))
    }
}
