import SwiftUI

struct Forside: View {
    let lager: Lager
    let iDag: Dag
    let meg: Person

    var body: some View {
        TabView {
            Tab("Rom", systemImage: "house") {
                NavigationStack { RomListe(lager: lager, iDag: iDag, meg: meg) }
            }
            Tab("Å gjøre", systemImage: "checkmark.circle") {
                NavigationStack { AaGjoreSide(lager: lager, iDag: iDag, meg: meg) }
            }
            Tab("Grafer", systemImage: "chart.bar") {
                NavigationStack { GraferSide(lager: lager, iDag: iDag) }
            }
        }
        .task { await lager.synk() }
    }
}
