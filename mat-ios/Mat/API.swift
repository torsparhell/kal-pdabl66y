import Felles
import Foundation

/// Supabase (Gjøreliste-kontoen) og Edge-funksjonen «mat», som tolker maten og slår opp tallene.
enum API {
    static let innlogging = LagretInnlogging(tjeneste: "no.sparhell.mat", konto: "supabase")

    /// Feil med tjeneste og kode, så banneret kan si hva som feilet (designreglene 7b).
    struct Feil: LocalizedError {
        let tjeneste: String
        let kode: Int
        let tekst: String
        var errorDescription: String? { tekst }
        /// Verdt å prøve igjen av seg selv (nettet eller serveren), i motsetning til «fant ingen mat»
        var midlertidig: Bool { kode < 0 || kode == 401 || Lagringsko.midlertidig(httpKode: kode) }
    }

    static func iso(_ d: Date) -> String { d.formatted(Date.ISO8601FormatStyle(includingFractionalSeconds: true)) }
    static func json<T: Encodable>(_ v: T) -> Any {
        (try? JSONSerialization.jsonObject(with: JSONEncoder().encode(v))) ?? NSNull()
    }

    private static func kall(_ sti: String, tjeneste: String, metode: String, body: Any?, prefer: String? = nil, tidsfrist: TimeInterval) async throws -> Data {
        if Skjermbilde.paa { try await Task.sleep(for: .seconds(3600)) }
        guard let tilgang = await innlogging.tilgang() else { throw Feil(tjeneste: "Innlogging", kode: 401, tekst: "Logg inn på nytt") }
        var req = URLRequest(url: URL(string: Supabase.url.absoluteString + sti)!, timeoutInterval: tidsfrist)
        req.httpMethod = metode
        req.setValue(Supabase.nokkel, forHTTPHeaderField: "apikey")
        req.setValue("Bearer \(tilgang)", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let prefer { req.setValue(prefer, forHTTPHeaderField: "Prefer") }
        if let body { req.httpBody = try JSONSerialization.data(withJSONObject: body) }
        let data: Data, svar: URLResponse
        do { (data, svar) = try await URLSession.shared.data(for: req) } catch let u as URLError {
            if u.code == .cancelled { throw CancellationError() }
            let uteAvNett = [.notConnectedToInternet, .networkConnectionLost, .dataNotAllowed].contains(u.code)
            throw Feil(tjeneste: uteAvNett ? "Nettet" : tjeneste, kode: u.code.rawValue, tekst: uteAvNett ? "Ingen nettforbindelse" : "Fikk ikke svar i tide")
        }
        let kode = (svar as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(kode) else {
            let j = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
            throw Feil(tjeneste: tjeneste, kode: kode, tekst: (j?["feil"] ?? j?["message"]) as? String ?? "Uventet svar")
        }
        return data
    }

    @discardableResult
    static func rest(_ sti: String, metode: String = "GET", body: Any? = nil, prefer: String? = nil) async throws -> Data {
        try await kall("/rest/v1/" + sti, tjeneste: "Supabase", metode: metode, body: body, prefer: prefer, tidsfrist: 20)
    }

    private static func mat<T: Decodable>(_ body: [String: Any], som: T.Type, tidsfrist: TimeInterval = 100) async throws -> T {
        try JSONDecoder().decode(T.self, from: await kall("/functions/v1/mat", tjeneste: "Mat-tolkingen", metode: "POST", body: body, tidsfrist: tidsfrist))
    }

    struct Tolket: Decodable { var tittel: String; var varer: [Vare]; var sporsmal: Sporsmal? }
    struct Vareliste: Decodable { var varer: [Vare] }
    struct Oppslag: Decodable { var funnet: Bool; var vare: Vare?; var navn: String? }

    static func tolk(tekst: String, bilde: Data?) async throws -> Tolket {
        var b: [String: Any] = ["handling": "tolk", "tekst": tekst]
        if let bilde { b["bilde"] = bilde.base64EncodedString() }
        return try await mat(b, som: Tolket.self)
    }
    static func sok(_ tekst: String) async throws -> [Vare] { if Skjermbilde.paa { return Skjermbilde.er("leggtil-treff") ? [Skjermbilde.brunost, Skjermbilde.lang, Skjermbilde.brod, Skjermbilde.potet] : [] }; return try await mat(["handling": "sok", "tekst": tekst], som: Vareliste.self, tidsfrist: 15).varer }
    static func ean(_ kode: String) async throws -> Oppslag { try await mat(["handling": "ean", "ean": kode], som: Oppslag.self, tidsfrist: 30) }
    static func etikett(_ bilde: Data, ean: String, navn: String?) async throws -> Oppslag {
        try await mat(["handling": "etikett", "bilde": bilde.base64EncodedString(), "ean": ean, "navn": navn ?? ""], som: Oppslag.self)
    }
}
