import SwiftUI

struct OppgaveDetalj: View {
    let lager: Lager
    let oppgaveId: String
    let iDag: Dag
    func synk() { Task { _ = await lager.synk() } }
    var oppgave: Oppgave? { lager.innhold.oppgaver.first { $0.id == oppgaveId } }
    var siste: Gjort? {
        lager.innhold.gjort.filter { $0.oppgaveId == oppgaveId }.max(by: { $0.dato < $1.dato })
    }
    var body: some View {
        if let o = oppgave {
            Form {
                Section {
                    TextField("Navn", text: Binding(get: { o.navn }, set: { lager.endreOppgave(oppgaveId, [.navn($0)]); synk() }))
                }
                Section("Intervall") {
                    Stepper(value: Binding(get: { o.intervallDager }, set: { lager.endreOppgave(oppgaveId, [.intervallDager($0)]); synk() }), in: 1...365) {
                        Text(String(o.intervallDager) + " dager")
                    }
                }
                Section("Innsats") {
                    Picker("Innsats", selection: Binding(get: { o.innsats }, set: { lager.endreOppgave(oppgaveId, [.innsats($0)]); synk() })) {
                        Text("Lett").tag(1)
                        Text("Middels").tag(2)
                        Text("Tung").tag(3)
                    }
                }
                Section("Hvem") {
                    Picker("Hvem", selection: Binding(get: { o.hvem }, set: { lager.endreOppgave(oppgaveId, [.hvem($0)]); synk() })) {
                        Text("Begge").tag(Hvem.begge)
                        Text("Annen hver").tag(Hvem.annenhver)
                        Text("Anna").tag(Hvem.anna)
                        Text("Bjørn").tag(Hvem.bjorn)
                    }
                }
                Section {
                    Toggle("Pause", isOn: Binding(get: { o.pauset }, set: { lager.endreOppgave(oppgaveId, [.pauset($0)]); synk() }))
                }
                Section("Sist gjort") {
                    if let s = siste {
                        Text(DatoHjelp.tekst(s.dato) + " av " + s.person.navn)
                    } else if let d = o.sistGjort {
                        Text(DatoHjelp.tekst(d))
                    } else {
                        Text("Aldri gjort")
                    }
                }
            }
            .navigationTitle(o.navn)
        } else {
            VStack(spacing: 4) {
                Text("Oppgaven finnes ikke").foregroundStyle(.primary)
                Text("Oppgaven er borte.").foregroundStyle(.secondary)
            }
        }
    }
}

struct NyOppgaveSheet: View {
    let lager: Lager
    let romId: String
    @Environment(\.dismiss) var dismiss
    @State var navn = ""
    var body: some View {
        NavigationStack {
            Form {
                TextField("Navn", text: $navn)
            }
            .navigationTitle("Ny oppgave")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Lagre") {
                        if !navn.isEmpty {
                            lager.nyOppgave(Oppgave(id: UUID().uuidString, romId: romId, navn: navn, intervallDager: 7))
                            Task { _ = await lager.synk() }
                        }
                        dismiss()
                    }
                }
                ToolbarItem(placement: .cancellationAction) {
                    Button("Avbryt") { dismiss() }
                }
            }
        }
    }
}
