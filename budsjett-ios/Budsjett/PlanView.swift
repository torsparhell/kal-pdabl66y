import SwiftUI
import Charts

struct PlanView: View {
    @EnvironmentObject var store: Store
    @State var plan: Plan?
    @State var redigerMal: Plan.Mal?
    @State var nyttMal = false

    private var inntekt: Double { -(plan?.snitt.filter { $0.spesial == "inntekt" }.reduce(0) { $0 + $1.snitt_mnd } ?? 0) }
    private var utgifter: [Plan.Snitt] { (plan?.snitt ?? []).filter { $0.spesial == nil && $0.snitt_mnd > 0.5 } }
    private var sumUtgifter: Double { utgifter.reduce(0) { $0 + $1.snitt_mnd } }

    var body: some View {
        NavigationStack {
            List {
                OverTidView()
                // Forslag 20.12.2026 (gren forslag/budsjett-rapporter)
                Section("Rapporter") {
                    NavigationLink { InntektMotUtgiftView() } label: { Label("Inntekt mot utgift", systemImage: "chart.bar.xaxis") }
                    NavigationLink { PengealderView() } label: {
                        LabeledContent {
                            if let a = store.oversikt?.pengealder { Text("\(a) dager").monospacedDigit() }
                        } label: { Label("Alder på pengene", systemImage: "hourglass") }
                    }
                }
                if let plan {
                    Section {
                        LabeledContent("Inntekt", value: Fmt.belop(inntekt)).monospacedDigit()
                        LabeledContent("Utgifter", value: Fmt.belop(sumUtgifter)).monospacedDigit()
                        LabeledContent("Til overs") {
                            Text(Fmt.belop(inntekt - sumUtgifter)).monospacedDigit().fontWeight(.semibold)
                                .foregroundStyle(inntekt - sumUtgifter < 0 ? Color.orange : Color.green)
                        }
                        if !utgifter.isEmpty {
                            NavigationLink("Utgifter per kategori") { SnittView(snitt: utgifter) }
                        }
                    } header: { Text("Snitt per måned") } footer: {
                        Text(plan.snitt.isEmpty ? "Snittet regnes ut når du har minst én hel måned med transaksjoner." : "Basert på de tre siste hele månedene.")
                    }

                    Section {
                        if plan.gjeld.isEmpty {
                            Text("Ingen gjeld registrert").foregroundStyle(.secondary)
                        }
                        ForEach(plan.gjeld) { g in
                            NavigationLink { GjeldView(gjeld: g) } label: {
                                HStack {
                                    Image(systemName: g.type == "lan" ? "building.columns" : "creditcard").foregroundStyle(.tint).frame(width: 28)
                                    VStack(alignment: .leading) {
                                        Text(g.navn)
                                        if let r = g.rente { Text("\(r.formatted(.number.precision(.fractionLength(0...2)))) % rente").font(.caption).foregroundStyle(.secondary) }
                                    }
                                    Spacer()
                                    Text(Fmt.belop(-g.saldo)).monospacedDigit()
                                }
                            }
                        }
                    } header: { Text("Gjeld") } footer: {
                        Text("Legg til lån under Kontoer → + → Legg til konto for hånd.")
                    }

                    Section {
                        ForEach(plan.mal.filter { !store.slettet.contains($0.id) }) { m in
                            Button { redigerMal = m } label: { MalRad(mal: m) }.buttonStyle(.plain)
                        }
                        Button { nyttMal = true } label: { Label("Nytt mål", systemImage: "plus") }
                    } header: { Text("Langtidsmål") } footer: {
                        Text("For ting som ligger lenger fram: buffer, ny bil, oppussing, ferie neste sommer.")
                    }
                } else {
                    HStack { Spacer(); ProgressView(); Spacer() }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("Plan")
            .task { await last() }
            // Mål som lagres i bakgrunnen etter at arket er lukket (gk-budsjett-07)
            .onChange(of: store.transaksjonerEndret) { Task { await last() } }
            .refreshable { await last() }
            .sheet(item: $redigerMal, onDismiss: { Task { await last() } }) { m in LangtidsmalEditor(mal: m).feilBannerIArk() }
            .sheet(isPresented: $nyttMal, onDismiss: { Task { await last() } }) { LangtidsmalEditor(mal: nil).feilBannerIArk() }
        }
    }

    private func last() async {
        do { plan = try await API.shared.hent(Plan.self, "plan") } catch { store.vis(error) }
    }
}

struct SnittView: View {
    let snitt: [Plan.Snitt]
    var body: some View {
        List {
            Chart(snitt.prefix(8)) { s in
                BarMark(x: .value("Beløp", s.snitt_mnd), y: .value("Kategori", s.navn))
            }
            .frame(height: CGFloat(min(8, snitt.count)) * 32 + 20)
            Section {
                ForEach(snitt) { s in
                    LabeledContent(s.navn, value: Fmt.belop(s.snitt_mnd)).monospacedDigit()
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("Snitt per måned")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct MalRad: View {
    @EnvironmentObject var store: Store
    let mal: Plan.Mal

    var naa: Double {
        if let k = mal.konto_id, let konto = store.oversikt?.kontoer.first(where: { $0.id == k }) { return konto.saldo }
        if let k = mal.kategori_id, let kat = store.alleKategorierIBudsjett.first(where: { $0.id == k }) { return kat.tilgjengelig }
        return 0
    }
    var manedligBehov: Double? {
        guard let m = mal.malbelop, let d = mal.dato.flatMap(Fmt.dag) else { return mal.manedlig }
        let mnd = max(1, Calendar.current.dateComponents([.month], from: Date().forsteIManed, to: d.forsteIManed).month ?? 1)
        return max(0, (m - naa) / Double(mnd))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(mal.navn).strikethrough(mal.ferdig)
                Spacer()
                if let m = mal.malbelop { Text("\(Fmt.belop(naa)) av \(Fmt.belop(m))").font(.subheadline).monospacedDigit().foregroundStyle(.secondary) }
            }
            if let m = mal.malbelop, m > 0 {
                ProgressView(value: min(1, max(0, naa / m))).tint(naa >= m ? Color.green : Color.accentColor)
            }
            HStack {
                if let d = mal.dato.flatMap(Fmt.dag) {
                    Text("Innen \(d.formatted(.dateTime.month(.wide).year().locale(Locale(identifier: "nb_NO"))))")
                }
                Spacer()
                if let b = manedligBehov, b > 0.5 { Text("\(Fmt.belop(b)) i måneden") }
            }
            .font(.caption).foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())
    }
}

struct GjeldView: View {
    let gjeld: Plan.Gjeld
    @State var manedlig: Double = 2000
    @State var renteTekst = ""

    private var saldo: Double { -gjeld.saldo }
    private var rente: Double { tolkBelop(renteTekst) ?? gjeld.rente ?? 0 }

    struct Punkt: Identifiable { let dato: Date; let saldo: Double; var id: Date { dato } }

    /// Regner ut nedbetalingen måned for måned med rentes rente.
    private var beregning: (punkter: [Punkt], renter: Double, ferdig: Date?) {
        var s = saldo
        var punkter = [Punkt(dato: Date().forsteIManed, saldo: s)]
        var renter = 0.0
        let r = rente / 100 / 12
        var d = Date().forsteIManed
        for _ in 0..<600 {
            let renteMnd = s * r
            if manedlig <= renteMnd { return (punkter, renter, nil) }
            renter += renteMnd
            s = s + renteMnd - manedlig
            d = d.leggTilManeder(1)
            punkter.append(Punkt(dato: d, saldo: max(0, s)))
            if s <= 0 { return (punkter, renter, d) }
        }
        return (punkter, renter, nil)
    }

    var body: some View {
        let b = beregning
        List {
            Section {
                LabeledContent("Gjenstår", value: Fmt.belop(saldo)).monospacedDigit()
                HStack {
                    Text("Effektiv rente")
                    Spacer()
                    TextField(gjeld.rente.map { "\($0)" } ?? "f.eks. 22,5", text: $renteTekst)
                        .keyboardType(.decimalPad).multilineTextAlignment(.trailing).frame(maxWidth: 100)
                    Text("%")
                }
            }
            Section {
                VStack(alignment: .leading) {
                    LabeledContent("Nedbetaling i måneden", value: Fmt.belop(manedlig)).monospacedDigit()
                    Slider(value: $manedlig, in: 500...max(5000, min(30000, saldo)), step: 250)
                }
                if let f = b.ferdig {
                    LabeledContent("Gjeldfri", value: f.formatted(.dateTime.month(.wide).year().locale(Locale(identifier: "nb_NO"))))
                    LabeledContent("Renter totalt", value: Fmt.belop(b.renter)).monospacedDigit()
                } else {
                    Text("Beløpet dekker ikke rentene. Øk nedbetalingen.").foregroundStyle(.orange)
                }
            } footer: {
                Text("Budsjetter beløpet i kategorien «Nedbetaling forbrukslån» hver måned, så ser du at gjelda går ned uten å logge inn i banken.")
            }
            if b.punkter.count > 1 {
                Section {
                    Chart(b.punkter) { p in
                        AreaMark(x: .value("Måned", p.dato), y: .value("Gjeld", p.saldo))
                            .foregroundStyle(Color.accentColor.opacity(0.25))
                        LineMark(x: .value("Måned", p.dato), y: .value("Gjeld", p.saldo))
                    }
                    .frame(height: 180)
                    .padding(.vertical, 6)
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle(gjeld.navn)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if let r = gjeld.rente { renteTekst = r.formatted(.number.precision(.fractionLength(0...2)).locale(Locale(identifier: "nb_NO"))) }
            manedlig = min(max(500, (saldo / 24 / 250).rounded(.up) * 250), max(5000, min(30000, saldo)))
        }
    }
}

struct LangtidsmalEditor: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    let mal: Plan.Mal?
    @State var navn = ""
    @State var belopTekst = ""
    @State var harDato = true
    @State var dato = Calendar.current.date(byAdding: .year, value: 1, to: Date())!
    @State var kobling = "ingen"
    @State var notat = ""
    @State var ferdig = false
    /// Sperre mot dobbelttrykk mens lagringen pågår
    @State var lagrer = false
    /// Avbryt eller slett: ingen autolagring når arket lukkes
    @State var forkast = false
    @Environment(\.scenePhase) private var fase

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Navn, f.eks. Buffer på 50 000", text: $navn)
                    TextField("Målbeløp", text: $belopTekst).keyboardType(.decimalPad)
                    Toggle("Har en frist", isOn: $harDato.animation())
                    if harDato { DatePicker("Innen", selection: $dato, displayedComponents: .date) }
                }
                Section {
                    Picker("Følg saldoen til", selection: $kobling) {
                        Text("Ingen").tag("ingen")
                        ForEach(store.oversikt?.kontoer ?? []) { k in Text("Konto: \(k.navn)").tag("k:" + k.id) }
                        ForEach(store.alleKategorierIBudsjett.filter { $0.spesial == nil }) { k in Text("Kategori: \(k.navn)").tag("c:" + k.id) }
                    }
                    .pickerStyle(.navigationLink)
                } footer: { Text("Fremdriften hentes fra en sparekonto eller en budsjettkategori.") }
                Section {
                    TextField("Notat", text: $notat, axis: .vertical)
                    if mal != nil { Toggle("Nådd", isOn: $ferdig) }
                }
                if mal != nil {
                    // Slettes med en gang, med angre-boble nederst (designgjennomgangen 20.12.2026)
                    Section { Button("Slett målet", role: .destructive) { slett() } }
                }
            }
            .navigationTitle(mal == nil ? "Nytt mål" : "Mål")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                // Nytt mål: Avbryt/Legg til. Eksisterende mål autolagres, så nedsveip ikke mister noe (gk-budsjett-39)
                if mal == nil {
                    ToolbarItem(placement: .cancellationAction) { Button("Avbryt") { forkast = true; dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Legg til") { lagre(); forkast = true; dismiss() }.disabled(navn.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                } else {
                    ToolbarItem(placement: .confirmationAction) { Button("Ferdig") { dismiss() } }
                }
            }
            .onDisappear { if mal != nil && !forkast { lagre() } }
            .onChange(of: fase) { _, ny in if ny == .background && mal != nil && !forkast { lagre() } }
            .onAppear {
                guard let m = mal else { return }
                navn = m.navn
                belopTekst = m.malbelop.map { String(format: "%.0f", $0) } ?? ""
                if let d = m.dato.flatMap(Fmt.dag) { dato = d; harDato = true } else { harDato = false }
                if let k = m.konto_id { kobling = "k:" + k } else if let c = m.kategori_id { kobling = "c:" + c }
                notat = m.notat ?? ""
                ferdig = m.ferdig
            }
        }
    }

    /// Sendes i bakgrunnen (arket lukkes med en gang, gk-budsjett-07); nytt mål får klient-id (gk-budsjett-09).
    private func lagre() {
        guard !navn.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        var b: [String: Any] = [
            "navn": navn.trimmingCharacters(in: .whitespaces),
            "malbelop": jsonVerdi(tolkBelop(belopTekst)),
            "dato": jsonVerdi(harDato ? Fmt.iso(dato) : nil),
            "notat": jsonVerdi(notat.isEmpty ? nil : notat),
            "ferdig": ferdig,
            "konto_id": jsonVerdi(kobling.hasPrefix("k:") ? String(kobling.dropFirst(2)) : nil),
            "kategori_id": jsonVerdi(kobling.hasPrefix("c:") ? String(kobling.dropFirst(2)) : nil),
        ]
        if let id = mal?.id { b["id"] = id }
        store.sendNy("langtidsmal_lagre", b)
    }

    private func slett() {
        guard let m = mal else { return }
        forkast = true
        store.slettMalMedAngre(m.id, navn: m.navn)
        dismiss()
    }
}

/// Grafer over tid: inntekt (per person og annet), utgifter (valgfrie kategorier) og nettoformue.
struct OverTidView: View {
    @EnvironmentObject var store: Store
    enum Visning: String, CaseIterable, Identifiable { case inntekt = "Inntekt", utgifter = "Utgifter", netto = "Nettoformue"; var id: String { rawValue } }
    @State var visning: Visning = .utgifter
    @State var data: Historikk?
    /// Inntektsseriene som er slått av. Navnene kommer fra dataene, ikke fra koden (repoet er offentlig, gk-budsjett-18)
    @State var skjulteHvem: Set<String> = []
    @State var valgteKategorier: Set<String> = []
    @State var visVelger = false
    @State var hverForSeg = true
    @State var somLinje = true
    @State var lastFeil = false

    struct Punkt: Identifiable { let maned: Date; let serie: String; let sum: Double; var id: String { "\(serie)\(maned.timeIntervalSince1970)" } }

    private var alleKategorier: [String] {
        Array(Set((data?.utgifter ?? []).map(\.kategori))).sorted()
    }
    private var punkter: [Punkt] {
        guard let d = data else { return [] }
        switch visning {
        case .inntekt:
            return d.inntekt.filter { !skjulteHvem.contains($0.hvem) }.compactMap { r in
                Fmt.dag(r.maned).map { Punkt(maned: $0, serie: Historikk.inntektNavn(r.hvem), sum: r.sum) }
            }
        case .utgifter:
            let valgte = valgteKategorier.isEmpty ? Set(alleKategorier) : valgteKategorier
            let rader = d.utgifter.filter { valgte.contains($0.kategori) }.compactMap { r in
                Fmt.dag(r.maned).map { Punkt(maned: $0, serie: r.kategori, sum: r.sum) }
            }
            if hverForSeg { return rader }
            // Samlet: én sum per måned (før ble det ett punkt per kategori i samme serie, og grafen ble en sagtann).
            return Dictionary(grouping: rader, by: { $0.maned })
                .map { Punkt(maned: $0.key, serie: "Valgte kategorier", sum: $0.value.reduce(0) { $0 + $1.sum }) }
                .sorted { $0.maned < $1.maned }
        case .netto:
            return d.nettoformue.compactMap { r in Fmt.dag(r.maned).map { Punkt(maned: $0, serie: "Nettoformue", sum: r.sum) } }
        }
    }
    /// Sum per måned (alle valgte serier), sortert.
    private var totalPerMnd: [(Date, Double)] {
        Dictionary(grouping: punkter, by: \.maned).mapValues { $0.reduce(0) { $0 + $1.sum } }
            .sorted { $0.key < $1.key }
    }
    /// Glidende snitt over 12 måneder (eller så mange som finnes) – viser trenden uten månedsstøy.
    private var trend: [Punkt] {
        let t = totalPerMnd
        return t.indices.map { i in
            let fra = max(0, i - 11)
            let vindu = t[fra...i].map { $0.1 }
            return Punkt(maned: t[i].0, serie: "Trend (12 mnd snitt)", sum: vindu.reduce(0, +) / Double(vindu.count))
        }
    }
    private var snitt: Double {
        let perMnd = Dictionary(grouping: punkter, by: \.maned).mapValues { $0.reduce(0) { $0 + $1.sum } }
        let verdier = Array(perMnd.values)
        guard !verdier.isEmpty else { return 0 }
        return visning == .netto ? (verdier.last ?? 0) : verdier.reduce(0, +) / Double(verdier.count)
    }

    var body: some View {
        Section {
            Picker("Vis", selection: $visning) {
                ForEach(Visning.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)

            if data == nil && lastFeil {
                VStack(spacing: 8) {
                    Text("Fikk ikke hentet tallene.").foregroundStyle(.secondary)
                    Button("Prøv igjen") { Task { await last() } }
                }
                .frame(maxWidth: .infinity, minHeight: 200)
            } else if data == nil {
                HStack { Spacer(); ProgressView(); Spacer() }.frame(height: 200)
            } else {
                Chart {
                    if visning == .netto {
                        ForEach(punkter) { p in
                            AreaMark(x: .value("Måned", p.maned, unit: .month), y: .value("Beløp", p.sum))
                                .foregroundStyle(Color.accentColor.opacity(0.2))
                            LineMark(x: .value("Måned", p.maned, unit: .month), y: .value("Beløp", p.sum))
                                .foregroundStyle(Color.accentColor)
                                .interpolationMethod(.monotone)
                        }
                    } else if somLinje {
                        ForEach(punkter) { p in
                            LineMark(x: .value("Måned", p.maned, unit: .month), y: .value("Beløp", p.sum),
                                     series: .value("Serie", p.serie))
                                .foregroundStyle(by: .value("Serie", p.serie))
                                .interpolationMethod(.monotone)
                                .symbol(.circle)
                                .symbolSize(18)
                        }
                    } else {
                        ForEach(punkter) { p in
                            BarMark(x: .value("Måned", p.maned, unit: .month), y: .value("Beløp", p.sum))
                                .foregroundStyle(by: .value("Serie", p.serie))
                        }
                    }
                    if visning != .netto {
                        ForEach(trend) { p in
                            LineMark(x: .value("Måned", p.maned, unit: .month), y: .value("Beløp", p.sum),
                                     series: .value("Serie", "trend"))
                                .foregroundStyle(Color.primary.opacity(0.7))
                                .lineStyle(StrokeStyle(lineWidth: 2, dash: [5, 4]))
                                .interpolationMethod(.monotone)
                        }
                        RuleMark(y: .value("Snitt", snitt))
                            .foregroundStyle(Color.secondary.opacity(0.6))
                            .lineStyle(StrokeStyle(lineWidth: 1, dash: [2, 3]))
                            .annotation(position: .top, alignment: .leading) {
                                Text("Snitt \(Fmt.kolonne(snitt))").font(.caption2).foregroundStyle(.secondary)
                            }
                    }
                }
                .chartLegend(visning == .netto || (visning == .utgifter && !hverForSeg) ? .hidden : .visible)
                .chartXAxis { AxisMarks(values: .stride(by: .month, count: 3)) { _ in AxisGridLine(); AxisValueLabel(format: .dateTime.month(.abbreviated)) } }
                .chartYAxis { AxisMarks { v in AxisGridLine(); AxisValueLabel { if let d = v.as(Double.self) { Text(Fmt.kolonne(d / 1000) + "k") } } } }
                .frame(height: 230)
                .padding(.vertical, 6)

                LabeledContent(visning == .netto ? "Nå" : "Snitt per måned", value: Fmt.belop(snitt)).monospacedDigit()
                if visning != .netto {
                    Picker("Diagram", selection: $somLinje) {
                        Text("Linjer").tag(true)
                        Text("Søyler").tag(false)
                    }
                    .pickerStyle(.segmented)
                    Text("Den stiplede linjen er snittet for de siste 12 månedene, så du ser om det går opp eller ned over tid.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }

            switch visning {
            case .inntekt:
                ForEach(data?.inntektHvem ?? [], id: \.self) { h in Toggle(Historikk.inntektNavn(h), isOn: binding(for: h)) }
            case .utgifter:
                Button { visVelger = true } label: {
                    LabeledContent("Kategorier") {
                        Text(valgteKategorier.isEmpty ? "Alle" : valgteKategorier.sorted().joined(separator: ", "))
                            .foregroundStyle(.secondary)
                    }
                }
                .foregroundStyle(.primary)
                Toggle("Vis hver kategori for seg", isOn: $hverForSeg)
            case .netto:
                EmptyView()
            }
        } header: { Text("Over tid") }
        .task { if data == nil { await last() } }
        .sheet(isPresented: $visVelger) {
            NavigationStack {
                List {
                    Section {
                        Button("Alle kategorier") { valgteKategorier = [] }
                    }
                    Section {
                        ForEach(alleKategorier, id: \.self) { k in
                            Button {
                                if valgteKategorier.contains(k) { valgteKategorier.remove(k) } else { valgteKategorier.insert(k) }
                            } label: {
                                HStack {
                                    Text(k).foregroundStyle(.primary)
                                    Spacer()
                                    if valgteKategorier.contains(k) { Image(systemName: "checkmark").foregroundStyle(.tint) }
                                }
                            }
                        }
                    } footer: { Text("Velg én eller flere, for eksempel Dagligvarer og Bil.") }
                }
                .navigationTitle("Velg kategorier")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Ferdig") { visVelger = false } } }
            }
            .presentationDetents([.medium, .large])
        }
    }

    private func binding(for hvem: String) -> Binding<Bool> {
        Binding(get: { !skjulteHvem.contains(hvem) }, set: { p in if p { skjulteHvem.remove(hvem) } else { skjulteHvem.insert(hvem) } })
    }

    /// Ved feil beholdes forrige graf; første gang vises «Prøv igjen» i stedet for en evig spinner.
    func last() async {
        lastFeil = false
        do { data = try await API.shared.hent(Historikk.self, "historikk", ["maneder": 18]) }
        catch {
            if (error as? URLError)?.code == .cancelled || error is CancellationError { return }
            lastFeil = true
            store.vis(error)
        }
    }
}
