import SwiftUI

/// Hele appen. Signaturen kan ikke endres. meg = den som bruker telefonen. Del gjerne sidene i flere filer.
struct Forside: View {
    let lager: Lager, iDag: Dag, meg: Person
    var body: some View {
        TabView {
            Tab("Rom", systemImage: "house") {
                NavigationStack { RomListe(lager: lager, iDag: iDag, meg: meg) }
            }
            Tab("Å gjøre", systemImage: "checkmark.circle") {
                NavigationStack { GjoreListe(lager: lager, iDag: iDag, meg: meg) }
            }
            Tab("Grafer", systemImage: "chart.bar") {
                NavigationStack { GraferVisning(lager: lager, iDag: iDag) }
            }
        }
        .task { await lager.synk() }
    }
}

private let maanedNavn = ["januar", "februar", "mars", "april", "mai", "juni", "juli", "august", "september", "oktober", "november", "desember"]

private func datoTekst(_ d: Dag) -> String { "\(d.dag). \(maanedNavn[d.maaned - 1]) \(String(d.aar))" }

private func synkEtter(_ lager: Lager) { Task { await lager.synk() } }

struct RomListe: View {
    let lager: Lager, iDag: Dag, meg: Person
    var body: some View {
        List {
            ForEach(lager.innhold.rom) { rom in
                let iRom = lager.innhold.oppgaver.filter { $0.romId == rom.id }
                let antall = Regler.aaGjore(iRom, iDag: iDag).count
                NavigationLink(destination: RomDetalj(lager: lager, iDag: iDag, meg: meg, romId: rom.id)) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(rom.navn)
                        Text(verbatim: antall == 1 ? "1 oppgave bør gjøres" : "\(antall) oppgaver bør gjøres")
                    }
                }
            }
        }
        .navigationTitle("Rom")
        .refreshable { await lager.synk() }
    }
}

struct RomDetalj: View {
    let lager: Lager, iDag: Dag, meg: Person, romId: String
    @State private var nyVis: Bool = false
    @State private var angreId: String? = nil
    var body: some View {
        List {
            ForEach(sortedTasks) { o in
                OppgaveRad(oppgave: o, lager: lager, iDag: iDag, meg: meg) { g in angreId = g.id }
            }
        }
        .navigationTitle(romNavn)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { nyVis = true } label: { Label("Ny oppgave", systemImage: "plus") }
                    .accessibilityLabel("Ny oppgave")
            }
        }
        .sheet(isPresented: $nyVis) {
            NyOppgaveVisning(lager: lager, romId: romId)
        }
        .overlay(alignment: .bottom) {
            if let id = angreId {
                VStack {
                    HStack(spacing: 12) {
                        Text(verbatim: "Gjort")
                        Button("Angre") {
                            lager.angre(id)
                            angreId = nil
                            synkEtter(lager)
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    .padding(12)
                    .background(.regularMaterial)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                }
                .padding(.bottom, 16)
            }
        }
        .task(id: angreId) {
            if angreId != nil {
                try? await Task.sleep(for: .seconds(5))
                angreId = nil
            }
        }
    }
    private var romNavn: String { lager.innhold.rom.first(where: { $0.id == romId })?.navn ?? "Rom" }
    private var sortedTasks: [Oppgave] {
        lager.innhold.oppgaver.filter { $0.romId == romId && !$0.slettet }.sorted(by: { a, b in
            let da = Regler.dagerIgjen(a, iDag: iDag) ?? 9999
            let db = Regler.dagerIgjen(b, iDag: iDag) ?? 9999
            if da != db { return da < db }
            return a.navn.localizedCaseInsensitiveCompare(b.navn) == .orderedAscending
        })
    }
}

struct OppgaveRad: View {
    let oppgave: Oppgave, lager: Lager, iDag: Dag, meg: Person
    let onGjort: (Gjort) -> Void
    var body: some View {
        HStack(alignment: .top) {
            NavigationLink(destination: OppgaveDetalj(lager: lager, oppgaveId: oppgave.id)) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(oppgave.navn).foregroundStyle(.primary)
                    Text(verbatim: Regler.statusTekst(oppgave, iDag: iDag)).foregroundStyle(.secondary)
                    GeometryReader { proxy in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.gray.opacity(0.3)).frame(width: proxy.size.width, height: 6)
                            Capsule().fill(Color.blue).frame(width: proxy.size.width * fraksjon, height: 6)
                        }
                    }
                    .frame(height: 8)
                }
            }
            Spacer()
            Button {
                let g = lager.gjort(oppgave.id, meg, iDag)
                onGjort(g)
                synkEtter(lager)
            } label: {
                Label("Gjort", systemImage: "checkmark")
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Gjort: \(oppgave.navn)")
        }
    }
    private var fraksjon: Double {
        guard let d = Regler.dagerIgjen(oppgave, iDag: iDag), oppgave.intervallDager > 0 else { return 0 }
        return max(0, min(1, Double(d) / Double(oppgave.intervallDager)))
    }
}

struct NyOppgaveVisning: View {
    let lager: Lager, romId: String
    @State private var navn: String = ""
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Navn", text: $navn)
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Avbryt") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Lagre") {
                        if !navn.isEmpty {
                            lager.nyOppgave(Oppgave(id: UUID().uuidString, romId: romId, navn: navn, intervallDager: 1))
                            synkEtter(lager)
                            dismiss()
                        }
                    }
                    .disabled(navn.isEmpty)
                }
            }
        }
    }
}

struct OppgaveDetalj: View {
    let lager: Lager, oppgaveId: String
    @State private var navn: String = ""
    @State private var intervall: Int = 1
    @State private var innsats: Int = 1
    @State private var hvem: Hvem = .begge
    @State private var pauset: Bool = false
    var body: some View {
        Form {
            Section {
                TextField("Navn", text: $navn).onChange(of: navn) { _ in lagre(.navn(navn)) }
            }
            Section {
                HStack {
                    Button { intervall = max(1, intervall - 1) } label: { Label("Mindre", systemImage: "minus") }
                        .buttonStyle(.bordered)
                    Text(verbatim: "\(intervall) dager")
                    Button { intervall += 1 } label: { Label("Mer", systemImage: "plus") }
                        .buttonStyle(.bordered)
                }
                .onChange(of: intervall) { _ in lagre(.intervallDager(intervall)) }
            }
            Section {
                Picker("Innsats", selection: $innsats) {
                    Text("Lett").tag(1)
                    Text("Middels").tag(2)
                    Text("Tung").tag(3)
                }
                .pickerStyle(.segmented)
                .onChange(of: innsats) { _ in lagre(.innsats(innsats)) }
            }
            Section {
                Picker("Hvem", selection: $hvem) {
                    Text("Begge").tag(Hvem.begge)
                    Text("Annen hver").tag(Hvem.annenhver)
                    Text("Anna").tag(Hvem.anna)
                    Text("Bjørn").tag(Hvem.bjorn)
                }
                .pickerStyle(.segmented)
                .onChange(of: hvem) { _ in lagre(.hvem(hvem)) }
            }
            Section {
                Toggle("Pause", isOn: $pauset).onChange(of: pauset) { _ in lagre(.pauset(pauset)) }
            }
            Section("Sist gjort") {
                Text(verbatim: sistGjortTekst)
            }
        }
        .navigationTitle(oppgave?.navn ?? "Oppgave")
        .task(id: oppgaveId) {
            if let o = oppgave {
                navn = o.navn
                intervall = o.intervallDager
                innsats = o.innsats
                hvem = o.hvem
                pauset = o.pauset
            }
        }
    }
    private var oppgave: Oppgave? { lager.innhold.oppgaver.first(where: { $0.id == oppgaveId }) }
    private var sistGjortTekst: String {
        let alle = lager.innhold.gjort.filter { $0.oppgaveId == oppgaveId }
        if let nyeste = alle.max(by: { $0.dato < $1.dato }) {
            return "\(datoTekst(nyeste.dato)) av \(nyeste.person.navn)"
        }
        if let o = oppgave, let s = o.sistGjort {
            return datoTekst(s)
        }
        return "Aldri gjort"
    }
    private func lagre(_ felt: Felt) {
        guard let o = oppgave else { return }
        let endret: Bool
        switch felt {
        case .navn(let v): endret = v != o.navn
        case .intervallDager(let v): endret = v != o.intervallDager
        case .innsats(let v): endret = v != o.innsats
        case .hvem(let v): endret = v != o.hvem
        case .pauset(let v): endret = v != o.pauset
        default: endret = false
        }
        if endret {
            lager.endreOppgave(oppgaveId, [felt])
            synkEtter(lager)
        }
    }
}

struct GjoreListe: View {
    let lager: Lager, iDag: Dag, meg: Person
    @State private var valg: Person? = nil
    @State private var angreId: String? = nil
    var body: some View {
        List {
            Section {
                Picker("Valg", selection: $valg) {
                    Text("Alle").tag(nil as Person?)
                    Text("Anna").tag(Person.anna)
                    Text("Bjørn").tag(Person.bjorn)
                }
                .pickerStyle(.segmented)
            }
            ForEach(Regler.aaGjore(lager.innhold.oppgaver, iDag: iDag, bare: valg)) { o in
                OppgaveRad(oppgave: o, lager: lager, iDag: iDag, meg: meg) { g in angreId = g.id }
            }
        }
        .navigationTitle("Å gjøre")
        .refreshable { await lager.synk() }
        .overlay(alignment: .bottom) {
            if let id = angreId {
                VStack {
                    HStack(spacing: 12) {
                        Text(verbatim: "Gjort")
                        Button("Angre") {
                            lager.angre(id)
                            angreId = nil
                            synkEtter(lager)
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    .padding(12)
                    .background(.regularMaterial)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                }
                .padding(.bottom, 16)
            }
        }
        .task(id: angreId) {
            if angreId != nil {
                try? await Task.sleep(for: .seconds(5))
                angreId = nil
            }
        }
    }
}

struct GraferVisning: View {
    let lager: Lager, iDag: Dag
    @State private var aar: Int
    @State private var maaned: Int
    init(lager: Lager, iDag: Dag) {
        self.lager = lager
        self.iDag = iDag
        _aar = State(initialValue: iDag.aar)
        _maaned = State(initialValue: iDag.maaned)
    }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Button { forrige() } label: { Label("Forrige måned", systemImage: "chevron.left") }
                        .accessibilityLabel("Forrige måned")
                    Spacer()
                    Button { neste() } label: { Label("Neste måned", systemImage: "chevron.right") }
                        .accessibilityLabel("Neste måned")
                }
                Text(verbatim: "\(maanedNavn[maaned - 1]) \(String(aar))").font(.title)
                Text(verbatim: "Anna \(sumAnna)").monospacedDigit()
                Text(verbatim: "Bjørn \(sumBjorn)").monospacedDigit()
                Text("Per dag").font(.headline)
                StabelGraf(data: Regler.perDag(lager.innhold.gjort, aar: aar, maaned: maaned)).frame(height: 180)
                Text("Samlet i måneden").font(.headline)
                StabelGraf(data: Regler.samlet(lager.innhold.gjort, aar: aar, maaned: maaned)).frame(height: 180)
            }
            .padding()
        }
        .navigationTitle("\(maanedNavn[maaned - 1]) \(String(aar))")
    }
    private var sumAnna: Int { Regler.perDag(lager.innhold.gjort, aar: aar, maaned: maaned).reduce(0) { $0 + $1.anna } }
    private var sumBjorn: Int { Regler.perDag(lager.innhold.gjort, aar: aar, maaned: maaned).reduce(0) { $0 + $1.bjorn } }
    private func forrige() {
        if maaned == 1 { aar -= 1; maaned = 12 } else { maaned -= 1 }
    }
    private func neste() {
        if maaned == 12 { aar += 1; maaned = 1 } else { maaned += 1 }
    }
}

struct StabelGraf: View {
    let data: [DagSum]
    var body: some View {
        GeometryReader { proxy in
            let maxVal = max(1, data.map { $0.anna + $0.bjorn }.max() ?? 1)
            let bredde = data.isEmpty ? proxy.size.width : proxy.size.width / Double(data.count)
            HStack(alignment: .bottom, spacing: 0) {
                ForEach(data, id: \.dag) { s in
                    VStack(spacing: 0) {
                        if s.bjorn > 0 {
                            Rectangle().fill(Color.green).frame(width: bredde, height: proxy.size.height * Double(s.bjorn) / Double(maxVal))
                        }
                        if s.anna > 0 {
                            Rectangle().fill(Color.blue).frame(width: bredde, height: proxy.size.height * Double(s.anna) / Double(maxVal))
                        }
                    }
                }
            }
        }
    }
}
