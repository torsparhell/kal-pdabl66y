import SwiftUI

/// Lista over rom. Trykk på eit rom for å sjå oppgavene i det.
struct RomSide: View {
    let lager: Lager, iDag: Dag, meg: Person
    let gjor: (Oppgave) -> Void

    var body: some View {
        NavigationStack {
            List {
                ForEach(lager.innhold.rom) { r in
                    NavigationLink(value: Route.rom(r.id)) {
                        HStack {
                            Text(verbatim: r.navn)
                            Spacer()
                            Text(verbatim: String(lager.innhold.oppgaver.filter { $0.romId == r.id && !$0.slettet }.count))
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .navigationTitle("Rom")
            .refreshable { _ = await lager.synk() }
            .navigationDestination(for: Route.self) { route in
                switch route {
                case .rom(let id):
                    RomDetalj(romId: id, lager: lager, iDag: iDag, meg: meg, gjor: gjor)
                case .oppgave(let id):
                    OppgaveDetalj(oppgaveId: id, lager: lager, iDag: iDag, meg: meg)
                }
            }
        }
    }
}

/// Oppgavene i eit rom, sorterte etter kor snart dei er due.
struct RomDetalj: View {
    let romId: String
    let lager: Lager, iDag: Dag, meg: Person
    let gjor: (Oppgave) -> Void
    @State private var visNy = false

    private var rom: Rom? { lager.innhold.rom.first { $0.id == romId } }

    private var oppgaver: [Oppgave] {
        lager.innhold.oppgaver
            .filter { $0.romId == romId && !$0.slettet }
            .sorted { a, b in
                let da = Regler.dagerIgjen(a, iDag: iDag) ?? Int.max
                let db = Regler.dagerIgjen(b, iDag: iDag) ?? Int.max
                if da != db { return da < db }
                return Regler.norskEnn(a.navn, b.navn)
            }
    }

    var body: some View {
        List {
            ForEach(oppgaver) { o in
                OppgaveRad(o: o, iDag: iDag, gjor: gjor)
            }
        }
        .navigationTitle(rom?.navn ?? "Rom")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { visNy = true } label: {
                    Label("Ny oppgave", systemImage: "plus")
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .sheet(isPresented: $visNy) {
            if let rom {
                NyOppgaveSheet(rom: rom, lager: lager)
            }
        }
    }
}

/// Skjema for å oppretta ei ny oppgave i eit rom.
struct NyOppgaveSheet: View {
    let rom: Rom
    let lager: Lager
    @Environment(\.dismiss) private var dismiss
    @State private var navn = ""

    var body: some View {
        NavigationStack {
            Form {
                TextField("Navn", text: $navn)
            }
            .navigationTitle("Ny oppgave")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Avbryt") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Lagre") {
                        lager.nyOppgave(Oppgave(id: UUID().uuidString, romId: rom.id, navn: navn, intervallDager: 7))
                        dismiss()
                    }
                    .disabled(navn.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }
}