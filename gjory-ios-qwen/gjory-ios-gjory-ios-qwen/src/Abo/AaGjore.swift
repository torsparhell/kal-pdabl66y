import SwiftUI

struct AaGjoreTab: View {
    let lager: Lager, iDag: Dag, meg: Person
    @State private var filter: Person?
    @State private var boble: Gjort?
    var body: some View {
        NavigationStack {
            List {
                Section {
                    Picker("Vis", selection: $filter) {
                        Text("Alle").tag(Person?.none)
                        Text("Anna").tag(Person?.some(.anna))
                        Text("Bjørn").tag(Person?.some(.bjorn))
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                }
                if oppgaver.isEmpty {
                    Text("Ingenting å gjøre. Nyt dagen!")
                        .foregroundStyle(.secondary)
                }
                ForEach(oppgaver) { o in
                    OppgaveRad(lager: lager, iDag: iDag, meg: meg, oppgave: o) { g in boble = g }
                }
            }
            .navigationTitle("Å gjøre")
            .navigationDestination(for: Navigasjon.self) { navigating in
                switch navigating {
                case .rom(let id): RomDetaljer(lager: lager, iDag: iDag, meg: meg, romId: id)
                case .oppgave(let id): OppgaveDetaljer(lager: lager, oppgaveId: id, iDag: iDag)
                }
            }
            .overlay(alignment: .bottom) {
                if let g = boble, let navn = navn(g.oppgaveId) {
                    Boble(tekst: "Gjort: \(navn)") {
                        lager.angre(g.id)
                        lager.synkIBaggrunnen()
                        boble = nil
                    }
                }
            }
        }
    }
    private var oppgaver: [Oppgave] {
        Regler.aaGjore(lager.innhold.oppgaver, iDag: iDag, bare: filter)
    }
    private func navn(_ oppgaveId: String) -> String? {
        lager.innhold.oppgaver.first { $0.id == oppgaveId }?.navn
    }
}