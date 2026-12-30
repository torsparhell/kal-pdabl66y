import SwiftUI

private enum Fan: Hashable { case rom, aaGjore, grafer }
private enum Valg: Hashable { case alle, anna, bjorn }

private let maanedNavn = ["januar", "februar", "mars", "april", "mai", "juni", "juli", "august", "september", "oktober", "november", "desember"]

private func datoTekst(_ d: Dag) -> String { "\(String(d.dag)). \(maanedNavn[d.maaned - 1]) \(String(d.aar))" }

struct Forside: View {
    let lager: Lager, iDag: Dag, meg: Person
    @State private var fan: Fan = .rom
    @State private var angreGjort: Gjort?

    var body: some View {
        TabView(selection: $fan) {
            Tab("Rom", systemImage: "house", value: Fan.rom) {
                NavigationStack {
                    RomListe(lager: lager, iDag: iDag, onGjort: markGjort)
                }
            }
            Tab("Å gjøre", systemImage: "checkmark.circle", value: Fan.aaGjore) {
                NavigationStack {
                    AaGjoreListe(lager: lager, iDag: iDag, onGjort: markGjort)
                }
            }
            Tab("Grafer", systemImage: "chart.bar", value: Fan.grafer) {
                NavigationStack {
                    GraferSide(lager: lager, iDag: iDag)
                }
            }
        }
        .task { await lager.synk() }
        .overlay(alignment: .bottom) {
            if let g = angreGjort {
                let navn = lager.innhold.oppgaver.first(where: { $0.id == g.oppgaveId })?.navn ?? ""
                HStack(spacing: 12) {
                    Text(verbatim: "Gjort: \(navn)")
                    Button("Angre") {
                        lager.angre(g.id)
                        angreGjort = nil
                        Task { await lager.synk() }
                    }
                    .buttonStyle(.borderedProminent)
                    .accessibilityIdentifier("Angre")
                }
                .padding(12)
                .background(Color(.systemBackground), in: Capsule())
                .padding(.bottom, 20)
                .padding(.horizontal, 16)
            }
        }
        .task(id: angreGjort?.id) {
            guard let id = angreGjort?.id else { return }
            try? await Task.sleep(for: .seconds(5))
            if angreGjort?.id == id { angreGjort = nil }
        }
    }

    private func markGjort(_ oppgave: Oppgave) {
        let g = lager.gjort(oppgave.id, meg, iDag)
        angreGjort = g
        Task { await lager.synk() }
    }
}

private struct Maaler: View {
    let oppgave: Oppgave, iDag: Dag
    var body: some View {
        let n = Regler.dagerIgjen(oppgave, iDag: iDag) ?? 0
        let frakt = oppgave.intervallDager > 0 ? min(1, max(0, Double(n) / Double(oppgave.intervallDager))) : 0
        ZStack(alignment: .leading) {
            Capsule().fill(Color(.systemGray5)).frame(width: 140, height: 6)
            Capsule().fill(Color.accentColor).frame(width: max(0, 140 * frakt), height: 6)
        }
        .accessibilityHidden(true)
    }
}

private struct OppgaveRad: View {
    let lager: Lager, oppgave: Oppgave, iDag: Dag, onGjort: (Oppgave) -> Void
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            NavigationLink(destination: OppgaveDetalj(oppgave: oppgave, lager: lager, iDag: iDag)) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(oppgave.navn).foregroundStyle(.primary)
                    Text(Regler.statusTekst(oppgave, iDag: iDag)).foregroundStyle(.secondary)
                    Maaler(oppgave: oppgave, iDag: iDag)
                }
            }
            Button {
                onGjort(oppgave)
            } label: {
                Label("Gjort", systemImage: "checkmark.circle")
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Gjort: \(oppgave.navn)")
            .accessibilityIdentifier("Gjort: \(oppgave.navn)")
        }
    }
}

private struct RomListe: View {
    let lager: Lager, iDag: Dag, onGjort: (Oppgave) -> Void
    var body: some View {
        List {
            ForEach(lager.innhold.rom) { rom in
                let antall = Regler.aaGjore(lager.innhold.oppgaver.filter { $0.romId == rom.id }, iDag: iDag).count
                NavigationLink(destination: RomDetalj(rom: rom, lager: lager, iDag: iDag, onGjort: onGjort)) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(rom.navn).foregroundStyle(.primary)
                        Text(verbatim: "\(String(antall)) oppgaver å gjøre").foregroundStyle(.secondary)
                    }
                }
            }
        }
        .navigationTitle("Rom")
        .refreshable { await lager.synk() }
    }
}

private struct RomDetalj: View {
    let rom: Rom, lager: Lager, iDag: Dag, onGjort: (Oppgave) -> Void
    @State private var visNy = false
    var body: some View {
        List {
            ForEach(lager.innhold.oppgaver.filter { $0.romId == rom.id }) { oppgave in
                OppgaveRad(lager: lager, oppgave: oppgave, iDag: iDag, onGjort: onGjort)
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
                .accessibilityIdentifier("Ny oppgave")
            }
        }
        .refreshable { await lager.synk() }
        .sheet(isPresented: $visNy) {
            NyOppgaveSkjema(romId: rom.id, lager: lager)
        }
    }
}

private struct NyOppgaveSkjema: View {
    let romId: String, lager: Lager
    @State private var navn = ""
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Navn", text: $navn)
                }
            }
            .navigationTitle("Ny oppgave")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Lagre") {
                        let t = navn.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !t.isEmpty else { return }
                        lager.nyOppgave(Oppgave(id: UUID().uuidString, romId: romId, navn: t, intervallDager: 7))
                        dismiss()
                        Task { await lager.synk() }
                    }
                    .accessibilityIdentifier("Lagre")
                }
                ToolbarItem(placement: .cancellationAction) {
                    Button("Avbryt") { dismiss() }
                    .accessibilityIdentifier("Avbryt")
                }
            }
        }
    }
}

private struct OppgaveDetalj: View {
    let lager: Lager, iDag: Dag
    let oppgaveId: String
    @State private var navn: String
    @State private var intervall: Int
    @State private var innsats: Int
    @State private var hvem: Hvem
    @State private var pauset: Bool
    init(oppgave: Oppgave, lager: Lager, iDag: Dag) {
        self.oppgaveId = oppgave.id
        self.lager = lager
        self.iDag = iDag
        _navn = State(initialValue: oppgave.navn)
        _intervall = State(initialValue: oppgave.intervallDager)
        _innsats = State(initialValue: oppgave.innsats)
        _hvem = State(initialValue: oppgave.hvem)
        _pauset = State(initialValue: oppgave.pauset)
    }
    private func endre(_ felt: [Felt]) {
        lager.endreOppgave(oppgaveId, felt)
        Task { await lager.synk() }
    }
    var body: some View {
        let gjortListe = lager.innhold.gjort.filter { $0.oppgaveId == oppgaveId }
        let sist = gjortListe.max(by: { $0.dato < $1.dato })
        let romNavn = lager.innhold.rom.first(where: { $0.id == lager.innhold.oppgaver.first(where: { $0.id == oppgaveId })?.romId })?.navn ?? ""
        Form {
            Section {
                TextField("Navn", text: $navn).onChange(of: navn) { ny in endre([.navn(ny)]) }
            }
            Section("Intervall") {
                Stepper(value: $intervall, in: 1...365) {
                    Text(verbatim: "\(String(intervall)) dager")
                }
                .onChange(of: intervall) { ny in endre([.intervallDager(ny)]) }
            }
            Section("Innsats") {
                Picker("Innsats", selection: $innsats) {
                    Text("Lett").tag(1)
                    Text("Middels").tag(2)
                    Text("Tung").tag(3)
                }
                .pickerStyle(.segmented)
                .onChange(of: innsats) { ny in endre([.innsats(ny)]) }
            }
            Section("Hvem") {
                Picker("Hvem", selection: $hvem) {
                    Text("Anna").tag(Hvem.anna)
                    Text("Bjørn").tag(Hvem.bjorn)
                    Text("Begge").tag(Hvem.begge)
                    Text("Annen hver").tag(Hvem.annenhver)
                }
                .onChange(of: hvem) { ny in endre([.hvem(ny)]) }
            }
            Section {
                Toggle("På pause", isOn: $pauset).onChange(of: pauset) { ny in endre([.pauset(ny)]) }
            }
            Section("Sist gjort") {
                if let s = sist {
                    Text(verbatim: "\(datoTekst(s.dato)) av \(s.person.navn)")
                } else {
                    Text("Aldri gjort")
                }
                if !romNavn.isEmpty { Text(verbatim: "Rom: \(romNavn)") }
            }
        }
        .navigationTitle(navn)
    }
}

private struct AaGjoreListe: View {
    let lager: Lager, iDag: Dag, onGjort: (Oppgave) -> Void
    @State private var valg: Valg = .alle
    var body: some View {
        let bare: Person? = valg == .alle ? nil : (valg == .anna ? .anna : .bjorn)
        List {
            Section {
                Picker("Vis", selection: $valg) {
                    Text("Alle").tag(Valg.alle)
                    Text("Anna").tag(Valg.anna)
                    Text("Bjørn").tag(Valg.bjorn)
                }
                .pickerStyle(.segmented)
            }
            ForEach(Regler.aaGjore(lager.innhold.oppgaver, iDag: iDag, bare: bare)) { oppgave in
                OppgaveRad(lager: lager, oppgave: oppgave, iDag: iDag, onGjort: onGjort)
            }
        }
        .navigationTitle("Å gjøre")
        .refreshable { await lager.synk() }
    }
}

private struct DagGraf: View {
    let sums: [DagSum]
    var body: some View {
        GeometryReader { geo in
            let maks = sums.map { $0.anna + $0.bjorn }.max() ?? 0
            let kol = sums.isEmpty ? 0 : max(4, (geo.size.width - Double(sums.count - 1)) / Double(sums.count))
            HStack(alignment: .bottom, spacing: 1) {
                ForEach(sums, id: \.dag) { s in
                    VStack(alignment: .center, spacing: 0) {
                        if s.bjorn > 0 && maks > 0 {
                            Rectangle().fill(Color.gray).frame(width: kol, height: Double(s.bjorn) / Double(maks) * 160)
                        }
                        if s.anna > 0 && maks > 0 {
                            Rectangle().fill(Color.accentColor).frame(width: kol, height: Double(s.anna) / Double(maks) * 160)
                        }
                    }
                }
            }
        }
        .frame(height: 170)
    }
}

private struct GraferSide: View {
    let lager: Lager
    @State private var aar: Int
    @State private var maaned: Int
    init(lager: Lager, iDag: Dag) {
        self.lager = lager
        _aar = State(initialValue: iDag.aar)
        _maaned = State(initialValue: iDag.maaned)
    }
    private func flytt(_ d: Int) {
        var m = maaned + d, a = aar
        if m < 1 { m = 12; a -= 1 } else if m > 12 { m = 1; a += 1 }
        aar = a; maaned = m
    }
    var body: some View {
        let per = Regler.perDag(lager.innhold.gjort, aar: aar, maaned: maaned)
        let sam = Regler.samlet(lager.innhold.gjort, aar: aar, maaned: maaned)
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 12) {
                    Button("Forrige måned") { flytt(-1) }
                        .accessibilityIdentifier("Forrige måned")
                    Text(verbatim: "\(maanedNavn[maaned - 1]) \(String(aar))")
                        .font(.title2)
                    Button("Neste måned") { flytt(1) }
                        .accessibilityIdentifier("Neste måned")
                }
                HStack(spacing: 16) {
                    Text(verbatim: "Anna \(String(per.reduce(0) { $0 + $1.anna }))")
                    Text(verbatim: "Bjørn \(String(per.reduce(0) { $0 + $1.bjorn }))")
                }
                Text("Per dag")
                DagGraf(sums: per)
                Text("Samlet i måneden")
                DagGraf(sums: sam)
            }
            .padding(16)
        }
        .navigationTitle("Grafer")
    }
}
