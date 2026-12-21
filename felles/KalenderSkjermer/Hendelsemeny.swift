// FORSLAG (grenen forslag/almanakk-langtrykk-reisetid, 20.12.2026 – ikke slått sammen før Tor sier ja):
// Langt trykk på hendelsesrader i dagslista og søket gir de samme fire handlingene som hendelseskortet:
// Rediger, Dupliser, Del og Slett (pluss Åpne øverst). Slett er samme kode som i kortet (felles/Kalender/SlettValg.swift):
// enkle hendelser slettes med en gang med angre-boble, ellers samme valgboks med samme tekster (22.12.2026).
// Andres jobbkalendere får bare Åpne (som kortet, skisse A1 15.12.2026). Delt med Brev (felles/KalenderSkjermer).
import SwiftUI

extension View {
    /// Langt trykk med Åpne, Rediger, Dupliser, Del og Slett. `aapne` er det samme som et vanlig trykk på raden.
    func hendelsemeny(_ event: CalEvent, aapne: @escaping () -> Void) -> some View {
        modifier(Hendelsemeny(event: event, aapne: aapne))
    }
}

private struct Hendelsemeny: ViewModifier {
    let event: CalEvent
    let aapne: () -> Void
    @EnvironmentObject var calendar: CalendarStore
    @State private var redigerer: EventDraft?
    @State private var dupliser = false
    @State private var sporSlett = false

    private var egen: Bool {
        !calendar.erAndresJobbkalender(event.calendarKey) && calendar.calendar(event.calendarKey)?.writable != false
    }

    func body(content: Content) -> some View {
        content
            .contextMenu {
                Button(action: aapne) { Label("Åpne", systemImage: "info.circle") }
                if !calendar.erAndresJobbkalender(event.calendarKey) {
                    if egen {
                        Button {
                            Task {
                                let regel = event.recurring ? await calendar.recurrence(for: event) : nil
                                redigerer = EventDraft.editing(event, recurrence: regel)
                            }
                        } label: { Label("Rediger", systemImage: "pencil") }
                    }
                    Button { dupliser = true } label: { Label("Dupliser", systemImage: "plus.square.on.square") }
                    ShareLink(item: Kalenderdeling(event: event), preview: SharePreview(event.title, image: Image(systemName: "calendar"))) {
                        Label("Del", systemImage: "square.and.arrow.up")
                    }
                    if egen {
                        Divider()
                        Button(role: .destructive) { slettTrykk() } label: { Label("Slett", systemImage: "trash") }
                    }
                }
            }
            .sheet(item: $redigerer) { utkast in EventEditorView(draft: utkast, focus: .title) }
            .sheet(isPresented: $dupliser) { DupliserArk(event: event) }
            // Samme valgboks som i hendelseskortet (EventDetailView) – samme kode, så de kan ikke bli ulike igjen
            .slettValg(event, vises: $sporSlett,
                       slett: { e, omfang in slett(e, omfang) },
                       skjul: { e, serie in calendar.skjul(e, serie: serie) })
    }

    /// Som i kortet: valgboks bare for serier og møter med andre, ellers med en gang med angre-boble
    private func slettTrykk() {
        if SlettValg.trengerValg(event) { sporSlett = true } else { slett(event, .this) }
    }

    private func slett(_ e: CalEvent, _ scope: EditScope) {
        // Avlysning bare når knappen sa det (Tor er arrangør og møtet har andre deltakere)
        calendar.slettIBakgrunnen(e, scope: scope, send: SlettValg.senderAvlysning(e))
    }
}
