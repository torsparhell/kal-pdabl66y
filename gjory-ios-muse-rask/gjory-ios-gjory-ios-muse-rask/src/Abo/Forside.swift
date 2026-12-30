import SwiftUI

/// Hele appen. Signaturen kan ikke endres. meg = den som bruker telefonen. Del gjerne sidene i flere filer.
struct Forside: View {
    let lager: Lager, iDag: Dag, meg: Person
    @State private var angreId: String?

    private func gjort(_ oppgave: Oppgave) {
        let g = lager.gjort(oppgave.id, meg, iDag)
        angreId = g.id
        Task { _ = await lager.synk() }
    }
    private func angre() {
        guard let id = angreId else { return }
        lager.angre(id)
        angreId = nil
        Task { _ = await lager.synk() }
    }

    var body: some View {
        TabView {
            NavigationStack {
                List {
                    ForEach(lager.innhold.rom) { rom in
                        NavigationLink(value: rom) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(rom.navn)
                                Text("\(Regler.aaGjore(lager.innhold.oppgaver.filter { $0.romId == rom.id }, iDag: iDag).count) som bør gjøres")
                            }
                        }
                    }
                }
                .navigationTitle("Rom")
            }
            .navigationDestination(for: Rom.self) { rom in
                RomDetalj(rom: rom, lager: lager, iDag: iDag, gjort: gjort)
            }
            .navigationDestination(for: Oppgave.self) { oppgave in
                OppgaveDetalj(oppgave: oppgave, lager: lager, iDag: iDag)
            }
            .tabItem { Label("Rom", systemImage: "house") }

            NavigationStack {
                GjoreView(lager: lager, iDag: iDag, gjort: gjort)
            }
            .navigationDestination(for: Oppgave.self) { oppgave in
                OppgaveDetalj(oppgave: oppgave, lager: lager, iDag: iDag)
            }
            .tabItem { Label("Å gjøre", systemImage: "list.bullet") }

            NavigationStack {
                GraferView(lager: lager, iDag: iDag)
            }
            .tabItem { Label("Grafer", systemImage: "chart.bar") }
        }
        .task { _ = await lager.synk() }
        .overlay(alignment: .bottom) {
            if angreId != nil {
                VStack(spacing: 6) {
                    Text("Gjort")
                    Button("Angre") { angre() }
                        .accessibilityLabel("Angre")
                }
                .padding()
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
                .padding(.bottom, 20)
            }
        }
    }
}

struct Meter: View {
    let oppgave: Oppgave, iDag: Dag
    var body: some View {
        let fraksjon: Double = {
            guard let d = Regler.dagerIgjen(oppgave, iDag: iDag) else { return 1 }
            if d <= 0 { return 0.08 }
            return min(1, Double(d) / Double(max(oppgave.intervallDager, 1)))
        }()
        ZStack(alignment: .leading) {
            Capsule().fill(Color.gray).frame(width: 120, height: 8)
            Capsule().fill(Color.blue).frame(width: max(4, 120 * fraksjon), height: 8)
        }
    }
}

struct OppgaveRad: View {
    let oppgave: Oppgave, iDag: Dag, gjort: (Oppgave) -> Void
    var body: some View {
        HStack(spacing: 12) {
            Button {
                gjort(oppgave)
            } label: {
                Image(systemName: "checkmark.circle")
            }
            .accessibilityLabel("Gjort: \(oppgave.navn)")
            NavigationLink(value: oppgave) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(oppgave.navn)
                    Text(Regler.statusTekst(oppgave, iDag: iDag))
                    Meter(oppgave: oppgave, iDag: iDag)
                }
            }
        }
    }
}

struct RomDetalj: View {
    let rom: Rom, lager: Lager, iDag: Dag, gjort: (Oppgave) -> Void
    @State private var visNyOppgave = false
    var body: some View {
        List {
            ForEach(lager.innhold.oppgaver.filter { $0.romId == rom.id && !$0.slettet }) { oppgave in
                OppgaveRad(oppgave: oppgave, iDag: iDag, gjort: gjort)
            }
        }
        .navigationTitle(rom.navn)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button("Ny oppgave") { visNyOppgave = true }
                    .accessibilityLabel("Ny oppgave")
            }
        }
        .sheet(isPresented: $visNyOppgave) {
            NyOppgaveSkjema(rom: rom, lager: lager)
        }
    }
}

struct NyOppgaveSkjema: View {
    let rom: Rom, lager: Lager
    @Environment(\.dismiss) private var dismiss
    @State private var navn = ""
    var body: some View {
        NavigationStack {
            Form {
                TextField("Navn", text: $navn)
            }
            .navigationTitle("Ny oppgave")
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Avbryt") { dismiss() }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Lagre") {
                        if !navn.isEmpty {
                            lager.nyOppgave(Oppgave(id: UUID().uuidString, romId: rom.id, navn: navn, intervallDager: 7))
                            Task { _ = await lager.synk() }
                        }
                        dismiss()
                    }
                }
            }
        }
    }
}

struct OppgaveDetalj: View {
    let oppgave: Oppgave, lager: Lager, iDag: Dag
    @State private var navn: String
    @State private var intervall: Int
    @State private var innsats: Int
    @State private var hvem: Hvem
    @State private var pauset: Bool

    init(oppgave: Oppgave, lager: Lager, iDag: Dag) {
        self.oppgave = oppgave; self.lager = lager; self.iDag = iDag
        _navn = State(initialValue: oppgave.navn)
        _intervall = State(initialValue: oppgave.intervallDager)
        _innsats = State(initialValue: oppgave.innsats)
        _hvem = State(initialValue: oppgave.hvem)
        _pauset = State(initialValue: oppgave.pauset)
    }

    private func nåværende() -> Oppgave? {
        lager.innhold.oppgaver.first { $0.id == oppgave.id }
    }
    private func send(_ felt: Felt) {
        lager.endreOppgave(oppgave.id, [felt])
        Task { _ = await lager.synk() }
    }

    var body: some View {
        Form {
            Section {
                TextField("Navn", text: $navn)
                    .onChange(of: navn) { ny in
                        if ny != (nåværende()?.navn ?? oppgave.navn) { send(.navn(ny)) }
                    }
            }
            Section {
                HStack {
                    Button("-") { intervall = max(1, intervall - 1) }
                    Text("Intervall: \(intervall) dager")
                    Button("+") { intervall += 1 }
                }
                .onChange(of: intervall) { ny in
                    if ny != (nåværende()?.intervallDager ?? oppgave.intervallDager) { send(.intervallDager(ny)) }
                }
            }
            Section {
                Picker("Innsats", selection: $innsats) {
                    Text("Lett").tag(1)
                    Text("Middels").tag(2)
                    Text("Tung").tag(3)
                }
                .onChange(of: innsats) { ny in
                    if ny != (nåværende()?.innsats ?? oppgave.innsats) { send(.innsats(ny)) }
                }
            }
            Section {
                Picker("Hvem", selection: $hvem) {
                    Text("Begge").tag(Hvem.begge)
                    Text("Annenhver").tag(Hvem.annenhver)
                    Text("Anna").tag(Hvem.anna)
                    Text("Bjørn").tag(Hvem.bjorn)
                }
                .onChange(of: hvem) { ny in
                    if ny != (nåværende()?.hvem ?? oppgave.hvem) { send(.hvem(ny)) }
                }
            }
            Section {
                Toggle("På pause", isOn: $pauset)
                    .onChange(of: pauset) { ny in
                        if ny != (nåværende()?.pauset ?? oppgave.pauset) { send(.pauset(ny)) }
                    }
            }
            Section {
                let sist = lager.innhold.gjort.filter { $0.oppgaveId == oppgave.id }.sorted { $0.dato > $1.dato }.first
                if let sist {
                    Text("Sist gjort: \(sist.dato.description)")
                    Text("av \(sist.person.navn)")
                } else {
                    Text("Sist gjort: Aldri gjort")
                }
            }
        }
        .navigationTitle(oppgave.navn)
    }
}

struct GjoreView: View {
    let lager: Lager, iDag: Dag, gjort: (Oppgave) -> Void
    @State private var valg = 0
    var body: some View {
        VStack {
            Picker("Valg", selection: $valg) {
                Text("Alle").tag(0)
                Text("Anna").tag(1)
                Text("Bjørn").tag(2)
            }
            .pickerStyle(.segmented)
            .padding()
            List {
                ForEach(Regler.aaGjore(lager.innhold.oppgaver, iDag: iDag, bare: valg == 0 ? nil : (valg == 1 ? .anna : .bjorn))) { oppgave in
                    OppgaveRad(oppgave: oppgave, iDag: iDag, gjort: gjort)
                }
            }
        }
        .navigationTitle("Å gjøre")
    }
}

struct GraferView: View {
    let lager: Lager, iDag: Dag
    @State private var aar: Int
    @State private var maaned: Int
    init(lager: Lager, iDag: Dag) {
        self.lager = lager; self.iDag = iDag
        _aar = State(initialValue: iDag.aar)
        _maaned = State(initialValue: iDag.maaned)
    }
    private static let navn: [String] = ["januar", "februar", "mars", "april", "mai", "juni", "juli", "august", "september", "oktober", "november", "desember"]
    private func forrige() {
        if maaned == 1 { maaned = 12; aar -= 1 } else { maaned -= 1 }
    }
    private func neste() {
        if maaned == 12 { maaned = 1; aar += 1 } else { maaned += 1 }
    }
    var body: some View {
        let per = Regler.perDag(lager.innhold.gjort, aar: aar, maaned: maaned)
        let sam = Regler.samlet(lager.innhold.gjort, aar: aar, maaned: maaned)
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Button("Forrige måned") { forrige() }
                        .accessibilityLabel("Forrige måned")
                    Text("\(Self.navn[maaned - 1]) \(aar)")
                    Button("Neste måned") { neste() }
                        .accessibilityLabel("Neste måned")
                }
                Text("Anna \(per.reduce(0) { $0 + $1.anna })")
                Text("Bjørn \(per.reduce(0) { $0 + $1.bjorn })")
                Text("Per dag")
                StabletGraf(data: per)
                Text("Samlet i måneden")
                StabletGraf(data: sam)
            }
            .padding()
        }
        .navigationTitle("\(Self.navn[maaned - 1]) \(aar)")
    }
}

struct StabletGraf: View {
    let data: [DagSum]
    var body: some View {
        let maks = max(data.map { $0.anna + $0.bjorn }.max() ?? 0, 1)
        HStack(alignment: .bottom, spacing: 4) {
            ForEach(data, id: \.dag) { s in
                VStack(spacing: 0) {
                    Rectangle().fill(Color.green).frame(width: 16, height: s.bjorn > 0 ? max(2, 120.0 * Double(s.bjorn) / Double(maks)) : 0)
                    Rectangle().fill(Color.blue).frame(width: 16, height: s.anna > 0 ? max(2, 120.0 * Double(s.anna) / Double(maks)) : 0)
                    Text("\(s.dag)").font(.caption2)
                }
            }
        }
    }
}
