import SwiftUI
import Charts

let maanedNavn: [String] = ["januar", "februar", "mars", "april", "mai", "juni", "juli", "august", "september", "oktober", "november", "desember"]

func datoTekst(_ d: Dag) -> String { "\(d.dag). \(maanedNavn[d.maaned - 1]) \(String(d.aar))" }
func maanedTekst(_ aar: Int, _ maaned: Int) -> String { "\(maanedNavn[maaned - 1]) \(String(aar))" }

struct Maaler: View {
    let fraksjon: Double
    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.gray.opacity(0.3))
                Capsule().fill(Color.accentColor).frame(width: max(0, geo.size.width * fraksjon))
            }
        }
        .frame(height: 8)
    }
}

struct OppgaveRad: View {
    let oppgave: Oppgave, lager: Lager, iDag: Dag, onGjort: (Oppgave) -> Void
    var fraksjon: Double {
        guard let d = Regler.dagerIgjen(oppgave, iDag: iDag), oppgave.intervallDager > 0 else { return 0 }
        return max(0, min(1, Double(d + 1) / Double(oppgave.intervallDager + 1)))
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                NavigationLink {
                    OppgaveDetalj(oppgave: oppgave, lager: lager, iDag: iDag)
                } label: {
                    VStack(alignment: .leading) {
                        Text(oppgave.navn).foregroundStyle(.primary)
                        Text(Regler.statusTekst(oppgave, iDag: iDag)).foregroundStyle(.secondary)
                    }
                }
                .buttonStyle(.plain)
                Spacer()
                Button { onGjort(oppgave) } label: {
                    Label("Gjort", systemImage: "checkmark")
                }
                .buttonStyle(.borderless)
                .foregroundStyle(.primary)
                .accessibilityLabel("Gjort: \(oppgave.navn)")
            }
            Maaler(fraksjon: fraksjon)
        }
    }
}

/// Hele appen. Signaturen kan ikke endres. meg = den som bruker telefonen. Del gjerne sidene i flere filer.
struct Forside: View {
    let lager: Lager, iDag: Dag, meg: Person
    @State private var angreId: String?
    var body: some View {
        TabView {
            Tab("Rom", systemImage: "house") {
                NavigationStack {
                    RomListe(lager: lager, iDag: iDag, onGjort: markGjort)
                }
            }
            Tab("Å gjøre", systemImage: "list.bullet") {
                NavigationStack {
                    AaGjore(lager: lager, iDag: iDag, onGjort: markGjort)
                }
            }
            Tab("Grafer", systemImage: "chart.bar") {
                NavigationStack {
                    Grafer(lager: lager, iDag: iDag)
                }
            }
        }
        .task { _ = await lager.synk() }
        .task(id: angreId) {
            if angreId != nil {
                try? await Task.sleep(for: .seconds(6))
                angreId = nil
            }
        }
        .overlay(alignment: .bottom) {
            if angreId != nil {
                HStack(spacing: 16) {
                    Text("Gjort")
                    Button("Angre") {
                        let id = angreId
                        angreId = nil
                        if let id { lager.angre(id); Task { _ = await lager.synk() } }
                    }
                    .buttonStyle(.borderedProminent)
                }
                .padding(12)
                .background(.regularMaterial)
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .padding(.bottom, 70)
            }
        }
    }
    private func markGjort(_ oppgave: Oppgave) {
        let g = lager.gjort(oppgave.id, meg, iDag)
        angreId = g.id
        Task { _ = await lager.synk() }
    }
}

struct RomListe: View {
    let lager: Lager, iDag: Dag, onGjort: (Oppgave) -> Void
    var body: some View {
        List {
            ForEach(lager.innhold.rom) { rom in
                NavigationLink(value: rom) {
                    HStack {
                        Text(rom.navn)
                        Spacer()
                        Text(verbatim: "\(Regler.aaGjore(lager.innhold.oppgaver, iDag: iDag).filter { $0.romId == rom.id }.count) å gjøre")
                            .foregroundStyle(.secondary)
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .navigationTitle("Rom")
        .refreshable { await lager.synk() }
        .navigationDestination(for: Rom.self) { rom in
            RomDetalj(rom: rom, lager: lager, iDag: iDag, onGjort: onGjort)
        }
    }
}

struct RomDetalj: View {
    let rom: Rom, lager: Lager, iDag: Dag, onGjort: (Oppgave) -> Void
    @State private var visNyOppgave = false
    var oppgaver: [Oppgave] {
        lager.innhold.oppgaver.filter { $0.romId == rom.id && !$0.slettet }.sorted { a, b in
            let fa = Regler.forfall(a, iDag: iDag) ?? Dag(9999, 1, 1)
            let fb = Regler.forfall(b, iDag: iDag) ?? Dag(9999, 1, 1)
            if fa != fb { return fa < fb }
            return a.navn < b.navn
        }
    }
    var body: some View {
        List {
            ForEach(oppgaver) { oppgave in
                OppgaveRad(oppgave: oppgave, lager: lager, iDag: iDag, onGjort: onGjort)
            }
        }
        .navigationTitle(rom.navn)
        .refreshable { await lager.synk() }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { visNyOppgave = true } label: {
                    Label("Ny oppgave", systemImage: "plus")
                }
                .buttonStyle(.borderedProminent)
                .accessibilityLabel("Ny oppgave")
            }
        }
        .sheet(isPresented: $visNyOppgave) {
            NavigationStack {
                NyOppgaveForm(rom: rom, lager: lager)
            }
        }
    }
}

struct NyOppgaveForm: View {
    let rom: Rom, lager: Lager
    @Environment(\.dismiss) private var dismiss
    @State private var navn = ""
    var body: some View {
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
                    if !t.isEmpty {
                        lager.nyOppgave(Oppgave(id: UUID().uuidString, romId: rom.id, navn: t, intervallDager: 7))
                        dismiss()
                        Task { _ = await lager.synk() }
                    }
                }
            }
            ToolbarItem(placement: .cancellationAction) {
                Button("Avbryt") { dismiss() }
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
    private func lagre(_ felt: Felt) {
        lager.endreOppgave(oppgave.id, [felt])
        Task { _ = await lager.synk() }
    }
    var sist: Gjort? {
        lager.innhold.gjort.filter { $0.oppgaveId == oppgave.id }.sorted { $0.dato > $1.dato }.first
    }
    var body: some View {
        Form {
            Section {
                if let s = sist {
                    Text(verbatim: "Sist gjort \(datoTekst(s.dato)) av \(s.person.navn)")
                } else {
                    Text("Aldri gjort")
                }
            }
            Section("Oppgave") {
                TextField("Navn", text: $navn).onChange(of: navn) { lagre(.navn($0)) }
                HStack {
                    Stepper(onIncrement: { intervall = min(365, intervall + 1) }, onDecrement: { intervall = max(1, intervall - 1) }) {
                        Text(verbatim: "\(intervall) dager")
                    }
                }
                .onChange(of: intervall) { lagre(.intervallDager($0)) }
                Picker("Innsats", selection: $innsats) {
                    Text("Lett").tag(1)
                    Text("Middels").tag(2)
                    Text("Tung").tag(3)
                }
                .pickerStyle(.segmented)
                .onChange(of: innsats) { lagre(.innsats($0)) }
                Picker("Hvem", selection: $hvem) {
                    Text("Begge").tag(Hvem.begge)
                    Text("Annenhver").tag(Hvem.annenhver)
                    Text("Anna").tag(Hvem.anna)
                    Text("Bjørn").tag(Hvem.bjorn)
                }
                .onChange(of: hvem) { lagre(.hvem($0)) }
                Toggle("Pause", isOn: $pauset).onChange(of: pauset) { lagre(.pauset($0)) }
            }
        }
        .navigationTitle(oppgave.navn)
    }
}

enum AaGjoreValg: Hashable { case alle, anna, bjorn }

struct AaGjore: View {
    let lager: Lager, iDag: Dag, onGjort: (Oppgave) -> Void
    @State private var valg: AaGjoreValg = .alle
    var body: some View {
        List {
            Section {
                Picker("Vis", selection: $valg) {
                    Text("Alle").tag(AaGjoreValg.alle)
                    Text("Anna").tag(AaGjoreValg.anna)
                    Text("Bjørn").tag(AaGjoreValg.bjorn)
                }
                .pickerStyle(.segmented)
            }
            Section {
                ForEach(Regler.aaGjore(lager.innhold.oppgaver, iDag: iDag, bare: valg == .alle ? nil : (valg == .anna ? .anna : .bjorn))) { oppgave in
                    OppgaveRad(oppgave: oppgave, lager: lager, iDag: iDag, onGjort: onGjort)
                }
            }
        }
        .navigationTitle("Å gjøre")
        .refreshable { await lager.synk() }
    }
}

struct Punkt: Identifiable, Hashable { let id: Int; let dag: Int; let person: String; let antall: Int }

struct Grafer: View {
    let lager: Lager, iDag: Dag
    @State private var aar: Int
    @State private var maaned: Int
    init(lager: Lager, iDag: Dag) {
        self.lager = lager; self.iDag = iDag
        _aar = State(initialValue: iDag.aar)
        _maaned = State(initialValue: iDag.maaned)
    }
    var perDag: [DagSum] { Regler.perDag(lager.innhold.gjort, aar: aar, maaned: maaned) }
    var samlet: [DagSum] { Regler.samlet(lager.innhold.gjort, aar: aar, maaned: maaned) }
    func punkter(_ data: [DagSum]) -> [Punkt] {
        var r: [Punkt] = []; var id = 0
        for d in data {
            r.append(Punkt(id: id, dag: d.dag, person: "Anna", antall: d.anna)); id += 1
            r.append(Punkt(id: id, dag: d.dag, person: "Bjørn", antall: d.bjorn)); id += 1
        }
        return r
    }
    func graf(_ data: [DagSum]) -> some View {
        Chart {
            ForEach(punkter(data)) { p in
                BarMark(x: .value("Dag", p.dag), y: .value("Antall", p.antall))
                    .position(by: .value("Person", p.person))
                    .foregroundStyle(p.person == "Anna" ? Color.blue : Color.green)
            }
        }
        .chartXAxis { AxisMarks(values: (1...data.count).filter { $0 % 7 == 1 }) }
        .frame(height: 220)
    }
    var body: some View {
        List {
            Section {
                Text(verbatim: "Anna \(String(perDag.reduce(0) { $0 + $1.anna }))")
                Text(verbatim: "Bjørn \(String(perDag.reduce(0) { $0 + $1.bjorn }))")
            }
            Section("Per dag") { graf(perDag) }
            Section("Samlet i måneden") { graf(samlet) }
        }
        .navigationTitle(maanedTekst(aar, maaned))
        .refreshable { await lager.synk() }
        .toolbar {
            ToolbarItem(placement: .navigationBarLeading) {
                Button { if maaned == 1 { aar -= 1; maaned = 12 } else { maaned -= 1 } } label: {
                    Label("Forrige måned", systemImage: "chevron.left")
                }
                .accessibilityLabel("Forrige måned")
            }
            ToolbarItem(placement: .navigationBarTrailing) {
                Button { if maaned == 12 { aar += 1; maaned = 1 } else { maaned += 1 } } label: {
                    Label("Neste måned", systemImage: "chevron.right")
                }
                .accessibilityLabel("Neste måned")
            }
        }
    }
}
