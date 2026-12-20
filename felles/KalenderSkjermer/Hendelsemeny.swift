// FORSLAG (grenen forslag/almanakk-langtrykk-reisetid, 20.12.2026 – ikke slått sammen før Tor sier ja):
// Langt trykk på hendelsesrader i dagslista og søket gir de samme fire handlingene som hendelseskortet:
// Rediger, Dupliser, Del og Slett (pluss Åpne øverst). Slett spør på samme måte som i kortet.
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
                        Button(role: .destructive) { sporSlett = true } label: { Label("Slett", systemImage: "trash") }
                    }
                }
            }
            .sheet(item: $redigerer) { utkast in EventEditorView(draft: utkast, focus: .title) }
            .sheet(isPresented: $dupliser) { DupliserArk(event: event) }
            // Samme spørsmål som i hendelseskortet (EventDetailView), så Slett virker likt begge steder
            .confirmationDialog(event.recurring ? "Dette er en gjentakende hendelse" : "Slette «\(event.title)»?",
                                isPresented: $sporSlett, titleVisibility: .visible) {
                if event.recurring {
                    Button("Slett bare denne", role: .destructive) { slett(.this) }
                    Button("Slett denne og fremtidige", role: .destructive) { slett(.following) }
                    Button("Slett hele serien", role: .destructive) { slett(.all) }
                } else {
                    Button("Slett hendelse", role: .destructive) { slett(.this) }
                }
            }
    }

    private func slett(_ scope: EditScope) {
        let andre = event.attendees.contains { !$0.isSelf }
        calendar.slettIBakgrunnen(event, scope: scope, send: event.megSomGjest == nil && andre)
    }
}
