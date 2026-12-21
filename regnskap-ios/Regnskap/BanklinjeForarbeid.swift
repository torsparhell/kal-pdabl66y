import Foundation

/// Det banklinjesiden trenger fra nettet før den kan fylle ut føringen, hentet i bakgrunnen for alle linjene
/// så snart lista er lastet (Tor 10.12.2026: «fra jeg åpner til feltene er grønne tar det et halvt sekund –
/// det skal være gjort på forhånd»). Siden leser herfra og fyller ut med en gang; bare det som ikke er
/// hentet ennå, hentes når linja åpnes.
///
/// Lagres på telefonen (Caches/banklinje-forarbeid-v1.json). Tor 10.12.2026: «har du scannet og funnet match,
/// men jeg har ikke tid til å ta den, kan den bare ligge lagret». Linjer med treff beholdes til linja er ført;
/// linjer uten treff søkes på nytt ved hver henting (nye bilag kan ha kommet), og når Tor drar ned.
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

        /// Appen fant noe som hører til linja: et bilag med samme beløp, Vipps-oppgjøret, bilag fra Brev,
        /// kjøpet pengene kom tilbake for, eller et vedtak med samme beløp. Da trenger linja ikke søkes på nytt.
        var harTreff: Bool {
            treff.contains { $0["belopTreff"].b } || vipps != nil || tilbake != nil || !koblinger.isEmpty
                || vedtak.contains { $0.belop_treff == true }
        }
    }

    /// Hvor lenge et forarbeid uten treff regnes som ferskt
    private let levetid: TimeInterval = 15 * 60
    /// Treff eldre enn dette kastes (linja er nok ført i Fiken på annen måte)
    private let maksAlder: TimeInterval = 90 * 24 * 3600
    private var ferdig: [Int: Resultat] = [:]
    private var pagar: [Int: Task<Resultat, Never>] = [:]
    private var bakgrunn: Task<Void, Never>?
    private let fil = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("banklinje-forarbeid-v1.json")

    private init() { lesFraTelefonen() }

    /// Ferdig forarbeid for linja, uten å vente (nil = ikke hentet, eller uten treff og for gammelt)
    func klart(_ id: Int) -> Resultat? {
        guard let r = ferdig[id] else { return nil }
        if r.harTreff { return r }
        return Date().timeIntervalSince(r.hentet) < levetid ? r : nil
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

    /// Glem linja (føringen er endret eller linja er ført)
    func glem(_ id: Int) {
        ferdig[id] = nil
        lagre()
    }

    /// Tor drar ned for å hente nye linjer: linjer uten treff søkes på nytt (nye bilag kan ha kommet). Treff beholdes.
    func tom() {
        ferdig = ferdig.filter { $0.value.harTreff }
        lagre()
    }

    // MARK: Lagring på telefonen

    private struct Lagret: Codable {
        var treff: Data
        var utkast: Data
        var kalender: [KalenderTreff]
        var tilbake: Tilbakebetalingstreff?
        var koblinger: [BilagKobling]
        var vedtak: [Vedtakstreff]
        var vipps: VippsOppgjor?
        var hentet: Date
    }

    private static func json(_ liste: [J]) -> Data {
        (try? JSONSerialization.data(withJSONObject: liste.map { $0.v ?? NSNull() })) ?? Data("[]".utf8)
    }

    private static func liste(_ d: Data) -> [J] {
        J(try? JSONSerialization.jsonObject(with: d)).a
    }

    private func lesFraTelefonen() {
        guard let d = try? Data(contentsOf: fil),
              let alle = try? JSONDecoder().decode([Int: Lagret].self, from: d) else { return }
        for (id, l) in alle where Date().timeIntervalSince(l.hentet) < maksAlder {
            ferdig[id] = Resultat(treff: Self.liste(l.treff),
                                  utkast: Self.liste(l.utkast).enumerated().map { JRad(id: Self.utkastId($0.element, $0.offset), d: $0.element) },
                                  kalender: l.kalender, tilbake: l.tilbake, koblinger: l.koblinger,
                                  vedtak: l.vedtak, vipps: l.vipps, hentet: l.hentet)
        }
    }

    private func lagre() {
        let alle = ferdig.filter { Date().timeIntervalSince($0.value.hentet) < maksAlder }.mapValues { r in
            Lagret(treff: Self.json(r.treff), utkast: Self.json(r.utkast.map(\.d)), kalender: r.kalender,
                   tilbake: r.tilbake, koblinger: r.koblinger, vedtak: r.vedtak, vipps: r.vipps, hentet: r.hentet)
        }
        let fil = self.fil
        // Skrives utenfor hovedtråden, så lista ikke hakker
        Task.detached(priority: .utility) {
            if let d = try? JSONEncoder().encode(alle) { try? d.write(to: fil, options: .atomic) }
        }
    }

    /// Henter forarbeidet for alle linjene som kan trenge et nytt kjøp eller en ny inntekt, én linje om gangen
    /// (skånsomt mot Fiken og Supabase – før to linjer samtidig, dvs. opptil 14 kall på én gang; gjennomgang 21.12.2026).
    /// Linjene tas i den rekkefølgen lista viser dem.
    /// `koblet`: linjer serverens felles kobling (regnskap_kobling) alt har funnet bilaget til – de hoppes over her og
    /// hentes først når linja åpnes. Fast regel 0.67 (ett samlet kall) krever en ny serverfunksjon; se rapporten 21.12.2026.
    func forbered(_ linjer: [Banklinje], mottakere: [Int: String], web: FikenWeb, koblet: Set<Int> = []) {
        let mangler = linjer.filter { klart($0.id) == nil && pagar[$0.id] == nil && !koblet.contains($0.id) }
        guard !mangler.isEmpty else { return }
        // Flere kan be om forarbeid (Superføring-lista og Klare bilag): ta dem etter hverandre, ikke avbryt den forrige
        let forrige = bakgrunn
        bakgrunn = Task {
            await forrige?.value
            // Vipps-oppgjørene i ett kall for alle, før linjene tas én og én
            await VippsSamleModell.delt.hent(mangler.filter { Self.erVipps($0, mottaker: mottakere[$0.id]) })
            for (i, l) in mangler.enumerated() {
                if Task.isCancelled { break }
                // Kan ha blitt hentet i mellomtiden (Tor åpnet linja)
                if klart(l.id) == nil { _ = await resultat(for: l, mottaker: mottakere[l.id] ?? l.mottaker, web: web) }
                if (i + 1) % 10 == 0 { lagre() }
            }
            lagre()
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

    /// Stabil id fra utkastets uuid i Fiken: med plassen i lista skiftet id-ene når et utkast ble slettet, så feil
    /// rad kunne animeres eller bekreftes (feiljakt gj-b32-04)
    static func utkastId(_ u: J, _ plass: Int) -> Int { u["uuid"].s.map { Int(truncatingIfNeeded: $0.hashValue) } ?? plass }

    private static func utkastene(_ belop: Double) async -> [JRad] {
        guard let data = try? await API.utkast(belop: belop) else { return [] }
        return J(try? JSONSerialization.jsonObject(with: data))["utkast"].a.enumerated().map { JRad(id: utkastId($0.element, $0.offset), d: $0.element) }
    }

    private static func koblingene(_ l: Banklinje) async -> [BilagKobling] {
        guard let data = try? await API.rpc("regnskap_bilag_koblinger", ["p_belop": abs(l.belop), "p_dato": l.dato]),
              let liste = try? JSONDecoder().decode([BilagKobling].self, from: data) else { return [] }
        return liste
    }
}
