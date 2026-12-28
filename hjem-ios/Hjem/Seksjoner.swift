// Delt mellom Mac og iPhone fra 20.12.2026 (Tor sa ja): lå før i hjem-mac/HjemMac.
import SwiftUI
import Charts
import Felles

// MARK: - Kalender

struct KalenderView: View {
    @EnvironmentObject var data: MacData

    var body: some View {
        let idag = Calendar.current.startOfDay(for: Date())
        let dager: [Date: [Hendelse]] = Dictionary(uniqueKeysWithValues: (0..<7).compactMap { n -> (Date, [Hendelse])? in
            guard let dag = Calendar.current.date(byAdding: .day, value: n, to: idag) else { return nil }
            let h = data.hendelser.filter { $0.gjelder(dag) && !$0.nattRest(dag) }
            return h.isEmpty ? nil : (dag, h)
        })
        List {
            if data.kalenderTilgang == false {
                ContentUnavailableView {
                    Label("Ingen tilgang til kalenderen", systemImage: "calendar.badge.exclamationmark")
                } description: {
                    Text("Gi Hjem tilgang i Systeminnstillinger → Personvern og sikkerhet → Kalendere.")
                } actions: {
                    Button("Åpne Innstillinger") {
                        #if os(macOS)
                        if let u = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars") { NSWorkspace.shared.open(u) }
                        #else
                        if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) }
                        #endif
                    }
                }
            } else if data.hendelser.isEmpty {
                ContentUnavailableView("Ingenting de neste sju dagene", systemImage: "calendar")
            }
            ForEach(dager.keys.sorted(), id: \.self) { dag in
                Section(Calendar.current.isDateInToday(dag) ? "I dag" : Calendar.current.isDateInTomorrow(dag) ? "I morgen" : Dato.overskrift(dag)) {
                    ForEach(dager[dag] ?? []) { h in
                        HStack(alignment: .top, spacing: 10) {
                            RoundedRectangle(cornerRadius: 2).fill(h.farge).frame(width: 4)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(h.tittel).font(.body.weight(.medium))
                                Text(tidTekst(h, dag) + " · " + h.kalender)
                                    .font(.callout).foregroundStyle(.secondary)
                            }
                        }
                        .padding(.vertical, 2)
                    }
                }
            }
        }
        .listStyle(.inset)
        .navigationTitle("Kalender")
        .navigationSubtitle("Neste sju dager")
    }

    private func tidTekst(_ h: Hendelse, _ dag: Date) -> String {
        if h.heleDagen(dag) { return "Hele dagen" }
        let kl = { (d: Date) in d.formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits).locale(Dato.norsk)) }
        if h.starterFor(dag) { return "til kl. " + kl(h.slutt) }
        if !Calendar.current.isDate(h.slutt, inSameDayAs: dag) { return "fra kl. " + kl(h.start) }
        return kl(h.start) + "–" + kl(h.slutt)
    }
}

// MARK: - Gjøremål

struct OppgaveRad: View {
    @EnvironmentObject var data: MacData
    var o: Oppgave
    var body: some View {
        HStack {
            Toggle(isOn: Binding(get: { false }, set: { if $0 { Task { await data.fullfor(o) } } })) { Text(o.t) }
                .avkrysning()
            Spacer()
            if let d = o.d {
                Text(Dato.fristTekst(d)).font(.callout).foregroundStyle(d <= Dato.idag ? Color.orange : Color.secondary)
            }
        }
        .contextMenu {
            Button("Gjort") { Task { await data.fullfor(o) } }
            if data.festede.ids.contains(o.id) {
                Button("Ta bort fra huben") { Task { await data.fest(o.id, false) } }
            }
        }
    }
}

struct GjoremalView: View {
    @EnvironmentObject var data: MacData
    @State private var visFest = false

    var body: some View {
        List {
            if data.oppgaver.isEmpty {
                ContentUnavailableView("Ingen gjøremål på huben nå", systemImage: "checkmark.circle",
                                       description: Text("Hjem-oppgaver med frist i dag og oppgaver du fester, vises her. Krysser du av, krysses de av i gjørelista."))
            }
            ForEach(data.oppgaver) { OppgaveRad(o: $0) }
        }
        .listStyle(.inset)
        .refreshable { await data.lastOppgaver() }   // dra for å oppdatere (gk-hjem-04)
        .navigationTitle("Gjøremål")
        .toolbar {
            ToolbarItem {
                Button { visFest = true } label: { Label("Fest oppgaver", systemImage: "pin") }
                    .help("Velg oppgaver fra gjørelista som skal vises på huben")
            }
        }
        .sheet(isPresented: $visFest) { FestArk() }
    }
}

struct FestArk: View {
    @EnvironmentObject var data: MacData
    @Environment(\.dismiss) private var dismiss
    @State private var alle: [Oppgave] = []
    @State private var sok = ""
    @State private var henter = true
    @State private var feilkode: String?

    private func hent() async {
        henter = true; feilkode = nil
        do { alle = try await data.alleApneOppgaver() }
        catch where erAvbrutt(error) {}
        catch {
            feilkode = hjemFeilkode(error)
            Feillogg.logg("gjoremal.fest", "Fikk ikke hentet oppgavene (\(hjemFeilkode(error)))", feil: error)
        }
        henter = false
    }

    @ViewBuilder private var tilstand: some View {
        if henter {
            ProgressView()
        } else if let feilkode {
            Label("Fikk ikke hentet oppgavene (\(feilkode))", systemImage: "exclamationmark.icloud").foregroundStyle(.secondary)
            Button("Prøv igjen", systemImage: "arrow.clockwise") { Task { await hent() } }
        } else if filtrert.isEmpty {
            Text(sok.isEmpty ? "Ingen åpne oppgaver." : "Ingen treff.").foregroundStyle(.secondary)
        }
    }

    private var visHjem: some View {
        Toggle("Vis hjem-oppgaver med frist i dag", isOn: Binding(get: { data.festede.hjem != false },
                                                                   set: { v in Task { await data.visHjemOppgaver(v) } }))
    }
    private var rader: some View {
        ForEach(filtrert) { o in
            Toggle(isOn: Binding(get: { data.festede.ids.contains(o.id) }, set: { v in Task { await data.fest(o.id, v) } })) {
                VStack(alignment: .leading) {
                    Text(o.t)
                    Text([o.p, o.d.map { Dato.fristTekst($0) }].compactMap { $0 }.joined(separator: " · "))
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            .avkrysning()
        }
    }

    var body: some View {
        #if os(iOS)
        // iPhone: vanlig ark med søk og «Ferdig» i verktøylinja, uten fast bredde (gk-hjem-13: 520 pt ble kuttet).
        NavigationStack {
            List {
                Section { visHjem }
                Section("Fest oppgaver fra gjørelista") {
                    tilstand
                    rader
                }
            }
            .searchable(text: $sok, prompt: "Søk i åpne oppgaver")
            .navigationTitle("Oppgaver på huben")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Ferdig") { dismiss() } } }
        }
        .overlay(alignment: .top) { Feilbanner().environmentObject(Store.shared) }
        .task { await hent() }
        #else
        VStack(alignment: .leading, spacing: 12) {
            Text("Oppgaver på huben").font(.title2.bold())
            visHjem
            TextField("Søk i åpne oppgaver", text: $sok).textFieldStyle(.roundedBorder)
            List {
                tilstand
                rader
            }
            .frame(minHeight: 320)
            HStack { Spacer(); Button("Ferdig") { dismiss() }.keyboardShortcut(.defaultAction) }
        }
        .padding(22)
        .frame(width: 520, height: 560)
        .overlay(alignment: .top) { Feilbanner().environmentObject(Store.shared) }
        .task { await hent() }
        #endif
    }

    private var filtrert: [Oppgave] {
        let q = sok.lowercased()
        return alle.filter { q.isEmpty || $0.t.lowercased().contains(q) }
            .sorted { (data.festede.ids.contains($0.id) ? 0 : 1) < (data.festede.ids.contains($1.id) ? 0 : 1) }
    }
}

/// Feilsiden når noe ikke lar seg hente: hva, feilkoden og en ekte «Prøv igjen»-knapp.
struct FeilSide: View {
    var tittel: String
    var ikon: String
    var tekst: String
    var prov: () async -> Void
    var body: some View {
        ContentUnavailableView {
            Label(tittel, systemImage: ikon)
        } description: {
            Text(tekst)
        } actions: {
            Button("Prøv igjen", systemImage: "arrow.clockwise") { Task { await prov() } }
                .buttonStyle(.borderedProminent)
        }
    }
}

// MARK: - Sparing

struct SparingGraf: View {
    var historikk: [SparingData.Punkt]
    var detaljert = false
    var body: some View {
        // Flaten må starte på bunnen av utsnittet: en AreaMark uten yStart går fra 0, og da zoomet ikke grafen inn
        let lav = historikk.map(\.sum).min() ?? 0, hoy = historikk.map(\.sum).max() ?? 0
        let luft = max((hoy - lav) * 0.1, 1)
        let bunn = max(0, lav - luft)
        Chart(historikk) { p in
            AreaMark(x: .value("Dato", p.dag), yStart: .value("Kroner", bunn), yEnd: .value("Kroner", p.sum))
                .foregroundStyle(.green.gradient.opacity(0.25))
                .interpolationMethod(.monotone)
            LineMark(x: .value("Dato", p.dag), y: .value("Kroner", p.sum))
                .foregroundStyle(.green)
                .interpolationMethod(.monotone)
        }
        .chartYScale(domain: bunn...(hoy + luft))
        .chartXAxis(detaljert ? .automatic : .hidden)
        .chartYAxis(detaljert ? .automatic : .hidden)
        // Månedene ble kuttet med de største skriftstørrelsene
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .environment(\.locale, Dato.norsk)
    }
}

struct MalRad: View {
    @EnvironmentObject var data: MacData
    var mal: Sparemal

    var body: some View {
        let naa = data.saldo(mal.konto)
        let mnd = data.trend(mal.konto)
        let v = vurdering(naa: naa, mnd: mnd)
        let tekst = v.0, iRute = v.1
        VStack(alignment: .leading, spacing: 4) {
            // Får ikke navn og beløp plass på én linje, står beløpet under navnet – det deles aldri
            ViewThatFits(in: .horizontal) {
                HStack { navn; Spacer(); belop(naa) }
                VStack(alignment: .leading, spacing: 2) { navn.fixedSize(horizontal: false, vertical: true); belop(naa) }
            }
            ProgressView(value: min(1, max(0, naa / max(mal.belop, 1))))
                .tint(iRute ? .green : .orange)
            Text(tekst).font(.caption).foregroundStyle(.secondary)
        }
    }

    private var navn: some View { Text(mal.navn.isEmpty ? "Mål" : mal.navn).fontWeight(.semibold) }
    private func belop(_ naa: Double) -> some View {
        Text("\(Penger.kort(naa)) av \(Penger.kort(mal.belop))").foregroundStyle(.secondary).monospacedDigit().fixedSize()
    }

    private func vurdering(naa: Double, mnd: Double) -> (String, Bool) {
        if naa >= mal.belop { return ("Nådd! 🎉", true) }
        if let d = mal.dato, let slutt = Dato.fraDag(d) {
            // Fristen passert: vis det som mangler i stedet for et meningsløst månedsbeløp (feiljakt gj-b23-05)
            if slutt < Calendar.current.startOfDay(for: Date()) {
                return ("Fristen er passert · \(Penger.kort(mal.belop - naa)) igjen", false)
            }
            let igjen = max(0.01, slutt.timeIntervalSinceNow / 86400 / 30.44)
            let trengs = (mal.belop - naa) / igjen
            let ok = mnd >= trengs
            return ((ok ? "I rute" : "Bak skjema") + " · innen \(Dato.fristTekst(d))\nTrenger \(Penger.kort(trengs))/mnd · sparer \(Penger.kort(max(0, mnd)))/mnd", ok)
        }
        if mnd > 0 {
            let naar = Date().addingTimeInterval((mal.belop - naa) / mnd * 30.44 * 86400)
            return ("Nås ca. " + naar.formatted(.dateTime.month(.wide).year().locale(Dato.norsk)), true)
        }
        return ("Ingen økning de siste tre månedene", false)
    }
}

struct SparingView: View {
    @EnvironmentObject var data: MacData
    @Environment(\.scenePhase) private var fase
    @State private var redigerer: Sparemal?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                switch data.sparing {
                case .klar(let s):
                    let mnd = s.historikk.count > 4 ? s.total - s.historikk[s.historikk.count - 5].sum : 0
                    VStack(alignment: .leading, spacing: 2) {
                        Text(Penger.kr(s.total)).font(.largeTitle.bold()).monospacedDigit().fixedSize()
                        Text("Sparekontoene · \(mnd >= 0 ? "+" : "")\(Penger.kort(mnd)) siste måned")
                            .foregroundStyle(mnd >= 0 ? Color.green : Color.orange)
                    }
                    GroupBox("Siste år") { SparingGraf(historikk: s.historikk, detaljert: true).frame(height: 240).padding(6) }
                    GroupBox("Kontoer") {
                        ForEach(s.kontoer) { k in
                            HStack { Text(k.navn); Spacer(); Text(Penger.kr(k.saldo)).monospacedDigit().fontWeight(.semibold).fixedSize() }
                                .padding(.vertical, 3)
                        }
                        .padding(6)
                    }
                    GroupBox {
                        VStack(alignment: .leading, spacing: 14) {
                            if data.sparemal.isEmpty {
                                Text(data.sparemalLest ? "Ingen sparemål ennå." : "Sparemålene er ikke hentet ennå.")
                                    .foregroundStyle(.secondary)
                            }
                            ForEach(data.sparemal) { m in
                                HStack(alignment: .top, spacing: 10) {
                                    // Ett trykk åpner målet (Hjem iPhone-paritet 20.12.2026), i tillegg til synlige knapper
                                    Button { redigerer = m } label: { MalRad(mal: m).contentShape(Rectangle()) }
                                        .buttonStyle(.plain)
                                    // Synlige knapper i tillegg til høyreklikk/langt trykk (designgjennomgangen 20.12.2026)
                                    Button { redigerer = m } label: { Image(systemName: "pencil") }
                                        .help("Endre sparemålet")
                                        .accessibilityLabel("Endre")
                                    Button { Task { await data.slettSparemal(m) } } label: { Image(systemName: "trash") }
                                        .help("Slett sparemålet")
                                        .accessibilityLabel("Slett")
                                }
                                .buttonStyle(.borderless)
                                .contextMenu {
                                    Button("Endre") { redigerer = m }
                                    Button("Slett", role: .destructive) { Task { await data.slettSparemal(m) } }
                                }
                            }
                        }
                        .padding(6)
                    } label: {
                        HStack {
                            Text("Sparemål")
                            Spacer()
                            Button { redigerer = Sparemal(konto: "alle") } label: { Label("Nytt sparemål", systemImage: "plus") }
                                .buttonStyle(.borderless)
                        }
                    }
                case .feil(let f):
                    FeilSide(tittel: "Fikk ikke hentet sparingen", ikon: "exclamationmark.triangle", tekst: f) {
                        data.sparing = .henter; await data.lastSparing(); await data.lastInnstillinger()
                    }
                default:
                    ProgressView().frame(maxWidth: .infinity)
                }
            }
            .padding(20)
        }
        .refreshable { await data.lastSparing(); await data.lastInnstillinger() }   // gk-hjem-04
        // iPhone henter hver gang siden åpnes (det gamle vises imens), så tallene ikke blir stående fra første gang
        .task(id: fase) { if fase != .background { await data.lastSparing(); await data.lastInnstillinger() } }
        .navigationTitle("Sparing")
        .navigationSubtitle("Bare sparekontoene")
        .sheet(item: $redigerer) { m in MalArk(mal: m) }
    }
}

struct MalArk: View {
    @EnvironmentObject var data: MacData
    @Environment(\.dismiss) private var dismiss
    @State var mal: Sparemal
    @State private var harDato = false
    @State private var dato = Date().addingTimeInterval(180 * 86400)
    /// Beløpet som tekst: tomt felt i stedet for «0», og verdien følger med mens han skriver
    @State private var belopTekst = ""
    /// Arket er lukket med Lagre eller Avbryt – ellers ble det sveipet bort
    @State private var avgjort = false
    /// Målet slik det var da arket ble åpnet: er ingenting endret, skrives det ikke tilbake
    @State private var apnet: Sparemal?

    private var tittel: String { data.sparemal.contains { $0.id == mal.id } ? "Endre sparemål" : "Nytt sparemål" }

    private var kontoValg: some View {
        Picker("Konto", selection: $mal.konto) {
            Text("Alle sparekontoene").tag("alle")
            if case .klar(let s) = data.sparing { ForEach(s.kontoer) { Text($0.navn).tag($0.id) } }
        }
    }

    private var kontoNavn: String {
        if case .klar(let s) = data.sparing, let k = s.kontoer.first(where: { $0.id == mal.konto }) { return k.navn }
        return mal.konto == "alle" ? "Alle sparekontoene" : "Velg konto"
    }

    private var skjema: some View {
        Form {
            #if os(iOS)
            // I et iPhone-skjema synes ikke feltets tittel når det har innhold: navnet står foran
            // Ikke LabeledContent: der ble et langt navn stående på én linje og kuttet
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text("Navn").fixedSize()
                TextField("F.eks. Platting", text: $mal.navn, axis: .vertical)
                    .lineLimit(1...4)
                    .multilineTextAlignment(.trailing)
                    .frame(maxWidth: .infinity)
            }
            LabeledContent("Konto") {
                Menu { kontoValg } label: {
                    HStack(spacing: 4) {
                        // Lange kontonavn bryter i stedet for å kuttes
                        Text(kontoNavn).multilineTextAlignment(.trailing).fixedSize(horizontal: false, vertical: true)
                        Image(systemName: "chevron.up.chevron.down").imageScale(.small)
                    }
                }
            }
            LabeledContent("Målbeløp (kr)") {
                TextField("Beløp", text: $belopTekst).keyboardType(.decimalPad).multilineTextAlignment(.trailing)
            }
            #else
            TextField("Navn", text: $mal.navn, prompt: Text("F.eks. Platting"))
            kontoValg
            TextField("Målbeløp (kr)", text: $belopTekst)
            #endif
            Toggle("Har en dato", isOn: $harDato)
            if harDato { DatePicker("Innen", selection: $dato, displayedComponents: .date).environment(\.locale, Dato.norsk) }
        }
    }

    /// «25 000», «25000» og «25000,50» er alle tall
    static func tilBelop(_ t: String) -> Double {
        var s = t.filter { !$0.isWhitespace }
        // «25.000» er tjuefem tusen, ikke 25
        if s.range(of: #"^\d{1,3}(\.\d{3})+(,\d*)?$"#, options: .regularExpression) != nil { s.removeAll { $0 == "." } }
        return Double(s.replacingOccurrences(of: ",", with: ".")) ?? 0
    }

    private func fyll() {
        if apnet == nil { apnet = mal }
        if mal.belop > 0 { belopTekst = mal.belop.formatted(.number.locale(Dato.norsk).grouping(.never)) }
        if let d = mal.dato, let x = Dato.fraDag(d) { harDato = true; dato = x }
    }

    private func lagre() {
        avgjort = true
        lagreMalet()
        dismiss()
    }

    private func lagreMalet() {
        mal.dato = harDato ? Dato.dag(dato) : nil
        // Uendret: en endring eller sletting fra en annen enhet imens skal stå
        guard mal != apnet else { return }
        var l = data.sparemal
        if let i = l.firstIndex(where: { $0.id == mal.id }) { l[i] = mal } else { l.append(mal) }
        guard l != data.sparemal else { return }
        Task { await data.lagreSparemal(l) }
    }

    var body: some View {
        #if os(iOS)
        // iPhone: Avbryt og Lagre i verktøylinja som i Apples egne ark, uten fast bredde (gk-hjem-13).
        NavigationStack {
            skjema
                .navigationTitle(tittel)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Avbryt") { avgjort = true; dismiss() } }
                    ToolbarItem(placement: .confirmationAction) { Button("Lagre") { lagre() }.disabled(mal.belop <= 0) }
                }
        }
        .onAppear(perform: fyll)
        .onChange(of: belopTekst) { _, t in mal.belop = Self.tilBelop(t) }
        // Sveipet bort uten Lagre: det han skrev skal ikke forsvinne (Avbryt forkaster som før)
        .onDisappear { if !avgjort, mal.belop > 0 { lagreMalet() } }
        #else
        VStack(alignment: .leading, spacing: 14) {
            Text(tittel).font(.title2.bold())
            skjema
            HStack {
                Button("Avbryt") { dismiss() }.keyboardShortcut(.cancelAction)
                Spacer()
                Button("Lagre") { lagre() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(mal.belop <= 0)
            }
        }
        .padding(22)
        .frame(width: 560)   // plass til lange kontonavn i velgeren
        .onAppear(perform: fyll)
        .onChange(of: belopTekst) { _, t in mal.belop = Self.tilBelop(t) }
        #endif
    }
}

// MARK: - Julegaver

struct JulegaverView: View {
    @EnvironmentObject var data: MacData
    @Environment(\.scenePhase) private var fase
    var body: some View {
        Group {
            switch data.jul {
            case .klar(let l):
                let kjopt = l.filter(\.kjopt).count
                List {
                    Section {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("\(kjopt) av \(l.count) kjøpt").font(.title3.weight(.semibold))
                            ProgressView(value: l.isEmpty ? 0 : Double(kjopt) / Double(l.count)).tint(.green)
                        }
                        .padding(.vertical, 4)
                    }
                    ForEach(grupper(l), id: \.0) { g in
                        Section(g.0) {
                            ForEach(g.1) { r in
                                Toggle(isOn: Binding(get: { r.kjopt }, set: { v in Task { await data.julKjopt(r, v) } })) {
                                    HStack {
                                        Text(r.navn)
                                        if !r.gave.isEmpty { Text("· \(r.gave)").foregroundStyle(.secondary) }
                                    }
                                }
                                .avkrysning()
                            }
                        }
                    }
                }
                .listStyle(.inset)
            case .ikkeOppsatt:
                ContentUnavailableView("Julegavearket er ikke koblet til", systemImage: "gift",
                                       description: Text("Be Claude koble til julegavearket, så vises det her."))
            case .feil(let f):
                FeilSide(tittel: "Fikk ikke hentet julegavearket", ikon: "exclamationmark.triangle", tekst: f) {
                    data.jul = .henter; await data.lastJul()
                }
            case .henter:
                ProgressView()
            }
        }
        .refreshable { await data.lastJul() }   // gk-hjem-04
        // Hver gang siden åpnes: avkryssinger Elisabeth har gjort i arket imens, skal synes
        .task(id: fase) { if fase != .background { await data.lastJul() } }
        .navigationTitle("Julegaver")
        .navigationSubtitle("Elisabeths ark – avkrysning går begge veier")
    }

    private func grupper(_ l: [JulegaveRad]) -> [(String, [JulegaveRad])] {
        var orden: [String] = []
        for r in l where !orden.contains(r.gruppe) { orden.append(r.gruppe) }
        return orden.map { g in (g, l.filter { $0.gruppe == g }.sorted { !$0.kjopt && $1.kjopt }) }
    }
}

// MARK: - Huset (Home Assistant)

struct HusetView: View {
    @EnvironmentObject var data: MacData
    @State private var volum: Double = 0.3
    /// Telefonens skjerm er smalere enn Mac-vinduet: boksene under hverandre og volumet på egen linje
    @State private var smal = false
    @ScaledMetric private var lysBredde: CGFloat = 130

    var body: some View {
        Group {
            switch data.ha {
            case .klar:
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        lysBoks
                        (smal ? AnyLayout(VStackLayout(spacing: 18)) : AnyLayout(HStackLayout(alignment: .top, spacing: 18))) {
                            stovsugerBoks
                            teslaBoks
                        }
                        musikkBoks
                        lydbokBoks
                    }
                    .padding(20)
                }
            case .ikkeOppsatt:
                ContentUnavailableView("Home Assistant er ikke koblet til", systemImage: "house",
                                       description: Text("Be Claude koble til huset, så vises det her."))
            case .feil(let f):
                FeilSide(tittel: "Får ikke kontakt med Home Assistant", ikon: "wifi.exclamationmark", tekst: f) {
                    data.ha = .henter; await data.lastHA()
                }
            case .henter:
                ProgressView()
            }
        }
        .refreshable { await data.lastHA() }   // gk-hjem-04
        .task { await data.lastHA() }   // ferske lys hver gang siden åpnes, ikke tilstanden fra da appen startet (gk-hjem-04/23)
        .navigationTitle("Huset")
        .onGeometryChange(for: Bool.self) { $0.size.width < 560 } action: { smal = $0 }
    }

    private var lysBoks: some View {
        GroupBox {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: lysBredde), spacing: 10)], spacing: 10) {
                ForEach(data.lys) { x in
                    Button { Task { await data.veksleLys(x) } } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            Image(systemName: x.state == "on" ? "lightbulb.fill" : "lightbulb")
                                .font(.title2)
                                .foregroundStyle(x.state == "on" ? Color.yellow : Color.secondary)
                            Text(x.navn).fontWeight(.semibold).fixedSize(horizontal: false, vertical: true)
                            Text(x.utilgjengelig ? "Utilgjengelig" : x.state == "on" ? (x.tall("brightness").map { "\(Int(($0 / 2.55).rounded())) %" } ?? "På") : "Av")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                        .background(x.state == "on" ? AnyShapeStyle(Color.yellow.opacity(0.18)) : AnyShapeStyle(.quaternary.opacity(0.5)), in: .rect(cornerRadius: 12))
                    }
                    .buttonStyle(.plain)
                    .disabled(x.utilgjengelig)
                    .accessibilityLabel("\(x.navn), \(x.state == "on" ? "på" : "av")")
                }
            }
            .padding(6)
        } label: {
            HStack {
                Label("Lys", systemImage: "lightbulb")
                Spacer()
                Button("Alle av") { Task { await data.alleLysAv() } }
                    .buttonStyle(.borderless)
                    .disabled(!data.lys.contains { $0.state == "on" })
            }
        }
    }

    private var stovsugerBoks: some View {
        GroupBox("Støvsuger") {
            VStack(alignment: .leading, spacing: 10) {
                if let v = data.stovsuger {
                    let aktiv = ["cleaning", "returning"].contains(v.state)
                    Text(stovTilstand(v.state) + (v.tall("battery_level").map { " · \(Int($0))\u{00a0}%" } ?? ""))
                        .foregroundStyle(.secondary)
                    // På rad når det er plass, ellers under hverandre – teksten i knappene deles aldri
                    ViewThatFits(in: .horizontal) {
                        HStack { stovKnapper(v, aktiv: aktiv) }
                        VStack(alignment: .leading, spacing: 10) { stovKnapper(v, aktiv: aktiv) }
                    }
                } else {
                    Text("Støvsugeren er ikke lagt inn i Home Assistant.").foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(6)
        }
    }

    @ViewBuilder private func stovKnapper(_ v: HAEntitet, aktiv: Bool) -> some View {
        Button(aktiv ? "Send hjem" : "Start") {
            Task { await data.haKall("vacuum", aktiv ? "return_to_base" : "start", ["entity_id": v.id]) }
        }
        .buttonStyle(.borderedProminent)
        if v.state == "cleaning" {
            Button("Pause") { Task { await data.haKall("vacuum", "pause", ["entity_id": v.id]) } }
        }
        Button("Finn den") { Task { await data.haKall("vacuum", "locate", ["entity_id": v.id]) } }
    }

    private func stovTilstand(_ s: String) -> String {
        ["cleaning": "Støvsuger", "docked": "I laderen", "returning": "På vei hjem", "idle": "Venter", "paused": "Pause", "error": "Feil"][s] ?? s
    }

    private var teslaBoks: some View {
        GroupBox("Bilen") {
            VStack(alignment: .leading, spacing: 10) {
                if let t = data.tesla {
                    if t.utilgjengelig {
                        Text("Bilen svarer ikke. Sjekk Tesla i Home Assistant.").foregroundStyle(.secondary)
                    } else {
                        let pa = t.state != "off"
                        Text((pa ? "Varmer" : "Av")
                             + (t.tall("current_temperature").map { " · inne \(Int($0.rounded()))°" } ?? "")
                             + (data.teslaBatteri.flatMap { Double($0.state) }.map { " · \(Int($0))\u{00a0}%" } ?? ""))
                            .foregroundStyle(.secondary)
                        Button(pa ? "Stopp forvarming" : "Forvarm") {
                            Task { await data.varmBilen(!pa) }
                        }
                        .buttonStyle(.borderedProminent)
                        #if os(iOS)
                        .onAppear { Berøring.shared.fest() }   // Bilnøkkel må ha sett fingeren
                        #endif
                    }
                } else {
                    Text("Fant ingen klimastyring for bilen.").foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(6)
        }
    }

    private var musikkBoks: some View {
        GroupBox("Musikk") {
            if let m = data.musikk {
                Group {
                    if smal {
                        VStack(alignment: .leading, spacing: 14) {
                            sangTekst(m)
                            HStack(spacing: 32) { spillKnapper(m) }.frame(maxWidth: .infinity)
                            HStack(spacing: 10) { volumGlider(m) }
                        }
                    } else {
                        HStack(spacing: 14) {
                            spillKnapper(m)
                            sangTekst(m)
                            Spacer()
                            volumGlider(m).frame(maxWidth: 160)
                        }
                    }
                }
                .buttonStyle(.borderless)
                .padding(6)
            } else {
                Text("Fant ingen høyttaler.").foregroundStyle(.secondary).padding(6)
            }
        }
    }

    @ViewBuilder private func spillKnapper(_ m: HAEntitet) -> some View {
        Button { Task { await data.haKall("media_player", "media_previous_track", ["entity_id": m.id], oppdaterEtter: 0.8) } } label: {
            Image(systemName: "backward.fill").frame(minWidth: 32, minHeight: 44)
        }.accessibilityLabel("Forrige")
        Button { Task { await data.haKall("media_player", "media_play_pause", ["entity_id": m.id], oppdaterEtter: 0.8) } } label: {
            Image(systemName: m.state == "playing" ? "pause.fill" : "play.fill").font(.title2).frame(minWidth: 32, minHeight: 44)
        }.accessibilityLabel(m.state == "playing" ? "Pause" : "Spill")
        Button { Task { await data.haKall("media_player", "media_next_track", ["entity_id": m.id], oppdaterEtter: 0.8) } } label: {
            Image(systemName: "forward.fill").frame(minWidth: 32, minHeight: 44)
        }.accessibilityLabel("Neste")
    }

    private func sangTekst(_ m: HAEntitet) -> some View {
        VStack(alignment: .leading) {
            Text(m.tekst("media_title") ?? m.navn).fontWeight(.semibold).fixedSize(horizontal: false, vertical: true)
            Text(m.tekst("media_artist") ?? (m.state == "playing" ? "Spiller" : "Står stille")).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder private func volumGlider(_ m: HAEntitet) -> some View {
        Image(systemName: "speaker.fill").foregroundStyle(.secondary)
        Slider(value: $volum, in: 0...1, onEditingChanged: { editing in
            if !editing { Task { await data.haKall("media_player", "volume_set", ["entity_id": m.id, "volume_level": volum], oppdaterEtter: 0.8) } }
        })
        .accessibilityLabel("Volum")
        .onAppear { volum = m.tall("volume_level") ?? volum }
    }

    @ViewBuilder private var lydbokBoks: some View {
        if data.lydbok != nil {
            GroupBox("Lydbok") {
                ViewThatFits(in: .horizontal) {
                    HStack { lydbokKnapper }
                    VStack(alignment: .leading, spacing: 14) { lydbokKnapper }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(6)
            }
        }
    }

    @ViewBuilder private var lydbokKnapper: some View {
        Button { Task { await data.lydbok("trykk") } } label: { Label("Spill / pause", systemImage: "playpause.fill") }
        Button { Task { await data.lydbok("neste") } } label: { Label("Neste", systemImage: "forward.end.fill") }
        Button { Task { await data.lydbok("stopp") } } label: { Label("Stopp", systemImage: "stop.fill") }
    }
}

// Avkrysning: avkrysningsboks på Mac, rund hake som i Påminnelser på iPhone (.checkbox finnes ikke i iOS)
extension View {
    @ViewBuilder func avkrysning() -> some View {
        #if os(macOS)
        self.toggleStyle(.checkbox)
        #else
        self.toggleStyle(RundHake())
        #endif
    }
}

#if !os(macOS)
struct RundHake: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            HStack(spacing: 10) {
                Image(systemName: configuration.isOn ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(configuration.isOn ? Color.accentColor : Color.secondary)
                configuration.label.foregroundStyle(.primary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.success, trigger: configuration.isOn)
    }
}
#endif
