import Foundation

/// Det banklinjesiden trenger fra nettet før den kan fylle ut føringen, hentet i bakgrunnen for alle linjene
/// så snart lista er lastet (Tor 10.12.2026: «fra jeg åpner til feltene er grønne tar det et halvt sekund –
/// det skal være gjort på forhånd»). Siden leser herfra og fyller ut med en gang; bare det som ikke er
/// hentet ennå, hentes når linja åpnes. Huskes i minnet mens appen er åpen.
@MainActor
final class BanklinjeForarbeid {
    static let delt = BanklinjeForarbeid()

    struct Resultat {
        var treff: [J] = []
        var utkast: [JRad] = []
        var kalender: [KalenderTreff] = []
        var tilbake: Tilbakebetalingstreff?
        var koblinger: [BilagKobling] = []
        var vedtak: [Vedtakstreff] = []
        var vipps: VippsOppgjor?
        /// Søket i Fiken gikk (ellers huskes ikke resultatet)
        var sokt = true
        var hentet = Date()
    }

    /// Hvor lenge et forarbeid regnes som ferskt (nye bilag i Fiken-innboksen kommer med etter dette)
    private let levetid: TimeInterval = 15 * 60
    private var ferdig: [Int: Resultat] = [:]
    private var pagar: [Int: Task<Resultat, Never>] = [:]
    private var bakgrunn: Task<Void, Never>?

    /// Ferdig forarbeid for linja, uten å vente (nil = ikke hentet ennå)
    func klart(_ id: Int) -> Resultat? {
        guard let r = ferdig[id], Date().timeIntervalSince(r.hentet) < levetid else { return nil }
        return r
    }

    /// Forarbeidet for linja: fra lageret hvis det finnes, ellers hentes det (deler et kall som alt er i gang)
    func resultat(for l: Banklinje, mottaker: String?, web: FikenWeb) async -> Resultat {
        if let r = klart(l.id) { return r }
        if let t = pagar[l.id] { return await t.value }
        let t = Task { await Self.hent(l, mottaker: mottaker, web: web) }
        pagar[l.id] = t
        let r = await t.value
        // Fikk ikke søkt i Fiken (f.eks. ikke innlogget ennå): ikke husk det, prøv igjen neste gang
        if r.sokt { ferdig[l.id] = r }
        pagar[l.id] = nil
        return r
    }

    /// Glem linja (føringen er endret, eller et nytt bilag er sendt til Fiken)
    func glem(_ id: Int) { ferdig[id] = nil }

    /// Glem alt (Tor drar ned for å hente nye linjer – da kan det også ha kommet nye bilag i Fiken)
    func tom() { ferdig = [:] }

    /// Henter forarbeidet for alle linjene som kan trenge et nytt kjøp eller en ny inntekt, to om gangen
    /// (skånsomt mot Fiken). Linjene tas i den rekkefølgen lista viser dem.
    func forbered(_ linjer: [Banklinje], mottakere: [Int: String], web: FikenWeb) {
        let mangler = linjer.filter { klart($0.id) == nil && pagar[$0.id] == nil }
        guard !mangler.isEmpty else { return }
        bakgrunn?.cancel()
        bakgrunn = Task {
            // Vipps-oppgjørene i ett kall for alle, før linjene tas én og én
            await VippsSamleModell.delt.hent(mangler.filter { Self.erVipps($0, mottaker: mottakere[$0.id]) })
            var i = 0
            while i < mangler.count, !Task.isCancelled {
                let biter = mangler[i..<min(i + 2, mangler.count)]
                await withTaskGroup(of: Void.self) { g in
                    for l in biter { g.addTask { @MainActor in _ = await self.resultat(for: l, mottaker: mottakere[l.id] ?? l.mottaker, web: web) } }
                }
                i += 2
            }
        }
    }

    /// Samme regel som banklinjesiden: utbetaling fra Vipps til foreningen
    static func erVipps(_ l: Banklinje, mottaker: String?) -> Bool {
        l.belop > 0 && [mottaker, l.tittel, l.tekst].compactMap { $0 }.joined(separator: " ").lowercased().contains("vipps")
    }

    /// Selve hentingen – de samme kallene banklinjesiden gjorde før, men samtidig i stedet for etter hverandre
    private static func hent(_ l: Banklinje, mottaker: String?, web: FikenWeb) async -> Resultat {
        let erUt = l.belop < 0
        async let treff: [J]? = sok(l, web: web)
        async let utkast: [JRad] = utkastene(abs(l.belop))
        async let kalender: [KalenderTreff] = erUt ? await Kalenderkontekst.treff(dato: l.dato, tekster: [mottaker, l.tittel, l.tekst]) : []
        async let tilbake: Tilbakebetalingstreff? = erUt ? nil : await Tilbakebetaling.hent(l, navn: [mottaker])
        async let koblinger: [BilagKobling] = erUt ? [] : await koblingene(l)
        async let vedtak: [Vedtakstreff] = VedtakSeksjon.hent(l, mottaker: l.mottaker)
        async let vipps: VippsOppgjor? = erVipps(l, mottaker: mottaker) ? await VippsSamleModell.delt.oppgjor(for: l) : nil
        let funnet = await treff
        return Resultat(treff: funnet ?? [], utkast: await utkast, kalender: await kalender, tilbake: await tilbake,
                        koblinger: await koblinger, vedtak: await vedtak, vipps: await vipps, sokt: funnet != nil)
    }

    private static func sok(_ l: Banklinje, web: FikenWeb) async -> [J]? {
        guard let r = try? await web.post("ai?cmd=sokEtterBilag", ["belop": l.belop, "dato": l.dato, "linjetekst": l.tekst]) else { return nil }
        return r.a.sorted { ($0["poengsum"].d ?? 0) > ($1["poengsum"].d ?? 0) }
    }

    private static func utkastene(_ belop: Double) async -> [JRad] {
        guard let data = try? await API.utkast(belop: belop) else { return [] }
        return J(try? JSONSerialization.jsonObject(with: data))["utkast"].a.enumerated().map { JRad(id: $0.offset, d: $0.element) }
    }

    private static func koblingene(_ l: Banklinje) async -> [BilagKobling] {
        guard let data = try? await API.rpc("regnskap_bilag_koblinger", ["p_belop": abs(l.belop), "p_dato": l.dato]),
              let liste = try? JSONDecoder().decode([BilagKobling].self, from: data) else { return [] }
        return liste
    }
}
