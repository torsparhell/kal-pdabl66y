import SwiftUI

// FELLES KALENDERSKJERMER: invitasjoner og forslag som vises i måneden (fra Brev, felles fra 3.12.2026).
// Almanakk bruker dem ikke ennå, men månedsvisningen kan vise dem. Brevs egne deler (sjekk mot egne
// kalendere, invitasjonsuka) ligger i brev-ios/Brev/Views/Kalenderforslag.swift.

/// Et møte du er invitert til, men som ikke står i kalenderen ennå
struct ProposedEvent: Equatable {
    static let key = "__brev_invitasjon"
    /// Hendelsen som allerede ligger i kalenderen (samme møte): vises i oransje med hake, ikke som ny
    static let existingKey = "__brev_invitasjon_finnes"
    var title: String
    var start: Date
    var end: Date
    var allDay: Bool
    var existingID: String? = nil
    var existingTitle: String? = nil

    func covers(_ day: Date) -> Bool {
        let cal = CalendarMath.cal
        let first = cal.startOfDay(for: start)
        let last = cal.startOfDay(for: max(start, allDay ? end.addingTimeInterval(-1) : end))
        let d = cal.startOfDay(for: day)
        return d >= first && d <= last
    }

    func asEvent() -> CalEvent {
        CalEvent(id: Self.key, calendarKey: Self.key, eventID: Self.key, title: title,
                 start: start, end: end, allDay: allDay, location: nil, notes: nil, recurringEventID: nil)
    }
}

extension CalEvent {
    var isProposal: Bool { calendarKey == ProposedEvent.key || calendarKey == ProposedEvent.existingKey || erForslag }
    /// Møtet fra invitasjonen ligger alt i kalenderen
    var isExistingProposal: Bool { calendarKey == ProposedEvent.existingKey }

    func markedAsInvitation() -> CalEvent {
        CalEvent(id: id, calendarKey: ProposedEvent.existingKey, eventID: eventID, title: title,
                 start: start, end: end, allDay: allDay, location: location, notes: notes, recurringEventID: recurringEventID)
    }
}

/// Invitasjonen i en dagsrute: oransje med stiplet kant, lett å skille fra møtene du har
struct ProposalLine: View {
    let event: CalEvent
    static let color = Color.orange

    private static let time: DateFormatter = {
        let f = DateFormatter(); f.locale = Locale(identifier: "nb_NO"); f.dateFormat = "HH:mm"; return f
    }()

    /// SF Symbol i stedet for tegnet ✓ (gjennomgang 21.12.2026)
    private var etikett: Text {
        let tekst = CellMetrics.isSpanning(event) ? event.title : Self.time.string(from: event.start) + " " + event.title
        guard event.isExistingProposal else { return Text(tekst) }
        return Text(Image(systemName: "checkmark")) + Text(" " + tekst)
    }

    var body: some View {
        etikett
            .font(.caption2.weight(.bold))
            .foregroundStyle(.black)
            .lineLimit(1)   // kutt-ok: klippes ved kanten, uten prikker
            .fixedSize(horizontal: true, vertical: false)
            .padding(.horizontal, 3)
            .frame(minWidth: 0, maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .clipped()
            .background(Self.color, in: RoundedRectangle(cornerRadius: 3, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .strokeBorder(.white.opacity(0.85), style: StrokeStyle(lineWidth: 1, dash: [3, 2]))
            }
            .padding(.horizontal, 1)
            .accessibilityLabel(event.isExistingProposal ? "Står i kalenderen: \(event.title)" : event.erForslag ? event.title + ". Åpner Gjøreliste" : "Invitasjon: \(event.title)")
    }
}

