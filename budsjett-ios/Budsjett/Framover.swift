import SwiftUI

// Forventede måneder (Tor 23.12.2026): anslag framover i grått, uten å røre pengene som kan fordeles nå.
// Delt med Mac-appen.

struct PrognosePost: Decodable, Identifiable, Hashable {
    var id: String; var navn: String; var gruppe: String; var belop: Double; var kilde: String
    var mal_belop: Double?; var spart: Double?
    /// Måneden beløpet ble satt i, er passert: angrepila står i den første måneden framover i stedet
    var kan_angres: Bool?
    /// Hvorfor beløpet er som det er (Tor 26.12.2026)
    var grunn: String?
    /// Penger som kommer fast inn på kategorien hver måned og blir der
    var fast_inn: Double?
    /// Tilbakebetaling av gjeld: vises under Inntekt til den er borte
    var som_inntekt: Bool?; var gjeld_rest: Double?
}
struct PrognoseManed: Decodable, Identifiable, Hashable {
    var maned: String; var inn: Double; var inn_endret: Bool; var inn_videre: Bool?; var inn_kan_angres: Bool?; var ut: Double; var til_overs: Double; var samlet: Double
    var inn_grunn: String?
    var poster: [PrognosePost]
    var id: String { maned }
    var navn: String { Fmt.dag(maned).map { Fmt.manedNavn($0) } ?? maned }
    /// Det som kommer inn utenom lønn, og utgiftene uten det
    var andreInn: [PrognosePost] { poster.filter { $0.som_inntekt == true } }
    var utgifter: Double { ut - andreInn.reduce(0) { $0 + $1.belop } }
}
/// Beløpet en kategori har i en bestemt måned
struct EgetBelop: Decodable, Hashable { var maned: String; var belop: Double }
private struct Prognose: Decodable { var maneder: [PrognoseManed]; var egne: [String: [EgetBelop]]? }
/// Radene slik de var før en endring. Sendes tilbake uendret når Tor trykker Angre.
private struct Endret: Decodable {
    struct Rad: Codable { var maned: String; var belop: Double?; var grunn: String?; var forslag_belop: Double?; var forslag_grunn: String? }
    var forrige: [Rad]?
}
/// En linje under en åpen rad: en inntekt, eller en måneds forbruk i kategorien (uten navn)
private struct UnderRad: Decodable, Identifiable { var id: String; var navn: String?; var dato: String; var belop: Double }
private struct UnderRader: Decodable { var rader: [UnderRad]; var turer: Bool? }

private func lagretPrognose(_ til: Date) -> Prognose? {
    API.shared.lagret(Prognose.self, "prognose", ["til": Fmt.iso(til)])
}

private func hentPrognose(_ til: Date) async throws -> Prognose {
    try await API.shared.hent(Prognose.self, "prognose", ["til": Fmt.iso(til)])
}

/// Én framtidig måned som liste. `bunn` er det skjermen legger til nederst.
struct PrognoseListe<Bunn: View>: View {
    @Lager var store: Store
    let maned: Date
    @ViewBuilder var bunn: () -> Bunn
    @State private var data: PrognoseManed?
    /// Kategoriene (og «inntekt») som har egne beløp i flere måneder
    @State private var egne: [String: [EgetBelop]] = [:]
    /// Endringen som venter på om den gjelder bare måneden eller også de neste
    @State private var endring: Endringsvalg?
    @State private var feil = false
    /// Raden som redigeres («inntekt» eller kategoriens id)
    @State private var redigerer: String?
    @State private var tekst = ""
    @FocusState private var fokus: Bool
    /// Raden som viser historikken sin under seg («inntekt» eller kategoriens id)
    @State private var apen: String?
    @State private var historikk: [String: [UnderRad]] = [:]
    /// Rader som viser turer i stedet for måneder («Ferie»)
    @State private var turrader: Set<String> = []
    #if os(macOS)
    @State private var visPoster = false
    #endif

    /// Endres en post (ny, skjult, nytt navn), hentes anslaget på nytt
    private var poststempel: String { store.kategorier.map { "\($0.id)\($0.skjult)\($0.navn)" }.joined() }

    var body: some View {
        List {
            #if os(iOS)
            PCParingKort()
            #endif
            if let d = data {
                Section {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Forventet til overs i \(d.navn.lowercased())").foregroundStyle(.secondary)
                        Text(Fmt.belop(d.til_overs)).font(.title.bold()).monospacedDigit()
                            .foregroundStyle(d.til_overs < 0 ? Color.orange : Color.green)
                        Text("Til rådighet innen da: **\(Fmt.belop(d.samlet))**").monospacedDigit()
                        Text("Tar ingenting av pengene du har nå").font(.caption).foregroundStyle(.secondary)
                    }
                    rad("inntekt", "Inntekt", d.inn, endret: d.inn_endret, angres: d.inn_kan_angres == true, under: d.inn_videre == true ? "videreført" : nil, kategori: nil)
                    if apen == "inntekt" { forklaring(d.inn, d.inn_grunn); historikkRader("inntekt") }
                    ForEach(d.andreInn) { p in
                        rad(p.id, p.navn, -p.belop, endret: p.kilde == "endret", angres: p.kan_angres == true, under: under(p), kategori: p.id)
                        if apen == p.id { forklaring(-p.belop, p.grunn) }
                    }
                    LabeledContent("Utgifter", value: Fmt.kolonne(d.utgifter)).monospacedDigit()
                }
                ForEach(grupper(d), id: \.self) { g in
                    Section(g) {
                        ForEach(d.poster.filter { $0.gruppe == g && $0.som_inntekt != true }) { p in
                            rad(p.id, p.navn, p.belop, endret: p.kilde == "endret", angres: p.kan_angres == true, under: under(p), kategori: p.id)
                            if apen == p.id { forklaring(p.belop, p.grunn); historikkRader(p.id) }
                        }
                    }
                }
            } else {
                Section {
                    if feil { IkkeHentet { Task { await last() } } } else { ProgressView().frame(maxWidth: .infinity) }
                }
            }
            Section {
                #if os(iOS)
                NavigationLink { KategoriAdmin().angreBoble() } label: { Label("Legg til eller skjul poster", systemImage: "square.and.pencil") }
                #else
                Button("Legg til eller skjul poster", systemImage: "square.and.pencil") { visPoster = true }
                #endif
            }
            bunn()
        }
        #if os(macOS)
        .sheet(isPresented: $visPoster) {
            VStack(spacing: 0) {
                KategorierFane()
                HStack { Spacer(); Button("Lukk") { visPoster = false } }.padding(12)
            }
            .frame(minWidth: 460, minHeight: 560)
            .angreBoble()
            .feilBannerIArk()
        }
        #endif
        .sheet(item: $endring) { e in
            EndringsvalgArk(valg: e, maned: maned) { gjelder in
                endring = nil
                if let gjelder { sett(e.nokkel == "inntekt" ? nil : e.nokkel, e.ny, gjelder: gjelder, navn: e.navn) }
            }
        }
        .refreshable { await last() }
        .task(id: "\(Fmt.iso(maned))\(store.transaksjonerEndret)\(poststempel)") { await last() }
        .onChange(of: fokus) { gammel, ny in if gammel && !ny { lagre() } }
        // Går han fra siden mens han skriver, kan det ikke spørres: da gjelder endringen bare måneden
        .lagreVedBortgang { lagre(spor: false) }
    }

    private func grupper(_ d: PrognoseManed) -> [String] {
        d.poster.filter { $0.som_inntekt != true }.reduce(into: []) { r, p in if !r.contains(p.gruppe) { r.append(p.gruppe) } }
    }

    private func under(_ p: PrognosePost) -> String? {
        if let rest = p.gjeld_rest { return rest < 0.5 ? "siste gang, da er gjelden borte" : "\(Fmt.kolonne(rest)) igjen av gjelden etterpå" }
        if let inn = p.fast_inn, let s = p.spart { return "\(Fmt.kolonne(inn)) inn i måneden · \(Fmt.kolonne(s)) spart" }
        if let m = p.mal_belop, let s = p.spart { return "spart \(Fmt.kolonne(s)) av \(Fmt.kolonne(m))" }
        switch p.kilde {
        case "snitt": return p.belop > 0 ? "snitt 12 md" : nil
        case "beregnet": return egne[p.id] == nil ? "beregnet" : "eget beløp i \(manedLiten)"
        case "mal": return "mål"
        case "endret": return "endret av deg"
        case "videre": return "videreført"
        case "fordelt": return "fordelt"
        default: return nil
        }
    }

    private var manedLiten: String { maned.formatted(.dateTime.month(.wide).locale(Locale(identifier: "nb_NO"))) }

    /// Hvorfor beløpet er som det er, øverst når raden er åpen (Tor 26.12.2026)
    @ViewBuilder
    private func forklaring(_ belop: Double, _ grunn: String?) -> some View {
        if let grunn {
            Label {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Derfor \(Fmt.belop(belop))").fontWeight(.medium).monospacedDigit()
                    Text(grunn).fixedSize(horizontal: false, vertical: true)
                }
            } icon: { Image(systemName: "info.circle").foregroundStyle(.tint) }
            .font(.subheadline)
            .listRowBackground(Color.accentColor.opacity(0.1))
        }
    }

    private func rad(_ nokkel: String, _ navn: String, _ belop: Double, endret: Bool, angres: Bool, under: String?, kategori: String?) -> some View {
        HStack {
            Button { visHistorikk(apen == nokkel ? nil : nokkel) } label: {
                HStack(spacing: 6) {
                    VStack(alignment: .leading) {
                        Text(navn).multilineTextAlignment(.leading)
                        if let under { Text(under).font(.caption).foregroundStyle(.secondary) }
                    }
                    Image(systemName: "chevron.down").font(.caption2).foregroundStyle(.tertiary)
                        .rotationEffect(.degrees(apen == nokkel ? 180 : 0))
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.borderless).foregroundStyle(.primary)
            .accessibilityHint(apen == nokkel ? "Skjul historikken" : "Vis historikken")
            // Er måneden beløpet ble satt i passert, setter pila i den første måneden framover forslaget tilbake derfra
            if endret || angres {
                Button { sett(kategori, nil, forslag: angres) } label: { Image(systemName: "arrow.uturn.backward") }
                    .buttonStyle(.borderless).accessibilityLabel("Tilbake til forslaget")
            }
            if redigerer == nokkel {
                TextField("0", text: $tekst)
                    #if os(iOS)
                    .keyboardType(.numbersAndPunctuation)
                    #endif
                    .multilineTextAlignment(.trailing).monospacedDigit().frame(width: 110)
                    .focused($fokus).onSubmit { fokus = false }
            } else {
                // Ekte fordelt penger endres i det vanlige budsjettet, ikke her
                Button(Fmt.kolonne(belop)) {
                    lagre()
                    redigerer = nokkel; tekst = String(Int(belop)); fokus = true
                    visHistorikk(nokkel)
                }
                .buttonStyle(.borderless).monospacedDigit().foregroundStyle(.secondary)
                .disabled(under == "fordelt")
            }
        }
    }

    @ViewBuilder
    private func historikkRader(_ nokkel: String) -> some View {
        if let rader = historikk[nokkel] {
            if rader.isEmpty { Text(turrader.contains(nokkel) ? "Ingen turer ført ennå" : "Ingen inntekter ført ennå").font(.subheadline).foregroundStyle(.secondary) }
            ForEach(rader) { r in
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading) {
                        if let n = r.navn {
                            Text(n)
                            if !r.dato.isEmpty { Text(datoMedAr(r.dato)).font(.caption).foregroundStyle(.secondary) }
                        } else {
                            Text(Fmt.dag(r.dato).map { Fmt.manedNavn($0) } ?? r.dato)
                        }
                    }
                    Spacer()
                    Text(Fmt.kolonne(r.belop)).monospacedDigit().fixedSize()
                }
                .font(.subheadline)
                .padding(.leading, 16)
            }
        } else {
            ProgressView().frame(maxWidth: .infinity)
        }
    }

    private func datoMedAr(_ s: String) -> String {
        guard let d = Fmt.dag(s) else { return s }
        return d.formatted(.dateTime.day().month(.abbreviated).year().locale(Locale(identifier: "nb_NO")))
    }

    private func visHistorikk(_ nokkel: String?) {
        withAnimation { apen = nokkel }
        if let nokkel { Task { await hentHistorikk(nokkel) } }
    }

    private func hentHistorikk(_ nokkel: String) async {
        let body: [String: Any] = nokkel == "inntekt" ? [:] : ["kategori_id": nokkel]
        if historikk[nokkel] == nil, let h = API.shared.lagret(UnderRader.self, "prognose_historikk", body) {
            historikk[nokkel] = h.rader
            if h.turer == true { turrader.insert(nokkel) }
        }
        do {
            let h = try await API.shared.hent(UnderRader.self, "prognose_historikk", body)
            if h.turer == true { turrader.insert(nokkel) }
            withAnimation { historikk[nokkel] = h.rader }
        } catch { store.vis(error) }
    }

    private func lagre(spor: Bool = true) {
        guard let nokkel = redigerer else { return }
        redigerer = nil
        let post = data?.poster.first { $0.id == nokkel }
        let gammel = nokkel == "inntekt" ? data?.inn : post?.som_inntekt == true ? post.map { -$0.belop } : post?.belop
        guard let ny = tolkBelop(tekst), ny >= 0, ny != gammel else { return }
        let navn = post?.navn ?? "Inntekt"
        if let e = egne[nokkel], spor {
            endring = Endringsvalg(nokkel: nokkel, navn: navn, gammel: gammel ?? 0, ny: ny, egne: e)
        } else {
            sett(nokkel == "inntekt" ? nil : nokkel, ny, gjelder: egne[nokkel] == nil ? nil : "bare", navn: navn)
        }
    }

    private func sett(_ kategori: String?, _ belop: Double?, forslag: Bool = false, gjelder: String? = nil, navn: String? = nil) {
        let m = Fmt.iso(maned)
        Task {
            var body: [String: Any] = ["maned": m, "belop": belop.map { $0 as Any } ?? NSNull()]
            if let kategori { body["kategori_id"] = kategori }
            if forslag { body["forslag"] = true }
            if let gjelder { body["gjelder"] = gjelder }
            do {
                let svar = try await API.shared.hent(Endret.self, "prognose_sett", body)
                if let navn, let forrige = svar.forrige { tilbyAngre(kategori, navn, m, forrige) }
            } catch { store.vis(error) }
            await last()
        }
    }

    private func ta(_ p: Prognose) {
        data = p.maneder.last { $0.maned == Fmt.iso(maned) }
        egne = p.egne ?? [:]
    }

    private func tilbyAngre(_ kategori: String?, _ navn: String, _ m: String, _ forrige: [Endret.Rad]) {
        store.tilbyAngre("\(navn) er endret", angre: {
            guard let rader = try? JSONSerialization.jsonObject(with: JSONEncoder().encode(forrige)) else { return }
            var body: [String: Any] = ["maned": m, "rader": rader]
            if let kategori { body["kategori_id"] = kategori }
            do { _ = try await API.shared.kall("prognose_tilbake", body) } catch { store.vis(error) }
            await last()
        })
    }

    private func last() async {
        if data == nil, let l = lagretPrognose(maned) { ta(l) }
        do {
            ta(try await hentPrognose(maned))
            if feil { feil = false; store.hentetLikevel() }
        } catch {
            if Store.avbrutt(error) { return }
            feil = true
            store.vis(error, provIgjen: { await last() })
        }
        if let apen { await hentHistorikk(apen) }
    }
}

/// Et nytt beløp i en kategori som har egne beløp måned for måned
struct Endringsvalg: Identifiable {
    let nokkel: String; let navn: String; let gammel: Double; let ny: Double; let egne: [EgetBelop]
    var id: String { nokkel }
}

/// «Bare juli, eller fra juli og framover?» med oversikt over månedene (Tor 26.12.2026). Delt med Mac.
struct EndringsvalgArk: View {
    let valg: Endringsvalg
    let maned: Date
    /// "bare", "framover" eller nil (behold det gamle)
    let velg: (String?) -> Void

    private func navn(_ d: Date, _ f: Date.FormatStyle.Symbol.Month) -> String {
        d.formatted(.dateTime.month(f).locale(Locale(identifier: "nb_NO"))).replacingOccurrences(of: ".", with: "")
    }
    /// Månedene i samme år som den som endres
    private var maneder: [EgetBelop] { valg.egne.filter { $0.maned.prefix(4) == Fmt.iso(maned).prefix(4) } }

    var body: some View {
        let liten = navn(maned, .wide), ny = Fmt.kolonne(valg.ny)
        ScrollView {
            VStack(spacing: 14) {
                Text("\(valg.navn) har egne beløp fra måned til måned").font(.headline).multilineTextAlignment(.center)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 6) {
                    ForEach(maneder, id: \.maned) { e in
                        let denne = e.maned == Fmt.iso(maned)
                        VStack(spacing: 1) {
                            Text(Fmt.dag(e.maned).map { navn($0, .abbreviated) } ?? e.maned).font(.caption)
                            Text(denne ? ny : Fmt.kolonne(e.belop)).font(.subheadline.weight(.medium)).monospacedDigit().minimumScaleFactor(0.7)
                        }
                        .frame(maxWidth: .infinity).padding(.vertical, 5)
                        .foregroundStyle(denne ? Color.accentColor : Color.primary)
                        .background(denne ? Color.accentColor.opacity(0.14) : Color.secondary.opacity(0.1), in: RoundedRectangle(cornerRadius: 8))
                        .accessibilityElement(children: .combine)
                    }
                }
                VStack(spacing: 8) {
                    Button { velg("bare") } label: { Text("Endre bare \(liten) til \(ny)").frame(maxWidth: .infinity) }
                        .buttonStyle(.borderedProminent)
                    Button { velg("framover") } label: { Text("Sett \(ny) fra \(liten) og framover").frame(maxWidth: .infinity) }
                        .buttonStyle(.bordered)
                    Button { velg(nil) } label: { Text("Behold \(Fmt.kolonne(valg.gammel))").frame(maxWidth: .infinity) }
                        .buttonStyle(.borderless)
                }
                .controlSize(.large)
            }
            .padding(20)
        }
        #if os(iOS)
        .presentationDetents([.height(maneder.count > 8 ? 440 : 380), .large])
        .presentationDragIndicator(.visible)
        #else
        .frame(width: 380, height: maneder.count > 8 ? 390 : 330)
        #endif
    }
}

/// Én framtidig måned som egen side (fra oversikten)
struct PrognoseView: View {
    let maned: Date
    var body: some View {
        PrognoseListe(maned: maned) { EmptyView() }
            .navigationTitle(Fmt.manedNavn(maned))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .angreBoble()
    }
}

/// Ett år framover: hva som blir til overs hver måned, og hvor mye som er til rådighet – til ferie for eksempel
struct FramoverView: View {
    @Lager var store: Store
    @State private var maneder: [PrognoseManed] = []
    @State private var feil = false

    var body: some View {
        List {
            Section {
                ForEach(maneder) { m in
                    NavigationLink { PrognoseView(maned: Fmt.dag(m.maned) ?? Date()) } label: {
                        HStack {
                            VStack(alignment: .leading) {
                                Text(m.navn)
                                Text("til overs \(Fmt.kolonne(m.til_overs))").font(.caption)
                                    .foregroundStyle(m.til_overs < 0 ? Color.orange : Color.secondary)
                            }
                            Spacer()
                            Text(Fmt.kolonne(m.samlet)).font(.headline).monospacedDigit()
                                .foregroundStyle(m.samlet < 0 ? Color.orange : Color.primary)
                        }
                    }
                }
            } header: {
                HStack { Text("Måned"); Spacer(); Text("Til rådighet") }
            }
        }
        .overlay {
            if maneder.isEmpty {
                if feil { IkkeHentet { Task { await last() } } } else { ProgressView() }
            }
        }
        .navigationTitle("Framover")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .task(id: store.transaksjonerEndret) { await last() }
        .refreshable { await last() }
    }

    private func last() async {
        let til = Date().forsteIManed.leggTilManeder(12)
        if maneder.isEmpty { maneder = lagretPrognose(til)?.maneder ?? [] }
        do {
            maneder = try await hentPrognose(til).maneder
            if feil { feil = false; store.hentetLikevel() }
        } catch {
            if Store.avbrutt(error) { return }
            feil = true
            store.vis(error, provIgjen: { await last() })
        }
    }
}

/// Det «Framover» regnet med for måneden, og hvorfor. Står på kategorisiden når måneden er kommet.
struct AnslagForklaring: View {
    @Lager var store: Store
    let kategoriId: String
    var body: some View {
        if let a = store.oversikt?.anslag?.first(where: { $0.id == kategoriId }) {
            Label {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Anslag \(Fmt.belop(a.belop))").fontWeight(.medium).monospacedDigit()
                    Text(a.grunn).fixedSize(horizontal: false, vertical: true)
                }
            } icon: { Image(systemName: "info.circle").foregroundStyle(.tint) }
            .font(.subheadline)
        }
    }
}
