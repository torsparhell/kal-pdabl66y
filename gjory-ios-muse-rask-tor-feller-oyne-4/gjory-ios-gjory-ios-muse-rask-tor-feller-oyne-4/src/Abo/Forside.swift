import SwiftUI
import Charts

/// Hele appen. Signaturen kan ikke endres. meg = den som bruker telefonen. Del gjerne sidene i flere filer.
struct Forside: View {
    let lager: Lager, iDag: Dag, meg: Person
    var body: some View {
        TabView {
            Tab("Rom", systemImage: "house") { NavigationStack { RomListe(lager: lager, iDag: iDag, meg: meg) } }
            Tab("Å gjøre", systemImage: "list.bullet") { NavigationStack { AaGjore(lager: lager, iDag: iDag, meg: meg) } }
            Tab("Grafer", systemImage: "chart.bar") { NavigationStack { Grafer(lager: lager, iDag: iDag) } }
        }
        .environment(\.locale, Locale(identifier: "nb_NO"))
        .task { await lager.synk() }
    }
}

let maanderNavn = ["januar", "februar", "mars", "april", "mai", "juni", "juli", "august", "september", "oktober", "november", "desember"]

func norskDato(_ d: Dag) -> String { "\(d.dag). \(maanderNavn[d.maaned - 1]) \(d.aar)" }

func meterFraksjon(_ o: Oppgave, iDag: Dag) -> Double {
    guard let d = Regler.dagerIgjen(o, iDag: iDag), o.intervallDager > 0 else { return 0 }
    return min(1, max(0, Double(d) / Double(o.intervallDager)))
}

struct OppgaveRad: View {
    let oppgave: Oppgave, lager: Lager, iDag: Dag, meg: Person
    let onGjort: (Gjort) -> Void
    var body: some View {
        HStack(spacing: 12) {
            NavigationLink(destination: OppgaveDetalj(lager: lager, oppgaveId: oppgave.id)) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(oppgave.navn).foregroundStyle(.primary)
                    Text(Regler.statusTekst(oppgave, iDag: iDag)).foregroundStyle(.secondary)
                    ProgressView(value: meterFraksjon(oppgave, iDag: iDag))
                }
            }
            Button {
                let g = lager.gjort(oppgave.id, meg, iDag)
                onGjort(g)
            } label: {
                Label("Gjort", systemImage: "checkmark")
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Gjort: \(oppgave.navn)")
        }
    }
}

struct AngreBoble: View {
    let angreId: String?
    let onAngre: () -> Void
    var body: some View {
        if let _ = angreId {
            HStack(spacing: 12) {
                Text("Gjort")
                Button("Angre", action: onAngre).buttonStyle(.borderedProminent)
            }
            .padding(12)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
            .padding(.bottom, 16)
        }
    }
}

struct RomListe: View {
    let lager: Lager, iDag: Dag, meg: Person
    var body: some View {
        List {
            ForEach(lager.innhold.rom) { rom in
                let antall = Regler.aaGjore(lager.innhold.oppgaver, iDag: iDag).filter { $0.romId == rom.id }.count
                NavigationLink(destination: RomDetalj(lager: lager, romId: rom.id, iDag: iDag, meg: meg)) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(rom.navn).foregroundStyle(.primary)
                        Text(verbatim: antall == 1 ? "1 oppgave å gjøre" : "\(antall) oppgaver å gjøre").foregroundStyle(.secondary)
                    }
                }
            }
        }
        .navigationTitle("Rom")
        .refreshable { await lager.synk() }
    }
}

struct RomDetalj: View {
    let lager: Lager, romId: String, iDag: Dag, meg: Person
    @State private var visNy = false
    @State private var angreId: String? = nil
    var rom: Rom? { lager.innhold.rom.first { $0.id == romId } }
    var oppgaver: [Oppgave] { lager.innhold.oppgaver.filter { $0.romId == romId && !$0.slettet } }
    var body: some View {
        List {
            ForEach(oppgaver) { o in
                OppgaveRad(oppgave: o, lager: lager, iDag: iDag, meg: meg) { g in
                    angreId = g.id
                    Task { await lager.synk() }
                }
            }
        }
        .navigationTitle(rom?.navn ?? "Rom")
        .refreshable { await lager.synk() }
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button("Ny oppgave") { visNy = true }
                    .accessibilityLabel("Ny oppgave")
            }
        }
        .sheet(isPresented: $visNy) {
            NyOppgaveSkjema(lager: lager, romId: romId)
        }
        .overlay(alignment: .bottom) {
            AngreBoble(angreId: angreId) {
                if let id = angreId { lager.angre(id); angreId = nil; Task { await lager.synk() } }
            }
        }
        .task(id: angreId) {
            if angreId != nil { try? await Task.sleep(for: .seconds(6)); angreId = nil }
        }
    }
}

struct NyOppgaveSkjema: View {
    let lager: Lager, romId: String
    @State private var navn = ""
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            Form {
                TextField("Navn", text: $navn).accessibilityLabel("Navn")
            }
            .navigationTitle("Ny oppgave")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Lagre") {
                        let n = navn.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !n.isEmpty {
                            lager.nyOppgave(Oppgave(id: UUID().uuidString, romId: romId, navn: n, intervallDager: 7))
                            Task { await lager.synk() }
                        }
                        dismiss()
                    }
                }
                ToolbarItem(placement: .cancellationAction) {
                    Button("Avbryt") { dismiss() }
                }
            }
        }
    }
}

struct OppgaveDetalj: View {
    let lager: Lager, oppgaveId: String
    var oppgave: Oppgave? { lager.innhold.oppgaver.first { $0.id == oppgaveId } }
    func binding<T>(_ get: @escaping () -> T, _ set: @escaping (T) -> Void) -> Binding<T> {
        Binding(get: get, set: set)
    }
    var body: some View {
        if let o = oppgave {
            let sist = lager.innhold.gjort.filter { $0.oppgaveId == o.id }.max(by: { $0.dato < $1.dato })
            Form {
                Section {
                    TextField("Navn", text: binding({ o.navn }) { lager.endreOppgave(o.id, [.navn($0)]); Task { await lager.synk() } }).accessibilityLabel("Navn")
                }
                Section("Intervall") {
                    Stepper(value: binding({ o.intervallDager }) { lager.endreOppgave(o.id, [.intervallDager($0)]); Task { await lager.synk() } }, in: 1...365) {
                        Text(verbatim: "\(o.intervallDager) dager")
                    }
                }
                Section("Innsats") {
                    Picker("Innsats", selection: binding({ o.innsats }) { lager.endreOppgave(o.id, [.innsats($0)]); Task { await lager.synk() } }) {
                        Text("Lett").tag(1)
                        Text("Middels").tag(2)
                        Text("Tung").tag(3)
                    }
                    .pickerStyle(.segmented)
                }
                Section("Hvem") {
                    Picker("Hvem", selection: binding({ o.hvem }) { lager.endreOppgave(o.id, [.hvem($0)]); Task { await lager.synk() } }) {
                        Text("Anna").tag(Hvem.anna)
                        Text("Bjørn").tag(Hvem.bjorn)
                        Text("Begge").tag(Hvem.begge)
                        Text("Annenhver").tag(Hvem.annenhver)
                    }
                }
                Section {
                    Toggle("På pause", isOn: binding({ o.pauset }) { lager.endreOppgave(o.id, [.pauset($0)]); Task { await lager.synk() } })
                }
                Section("Sist gjort") {
                    if let s = sist {
                        Text(verbatim: "Sist gjort \(norskDato(s.dato)) av \(s.person.navn)")
                    } else {
                        Text("Aldri gjort")
                    }
                }
            }
            .navigationTitle(o.navn)
        } else {
            ContentUnavailableView("Fant ikke oppgaven", image: "questionmark.circle")
        }
    }
}

private enum Vis: String, CaseIterable { case alle = "Alle", anna = "Anna", bjorn = "Bjørn" }

struct AaGjore: View {
    let lager: Lager, iDag: Dag, meg: Person
    @State private var vis: Vis = .alle
    @State private var angreId: String? = nil
    var bare: Person? { switch vis { case .alle: nil; case .anna: .anna; case .bjorn: .bjorn } }
    var body: some View {
        List {
            Section {
                Picker("Vis", selection: $vis) {
                    ForEach(Vis.allCases, id: \.self) { v in Text(v.rawValue).tag(v) }
                }
                .pickerStyle(.segmented)
                .accessibilityLabel("Vis")
            }
            if Regler.aaGjore(lager.innhold.oppgaver, iDag: iDag, bare: bare).isEmpty {
                Section { Text("Ingen oppgaver å gjøre") }
            } else {
                Section {
                    ForEach(Regler.aaGjore(lager.innhold.oppgaver, iDag: iDag, bare: bare)) { o in
                        OppgaveRad(oppgave: o, lager: lager, iDag: iDag, meg: meg) { g in
                            angreId = g.id
                            Task { await lager.synk() }
                        }
                    }
                }
            }
        }
        .navigationTitle("Å gjøre")
        .refreshable { await lager.synk() }
        .overlay(alignment: .bottom) {
            AngreBoble(angreId: angreId) {
                if let id = angreId { lager.angre(id); angreId = nil; Task { await lager.synk() } }
            }
        }
        .task(id: angreId) {
            if angreId != nil { try? await Task.sleep(for: .seconds(6)); angreId = nil }
        }
    }
}

struct Grafer: View {
    let lager: Lager, iDag: Dag
    @State private var aar: Int
    @State private var maaned: Int
    init(lager: Lager, iDag: Dag) {
        self.lager = lager; self.iDag = iDag
        self._aar = State(initialValue: iDag.aar)
        self._maaned = State(initialValue: iDag.maaned)
    }
    var perDag: [DagSum] { Regler.perDag(lager.innhold.gjort, aar: aar, maaned: maaned) }
    var samlet: [DagSum] { Regler.samlet(lager.innhold.gjort, aar: aar, maaned: maaned) }
    func graf(_ data: [DagSum]) -> some View {
        Chart {
            ForEach(data, id: \.dag) { s in
                BarMark(x: .value("Dag", s.dag), yStart: .value("Start", 0), yEnd: .value("Anna", s.anna)).foregroundStyle(Color.blue)
                if s.bjorn > 0 {
                    BarMark(x: .value("Dag", s.dag), yStart: .value("Start", s.anna), yEnd: .value("Bjørn", s.anna + s.bjorn)).foregroundStyle(Color.green)
                }
            }
        }
        .chartXAxis { AxisMarks(values: [1, 8, 15, 22, 29].filter { $0 <= Dag.antall(aar, maaned) }) }
        .frame(height: 180)
    }
    var body: some View {
        List {
            Section {
                HStack {
                    Button("Forrige måned") {
                        if maaned == 1 { aar -= 1; maaned = 12 } else { maaned -= 1 }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Forrige måned")
                    Text(verbatim: "\(maanderNavn[maaned - 1]) \(aar)")
                    Button("Neste måned") {
                        if maaned == 12 { aar += 1; maaned = 1 } else { maaned += 1 }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Neste måned")
                }
            }
            Section("Totalt i måneden") {
                Text(verbatim: "Anna \(perDag.reduce(0) { $0 + $1.anna })")
                Text(verbatim: "Bjørn \(perDag.reduce(0) { $0 + $1.bjorn })")
            }
            Section("Per dag") { graf(perDag) }
            Section("Samlet i måneden") { graf(samlet) }
        }
        .navigationTitle("Grafer")
        .refreshable { await lager.synk() }
    }
}
