import SwiftUI

struct Forside: View {
    let lager: Lager, iDag: Dag, meg: Person
    var body: some View {
        TabView {
            Tab("Rom", systemImage: "house") { RomListe(lager: lager, iDag: iDag, meg: meg) }
            Tab("Å gjøre", systemImage: "checkmark.circle") { AGjoreView(lager: lager, iDag: iDag, meg: meg) }
            Tab("Grafer", systemImage: "chart.bar") { GraferView(lager: lager, iDag: iDag) }
        }
        .task { await lager.synk() }
    }
}

struct RomListe: View {
    let lager: Lager, iDag: Dag, meg: Person
    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(lager.innhold.rom) { rom in
                        NavigationLink(destination: RomDetalj(lager: lager, romId: rom.id, iDag: iDag, meg: meg)) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(rom.navn).foregroundStyle(.primary)
                                Text(String(Regler.aaGjore(lager.innhold.oppgaver.filter { $0.romId == rom.id }, iDag: iDag).count) + " bør gjøres").foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Rom")
            .refreshable { await lager.synk() }
        }
    }
}

struct RomDetalj: View {
    let lager: Lager, romId: String, iDag: Dag, meg: Person
    @State var showNy = false
    @State var angreId: String?
    var rom: Rom? { lager.innhold.rom.first { $0.id == romId } }
    var body: some View {
        let oppgaver = sorterOppgaver(lager.innhold.oppgaver.filter { $0.romId == romId && !$0.slettet }, iDag: iDag)
        List {
            Section {
                ForEach(oppgaver) { o in
                    OppgaveRad(oppgave: o, lager: lager, iDag: iDag, meg: meg) { angreId = $0 }
                }
            }
        }
        .navigationTitle(rom?.navn ?? "")
        .refreshable { await lager.synk() }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { showNy = true } label: { Label("Ny oppgave", systemImage: "plus") }.accessibilityLabel("Ny oppgave")
            }
        }
        .sheet(isPresented: $showNy) { NyOppgaveSheet(lager: lager, romId: romId) }
        .overlay(alignment: .bottom) {
            if let id = angreId { AngreBoble(lager: lager, gjortId: id) { angreId = nil } }
        }
        .task(id: angreId) {
            if let id = angreId {
                try? await Task.sleep(for: .seconds(5))
                if angreId == id { angreId = nil }
            }
        }
    }
}

struct AGjoreView: View {
    let lager: Lager, iDag: Dag, meg: Person
    @State var valg = "Alle"
    @State var angreId: String?
    var bare: Person? { valg == "Anna" ? .anna : valg == "Bjørn" ? .bjorn : nil }
    var body: some View {
        NavigationStack {
            List {
                Section {
                    Picker("Vis", selection: $valg) {
                        Text("Alle").tag("Alle")
                        Text("Anna").tag("Anna")
                        Text("Bjørn").tag("Bjørn")
                    }
                    .pickerStyle(.segmented)
                }
                Section {
                    let liste = Regler.aaGjore(lager.innhold.oppgaver, iDag: iDag, bare: bare)
                    if liste.isEmpty {
                        VStack(spacing: 4) {
                            Text("Ingen oppgaver").foregroundStyle(.primary)
                            Text("Alt er gjort for nå.").foregroundStyle(.secondary)
                        }
                    } else {
                        ForEach(liste) { o in
                            OppgaveRad(oppgave: o, lager: lager, iDag: iDag, meg: meg) { angreId = $0 }
                        }
                    }
                }
            }
            .navigationTitle("Å gjøre")
            .refreshable { await lager.synk() }
            .overlay(alignment: .bottom) {
                if let id = angreId { AngreBoble(lager: lager, gjortId: id) { angreId = nil } }
            }
            .task(id: angreId) {
                if let id = angreId {
                    try? await Task.sleep(for: .seconds(5))
                    if angreId == id { angreId = nil }
                }
            }
        }
    }
}
