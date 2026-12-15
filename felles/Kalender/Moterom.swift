// FELLES KALENDER (felles/Kalender) – se felles/README.md.
// Møterom (Tor 11.12.2026, skisse B): når Kasserer er valgt i skjemaet, står det alltid en knapp «Book Møterom».
// Rommet legges inn som gjest, så møtet ligger i kasserer-kalenderen og kasserer-adressen blir avsender.
// (Lager man møtet i selve Møterom-kalenderen, blir avsenderen rommets rare group-adresse.)
// Rom-kalenderne vises ellers ikke noe sted i skjemaet.
import SwiftUI

extension CalendarStore {
    /// Kalendere med «møterom» i navnet, én per rom. Finnes rommet på flere kontoer, brukes kopien på kasserer-kontoen.
    var moterom: [GCalendar] {
        let kasserer = kassererKalender?.accountID
        var sett: [String: GCalendar] = [:]
        var rekkefolge: [String] = []
        for c in calendars where c.name.lowercased().contains("møterom") && c.calendarID.contains("@") {
            if sett[c.calendarID] == nil { rekkefolge.append(c.calendarID); sett[c.calendarID] = c }
            else if c.accountID == kasserer { sett[c.calendarID] = c }
        }
        return rekkefolge.compactMap { sett[$0] }
    }

    /// Hendelsen ligger i en møteromskalender (Tor 15.12.2026, skisse A1)
    func erMoterom(_ key: String) -> Bool {
        calendar(key)?.name.lowercased().contains("møterom") == true
    }

    /// Nytt møte lagt rett i en møteromskalender (Tor 15.12.2026): flyttes til kasserer-kalenderen med rommet
    /// som gjest, så invitasjonen går fra kasserer@ og ikke fra kontoen rommet er delt med (batblib).
    /// Gir tilbake kalendernøkkelen møtet skal lagres i. Endrer ikke hendelser som alt finnes.
    func moteromTilKasserer(_ draft: inout EventDraft, key: String) -> String {
        guard draft.existing == nil, erMoterom(key), let rom = calendar(key), let k = kassererKalender else { return key }
        if !draft.attendees.contains(where: { $0.email.lowercased() == rom.calendarID.lowercased() }) {
            draft.attendees.append(Attendee(email: rom.calendarID, name: rom.name, status: "accepted"))
        }
        if draft.location.trimmingCharacters(in: .whitespaces).isEmpty { draft.location = rom.name }
        return k.id
    }

    /// En annen persons jobbkalender i foreningen (nestleder@, leder.vy@, sekreter.vy@ osv. på oslo.lokmann.no),
    /// ikke Tors egen kasserer-kalender, ikke møterom (Tor 15.12.2026, skisse A1). Elisabeths og Tors egne
    /// kalendere er ikke med.
    func erAndresJobbkalender(_ key: String) -> Bool {
        guard let c = calendar(key) else { return false }
        let id = c.calendarID.lowercased()
        return id.hasSuffix("@oslo.lokmann.no") && !id.contains("kasserer") && !erMoterom(key)
    }
}

enum MoteromHusk {
    private static let nokkel = "kalender.sistMoterom"
    static var sist: String? {
        get { UserDefaults.standard.string(forKey: nokkel) }
        set { UserDefaults.standard.set(newValue, forKey: nokkel) }
    }
}

/// Seksjonen under kalendervalget i skjemaet (iPhone og Mac). Vises bare når Kasserer er valgt og et møterom finnes.
struct MoteromSeksjon: View {
    @EnvironmentObject var calendar: CalendarStore
    @Binding var draft: EventDraft
    let kalenderKey: String

    @State private var valgtID: String? = MoteromHusk.sist
    @State private var opptatt: [DateInterval]?
    @State private var sjekkFeilet = false

    private var rom: [GCalendar] { calendar.moterom }
    private var valgt: GCalendar? { rom.first { $0.calendarID == valgtID } ?? rom.first }
    private func erBooket(_ r: GCalendar) -> Bool {
        draft.attendees.contains { $0.email.lowercased() == r.calendarID.lowercased() }
    }
    private var booket: GCalendar? { rom.first(where: erBooket) }

    var body: some View {
        if let kasserer = calendar.kassererKalender, kalenderKey == kasserer.id, let r = booket ?? valgt {
            Section {
                if erBooket(r) {
                    HStack {
                        Label("\(r.name) booket", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                        Spacer(minLength: 8)
                        Button("Fjern booking", role: .destructive) { fjern(r) }
                            .buttonStyle(.borderless)
                    }
                    if rom.count > 1 { byttRomMeny(naa: r, tekst: "Bytt rom") }
                } else {
                    Button { book(r) } label: {
                        Label("Book \(r.name)", systemImage: "door.left.hand.closed")
                            .fontWeight(.semibold)
                            .frame(maxWidth: .infinity, minHeight: 32)
                    }
                    .buttonStyle(.borderedProminent)
                    status(r)
                    if rom.count > 1 { byttRomMeny(naa: r, tekst: "Velg et annet rom") }
                }
            } footer: {
                Text("Sendes fra \(calendar.epost(for: kasserer))")
            }
            .sensoryFeedback(.success, trigger: booket?.calendarID)
            .task(id: sjekkNokkel(r)) { await sjekk(r, via: kasserer.accountID) }
        }
    }

    @ViewBuilder
    private func status(_ r: GCalendar) -> some View {
        if draft.allDay {
            EmptyView()
        } else if let opptatt {
            if opptatt.isEmpty {
                Label("\(r.name) er ledig \(Self.tid(draft.start))–\(Self.tid(draft.end))", systemImage: "checkmark")
                    .font(.subheadline).foregroundStyle(.green)
            } else {
                Label("\(r.name) er opptatt " + opptatt.map { "\(Self.tid($0.start))–\(Self.tid($0.end))" }
                        .joined(separator: ", "), systemImage: "exclamationmark.triangle")
                    .font(.subheadline).foregroundStyle(.orange)
            }
        } else if sjekkFeilet {
            Text("Fikk ikke sjekket om rommet er ledig").font(.subheadline).foregroundStyle(.secondary)
        } else {
            Text("Sjekker om rommet er ledig").font(.subheadline).foregroundStyle(.secondary)
        }
    }

    private func byttRomMeny(naa: GCalendar, tekst: String) -> some View {
        Menu {
            ForEach(rom.filter { $0.calendarID != naa.calendarID }, id: \.calendarID) { annet in
                Button(annet.name) {
                    if erBooket(naa) { fjern(naa); book(annet) } else { velg(annet) }
                }
            }
        } label: {
            Text(tekst)
        }
    }

    private func velg(_ r: GCalendar) {
        valgtID = r.calendarID
        MoteromHusk.sist = r.calendarID
    }

    private func book(_ r: GCalendar) {
        velg(r)
        guard !erBooket(r) else { return }
        // Rommet svarer «Ja» med en gang, så bookingen står som bekreftet (Tor 15.12.2026)
        draft.attendees.append(Attendee(email: r.calendarID, name: r.name, status: "accepted"))
        if draft.location.trimmingCharacters(in: .whitespaces).isEmpty { draft.location = r.name }
    }

    private func fjern(_ r: GCalendar) {
        draft.attendees.removeAll { $0.email.lowercased() == r.calendarID.lowercased() }
        if draft.location == r.name { draft.location = "" }
    }

    private func sjekkNokkel(_ r: GCalendar) -> String {
        "\(r.calendarID)|\(draft.start.timeIntervalSince1970)|\(draft.end.timeIntervalSince1970)|\(draft.allDay)"
    }

    private func sjekk(_ r: GCalendar, via konto: UUID) async {
        guard !draft.allDay, draft.end > draft.start, !erBooket(r) else { return }
        opptatt = nil
        sjekkFeilet = false
        try? await Task.sleep(for: .milliseconds(400)) // vent til han har stilt ferdig klokka
        guard !Task.isCancelled else { return }
        do {
            let tider = try await GoogleCalendarAPI.opptatt(r.calendarID, via: konto, fra: draft.start, til: draft.end)
            guard !Task.isCancelled else { return }
            // Hendelsen selv teller ikke som opptatt når den redigeres
            let egen = draft.existing.map { DateInterval(start: $0.start, end: $0.end) }
            opptatt = tider.filter { t in egen.map { !($0.start == t.start && $0.end == t.end) } ?? true }
        } catch {
            sjekkFeilet = true
        }
    }

    private static let tidFormat: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "nb_NO")
        f.dateFormat = "HH:mm"
        return f
    }()
    private static func tid(_ d: Date) -> String { tidFormat.string(from: d) }

}
