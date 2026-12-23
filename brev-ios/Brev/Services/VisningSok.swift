import Foundation

/// Søketjenesten på PC-en Visning (epostkopi/README.md): treff fra den lokale kopien, også inne i PDF, Word og Excel.
/// AV til Tor skanner QR-koden på PC-en (Innstillinger → «Søk i e-postkopien», VisningSeksjon). Adressen, nøkkelen og
/// bryteren ligger i iCloud-nøkkelringen sammen med kontolista, så de er like på iPhone og Mac og kan byttes uten en ny
/// versjon av Brev. Adressen kan BARE komme fra den skannede koden: aldri fra en lenke, et URL-skjema eller en e-post.
///
/// Treffene fra telefonen og serverne venter aldri på den. Svarer den ikke, sier søket «uten e-postkopien» når
/// «Søk i vedlegg» er på (S8, 23.12.2026).
/// Er PC-en borte, spørres den ikke igjen på et minutt, eller når Tor trykker for å prøve igjen.
///
/// Virker med begge utgavene av tjenesten: `utgave` i /helse sier om den tar imot POST og de nye feltene. En eldre utgave ser
/// bort fra feltene den ikke kjenner, og Brev siler svaret selv (Søkeutvalg).
actor VisningSok: Søkekilde {
    struct Oppsett: Codable, Equatable, Sendable {
        var på: Bool
        var adresse: String
        var nøkkel: String

        var url: URL? { på && !nøkkel.isEmpty ? VisningSok.godkjent(adresse) : nil }
    }

    /// Bare https rett til en maskin i et Tailscale-nett. Hele teksten må passe, så verken brukernavn, sti, spørring eller et
    /// domene som bare inneholder «ts.net» slipper gjennom. Samme regel som ADRESSE i epostkopi/tailnett.py.
    static func godkjent(_ adresse: String) -> URL? {
        guard adresse.wholeMatch(of: #/https://[a-z0-9\-]{1,63}\.[a-z0-9\-]{1,63}\.ts\.net(:[0-9]{1,5})?/#) != nil else { return nil }
        return URL(string: adresse)
    }

    /// QR-koden fra PC-en, eller nil når det er en annen eller ødelagt kode
    static func tolkKode(_ tekst: String) -> Oppsett? {
        struct Kode: Decodable { var epostkopi: Int; var adresse: String; var nokkel: String }
        guard tekst.utf8.count < 600, let k = try? JSONDecoder().decode(Kode.self, from: Data(tekst.utf8)), k.epostkopi == 1,
              godkjent(k.adresse) != nil, k.nokkel.wholeMatch(of: #/[A-Za-z0-9_\-]{32,100}/#) != nil else { return nil }
        return Oppsett(på: true, adresse: k.adresse, nøkkel: k.nokkel)
    }

    enum Feil: Error, Equatable { case av, pause, tidsavbrudd, svar(Int) }

    /// Det Innstillinger viser. `klare` av `alle`: e-postene søkeindeksen på PC-en har rukket
    enum Kontakt: Equatable, Sendable { case koblet(klare: Int, alle: Int), lagerIndeks, ingen, feilNøkkel }

    static let nøkkelringnavn = "soketjeneste"
    static let frist = 5.0
    static let pause = 60.0
    static let delt = VisningSok()

    /// Leses på nytt hvert minutt, så en ny adresse fra den andre enheten tas i bruk av seg selv
    static func lagret() -> Oppsett? {
        Keychain.data(for: nøkkelringnavn).flatMap { try? JSONDecoder().decode(Oppsett.self, from: $0) }
    }
    static func lagre(_ o: Oppsett?) {
        if let o, let d = try? JSONEncoder().encode(o) { Keychain.setData(d, for: nøkkelringnavn) } else { Keychain.delete(nøkkelringnavn) }
        Task { await delt.glem() }
    }

    /// Nøkkelen følger aldri med til en annen adresse
    private final class IngenVideresending: NSObject, URLSessionTaskDelegate {
        func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                        newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) { completionHandler(nil) }
    }

    nonisolated let navn = "e-postkopien"
    /// Utgaven av tjenesten, fra /helse. 1 = før 23.12.2026, eller ikke spurt ennå
    private var utgave = 1
    private var trege = 0
    private let hentOppsett: @Sendable () -> Oppsett?
    private let nett: URLSession
    private let frist: Double
    private var oppsett: Oppsett?
    private var lest = Date.distantPast
    private var ventTil = Date.distantPast
    private var varmet = Date.distantPast

    init(nett: URLSession? = nil, frist: Double = VisningSok.frist, oppsett: @escaping @Sendable () -> Oppsett? = { VisningSok.lagret() }) {
        hentOppsett = oppsett
        self.frist = frist
        if let nett { self.nett = nett } else {
            let k = URLSessionConfiguration.ephemeral   // ingenting av søket lagres på disk
            k.waitsForConnectivity = false
            k.timeoutIntervalForRequest = 8
            self.nett = URLSession(configuration: k)
        }
    }

    /// Nytt oppsett: tas i bruk ved neste søk
    func glem() { lest = .distantPast; ventTil = .distantPast; varmet = .distantPast; utgave = 1; trege = 0 }
    func nyttForsøk() { ventTil = .distantPast; trege = 0 }

    private func lesOppsett() -> Oppsett? {
        if Date().timeIntervalSince(lest) > 60 { oppsett = hentOppsett(); lest = Date() }
        return oppsett
    }

    private func hent(_ adresse: URL, _ nøkkel: String, kropp: Data? = nil) async throws -> Data {
        var kall = URLRequest(url: adresse)
        if let kropp { kall.httpMethod = "POST"; kall.httpBody = kropp; kall.setValue("application/json", forHTTPHeaderField: "Content-Type") }
        kall.setValue("Bearer " + nøkkel, forHTTPHeaderField: "Authorization")
        let (data, svar) = try await nett.data(for: kall, delegate: IngenVideresending())
        let kode = (svar as? HTTPURLResponse)?.statusCode ?? 0
        guard kode == 200 else { throw Feil.svar(kode) }
        return data
    }

    func søk(_ spørring: MailSearchQuery, kontoer: [String], høyst: Int, iVedlegg: Bool, etter: String?) async throws -> EksternSide {
        guard let oppsett = lesOppsett(), let url = oppsett.url else { throw Feil.av }
        guard Date() >= ventTil else { throw Feil.pause }
        guard spørring.harTekst else { return EksternSide() }   // bare datoer e.l.: det svarer indeksen og serverne på
        let nøkkel = oppsett.nøkkel, ny = utgave >= 2
        // Den eldre utgaven krever at en e-post er fra alle avsenderne samtidig: spør om én om gangen
        let deler = ny || (spørring.from.count < 2 && spørring.to.count < 2) ? [spørring] : Self.enOmGangen(spørring)
        do {
            let svar = try await Self.medFrist(frist) { [self] in
                var alle: [EksternSide] = []
                for d in deler {
                    // Kontoene bare til utgave 2: der står de i innholdet, ikke i adressen
                    let felt = Self.felt(d, kontoer: ny ? kontoer : [], høyst: høyst, iVedlegg: iVedlegg, etter: etter)
                    let data = ny ? try await hent(url.appending(path: "sok"), nøkkel, kropp: try JSONEncoder().encode(felt))
                        : try await hent(Self.adresse(url, felt), nøkkel)
                    alle.append(try Self.tolk(data))
                }
                return alle
            }
            trege = 0
            guard svar.count > 1 else { return svar.first ?? EksternSide() }
            return EksternSide(treff: svar.flatMap(\.treff), ufullstendig: svar.contains { $0.ufullstendig || $0.neste != nil })
        } catch {
            // Tor skrev videre: det er ikke tjenesten det er noe galt med
            if !Task.isCancelled { taPause(error) }
            throw error
        }
    }

    /// Bare når PC-en ikke kan nås. Et tregt svar, eller en indeks som bygges, er ikke grunn til å slutte å spørre
    private func taPause(_ feil: Error) {
        switch feil {
        case Feil.svar(503), Feil.svar(400): return
        case Feil.svar(501): utgave = 1; return   // tjenesten er satt tilbake til en eldre utgave
        case Feil.tidsavbrudd:
            trege += 1
            guard trege >= 2 else { return }
        default: break
        }
        ventTil = Date().addingTimeInterval(Self.pause)
    }

    /// Tor har trykket i søkefeltet. Den første forbindelsen gjennom Tailscale kan ta over et sekund, særlig ute; er den alt
    /// oppe når han har skrevet ferdig, kommer svaret med en gang. Ingen venter på dette.
    func varm() async {
        guard let url = lesOppsett()?.url, let nøkkel = oppsett?.nøkkel, Date().timeIntervalSince(varmet) > 25 else { return }
        varmet = Date()
        switch await kontakt(url, nøkkel) {
        case .koblet, .lagerIndeks: ventTil = .distantPast; trege = 0
        default: ventTil = Date().addingTimeInterval(Self.pause)
        }
    }

    /// Til Innstillinger. nil når søket i kopien er av eller ikke koblet til
    func sjekk() async -> Kontakt? {
        guard let o = hentOppsett(), let url = o.url else { return nil }
        let k = await kontakt(url, o.nøkkel)
        if case .koblet = k { ventTil = .distantPast }
        return k
    }

    private func kontakt(_ url: URL, _ nøkkel: String) async -> Kontakt {
        struct Helse: Decodable { var ok: Bool; var antall: Int; var skal: Int?; var utgave: Int? }
        do {
            let h = try JSONDecoder().decode(Helse.self, from: try await hent(url.appending(path: "helse"), nøkkel))
            utgave = h.utgave ?? 1
            return .koblet(klare: h.antall, alle: max(h.skal ?? 0, h.antall))
        } catch Feil.svar(401) { return .feilNøkkel } catch Feil.svar(503) { return .lagerIndeks } catch { return .ingen }
    }

    // MARK: Rene hjelpere (testes)

    /// Feltene i forespørselen. Det som ikke skal finnes, datoene og vedleggsvalget står for seg: en eldre utgave ser bort fra dem
    /// `kontoer`: bare treff fra disse (e-postkopi 1.3.0). Uten dem fylte de nyeste treffene fra de andre kontoene opp svaret når
    /// Tor søkte bare i kasserer, og de eldre derfra kom aldri fram (23.12.2026)
    static func felt(_ s: MailSearchQuery, kontoer: [String] = [], høyst: Int, iVedlegg: Bool, etter: String? = nil) -> [String: String] {
        var f = ["q": s.norsk, "maks": String(min(høyst, 200)), "vedlegg": iVedlegg ? "1" : "0"]
        if !s.uten.isEmpty { f["ikke"] = s.norskUten }
        if let e = s.etter { f["etter"] = String(Int(e.timeIntervalSince1970)) }
        if let e = s.før { f["foer"] = String(Int(e.timeIntervalSince1970)) }
        if s.harVedlegg { f["har"] = "1" }
        if let etter { f["for"] = etter }
        if !kontoer.isEmpty { f["kontoer"] = kontoer.joined(separator: ",") }
        return f
    }

    static func adresse(_ grunn: URL, _ felt: [String: String]) -> URL {
        var u = URLComponents(url: grunn.appending(path: "sok"), resolvingAgainstBaseURL: false)!
        u.queryItems = felt.sorted { ($0.key == "q" ? "" : $0.key) < ($1.key == "q" ? "" : $1.key) }.map { URLQueryItem(name: $0.key, value: $0.value) }
        // «+» betyr mellomrom hos mottakeren (kari+liste@…)
        u.percentEncodedQuery = u.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        return u.url!
    }

    /// Én avsender og én mottaker per spørring, høyst fire
    static func enOmGangen(_ s: MailSearchQuery) -> [MailSearchQuery] {
        let fra = s.from.isEmpty ? [[]] : s.from.map { [$0] }, til = s.to.isEmpty ? [[]] : s.to.map { [$0] }
        return Array(fra.flatMap { f in til.map { t in var q = s; q.from = f; q.to = t; return q } }.prefix(4))
    }

    /// Bare treff med Message-ID, og bare det som fortsatt ligger i en postkasse: Brev kan ikke åpne resten
    static func tolk(_ data: Data) throws -> EksternSide {
        struct Svar: Decodable { var treff: [Treff]; var neste: String?; var ufullstendig: Bool? }
        struct Treff: Decodable { var messageId: String?; var steder: [Sted]?; var utdrag: String?; var iVedlegg: String? }
        struct Sted: Decodable { var mapper: [String]?; var iPostkassen: Bool? }
        let svar = try JSONDecoder().decode(Svar.self, from: data)
        let treff = svar.treff.compactMap { t -> EksterntTreff? in
            guard let m = t.messageId, !m.isEmpty, t.steder?.contains(where: { $0.iPostkassen != false }) ?? true else { return nil }
            return EksterntTreff(messageID: m, mapper: (t.steder ?? []).filter { $0.iPostkassen != false }.flatMap { $0.mapper ?? [] },
                                 utdrag: t.utdrag, iVedlegg: t.iVedlegg)
        }
        return EksternSide(treff: treff, neste: svar.neste, ufullstendig: svar.ufullstendig ?? false)
    }

    private static func medFrist<T: Sendable>(_ sekunder: Double, _ jobb: @escaping @Sendable () async throws -> T) async throws -> T {
        try await withThrowingTaskGroup(of: T.self) { g in
            g.addTask { try await jobb() }
            g.addTask { try await Task.sleep(for: .seconds(sekunder)); throw Feil.tidsavbrudd }
            defer { g.cancelAll() }
            return try await g.next()!
        }
    }
}
