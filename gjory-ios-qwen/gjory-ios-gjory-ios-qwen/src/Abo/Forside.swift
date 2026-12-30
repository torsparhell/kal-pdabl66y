import SwiftUI

enum Navigasjon: Hashable { case rom(String), oppgave(String) }

/// Hele appen. Signaturen kan ikke endres. meg = den som bruker telefonen. Del gjerne sidene i flere filer.
struct Forside: View {
    let lager: Lager, iDag: Dag, meg: Person
    var body: some View {
        TabView {
            RomTab(lager: lager, iDag: iDag, meg: meg)
                .tabItem { Label("Rom", systemImage: "house") }
            AaGjoreTab(lager: lager, iDag: iDag, meg: meg)
                .tabItem { Label("Å gjøre", systemImage: "checklist") }
            GraferTab(lager: lager, iDag: iDag)
                .tabItem { Label("Grafer", systemImage: "chart.bar.xaxis") }
        }
        .task { _ = await lager.synk() }
    }
}