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
        .task { await lager.synk() }
    }
}

let maanedNavn = ["januar", "februar", "mars", "april", "mai", "juni", "juli", "august", "september", "oktober", "november", "desember"]

func datoTekst(_ d: Dag) -> String { "\(String(d.dag)). \(maanedNavn[d.maaned - 1]) \(String(d.aar))" }

func maalerBrøk(_ o: Oppgave, iDag: Dag) -> Double {
    guard let due = Regler.forfall(o, iDag: iDag), o.intervallDager > 0 else { return 0 }
    if o.sistGjort == nil { return 1 }
    guard let d = Regler.dagerIgjen(o, iDag: iDag) else { return 0 }
    if d <= 0 { return 0 }
    return min(1, Double(d) / Double(o.intervallDager))
}

struct Maaler: View {
    let brøk: Double
    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(.gray)
                Capsule().fill(Color.accentColor).frame(width: proxy.size.width * brøk, height: 6)
            }
        }
        .frame(height: 6)
    }
}

struct OppgaveRad: View {
    let oppgave: Oppgave, lager: Lager, iDag: Dag, meg: Person
    let onGjort: (Gjort) -> Void
    var body: some View {
        HStack {
            Button("Gjort") { let g = lager.gjort(oppgave.id, meg, iDag); onGjort(g) }
                .buttonStyle(.borderless)
                .accessibilityLabel("Gjort: \(oppgave.navn)")
            NavigationLink(destination: OppgaveDetalj(lager: lager, oppgave: oppgave, iDag: iDag)) {
                VStack(alignment: .leading) {
                    Text(oppgave.navn).foregroundStyle(.primary)
                    Text(Regler.statusTekst(oppgave, iDag: iDag)).foregroundStyle(.secondary)
                    Maaler(brøk: maalerBrøk(oppgave, iDag: iDag))
                }
            }
        }
    }
}

struct RomListe: View {
    let lager: Lager, iDag: Dag, meg: Person
    var body: some View {
        List {
            ForEach(lager.innhold.rom) { rom in
                let antall = lager.innhold.oppgaver.filter { ((Regler.forfall($0, iDag: iDag).map { $0 <= iDag } ?? false) && $0.romId == rom.id) }.count
                NavigationLink(destination: RomDetalj(lager: lager, rom: rom, iDag: iDag, meg: meg)) {
                    VStack(alignment: .leading) {
                        Text(rom.navn)
                        Text(verbatim: "\(String(antall)) å gjøre").foregroundStyle(.secondary)
                    }
                }
            }
        }
        .navigationTitle("Rom")
        .refreshable { await lager.synk() }
    }
}

struct RomDetalj: View {
    let lager: Lager, rom: Rom, iDag: Dag, meg: Person
    @State private var visNy = false
    @State private var angreId: String?
    var body: some View {
        List {
            ForEach(lager.innhold.oppgaver.filter { $0.romId == rom.id && !$0.slettet }) { o in
                OppgaveRad(oppgave: o, lager: lager, iDag: iDag, meg: meg) { g in
                    angreId = g.id
                    Task { await lager.synk() }
                }
            }
        }
        .navigationTitle(rom.navn)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { visNy = true } label: { Label("Ny oppgave", systemImage: "plus") }
                    .accessibilityLabel("Ny oppgave")
                    .buttonStyle(.borderedProminent)
            }
        }
        .sheet(isPresented: $visNy) {
            NyOppgaveSkjema(romId: rom.id, lager: lager) { o in
                lager.nyOppgave(o)
                visNy = false
                Task { await lager.synk() }
            }
        }
        .overlay(alignment: .bottom) {
            if let id = angreId {
                HStack {
                    Text("Gjort")
                    Button("Angre") {
                        lager.angre(id)
                        angreId = nil
                        Task { await lager.synk() }
                    }
                    .buttonStyle(.plain)
                }
                .padding(12)
                .background(.regularMaterial, in: Capsule())
                .padding(.bottom, 16)
            }
        }
        .task(id: angreId) {
            let id = angreId
            guard id != nil else { return }
            try? await Task.sleep(for: .seconds(6))
            if angreId == id { angreId = nil }
        }
    }
}

struct NyOppgaveSkjema: View {
    let romId: String, lager: Lager
    let onLagre: (Oppgave) -> Void
    @State private var navn = ""
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            Form {
                TextField("Navn", text: $navn)
            }
            .navigationTitle("Ny oppgave")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Lagre") {
                        let t = navn.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !t.isEmpty else { return }
                        onLagre(Oppgave(id: UUID().uuidString, romId: romId, navn: t, intervallDager: 7))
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
    let lager: Lager, oppgave: Oppgave, iDag: Dag
    @State private var navn: String
    @State private var intervall: Int
    @State private var innsats: Int
    @State private var hvem: Hvem
    @State private var pauset: Bool
    init(lager: Lager, oppgave: Oppgave, iDag: Dag) {
        self.lager = lager; self.oppgave = oppgave; self.iDag = iDag
        _navn = State(initialValue: oppgave.navn)
        _intervall = State(initialValue: oppgave.intervallDager)
        _innsats = State(initialValue: oppgave.innsats)
        _hvem = State(initialValue: oppgave.hvem)
        _pauset = State(initialValue: oppgave.pauset)
    }
    var sisteGjort: Gjort? {
        var best: Gjort?
        for g in lager.innhold.gjort where g.oppgaveId == oppgave.id {
            if best == nil || g.dato >= best!.dato { best = g }
        }
        return best
    }
    var body: some View {
        Form {
            Section {
                TextField("Navn", text: $navn)
                    .onChange(of: navn) { v in
                        lager.endreOppgave(oppgave.id, [.navn(v)])
                        Task { await lager.synk() }
                    }
                HStack {
                    Text("Intervall")
                    Text(verbatim: "\(String(intervall)) dager")
                }
                Stepper(value: $intervall, in: 1...365) { EmptyView() }
                    .onChange(of: intervall) { v in
                        lager.endreOppgave(oppgave.id, [.intervallDager(v)])
                        Task { await lager.synk() }
                    }
                Picker("Innsats", selection: $innsats) {
                    Text("Lett").tag(1)
                    Text("Middels").tag(2)
                    Text("Tung").tag(3)
                }
                .onChange(of: innsats) { v in
                    lager.endreOppgave(oppgave.id, [.innsats(v)])
                    Task { await lager.synk() }
                }
                Picker("Hvem", selection: $hvem) {
                    Text("Begge").tag(Hvem.begge)
                    Text("Annen hver").tag(Hvem.annenhver)
                    Text("Anna").tag(Hvem.anna)
                    Text("Bjørn").tag(Hvem.bjorn)
                }
                .onChange(of: hvem) { v in
                    lager.endreOppgave(oppgave.id, [.hvem(v)])
                    Task { await lager.synk() }
                }
                Toggle("Pause", isOn: $pauset)
                    .onChange(of: pauset) { v in
                        lager.endreOppgave(oppgave.id, [.pauset(v)])
                        Task { await lager.synk() }
                    }
            }
            Section("Sist gjort") {
                if let sist = oppgave.sistGjort {
                    Text(verbatim: "Sist gjort: \(datoTekst(sist))")
                    if let g = sisteGjort { Text(verbatim: "av \(g.person.navn)") }
                } else {
                    Text("Aldri gjort")
                }
            }
        }
        .navigationTitle(oppgave.navn)
    }
}

struct AaGjore: View {
    let lager: Lager, iDag: Dag, meg: Person
    @State private var valgTekst = "Alle"
    @State private var angreId: String?
    var bare: Person? {
        if valgTekst == "Anna" { return .anna }
        if valgTekst == "Bjørn" { return .bjorn }
        return nil
    }
    var body: some View {
        List {
            Section {
                Picker("Vis", selection: $valgTekst) {
                    Text("Alle").tag("Alle")
                    Text("Anna").tag("Anna")
                    Text("Bjørn").tag("Bjørn")
                }
                .pickerStyle(.segmented)
            }
            ForEach(Regler.aaGjore(lager.innhold.oppgaver, iDag: iDag, bare: bare)) { o in
                OppgaveRad(oppgave: o, lager: lager, iDag: iDag, meg: meg) { g in
                    angreId = g.id
                    Task { await lager.synk() }
                }
            }
        }
        .navigationTitle("Å gjøre")
        .refreshable { await lager.synk() }
        .overlay(alignment: .bottom) {
            if let id = angreId {
                HStack {
                    Text("Gjort")
                    Button("Angre") {
                        lager.angre(id)
                        angreId = nil
                        Task { await lager.synk() }
                    }
                    .buttonStyle(.plain)
                }
                .padding(12)
                .background(.regularMaterial, in: Capsule())
                .padding(.bottom, 16)
            }
        }
        .task(id: angreId) {
            let id = angreId
            guard id != nil else { return }
            try? await Task.sleep(for: .seconds(6))
            if angreId == id { angreId = nil }
        }
    }
}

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
    func flytt(_ delta: Int) {
        var m = maaned + delta, y = aar
        while m > 12 { m -= 12; y += 1 }
        while m < 1 { m += 12; y -= 1 }
        aar = y; maaned = m
    }
    func graf(_ data: [DagSum]) -> some View {
        Chart {
            ForEach(data, id: \.dag) { d in
                BarMark(x: .value("Dag", d.dag), y: .value("Anna", d.anna), stacking: .standard).foregroundStyle(Color.blue)
                BarMark(x: .value("Dag", d.dag), y: .value("Bjørn", d.bjorn), stacking: .standard).foregroundStyle(Color.green)
            }
        }
        .frame(height: 220)
    }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading) {
                HStack {
                    Button("Forrige måned") { flytt(-1) }.accessibilityLabel("Forrige måned")
                    Spacer()
                    Text(verbatim: "\(maanedNavn[maaned - 1]) \(String(aar))")
                    Spacer()
                    Button("Neste måned") { flytt(1) }.accessibilityLabel("Neste måned")
                }
                HStack {
                    Text(verbatim: "Anna \(String(perDag.reduce(0) { $0 + $1.anna }))")
                    Text(verbatim: "Bjørn \(String(perDag.reduce(0) { $0 + $1.bjorn }))")
                }
                Text("Per dag")
                graf(perDag)
                Text("Samlet i måneden")
                graf(samlet)
            }
            .padding()
        }
        .navigationTitle("Grafer")
        .refreshable { await lager.synk() }
    }
}
