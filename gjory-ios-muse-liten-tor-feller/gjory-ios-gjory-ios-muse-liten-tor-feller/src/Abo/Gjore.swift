import SwiftUI

struct GjoreListe: View {
    let lager: Lager
    let iDag: Dag
    let meg: Person
    @State private var filter: String = "Alle"
    @State private var angreId: String? = nil

    var bare: Person? {
        filter == "Alle" ? nil : Person(rawValue: filter)
    }

    var body: some View {
        List {
            Section {
                Picker(selection: $filter, label: Text("Vis")) {
                    Text("Alle").tag("Alle")
                    Text("Anna").tag("Anna")
                    Text("Bjørn").tag("Bjørn")
                }
                .pickerStyle(.segmented)
            }
            Section {
                ForEach(Regler.aaGjore(lager.innhold.oppgaver, iDag: iDag, bare: bare)) { o in
                    OppgaveRad(lager: lager, iDag: iDag, oppgave: o) { oppgave in
                        let g = lager.gjort(oppgave.id, meg, iDag)
                        angreId = g.id
                        synkEtter(lager)
                    }
                }
            }
        }
        .navigationTitle("Å gjøre")
        .refreshable {
            await lager.synk()
        }
        .overlay {
            if angreId != nil {
                HStack {
                    Text("Gjort")
                    Button("Angre") {
                        if let id = angreId {
                            lager.angre(id)
                            angreId = nil
                            synkEtter(lager)
                        }
                    }
                    .buttonStyle(.borderless)
                }
                .padding()
                .background(.regularMaterial)
                .clipShape(Capsule())
                .padding(.bottom, 16)
            }
        }
        .task(id: angreId) {
            let id = angreId
            try? await Task.sleep(for: .seconds(5))
            if angreId == id {
                angreId = nil
            }
        }
    }
}
