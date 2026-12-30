import SwiftUI

struct RomTab: View {
    let lager: Lager, iDag: Dag, meg: Person
    var body: some View {
        NavigationStack {
            List(lager.innhold.rom) { rom in
                NavigationLink(value: Navigasjon.rom(rom.id)) {
                    HStack {
                        Text(rom.navn)
                        Spacer()
                        Text("\(antall(rom.id))")
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                }
            }
            .navigationTitle("Rom")
            .navigationDestination(for: Navigasjon.self) { navigating in
                switch navigating {
                case .rom(let id): RomDetaljer(lager: lager, iDag: iDag, meg: meg, romId: id)
                case .oppgave(let id): OppgaveDetaljer(lager: lager, oppgaveId: id, iDag: iDag)
                }
            }
        }
    }
    private func antall(_ romId: String) -> Int {
        Regler.aaGjore(lager.innhold.oppgaver.filter { $0.romId == romId }, iDag: iDag).count
    }
}

struct RomDetaljer: View {
    let lager: Lager, iDag: Dag, meg: Person, romId: String
    @State private var boble: Gjort?
    @State private var visNyOppgave = false
    var body: some View {
        List {
            if oppgaver.isEmpty {
                Text("Ingen oppgaver i dette rommet ennå.")
                    .foregroundStyle(.secondary)
            }
            ForEach(oppgaver) { o in
                OppgaveRad(lager: lager, iDag: iDag, meg: meg, oppgave: o) { g in boble = g }
            }
        }
        .navigationTitle(rom?.navn ?? "Rom")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { visNyOppgave = true } label: { Image(systemName: "plus") }
                    .accessibilityLabel("Ny oppgave")
            }
        }
        .sheet(isPresented: $visNyOppgave) {
            NyOppgaveSkjema(lager: lager, romId: romId)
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
    private var rom: Rom? { lager.innhold.rom.first { $0.id == romId } }
    private var oppgaver: [Oppgave] {
        lager.innhold.oppgaver.filter { $0.romId == romId && !$0.slettet }
            .sorted { $0.navn.localizedCaseInsensitiveCompare($1.navn) == .orderedAscending }
    }
    private func navn(_ oppgaveId: String) -> String? {
        lager.innhold.oppgaver.first { $0.id == oppgaveId }?.navn
    }
}

struct NyOppgaveSkjema: View {
    let lager: Lager, romId: String
    @Environment(\.dismiss) private var dismiss
    @State private var navn = ""
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Navn", text: $navn)
                }
            }
            .navigationTitle("Ny oppgave")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Avbryt") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Lagre") { lagre() }
                        .disabled(navn.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
    private func lagre() {
        let navn = navn.trimmingCharacters(in: .whitespacesAndNewlines)
        lager.nyOppgave(Oppgave(id: UUID().uuidString, romId: romId, navn: navn, intervallDager: 7))
        lager.synkIBaggrunnen()
        dismiss()
    }
}