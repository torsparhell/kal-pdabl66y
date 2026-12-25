// FELLES KALENDER (felles/Kalender) – se felles/README.md.
// Møterom (Tor 11.12.2026, skisse B; 17.12.2026: begge rom som egne rader + Loopbooking): når Kasserer er valgt i skjemaet, står rommene der med status og Book-knapp.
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
    /// som gjest, så invitasjonen går fra kasserer-kontoen og ikke fra kontoen rommet er delt med.
    /// Gir tilbake kalendernøkkelen møtet skal lagres i. Endrer ikke hendelser som alt finnes.
    func moteromTilKasserer(_ draft: inout EventDraft, key: String) -> String {
        guard draft.existing == nil, erMoterom(key), let rom = calendar(key), let k = kassererKalender else { return key }
        if !draft.attendees.contains(where: { $0.email.lowercased() == rom.calendarID.lowercased() }) {
            draft.attendees.append(Attendee(email: rom.calendarID, name: rom.name, status: "accepted"))
        }
        if draft.location.trimmingCharacters(in: .whitespaces).isEmpty { draft.location = rom.name }
        return k.id
    }

    /// En annen persons jobbkalender i foreningens domene (funksjonsadressene),
    /// ikke Tors egen kasserer-kalender, ikke møterom (Tor 15.12.2026, skisse A1). Tors egne kalendere og familiens
    /// er ikke med.
    func erAndresJobbkalender(_ key: String) -> Bool {
        guard let c = calendar(key) else { return false }
        let id = c.calendarID.lowercased()
        return id.hasSuffix("@oslo.lokmann.no") && !id.contains("kasserer") && !erMoterom(key)
    }

    /// Kan hendelsen redigeres, flyttes og slettes herfra? Ikke i andres jobbkalendere eller kalendere Tor bare kan lese.
    func kanEndres(_ event: CalEvent) -> Bool {
        !erAndresJobbkalender(event.calendarKey) && calendar(event.calendarKey)?.writable != false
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
/// Tor 17.12.2026 (skisse): ett rad per rom med status og egen Book-knapp, så begge kan bookes,
/// og en rad som åpner Loopbooking for resten av Møllergata 10.
struct MoteromSeksjon: View {
    @EnvironmentObject var calendar: CalendarStore
    @Binding var draft: EventDraft
    let kalenderKey: String

    /// Opptatte tider per rom (calendarID); mangler = sjekkes, tom = ledig
    @State private var opptatt: [String: [DateInterval]] = [:]
    @State private var feilet: Set<String> = []

    static let loopbooking = URL(string: "https://sthm10.loopbooking.no/")!

    private var rom: [GCalendar] { calendar.moterom }
    private func erBooket(_ r: GCalendar) -> Bool {
        draft.attendees.contains { $0.email.lowercased() == r.calendarID.lowercased() }
    }

    var body: some View {
        if let kasserer = calendar.kassererKalender, kalenderKey == kasserer.id, !rom.isEmpty {
            Section {
                ForEach(rom, id: \.calendarID) { r in romRad(r) }
                Link(destination: Self.loopbooking) {
                    HStack(spacing: 10) {
                        Image(systemName: "building.2").foregroundStyle(.secondary).frame(width: 22)
                        Text("Andre rom i Møllergata").foregroundStyle(.primary)
                        Spacer(minLength: 8)
                        // Bare pila: med «Loopbooking» ved siden av ble ordet delt midt i (25.12.2026)
                        Image(systemName: "arrow.up.right.square")
                            .foregroundStyle(.tint)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint("Åpner Loopbooking")
            } footer: {
                Text("Sendes fra \(calendar.epost(for: kasserer))")
            }
            .sensoryFeedback(.success, trigger: rom.filter(erBooket).count)
            .task(id: sjekkNokkel) { await sjekkAlle(via: kasserer.accountID) }
        }
    }

    @ViewBuilder
    private func romRad(_ r: GCalendar) -> some View {
        let booket = erBooket(r)
        HStack(spacing: 10) {
            Image(systemName: booket ? "checkmark.circle.fill" : "door.left.hand.closed")
                .foregroundStyle(booket ? Color.green : Theme.accent)
                .frame(width: 22)
            VStack(alignment: .leading, spacing: 2) {
                Text(r.name).fontWeight(.medium)
                status(r, booket: booket)
            }
            Spacer(minLength: 8)
            if booket {
                Button("Fjern") { fjern(r) }
                    .buttonStyle(.borderless)
            } else if let o = opptatt[r.calendarID], !o.isEmpty {
                Button("Book") { book(r) }.buttonStyle(.bordered)
            } else {
                Button("Book") { book(r) }.buttonStyle(.borderedProminent)
            }
        }
        .padding(.vertical, 2)
    }

    @ViewBuilder
    private func status(_ r: GCalendar, booket: Bool) -> some View {
        if booket {
            Text("Booket").font(.subheadline).foregroundStyle(.green)
        } else if draft.allDay {
            EmptyView()
        } else if let o = opptatt[r.calendarID] {
            if o.isEmpty {
                Label("Ledig \(Self.tid(draft.start))–\(Self.tid(draft.end))", systemImage: "checkmark")
                    .font(.subheadline).foregroundStyle(.green)
            } else {
                // Oransje, ikke rødt (Tor: rødt er stressende)
                Label("Opptatt " + o.map { "\(Self.tid($0.start))–\(Self.tid($0.end))" }.joined(separator: ", "),
                      systemImage: "exclamationmark.triangle")
                    .font(.subheadline).foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
        } else if feilet.contains(r.calendarID) {
            Text("Fikk ikke sjekket om rommet er ledig").font(.subheadline).foregroundStyle(.secondary)
        } else {
            Text("Sjekker om rommet er ledig").font(.subheadline).foregroundStyle(.secondary)
        }
    }

    private func book(_ r: GCalendar) {
        MoteromHusk.sist = r.calendarID
        guard !erBooket(r) else { return }
        // Rommet svarer «Ja» med en gang, så bookingen står som bekreftet (Tor 15.12.2026)
        draft.attendees.append(Attendee(email: r.calendarID, name: r.name, status: "accepted"))
        if draft.location.trimmingCharacters(in: .whitespaces).isEmpty { draft.location = r.name }
        else if !draft.location.contains(r.name), rom.contains(where: { $0.name == draft.location }) {
            draft.location += " og " + r.name   // begge rommene booket
        }
    }

    private func fjern(_ r: GCalendar) {
        draft.attendees.removeAll { $0.email.lowercased() == r.calendarID.lowercased() }
        if draft.location == r.name {
            draft.location = ""
        } else if draft.location.contains(r.name) {
            draft.location = draft.location
                .replacingOccurrences(of: " og " + r.name, with: "")
                .replacingOccurrences(of: r.name + " og ", with: "")
        }
    }

    private var sjekkNokkel: String {
        "\(rom.map(\.calendarID).joined(separator: ","))|\(draft.start.timeIntervalSince1970)|\(draft.end.timeIntervalSince1970)|\(draft.allDay)"
    }

    private func sjekkAlle(via konto: UUID) async {
        guard !draft.allDay, draft.end > draft.start else { return }
        opptatt = [:]
        feilet = []
        try? await Task.sleep(for: .milliseconds(400)) // vent til han har stilt ferdig klokka
        guard !Task.isCancelled else { return }
        let fra = draft.start, til = draft.end
        let egen = draft.existing.map { DateInterval(start: $0.start, end: $0.end) }
        await withTaskGroup(of: (String, [DateInterval]?).self) { gruppe in
            for r in rom {
                let id = r.calendarID
                gruppe.addTask {
                    let t = try? await GoogleCalendarAPI.opptatt(id, via: konto, fra: fra, til: til)
                    return (id, t)
                }
            }
            for await (id, tider) in gruppe {
                guard !Task.isCancelled else { return }
                if let tider {
                    // Hendelsen selv teller ikke som opptatt når den redigeres
                    opptatt[id] = tider.filter { t in egen.map { !($0.start == t.start && $0.end == t.end) } ?? true }
                } else {
                    feilet.insert(id)
                }
            }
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
