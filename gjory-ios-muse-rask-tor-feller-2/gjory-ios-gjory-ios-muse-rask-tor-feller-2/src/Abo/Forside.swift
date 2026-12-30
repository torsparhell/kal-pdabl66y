import SwiftUI

enum NavigationPath: Hashable { case rom(String); case oppgave(String) }

func maanedNavn(_ maaned: Int) -> String {
    ["januar", "februar", "mars", "april", "mai", "juni", "juli", "august", "september", "oktober", "november", "desember"][maaned - 1]
}
func dagTekst(_ d: Dag) -> String { "\(String(d.dag)). \(maanedNavn(d.maaned)) \(String(d.aar))" }
func innsatsTekst(_ v: Int) -> String { v == 1 ? "Lett" : (v == 2 ? "Middels" : "Tung") }
func hvemTekst(_ h: Hvem) -> String { switch h { case .begge: return "Begge"; case .annenhver: return "Annenhver"; case .anna: return "Anna"; case .bjorn: return "Bjørn" } }
func valgTekst(_ v: Valg) -> String { switch v { case .alle: return "Alle"; case .anna: return "Anna"; case .bjorn: return "Bjørn" } }

/// Hele appen. Signaturen kan ikke endres. meg = den som bruker telefonen. Del gjerne sidene i flere filer.
struct Forside: View {
    let lager: Lager, iDag: Dag, meg: Person
    var body: some View {
        TabView {
            Tab("Rom", systemImage: "house") { RomTab(lager: lager, iDag: iDag, meg: meg) }
            Tab("Å gjøre", systemImage: "list.bullet") { AAGjoreTab(lager: lager, iDag: iDag, meg: meg) }
            Tab("Grafer", systemImage: "chart.bar") { GraferTab(lager: lager, iDag: iDag, meg: meg) }
        }
        .task { await lager.synk() }
    }
}

struct RomTab: View {
    let lager: Lager, iDag: Dag, meg: Person
    var body: some View {
        NavigationStack {
            List {
                ForEach(lager.innhold.rom) { rom in
                    NavigationLink(value: NavigationPath.rom(rom.id)) {
                        let antall = Regler.aaGjore(lager.innhold.oppgaver.filter { $0.romId == rom.id }, iDag: iDag).count
                        VStack(alignment: .leading) {
                            Text(rom.navn).foregroundStyle(.primary)
                            Text(antall == 1 ? "1 oppgave å gjøre" : "\(String(antall)) oppgaver å gjøre").foregroundStyle(.secondary).monospacedDigit()
                        }
                    }
                }
            }
            .navigationTitle("Rom")
            .refreshable { await lager.synk() }
            .navigationDestination(for: NavigationPath.self) { path in
                switch path {
                case .rom(let id): RomDetalj(lager: lager, iDag: iDag, meg: meg, romId: id)
                case .oppgave(let id): OppgaveDetalj(lager: lager, iDag: iDag, oppgaveId: id)
                }
            }
        }
    }
}

struct RomDetalj: View {
    let lager: Lager, iDag: Dag, meg: Person, romId: String
    @State private var visNyOppgave = false
    @State private var angre: (id: String, navn: String)?
    var body: some View {
        let rom = lager.innhold.rom.first { $0.id == romId }
        let oppgaver = lager.innhold.oppgaver.filter { $0.romId == romId && !$0.slettet }
        List {
            if oppgaver.isEmpty {
                Section { ContentUnavailableView("Ingen oppgaver", image: "list.bullet", description: Text("Trykk Ny oppgave for å legge til en oppgave i \(rom?.navn ?? "rommet").")) }
            } else {
                ForEach(oppgaver) { o in OppgaveRad(lager: lager, iDag: iDag, meg: meg, oppgave: o) { id, navn in angre = (id, navn) } }
            }
        }
        .navigationTitle(rom?.navn ?? "Rom")
        .refreshable { await lager.synk() }
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button { visNyOppgave = true } label: { Label("Ny oppgave", systemImage: "plus") }
                .accessibilityLabel("Ny oppgave")
            }
        }
        .sheet(isPresented: $visNyOppgave) { NyOppgaveSkjema(lager: lager, romId: romId) }
        .overlay(alignment: .bottom) {
            if let a = angre {
                VStack {
                    Text("Gjort: \(a.navn)").foregroundStyle(.primary)
                    Button("Angre", role: .cancel) {
                        lager.angre(a.id); angre = nil
                        Task { await lager.synk() }
                    }
                    .buttonStyle(.borderless)
                }
                .padding()
                .background(.regularMaterial)
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .padding(.bottom, 16)
            }
        }
        .task(id: angre?.id) {
            if let a = angre { try? await Task.sleep(for: .seconds(5)); if angre?.id == a.id { angre = nil } }
        }
    }
}

struct OppgaveRad: View {
    let lager: Lager, iDag: Dag, meg: Person, oppgave: Oppgave
    let onGjort: (String, String) -> Void
    var body: some View {
        HStack(alignment: .center) {
            NavigationLink(value: NavigationPath.oppgave(oppgave.id)) {
                VStack(alignment: .leading) {
                    Text(oppgave.navn).foregroundStyle(.primary)
                    Text(Regler.statusTekst(oppgave, iDag: iDag)).foregroundStyle(.secondary)
                }
            }
            Maaler(oppgave: oppgave, iDag: iDag)
            Button {
                let g = lager.gjort(oppgave.id, meg, iDag)
                onGjort(g.id, oppgave.navn)
                Task { await lager.synk() }
            } label: { Label("Gjort", systemImage: "checkmark") }
            .buttonStyle(.borderless)
            .accessibilityLabel("Gjort: \(oppgave.navn)")
        }
    }
}

struct Maaler: View {
    let oppgave: Oppgave, iDag: Dag
    var body: some View {
        let brukt: Double = {
            guard let d = Regler.dagerIgjen(oppgave, iDag: iDag) else { return 0 }
            if oppgave.intervallDager <= 0 { return d >= 0 ? 1 : 0 }
            return min(1, max(0, Double(d) / Double(oppgave.intervallDager)))
        }()
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.secondary).frame(width: geo.size.width, height: 8)
                Capsule().fill(Color.accentColor).frame(width: geo.size.width * brukt, height: 8)
            }
        }
        .frame(height: 8)
        .frame(width: 80)
    }
}

struct OppgaveDetalj: View {
    let lager: Lager, iDag: Dag, oppgaveId: String
    var body: some View {
        guard let o = lager.innhold.oppgaver.first(where: { $0.id == oppgaveId }) else {
            return AnyView(ContentUnavailableView("Oppgave", image: "list.bullet", description: Text("Oppgaven finnes ikke.")))
        }
        return AnyView(
            Form {
                Section {
                    TextField("Navn", text: Binding(get: { o.navn }, set: { lager.endreOppgave(o.id, [.navn($0)]); Task { await lager.synk() } }))
                }
                Section("Intervall") {
                    Stepper(value: Binding(get: { o.intervallDager }, set: { lager.endreOppgave(o.id, [.intervallDager($0)]); Task { await lager.synk() } }), in: 1...365) {
                        Text("\(String(o.intervallDager)) dager").monospacedDigit()
                    }
                }
                Section("Innsats") {
                    Picker("Innsats", selection: Binding(get: { o.innsats }, set: { lager.endreOppgave(o.id, [.innsats($0)]); Task { await lager.synk() } })) {
                        ForEach([1, 2, 3], id: \.self) { v in Text(innsatsTekst(v)).tag(v) }
                    }
                }
                Section("Hvem") {
                    Picker("Hvem", selection: Binding(get: { o.hvem }, set: { lager.endreOppgave(o.id, [.hvem($0)]); Task { await lager.synk() } })) {
                        ForEach(Hvem.allCases, id: \.self) { h in Text(hvemTekst(h)).tag(h) }
                    }
                }
                Section { Toggle("På pause", isOn: Binding(get: { o.pauset }, set: { lager.endreOppgave(o.id, [.pauset($0)]); Task { await lager.synk() } })) }
                Section("Sist gjort") {
                    let siste = lager.innhold.gjort.filter { $0.oppgaveId == o.id }.max(by: { $0.dato < $1.dato })
                    Text(siste.map { "\(dagTekst($0.dato)) av \(String($0.person.navn))" } ?? "Aldri gjort")
                }
            }
            .navigationTitle(o.navn)
        )
    }
}

struct NyOppgaveSkjema: View {
    let lager: Lager, romId: String
    @Environment(\.dismiss) private var dismiss
    @State private var navn = ""
    var body: some View {
        NavigationStack {
            Form {
                Section { TextField("Navn", text: $navn) }
            }
            .navigationTitle("Ny oppgave")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Avbryt") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Lagre") {
                        let t = navn.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !t.isEmpty {
                            lager.nyOppgave(Oppgave(id: UUID().uuidString, romId: romId, navn: t, intervallDager: 7))
                            Task { await lager.synk() }
                        }
                        dismiss()
                    }
                }
            }
        }
    }
}

enum Valg: String, CaseIterable { case alle, anna, bjorn }

struct AAGjoreTab: View {
    let lager: Lager, iDag: Dag, meg: Person
    @State private var valg: Valg = .alle
    @State private var angre: (id: String, navn: String)?
    var body: some View {
        let bare: Person? = valg == .alle ? nil : (valg == .anna ? .anna : .bjorn)
        let liste = Regler.aaGjore(lager.innhold.oppgaver, iDag: iDag, bare: bare)
        NavigationStack {
            List {
                Section {
                    Picker("Valg", selection: $valg) {
                        ForEach(Valg.allCases, id: \.self) { v in Text(valgTekst(v)).tag(v) }
                    }
                    .pickerStyle(.segmented)
                }
                if liste.isEmpty {
                    Section { ContentUnavailableView("Ingen oppgaver å gjøre", image: "checkmark.circle", description: Text("Alt er gjort for nå.")) }
                } else {
                    ForEach(liste) { o in OppgaveRad(lager: lager, iDag: iDag, meg: meg, oppgave: o) { id, navn in angre = (id, navn) } }
                }
            }
            .navigationTitle("Å gjøre")
            .refreshable { await lager.synk() }
            .navigationDestination(for: NavigationPath.self) { path in
                switch path {
                case .rom(let id): RomDetalj(lager: lager, iDag: iDag, meg: meg, romId: id)
                case .oppgave(let id): OppgaveDetalj(lager: lager, iDag: iDag, oppgaveId: id)
                }
            }
            .overlay(alignment: .bottom) {
                if let a = angre {
                    VStack {
                        Text("Gjort: \(a.navn)").foregroundStyle(.primary)
                        Button("Angre", role: .cancel) { lager.angre(a.id); angre = nil; Task { await lager.synk() } }
                        .buttonStyle(.borderless)
                    }
                    .padding().background(.regularMaterial).clipShape(RoundedRectangle(cornerRadius: 12)).padding(.bottom, 16)
                }
            }
            .task(id: angre?.id) {
                if let a = angre { try? await Task.sleep(for: .seconds(5)); if angre?.id == a.id { angre = nil } }
            }
        }
    }
}

struct DagGraf: View {
    let data: [DagSum]
    var body: some View {
        GeometryReader { geo in
            let maks = max(1, data.map { $0.anna + $0.bjorn }.max() ?? 1)
            let bredde = geo.size.width / Double(max(data.count, 1))
            HStack(alignment: .bottom, spacing: 0) {
                ForEach(data, id: \.dag) { s in
                    VStack(alignment: .center, spacing: 0) {
                        Rectangle().fill(Color.green).frame(width: bredde * 0.8, height: geo.size.height * Double(s.bjorn) / Double(maks))
                        Rectangle().fill(Color.blue).frame(width: bredde * 0.8, height: geo.size.height * Double(s.anna) / Double(maks))
                    }
                    .frame(width: bredde, height: geo.size.height, alignment: .bottom)
                }
            }
        }
        .frame(height: 220)
    }
}

struct GraferTab: View {
    let lager: Lager, iDag: Dag, meg: Person
    @State private var aar: Int
    @State private var maaned: Int
    init(lager: Lager, iDag: Dag, meg: Person) {
        self.lager = lager; self.iDag = iDag; self.meg = meg
        _aar = State(initialValue: iDag.aar); _maaned = State(initialValue: iDag.maaned)
    }
    var body: some View {
        let per = Regler.perDag(lager.innhold.gjort, aar: aar, maaned: maaned)
        let sam = Regler.samlet(lager.innhold.gjort, aar: aar, maaned: maaned)
        NavigationStack {
            List {
                Section("Per dag") { DagGraf(data: per) }
                Section("Samlet i måneden") { DagGraf(data: sam) }
                Section("I måneden") {
                    Text("Anna \(String(per.reduce(0) { $0 + $1.anna }))").monospacedDigit()
                    Text("Bjørn \(String(per.reduce(0) { $0 + $1.bjorn }))").monospacedDigit()
                }
            }
            .navigationTitle("\(maanedNavn(maaned)) \(String(aar))")
            .refreshable { await lager.synk() }
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button { forrige() } label: { Label("Forrige måned", systemImage: "chevron.left") }
                    .accessibilityLabel("Forrige måned")
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button { neste() } label: { Label("Neste måned", systemImage: "chevron.right") }
                    .accessibilityLabel("Neste måned")
                }
            }
        }
    }
    private func forrige() { if maaned == 1 { maaned = 12; aar -= 1 } else { maaned -= 1 } }
    private func neste() { if maaned == 12 { maaned = 1; aar += 1 } else { maaned += 1 } }
}
