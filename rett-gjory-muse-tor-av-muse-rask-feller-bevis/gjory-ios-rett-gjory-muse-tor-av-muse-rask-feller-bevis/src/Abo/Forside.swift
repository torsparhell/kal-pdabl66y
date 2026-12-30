import SwiftUI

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
        .onAppear { Task { await lager.synk() } }
    }
}

private func synkEtter(_ lager: Lager) { Task { await lager.synk() } }

struct Maeler: View {
    let fraksjon: Double
    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.gray).frame(height: 8)
                Capsule().fill(Color.blue).frame(width: geo.size.width * fraksjon, height: 8)
            }
        }
        .frame(height: 8)
    }
}

struct OppgaveRad: View {
    let oppgave: Oppgave, lager: Lager, iDag: Dag, meg: Person
    let velg: () -> Void, gjor: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Button(action: velg) { Text(oppgave.navn).font(.headline).foregroundStyle(.primary) }
                    .buttonStyle(.borderless)
                Spacer()
                Button(action: gjor) {
                    Label("Gjort", systemImage: "checkmark")
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Gjort: \(oppgave.navn)")
            }
            Text(Regler.statusTekst(oppgave, iDag: iDag)).foregroundStyle(.secondary)
            let d = Regler.dagerIgjen(oppgave, iDag: iDag) ?? 0
            Maeler(fraksjon: max(0, min(1, Double(d) / Double(max(oppgave.intervallDager, 1)))))
        }
    }
}

struct RomListe: View {
    let lager: Lager, iDag: Dag, meg: Person
    @State var valgtRomId: String?
    var body: some View {
        List {
            ForEach(lager.innhold.rom) { rom in
                let antall = Regler.aaGjore(lager.innhold.oppgaver, iDag: iDag).filter { $0.romId == rom.id }.count
                Button { valgtRomId = rom.id } label: {
                    HStack {
                        Text(rom.navn).font(.headline).foregroundStyle(.primary)
                        Spacer()
                        Text(antall == 1 ? "1 oppgave bør gjøres" : "\(antall) oppgaver bør gjøres").foregroundStyle(.secondary)
                    }
                }
                .buttonStyle(.plain)
                .foregroundStyle(.primary)
            }
        }
        .navigationTitle("Rom")
        .refreshable { await lager.synk() }
        .navigationDestination(item: $valgtRomId) { id in
            if let rom = lager.innhold.rom.first(where: { $0.id == id }) {
                RomDetalj(rom: rom, lager: lager, iDag: iDag, meg: meg)
            }
        }
    }
}

struct RomDetalj: View {
    let rom: Rom, lager: Lager, iDag: Dag, meg: Person
    @State var valgtOppgaveId: String?
    @State var sisteGjort: Gjort?
    @State var sisteNavn: String = ""
    @State var visNy: Bool = false
    var body: some View {
        List {
            ForEach(lager.innhold.oppgaver.filter { $0.romId == rom.id && !$0.slettet }) { oppgave in
                OppgaveRad(oppgave: oppgave, lager: lager, iDag: iDag, meg: meg,
                    velg: { valgtOppgaveId = oppgave.id },
                    gjor: {
                        let g = lager.gjort(oppgave.id, meg, iDag)
                        sisteGjort = g; sisteNavn = oppgave.navn; synkEtter(lager)
                    })
            }
        }
        .navigationTitle(rom.navn)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { visNy = true } label: { Label("Ny oppgave", systemImage: "plus") }
                    .accessibilityLabel("Ny oppgave")
            }
        }
        .navigationDestination(item: $valgtOppgaveId) { id in
            OppgaveDetalj(lager: lager, oppgaveId: id, iDag: iDag)
        }
        .sheet(isPresented: $visNy) {
            NavigationStack {
                NyOppgaveSkjema(romId: rom.id, lager: lager)
                    .navigationTitle("Ny oppgave")
            }
        }
        .overlay(alignment: .bottom) {
            if let g = sisteGjort {
                HStack {
                    Text("Gjort: \(sisteNavn)")
                    Button("Angre") {
                        lager.angre(g.id); sisteGjort = nil; synkEtter(lager)
                    }
                }
                .padding()
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
                .padding(.bottom, 16)
            }
        }
    }
}

struct NyOppgaveSkjema: View {
    let romId: String, lager: Lager
    @State var navn: String = ""
    @Environment(\.dismiss) var lukk
    var body: some View {
        Form {
            TextField("Navn", text: $navn)
        }
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Lagre") {
                    if !navn.isEmpty {
                        lager.nyOppgave(Oppgave(id: UUID().uuidString, romId: romId, navn: navn, intervallDager: 1))
                        synkEtter(lager)
                    }
                    lukk()
                }
            }
            ToolbarItem(placement: .cancellationAction) {
                Button("Avbryt") { lukk() }
            }
        }
        .scrollDismissesKeyboard(.interactively)
    }
}

private func norskDato(_ d: Dag) -> String {
    let navn = ["januar", "februar", "mars", "april", "mai", "juni", "juli", "august", "september", "oktober", "november", "desember"][d.maaned - 1]
    return "\(d.dag). \(navn) \(String(d.aar))"
}

struct OppgaveDetalj: View {
    let lager: Lager, oppgaveId: String, iDag: Dag
    var body: some View {
        if let oppgave = lager.innhold.oppgaver.first(where: { $0.id == oppgaveId }) {
            Form {
                Section {
                    TextField("Navn", text: Binding(get: { oppgave.navn }, set: { nv in
                        if nv != oppgave.navn { lager.endreOppgave(oppgave.id, [.navn(nv)]); synkEtter(lager) }
                    }))
                }
                Section {
                    Stepper(value: Binding(get: { oppgave.intervallDager }, set: { nv in
                        if nv != oppgave.intervallDager { lager.endreOppgave(oppgave.id, [.intervallDager(nv)]); synkEtter(lager) }
                    }), in: 1...365) {
                        HStack { Text("Intervall"); Text("\(oppgave.intervallDager) dager") }
                    }
                    Picker("Innsats", selection: Binding(get: { oppgave.innsats }, set: { nv in
                        if nv != oppgave.innsats { lager.endreOppgave(oppgave.id, [.innsats(nv)]); synkEtter(lager) }
                    })) {
                        Text("Lett").tag(1); Text("Middels").tag(2); Text("Tung").tag(3)
                    }
                    Picker("Hvem", selection: Binding(get: { oppgave.hvem }, set: { nv in
                        if nv != oppgave.hvem { lager.endreOppgave(oppgave.id, [.hvem(nv)]); synkEtter(lager) }
                    })) {
                        Text("Begge").tag(Hvem.begge); Text("Annenhver").tag(Hvem.annenhver); Text("Anna").tag(Hvem.anna); Text("Bjørn").tag(Hvem.bjorn)
                    }
                    Toggle("På pause", isOn: Binding(get: { oppgave.pauset }, set: { nv in
                        if nv != oppgave.pauset { lager.endreOppgave(oppgave.id, [.pauset(nv)]); synkEtter(lager) }
                    }))
                }
                Section {
                    let sist = lager.innhold.gjort.filter { $0.oppgaveId == oppgave.id }.max(by: { $0.dato < $1.dato })
                    if let sist {
                        Text(verbatim: "Sist gjort: \(norskDato(sist.dato))")
                        Text("Av: \(sist.person.navn)")
                    } else if let d = oppgave.sistGjort {
                        Text(verbatim: "Sist gjort: \(norskDato(d))")
                    } else {
                        Text("Aldri gjort")
                    }
                }
            }
            .navigationTitle(oppgave.navn)
            .scrollDismissesKeyboard(.interactively)
        } else {
            VStack { Text("Oppgave"); Text("Oppgaven finnes ikke.") }
        }
    }
}

struct AaGjore: View {
    let lager: Lager, iDag: Dag, meg: Person
    @State var valg: Int = 0
    @State var valgtOppgaveId: String?
    @State var sisteGjort: Gjort?
    @State var sisteNavn: String = ""
    var body: some View {
        List {
            Section {
                Picker("Valg", selection: $valg) {
                    Text("Alle").tag(0); Text("Anna").tag(1); Text("Bjørn").tag(2)
                }
                .pickerStyle(.segmented)
            }
            ForEach(Regler.aaGjore(lager.innhold.oppgaver, iDag: iDag, bare: valg == 1 ? .anna : valg == 2 ? .bjorn : nil)) { oppgave in
                OppgaveRad(oppgave: oppgave, lager: lager, iDag: iDag, meg: meg,
                    velg: { valgtOppgaveId = oppgave.id },
                    gjor: {
                        let g = lager.gjort(oppgave.id, meg, iDag)
                        sisteGjort = g; sisteNavn = oppgave.navn; synkEtter(lager)
                    })
            }
        }
        .navigationTitle("Å gjøre")
        .navigationDestination(item: $valgtOppgaveId) { id in
            OppgaveDetalj(lager: lager, oppgaveId: id, iDag: iDag)
        }
        .overlay(alignment: .bottom) {
            if let g = sisteGjort {
                HStack {
                    Text("Gjort: \(sisteNavn)")
                    Button("Angre") {
                        lager.angre(g.id); sisteGjort = nil; synkEtter(lager)
                    }
                }
                .padding()
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
                .padding(.bottom, 16)
            }
        }
    }
}

struct DagGraf: View {
    let data: [DagSum]
    var body: some View {
        let maks = max(data.map { $0.anna + $0.bjorn }.max() ?? 0, 1)
        GeometryReader { geo in
            let bredde = data.isEmpty ? 0 : max(0, (geo.size.width - Double(2 * (data.count - 1))) / Double(data.count))
            HStack(alignment: .bottom, spacing: 2) {
                ForEach(data, id: \.dag) { s in
                    VStack(spacing: 0) {
                        Rectangle().fill(Color.green).frame(width: bredde, height: Double(s.bjorn) / Double(maks) * 160)
                        Rectangle().fill(Color.blue).frame(width: bredde, height: Double(s.anna) / Double(maks) * 160)
                    }
                }
            }
        }
        .frame(height: 160)
    }
}

struct Grafer: View {
    let lager: Lager, iDag: Dag
    @State var offset: Int = 0
    var body: some View {
        let total = iDag.aar * 12 + (iDag.maaned - 1) + offset
        let aar = total / 12, maaned = total % 12 + 1
        let navn = ["januar", "februar", "mars", "april", "mai", "juni", "juli", "august", "september", "oktober", "november", "desember"][maaned - 1]
        let per = Regler.perDag(lager.innhold.gjort, aar: aar, maaned: maaned)
        let sam = Regler.samlet(lager.innhold.gjort, aar: aar, maaned: maaned)
        let annaSum = per.reduce(0) { $0 + $1.anna }
        let bjornSum = per.reduce(0) { $0 + $1.bjorn }
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
            HStack {
                Button { offset -= 1 } label: { Label("Forrige måned", systemImage: "chevron.left") }
                    .accessibilityLabel("Forrige måned")
                Spacer()
                Text(verbatim: "\(navn) \(aar)").font(.headline)
                Spacer()
                Button { offset += 1 } label: { Label("Neste måned", systemImage: "chevron.right") }
                    .accessibilityLabel("Neste måned")
            }
            Text("Anna \(annaSum)").foregroundStyle(.blue)
            Text("Bjørn \(bjornSum)").foregroundStyle(.green)
            Text("Per dag").font(.headline)
            DagGraf(data: per)
            Text("Samlet i måneden").font(.headline)
            DagGraf(data: sam)
            }
        }
        .padding()
        .navigationTitle("Grafer")
    }
}
