import Foundation
import Felles
import Security

/// Supabase-prosjektet «gjoreliste». Nøkkelen er den offentlige (publishable) nøkkelen.
/// Tabellene hjem_liste, hjem_beskjed og hjem_innstillinger er beskyttet med RLS (is_owner()).
enum Config {
    static let url = Supabase.url
    static let key = Supabase.nokkel
}

/// Innloggingen (felles type i felles/Sources/Felles/Supabase.swift)
typealias Session = SupabaseOkt


enum APIError: LocalizedError {
    case http(Int, String)
    case notLoggedIn
    var errorDescription: String? {
        switch self {
        case .http(let code, let msg):
            if let d = msg.data(using: .utf8),
               let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any] {
                if let m = j["msg"] as? String { return m }
                if let m = j["message"] as? String { return m }
                if let m = j["error_description"] as? String { return m }
            }
            // Cloudflare-siden når Supabase er nede (521/522) er HTML: aldri rå HTML til Tor (app_feil 849, 28.12.2026)
            if msg.trimmingCharacters(in: .whitespacesAndNewlines).hasPrefix("<") {
                return code >= 500 ? "Serveren svarer ikke akkurat nå, feil \(code). Prøv igjen om litt." : "Serveren svarte med feil \(code)."
            }
            return "Feil \(code): " + String(msg.prefix(200))
        case .notLoggedIn: return "Du er ikke logget inn."
        }
    }
}

/// Kort norsk feiltekst til skjermen. Den rå teksten går bare til loggen (feiljakt gj-b22-10, gj-b23-03).
/// Et avbrudd (siden ble lukket, eller en nyere henting tok over) er ingen feil: en HENTING som avbrytes, vises og logges
/// aldri. En LAGRING som avbrytes, blir liggende i køen eller meldes (Tor 22.12.2026).
func erAvbrutt(_ e: Error) -> Bool {
    if e is CancellationError { return true }
    let n = e as NSError
    return n.domain == NSURLErrorDomain && n.code == NSURLErrorCancelled
}

func hjemFeiltekst(_ error: Error, innlogging: Bool = false) -> String {
    if erAvbrutt(error) { return "Det ble avbrutt før det var ferdig. Prøv igjen." }   // bare lagringer og sendinger kommer hit
    NSLog("Hjem-feil: %@", String(describing: error))
    if let u = error as? URLError {
        switch u.code {
        case .notConnectedToInternet, .networkConnectionLost, .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed:
            return "Ingen nett. Prøv igjen når du er på nett."
        case .timedOut: return "Det tok for lang tid å få svar. Prøv igjen."
        default: break
        }
    }
    if let a = error as? APIError {
        switch a {
        case .notLoggedIn: return "Du er ikke logget inn."
        case .http(let kode, let egen) where kode == 0: return egen   // appens egne norske tekster (f.eks. posisjon)
        default: break
        }
    }
    if innlogging, let f = error as? SupabaseFeil, f.erUtlopt { return "Kunne ikke logge inn. Sjekk e-post og passord." }
    if innlogging, let f = error as? SupabaseFeil { return SupabaseFeil.innloggingstekst(f) }   // fra oppslaget om tofaktor
    if innlogging { return "Kunne ikke logge inn. Prøv igjen." }
    return "Noe gikk galt. Prøv igjen."
}

/// Snakker med Supabase Auth og PostgREST over HTTPS. Ingen eksterne pakker.
final class API: @unchecked Sendable {
    static let shared = API()
    private(set) var session: Session? {
        didSet { if let s = session { Keychain.save(s) } else { Keychain.clear() } }
    }
    init() { session = Keychain.load() }
    /// Nøkkelringen er låst fra omstart til første opplåsing. Startet appen da, ble innloggingen ikke funnet.
    func lesPåNytt() -> Bool {
        guard session == nil, let s = Keychain.load() else { return false }
        session = s
        return isLoggedIn
    }
    /// En økt som venter på koden, er husket, men ikke innlogget (29.12.2026)
    var isLoggedIn: Bool { session != nil && session?.sperre == nil }
    /// Kontoen er kjent, men koden fra Proton mangler: innloggingen viser kodefeltet med en gang
    var venterPaKode: HalvInnlogging? { session?.halv }
    var email: String? { session?.email }
    /// Når tilgangsnøkkelen går ut (sekunder siden 1970)
    var utløper: TimeInterval? { session?.expires_at }

    /// Svarer nil når innloggingen er ferdig. Ellers mangler koden, og ingenting er lagret ennå: `taInn` tar økta etterpå.
    /// (Elisabeths egen innlogging på veggen er `ElisabethOkt` og spør aldri om kode.)
    @discardableResult
    func signIn(email: String, password: String) async throws -> HalvInnlogging? {
        switch try await Supabase.startInnlogging(epost: email, passord: password) {
        case .ferdig(let o): taInn(o); return nil
        case .trengerKode(let h): return h
        }
    }

    /// En ferdig innlogging (passord, passkey eller godtatt kode)
    func taInn(_ okt: Session) { session = okt }

    func signOut() { session = nil }

    /// Bare én fornying om gangen: de tre parallelle hentingene brukte samme fornyingsnøkkel samtidig, og avviste
    /// serveren den andre, ble Tor logget ut (kodegjennomgang 21.12.2026, gk-hjem-19). De andre venter på den første.
    private let fornyLas = NSLock()
    private var fornyer: Task<Void, Error>?
    private func refresh() async throws {
        let jobb: Task<Void, Error> = fornyLas.withLock {
            if let f = fornyer { return f }
            let f = Task { try await self.fornyNaa() }
            fornyer = f
            return f
        }
        defer { fornyLas.withLock { if fornyer == jobb { fornyer = nil } } }
        try await jobb.value
    }

    private func fornyNaa() async throws {
        guard let s = session, s.sperre == nil else { throw APIError.notLoggedIn }
        do {
            let ny = try await Supabase.forny(s)
            if session?.refresh_token == s.refresh_token { session = ny }   // aldri over en innlogging gjort imens
        } catch let feil as SupabaseFeil where feil.erUtlopt {
            if session?.refresh_token == s.refresh_token { session = nil }
        }
        // Utløpt, eller kontoen har fått tofaktor og økta mangler koden
        if !isLoggedIn { throw APIError.notLoggedIn }
    }


    /// Ett kall mot PostgREST, f.eks. rest("GET", "hjem_liste", query: [...]).
    /// Gyldig tilgangsnøkkel, fornyet ved behov – brukes av feilloggen (app_feil.fra_eier, 21.12.2026)
    /// minst: hvor mange sekunder nøkkelen minst skal vare. Sanntid ber om mer, så den ikke går ut midt i forbindelsen.
    func token(minst: TimeInterval = 60) async throws -> String {
        guard let s = session, s.sperre == nil else { throw APIError.notLoggedIn }
        if s.expires_at - minst < Date().timeIntervalSince1970 { try await refresh() }
        guard isLoggedIn, let t = session?.access_token else { throw APIError.notLoggedIn }
        return t
    }

    @discardableResult
    func rest(_ method: String, _ table: String, query: [URLQueryItem] = [], body: Data? = nil, prefer: String? = nil) async throws -> Data {
        guard let s = session, s.sperre == nil else { throw APIError.notLoggedIn }
        if s.expires_at - 60 < Date().timeIntervalSince1970 { try await refresh() }
        for attempt in 0..<2 {
            guard let token = session?.access_token else { throw APIError.notLoggedIn }
            var comps = URLComponents(url: Config.url.appendingPathComponent("rest/v1/" + table), resolvingAgainstBaseURL: false)!
            if !query.isEmpty { comps.queryItems = query }
            var req = URLRequest(url: comps.url!)
            req.httpMethod = method
            req.timeoutInterval = 30
            req.setValue(Config.key, forHTTPHeaderField: "apikey")
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            if let prefer { req.setValue(prefer, forHTTPHeaderField: "Prefer") }
            req.httpBody = body
            let (data, resp) = try await URLSession.shared.data(for: req)
            let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
            if code == 401 && attempt == 0 { try await refresh(); continue }
            // Databasen sier fortsatt nei etter fornying: be om innlogging. Lista og køene blir liggende.
            if code == 401, SupabaseFeil.maaLoggeInn(data), session?.access_token == token { session = nil; throw APIError.notLoggedIn }
            guard (200..<300).contains(code) else {
                throw APIError.http(code, String(data: data, encoding: .utf8) ?? "")
            }
            return data
        }
        throw APIError.notLoggedIn
    }

    /// Kall til Edge-funksjonen «hjem» (Home Assistant, julegavearket, album), f.eks. funksjon("ha-status").
    @discardableResult
    func funksjon(_ handling: String, _ body: [String: Any] = [:]) async throws -> Data { try await egenFunksjon("hjem/" + handling, body) }

    /// En annen Edge-funksjon enn «hjem», med den samme innloggingen
    func egenFunksjon(_ sti: String, _ body: [String: Any] = [:], tid: TimeInterval = 40) async throws -> Data {
        guard let s = session, s.sperre == nil else { throw APIError.notLoggedIn }
        if s.expires_at - 60 < Date().timeIntervalSince1970 { try await refresh() }
        for attempt in 0..<2 {
            guard let token = session?.access_token else { throw APIError.notLoggedIn }
            var req = URLRequest(url: Config.url.appendingPathComponent("functions/v1/" + sti))
            req.httpMethod = "POST"
            req.timeoutInterval = tid
            req.setValue(Config.key, forHTTPHeaderField: "apikey")
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try JSONSerialization.data(withJSONObject: body)
            let (data, resp) = try await URLSession.shared.data(for: req)
            let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
            // 403 med en økt som ikke er bekreftet: kontoen kan ha fått tofaktor, og fornyingen svarer på det
            if code == 401 || (code == 403 && session?.bekreftet == false), attempt == 0 { try await refresh(); continue }
            guard (200..<300).contains(code) else {
                let melding = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["feil"] as? String
                throw APIError.http(code, melding ?? String(data: data, encoding: .utf8) ?? "")
            }
            return data
        }
        throw APIError.notLoggedIn
    }

    /// Lesekall til Edge-funksjonen «budsjett» (flisene på veggen). Ingenting lagres på disken.
    func budsjett(_ handling: String, _ body: [String: Any] = [:]) async throws -> Data {
        var alt = body
        alt["handling"] = handling
        for forsøk in 0..<2 {
            var req = URLRequest(url: Config.url.appendingPathComponent("functions/v1/budsjett"))
            req.httpMethod = "POST"
            req.timeoutInterval = 40
            req.setValue(Config.key, forHTTPHeaderField: "apikey")
            req.setValue("Bearer \(try await token())", forHTTPHeaderField: "Authorization")
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try JSONSerialization.data(withJSONObject: alt)
            let (data, resp) = try await URLSession.shared.data(for: req)
            let kode = (resp as? HTTPURLResponse)?.statusCode ?? 0
            if kode == 401 || (kode == 403 && session?.bekreftet == false), forsøk == 0 { try await refresh(); continue }
            guard (200..<300).contains(kode) else { throw APIError.http(kode, String(data: data, encoding: .utf8) ?? "") }
            return data
        }
        throw APIError.notLoggedIn
    }

    func hent<T: Decodable>(_ type: T.Type, _ table: String, query: [URLQueryItem]) async throws -> T {
        let data = try await rest("GET", table, query: query)
        return try JSONDecoder().decode(T.self, from: data)
    }

    func settInn<T: Encodable, R: Decodable>(_ table: String, _ rad: T, som: R.Type) async throws -> R {
        let data = try await rest("POST", table, body: try JSONEncoder().encode(rad), prefer: "return=representation")
        let rader = try JSONDecoder().decode([R].self, from: data)
        guard let f = rader.first else { throw APIError.http(0, "Tomt svar") }
        return f
    }

    func oppdater(_ table: String, id: String, _ felter: [String: Any]) async throws {
        let body = try JSONSerialization.data(withJSONObject: felter)
        try await rest("PATCH", table, query: [URLQueryItem(name: "id", value: "eq.\(id)")], body: body, prefer: "return=minimal")
    }

    func slett(_ table: String, id: String) async throws {
        try await rest("DELETE", table, query: [URLQueryItem(name: "id", value: "eq.\(id)")], prefer: "return=minimal")
    }
}

/// Lagrer innloggingen i nøkkelringen.
enum Keychain {
    private static let account = "hjem-session"
    private static var base: [String: Any] {
        var q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrAccount as String: account]
        #if os(macOS)
        // Uten denne havner innloggingen i Macens gamle nøkkelring, som avviste lagringen (-60005): Hjem glemte
        // innloggingen hver gang appen ble avsluttet (Tor 30.12.2026). Samme nøkkelring som i de andre Mac-appene.
        q[kSecUseDataProtectionKeychain as String] = true
        #endif
        return q
    }
    static func save(_ s: Session) {
        guard let data = try? JSONEncoder().encode(s) else { return }
        // Oppdater på stedet: feiler lagringen, ligger den forrige innloggingen der fortsatt (som LagretInnlogging i felles)
        var status = SecItemUpdate(base as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        if status == errSecItemNotFound {
            var q = base
            q[kSecValueData as String] = data
            q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
            status = SecItemAdd(q as CFDictionary, nil)
        }
        if status != errSecSuccess { Feillogg.logg("innlogging.nokkel", "Fikk ikke lagret innloggingen (\(status))") }
    }
    static func load() -> Session? {
        var q = base
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let data = out as? Data else { return nil }
        return try? JSONDecoder().decode(Session.self, from: data)
    }
    static func clear() { SecItemDelete(base as CFDictionary) }
}
