import SwiftUI

// Forventede måneder (Tor 23.12.2026): anslag framover i grått, uten å røre pengene som kan fordeles nå.
// Delt med Mac-appen.

struct PrognosePost: Decodable, Identifiable, Hashable {
    var id: String; var navn: String; var gruppe: String; var belop: Double; var kilde: String
    var mal_belop: Double?; var spart: Double?
}
struct PrognoseManed: Decodable, Identifiable, Hashable {
    var maned: String; var inn: Double; var inn_endret: Bool; var ut: Double; var til_overs: Double; var samlet: Double
    var poster: [PrognosePost]
    var id: String { maned }
    var navn: String { Fmt.dag(maned).map { Fmt.manedNavn($0) } ?? maned }
}
private struct Prognose: Decodable { var maneder: [PrognoseManed] }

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
    /// Raden som redigeres («inntekt» eller kategoriens id)
    @State private var redigerer: String?
    @State private var tekst = ""
    @FocusState private var fokus: Bool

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
                    rad("inntekt", "Inntekt", d.inn, endret: d.inn_endret, under: nil, kategori: nil)
                    LabeledContent("Utgifter", value: Fmt.kolonne(d.ut)).monospacedDigit()
                }
                ForEach(grupper(d), id: \.self) { g in
                    Section(g) {
                        ForEach(d.poster.filter { $0.gruppe == g }) { p in
                            rad(p.id, p.navn, p.belop, endret: p.kilde == "endret", under: under(p), kategori: p.id)
                        }
                    }
                }
            } else {
                Section { ProgressView().frame(maxWidth: .infinity) }
            }
            bunn()
        }
        .refreshable { await last() }
        .task(id: "\(Fmt.iso(maned))\(store.transaksjonerEndret)") { await last() }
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
        case "fordelt": return "fordelt"
        default: return nil
        }
    }

    private func rad(_ nokkel: String, _ navn: String, _ belop: Double, endret: Bool, under: String?, kategori: String?) -> some View {
        HStack {
            VStack(alignment: .leading) {
                Text(navn)
                if let under { Text(under).font(.caption).foregroundStyle(.secondary) }
            }
            Spacer()
            if endret {
                Button { sett(kategori, nil) } label: { Image(systemName: "arrow.uturn.backward") }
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
                }
                .buttonStyle(.borderless).monospacedDigit().foregroundStyle(.secondary)
                .disabled(under == "fordelt")
            }
        }
    }

    private func lagre() {
        guard let nokkel = redigerer else { return }
        redigerer = nil
        let gammel = nokkel == "inntekt" ? data?.inn : data?.poster.first { $0.id == nokkel }?.belop
        guard let ny = tolkBelop(tekst), ny >= 0, ny != gammel else { return }
        sett(nokkel == "inntekt" ? nil : nokkel, ny)
    }

    private func sett(_ kategori: String?, _ belop: Double?) {
        let m = Fmt.iso(maned)
        Task {
            var body: [String: Any] = ["maned": m, "belop": belop.map { $0 as Any } ?? NSNull()]
            if let kategori { body["kategori_id"] = kategori }
            do { _ = try await API.shared.kall("prognose_sett", body) } catch { store.vis(error) }
            await last()
        }
    }

    private func last() async {
        if data == nil { data = lagretPrognose(maned)?.last { $0.maned == Fmt.iso(maned) } }
        do { data = try await hentPrognose(maned).last { $0.maned == Fmt.iso(maned) } }
        catch { store.vis(error) }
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
        .overlay { if maneder.isEmpty { ProgressView() } }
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
        do { maneder = try await hentPrognose(til) }
        catch { store.vis(error) }
    }
}
