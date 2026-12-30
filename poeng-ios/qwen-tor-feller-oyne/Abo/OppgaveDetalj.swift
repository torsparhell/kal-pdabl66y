import SwiftUI

/// Detaljsida til éi oppgåve. Namnet blir lagra med ein liten forsinkelse etter at du sluttar å skrive.
struct OppgaveDetalj: View {
    let oppgaveId: String
    let lager: Lager
    let iDag: Dag
    let meg: Person
    @State private var navn: String
    @State private var sistLagret: String

    init(oppgaveId: String, lager: Lager, iDag: Dag, meg: Person) {
        self.oppgaveId = oppgaveId
        self.lager = lager
        self.iDag = iDag
        self.meg = meg
        let existing = lager.innhold.oppgaver.first { $0.id == oppgaveId }?.navn ?? ""
        _navn = State(initialValue: existing)
        _sistLagret = State(initialValue: existing)
    }

    private var oppgave: Oppgave? { lager.innhold.oppgaver.first { $0.id == oppgaveId } }

    private var senesteGjort: [Gjort] {
        Array(lager.innhold.gjort.filter { $0.oppgaveId == oppgaveId }.sorted { $0.dato > $1.dato }.prefix(5))
    }

    var body: some View {
        List {
            Section {
                TextField("Navn", text: $navn)
            }
            if let o = oppgave {
                Section("Status") {
                    LabeledContent("Status", value: Regler.statusTekst(o, iDag: iDag))
                    if let f = Regler.forfall(o, iDag: iDag) {
                        LabeledContent("Forfall", value: Hjelp.dato(f))
                    }
                    if let s = o.sistGjort {
                        LabeledContent("Sist gjort", value: Hjelp.dato(s))
                    }
                }
                Section("Intervall") {
                    Stepper(value: Binding(
                        get: { o.intervallDager },
                        set: { lager.endreOppgave(oppgaveId, [.intervallDager($0)]) }
                    ), in: 1...90) {
                        Text(verbatim: "Hver \(o.intervallDager) dag")
                    }
                }
                Section("Innsats") {
                    Picker("Innsats", selection: Binding(
                        get: { o.innsats },
                        set: { lager.endreOppgave(oppgaveId, [.innsats($0)]) }
                    )) {
                        Text("Lett").tag(1)
                        Text("Middels").tag(2)
                        Text("Tung").tag(3)
                    }
                }
                Section("Hvem") {
                    Picker("Hvem", selection: Binding(
                        get: { o.hvem },
                        set: { lager.endreOppgave(oppgaveId, [.hvem($0)]) }
                    )) {
                        Text("Begge").tag(Hvem.begge)
                        Text("Annenhver").tag(Hvem.annenhver)
                        Text("Anna").tag(Hvem.anna)
                        Text("Bjørn").tag(Hvem.bjorn)
                    }
                }
                Section {
                    Toggle("På pause", isOn: Binding(
                        get: { o.pauset },
                        set: { lager.endreOppgave(oppgaveId, [.pauset($0)]) }
                    ))
                }
                if !senesteGjort.isEmpty {
                    Section("Sist gjort") {
                        ForEach(senesteGjort) { g in
                            HStack {
                                Text(verbatim: g.person.navn)
                                Spacer()
                                Text(verbatim: Hjelp.dato(g.dato))
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle("Oppgave")
        .task(id: navn) {
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
            if navn != sistLagret {
                lager.endreOppgave(oppgaveId, [.navn(navn)])
                sistLagret = navn
            }
        }
    }
}