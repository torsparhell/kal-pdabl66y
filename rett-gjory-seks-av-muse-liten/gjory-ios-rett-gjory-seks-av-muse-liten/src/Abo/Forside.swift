import SwiftUI
import Charts
struct Forside: View {
    let lager: Lager, iDag: Dag, meg: Person
    @State private var angre: Gjort?
    var body: some View {
        TabView {
            Tab("Rom", systemImage: "house") { NavigationStack { List(lager.innhold.rom) { r in NavigationLink(value: r) { LabeledContent(r.navn, value: "\(Regler.aaGjore(i(r), iDag: iDag).count) bør gjøres") } }.navigationTitle("Rom").navigationDestination(for: Rom.self) { r in Rommet(lager: lager, rom: r, iDag: iDag, kryss: kryss, synk: synk) } } }
            Tab("Å gjøre", systemImage: "checklist") { NavigationStack { AaGjore(lager: lager, iDag: iDag, kryss: kryss, synk: synk) } }
            Tab("Grafer", systemImage: "chart.bar") { NavigationStack { Grafer(gjort: lager.innhold.gjort, aar: iDag.aar, maaned: iDag.maaned) } }
        }
        .overlay(alignment: .bottom) { if let g = angre { HStack { Text("Krysset av"); Button("Angre") { lager.angre(g.id); angre = nil; synk() }.buttonStyle(.bordered) }.padding().background(.regularMaterial, in: .capsule).padding(.bottom, 70) } }
        .task { _ = await lager.synk() }
    }
    private func i(_ r: Rom) -> [Oppgave] { lager.innhold.oppgaver.filter { $0.romId == r.id && !$0.slettet } }
    private func synk() { Task { _ = await lager.synk() } }
    private func kryss(_ o: Oppgave) { angre = lager.gjort(o.id, meg, iDag); synk() }
}
struct Rad: View { let o: Oppgave, iDag: Dag, kryss: (Oppgave) -> Void
    var body: some View { HStack { VStack(alignment: .leading) { Text(o.navn); Text(Regler.statusTekst(o, iDag: iDag)).font(.caption).foregroundStyle(.secondary); ProgressView(value: min(1, max(0, Double(Regler.dagerIgjen(o, iDag: iDag) ?? 0) / Double(max(1, o.intervallDager))))) }; Button { kryss(o) } label: { Image(systemName: "checkmark.circle").font(.title2) }.accessibilityLabel("Gjort: \(o.navn)") } } }
struct Rommet: View { let lager: Lager, rom: Rom, iDag: Dag, kryss: (Oppgave) -> Void, synk: () -> Void
    @State private var ny = false; @State private var navn = ""
    var body: some View {
        List(lager.innhold.oppgaver.filter { $0.romId == rom.id && !$0.slettet }) { o in
            HStack {
                NavigationLink {
                    Oppgaven(lager: lager, id: o.id, synk: synk)
                } label: {
                    VStack(alignment: .leading) {
                        Text(o.navn)
                        Text(Regler.statusTekst(o, iDag: iDag)).font(.caption).foregroundStyle(.secondary)
                        ProgressView(value: min(1, max(0, Double(Regler.dagerIgjen(o, iDag: iDag) ?? 0) / Double(max(1, o.intervallDager)))))
                    }
                }
                Button {
                    kryss(o)
                } label: {
                    Image(systemName: "checkmark.circle").font(.title2)
                }
                .accessibilityLabel("Gjort: \(o.navn)")
            }
        }
        .navigationTitle(rom.navn)
            .toolbar { Button("Ny oppgave", systemImage: "plus") { navn = ""; ny = true } }
            .sheet(isPresented: $ny) { NavigationStack { Form { TextField("Navn", text: $navn) }.navigationTitle("Ny oppgave").toolbar { ToolbarItem(placement: .cancellationAction) { Button("Avbryt") { ny = false } }; ToolbarItem(placement: .confirmationAction) { Button("Lagre") { lager.nyOppgave(Oppgave(id: UUID().uuidString, romId: rom.id, navn: navn, intervallDager: 7)); synk(); ny = false } } } } }
    } }
struct Oppgaven: View { let lager: Lager, id: String, synk: () -> Void
    var body: some View { if let o = lager.innhold.oppgaver.first(where: { $0.id == id }) { let siste = lager.innhold.gjort.filter { $0.oppgaveId == id }.max(by: { $0.dato < $1.dato }); Form {
        TextField("Navn", text: Binding(get: { o.navn }, set: { sett(.navn($0)) })); Stepper("Hver \(o.intervallDager). dag", value: Binding(get: { o.intervallDager }, set: { sett(.intervallDager($0)) }), in: 1...365)
        Stepper("Innsats \(o.innsats)", value: Binding(get: { o.innsats }, set: { sett(.innsats($0)) }), in: 1...3)
        Picker("Hvem", selection: Binding(get: { o.hvem }, set: { sett(.hvem($0)) })) { Text("Begge").tag(Hvem.begge); Text("Annehver").tag(Hvem.annenhver); Text("Anna").tag(Hvem.anna); Text("Bjørn").tag(Hvem.bjorn) }.pickerStyle(.segmented)
        Toggle("Pause", isOn: Binding(get: { o.pauset }, set: { sett(.pauset($0)) }))
        if let siste { Text("Sist gjort \(siste.dato.description) av \(siste.person.navn)") } else if let s = o.sistGjort { Text("Sist gjort \(s.description)") } else { Text("Aldri gjort") } }.navigationTitle(o.navn) } }
    private func sett(_ f: Felt) { lager.endreOppgave(id, [f]); synk() } }
struct AaGjore: View { let lager: Lager, iDag: Dag, kryss: (Oppgave) -> Void, synk: () -> Void; @State private var bare: Person?
    var body: some View {
        List {
            Picker("Hvem", selection: $bare) { Text("Alle").tag(Person?.none); ForEach(Person.allCases, id: \.self) { Text($0.navn).tag(Person?.some($0)) } }.pickerStyle(.segmented)
            ForEach(Regler.aaGjore(lager.innhold.oppgaver, iDag: iDag, bare: bare)) { o in
                HStack {
                    NavigationLink {
                        Oppgaven(lager: lager, id: o.id, synk: synk)
                    } label: {
                        VStack(alignment: .leading) {
                            Text(o.navn)
                            Text(Regler.statusTekst(o, iDag: iDag)).font(.caption).foregroundStyle(.secondary)
                            ProgressView(value: min(1, max(0, Double(Regler.dagerIgjen(o, iDag: iDag) ?? 0) / Double(max(1, o.intervallDager)))))
                        }
                    }
                    Button {
                        kryss(o)
                    } label: {
                        Image(systemName: "checkmark.circle").font(.title2)
                    }
                    .accessibilityLabel("Gjort: \(o.navn)")
                }
            }
        }
        .navigationTitle("Å gjøre")
    } }
struct Grafer: View { let gjort: [Gjort]; @State var aar: Int; @State var maaned: Int
    private static let navn = ["januar", "februar", "mars", "april", "mai", "juni", "juli", "august", "september", "oktober", "november", "desember"]
    var body: some View { let p = Regler.perDag(gjort, aar: aar, maaned: maaned), s = Regler.samlet(gjort, aar: aar, maaned: maaned)
        List { HStack { Button("Forrige måned", systemImage: "chevron.left") { flytt(-1) }; Spacer(); Text("\(Self.navn[maaned - 1]) \(String(aar))"); Spacer(); Button("Neste måned", systemImage: "chevron.right") { flytt(1) } }.labelStyle(.iconOnly).buttonStyle(.borderless)
            HStack { Text("Anna \(p.reduce(0) { $0 + $1.anna })"); Spacer(); Text("Bjørn \(p.reduce(0) { $0 + $1.bjorn })") }; Section("Per dag") { graf(p) }; Section("Samlet i måneden") { graf(s) } }.navigationTitle("Grafer") }
    private func graf(_ d: [DagSum]) -> some View { Chart(d, id: \.dag) { BarMark(x: .value("Dag", $0.dag), y: .value("Antall", $0.anna)).foregroundStyle(.teal); BarMark(x: .value("Dag", $0.dag), y: .value("Antall", $0.bjorn)).foregroundStyle(.indigo) }.frame(height: 120) }
    private func flytt(_ n: Int) { maaned += n; if maaned < 1 { maaned = 12; aar -= 1 }; if maaned > 12 { maaned = 1; aar += 1 } } }
