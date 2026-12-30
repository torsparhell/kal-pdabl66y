import SwiftUI

/// Hele appen. Signaturen kan ikke endres. meg = den som bruker telefonen. Del gjerne sidene i flere filer.
struct Forside: View {
    let lager: Lager, iDag: Dag, meg: Person
    var body: some View {
        TabView {
            NavigationStack { RomListe(lager: lager, iDag: iDag, meg: meg) }
                .tabItem { Label("Rom", systemImage: "house") }
            NavigationStack { AAGjore(lager: lager, iDag: iDag, meg: meg) }
                .tabItem { Label("Å gjøre", systemImage: "checkmark.circle") }
            NavigationStack { Grafer(lager: lager, iDag: iDag) }
                .tabItem { Label("Grafer", systemImage: "chart.bar") }
        }
        .task { await lager.synk() }
    }
}

struct RomListe: View {
    let lager: Lager, iDag: Dag, meg: Person
    var body: some View {
        List {
            ForEach(lager.innhold.rom) { rom in
                NavigationLink(destination: RomDetalj(lager: lager, iDag: iDag, meg: meg, rom: rom)) {
                    VStack(alignment: .leading) {
                        Text(rom.navn)
                        Text("\(Regler.aaGjore(lager.innhold.oppgaver, iDag: iDag).filter { $0.romId == rom.id }.count) oppgaver bør gjøres")
                    }
                }
            }
        }
        .navigationTitle("Rom")
    }
}

struct OppgaveRad: View {
    let lager: Lager, iDag: Dag, meg: Person, oppgave: Oppgave
    let gjort: (Oppgave) -> Void
    var body: some View {
        HStack {
            Button {
                gjort(oppgave)
            } label: {
                Image(systemName: "checkmark.circle")
            }
            .accessibilityLabel("Gjort: \(oppgave.navn)")
            NavigationLink(destination: OppgaveDetalj(lager: lager, iDag: iDag, oppgave: oppgave)) {
                VStack(alignment: .leading) {
                    Text(oppgave.navn)
                    Text(Regler.statusTekst(oppgave, iDag: iDag))
                    Maaler(oppgave: oppgave, iDag: iDag)
                }
            }
        }
    }
}

struct Maaler: View {
    let oppgave: Oppgave, iDag: Dag
    var body: some View {
        let d = Regler.dagerIgjen(oppgave, iDag: iDag) ?? 0
        let frakt = oppgave.intervallDager > 0 ? min(1, max(0, Double(d) / Double(oppgave.intervallDager))) : 0
        ZStack(alignment: .leading) {
            Capsule().fill(Color.gray).frame(width: 120, height: 6)
            if frakt > 0 {
                Capsule().fill(Color.accentColor).frame(width: 120 * frakt, height: 6)
            }
        }
        .frame(width: 120, height: 6)
    }
}

struct AngreBoble: View {
    let lager: Lager, gjortId: String
    let fjern: () -> Void
    var body: some View {
        HStack {
            Text("Gjort")
            Spacer()
            Button("Angre") {
                fjern()
                Task {
                    lager.angre(gjortId)
                    await lager.synk()
                }
            }
        }
        .padding()
        .background(Color.gray)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .padding(.horizontal)
    }
}

struct RomDetalj: View {
    let lager: Lager, iDag: Dag, meg: Person, rom: Rom
    @State var visNy = false
    @State var sistGjortId: String?
    var body: some View {
        VStack {
            List {
                ForEach(lager.innhold.oppgaver.filter { $0.romId == rom.id }) { oppgave in
                    OppgaveRad(lager: lager, iDag: iDag, meg: meg, oppgave: oppgave) { o in
                        Task {
                            let g = lager.gjort(o.id, meg, iDag)
                            sistGjortId = g.id
                            await lager.synk()
                        }
                    }
                }
            }
            if let id = sistGjortId {
                AngreBoble(lager: lager, gjortId: id) { sistGjortId = nil }
            }
        }
        .navigationTitle(rom.navn)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button { visNy = true } label: {
                    Label("Ny oppgave", systemImage: "plus")
                }
                .accessibilityLabel("Ny oppgave")
            }
        }
        .sheet(isPresented: $visNy) {
            NyOppgave(lager: lager, romId: rom.id)
        }
    }
}

struct NyOppgave: View {
    let lager: Lager, romId: String
    @Environment(\.dismiss) var dismiss
    @State var navn = ""
    var body: some View {
        Form {
            TextField("Navn", text: $navn)
            Button("Lagre") {
                let t = navn.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !t.isEmpty else { return }
                let o = Oppgave(id: UUID().uuidString, romId: romId, navn: t, intervallDager: 7)
                Task {
                    lager.nyOppgave(o)
                    await lager.synk()
                }
                dismiss()
            }
            Button("Avbryt") { dismiss() }
        }
        .navigationTitle("Ny oppgave")
    }
}

struct OppgaveDetalj: View {
    let lager: Lager, iDag: Dag, oppgave: Oppgave
    @State var navn: String
    @State var intervall: Int
    @State var innsats: Int
    @State var hvem: Hvem
    @State var pauset: Bool
    init(lager: Lager, iDag: Dag, oppgave: Oppgave) {
        self.lager = lager; self.iDag = iDag; self.oppgave = oppgave
        _navn = State(initialValue: oppgave.navn)
        _intervall = State(initialValue: max(1, oppgave.intervallDager))
        _innsats = State(initialValue: oppgave.innsats)
        _hvem = State(initialValue: oppgave.hvem)
        _pauset = State(initialValue: oppgave.pauset)
    }
    var body: some View {
        VStack {
            if let g = lager.innhold.gjort.filter { $0.oppgaveId == oppgave.id }.max(by: { $0.dato < $1.dato }) {
                Text("Sist gjort \(g.dato.description) av \(g.person.navn)")
            } else if let s = oppgave.sistGjort {
                Text("Sist gjort \(s.description)")
            } else {
                Text("Aldri gjort")
            }
            Form {
                TextField("Navn", text: $navn)
                    .onChange(of: navn) { _, ny in
                        Task { lager.endreOppgave(oppgave.id, [.navn(ny)]); await lager.synk() }
                    }
                Stepper(value: $intervall) {
                    Text("Intervall: \(intervall) dager")
                }
                .onChange(of: intervall) { _, ny in
                    if ny < 1 { intervall = 1; return }
                    Task { lager.endreOppgave(oppgave.id, [.intervallDager(ny)]); await lager.synk() }
                }
                Picker("Innsats", selection: $innsats) {
                    Text("Lett").tag(1)
                    Text("Middels").tag(2)
                    Text("Tung").tag(3)
                }
                .onChange(of: innsats) { _, ny in
                    Task { lager.endreOppgave(oppgave.id, [.innsats(ny)]); await lager.synk() }
                }
                Picker("Hvem", selection: $hvem) {
                    Text("Begge").tag(Hvem.begge)
                    Text("Annenhver").tag(Hvem.annenhver)
                    Text("Anna").tag(Hvem.anna)
                    Text("Bjørn").tag(Hvem.bjorn)
                }
                .onChange(of: hvem) { _, ny in
                    Task { lager.endreOppgave(oppgave.id, [.hvem(ny)]); await lager.synk() }
                }
                Toggle("På pause", isOn: $pauset)
                    .onChange(of: pauset) { _, ny in
                        Task { lager.endreOppgave(oppgave.id, [.pauset(ny)]); await lager.synk() }
                    }
            }
        }
        .navigationTitle(oppgave.navn)
    }
}

struct AAGjore: View {
    let lager: Lager, iDag: Dag, meg: Person
    @State var valg = "Alle"
    @State var sistGjortId: String?
    var body: some View {
        VStack {
            Picker("", selection: $valg) {
                Text("Alle").tag("Alle")
                Text("Anna").tag("Anna")
                Text("Bjørn").tag("Bjørn")
            }
            .pickerStyle(.segmented)
            List {
                ForEach(Regler.aaGjore(lager.innhold.oppgaver, iDag: iDag, bare: valg == "Anna" ? .anna : valg == "Bjørn" ? .bjorn : nil)) { oppgave in
                    OppgaveRad(lager: lager, iDag: iDag, meg: meg, oppgave: oppgave) { o in
                        Task {
                            let g = lager.gjort(o.id, meg, iDag)
                            sistGjortId = g.id
                            await lager.synk()
                        }
                    }
                }
            }
            if let id = sistGjortId {
                AngreBoble(lager: lager, gjortId: id) { sistGjortId = nil }
            }
        }
        .navigationTitle("Å gjøre")
    }
}

struct DagGraf: View {
    let data: [DagSum]
    var body: some View {
        HStack(alignment: .bottom, spacing: 4) {
            ForEach(data, id: \.dag) { s in
                VStack(alignment: .center, spacing: 2) {
                    Rectangle().fill(Color.green).frame(width: 16, height: Double(s.bjorn) * 10)
                    Rectangle().fill(Color.blue).frame(width: 16, height: Double(s.anna) * 10)
                    Text("\(s.dag)").font(.caption2)
                }
            }
        }
    }
}

struct Grafer: View {
    let lager: Lager, iDag: Dag
    @State var aar: Int
    @State var maaned: Int
    init(lager: Lager, iDag: Dag) {
        self.lager = lager; self.iDag = iDag
        _aar = State(initialValue: iDag.aar)
        _maaned = State(initialValue: iDag.maaned)
    }
    var navn: String {
        ["januar", "februar", "mars", "april", "mai", "juni", "juli", "august", "september", "oktober", "november", "desember"][maaned - 1] + " \(aar)"
    }
    var body: some View {
        let per = Regler.perDag(lager.innhold.gjort, aar: aar, maaned: maaned)
        let sam = Regler.samlet(lager.innhold.gjort, aar: aar, maaned: maaned)
        ScrollView {
            VStack(alignment: .leading) {
                Text("Anna \(per.map { $0.anna }.sum())")
                Text("Bjørn \(per.map { $0.bjorn }.sum())")
                Text("Per dag")
                DagGraf(data: per)
                Text("Samlet i måneden")
                DagGraf(data: sam)
            }
            .padding()
        }
        .navigationTitle(navn)
        .toolbar {
            ToolbarItem(placement: .navigationBarLeading) {
                Button("Forrige måned") {
                    if maaned == 1 { aar -= 1; maaned = 12 } else { maaned -= 1 }
                }
                .accessibilityLabel("Forrige måned")
            }
            ToolbarItem(placement: .navigationBarTrailing) {
                Button("Neste måned") {
                    if maaned == 12 { aar += 1; maaned = 1 } else { maaned += 1 }
                }
                .accessibilityLabel("Neste måned")
            }
        }
    }
}

private extension Array<Int> {
    func sum() -> Int { reduce(0, +) }
}
