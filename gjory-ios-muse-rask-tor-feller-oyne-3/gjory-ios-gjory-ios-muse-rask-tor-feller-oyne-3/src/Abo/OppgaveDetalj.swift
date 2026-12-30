import SwiftUI

struct OppgaveDetalj: View {
    let lager: Lager
    let iDag: Dag
    let id: String
    @State var navn: String
    @State var intervall: Int
    @State var innsats: Int
    @State var hvemTekst: String
    @State var pauset: Bool

    init(lager: Lager, iDag: Dag, id: String) {
        self.lager = lager
        self.iDag = iDag
        self.id = id
        let o = lager.innhold.oppgaver.first { $0.id == id }
        _navn = State(initialValue: o?.navn ?? "")
        _intervall = State(initialValue: o?.intervallDager ?? 7)
        _innsats = State(initialValue: o?.innsats ?? 1)
        let hvemTekst: String
        switch o?.hvem ?? .begge { case .begge: hvemTekst = "Begge"; case .anna: hvemTekst = "Anna"; case .bjorn: hvemTekst = "Bjørn"; case .annenhver: hvemTekst = "Annen hver" }
        _hvemTekst = State(initialValue: hvemTekst)
        _pauset = State(initialValue: o?.pauset ?? false)
    }

    var body: some View {
        List {
            Section {
                TextField("Navn", text: $navn)
                    .onChange(of: navn) { ny in
                        lager.endreOppgave(id, [.navn(ny)])
                        synkEtter(lager)
                    }
            }
            Section {
                Stepper(value: $intervall) {
                    Text(verbatim: "\(String(intervall)) dager")
                }
                .onChange(of: intervall) { ny in
                    lager.endreOppgave(id, [.intervallDager(ny)])
                    synkEtter(lager)
                }
                Picker("Innsats", selection: $innsats) {
                    Text("Lett").tag(1)
                    Text("Middels").tag(2)
                    Text("Tung").tag(3)
                }
                .onChange(of: innsats) { ny in
                    lager.endreOppgave(id, [.innsats(ny)])
                    synkEtter(lager)
                }
                Picker("Hvem", selection: $hvemTekst) {
                    Text("Begge").tag("Begge")
                    Text("Anna").tag("Anna")
                    Text("Bjørn").tag("Bjørn")
                    Text("Annen hver").tag("Annen hver")
                }
                .onChange(of: hvemTekst) { ny in
                    let hvem: Hvem = ny == "Anna" ? .anna : ny == "Bjørn" ? .bjorn : ny == "Annen hver" ? .annenhver : .begge
                    lager.endreOppgave(id, [.hvem(hvem)])
                    synkEtter(lager)
                }
                Toggle("På pause", isOn: $pauset)
                    .onChange(of: pauset) { ny in
                        lager.endreOppgave(id, [.pauset(ny)])
                        synkEtter(lager)
                    }
            }
            Section {
                let siste = lager.innhold.gjort.filter { $0.oppgaveId == id }.max(by: { $0.dato < $1.dato })
                if let siste {
                    Text("Sist gjort: \(datoTekst(siste.dato)) av \(siste.person.navn)")
                } else if let o = lager.innhold.oppgaver.first(where: { $0.id == id }), let d = o.sistGjort {
                    Text("Sist gjort: \(datoTekst(d))")
                } else {
                    Text("Aldri gjort")
                }
            }
        }
        .navigationTitle(navn)
    }
}

struct NyOppgave: View {
    let lager: Lager
    let romId: String
    @Environment(\.dismiss) var lukk
    @State var navn: String = ""

    var body: some View {
        NavigationStack {
            Form {
                TextField("Navn", text: $navn)
            }
            .navigationTitle("Ny oppgave")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Lagre") {
                        guard !navn.isEmpty else { return }
                        lager.nyOppgave(Oppgave(id: UUID().uuidString, romId: romId, navn: navn, intervallDager: 7))
                        synkEtter(lager)
                        lukk()
                    }
                    .disabled(navn.isEmpty)
                }
                ToolbarItem(placement: .cancellationAction) {
                    Button("Avbryt") { lukk() }
                }
            }
        }
    }
}
