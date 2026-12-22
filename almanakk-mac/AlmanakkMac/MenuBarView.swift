import SwiftUI

/// Minivinduet i menylinja: skriv en ny hendelse som tekst, og se de neste sju dagene.
struct MenuBarView: View {
    @EnvironmentObject var calendar: CalendarStore
    @EnvironmentObject var accounts: AccountStore
    @Environment(\.openWindow) private var openWindow
    @ObservedObject var ui = MacUI.shared
    @State private var tekst = ""
    @State private var lagrer = false
    @State private var feil: String?
    @State private var valgtKalender: String?

    private var dager: [Date] {
        let i = CalendarMath.cal.startOfDay(for: Date())
        return (0..<7).map { CalendarMath.add(.day, $0, to: i) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if accounts.accounts.isEmpty {
                Text("Åpne Almanakk og logg inn med Google.").foregroundStyle(.secondary)
            } else {
                HurtigFelt(tekst: $tekst, valgt: $valgtKalender, lagrer: lagrer, feil: feil) { Task { await lagre() } }
                Divider()
                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(dager, id: \.self) { dag in
                            let liste = calendar.events(on: dag)
                            if !liste.isEmpty || CalendarMath.cal.isDateInToday(dag) {
                                Text(overskrift(dag))
                                    .font(.callout.weight(.semibold))
                                    .foregroundStyle(.secondary)
                                if liste.isEmpty {
                                    Text("Ingen hendelser").font(.callout).foregroundStyle(.tertiary)
                                }
                                ForEach(liste) { e in
                                    MacAgendaRad(event: e, dag: dag)
                                        .contentShape(Rectangle())
                                        .onTapGesture { åpne(e, dag: dag) }
                                }
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxHeight: 420)
            }
            Divider()
            HStack {
                Button("Åpne Almanakk") { åpneVindu() }
                Spacer()
                SettingsLink { Text("Innstillinger") }
            }
            .buttonStyle(.borderless)
        }
        .padding(14)
        .frame(width: 360)
        .task { await calendar.ensureLoaded(around: Date()) }
    }

    private func overskrift(_ dag: Date) -> String {
        if CalendarMath.cal.isDateInToday(dag) { return "I DAG" }
        if CalendarMath.cal.isDateInTomorrow(dag) { return "I MORGEN" }
        return dag.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(Locale(identifier: "nb_NO"))).uppercased()
    }

    private func åpneVindu() {
        openWindow(id: "main")
        NSApp.activate()
    }

    private func åpne(_ e: CalEvent, dag: Date) {
        ui.dato = dag
        ui.velg(e)
        åpneVindu()
    }

    private func lagre() async {
        let r = Hurtigtolk.tolk(tekst)
        // Return to ganger ga to like hendelser (feiljakt b04-01)
        guard !lagrer, !r.title.isEmpty else { return }
        guard let mål = HurtigFelt.mål(r, valgt: valgtKalender, calendar: calendar) else {
            // Før skjedde det ingenting når ingen kalender kunne brukes (f.eks. før kalenderne er hentet)
            feil = "Fant ingen kalender å legge hendelsen i. Åpne Almanakk og prøv igjen."
            return
        }
        // Lagres i bakgrunnen som hurtigvinduet (ytelse 22.12.2026): feltet venter ikke på Google. Avviser Google
        // hendelsen, vises det i banneret i hovedvinduet.
        calendar.lagreIBakgrunnen(r.draft, in: mål, scope: .all, send: false)
        tekst = ""
        valgtKalender = nil
        feil = nil
    }
}
