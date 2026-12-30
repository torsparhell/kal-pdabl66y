import SwiftUI

// Kategorisiden (posteringene) og inntektssiden – de samme på iPhone og Mac (Tor 23.12.2026).
// Fila er delt med Mac-appen, så ingen UIKit her uten #if os(iOS).

struct Inntekt: Decodable, Identifiable, Hashable {
    var id: String; var navn: String; var dato: String; var belop: Double; var fast: Bool
}
struct VentetInntekt: Decodable, Identifiable, Hashable {
    var navn: String; var dag: Int; var belop: Double
    var id: String { navn }
}
struct Inntekter: Decodable {
    var mottatt: [Inntekt]; var ikke_med: [Inntekt]; var ventes: [VentetInntekt]

    /// Linja under «Klar til fordeling»: har de faste inntektene kommet?
    var status: (tekst: String, kommet: Bool)? {
        if let v = ventes.first { return ("Venter på \(v.navn), ca. \(v.dag).", false) }
        if let s = mottatt.filter(\.fast).map(\.dato).max() { return ("Lønn kommet \(Fmt.kortDato(s))", true) }
        if let s = mottatt.map(\.dato).max() { return ("Sist inntekt \(Fmt.kortDato(s))", true) }
        return ("Ingen inntekt ennå", false)
    }
}
private struct FlyttSvar: Decodable { var forslag: [String: String] }

// MARK: - Fordel-knappen

/// Delt knapp: trykk på beløpet fordeler med en gang, pila åpner de andre valgene.
/// Bare på kategorien felles skylder penger (25.12.2026): fordel hele beløpet, eller en del av det, dit.
struct BetalTilbake: View {
    @EnvironmentObject var store: Store
    let kategori: BudsjettKategori
    @State private var del = ""

    var body: some View {
        // Ikke i en måned før gjelden oppsto: der ble pengene lagt av, men gjelden sto som før (kontroll 26.12.2026)
        if let ov = store.oversikt, let t = ov.skylder, t.kategori_id == kategori.id, t.gjelder(ov.maned) {
            VStack(alignment: .leading, spacing: 8) {
                Button("Betal tilbake \(Fmt.belop(t.belop))", systemImage: "arrow.uturn.backward.circle") { betal(t.belop, t) }
                    .buttonStyle(.bordered)
                HStack {
                    TextField("Del av beløpet", text: $del)
                        .textFieldStyle(.roundedBorder).monospacedDigit()
                        #if os(iOS)
                        .keyboardType(.decimalPad)
                        #endif
                        .onSubmit { betalDel(t) }
                    Button("Betal del") { betalDel(t) }
                        .disabled((tolkBelop(del) ?? 0) <= 0)
                }
                if mangler(t) > 0 {
                    Text("Månedens faste \(Fmt.belop(mangler(t))) fordeles i tillegg")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }

    /// Den faste sparingen teller ikke som tilbakebetaling. Er den ikke fordelt ennå i måneden, legges den med.
    private func mangler(_ t: Oversikt.TilGode) -> Double { Self.mangler(t, fordelt: kategori.fordelt) }
    static func mangler(_ t: Oversikt.TilGode, fordelt: Double) -> Double { max(0, (t.fast ?? 0) - fordelt) }
    /// Det kategorien skal stå med etter at `belop` er betalt tilbake
    static func nyttFordelt(_ t: Oversikt.TilGode, fordelt: Double, betal belop: Double) -> Double { fordelt + mangler(t, fordelt: fordelt) + belop }

    private func betalDel(_ t: Oversikt.TilGode) {
        guard let v = tolkBelop(del), v > 0 else { return }
        del = ""
        betal(min(v, t.belop), t)
    }

    private func betal(_ belop: Double, _ t: Oversikt.TilGode) {
        let s = store, k = kategori, maned = store.manedIso, for_ = kategori.fordelt
        let ny = Self.nyttFordelt(t, fordelt: for_, betal: belop)
        Task {
            guard await s.fordel(k.id, ny, maned: maned) else { return }
            s.tilbyAngre("Betalt tilbake \(Fmt.belop(belop))", angre: { await s.fordel(k.id, for_, maned: maned) })
        }
    }
}

struct FordelKnapp: View {
    @EnvironmentObject var store: Store
    let kategori: BudsjettKategori
    var skrivBelop: (() -> Void)? = nil
    var flyttPenger: () -> Void

    /// Regnes på maskinen, uten å spørre serveren (Tor 23.12): dekk det som er brukt, og i denne måneden og framover
    /// også målet. En måned som er over, fylles bare opp til faktisk forbruk.
    private var belop: Double {
        let mal = store.maned < Date().forsteIManed ? 0 : kategori.mal_behov ?? 0
        return kategori.fordelt + max(0, mal, kategori.spesial == nil ? -kategori.tilgjengelig : 0)
    }
    private var ferdig: Bool { abs(belop - kategori.fordelt) < 0.005 }

    var body: some View {
        HStack(spacing: 2) {
            Button { fordel(belop) } label: {
                HStack(spacing: 6) {
                    Image(systemName: ferdig ? "checkmark" : "wand.and.stars")
                    Text("\(ferdig ? "Fordelt" : "Fordel") \(Fmt.kolonne(belop))").monospacedDigit()
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .disabled(ferdig)
            Menu {
                if let s = kategori.snitt12, s > 0.5 { Button("Snitt 12 måneder  \(Fmt.kolonne(s))") { fordel(s) } }
                if let skrivBelop { Button("Skriv beløp", systemImage: "keyboard") { skrivBelop() } }
                Button("Flytt penger", systemImage: "arrow.left.arrow.right") { flyttPenger() }
                Button("Nullstill", systemImage: "arrow.counterclockwise") { fordel(0) }
            } label: {
                // Samme innhold, usynlig, som i knappen ved siden av, så de to blir like høye
                ZStack {
                    Image(systemName: ferdig ? "checkmark" : "wand.and.stars").hidden()
                    Text(verbatim: "0").hidden()
                    Image(systemName: "chevron.down")
                }
                .frame(width: 24)
            }
            .menuStyle(.button)
            .buttonStyle(.borderedProminent)
            .menuIndicator(.hidden)
            .fixedSize()
            .accessibilityLabel("Andre valg")
        }
    }

    private func fordel(_ ny: Double) {
        let for_ = kategori.fordelt, id = kategori.id, maned = store.manedIso, s = store
        guard abs(ny - for_) > 0.004 else { return }
        Task {
            guard await s.fordel(id, ny, maned: maned) else { return }
            s.tilbyAngre("\(kategori.navn): fordelt \(Fmt.kolonne(ny))", angre: { await s.fordel(id, for_, maned: maned) })
        }
    }
}

// MARK: - Posteringene i en kategori

struct KategoriPosteringer<Topp: View>: View {
    @EnvironmentObject var store: Store
    let kategori: BudsjettKategori
    var sok: String = ""
    @Binding var velger: Bool
    var rediger: (Transaksjon) -> Void
    @ViewBuilder var topp: () -> Topp

    @State private var transaksjoner: [Transaksjon] = []
    /// Kategori og måned lista viser, og om den er hentet minst én gang
    @State private var vist = ""
    @State private var lastet = false
    @State private var forslag: [String: String] = [:]
    /// Kjøp fra tidligere måneder, nyeste først (Tor 24.12.2026)
    @State private var eldre: [Transaksjon] = []
    @State private var eldreGrense = 100
    @State private var finnesEldre = false
    @State private var valgte: Set<String> = []
    /// Plass til to sifre i dagen, også med stor skrift
    @ScaledMetric(relativeTo: .subheadline) private var dagbredde: CGFloat = 22
    #if os(iOS)
    @State private var apen: Transaksjon?
    @State private var valg: KategoriValg = .ingen
    #endif

    private var synlige: [Transaksjon] { utvalg(transaksjoner) }
    private func utvalg(_ liste: [Transaksjon]) -> [Transaksjon] {
        liste.filter { t in !store.slettet.contains(t.id) && (sok.isEmpty || t.tittel.localizedCaseInsensitiveContains(sok)) }
    }
    /// De tidligere kjøpene delt opp per måned
    private var eldreManeder: [(maned: String, kjop: [Transaksjon])] {
        utvalg(eldre).reduce(into: []) { r, t in
            let m = String(t.dato.prefix(7)) + "-01"
            if r.last?.maned == m { r[r.count - 1].kjop.append(t) } else { r.append((m, [t])) }
        }
    }

    var body: some View {
        List {
            Section {
                topp().listRowSeparator(.hidden)
                if velger {
                    HStack {
                        Menu(valgte.isEmpty ? "Merk kjøp" : "Flytt \(valgte.count) til") { kategoriValg { flytt(Array(valgte), til: $0) } }
                            .disabled(valgte.isEmpty)
                        Spacer()
                        Button("Avbryt") { velger = false; valgte = [] }.buttonStyle(.borderless)
                    }
                }
            }
            Section {
                if synlige.isEmpty && lastet { Text("Ingen transaksjoner").foregroundStyle(.secondary) }
                ForEach(synlige) { t in rad(t) }
            }
            ForEach(eldreManeder, id: \.maned) { m in
                Section(Fmt.dag(m.maned).map { Fmt.manedNavn($0) } ?? m.maned) {
                    ForEach(m.kjop) { t in rad(t) }
                }
            }
            if finnesEldre {
                Button("Vis eldre") { eldreGrense += 200; Task { await lastEldre() } }
            }
        }
        .listStyle(.plain)
        .refreshable { await store.last(); await last() }
        .task(id: "\(kategori.id)\(store.manedIso)\(kategori.aktivitet)") { await last() }
        .onChange(of: store.transaksjonerEndret) { Task { await last() } }
        #if os(iOS)
        .navigationDestination(item: $apen) { t in
            KategoriVelger(valg: $valg, kontoId: nil, forslag: forslag[t.id])
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button { rediger(t) } label: { Label("Rediger kjøpet", systemImage: "pencil") }
                    }
                }
        }
        .onChange(of: valg) { _, ny in
            guard let t = apen, case .kategori(let id) = ny, id != kategori.id else { return }
            flytt([t.id], til: id)
        }
        #endif
    }

    private func rad(_ t: Transaksjon) -> some View {
        let delt = !(t.deler ?? []).isEmpty
        // Av et oppdelt kjøp vises delen som hører til her, så radene stemmer med «brukt» øverst
        let belop = t.belop(iKategori: kategori.id)
        return HStack(spacing: 8) {
            Button { trykk(t, delt: delt) } label: {
                HStack(spacing: 8) {
                    if velger {
                        Image(systemName: valgte.contains(t.id) ? "checkmark.circle.fill" : "circle").foregroundStyle(.tint)
                    }
                    Text(String(Int(t.dato.suffix(2)) ?? 0)).foregroundStyle(.secondary).monospacedDigit().fixedSize().frame(width: dagbredde, alignment: .leading)
                    Text(t.tittel).multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if !velger && !delt {
                if let til = forslag[t.id], let navn = store.kategoriNavn(til) {
                    Button(navn) { flytt([t.id], til: til) }
                        .buttonStyle(.bordered).controlSize(.mini)
                        .accessibilityLabel("Flytt til \(navn)")
                } else {
                    #if os(iOS)
                    Button { trykk(t, delt: delt) } label: { Image(systemName: "folder").foregroundStyle(.secondary) }
                        .buttonStyle(.borderless)
                        .accessibilityLabel("Flytt")
                    #else
                    Menu { kategoriValg { flytt([t.id], til: $0) } } label: { Image(systemName: "folder") }
                        .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                    #endif
                }
            }
            Button { trykk(t, delt: delt) } label: {
                VStack(alignment: .trailing) {
                    Text(belop > 0 ? "+\(Fmt.kolonne(belop))" : Fmt.kolonne(-belop))
                        .foregroundStyle(belop > 0 ? Color.green : Color.primary)
                    if abs(belop - t.belop) > 0.004 {
                        Text("av \(Fmt.kolonne(abs(t.belop)))").font(.caption).foregroundStyle(.secondary)
                    }
                }
                .monospacedDigit().fixedSize()
                .frame(minWidth: 52, alignment: .trailing)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .font(.subheadline)
        .contextMenu { Button("Rediger", systemImage: "pencil") { rediger(t) } }
        .accessibilityAction(named: "Rediger") { rediger(t) }
    }

    /// Trykk på raden: merk (flervalg) eller velg kategori (iPhone)
    private func trykk(_ t: Transaksjon, delt: Bool) {
        if velger {
            if delt { return }
            if valgte.contains(t.id) { valgte.remove(t.id) } else { valgte.insert(t.id) }
        } else {
            #if os(iOS)
            if delt { rediger(t) } else { valg = .kategori(kategori.id); apen = t }
            #endif
        }
    }

    @ViewBuilder private func kategoriValg(_ velg: @escaping (String) -> Void) -> some View {
        ForEach(store.valgbareGrupper) { par in
            Section(par.gruppe.navn) {
                ForEach(par.kategorier.filter { $0.id != kategori.id }) { k in Button(k.navn) { velg(k.id) } }
            }
        }
    }

    private func flytt(_ ids: [String], til: String) {
        let fra = kategori.id, s = store, navn = s.kategoriNavn(til) ?? "annen kategori"
        let for_ = transaksjoner, eldreFor = eldre, liste = vist
        transaksjoner.removeAll { ids.contains($0.id) }
        eldre.removeAll { ids.contains($0.id) }
        valgte = []; velger = false
        Task {
            // Sa serveren nei, kommer kjøpene tilbake i lista (banneret viser feilen)
            guard await s.settKategori(ids, til) else {
                if vist == liste { withAnimation(Bevegelse.snappy) { transaksjoner = for_; eldre = eldreFor } }
                await last()
                return
            }
            s.tilbyAngre("Flyttet til \(navn)", angre: {
                await s.settKategori(ids, fra)
                await s.last()
            })
            await s.last()
        }
    }

    private func last() async {
        let filter: [String: Any] = ["kategori_id": kategori.id, "maned": store.manedIso]
        let nokkel = kategori.id + store.manedIso
        if vist != nokkel {
            vist = nokkel
            let lagret = API.shared.lagredeTransaksjoner(filter)
            transaksjoner = lagret ?? []
            lastet = lagret != nil
            eldre = []; finnesEldre = false; eldreGrense = 100
        }
        // Feilet hentingen, beholdes forrige liste (feilen vises)
        if let l = await store.transaksjoner(filter) { transaksjoner = l; lastet = true }
        await lastEldre()
        // Forslagene kommer etterpå og er bare pynt på lista: uten svar vises mappeikonet
        if let f = try? await API.shared.hent(FlyttSvar.self, "flytt_forslag", ["maned": store.manedIso, "kategori_id": kategori.id]) {
            forslag = f.forslag
        }
    }

    private func lastEldre() async {
        let nokkel = vist, grense = eldreGrense, for_ = store.manedIso
        let filter: [String: Any] = ["kategori_id": kategori.id, "for_dato": for_, "limit": grense]
        if eldre.isEmpty, let l = API.shared.lagret(TransaksjonListe.self, "transaksjoner", filter)?.transaksjoner { eldre = l }
        guard let l = await store.transaksjoner(filter), nokkel == vist, grense == eldreGrense else { return }
        eldre = l.filter { $0.dato < for_ }
        finnesEldre = l.count >= grense && grense < 900
    }
}

// MARK: - Inntekter

struct InntekterView: View {
    @EnvironmentObject var store: Store
    let maned: Date
    @State private var data: Inntekter?
    @State private var feil = false

    private var manedIso: String { Fmt.iso(maned) }
    private var erNa: Bool { manedIso >= Fmt.iso(Date().forsteIManed) }

    var body: some View {
        List {
            if let d = data {
                Section {
                    VStack(alignment: .leading) {
                        Text(Fmt.belop(d.mottatt.reduce(0) { $0 + $1.belop })).font(.title.bold()).monospacedDigit().foregroundStyle(.green)
                        Text("teller i budsjettet").foregroundStyle(.secondary)
                    }
                }
                if erNa { banken }
                let faste = d.mottatt.filter(\.fast)
                if !faste.isEmpty || !d.ventes.isEmpty {
                    Section("Faste inntekter") {
                        ForEach(faste) { i in rad(i, merke: "checkmark.circle.fill", under: "\(Fmt.kortDato(i.dato)) · tatt med") }
                        ForEach(d.ventes) { v in
                            HStack {
                                Image(systemName: "clock").foregroundStyle(.secondary)
                                VStack(alignment: .leading) {
                                    Text(v.navn)
                                    Text("ventes ca. \(v.dag).").font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text(Fmt.kolonne(v.belop)).monospacedDigit().foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                if !d.ikke_med.isEmpty {
                    Section("Ikke tatt med") {
                        ForEach(d.ikke_med) { i in
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(i.navn).foregroundStyle(.orange)
                                    Text("\(Fmt.kortDato(i.dato)) · \(Fmt.kolonne(i.belop))").font(.caption).foregroundStyle(.secondary).monospacedDigit()
                                }
                                Spacer()
                                Button("Ta med") { taMed(i) }.buttonStyle(.bordered).controlSize(.small)
                                    .disabled(store.inntektKategori == nil)
                            }
                        }
                    }
                }
                let andre = d.mottatt.filter { !$0.fast }
                if !andre.isEmpty {
                    Section("Andre") { ForEach(andre) { i in rad(i, merke: nil, under: Fmt.kortDato(i.dato)) } }
                }
                Section {
                    NavigationLink("Forrige måned") { InntekterView(maned: maned.leggTilManeder(-1)) }
                    if let a = store.oversikt?.pengealder { LabeledContent("Pengealder", value: "\(a) dager") }
                }
            }
        }
        .overlay {
            if data == nil {
                if feil { IkkeHentet { Task { await last() } } } else { ProgressView() }
            }
        }
        .navigationTitle("Inntekter \(Fmt.manedNavn(maned).lowercased())")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { Task { await store.synk(); await last() } } label: {
                    if store.synker { ProgressView() } else { Label("Hent fra banken", systemImage: "arrow.clockwise") }
                }
            }
        }
        .task(id: store.transaksjonerEndret) { await last() }
        .refreshable { Task { await store.synk(); await last() } }
    }

    /// Hva appen tror står i banken: bankens siste tall, og appens eget når de ikke stemmer
    private var banken: some View {
        let kontoer = store.oversikt?.kontoer ?? []
        return Section("I banken") {
            ForEach(kontoer) { k in
                #if os(iOS)
                NavigationLink { KontoView(konto: k) } label: { kontoRad(k) }
                #else
                kontoRad(k)
                #endif
            }
        }
    }

    private func kontoRad(_ k: Konto) -> some View {
        HStack {
            VStack(alignment: .leading) {
                Text(k.navn)
                if let t = k.saldo_tid { Text("hentet \(Self.tid(t))").font(.caption).foregroundStyle(.secondary) }
                if let b = k.saldo_bank, abs(b - k.saldo) > 0.5 {
                    Text("Appen: \(Fmt.kolonne(k.saldo))").font(.caption).foregroundStyle(.orange).monospacedDigit()
                }
            }
            Spacer()
            Text(Fmt.kolonne(k.saldo_bank ?? k.saldo)).monospacedDigit()
        }
    }

    /// «05:50» i dag, ellers «21. des.»
    static func tid(_ s: String) -> String {
        let les = ISO8601DateFormatter()
        les.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        // Basen gir seks desimaler, leseren tar tre
        let kort = s.replacingOccurrences(of: #"(\.\d{3})\d+"#, with: "$1", options: .regularExpression)
        guard let d = les.date(from: kort) ?? ISO8601DateFormatter().date(from: s) else { return Fmt.kortDato(s) }
        if Calendar.current.isDateInToday(d) { return d.formatted(.dateTime.hour().minute().locale(Locale(identifier: "nb_NO"))) }
        return Fmt.kortDato(Fmt.iso(d))
    }

    private func rad(_ i: Inntekt, merke: String?, under: String) -> some View {
        HStack {
            if let merke { Image(systemName: merke).foregroundStyle(.green) }
            VStack(alignment: .leading) {
                Text(i.navn)
                Text(under).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Text(Fmt.kolonne(i.belop)).monospacedDigit()
        }
    }

    private func taMed(_ i: Inntekt) {
        guard let inn = store.inntektKategori?.id else { return }
        let s = store
        Task {
            guard await s.settKategori([i.id], inn) else { await last(); return }
            s.tilbyAngre("Tatt med i budsjettet", angre: { await s.settKategori([i.id], nil); await s.last(); await last() })
            await s.last(); await last()
        }
    }

    private func last() async {
        if data == nil { data = API.shared.lagret(Inntekter.self, "inntekter", ["maned": manedIso]) }
        do {
            data = try await API.shared.hent(Inntekter.self, "inntekter", ["maned": manedIso])
            if feil { feil = false; store.hentetLikevel() }
        } catch {
            if Store.avbrutt(error) { return }
            feil = true
            store.vis(error, provIgjen: { await last() })
        }
    }
}

/// Linja om lønna under «Klar til fordeling»
struct InntektStatus: View {
    @EnvironmentObject var store: Store
    @State private var data: Inntekter?
    var body: some View {
        HStack(spacing: 5) {
            if let s = data?.status {
                Image(systemName: s.kommet ? "checkmark.circle.fill" : "clock")
                Text(s.tekst)
            } else {
                Text("Inntekter")
            }
        }
        .font(.subheadline)
        .foregroundStyle(data?.status?.kommet == true ? Color.green : Color.secondary)
        .task(id: "\(store.manedIso)\(store.oversikt?.inntekt_maned ?? 0)") {
            data = API.shared.lagret(Inntekter.self, "inntekter", ["maned": store.manedIso])
            if let fersk = try? await API.shared.hent(Inntekter.self, "inntekter", ["maned": store.manedIso]) { data = fersk }
        }
    }
}
