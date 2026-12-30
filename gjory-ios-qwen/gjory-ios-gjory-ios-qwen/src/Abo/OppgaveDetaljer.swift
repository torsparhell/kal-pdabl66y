import SwiftUI

struct OppgaveDetaljer: View {
    let lager: Lager, oppgaveId: String, iDag: Dag
    var body: some View {
        Group {
            if let o = oppgave {
                Form {
                    Section("Oppgave") {
                        TextField("Navn", text: Binding(get: { oppgave?.navn ?? "" }, set: { endre([.navn($0)]) }))
                        Stepper(value: Binding(get: { oppgave?.intervallDager ?? 1 }, set: { endre([.intervallDager($0)]) }), in: 1...90) {
                            HStack {
                                Text("Intervall")
                                Spacer()
                                Text("\(o.intervallDager) \(Nork.dagEllerDager(o.intervallDager))")
                                    .foregroundStyle(.secondary)
                            }
                        }
                        Picker("Innsats", selection: Binding(get: { oppgave?.innsats ?? 1 }, set: { endre([.innsats($0)]) })) {
                            Text("Lett").tag(1)
                            Text("Middels").tag(2)
                            Text("Tung").tag(3)
                        }
                        Picker("Hvem", selection: Binding(get: { oppgave?.hvem ?? Hvem.begge }, set: { endre([.hvem($0)]) })) {
                            Text("Anna").tag(Hvem.anna)
                            Text("Bjørn").tag(Hvem.bjorn)
                            Text("Begge").tag(Hvem.begge)
                            Text("På omgang").tag(Hvem.annenhver)
                        }
                        Toggle("På pause", isOn: Binding(get: { oppgave?.pauset ?? false }, set: { endre([.pauset($0)]) }))
                    }
                    Section("Sist gjort") {
                        if let g = sistGjort {
                            Text("\(Nork.dato(g.dato)) – \(g.person.navn)")
                        } else {
                            Text("Aldri")
                                .foregroundStyle(.secondary)
                        }
                    }
                    Section("Status") {
                        Text(Regler.statusTekst(o, iDag: iDag))
                            .foregroundStyle(.secondary)
                    }
                }
                .navigationTitle(o.navn)
            } else {
                Text("Oppgaven finnes ikke.")
                    .foregroundStyle(.secondary)
            }
        }
    }
    private var oppgave: Oppgave? {
        lager.innhold.oppgaver.first { $0.id == oppgaveId && !$0.slettet }
    }
    private var sistGjort: Gjort? {
        lager.innhold.gjort.filter { $0.oppgaveId == oppgaveId }.max { $0.dato < $1.dato }
    }
    private func endre(_ felt: [Felt]) {
        lager.endreOppgave(oppgaveId, felt)
        lager.synkIBaggrunnen()
    }
}