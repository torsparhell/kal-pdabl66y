import SwiftUI

private let maanedNavn: [String] = ["januar", "februar", "mars", "april", "mai", "juni", "juli", "august", "september", "oktober", "november", "desember"]
private func datoTekst(_ d: Dag) -> String { "\(d.dag). \(maanedNavn[d.maaned - 1]) \(d.aar)" }

struct Forside: View {
    let lager: Lager, iDag: Dag, meg: Person
    var body: some View {
        TabView {
            Tab("Rom", systemImage: "house") {
                NavigationStack { RomListe(lager: lager, iDag: iDag, meg: meg) }
            }
            Tab("Å gjøre", systemImage: "checkmark.circle") {
                NavigationStack { AaGjore(lager: lager, iDag: iDag, meg: meg) }
            }
            Tab("Grafer", systemImage: "chart.bar") {
                NavigationStack { Grafer(lager: lager, iDag: iDag) }
            }
        }
        .task { await lager.synk() }
    }
}

private struct RomListe: View {
    let lager: Lager, iDag: Dag, meg: Person
    var body: some View {
        List {
            ForEach(lager.innhold.rom) { rom in
                let antall = Regler.aaGjore(lager.innhold.oppgaver.filter { $0.romId == rom.id }, iDag: iDag).count
                NavigationLink(destination: RomDetalj(lager: lager, rom: rom, iDag: iDag, meg: meg)) {
                    VStack(alignment: .leading) {
                        Text(rom.navn)
                        Text(verbatim: "\(antall) å gjøre").foregroundStyle(.secondary)
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .navigationTitle("Rom")
        .refreshable { await lager.synk() }
    }
}

private struct RomDetalj: View {
    let lager: Lager, rom: Rom, iDag: Dag, meg: Person
    @State private var nyOppgaveVis: Bool = false
    @State private var nyttNavn: String = ""
    @State private var angreId: String? = nil
    var body: some View {
        List {
            ForEach(lager.innhold.oppgaver.filter { $0.romId == rom.id && !$0.slettet }) { o in
                OppgaveRad(lager: lager, o: o, iDag: iDag, meg: meg, angreId: $angreId)
            }
        }
        .navigationTitle(rom.navn)
        .refreshable { await lager.synk() }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Ny oppgave") { nyOppgaveVis = true }
                    .accessibilityLabel("Ny oppgave")
            }
        }
        .sheet(isPresented: $nyOppgaveVis) {
            NavigationStack {
                Form {
                    TextField("Navn", text: $nyttNavn)
                }
                .navigationTitle("Ny oppgave")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Avbryt") { nyOppgaveVis = false }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Lagre") {
                            let navn = nyttNavn.trimmingCharacters(in: .whitespacesAndNewlines)
                            if !navn.isEmpty {
                                lager.nyOppgave(Oppgave(id: UUID().uuidString, romId: rom.id, navn: navn, intervallDager: 7))
                                Task { await lager.synk() }
                            }
                            nyttNavn = ""
                            nyOppgaveVis = false
                        }
                    }
                }
            }
        }
        .overlay(alignment: .bottom) {
            if let id = angreId {
                VStack {
                    Text("Gjort")
                    Button("Angre") {
                        lager.angre(id)
                        angreId = nil
                        Task { await lager.synk() }
                    }
                }
                .padding(12)
                .background(.regularMaterial)
                .clipShape(.rect(cornerRadius: 12))
                .padding(.bottom, 20)
            }
        }
        .task(id: angreId) {
            if angreId != nil {
                try? await Task.sleep(for: .seconds(6))
                if angreId != nil { angreId = nil }
            }
        }
    }
}

private struct OppgaveRad: View {
    let lager: Lager, o: Oppgave, iDag: Dag, meg: Person
    @Binding var angreId: String?
    var body: some View {
        HStack {
            Button {
                let g = lager.gjort(o.id, meg, iDag)
                angreId = g.id
                Task { await lager.synk() }
            } label: {
                Image(systemName: "checkmark.circle")
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Gjort: \(o.navn)")
            NavigationLink(destination: OppgaveDetalj(lager: lager, o: o, iDag: iDag)) {
                VStack(alignment: .leading) {
                    Text(o.navn).foregroundStyle(.primary)
                    Text(Regler.statusTekst(o, iDag: iDag)).foregroundStyle(.secondary)
                    Maaler(o: o, iDag: iDag)
                }
            }
            .buttonStyle(.plain)
        }
    }
}

private struct Maaler: View {
    let o: Oppgave, iDag: Dag
    var body: some View {
        let frakt: Double = {
            guard let d = Regler.dagerIgjen(o, iDag: iDag), o.intervallDager > 0 else { return 1 }
            return min(1, max(0, Double(d) / Double(o.intervallDager)))
        }()
        ZStack(alignment: .leading) {
            Capsule().fill(.secondary.opacity(0.3)).frame(width: 120, height: 6)
            Capsule().fill(Color.accentColor).frame(width: max(6, 120 * frakt), height: 6)
        }
    }
}

private struct OppgaveDetalj: View {
    let lager: Lager, o: Oppgave, iDag: Dag
    @State private var navn: String
    @State private var intervall: Int
    @State private var innsats: Int
    @State private var hvem: Hvem
    @State private var pauset: Bool
    init(lager: Lager, o: Oppgave, iDag: Dag) {
        self.lager = lager; self.o = o; self.iDag = iDag
        _navn = State(initialValue: o.navn)
        _intervall = State(initialValue: o.intervallDager)
        _innsats = State(initialValue: o.innsats)
        _hvem = State(initialValue: o.hvem)
        _pauset = State(initialValue: o.pauset)
    }
    private func lagre(_ felt: [Felt]) { lager.endreOppgave(o.id, felt); Task { await lager.synk() } }
    var body: some View {
        Form {
            Section {
                TextField("Navn", text: $navn)
                    .onChange(of: navn) { lagre([.navn(navn)]) }
                Stepper(value: $intervall) { Text(verbatim: "\(intervall) dager") }
                    .onChange(of: intervall) { lagre([.intervallDager(intervall)]) }
                Picker("Innsats", selection: $innsats) {
                    Text("Lett").tag(1); Text("Middels").tag(2); Text("Tung").tag(3)
                }
                .onChange(of: innsats) { lagre([.innsats(innsats)]) }
                Picker("Hvem", selection: $hvem) {
                    Text("Begge").tag(Hvem.begge); Text("Annen hver").tag(Hvem.annenhver)
                    Text("Anna").tag(Hvem.anna); Text("Bjørn").tag(Hvem.bjorn)
                }
                .onChange(of: hvem) { lagre([.hvem(hvem)]) }
                Toggle("Pause", isOn: $pauset)
                    .onChange(of: pauset) { lagre([.pauset(pauset)]) }
            }
            Section("Sist gjort") {
                let sist = lager.innhold.gjort.filter { $0.oppgaveId == o.id }.max(by: { $0.dato < $1.dato })
                if let sist = sist {
                    Text(verbatim: datoTekst(sist.dato))
                    Text("Av \(sist.person.navn)")
                } else if let d = o.sistGjort {
                    Text(verbatim: datoTekst(d))
                } else {
                    Text("Aldri gjort")
                }
            }
        }
        .navigationTitle(o.navn)
    }
}

private struct AaGjore: View {
    let lager: Lager, iDag: Dag, meg: Person
    @State private var bare: Person? = nil
    @State private var angreId: String? = nil
    var body: some View {
        List {
            Section {
                Picker("Filter", selection: $bare) {
                    Text("Alle").tag(Person?.none)
                    Text("Anna").tag(Person.anna)
                    Text("Bjørn").tag(Person.bjorn)
                }
                .pickerStyle(.segmented)
            }
            ForEach(Regler.aaGjore(lager.innhold.oppgaver, iDag: iDag, bare: bare)) { o in
                OppgaveRad(lager: lager, o: o, iDag: iDag, meg: meg, angreId: $angreId)
            }
        }
        .navigationTitle("Å gjøre")
        .refreshable { await lager.synk() }
        .overlay(alignment: .bottom) {
            if let id = angreId {
                VStack {
                    Text("Gjort")
                    Button("Angre") {
                        lager.angre(id); angreId = nil
                        Task { await lager.synk() }
                    }
                }
                .padding(12).background(.regularMaterial).clipShape(.rect(cornerRadius: 12)).padding(.bottom, 20)
            }
        }
        .task(id: angreId) {
            if angreId != nil { try? await Task.sleep(for: .seconds(6)); if angreId != nil { angreId = nil } }
        }
    }
}

private struct Grafer: View {
    let lager: Lager, iDag: Dag
    @State private var aar: Int
    @State private var maaned: Int
    init(lager: Lager, iDag: Dag) {
        self.lager = lager; self.iDag = iDag
        _aar = State(initialValue: iDag.aar); _maaned = State(initialValue: iDag.maaned)
    }
    private func forrige() {
        if maaned == 1 { maaned = 12; aar -= 1 } else { maaned -= 1 }
    }
    private func neste() {
        if maaned == 12 { maaned = 1; aar += 1 } else { maaned += 1 }
    }
    var body: some View {
        let per = Regler.perDag(lager.innhold.gjort, aar: aar, maaned: maaned)
        let annaTot = per.reduce(0) { $0 + $1.anna }
        let bjornTot = per.reduce(0) { $0 + $1.bjorn }
        List {
            Section {
                HStack {
                    Button("Forrige måned") { forrige() }.buttonStyle(.borderless).accessibilityLabel("Forrige måned")
                    Button("Neste måned") { neste() }.buttonStyle(.borderless).accessibilityLabel("Neste måned")
                }
                Text(verbatim: "\(maanedNavn[maaned - 1]) \(aar)").font(.headline)
                Text(verbatim: "Anna \(annaTot)").monospacedDigit()
                Text(verbatim: "Bjørn \(bjornTot)").monospacedDigit()
            }
            Section("Per dag") { StabelGraf(data: per, tittel: "Per dag") }
            Section("Samlet i måneden") { StabelGraf(data: Regler.samlet(lager.innhold.gjort, aar: aar, maaned: maaned), tittel: "Samlet i måneden") }
        }
        .navigationTitle("Grafer")
        .refreshable { await lager.synk() }
    }
}

private struct StabelGraf: View {
    let data: [DagSum], tittel: String
    var body: some View {
        GeometryReader { geo in
            let maxV = data.map { $0.anna + $0.bjorn }.max() ?? 0
            let hoide: CGFloat = 90
            let bredde: CGFloat = data.isEmpty ? 0 : max(4, (geo.size.width - CGFloat(max(0, data.count - 1)) * 2) / CGFloat(data.count))
            VStack(alignment: .leading) {
                HStack(alignment: .bottom, spacing: 2) {
                    ForEach(data, id: \.dag) { s in
                        VStack(alignment: .center, spacing: 0) {
                            Rectangle().fill(.green).frame(width: bredde, height: maxV > 0 ? CGFloat(s.bjorn) * hoide / CGFloat(maxV) : 0)
                            Rectangle().fill(.blue).frame(width: bredde, height: maxV > 0 ? CGFloat(s.anna) * hoide / CGFloat(maxV) : 0)
                        }
                    }
                }
                .frame(height: hoide, alignment: .bottom)
            }
        }
        .frame(height: 110)
    }
}
