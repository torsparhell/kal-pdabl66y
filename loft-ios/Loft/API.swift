import Foundation
import Felles

/// Supabase (Tors Gjøreliste-konto) og coach-funksjonen loft-coach.
enum API {
    static let innlogging = LagretInnlogging(tjeneste: "no.sparhell.loft", konto: "supabase")

    /// Feil med tjeneste og kode, så banneret kan si hva som feilet (designreglene 7b).
    struct Feil: LocalizedError {
        let tjeneste: String
        let kode: Int
        let tekst: String
        /// Serverens egen norske setning, når den har en som kan vises.
        var norsk: String? = nil
        var errorDescription: String? { "\(tjeneste) svarte \(kode): \(tekst)" }
    }

    static let dekoder: JSONDecoder = {
        let d = JSONDecoder()
        d.keyDecodingStrategy = .convertFromSnakeCase
        let med = ISO8601DateFormatter()
        med.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let uten = ISO8601DateFormatter()
        d.dateDecodingStrategy = .custom { dec in
            let s = try dec.singleValueContainer().decode(String.self)
            if let t = med.date(from: s) ?? uten.date(from: s) { return t }
            throw DecodingError.dataCorrupted(.init(codingPath: dec.codingPath, debugDescription: "Ukjent dato \(s)"))
        }
        return d
    }()

    static let koder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        return e
    }()

    /// Gjør en Codable-verdi om til JSON-objekt som kan legges i en ordbok.
    static func json<T: Encodable>(_ v: T) -> Any {
        guard let d = try? koder.encode(v), let o = try? JSONSerialization.jsonObject(with: d) else { return NSNull() }
        return o
    }

    /// Tors bruker-ID (sub i innloggingsnøkkelen).
    nonisolated(unsafe) private static var idHuskes: (token: String, id: UUID?)?
    /// ID-en holdes i minnet til inn- eller utlogging: før leste hvert kall nøkkelringen, og den kalles for hvert
    /// kort mens skjermene tegnes (yt-loft-3; gk-loft-1-28 husket bare dekodingen).
    static func glemId() { idHuskes = nil }
    static func minId() -> UUID? {
        if let h = idHuskes, h.id != nil { return h.id }
        guard let t = innlogging.les()?.access_token else { return nil }
        let id = lesId(t)
        idHuskes = (t, id)
        return id
    }

    private static func lesId(_ t: String) -> UUID? {
        let deler = t.split(separator: ".")
        guard deler.count > 1 else { return nil }
        var b = String(deler[1]).replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while b.count % 4 != 0 { b += "=" }
        guard let d = Data(base64Encoded: b),
              let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
              let sub = o["sub"] as? String else { return nil }
        return UUID(uuidString: sub)
    }

    @discardableResult
    static func rest(_ sti: String, metode: String = "GET", body: Any? = nil, prefer: String? = nil) async throws -> Data {
        guard let tilgang = await innlogging.tilgang() else { throw Feil(tjeneste: "Innlogging", kode: 401, tekst: "Logg inn på nytt") }
        var req = URLRequest(url: URL(string: Supabase.url.absoluteString + "/rest/v1/" + sti)!)
        req.httpMethod = metode
        req.timeoutInterval = 20
        req.setValue(Supabase.nokkel, forHTTPHeaderField: "apikey")
        req.setValue("Bearer \(tilgang)", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let prefer { req.setValue(prefer, forHTTPHeaderField: "Prefer") }
        if let body { req.httpBody = try JSONSerialization.data(withJSONObject: body) }
        let (data, svar) = try await send(req, tilgang)
        let kode = (svar as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(kode) else {
            throw Feil(tjeneste: "Supabase", kode: kode, tekst: String(data: data, encoding: .utf8).map { String($0.prefix(200)) } ?? "")
        }
        return data
    }

    /// Avviser serveren nøkkelen, fornyes den og kallet prøves én gang til – det første ble aldri utført (29.12.2026).
    private static func send(_ forste: URLRequest, _ tilgang: String) async throws -> (Data, URLResponse) {
        let svar = try await URLSession.shared.data(for: forste)
        let kode = (svar.1 as? HTTPURLResponse)?.statusCode ?? 0
        guard kode == 401 || kode == 403, let ny = await innlogging.etterAvslag(tilgang, kode: kode) else { return svar }
        var r = forste
        r.setValue("Bearer \(ny)", forHTTPHeaderField: "Authorization")
        return try await URLSession.shared.data(for: r)
    }

    /// Kaller coachen (Edge-funksjonen loft-coach).
    static func coach<T: Decodable>(_ body: [String: Any], som: T.Type, tidsfrist: TimeInterval = 60) async throws -> T {
        guard let tilgang = await innlogging.tilgang() else { throw Feil(tjeneste: "Innlogging", kode: 401, tekst: "Logg inn på nytt") }
        var req = URLRequest(url: URL(string: Supabase.url.absoluteString + "/functions/v1/loft-coach")!)
        req.httpMethod = "POST"
        req.timeoutInterval = tidsfrist
        req.setValue(Supabase.nokkel, forHTTPHeaderField: "apikey")
        req.setValue("Bearer \(tilgang)", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, svar) = try await send(req, tilgang)
        let kode = (svar as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(kode) else {
            let tekst = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["feil"] as? String
            throw Feil(tjeneste: "Coachen (loft-coach)", kode: kode, tekst: tekst ?? String(data: data, encoding: .utf8)?.prefix(200).description ?? "",
                       norsk: kode < 500 ? tekst : nil)
        }
        return try dekoder.decode(T.self, from: data)
    }
}

// Feilloggen er felles (felles/Sources/Felles/Feillogg.swift), ikke en egen kopi her (gk 21.12.2026).
// LoftApp setter Feillogg.app = "loft-tor" og innloggingen ved oppstart.
