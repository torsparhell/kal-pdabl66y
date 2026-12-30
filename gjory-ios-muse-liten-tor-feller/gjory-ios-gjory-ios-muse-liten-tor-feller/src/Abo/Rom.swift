import SwiftUI

struct RomListe: View {
    let lager: Lager
    let iDag: Dag
    let meg: Person

    var body: some View {
        List {
            ForEach(lager.innhold.rom) { rom in
                NavigationLink(destination: RomOppgaver(lager: lager, iDag: iDag, meg: meg, rom: rom)) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(rom.navn)
                            .foregroundStyle(.primary)
                        let antall = lager.innhold.oppgaver.filter { $0.romId == rom.id && (Regler.dagerIgjen($0, iDag: iDag) ?? 1) <= 0 }.count
                        Text(String(antall) + " bør gjøres")
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .navigationTitle("Rom")
        .refreshable {
            await lager.synk()
        }
    }
}

struct RomOppgaver: View {
    let lager: Lager
    let iDag: Dag
    let meg: Person
    let rom: Rom
    @State private var visNy = false
    @State private var angreId: String? = nil

    var body: some View {
        List {
            ForEach(lager.innhold.oppgaver.filter { $0.romId == rom.id && !$0.slettet }) { o in
                OppgaveRad(lager: lager, iDag: iDag, oppgave: o) { oppgave in
                    let g = lager.gjort(oppgave.id, meg, iDag)
                    angreId = g.id
                    synkEtter(lager)
                }
            }
        }
        .navigationTitle(rom.navn)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    visNy = true
                } label: {
                    Label("Ny oppgave", systemImage: "plus")
                }
                .accessibilityLabel("Ny oppgave")
            }
        }
        .sheet(isPresented: $visNy) {
            NyOppgaveForm(lager: lager, romId: rom.id)
        }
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

struct NyOppgaveForm: View {
    let lager: Lager
    let romId: String
    @State private var navn = ""
    @Environment(\.dismiss) private var lukk

    var body: some View {
        Form {
            TextField("Navn", text: $navn)
        }
        .navigationTitle("Ny oppgave")
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Lagre") {
                    let t = navn.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !t.isEmpty {
                        lager.nyOppgave(Oppgave(id: UUID().uuidString, romId: romId, navn: t, intervallDager: 7))
                        synkEtter(lager)
                    }
                    lukk()
                }
            }
            ToolbarItem(placement: .cancellationAction) {
                Button("Avbryt") {
                    lukk()
                }
            }
        }
    }
}
