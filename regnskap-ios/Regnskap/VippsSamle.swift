import SwiftUI

// «Vipps fra nettsiden» (Tor 10.12.2026, skissen: «lag den samle-flisen for Vipps som du viste meg»).
// Alle Vipps-utbetalinger som finnes i Vipps-oppgjøret (CSV-en, public.regnskap_vipps_del) er klare i bakgrunnen:
// arrangement, brutto, gebyr og bilag. Lista er gruppert per arrangement og alt er huket av fra start.
// Trykk på en rad åpner den vanlige banklinjesiden (aldri samme side to ganger), der arrangementet kan rettes.
// «Før N»: hver linje føres som Vipps-salg (3908), så ett internt bilag per arrangement 3908 → 6861 Arrangementer
// med arrangementnavnet i teksten (søkbart i Fiken) og Vipps-bilaget for arrangementet lagt ved én gang.

/// Én Vipps-linje med oppgjøret den hører til
struct VippsRad: Identifiable, Hashable {
    let linje: Banklinje
    let oppgjor: VippsOppgjor
    var id: Int { linje.id }
    static func == (a: VippsRad, b: VippsRad) -> Bool { a.linje.id == b.linje.id && a.oppgjor.arrangementer == b.oppgjor.arrangementer }
    func hash(into h: inout Hasher) { h.combine(linje.id) }
}

extension SuperforingModell {
    /// Vipps-utbetalinger (inn) som har Vipps-bilag i oppgjøret
    var vippsLinjer: [Banklinje] { samlet.filter { !$0.ignorert && harVippsBilag($0) } }
}

/// Vipps-oppgjøret for ALLE Vipps-linjer, funnet i ett kall og husket (Tor 10.12.2026: «se gjennom alle bilagene
/// først og grupper dem korrekt med en gang. Cache resultatet, ikke søk det opp linje for linje»).
/// Samle-flisen og banklinjesiden leser begge herfra, så de viser alltid samme arrangement.
/// Lagres i Caches (vipps-oppgjor-v1.json) så det er klart med en gang neste gang appen åpnes.
@MainActor
final class VippsSamleModell: ObservableObject {
    static let delt = VippsSamleModell()
    @Published var oppgjor: [Int: VippsOppgjor] = [:]
    @Published var henter = false
    /// Siste henting feilet (nett eller server)
    @Published var feilet = false
    /// Linjer som er sjekket uten treff (ikke spør igjen for hver linje)
    private var utenTreff: Set<Int> = []
    /// Hentet i denne økta. Det som bare er lest fra disk, hentes på nytt før det vises: arrangementet kan være rettet
    /// på den andre enheten (feiljakt 13.12.2026). Uten nett vises det lagrede som før.
    private var friske: Set<Int> = []
    private let fil = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("vipps-oppgjor-v1.json")

    private init() {
        if let d = try? Data(contentsOf: fil), let o = try? JSONDecoder().decode([Int: VippsOppgjor].self, from: d) { oppgjor = o }
    }

    /// Oppgjøret for én linje fra lageret – finnes det ikke, hentes det (sammen med alle andre som mangler)
    func oppgjor(for l: Banklinje) async -> VippsOppgjor? {
        if let o = oppgjor[l.id], friske.contains(l.id) { return o }
        await hent([l])
        return oppgjor[l.id]
    }

    /// Et nytt Vipps-oppgjør er lest inn: linjene som var uten treff, kan ha fått et
    func nyttOppgjor() { utenTreff = [] }

    /// Ett kall for alle linjene som mangler (paNytt: hent disse på nytt, f.eks. etter at arrangementet er rettet)
    func hent(_ linjer: [Banklinje], paNytt: Bool = false) async {
        let mangler = linjer.filter { paNytt || (!friske.contains($0.id) && !utenTreff.contains($0.id)) }
        guard !mangler.isEmpty else { return }
        henter = true
        defer { henter = false }
        let body = mangler.map { l -> [String: Any] in
            ["id": l.id, "belop": abs(l.belop), "dato": l.dato, "tekst": "\(l.tittel) \(l.tekst)"]
        }
        guard let data = try? await API.rpc("regnskap_vipps_for_linjer", ["p_linjer": body]),
              let svar = try? JSONDecoder().decode([String: VippsOppgjor].self, from: data) else { feilet = true; return }
        feilet = false
        friske.formUnion(mangler.map(\.id))
        for l in mangler {
            if let o = svar[String(l.id)], !o.deler.isEmpty { oppgjor[l.id] = o; utenTreff.remove(l.id) }
            else { oppgjor[l.id] = nil; utenTreff.insert(l.id) }
        }
        if let d = try? JSONEncoder().encode(oppgjor) { try? d.write(to: fil, options: .atomic) }
    }
}

/// En rad i Vipps-lista: hele utbetalingen, eller bare delen for ett arrangement
struct VippsGruppeRad: Identifiable {
    let rad: VippsRad
    let del: VippsOppgjor.Del?
    var id: Int { rad.id }
}

/// Overføring til Arrangementer som venter (gk-regnskap-3-03): inntektene er ført, men «omfor» feilet. Lagres på
/// enheten, så Prøv igjen bare gjør dette steget – inntektene føres aldri en gang til. Linjene står i lista til
/// overføringen er gjort.
struct VippsOmforVenter {
    let navn: String
    let dato: String
    let linjer: [[String: Any]]
    let ider: [Int]

    private static let nokkel = "vipps-omfor-venter-v1"

    static func alle() -> [VippsOmforVenter] {
        guard let a = UserDefaults.standard.array(forKey: nokkel) as? [[String: Any]] else { return [] }
        return a.compactMap { d in
            guard let n = d["navn"] as? String, let dt = d["dato"] as? String,
                  let l = d["linjer"] as? [[String: Any]], let i = d["ider"] as? [Int] else { return nil }
            return VippsOmforVenter(navn: n, dato: dt, linjer: l, ider: i)
        }
    }

    static func lagre(_ v: [VippsOmforVenter]) {
        if v.isEmpty { UserDefaults.standard.removeObject(forKey: nokkel); return }
        let liste: [[String: Any]] = v.map { ["navn": $0.navn, "dato": $0.dato, "linjer": $0.linjer, "ider": $0.ider] }
        UserDefaults.standard.set(liste, forKey: nokkel)
    }

    /// Én nøkkel per banklinje og arrangement. Serveren reserverer dem før den fører, så et nytt forsøk aldri fører overføringen to
    /// ganger – heller ikke når appen ble lukket mens Fiken svarte. Derfor blir jobben stående i lageret til svaret er kommet;
    /// før ble den tatt ut på forhånd og glemt (feiljakt 2026-12-22-ko4-regnskap-2)
    static func nokkel(linje: Int, arrangement: String) -> String { "vipps:\(linje):\(arrangement)" }
}

struct VippsSamleView: View {
    @EnvironmentObject var m: SuperforingModell
    @EnvironmentObject var web: FikenWeb
    @EnvironmentObject var store: Store
    @ObservedObject private var vm = VippsSamleModell.delt
    @Environment(\.dismiss) private var systemLukk
    @Environment(\.lukkSide) private var lukkSide
    private func lukk() { if let lukkSide { lukkSide() } else { systemLukk() } }

    @State private var fravalgt: Set<Int> = []
    @State private var forer = false
    @State private var framdrift = ""
    @State private var feil: String?
    @State private var ferdig = 0
    @State private var apen: Banklinje?
    /// Overføringer til Arrangementer som feilet og kan prøves igjen (gk-regnskap-3-03)
    @State private var venter: [VippsOmforVenter] = VippsOmforVenter.alle()
    /// Linjer som er ført, men venter på overføringen – står i lista, men kan ikke føres på nytt
    private var venterIder: Set<Int> { Set(venter.flatMap(\.ider)) }

    private var rader: [VippsRad] {
        m.vippsLinjer.compactMap { l in vm.oppgjor[l.id].map { VippsRad(linje: l, oppgjor: $0) } }
            .sorted { ($0.linje.dato, $0.id) < ($1.linje.dato, $1.id) }
    }
    /// Gruppert per arrangement. En utbetaling med flere arrangementer står under hvert av dem, med bare
    /// sin del (Tor 10.12.2026: ingen samleposter som «X og Y»).
    private var grupper: [(navn: String, rader: [VippsGruppeRad])] {
        var g: [String: [VippsGruppeRad]] = [:]
        for r in rader {
            if r.oppgjor.deler.count > 1 {
                for d in r.oppgjor.deler { g[d.arrangement, default: []].append(VippsGruppeRad(rad: r, del: d)) }
            } else {
                g[r.oppgjor.arrangementer, default: []].append(VippsGruppeRad(rad: r, del: nil))
            }
        }
        return g.map { (navn: $0.key, rader: $0.value) }
            .sorted { ($0.rader.first?.rad.linje.dato ?? "", $0.navn) < ($1.rader.first?.rad.linje.dato ?? "", $1.navn) }
    }
    private var valgte: [VippsRad] {
        let v = venterIder
        return rader.filter { !fravalgt.contains($0.id) && !v.contains($0.id) }
    }
    private var sum: Double { valgte.reduce(0) { $0 + $1.linje.belop } }

    var body: some View {
        List {
            if forer {
                Section { HStack(spacing: 10) { ProgressView(); Text(framdrift).foregroundStyle(.secondary).monospacedDigit() } }
            }
            ForEach(grupper, id: \.navn) { g in
                Section {
                    ForEach(g.rader) { x in rad(x.rad, del: x.del) }
                } header: {
                    Text(g.navn)
                } footer: {
                    let b = g.rader.reduce(0) { $0 + ($1.del?.netto ?? $1.rad.linje.belop) }
                    Text("\(medTall(g.rader.count, "utbetaling", "utbetalinger")) · \(kr(b))")
                }
            }
            if !rader.isEmpty {
                // Før en kort tekstvegg i grått (gk-regnskap-3-10): nå bak et trykk, i vanlig tekstfarge
                Section {
                    DisclosureGroup("Slik føres det") {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("**Hver linje:** Vipps-salg (3908)")
                            Text("**Per arrangement:** internt bilag til Arrangementer (6861) med Vipps-bilaget, søkbart på navnet i Fiken")
                            Text("**Gebyret** på nettsalget: 7770")
                        }
                        .font(.subheadline)
                    }
                } footer: {
                    Text("Trykk på en linje for å se den eller rette arrangementet.")
                }
            } else if vm.henter {
                Section { HStack(spacing: 10) { ProgressView(); Text("Henter Vipps-oppgjøret").foregroundStyle(.secondary) } }
            } else if vm.feilet {
                // Hentingen feilet: ikke si at alt er ført (gjennomgang 12.12.2026)
                ContentUnavailableView("Fikk ikke hentet Vipps-oppgjøret", systemImage: "wifi.exclamationmark",
                                       description: Text("Prøv igjen om litt."))
                    .listRowBackground(Color.clear)
            } else {
                ContentUnavailableView("Alt er ført", systemImage: "checkmark.circle")
                    .listRowBackground(Color.clear)
            }
        }
        .navigationTitle("Vipps fra nettsiden")
        .navigationSubtitle(rader.isEmpty ? "" : "\(valgte.count) av \(rader.count) · \(kr(sum))")
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button { Task { await forAlle() } } label: {
                    if forer { ProgressView() } else { Label("Før \(valgte.count)", systemImage: "checkmark") }
                }
                .disabled(valgte.isEmpty || forer)
            }
        }
        .navigationDestination(item: $apen) { l in
            // Åpnet oppå denne siden: lukkes som vanlig, tilbake hit
            BanklinjeView(linje: l, bankkonto: m.konto(for: l)).environment(\.lukkSide, nil)
        }
        .task {
            if !venter.isEmpty, feil == nil {
                feil = "Overføringen til Arrangementer venter for \(venter.map(\.navn).joined(separator: ", ")). Inntektene er ført – Prøv igjen gjør bare overføringen."
            }
            await vm.hent(m.vippsLinjer)
        }
        // Prøv igjen: venter en overføring, gjøres bare den (aldri føringen av inntektene på nytt); ellers hentes
        // oppgjøret på nytt
        .feilBanner($feil, sted: "regnskap vipps") {
            Task {
                if !venter.isEmpty { await provOmforIgjen() } else { await vm.hent(m.vippsLinjer, paNytt: true) }
            }
        }
        // Tilbake fra banklinjesiden: arrangementet kan være rettet der
        .onChange(of: apen) { gammel, ny in
            if ny == nil, let l = gammel { Task { await vm.hent([l], paNytt: true) } }
        }
        .sensoryFeedback(.success, trigger: ferdig)
        .sensoryFeedback(.selection, trigger: fravalgt)
    }

    private func rad(_ r: VippsRad, del: VippsOppgjor.Del?) -> some View {
        let pa = !fravalgt.contains(r.id)
        let venterHer = venterIder.contains(r.id)
        return HStack(spacing: 12) {
            if venterHer {
                // Ført, men overføringen til Arrangementer feilet: kan ikke føres på nytt, Prøv igjen i banneret
                Image(systemName: "clock.badge.exclamationmark")
                    .font(.title2)
                    .foregroundStyle(.orange)
                    .frame(width: 44, height: 44)
                    .accessibilityLabel("Ført, overføringen til Arrangementer venter")
            } else {
                Button {
                    if pa { fravalgt.insert(r.id) } else { fravalgt.remove(r.id) }
                } label: {
                    Image(systemName: pa ? "checkmark.circle.fill" : "circle")
                        .font(.title2)
                        .foregroundStyle(pa ? Color.green : Color.secondary)
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(pa ? "Avhuket" : "Ikke avhuket")
            }
            Button { apen = r.linje } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Utb. \(String(r.oppgjor.utbetalingsnr)) · \(datoTekst(r.linje.dato))").foregroundStyle(.primary)
                        Text(del.map { delTekst(r, $0) } ?? undertekst(r)).font(.subheadline).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text(kr(del?.netto ?? r.linje.kroner)).monospacedDigit().foregroundStyle(.green)
                    Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .listRowInsets(EdgeInsets(top: 4, leading: 4, bottom: 4, trailing: 16))
    }

    /// «Del av 1 933,63 kr · også Årsfest 17.10.2026»
    private func delTekst(_ r: VippsRad, _ d: VippsOppgjor.Del) -> String {
        let andre = r.oppgjor.deler.map(\.arrangement).filter { $0 != d.arrangement }.joined(separator: ", ")
        return "Del av \(kr(r.linje.kroner)) · også \(andre)"
    }

    private func undertekst(_ r: VippsRad) -> String {
        let brutto = r.oppgjor.deler.reduce(0) { $0 + $1.brutto }
        let gebyr = r.oppgjor.deler.reduce(0) { $0 + $1.gebyr }
        let konto = m.konto(for: r.linje)?.navn ?? ""
        return "Brutto \(kr(brutto)) · gebyr \(kr(gebyr))\(konto.isEmpty ? "" : " · \(konto)")"
    }

    // MARK: Føring

    private func forAlle() async {
        forer = true
        feil = nil
        defer { forer = false; framdrift = "" }
        let liste = valgte
        var fort: [VippsRad] = []
        var feilet: [String] = []
        for (n, r) in liste.enumerated() {
            framdrift = "Fører \(n + 1) av \(liste.count)"
            do {
                try await forInntekt(r)
                fort.append(r)
                // Lagres med en gang: lukkes appen før overføringen, ligger den klar under «Prøv igjen» neste gang – før var
                // inntekten ført og overføringen glemt uten at noe sa fra (feiljakt 2026-12-22-ko-regnskap-23)
                VippsOmforVenter.lagre(venter + jobber(fort))
                m.gi(r.linje, pts: Okttype.klare.poeng)
            } catch {
                feilet.append("Utb. \(r.oppgjor.utbetalingsnr): \(norskFeil(error))")
                if (error as? FikenWeb.Feil)?.uvisst == true { break }
            }
        }
        // Ett internt bilag per arrangement for det som ble ført
        let nye = jobber(fort)
        VippsOmforVenter.lagre(venter + nye)
        let (omforFeil, igjen) = await kjorOmfor(nye)
        feilet += omforFeil
        venter += igjen
        VippsOmforVenter.lagre(venter)
        // Linjene fjernes først når også overføringen til Arrangementer er gjort (gk-regnskap-3-03)
        let v = venterIder
        for r in fort where !v.contains(r.id) { m.fjern(r.linje.id) }
        fravalgt.subtract(fort.map(\.id))
        Task { await store.last() }
        if feilet.isEmpty {
            ferdig += 1
            store.melding = "\(fort.count) Vipps-utbetalinger er ført og flyttet til Arrangementer."
            if rader.isEmpty { lukk() }
        } else {
            feil = (fort.isEmpty ? "" : "\(fort.count) er ført. ") + "Feil: " + feilet.joined(separator: " · ")
        }
    }

    /// Overføringene for linjene som er ført: ett internt bilag per arrangement og regnskapsår. Utbetalinger fra desember og
    /// januar går hver for seg – samlet ble alt ført på den siste datoen, altså i feil år (feiljakt 2026-12-22-ko-regnskap-24)
    private func jobber(_ fort: [VippsRad]) -> [VippsOmforVenter] {
        struct Gruppe: Hashable { let navn: String; let aar: String }
        var arr: [Gruppe: [VippsRad]] = [:]
        for r in fort { for d in r.oppgjor.deler { arr[Gruppe(navn: d.arrangement, aar: String(r.linje.dato.prefix(4))), default: []].append(r) } }
        return arr.sorted { ($0.key.navn, $0.key.aar) < ($1.key.navn, $1.key.aar) }.map { g, rader in
            let navn = g.navn
            let linjer: [[String: Any]] = rader.map(\.oppgjor).flatMap { o in
                let kunDette = VippsOppgjor(utbetalingsnr: o.utbetalingsnr, vippsnr: o.vippsnr,
                                            deler: o.deler.filter { $0.arrangement == navn }, salgsdager: nil)
                return kunDette.linjer(fra: "3908", til: "6861").map { l in
                    var l = l
                    l["tekst"] = "\(l["tekst"] as? String ?? "Vipps \(navn)") · utb. \(o.utbetalingsnr)"
                    return l
                }
            }
            return VippsOmforVenter(navn: navn, dato: rader.map(\.linje.dato).max() ?? idagTekst(), linjer: linjer, ider: rader.map(\.id))
        }
    }

    /// Prøv igjen i banneret: bare overføringene til Arrangementer som venter – inntektene er ført fra før
    private func provOmforIgjen() async {
        guard !venter.isEmpty, !forer else { return }
        forer = true
        defer { forer = false; framdrift = "" }
        let jobber = venter
        let (omforFeil, igjen) = await kjorOmfor(jobber)
        venter = igjen
        VippsOmforVenter.lagre(igjen)
        let v = venterIder
        for id in Set(jobber.flatMap(\.ider)) where !v.contains(id) { m.fjern(id) }
        Task { await store.last() }
        if omforFeil.isEmpty {
            ferdig += 1
            store.melding = "Overføringen til Arrangementer er ført."
            if rader.isEmpty { lukk() }
        } else {
            feil = omforFeil.joined(separator: " · ")
        }
    }

    /// Kjører «omfor» (internt bilag 3908 → 6861 med Vipps-bilaget) for hvert arrangement. Gir tilbake feilene og
    /// overføringene som trygt kan prøves igjen (en klar feil – ikke tidsavbrudd, der Fiken kan ha ført det likevel).
    private func kjorOmfor(_ jobber: [VippsOmforVenter]) async -> ([String], [VippsOmforVenter]) {
        var feilet: [String] = []
        var igjen: [VippsOmforVenter] = []
        for j in jobber {
            framdrift = "Flytter \(j.navn) til Arrangementer"
            do {
                let svar = try await API.handling("omfor", ["dato": j.dato, "tekst": "Vipps \(j.navn) – overført fra Vipps-salg",
                                                            "linjer": j.linjer, "vipps_arrangement": [j.navn],
                                                            "nokler": j.ider.map { VippsOmforVenter.nokkel(linje: $0, arrangement: j.navn) }])
                if let f = svar.bilag_feil, !f.isEmpty { feilet.append("Vipps-bilaget for \(j.navn): \(f.joined(separator: "; "))") }
            } catch {
                if FikenWeb.uklart(error) {
                    // Ved tidsavbrudd kan Fiken ha ført det likevel: ikke prøv igjen uten at Tor har sett etter
                    feilet.append("Uvisst om overføringen til Arrangementer for \(j.navn) ble ført. Se etter «Vipps \(j.navn) – overført fra Vipps-salg» i Fiken før du lager bilaget selv.")
                } else {
                    feilet.append("Overføringen til Arrangementer for \(j.navn) feilet: \(norskFeil(error)). Inntektene er ført – Prøv igjen gjør bare overføringen.")
                    igjen.append(j)
                }
            }
        }
        return (feilet, igjen)
    }

    /// Fører Vipps-utbetalingen som salg på 3908 mot banklinja (samme kall som banklinjesiden)
    private func forInntekt(_ r: VippsRad) async throws {
        let l = r.linje
        guard let bank = m.konto(for: l) else { throw FikenWeb.Feil(errorDescription: "Fant ikke bankkontoen") }
        let belop = abs(l.belop)
        let uuid = UUID().uuidString.lowercased()
        let body: [String: Any] = [
            "uuid": uuid,
            "type": "SALG",
            "linjer": [["brutto": belop, "netto": belop,
                        "mvaKode": "SALG_FRITATT_FOR_MVA_UTENFOR_AVGIFTSOMRÅDET",
                        "kontokode": "3908", "tekst": "Vipps-salg \(r.oppgjor.arrangementer)", "dimensjoner": [String: Any]()]],
            "bilag": [Any](),
            "betalt": true,
            "delbetaling": [[
                "kontoutskriftAnalysertLinje": l.id,
                "kontokode": bank.kontokode,
                "dato": l.dato,
                "tekst": "Betaling",
                "handelValutaBelop": belop,
                "kalMiniOppsummeringInfo": ["id": l.id, "belop": l.belop, "dato": l.dato, "tekst": l.tekst,
                                            "linjetype": l.linjetype, "valutaBelop": l.belop],
                "dekkerHeleBelopet": false,
                "gebyrDekkerRest": false,
            ]],
            "kontant": true,
            "dato": l.dato,
            "brukForholdsmessigMvaFradrag": false,
        ]
        try await web.post("handelsutkast/\(uuid)", body)
        let b = String(format: "%.2f", belop)
        do {
            try await web.post("handelsutkast/\(uuid)?cmd=opprettPosteringer&totalbelopKontrollsumBrutto=\(b)&totalbelopKontrollsumNetto=\(b)")
        } catch {
            // Tidsavbrudd: Fiken kan ha ført linja likevel (feiljakt 6.12.2026)
            switch await m.utfallEtter(error, linje: l.id) {
            case .fort: return
            case .ikkeFort: _ = try? await web.delete("handelsutkast/\(uuid)"); throw error
            case .uvisst: throw FikenWeb.Feil(errorDescription: SuperforingModell.uvisstTekst, uvisst: true)
            }
        }
    }
}
