import Foundation

/// Søketjenesten på PC-en Visning (epostkopi/README.md): treff fra den lokale kopien, også inne i PDF, Word og Excel.
/// AV til Tor skanner QR-koden på PC-en (Innstillinger → «Søk i e-postkopien», VisningSeksjon). Adressen, nøkkelen og
/// bryteren ligger i iCloud-nøkkelringen sammen med kontolista, så de er like på iPhone og Mac og kan byttes uten en ny
/// versjon av Brev. Adressen kan BARE komme fra den skannede koden: aldri fra en lenke, et URL-skjema eller en e-post.
///
/// Søket venter aldri på den: svarer den ikke på 0,7 s, regnes det som ingen treff, og den spørres ikke igjen på et minutt.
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
    static let frist = 0.7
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

    nonisolated let navn = "Visning"
    private let hentOppsett: @Sendable () -> Oppsett?
    private let nett: URLSession
    private var oppsett: Oppsett?
    private var lest = Date.distantPast
    private var ventTil = Date.distantPast
    private var varmet = Date.distantPast

    init(nett: URLSession? = nil, oppsett: @escaping @Sendable () -> Oppsett? = { VisningSok.lagret() }) {
        hentOppsett = oppsett
        if let nett { self.nett = nett } else {
            let k = URLSessionConfiguration.ephemeral   // ingenting av søket lagres på disk
            k.waitsForConnectivity = false
            k.timeoutIntervalForRequest = 8
            self.nett = URLSession(configuration: k)
        }
    }

    /// Nytt oppsett: tas i bruk ved neste søk
    func glem() { lest = .distantPast; ventTil = .distantPast; varmet = .distantPast }

    private func lesOppsett() -> Oppsett? {
        if Date().timeIntervalSince(lest) > 60 { oppsett = hentOppsett(); lest = Date() }
        return oppsett
    }

    private func hent(_ adresse: URL, _ nøkkel: String) async throws -> Data {
        var kall = URLRequest(url: adresse)
        kall.setValue("Bearer " + nøkkel, forHTTPHeaderField: "Authorization")
        let (data, svar) = try await nett.data(for: kall, delegate: IngenVideresending())
        let kode = (svar as? HTTPURLResponse)?.statusCode ?? 0
        guard kode == 200 else { throw Feil.svar(kode) }
        return data
    }

    func søk(_ spørring: MailSearchQuery, kontoer: [String], høyst: Int) async throws -> [EksterntTreff] {
        guard let oppsett = lesOppsett(), let url = oppsett.url else { throw Feil.av }
        guard Date() >= ventTil else { throw Feil.pause }
        let adresse = Self.adresse(url, spørring, høyst: høyst), nøkkel = oppsett.nøkkel
        do {
            return try Self.tolk(try await Self.medFrist(Self.frist) { [self] in try await hent(adresse, nøkkel) })
        } catch {
            // Tor skrev videre: det er ikke tjenesten det er noe galt med
            if !Task.isCancelled { ventTil = Date().addingTimeInterval(Self.pause) }
            throw error
        }
    }

    /// Tor har trykket i søkefeltet. Den første forbindelsen gjennom Tailscale kan ta over et sekund, særlig ute; er den alt
    /// oppe når han har skrevet ferdig, rekker svaret fram på 0,7 s. Ingen venter på dette.
    func varm() async {
        guard let url = lesOppsett()?.url, let nøkkel = oppsett?.nøkkel, Date().timeIntervalSince(varmet) > 25 else { return }
        varmet = Date()
        switch await kontakt(url, nøkkel) {
        case .koblet: ventTil = .distantPast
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
        struct Helse: Decodable { var ok: Bool; var antall: Int; var skal: Int? }
        do {
            let h = try JSONDecoder().decode(Helse.self, from: try await hent(url.appending(path: "helse"), nøkkel))
            return .koblet(klare: h.antall, alle: max(h.skal ?? 0, h.antall))
        } catch Feil.svar(401) { return .feilNøkkel } catch Feil.svar(503) { return .lagerIndeks } catch { return .ingen }
    }

    // MARK: Rene hjelpere (testes)

    static func adresse(_ grunn: URL, _ s: MailSearchQuery, høyst: Int) -> URL {
        var u = URLComponents(url: grunn.appending(path: "sok"), resolvingAgainstBaseURL: false)!
        u.queryItems = [URLQueryItem(name: "q", value: s.norsk), URLQueryItem(name: "maks", value: String(min(høyst, 200)))]
        // «+» betyr mellomrom hos mottakeren (kari+liste@…)
        u.percentEncodedQuery = u.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        return u.url!
    }

    /// Bare treff med Message-ID, og bare det som fortsatt ligger i en postkasse: Brev kan ikke åpne resten
    static func tolk(_ data: Data) throws -> [EksterntTreff] {
        struct Svar: Decodable { var treff: [Treff] }
        struct Treff: Decodable { var messageId: String?; var steder: [Sted]? }
        struct Sted: Decodable { var mapper: [String]?; var iPostkassen: Bool? }
        return try JSONDecoder().decode(Svar.self, from: data).treff.compactMap { t in
            guard let m = t.messageId, !m.isEmpty, t.steder?.contains(where: { $0.iPostkassen != false }) ?? true else { return nil }
            return EksterntTreff(messageID: m, mapper: (t.steder ?? []).filter { $0.iPostkassen != false }.flatMap { $0.mapper ?? [] })
        }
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
