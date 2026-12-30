import SwiftUI

struct OppgaveDetalj: View {
    let lager: Lager
    let iDag: Dag
    let oppgave: Oppgave
    @State private var navn: String
    @State private var intervall: Int
    @State private var innsats: Int
    @State private var hvemValgt: Hvem
    @State private var pauset: Bool

    init(lager: Lager, iDag: Dag, oppgave: Oppgave) {
        self.lager = lager
        self.iDag = iDag
        self.oppgave = oppgave
        _navn = State(initialValue: oppgave.navn)
        _intervall = State(initialValue: oppgave.intervallDager)
        _innsats = State(initialValue: oppgave.innsats)
        _hvemValgt = State(initialValue: oppgave.hvem)
        _pauset = State(initialValue: oppgave.pauset)
    }

    var nyesteGjort: Gjort? {
        lager.innhold.gjort.filter { $0.oppgaveId == oppgave.id }.max(by: { $0.dato < $1.dato })
    }

    var body: some View {
        Form {
            Section {
                TextField("Navn", text: $navn)
            }
            Section {
                Stepper(value: $intervall, in: 1...365) {
                    Text("Intervall " + String(intervall) + " dager")
                }
                Picker("Innsats", selection: $innsats) {
                    Text("Lett").tag(1)
                    Text("Middels").tag(2)
                    Text("Tung").tag(3)
                }
                Picker("Hvem", selection: $hvemValgt) {
                    Text("Begge").tag(Hvem.begge)
                    Text("Annenhver").tag(Hvem.annenhver)
                    Text("Anna").tag(Hvem.anna)
                    Text("Bjørn").tag(Hvem.bjorn)
                }
                Toggle("På pause", isOn: $pauset)
            }
            Section {
                if let g = nyesteGjort {
                    Text("Sist gjort: " + datoTekst(g.dato) + " av " + g.person.navn)
                } else {
                    Text("Aldri gjort")
                }
            }
        }
        .navigationTitle(oppgave.navn)
        .onChange(of: navn) { ny in
            lager.endreOppgave(oppgave.id, [.navn(ny)])
            synkEtter(lager)
        }
        .onChange(of: intervall) { ny in
            lager.endreOppgave(oppgave.id, [.intervallDager(ny)])
            synkEtter(lager)
        }
        .onChange(of: innsats) { ny in
            lager.endreOppgave(oppgave.id, [.innsats(ny)])
            synkEtter(lager)
        }
        .onChange(of: hvemValgt) { ny in
            lager.endreOppgave(oppgave.id, [.hvem(ny)])
            synkEtter(lager)
        }
        .onChange(of: pauset) { ny in
            lager.endreOppgave(oppgave.id, [.pauset(ny)])
            synkEtter(lager)
        }
    }
}
