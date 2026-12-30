import SwiftUI

/// Alle oppgaver som er due.no kan filtrerast på den som har tatt seg av dei.
struct AaGjore: View {
    let lager: Lager, iDag: Dag, meg: Person
    let gjor: (Oppgave) -> Void
    @State private var filter: Person? = nil

    private var oppgaver: [Oppgave] {
        Regler.aaGjore(lager.innhold.oppgaver, iDag: iDag, bare: filter)
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Picker("Hvem", selection: $filter) {
                        Text("Alle").tag(Person?.none)
                        Text("Anna").tag(Person?.some(Person.anna))
                        Text("Bjørn").tag(Person?.some(Person.bjorn))
                    }
                    .pickerStyle(.segmented)
                }
                if oppgaver.isEmpty {
                    ContentUnavailableView("Ingen oppgaver å gjøre", systemImage: "checkmark.circle")
                } else {
                    ForEach(oppgaver) { o in
                        OppgaveRad(o: o, iDag: iDag, gjor: gjor)
                    }
                }
            }
            .navigationTitle("Å gjøre")
            .refreshable { _ = await lager.synk() }
            .navigationDestination(for: Route.self) { route in
                if case .oppgave(let id) = route {
                    OppgaveDetalj(oppgaveId: id, lager: lager, iDag: iDag, meg: meg)
                }
            }
        }
    }
}