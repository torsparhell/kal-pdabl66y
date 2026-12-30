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
    /// Kort norsk tekst til Tor. Serversvaret vises bare når det er en norsk melding fra våre egne
    /// Edge-funksjoner ({"feil": "…"}) og serveren avviste forespørselen; resten havner i loggen (feiljakt b28-03).
    var errorDescription: String? {
        switch self {
        case .http(let code, let msg):
            if code == 401 || code == 403 { return "Innloggingen gjelder ikke lenger. Logg inn på nytt." }
            // Våre egne Edge-funksjoner svarer med en kort norsk tekst i «feil»
            if let d = msg.data(using: .utf8),
               let j = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any],
               let f = j["feil"] as? String, !f.isEmpty, f.count <= 150 { return f }
            if code == 408 || code == 429 || code >= 500 { return "Tjenesten svarer ikke akkurat nå. Prøv igjen om litt." }
            return "Tjenesten avviste forespørselen (feil \(code))."
        case .notLoggedIn: return "Du er ikke logget inn."
        }
    }
}

/// Norsk, forståelig feiltekst i stedet for rå systemtekst (feiljakt b28-03, b29-12, b30-06).
/// Den tekniske teksten skrives bare til loggen.
enum Feiltekst {
    /// Teksten lagres også i `app_feil` (felles Feillogg, 17.12.2026), så Claude finner den igjen – ikke avbrudd og manglende nett.
    static func norsk(_ e: Error, fil: String = #fileID, funksjon: String = #function) -> String {
        let tekst = lagTekst(e)
        let nett = (e as? URLError).map { [.cancelled, .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed, .internationalRoamingOff].contains($0.code) } ?? false
        if !nett { Feillogg.logg("\((fil as NSString).lastPathComponent) \(funksjon)", tekst, feil: e) }
        return tekst
    }

    /// Samme norske tekst uten å logge (feilbanneret logger selv, med tjeneste og feilkode).
    static func tekst(_ e: Error) -> String { lagTekst(e) }

    private static func lagTekst(_ e: Error) -> String {
        if let u = e as? URLError {
            switch u.code {
            case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed, .internationalRoamingOff:
                return "Ingen nett. Prøv igjen når du har dekning."
            case .timedOut: return "Tjenesten svarte ikke i tide. Prøv igjen."
            case .cancelled: return "Avbrutt."
            case .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed, .secureConnectionFailed:
                return "Fikk ikke kontakt med tjenesten. Er du på et nett med innloggingsside?"
            default: return "Nettfeil. Prøv igjen."
            }
        }
        if e is APIError || e is TaleFeil { return e.localizedDescription }
        print("Møter-feil:", e)
        if e is DecodingError { return "Svaret fra tjenesten kunne ikke leses. Prøv igjen, eller oppdater appen." }
        if (e as NSError).domain == NSCocoaErrorDomain { return "Fikk ikke lest eller lagret på enheten." }
        return e.localizedDescription
    }
}

/// Serveren svarte, men endringen er ikke lagret. Den blir liggende i køen.
struct IkkeLagret: LocalizedError { var errorDescription: String? { "Endringen er ikke lagret på serveren ennå." } }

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
            Keychain.saveAll(sessions)
            UserDefaults.standard.set(session?.email, forKey: "activeEmail")
        }
    }
    init() {
        sessions = Keychain.loadAll()
        if sessions.isEmpty, let old = Keychain.load() { sessions = [old]; Keychain.clear(); Keychain.saveAll(sessions) }
        let active = UserDefaults.standard.string(forKey: "activeEmail")
        session = sessions.first { $0.email == active } ?? sessions.first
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

    /// Lagrer svaret på en fornying – aldri over en innlogging Tor har gjort imens, og på riktig konto hvis den er byttet.
    private func oppdater(_ gammel: Session, _ ny: Session) {
        if session?.refresh_token == gammel.refresh_token { replaceActive(ny); return }
        guard let i = sessions.firstIndex(where: { $0.refresh_token == gammel.refresh_token }) else { return }
        sessions[i] = ny
        Keychain.saveAll(sessions)
    }

    /// Innloggingen gjelder ikke lenger, eller koden mangler: vis innloggingen, men husk kontoen. Møtene og køen beholdes.
    private func meldUtlogget() async {
        await MainActor.run { NotificationCenter.default.post(name: .loggetUt, object: nil) }
    }
    private func sperr(_ s: Session) {
        var n = s
        n.sperre = .utlopt
        oppdater(s, n)
    }

    /// Er det sikkert at svarene gjelder Tor? Ser databasen tom ut, kan det være fordi økta ikke er bekreftet med kode.
    /// Kaster `notLoggedIn` når koden mangler, og nettfeilen når det ikke kan avgjøres – da skal ingenting overskrives.
    func sikreBekreftet() async throws {
        let t = try await token()
        guard let s = session, !s.bekreftet, let f = try await Supabase.bekreftetFaktor(tilgang: t) else { return }
        var n = s
        n.sperre = .kode(faktor: f)
        oppdater(s, n)
        guard !isLoggedIn else { return }
        await meldUtlogget()
        throw APIError.notLoggedIn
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

    /// Bare én fornying om gangen (gk-mote-1-15): rest(), raw() og Live ba om ny nøkkel samtidig ved oppstart,
    /// og det andre forsøket kunne bli avvist og logge Tor ut. De andre venter nå på den samme fornyingen.
    private var fornyer: Task<Void, Error>?
    private let fornyLas = NSLock()

    private func refresh() async throws {
        let (oppgave, ny): (Task<Void, Error>, Bool) = fornyLas.withLock {
            if let t = fornyer { return (t, false) }
            let t = Task { try await self.fornyEn() }
            fornyer = t
            return (t, true)
        }
        defer { if ny { fornyLas.withLock { fornyer = nil } } }
        try await oppgave.value
    }

    private func fornyEn() async throws {
        guard let s = session, s.sperre == nil else { throw APIError.notLoggedIn }
        do {
            oppdater(s, try await Supabase.forny(s))
        } catch let feil as SupabaseFeil where feil.erUtlopt {
            sperr(s)
        }
        guard !isLoggedIn else { return }
        // Vis innloggingsskjermen – før svarte appen bare «Du er ikke logget inn» på alt til den ble startet på nytt
        await meldUtlogget()
        throw APIError.notLoggedIn
    }


    func rest(_ method: String, _ path: String, query: [URLQueryItem] = [],
                      body: Data? = nil, prefer: String? = nil) async throws -> Data {
        guard let s = session, s.sperre == nil else { throw APIError.notLoggedIn }
        if s.expires_at - 60 < Date().timeIntervalSince1970 { try await refresh() }
        for attempt in 0..<2 {
            guard let token = session?.access_token else { throw APIError.notLoggedIn }
            var comps = URLComponents(url: Config.url.appendingPathComponent("rest/v1/" + path), resolvingAgainstBaseURL: false)!
            if !query.isEmpty { comps.queryItems = query }
            var req = URLRequest(url: comps.url!)
            req.httpMethod = method
            req.timeoutInterval = 20   // feiljakt b28-07: 15–20 s for vanlige kall (KI-kall går via raw med egen grense)
            req.setValue(Config.key, forHTTPHeaderField: "apikey")
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            if let prefer { req.setValue(prefer, forHTTPHeaderField: "Prefer") }
            req.httpBody = body
            let (data, resp) = try await URLSession.shared.data(for: req)
            let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
            if code == 401 && attempt == 0 { try await refresh(); continue }
            // Databasen sier fortsatt nei etter fornying: be om innlogging. Møtene og køen blir liggende.
            if code == 401, SupabaseFeil.maaLoggeInn(data), let s = session, s.access_token == token {
                sperr(s)
                await meldUtlogget()
                throw APIError.notLoggedIn
            }
            guard (200..<300).contains(code) else {
                let melding = String(data: data, encoding: .utf8) ?? ""
                print("Møter API \(code):", melding.prefix(500))
                throw APIError.http(code, melding)
            }
            return data
        }
        throw APIError.notLoggedIn
    }

    /// Kall utenfor PostgREST (Edge-funksjoner og Storage) med Tors innlogging.
    func raw(_ path: String, method: String = "POST", body: Data? = nil,
             contentType: String = "application/json", timeout: TimeInterval = 120, query: [URLQueryItem] = []) async throws -> Data {
        guard let s = session, s.sperre == nil else { throw APIError.notLoggedIn }
        if s.expires_at - 60 < Date().timeIntervalSince1970 { try await refresh() }
        for attempt in 0..<2 {
            guard let token = session?.access_token else { throw APIError.notLoggedIn }
            var url = Config.url.appendingPathComponent(path)
            if !query.isEmpty { url.append(queryItems: query) }
            var req = URLRequest(url: url)
            req.cachePolicy = .reloadIgnoringLocalCacheData   // en fil som er markert på en annen enhet, har samme adresse
            req.httpMethod = method
            req.timeoutInterval = timeout
            req.setValue(Config.key, forHTTPHeaderField: "apikey")
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            req.setValue(contentType, forHTTPHeaderField: "Content-Type")
            req.httpBody = body
            let (data, resp) = try await URLSession.shared.data(for: req)
            let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
            // 403 med en økt som ikke er bekreftet: kontoen kan ha fått tofaktor, og fornyingen svarer på det
            if code == 401 || (code == 403 && session?.bekreftet == false), attempt == 0 { try await refresh(); continue }
            guard (200..<300).contains(code) else {
                let melding = String(data: data, encoding: .utf8) ?? ""
                print("Møter API \(code):", melding.prefix(500))
                throw APIError.http(code, melding)
            }
            return data
        }
        throw APIError.notLoggedIn
    }

    /// Henter i sider på 1000, så ingenting forsvinner stille når tabellen passerer 1000 rader (feiljakt b28-07).
    /// `kolonner`: hvilke kolonner som hentes (standard alle). Politikk henter lista uten hele artikkelteksten.
    func select<T: Decodable>(_ table: String, _ query: [URLQueryItem] = [], kolonner: String = "*") async throws -> [T] {
        let base = [URLQueryItem(name: "select", value: kolonner)] + query
        if query.contains(where: { $0.name == "limit" }) {
            return try JSONDecoder().decode([T].self, from: try await rest("GET", table, query: base))
        }
        let side = 1000
        var alle: [T] = []
        // Sidene trenger fast rekkefølge, ellers kan rader komme to ganger eller mangle (feiljakt 2026-12-13-mote-sider-order).
        // id til slutt gjør rekkefølgen entydig også når order er satt på en kolonne med like verdier.
        var sider = base
        if let i = sider.firstIndex(where: { $0.name == "order" }) {
            if let v = sider[i].value, !v.split(separator: ",").contains(where: { $0.hasPrefix("id.") || $0 == "id" }) {
                sider[i] = URLQueryItem(name: "order", value: v + ",id.asc")
            }
        } else {
            sider.append(URLQueryItem(name: "order", value: "id.asc"))
        }
        while true {
            let data = try await rest("GET", table, query: sider + [URLQueryItem(name: "limit", value: String(side)),
                                                                   URLQueryItem(name: "offset", value: String(alle.count))])
            let del = try JSONDecoder().decode([T].self, from: data)
            alle += del
            if del.count < side { return alle }
        }
    }

    func update(_ table: String, id: String, _ fields: [String: Any], stamp: Bool = true) async throws {
        var f = fields
        if stamp { f["updated_at"] = ISO8601DateFormatter().string(from: Date()) }
        _ = try await rest("PATCH", table, query: [URLQueryItem(name: "id", value: "eq.\(id)")],
                           body: try JSONSerialization.data(withJSONObject: f), prefer: "return=minimal")
    }

    /// Lagrer et fritekstfelt flettet med det som står på serveren (mote_flett_tekst, 26.12.2026): `basis` er teksten
    /// enheten bygde på. Gir teksten som står i databasen etterpå. nil: INGENTING er lagret (raden er borte, eller økta ser den
    /// ikke) – sjekk med `radenErBorte` før endringen slippes.
    func flett(_ tabell: String, id: String, felt: String, basis: String, ny: String) async throws -> String? {
        let body = try JSONSerialization.data(withJSONObject: ["p_tabell": tabell, "p_id": id, "p_felt": felt, "p_basis": basis, "p_ny": ny])
        let d = try await rest("POST", "rpc/mote_flett_tekst", body: body)
        if let svar = try? JSONDecoder().decode(String.self, from: d) { return svar }
        // `null` er databasens «fant ikke raden». Et annet svar med 200 er lagret, men uten tekst å vise: da gjelder det som ble sendt.
        return String(decoding: d, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines) == "null" ? nil : ny
    }

    /// Er raden virkelig slettet, eller er det økta som ikke får se den? Bare en bekreftet innlogging som ikke finner
    /// raden, men ser andre rader i tabellen, er et sikkert ja (29.12.2026).
    func radenErBorte(_ tabell: String, kolonne: String = "id", id: String) async throws -> Bool {
        try await sikreBekreftet()
        let hent = [URLQueryItem(name: "select", value: kolonne), URLQueryItem(name: "limit", value: "1")]
        func finnes(_ query: [URLQueryItem]) async throws -> Bool {
            let d = try await rest("GET", tabell, query: query)
            guard let rader = try JSONSerialization.jsonObject(with: d) as? [Any] else { throw IkkeLagret() }
            return !rader.isEmpty
        }
        if try await finnes(hent + [URLQueryItem(name: kolonne, value: "eq.\(id)")]) { return false }
        return try await finnes(hent)
    }

    func delete(_ table: String, id: String) async throws {
        _ = try await rest("DELETE", table, query: [URLQueryItem(name: "id", value: "eq.\(id)")], prefer: "return=minimal")
    }

    func insert(_ table: String, _ fields: [String: Any]) async throws {
        _ = try await rest("POST", table, body: try JSONSerialization.data(withJSONObject: fields), prefer: "return=minimal")
    }

    /// Som insert, men en rad med samme id som alt finnes hoppes over – et nytt forsøk etter et nettglipp lager ikke en kopi
    func insertEnGang(_ table: String, _ fields: [String: Any]) async throws {
        _ = try await rest("POST", table, body: try JSONSerialization.data(withJSONObject: fields),
                           prefer: "return=minimal,resolution=ignore-duplicates")
    }
}

/// Lagrer innloggingen i nøkkelringen på telefonen.
enum Keychain {
    private static let account = "mote-session"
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
        [kSecClass as String: kSecClassGenericPassword, kSecAttrAccount as String: "mote-sessions"]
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
