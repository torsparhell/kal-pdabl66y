import SwiftUI

struct RomListe: View {
    let lager: Lager
    let iDag: Dag
    let meg: Person
    var body: some View {
        List {
            ForEach(lager.innhold.rom) { rom in
                NavigationLink(value: rom.id) {
                    HStack {
                        Text(rom.navn)
                        Spacer()
                        let antall = lager.innhold.oppgaver.filter { $0.romId == rom.id && Regler.dagerIgjen($0, iDag: iDag) != nil && Regler.dagerIgjen($0, iDag: iDag)! <= 0 }.count
                        Text(verbatim: "\(String(antall)) bør gjøres")
                    }
                }
            }
        }
        .navigationTitle("Rom")
        .navigationDestination(for: String.self) { romId in
            if let rom = lager.innhold.rom.first(where: { $0.id == romId }) {
                RomDetalj(lager: lager, iDag: iDag, meg: meg, rom: rom)
            }
        }
    }
}

struct RomDetalj: View {
    let lager: Lager
    let iDag: Dag
    let meg: Person
    let rom: Rom
    @State var visNy: Bool = false
    @State var sisteGjort: String?

    var body: some View {
        List {
            ForEach(lager.innhold.oppgaver.filter { $0.romId == rom.id && !$0.slettet }.sorted { a, b in
                let da = Regler.dagerIgjen(a, iDag: iDag) ?? 9999
                let db = Regler.dagerIgjen(b, iDag: iDag) ?? 9999
                if da != db { return da < db }
                return a.navn.localizedCompare(b.navn) == .orderedAscending
            }) { oppgave in
                Oppgaverad(oppgave: oppgave, lager: lager, iDag: iDag, meg: meg) {
                    let g = lager.gjort(oppgave.id, meg, iDag)
                    sisteGjort = g.id
                    synkEtter(lager)
                }
            }
        }
        .navigationTitle(rom.navn)

        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { visNy = true } label: {
                    Label("Ny oppgave", systemImage: "plus")
                }
                .accessibilityLabel("Ny oppgave")
            }
        }
        .sheet(isPresented: $visNy) {
            NyOppgave(lager: lager, romId: rom.id)
        }
        .overlay(alignment: .bottom) {
            if let id = sisteGjort {
                AngreBoble(id: id, lager: lager) { sisteGjort = nil }
            }
        }
        .task(id: sisteGjort) {
            guard let id = sisteGjort else { return }
            try? await Task.sleep(for: .seconds(5))
            if sisteGjort == id { sisteGjort = nil }
        }
    }
}
