import Foundation

/// Søketjenesten på PC-en Visning (epostkopi/README.md): treff fra den lokale kopien, også inne i PDF, Word og Excel.
/// AV til Tor har valgt hvordan PC-en skal nås utenfra. Adressen, nøkkelen og bryteren ligger i iCloud-nøkkelringen
/// sammen med kontolista, så de er like på iPhone og Mac og kan byttes uten en ny versjon av Brev.
///
/// Søket venter aldri på den: svarer den ikke på 0,7 s, regnes det som ingen treff, og den spørres ikke igjen på et minutt.
actor VisningSok: Søkekilde {
    struct Oppsett: Codable, Equatable, Sendable {
        var på: Bool
        var adresse: String
        var nøkkel: String

        /// Bare kryptert forbindelse (eller samme maskin, til testing) – nøkkelen og søkeordene sendes aldri åpent
        var url: URL? {
            guard på, !nøkkel.isEmpty, let u = URL(string: adresse), let vert = u.host(),
                  u.scheme == "https" || (u.scheme == "http" && ["127.0.0.1", "localhost"].contains(vert)) else { return nil }
            return u
        }
    }

    enum Feil: Error { case av, pause, tidsavbrudd, svar(Int) }

    static let nøkkelringnavn = "soketjeneste"
    static let frist = 0.7
    static let pause = 60.0

    /// Leses på nytt hvert minutt, så en ny adresse fra den andre enheten tas i bruk av seg selv
    static func lagret() -> Oppsett? {
        Keychain.data(for: nøkkelringnavn).flatMap { try? JSONDecoder().decode(Oppsett.self, from: $0) }
    }
    static func lagre(_ o: Oppsett?) {
        if let o, let d = try? JSONEncoder().encode(o) { Keychain.setData(d, for: nøkkelringnavn) } else { Keychain.delete(nøkkelringnavn) }
    }

    nonisolated let navn = "Visning"
    private let hentOppsett: @Sendable () -> Oppsett?
    private let nett: URLSession
    private var oppsett: Oppsett?
    private var lest = Date.distantPast
    private var ventTil = Date.distantPast

    init(nett: URLSession? = nil, oppsett: @escaping @Sendable () -> Oppsett? = { VisningSok.lagret() }) {
        hentOppsett = oppsett
        if let nett { self.nett = nett } else {
            let k = URLSessionConfiguration.ephemeral   // ingenting av søket lagres på disk
            k.waitsForConnectivity = false
            k.timeoutIntervalForRequest = 2
            self.nett = URLSession(configuration: k)
        }
    }

    func søk(_ spørring: MailSearchQuery, kontoer: [String], høyst: Int) async throws -> [EksterntTreff] {
        if Date().timeIntervalSince(lest) > 60 { oppsett = hentOppsett(); lest = Date() }
        guard let oppsett, let url = oppsett.url else { throw Feil.av }
        guard Date() >= ventTil else { throw Feil.pause }
        var kall = URLRequest(url: Self.adresse(url, spørring, høyst: høyst))
        kall.setValue("Bearer " + oppsett.nøkkel, forHTTPHeaderField: "Authorization")
        do {
            let (data, svar) = try await Self.medFrist(Self.frist) { [nett, kall] in try await nett.data(for: kall) }
            let kode = (svar as? HTTPURLResponse)?.statusCode ?? 0
            guard kode == 200 else { throw Feil.svar(kode) }
            return try Self.tolk(data)
        } catch {
            // Tor skrev videre: det er ikke tjenesten det er noe galt med
            if !Task.isCancelled { ventTil = Date().addingTimeInterval(Self.pause) }
            throw error
        }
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
        struct Sted: Decodable { var iPostkassen: Bool? }
        return try JSONDecoder().decode(Svar.self, from: data).treff.compactMap { t in
            guard let m = t.messageId, !m.isEmpty, t.steder?.contains(where: { $0.iPostkassen != false }) ?? true else { return nil }
            return EksterntTreff(messageID: m)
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
