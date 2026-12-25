import SwiftUI

// Forventede måneder (Tor 23.12.2026): anslag framover i grått, uten å røre pengene som kan fordeles nå.
// Delt med Mac-appen.

struct PrognosePost: Decodable, Identifiable, Hashable {
    var id: String; var navn: String; var gruppe: String; var belop: Double; var kilde: String
    var mal_belop: Double?; var spart: Double?
    /// Måneden beløpet ble satt i, er passert: angrepila står i den første måneden framover i stedet
    var kan_angres: Bool?
}
struct PrognoseManed: Decodable, Identifiable, Hashable {
    var maned: String; var inn: Double; var inn_endret: Bool; var inn_videre: Bool?; var inn_kan_angres: Bool?; var ut: Double; var til_overs: Double; var samlet: Double
    var poster: [PrognosePost]
    var id: String { maned }
    var navn: String { Fmt.dag(maned).map { Fmt.manedNavn($0) } ?? maned }
}
private struct Prognose: Decodable { var maneder: [PrognoseManed] }
/// En linje under en åpen rad: en inntekt, eller en måneds forbruk i kategorien (uten navn)
private struct UnderRad: Decodable, Identifiable { var id: String; var navn: String?; var dato: String; var belop: Double }
private struct UnderRader: Decodable { var rader: [UnderRad]; var turer: Bool? }

private func lagretPrognose(_ til: Date) -> [PrognoseManed]? {
    API.shared.lagret(Prognose.self, "prognose", ["til": Fmt.iso(til)])?.maneder
}

private func hentPrognose(_ til: Date) async throws -> [PrognoseManed] {
    try await API.shared.hent(Prognose.self, "prognose", ["til": Fmt.iso(til)]).maneder
}

/// Én framtidig måned som liste. `bunn` er det skjermen legger til nederst.
struct PrognoseListe<Bunn: View>: View {
    @EnvironmentObject var store: Store
    let maned: Date
    @ViewBuilder var bunn: () -> Bunn
    @State private var data: PrognoseManed?
    @State private var feil = false
    /// Raden som redigeres («inntekt» eller kategoriens id)
    @State private var redigerer: String?
    @State private var tekst = ""
    @FocusState private var fokus: Bool
    /// Raden som viser historikken sin under seg («inntekt» eller kategoriens id)
    @State private var apen: String? = Skjerm.er("framtid-apen") ? "k5" : nil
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
                    if apen == "inntekt" { historikkRader("inntekt") }
                    LabeledContent("Utgifter", value: Fmt.kolonne(d.ut)).monospacedDigit()
                }
                ForEach(grupper(d), id: \.self) { g in
                    Section(g) {
                        ForEach(d.poster.filter { $0.gruppe == g }) { p in
                            rad(p.id, p.navn, p.belop, endret: p.kilde == "endret", angres: p.kan_angres == true, under: under(p), kategori: p.id)
                            if apen == p.id { historikkRader(p.id) }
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
        .refreshable { await last() }
        .task(id: "\(Fmt.iso(maned))\(store.transaksjonerEndret)\(poststempel)") { await last() }
        .onChange(of: fokus) { gammel, ny in if gammel && !ny { lagre() } }
        .lagreVedBortgang { lagre() }
    }

    private func grupper(_ d: PrognoseManed) -> [String] {
        d.poster.reduce(into: []) { r, p in if !r.contains(p.gruppe) { r.append(p.gruppe) } }
    }

    private func under(_ p: PrognosePost) -> String? {
        if let m = p.mal_belop, let s = p.spart { return "spart \(Fmt.kolonne(s)) av \(Fmt.kolonne(m))" }
        switch p.kilde {
        case "snitt": return p.belop > 0 ? "snitt 12 md" : nil
        case "mal": return "mål"
        case "endret": return "endret av deg"
        case "videre": return "videreført"
        case "fordelt": return "fordelt"
        default: return nil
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

    private func lagre() {
        guard let nokkel = redigerer else { return }
        redigerer = nil
        let gammel = nokkel == "inntekt" ? data?.inn : data?.poster.first { $0.id == nokkel }?.belop
        guard let ny = tolkBelop(tekst), ny >= 0, ny != gammel else { return }
        sett(nokkel == "inntekt" ? nil : nokkel, ny)
    }

    private func sett(_ kategori: String?, _ belop: Double?, forslag: Bool = false) {
        let m = Fmt.iso(maned)
        Task {
            var body: [String: Any] = ["maned": m, "belop": belop.map { $0 as Any } ?? NSNull()]
            if let kategori { body["kategori_id"] = kategori }
            if forslag { body["forslag"] = true }
            do { _ = try await API.shared.kall("prognose_sett", body) } catch { store.vis(error) }
            await last()
        }
    }

    private func last() async {
        if data == nil { data = lagretPrognose(maned)?.last { $0.maned == Fmt.iso(maned) } }
        do {
            data = try await hentPrognose(maned).last { $0.maned == Fmt.iso(maned) }
            if feil { feil = false; store.hentetLikevel() }
        } catch {
            if Store.avbrutt(error) { return }
            feil = true
            store.vis(error, provIgjen: { await last() })
        }
        if let apen { await hentHistorikk(apen) }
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
    @EnvironmentObject var store: Store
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
        if maneder.isEmpty { maneder = lagretPrognose(til) ?? [] }
        do {
            maneder = try await hentPrognose(til)
            if feil { feil = false; store.hentetLikevel() }
        } catch {
            if Store.avbrutt(error) { return }
            feil = true
            store.vis(error, provIgjen: { await last() })
        }
    }
}
