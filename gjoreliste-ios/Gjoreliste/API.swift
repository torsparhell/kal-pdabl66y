import Foundation
import Felles
import Security

/// Supabase-prosjektet «gjoreliste». Nøkkelen er den offentlige (publishable) nøkkelen –
/// dataene er beskyttet av innlogging og radtilgang (RLS) i databasen.
enum Config {
    static let url = Supabase.url
    static let key = Supabase.nokkel
}

/// Innloggingen (felles type i felles/Sources/Felles/Supabase.swift)
typealias Session = SupabaseOkt

private struct AuthUser: Decodable { let email: String? }

enum APIError: LocalizedError {
    case http(Int, String)
    case notLoggedIn
    var errorDescription: String? {
        switch self {
        // Norsk tekst, ikke rå JSON fra serveren (feiljakt gj-b18-08)
        case .http(let code, _): return norskHttpFeil(code)
        case .notLoggedIn: return "Du er ikke logget inn."
        }
    }
}

/// Norsk forklaring på en HTTP-feil fra databasen (feiljakt 12.12.2026).
func norskHttpFeil(_ code: Int) -> String {
    switch code {
    case 401: return "Innloggingen har gått ut. Logg inn på nytt."
    case 403: return "Du har ikke tilgang til dette."
    case 404: return "Fant ikke det som skulle endres i databasen."
    case 408, 429: return "Databasen har mye å gjøre akkurat nå. Prøv igjen om litt."
    case 500...: return "Databasen svarer ikke akkurat nå. Prøv igjen om litt."
    default: return "Databasen sa nei (kode \(code))."
    }
}

/// Norsk feiltekst til Tor i stedet for rå system- eller servertekst (feiljakt gj-b18-08, gj-b19-06, gj-b20-05).
/// `innlogging` gir egne tekster for feil passord.
/// Teksten lagres også i `app_feil` (felles Feillogg, 17.12.2026), så Claude finner den igjen – ikke avbrudd og manglende nett.
/// Et avbrudd (siden ble lukket, eller en nyere henting tok over) er ingen feil: en HENTING som avbrytes, vises og logges
/// aldri. En LAGRING som avbrytes, blir liggende i køen eller meldes (Tor 22.12.2026).
func erAvbrutt(_ e: Error) -> Bool {
    if e is CancellationError { return true }
    let n = e as NSError
    return n.domain == NSURLErrorDomain && n.code == NSURLErrorCancelled
}

func norskFeil(_ error: Error, innlogging: Bool = false, fil: String = #fileID, funksjon: String = #function) -> String {
    let tekst = lagNorskFeil(error, innlogging: innlogging)
    let nett = (error as? URLError).map { [.cancelled, .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed, .internationalRoamingOff].contains($0.code) } ?? false
    if !nett, !erAvbrutt(error) { Feillogg.logg("\((fil as NSString).lastPathComponent) \(funksjon)", tekst, feil: error) }
    return tekst
}

private func lagNorskFeil(_ error: Error, innlogging: Bool) -> String {
    if erAvbrutt(error) { return "Det ble avbrutt før det var ferdig. Prøv igjen." }   // bare lagringer og sendinger kommer hit
    if let u = error as? URLError {
        return u.code == .timedOut ? "Databasen svarte ikke i tide. Prøv igjen." : "Får ikke kontakt med databasen. Sjekk nettet og prøv igjen."
    }
    if let a = error as? APIError { return a.errorDescription ?? "Databasen svarte med en feil. Prøv igjen." }
    if let f = error as? SupabaseFeil {
        if innlogging, f.erUtlopt { return "Feil e-post eller passord." }
        if case .http(let kode, _) = f { return norskHttpFeil(kode) }
    }
    if error is DecodingError { return "Svaret fra databasen kunne ikke leses. Si fra til Claude." }
    return "Det gikk ikke (feilkode \((error as NSError).code)). Feilen er lagret, så Claude finner den. Prøv igjen."
}

/// Snakker med Supabase over vanlig HTTPS (Auth og PostgREST). Ingen eksterne pakker.
final class API {
    static let shared = API()
    /// Alle kontoene som er logget inn på telefonen. Den aktive er `session`.
    private(set) var sessions: [Session] = []
    private(set) var session: Session? {
        didSet {
            if let s = session {
                if let i = sessions.firstIndex(where: { $0.email == s.email }) { sessions[i] = s } else { sessions.append(s) }
            }
            #if !FLIS
            Keychain.saveAll(sessions)
            UserDefaults.standard.set(session?.email, forKey: "activeEmail")
            #endif
        }
    }
    #if FLIS
    /// Gjøreliste-flisa i Hjem: innloggingen kommer fra Hjem og lagres aldri her
    static var vert: (() async throws -> HjemOkt)?
    func brukVert() async throws {
        guard let v = API.vert else { throw APIError.notLoggedIn }
        let o = try await v()
        session = Session(access_token: o.tilgang, refresh_token: "", expires_at: o.utloper, email: o.epost)
    }
    func glemVert() { sessions = []; session = nil }
    #endif
    init() {
        #if FLIS
        return
        #else
        sessions = Keychain.loadAll()
        if sessions.isEmpty, let old = Keychain.load() { sessions = [old]; Keychain.clear(); Keychain.saveAll(sessions) }
        let active = UserDefaults.standard.string(forKey: "activeEmail")
        session = sessions.first { $0.email == active } ?? sessions.first
        #endif
    }
    /// En økt som venter på koden, eller som serveren ikke godtar lenger, er husket, men ikke innlogget (29.12.2026)
    var isLoggedIn: Bool { session != nil && session?.sperre == nil }
    /// Kontoen er kjent, men koden fra Proton mangler: innloggingen viser kodefeltet med en gang
    var venterPaKode: HalvInnlogging? { session?.halv }
    var email: String? { session?.email }
    var accounts: [String] { sessions.compactMap { $0.email } }

    /// Erstatter den aktive innloggingen, også når e-postadressen på kontoen er endret.
    private func replaceActive(_ new: Session) {
        if let old = session?.email, old != new.email { sessions.removeAll { $0.email == old } }
        session = new
    }

    /// Henter e-postadressen kontoen faktisk har i Supabase, så appen viser riktig konto.
    func syncEmail() async {
        guard let s = session else { return }
        var req = URLRequest(url: Config.url.appendingPathComponent("auth/v1/user"))
        req.setValue(Config.key, forHTTPHeaderField: "apikey")
        req.setValue("Bearer \(s.access_token)", forHTTPHeaderField: "Authorization")
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              (resp as? HTTPURLResponse)?.statusCode == 200,
              let u = try? JSONDecoder().decode(AuthUser.self, from: data),
              let mail = u.email, mail != s.email else { return }
        var n = s
        n.email = mail
        replaceActive(n)
    }

    /// Bytter til en annen konto som allerede er logget inn.
    func switchTo(_ email: String) {
        if let s = sessions.first(where: { $0.email == email }) { session = s }
    }

    /// Svarer nil når innloggingen er ferdig. Ellers mangler koden, og ingenting er byttet eller lagret ennå:
    /// `taInn` tar økta når koden er godtatt.
    @discardableResult
    func signIn(email: String, password: String) async throws -> HalvInnlogging? {
        switch try await Supabase.startInnlogging(epost: email, passord: password) {
        case .ferdig(let o): taInn(o); return nil
        case .trengerKode(let h): return h
        }
    }

    /// En ferdig innlogging (passord, passkey eller godtatt kode). Kontoen blir den aktive.
    func taInn(_ okt: Session) { session = okt }

    /// Den aktive kontoens økt, fornyet ved behov (siden «Tofaktor»)
    func okt() async throws -> Session {
        _ = try await token()
        guard let s = session, s.sperre == nil else { throw APIError.notLoggedIn }
        return s
    }

    /// Lagrer svaret på en fornying – aldri over en innlogging Tor har gjort imens, og på riktig konto hvis han har byttet.
    private func oppdater(_ gammel: Session, _ ny: Session) {
        if session?.refresh_token == gammel.refresh_token { replaceActive(ny); return }
        guard let i = sessions.firstIndex(where: { $0.refresh_token == gammel.refresh_token }) else { return }
        sessions[i] = ny
        #if !FLIS
        Keychain.saveAll(sessions)
        #endif
    }

    /// Innloggingen gjelder ikke lenger: vis innloggingen, men husk kontoen, så køen og lista beholdes
    private func sperr(_ s: Session) {
        var n = s
        n.sperre = .utlopt
        oppdater(s, n)
    }

    /// Logger ut av den aktive kontoen. Er flere logget inn, blir neste konto aktiv.
    func signOut() {
        let mail = session?.email
        sessions.removeAll { $0.email == mail }
        session = sessions.first
        if session == nil { Keychain.saveAll([]) }
    }

    /// Gyldig innloggingsnøkkel, fornyet ved behov (Live bruker den mot Supabase Realtime)
    func token() async throws -> String {
        guard let s = session, s.sperre == nil else { throw APIError.notLoggedIn }
        if s.expires_at - 60 < Date().timeIntervalSince1970 { try await refresh() }
        guard isLoggedIn, let t = session?.access_token else { throw APIError.notLoggedIn }
        return t
    }

    /// Fornyingen som pågår. Ved oppstart spør mange kall samtidig (sju tabeller); de venter nå på den samme
    /// fornyingen i stedet for å sende hver sin (feiljakt 2026-12-12-gk-gjore-12).
    private let fornyLas = NSLock()
    private var fornyer: Task<Void, Error>?

    private func refresh() async throws {
        let jobb: Task<Void, Error> = fornyLas.withLock {
            if let f = fornyer { return f }
            let f = Task { [self] in
                defer { fornyLas.withLock { fornyer = nil } }
                try await fornyNa()
            }
            fornyer = f
            return f
        }
        try await jobb.value
    }

    private func fornyNa() async throws {
        #if FLIS
        try await brukVert()
        #else
        guard let s = session, s.sperre == nil else { throw APIError.notLoggedIn }
        do {
            oppdater(s, try await Supabase.forny(s))
        } catch let feil as SupabaseFeil where feil.erUtlopt {
            sperr(s)
        }
        // Utløpt, eller kontoen har fått tofaktor og økta mangler koden
        if !isLoggedIn { throw APIError.notLoggedIn }
        #endif
    }


    private func rest(_ method: String, _ path: String, query: [URLQueryItem] = [],
                      body: Data? = nil, prefer: String? = nil) async throws -> Data {
        guard let s = session, s.sperre == nil else { throw APIError.notLoggedIn }
        if s.expires_at - 60 < Date().timeIntervalSince1970 { try await refresh() }
        for attempt in 0..<2 {
            guard let token = session?.access_token else { throw APIError.notLoggedIn }
            var comps = URLComponents(url: Config.url.appendingPathComponent("rest/v1/" + path), resolvingAgainstBaseURL: false)!
            if !query.isEmpty { comps.queryItems = query }
            var req = URLRequest(url: comps.url!)
            req.httpMethod = method
            // Dårlig mobilnett skal ikke la dra-hjulet stå i et helt minutt (standard er 60 s)
            req.timeoutInterval = 15
            req.setValue(Config.key, forHTTPHeaderField: "apikey")
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            if let prefer { req.setValue(prefer, forHTTPHeaderField: "Prefer") }
            req.httpBody = body
            let (data, resp) = try await URLSession.shared.data(for: req)
            let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
            if code == 401 && attempt == 0 { try await refresh(); continue }
            #if !FLIS
            // Databasen sier fortsatt nei etter fornying: be om innlogging. Lista og køen blir liggende.
            if code == 401, SupabaseFeil.maaLoggeInn(data), let s = session, s.access_token == token { sperr(s); throw APIError.notLoggedIn }
            #endif
            guard (200..<300).contains(code) else {
                throw APIError.http(code, String(data: data, encoding: .utf8) ?? "")
            }
            return data
        }
        throw APIError.notLoggedIn
    }

    /// Kaller en databasefunksjon (rpc) og leser svaret (Tor 19.12.2026: ukevisningen fra kalenderen).
    func rpc<T: Decodable>(_ navn: String, _ body: [String: Any]) async throws -> [T] {
        let data = try await rest("POST", "rpc/" + navn, body: try JSONSerialization.data(withJSONObject: body))
        return try JSONDecoder().decode([T].self, from: data)
    }

    /// Kaller en Edge-funksjon med innloggingen (Tor 18.12.2026: «Si noe om denne» – gjoreliste-si).
    /// Lang ventetid: Claude bruker 10–40 sekunder.
    func funksjon(_ navn: String, _ body: [String: Any], timeout: TimeInterval = 90) async throws -> Data {
        guard isLoggedIn else { throw APIError.notLoggedIn }
        for attempt in 0..<2 {
            let token = try await token()
            var req = URLRequest(url: Config.url.appendingPathComponent("functions/v1/" + navn))
            req.httpMethod = "POST"
            req.timeoutInterval = timeout
            req.setValue(Config.key, forHTTPHeaderField: "apikey")
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try JSONSerialization.data(withJSONObject: body)
            let (data, resp) = try await URLSession.shared.data(for: req)
            let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
            // 403 med en økt som ikke er bekreftet: kontoen kan ha fått tofaktor, og fornyingen svarer på det
            if code == 401 || (code == 403 && session?.bekreftet == false), attempt == 0 { try await refresh(); continue }
            guard (200..<300).contains(code) else { throw APIError.http(code, String(data: data, encoding: .utf8) ?? "") }
            return data
        }
        throw APIError.notLoggedIn
    }

    func select<T: Decodable>(_ table: String, _ query: [URLQueryItem] = [], felt: String = "*") async throws -> [T] {
        let data = try await rest("GET", table, query: [URLQueryItem(name: "select", value: felt)] + query)
        return try JSONDecoder().decode([T].self, from: data)
    }

    /// Henter ALLE radene, side for side (Tor 4.12.2026: «laster for lite»). Supabase gir høyst 1000 rader
    /// per kall og kutter resten uten å si fra. tasks vokser med ~25 rader om dagen og passerer 1000 i slutten
    /// av desember – da ville appen stille begynt å miste oppgaver.
    func selectAlle<T: Decodable>(_ table: String, _ query: [URLQueryItem] = [], side: Int = 500, felt: String = "*") async throws -> [T] {
        var alle: [T] = []
        var fra = 0
        while true {
            let q = query + [URLQueryItem(name: "order", value: "id.asc"),
                             URLQueryItem(name: "limit", value: String(side)),
                             URLQueryItem(name: "offset", value: String(fra))]
            let bit: [T] = try await select(table, q, felt: felt)
            alle += bit
            if bit.count < side || fra > 50_000 { return alle }
            fra += side
        }
    }

    func update(_ table: String, id: String, _ fields: [String: Any], stamp: Bool = true) async throws {
        var f = fields
        if stamp { f["updated_at"] = ISO8601DateFormatter().string(from: Date()) }
        _ = try await rest("PATCH", table, query: [URLQueryItem(name: "id", value: "eq.\(id)")],
                           body: try JSONSerialization.data(withJSONObject: f), prefer: "return=minimal")
    }

    /// Sletter rader der `kolonne` er lik `verdi` (push-tokenet ved utlogging, gk-gjoreliste-1-16)
    func delete(_ table: String, hvor kolonne: String, er verdi: String) async throws {
        _ = try await rest("DELETE", table, query: [URLQueryItem(name: kolonne, value: "eq.\(verdi)")], prefer: "return=minimal")
    }

    func delete(_ table: String, id: String) async throws {
        _ = try await rest("DELETE", table, query: [URLQueryItem(name: "id", value: "eq.\(id)")], prefer: "return=minimal")
    }

    func insert(_ table: String, _ fields: [String: Any]) async throws {
        _ = try await rest("POST", table, body: try JSONSerialization.data(withJSONObject: fields), prefer: "return=minimal")
    }

    /// Setter inn, eller oppdaterer raden med samme primærnøkkel.
    func upsert(_ table: String, _ fields: [String: Any]) async throws {
        _ = try await rest("POST", table, body: try JSONSerialization.data(withJSONObject: fields),
                           prefer: "resolution=merge-duplicates,return=minimal")
    }

    // MARK: Filer i Storage (vedlegg på oppgaver, Tor 12.12.2026)

    /// Kaller Storage med innloggingen (fornyer den ved behov, som `rest`).
    private func storage(_ method: String, _ path: String, body: Data? = nil, type: String? = nil) async throws -> Data {
        guard let s = session, s.sperre == nil else { throw APIError.notLoggedIn }
        if s.expires_at - 60 < Date().timeIntervalSince1970 { try await refresh() }
        for attempt in 0..<2 {
            guard let token = session?.access_token else { throw APIError.notLoggedIn }
            var req = URLRequest(url: Config.url.appendingPathComponent("storage/v1/" + path))
            req.httpMethod = method
            req.timeoutInterval = 60
            req.setValue(Config.key, forHTTPHeaderField: "apikey")
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            if let type { req.setValue(type, forHTTPHeaderField: "Content-Type") }
            req.httpBody = body
            let (data, resp) = try await URLSession.shared.data(for: req)
            let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
            if code == 401 && attempt == 0 { try await refresh(); continue }
            guard (200..<300).contains(code) else {
                throw APIError.http(code, String(data: data, encoding: .utf8) ?? "")
            }
            return data
        }
        throw APIError.notLoggedIn
    }

    /// Laster opp en fil til den private bøtta (`sti` er stien inne i bøtta).
    func lastOpp(_ bucket: String, sti: String, data: Data, type: String) async throws {
        // Bilder krympes på enheten før opplasting (Tor 14.12.2026, ctx dok-komprimering): høyst 1600 px, JPEG
        let data = type == "image/jpeg" ? (Komprimering.bilde(data) ?? data) : data
        _ = try await storage("POST", "object/\(bucket)/\(sti)", body: data, type: type)
    }

    /// Henter en fil fra den private bøtta.
    func hentFil(_ bucket: String, sti: String) async throws -> Data {
        try await storage("GET", "object/authenticated/\(bucket)/\(sti)")
    }

    // MARK: Klokka (Apple Watch Smart Stack, 4.12.2026)

    private var klokkeJobb: Task<Void, Never>?

    /// Legger widget-øyeblikksbildet i tabellen `klokke`, så klokke-widgeten kan hente det selv.
    /// Venter litt, så mange endringer på rad blir ett kall.
    func lastOppKlokke(_ snap: Data) {
        guard isLoggedIn, let obj = try? JSONSerialization.jsonObject(with: snap) else { return }
        klokkeJobb?.cancel()
        klokkeJobb = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            if Task.isCancelled { return }
            try? await self?.upsert("klokke", ["app": "gjoreliste", "data": obj,
                                               "oppdatert": ISO8601DateFormatter().string(from: Date())])
        }
    }
}

/// Lagrer innloggingen i nøkkelringen på telefonen.
enum Keychain {
    private static let account = "gjoreliste-session"
    private static var base: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrAccount as String: account]
    }
    static func save(_ s: Session) {
        guard let data = try? JSONEncoder().encode(s) else { return }
        clear()
        var q = base
        q[kSecValueData as String] = data
        q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        SecItemAdd(q as CFDictionary, nil)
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

    // Flere kontoer lagres som én liste
    private static var listBase: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrAccount as String: "gjoreliste-sessions"]
    }
    static func saveAll(_ list: [Session]) {
        SecItemDelete(listBase as CFDictionary)
        guard !list.isEmpty, let data = try? JSONEncoder().encode(list) else { return }
        var q = listBase
        q[kSecValueData as String] = data
        q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        SecItemAdd(q as CFDictionary, nil)
    }
    static func loadAll() -> [Session] {
        var q = listBase
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let data = out as? Data else { return [] }
        return (try? JSONDecoder().decode([Session].self, from: data)) ?? []
    }
}
