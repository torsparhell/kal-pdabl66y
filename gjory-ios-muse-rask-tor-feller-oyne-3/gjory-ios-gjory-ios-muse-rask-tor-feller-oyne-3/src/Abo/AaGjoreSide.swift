import SwiftUI

struct AaGjoreSide: View {
    let lager: Lager
    let iDag: Dag
    let meg: Person
    @State var valg: String = "Alle"
    @State var sisteGjort: String?

    var body: some View {
        List {
            Section {
                Picker("Valg", selection: $valg) {
                    Text("Alle").tag("Alle")
                    Text("Anna").tag("Anna")
                    Text("Bjørn").tag("Bjørn")
                }
                .pickerStyle(.segmented)
            }
            Section {
                ForEach(Regler.aaGjore(lager.innhold.oppgaver, iDag: iDag, bare: valg == "Anna" ? .anna : valg == "Bjørn" ? .bjorn : nil)) { oppgave in
                    Oppgaverad(oppgave: oppgave, lager: lager, iDag: iDag, meg: meg) {
                        let g = lager.gjort(oppgave.id, meg, iDag)
                        sisteGjort = g.id
                        synkEtter(lager)
                    }
                }
            }
        }
        .navigationTitle("Å gjøre")

        .overlay(alignment: .bottom) {
            if let id = sisteGjort {
                AngreBoble(id: id, lager: lager) { sisteGjort = nil }
            }
        }
        .task(id: sisteGjort) {
            guard let id = sisteGjort else { return }
            try? await Task.sleep(for: .seconds(5))
            if sisteGjort == id { sisteGjort = nil }
        }
    }
}
