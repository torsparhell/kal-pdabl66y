import SwiftUI

/// Hurtigknapp for et kalendersett i søylen (iPhone) / verktøylinja (Mac) – Tor 6.12.2026.
/// Egen visning (7.12.2026): knappene i verktøylinja ble ikke tegnet på nytt når settet ble valgt et annet sted,
/// så togknappen sto som «av» mens Jobb var valgt, og et trykk slo settet AV i stedet for på.
/// Nå leser knappen settet selv, både når den tegnes og i det du trykker.
struct HurtigSettKnapp: View {
    @EnvironmentObject var settings: SettingsStore
    let settID: UUID

    var body: some View {
        if let sett = settings.calendarSets.first(where: { $0.id == settID }) {
            let aktiv = settings.activeCalendarSet == settID
            Button {
                // Tor 15.12.2026 (valgte B): knappene er et par – du ser alltid ett sett.
                // Trykk på den som alt er valgt gjør ingenting (ikke lenger «alle kalendere»).
                if settings.activeCalendarSet != settID { settings.activeCalendarSet = settID }
            } label: {
                Label(sett.name, systemImage: CalendarSet.symbol(sett.ikon ?? "square.stack.3d.up", aktiv: aktiv))
            }
            .id("\(settID)-\(aktiv)")
            .accessibilityLabel(sett.name)
            .accessibilityAddTraits(aktiv ? .isSelected : [])
            .accessibilityHint(aktiv ? "Vises nå" : "Viser bare kalendersettet")
            #if os(macOS)
            .help(aktiv ? "Viser \(sett.name)" : "Vis \(sett.name)")
            #endif
        }
    }
}
