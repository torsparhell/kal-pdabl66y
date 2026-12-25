import Felles
import SwiftUI
import Charts

/// Plan og rapporter: grafer over tid (inntekt, utgifter, nettoformue), snitt, gjeld og langtidsmål.
struct MacPlan: View {
    @EnvironmentObject var store: Store
    @State private var plan: Plan?
    @State private var data: Historikk?
    @State private var rapport: Rapport?
    @State private var visning: Visning = .utgifter
    @State private var somLinje = true
    @AppStorage("overTidFemStorste") private var femStorste = false
    /// Inntektsseriene som er slått av. Navnene kommer fra dataene, ikke fra koden (repoet er offentlig, gk-budsjett-18)
    @State private var skjulteHvem: Set<String> = []
    @State private var valgteKategorier: Set<String> = []
    @State private var redigerMal: Plan.Mal?
    @State private var nyttMal = false
    @State private var nedbetaling: Plan.Gjeld?
    @State private var tilGode: BudsjettKategori?

    typealias Visning = OverTidVisning
    typealias Punkt = OverTidPunkt

    /// Regnet ut én gang når valgene eller tallene endres (gk-budsjett-37); felles med iPhone (OverTid i Models.swift, gk-budsjett-38)
    @State private var u = OverTid()
    private var inndata: OverTidInndata {
        OverTidInndata(data: data, visning: visning, skjulteHvem: skjulteHvem, valgteKategorier: valgteKategorier, femStorste: femStorste)
    }
    private var alleKategorier: [String] { u.alleKategorier }
    private var punkter: [Punkt] { u.punkter }
    private var trend: [Punkt] { u.trend }
    private var snitt: Double { u.snitt }

    private var inntekt: Double { -(plan?.snitt.filter { $0.spesial == "inntekt" }.reduce(0) { $0 + $1.snitt_mnd } ?? 0) }
    private var utgifter: [Plan.Snitt] { (plan?.snitt ?? []).filter { $0.spesial == nil && $0.snitt_mnd > 0.5 }.sorted { $0.snitt_mnd > $1.snitt_mnd } }
    private var sumUtgifter: Double { utgifter.reduce(0) { $0 + $1.snitt_mnd } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                graf
                HStack(alignment: .top, spacing: 20) {
                    snittBoks.frame(maxWidth: .infinity, alignment: .topLeading)
                    VStack(alignment: .leading, spacing: 20) {
                        tilGodeBoks
                        gjeldBoks
                        malBoks
                    }
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                }
            }
            .padding(20)
        }
        .navigationTitle("Plan")
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                // Forslag 20.12.2026 (gren forslag/budsjett-rapporter): samme rapporter som i Plan på iPhone
                Button { rapport = .innUt } label: { Label("Inntekt mot utgift", systemImage: "chart.bar.xaxis") }
                Button { rapport = .alder } label: { Label("Alder på pengene", systemImage: "hourglass") }
                Button { nyttMal = true } label: { Label("Nytt langtidsmål", systemImage: "flag.badge.ellipsis") }
                Button { Task { await last() } } label: { Label("Oppdater", systemImage: "arrow.clockwise") }
            }
        }
        .task { await last() }
        .onChange(of: store.transaksjonerEndret) { Task { await last() } }
        .onChange(of: inndata, initial: true) { _, ny in u = OverTid(ny) }
        .sheet(item: $tilGode) { k in
            // Samme kategoriside som i Budsjett
            VStack(alignment: .trailing) {
                MacKategoriInspektor(kategori: k)
                Button("Lukk") { tilGode = nil }.keyboardShortcut(.cancelAction).padding()
            }
            .frame(minWidth: 440, minHeight: 560)
            .feilBannerIArk()
        }
        .sheet(item: $redigerMal, onDismiss: { Task { await last() } }) { m in MacLangtidsmal(mal: m).feilBannerIArk() }
        .sheet(isPresented: $nyttMal, onDismiss: { Task { await last() } }) { MacLangtidsmal(mal: nil).feilBannerIArk() }
        // Samme nedbetalingsplan som på iPhone (Nedbetaling.swift, likhetsregelen 22.12.2026)
        .sheet(item: $nedbetaling) { g in
            NavigationStack {
                GjeldView(gjeld: g)
                    .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Lukk") { nedbetaling = nil } } }
            }
            .frame(minWidth: 520, minHeight: 560)
        }
        .sheet(item: $rapport) { r in
            NavigationStack {
                Group {
                    switch r {
                    case .innUt: InntektMotUtgiftView()
                    case .alder: PengealderView()
                    }
                }
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Lukk") { rapport = nil } } }
            }
            .frame(minWidth: 560, minHeight: 560)
        }
    }

    enum Rapport: String, Identifiable { case innUt, alder; var id: String { rawValue } }

    private var graf: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Picker("Vis", selection: $visning) { ForEach(Visning.allCases) { Text($0.rawValue).tag($0) } }
                        .pickerStyle(.segmented).labelsHidden().frame(width: 320)
                    if visning != .netto {
                        Picker("Diagram", selection: $somLinje) { Text("Linjer").tag(true); Text("Søyler").tag(false) }
                            .pickerStyle(.segmented).labelsHidden().frame(width: 160)
                    }
                    Spacer()
                    switch visning {
                    case .inntekt:
                        ForEach(data?.inntektHvem ?? [], id: \.self) { h in Toggle(Historikk.inntektNavn(h), isOn: hvem(h)) }
                    case .utgifter:
                        Menu(valgteKategorier.isEmpty ? "Alle kategorier" : "\(valgteKategorier.count) kategorier") {
                            Button("Alle kategorier") { valgteKategorier = [] }
                            Divider()
                            ForEach(alleKategorier, id: \.self) { k in
                                Toggle(k, isOn: Binding(get: { valgteKategorier.contains(k) },
                                                        set: { p in if p { valgteKategorier.insert(k) } else { valgteKategorier.remove(k) } }))
                            }
                        }
                        .fixedSize()
                        Picker("Linjene", selection: $femStorste) { Text("Samlet").tag(false); Text("Fem største").tag(true) }
                            .pickerStyle(.segmented).labelsHidden().frame(width: 200)
                    case .netto:
                        EmptyView()
                    }
                }
                if data == nil {
                    ProgressView().frame(maxWidth: .infinity, minHeight: 300)
                } else if punkter.isEmpty {
                    IngenTall().frame(height: 320)
                } else {
                    chart.frame(height: 320)
                    if visning == .inntekt || (visning == .utgifter && femStorste) { OverTidForklaring(serier: u.serier) }
                    HStack {
                        Text(visning == .netto ? "Nå: \(Fmt.belop(snitt))" : "Snitt per måned: \(Fmt.belop(snitt))").monospacedDigit().bold()
                        Spacer()
                        if visning != .netto {
                            Text("Den stiplede linjen er snittet for de siste 12 månedene, så du ser om det går opp eller ned.")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .padding(6)
        } label: { Text("Over tid").font(.headline) }
    }

    private var chart: some View {
        Chart {
            if visning == .netto {
                ForEach(punkter) { p in
                    AreaMark(x: .value("Måned", p.maned, unit: .month), y: .value("Beløp", p.sum))
                        .foregroundStyle(Color.accentColor.opacity(0.2))
                    LineMark(x: .value("Måned", p.maned, unit: .month), y: .value("Beløp", p.sum))
                        .foregroundStyle(Color.accentColor).interpolationMethod(.monotone)
                }
            } else if somLinje {
                ForEach(punkter) { p in
                    LineMark(x: .value("Måned", p.maned, unit: .month), y: .value("Beløp", p.sum), series: .value("Serie", p.serie))
                        .foregroundStyle(by: .value("Serie", p.serie))
                        .interpolationMethod(.monotone)
                        .symbol(.circle).symbolSize(20)
                }
            } else {
                ForEach(punkter) { p in
                    BarMark(x: .value("Måned", p.maned, unit: .month), y: .value("Beløp", p.sum))
                        .foregroundStyle(by: .value("Serie", p.serie))
                }
            }
            if visning != .netto {
                ForEach(trend) { p in
                    LineMark(x: .value("Måned", p.maned, unit: .month), y: .value("Beløp", p.sum), series: .value("Serie", "trend"))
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
        .chartForegroundStyleScale(domain: u.serier, range: OverTidFarger.farger(u.serier))
        .chartLegend(.hidden)
        .chartXAxis { AxisMarks(values: .stride(by: .month, count: 2)) { _ in AxisGridLine(); AxisValueLabel(format: .dateTime.month(.abbreviated).year(.twoDigits)) } }
        .chartYAxis { AxisMarks { v in AxisGridLine(); AxisValueLabel { if let d = v.as(Double.self) { Text(Fmt.kolonne(d / 1000) + "k") } } } }
    }

    private var snittBoks: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 6) {
                rad("Inntekt", inntekt, fet: true)
                rad("Utgifter", sumUtgifter, fet: true)
                rad("Til overs", inntekt - sumUtgifter, fet: true, farge: inntekt - sumUtgifter < 0 ? .orange : .green)
                Divider().padding(.vertical, 4)
                ForEach(utgifter) { s in rad(s.navn, s.snitt_mnd) }
                if plan?.snitt.isEmpty == true {
                    Text("Snittet regnes ut når du har minst én hel måned med transaksjoner.").font(.caption).foregroundStyle(.secondary)
                }
            }
            .padding(6)
        } label: { Text("Snitt per måned (tre siste hele måneder)").font(.headline) }
    }

    private func rad(_ navn: String, _ v: Double, fet: Bool = false, farge: Color? = nil) -> some View {
        HStack {
            Text(navn).fontWeight(fet ? .semibold : .regular)
            Spacer()
            Text(Fmt.belop(v)).monospacedDigit().fontWeight(fet ? .semibold : .regular).foregroundStyle(farge ?? .primary)
        }
    }

    @ViewBuilder private var tilGodeBoks: some View {
        if let t = store.oversikt?.til_gode {
            GroupBox {
                Button { tilGode = store.alleKategorierIBudsjett.first { $0.id == t.kategori_id } } label: {
                    HStack {
                        Image(systemName: "person").foregroundStyle(.tint).frame(width: 22)
                        VStack(alignment: .leading) {
                            Text(t.navn)
                            if t.betalt >= 0.5 {
                                Text("Betalt \(Fmt.belop(t.betalt)) i \(store.maned.formatted(.dateTime.month(.wide).locale(Locale(identifier: "nb_NO"))))")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                        Text(Fmt.belop(t.belop)).monospacedDigit()
                        Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(6)
            } label: { Text("Til gode for felles").font(.headline) }
        }
    }

    private var gjeldBoks: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 8) {
                if (plan?.gjeld ?? []).isEmpty { Text("Ingen gjeld registrert").foregroundStyle(.secondary) }
                ForEach(plan?.gjeld ?? []) { g in
                    Button { nedbetaling = g } label: {
                        HStack {
                            Image(systemName: g.type == "lan" ? "building.columns" : "creditcard").foregroundStyle(.tint).frame(width: 22)
                            VStack(alignment: .leading) {
                                Text(g.navn)
                                if let r = g.rente { Text("\(r.formatted(.number.precision(.fractionLength(0...2)))) % rente").font(.caption).foregroundStyle(.secondary) }
                            }
                            Spacer()
                            Text(Fmt.belop(-g.saldo)).monospacedDigit()
                            Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("Vis nedbetalingsplanen")
                }
            }
            .padding(6)
        } label: { Text("Gjeld").font(.headline) }
    }

    private var malBoks: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 10) {
                if (plan?.mal ?? []).isEmpty {
                    Text("For ting som ligger lenger fram: buffer, ny bil, oppussing, ferie neste sommer.").foregroundStyle(.secondary)
                }
                ForEach((plan?.mal ?? []).filter { !store.slettet.contains($0.id) }) { m in
                    // Ett klikk og pil, som gjelden over
                    Button { redigerMal = m } label: {
                        HStack {
                            MacMalRad(mal: m)
                            Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("Endre målet")
                    .contextMenu { Button("Rediger") { redigerMal = m } }
                }
                Button("Nytt mål") { nyttMal = true }
            }
            .padding(6)
        } label: { Text("Langtidsmål").font(.headline) }
    }

    private func hvem(_ h: String) -> Binding<Bool> {
        Binding(get: { !skjulteHvem.contains(h) }, set: { p in if p { skjulteHvem.remove(h) } else { skjulteHvem.insert(h) } })
    }

    /// Ved feil beholdes det som vises, og feilen vises (før ble grafen byttet ut med en evig spinner).
    private func last() async {
        async let p = API.shared.hent(Plan.self, "plan")
        async let h = API.shared.hent(Historikk.self, "historikk", ["maneder": 18])
        do { plan = try await p } catch { store.vis(error) }
        do { data = try await h } catch { store.vis(error) }
    }
}

struct MacMalRad: View {
    @EnvironmentObject var store: Store
    let mal: Plan.Mal

    private var naa: Double {
        if let k = mal.konto_id, let konto = store.oversikt?.kontoer.first(where: { $0.id == k }) { return konto.saldo }
        if let k = mal.kategori_id, let kat = store.alleKategorierIBudsjett.first(where: { $0.id == k }) { return kat.tilgjengelig }
        return 0
    }
    private var manedligBehov: Double? {
        guard let m = mal.malbelop, let d = mal.dato.flatMap(Fmt.dag) else { return mal.manedlig }
        let mnd = max(1, Date().manederTil(d))
        return max(0, (m - naa) / Double(mnd))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(mal.navn).strikethrough(mal.ferdig)
                Spacer()
                if let m = mal.malbelop { Text("\(Fmt.belop(naa)) av \(Fmt.belop(m))").monospacedDigit().foregroundStyle(.secondary) }
            }
            if let m = mal.malbelop, m > 0 { ProgressView(value: min(1, max(0, naa / m))) }
            HStack {
                if let d = mal.dato.flatMap(Fmt.dag) { Text("Innen \(d.formatted(date: .abbreviated, time: .omitted))") }
                Spacer()
                if let b = manedligBehov, b > 0.5 { Text("\(Fmt.belop(b)) i måneden") }
            }
            .font(.caption).foregroundStyle(.secondary)
        }
    }
}

struct MacLangtidsmal: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    let mal: Plan.Mal?
    @State private var navn = ""
    @State private var belopTekst = ""
    @State private var harDato = false
    @State private var dato = Date()
    @State private var kobling = ""
    @State private var notat = ""
    @State private var ferdig = false
    /// Sperre mot dobbeltklikk / dobbel Retur mens lagringen pågår
    @State private var lagrer = false
    /// Beløpet slik det ble vist (avrundet): står det urørt, beholdes det lagrede med øre
    @State private var vistBelop: String?
    /// Et mål du har fra før, lagres av seg selv, som på iPhone (Tor 7.12.2026). Slettet: ikke lagre på vei ut.
    @State private var forkast = false
    @State private var lagretTilstand: String?
    private var tilstand: String { [navn, belopTekst, "\(harDato)", Fmt.iso(dato), kobling, notat, "\(ferdig)"].joined(separator: "|") }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                TextField("Navn", text: $navn)
                TextField("Målbeløp", text: $belopTekst)
                Toggle("Har en frist", isOn: $harDato)
                if harDato { DatePicker("Innen", selection: $dato, displayedComponents: .date) }
                Picker("Følg saldoen til", selection: $kobling) {
                    Text("Ingen").tag("")
                    Section("Kontoer") { ForEach(store.oversikt?.kontoer ?? []) { k in Text(k.navn).tag("k:" + k.id) } }
                    Section("Kategorier") { ForEach(store.alleKategorierIBudsjett) { k in Text(k.navn).tag("c:" + k.id) } }
                }
                TextField("Notat", text: $notat, axis: .vertical).lineLimit(1...4)
                if mal != nil { Toggle("Nådd", isOn: $ferdig) }
            }
            .formStyle(.grouped)
            Divider()
            HStack {
                // Slettes med en gang, med angre-boble nederst (designgjennomgangen 20.12.2026)
                if mal != nil { Button("Slett", role: .destructive) { slett() }.disabled(lagrer) }
                Spacer()
                if mal == nil {
                    Button("Avbryt") { dismiss() }.keyboardShortcut(.cancelAction)
                    Button("Legg til") { Task { await lagre() } }.keyboardShortcut(.defaultAction)
                        .disabled(navn.trimmingCharacters(in: .whitespaces).isEmpty || lagrer)
                } else {
                    Button("Ferdig") { dismiss() }.keyboardShortcut(.defaultAction)
                }
            }
            .padding(14)
        }
        .frame(width: 460, height: 420)
        .onAppear {
            guard let m = mal else { return }
            navn = m.navn
            if let b = m.malbelop { belopTekst = Fmt.kolonne(b) }
            vistBelop = belopTekst
            if let d = m.dato.flatMap(Fmt.dag) { dato = d; harDato = true }
            if let k = m.konto_id { kobling = "k:" + k } else if let c = m.kategori_id { kobling = "c:" + c }
            notat = m.notat ?? ""
            ferdig = m.ferdig
            lagretTilstand = tilstand
        }
        .lagreVedBortgang { autolagre() }
    }

    /// Bare når noe er endret, og aldri med tomt navn
    private func autolagre() {
        guard mal != nil, !forkast, let l = lagretTilstand, l != tilstand,
              !navn.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        lagretTilstand = tilstand
        send()
    }

    private func lagre() async {
        send()
        dismiss()
    }

    private func send() {
        // Som på iPhone: et beløp som ikke kan leses, sletter ikke det som var (kontroll 2026-12-22-ko-budsjett-14)
        var belop = belopTekst == vistBelop ? mal?.malbelop : tolkBelop(belopTekst)
        if belop == nil, !belopTekst.trimmingCharacters(in: .whitespaces).isEmpty { store.ugyldigBelop(belopTekst); belop = mal?.malbelop }
        var b: [String: Any] = [
            "navn": navn.trimmingCharacters(in: .whitespaces),
            "malbelop": jsonVerdi(belop),
            "dato": jsonVerdi(harDato ? Fmt.iso(dato) : nil),
            "notat": jsonVerdi(notat.isEmpty ? nil : notat),
            "ferdig": ferdig,
            "konto_id": jsonVerdi(kobling.hasPrefix("k:") ? String(kobling.dropFirst(2)) : nil),
            "kategori_id": jsonVerdi(kobling.hasPrefix("c:") ? String(kobling.dropFirst(2)) : nil),
        ]
        if let id = mal?.id { b["id"] = id }
        // Lukker med en gang og sendes i bakgrunnen med klient-id (gk-budsjett-07, -09)
        store.sendNy("langtidsmal_lagre", b)
    }

    private func slett() {
        guard let m = mal, !lagrer else { return }
        forkast = true
        store.slettMalMedAngre(m.id, navn: m.navn)
        dismiss()
    }
}
