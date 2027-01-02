import Foundation
import Felles
import Security

/// Supabase-prosjektet «gjoreliste». Nøkkelen er den offentlige (publishable) nøkkelen.
/// Budsjettdataene ligger i et privat skjema og nås bare gjennom funksjonen «budsjett»,
/// som sjekker at det er Tor som er logget inn.
enum Config {
    static let url = Supabase.url
    static let key = Supabase.nokkel
    static var funksjon: URL { url.appendingPathComponent("functions/v1/budsjett") }
}

/// Innloggingen (felles type i felles/Sources/Felles/Supabase.swift)
typealias Session = SupabaseOkt


enum APIError: LocalizedError {
    case http(Int, String)
    case notLoggedIn
    var errorDescription: String? {
        switch self {
        case .http(let kode, let msg):
            if let d = msg.data(using: .utf8),
               let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
               let f = j["feil"] as? String { return f }
            return "Uventet svar fra serveren (kode \(kode))."
        case .notLoggedIn: return "Du er ikke logget inn."
        }
    }
}

/// Kort norsk feiltekst til Tor: aldri rå systemtekst eller hele svaret fra banken (feiljakt 12.12.2026).
func norskFeil(_ e: Error) -> String {
    if let u = e as? URLError {
        switch u.code {
        case .notConnectedToInternet, .dataNotAllowed, .networkConnectionLost, .internationalRoamingOff:
            return "Ingen nettforbindelse. Prøv igjen når du har nett."
        case .timedOut:
            return "Serveren svarte ikke i tide. Prøv igjen."
        case .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed, .secureConnectionFailed:
            return "Fikk ikke kontakt med serveren. Prøv igjen litt senere."
        default:
            return "Nettfeil (kode \(u.code.rawValue)). Prøv igjen."
        }
    }
    if let s = e as? SupabaseFeil, case .http(let kode, _) = s {
        return kode == 400 || kode == 401 ? "Feil e-post eller passord." : "Innloggingen feilet (kode \(kode)). Prøv igjen."
    }
    if let a = e as? APIError, case .http(let kode, _) = a {
        let tekst = e.localizedDescription
        if tekst.range(of: #"^Enable Banking \d{3}"#, options: .regularExpression) != nil {
            return "Banken svarte med en feil. Prøv igjen senere, eller koble til banken på nytt."
        }
        // 500 er en uventet feil i tjenesten (rå databasetekst); de andre kodene har en norsk melding fra tjenesten.
        if kode == 500 { return "Feil på serveren. Prøv igjen litt senere." }
        return tekst
    }
    if e is DecodingError { return "Uventet svar fra serveren. Prøv igjen." }
    return e.localizedDescription
}

/// Snakker med Supabase Auth og budsjett-funksjonen over HTTPS. Ingen eksterne pakker.
final class API {
    static let shared = API()
    private(set) var session: Session? {
        didSet { if let s = session { Keychain.save(s) } else { Keychain.clear() } }
    }
    init() { session = Keychain.load() }
    /// En økt som venter på koden, eller som serveren ikke godtar lenger, er husket, men ikke innlogget (29.12.2026)
    var isLoggedIn: Bool { session != nil && session?.sperre == nil }
    /// Kontoen er kjent, men koden fra Proton mangler: innloggingen viser kodefeltet med en gang
    var venterPaKode: HalvInnlogging? { session?.halv }

    /// Svarer nil når innloggingen er ferdig. Ellers mangler koden, og ingenting er lagret ennå: `taInn` tar økta etterpå.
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

    /// Fornyingen som pågår. To kall samtidig deler den, så innloggingen ikke fornyes to ganger med samme nøkkel
    /// (det andre kallet fikk før «Feil e-post eller passord» midt i bruk, gk-budsjett-16).
    private var fornyer: Task<Void, Error>?
    private let laas = NSLock()

    private func refresh() async throws {
        let jobb: Task<Void, Error> = laas.withLock {
            if let f = fornyer { return f }
            let f = Task { [weak self] in
                guard let self else { return }
                defer { self.laas.withLock { self.fornyer = nil } }
                guard let s = self.session, s.sperre == nil else { throw APIError.notLoggedIn }
                do {
                    let ny = try await Supabase.forny(s)
                    // Aldri over en innlogging Tor har gjort imens
                    if self.session?.refresh_token == s.refresh_token { self.session = ny }
                } catch let feil as SupabaseFeil where feil.erUtlopt {
                    if self.session?.refresh_token == s.refresh_token { self.session = nil }
                }
                // Utløpt, eller kontoen har fått tofaktor og økta mangler koden
                if !self.isLoggedIn { throw APIError.notLoggedIn }
            }
            fornyer = f
            return f
        }
        try await jobb.value
    }


    /// Kaller en handling i budsjett-funksjonen, f.eks. «oversikt» eller «fordel».
    /// Satt når siste svar kom fra lageret på telefonen (uten nett): tidspunktet dataene ble hentet
    @MainActor static var frakobletData: Date?

    @discardableResult
    func kall(_ handling: String, _ body: [String: Any] = [:]) async throws -> Data {
        guard Mellomlager.lese.contains(handling) else { return try await kallNett(handling, body) }
        do {
            let data = try await kallNett(handling, body)
            Mellomlager.lagre(data, handling, body)
            await MainActor.run { API.frakobletData = nil }
            return data
        } catch let e as URLError where e.code != .cancelled {
            // Uten nett: bruk det som sist ble hentet
            if let lagret = Mellomlager.hent(handling, body) {
                await MainActor.run { API.frakobletData = lagret.tid }
                return lagret.data
            }
            if handling == "transaksjoner", let liste = Mellomlager.filtrer(body),
               let data = try? JSONEncoder().encode(["transaksjoner": liste]) {
                await MainActor.run { API.frakobletData = Date.distantPast }
                return data
            }
            throw e
        }
    }

    /// Handlinger som snakker med banken og kan ta lang tid
    static let langsomme: Set<String> = ["fordel_smart", "fordel_ki", "flytt_forslag", "eksport", "faktura_les", "synk", "koble", "oppdater_kontoer", "registrer_kontoer"]

    /// Gyldig tilgangsnøkkel, fornyet ved behov – brukes av feilloggen (app_feil.fra_eier, 21.12.2026)
    func token() async throws -> String {
        guard let s = session, s.sperre == nil else { throw APIError.notLoggedIn }
        if s.expires_at - 60 < Date().timeIntervalSince1970 { try await refresh() }
        guard isLoggedIn, let t = session?.access_token else { throw APIError.notLoggedIn }
        return t
    }

    private func kallNett(_ handling: String, _ body: [String: Any]) async throws -> Data {
        // Tallene er flyttet til PC-en (skisse A, Tor 1.1.2027)
        if try await PCBudsjett.shared.viaPC() {
            let kropp = try JSONSerialization.data(withJSONObject: body.merging(["handling": handling]) { _, ny in ny })
            return try await PCBudsjett.shared.kall(kropp, langsom: API.langsomme.contains(handling))
        }
        guard let s = session, s.sperre == nil else { throw APIError.notLoggedIn }
        if s.expires_at - 60 < Date().timeIntervalSince1970 { try await refresh() }
        for attempt in 0..<2 {
            guard let token = session?.access_token else { throw APIError.notLoggedIn }
            var req = URLRequest(url: Config.funksjon.appendingPathComponent(handling))
            req.httpMethod = "POST"
            // Ca. 20 s på tog med svak dekning; bare bankhenting/-kobling får vente lenger (FEILJAKT.md).
            req.timeoutInterval = API.langsomme.contains(handling) ? 90 : 20
            req.setValue(Config.key, forHTTPHeaderField: "apikey")
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try JSONSerialization.data(withJSONObject: body)
            let (data, resp) = try await URLSession.shared.data(for: req)
            let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
            // 403 med en økt som ikke er bekreftet: kontoen kan ha fått tofaktor, og fornyingen svarer på det
            if code == 401 || (code == 403 && session?.bekreftet == false), attempt == 0 { try await refresh(); continue }
            guard (200..<300).contains(code) else {
                throw APIError.http(code, String(data: data, encoding: .utf8) ?? "")
            }
            return data
        }
        throw APIError.notLoggedIn
    }

    /// Det som sist ble hentet, lest rett fra maskinen (vises mens ferske tall hentes, Tor 23.12)
    func lagret<T: Decodable>(_ type: T.Type, _ handling: String, _ body: [String: Any]) -> T? {
        Mellomlager.hent(handling, body).flatMap { try? JSONDecoder().decode(T.self, from: $0.data) }
    }

    func lagredeTransaksjoner(_ filter: [String: Any]) -> [Transaksjon]? {
        lagret(TransaksjonListe.self, "transaksjoner", filter)?.transaksjoner ?? Mellomlager.filtrer(filter)
    }

    func hent<T: Decodable>(_ type: T.Type, _ handling: String, _ body: [String: Any] = [:]) async throws -> T {
        let data = try await kall(handling, body)
        return try JSONDecoder().decode(T.self, from: data)
    }
}

/// Gjør en valgfri verdi om til noe JSON tåler (nil blir null).
func jsonVerdi<T>(_ v: T?) -> Any {
    if let v { return v }
    return NSNull()
}

/// Lagrer innloggingen i nøkkelringen på telefonen.
enum Keychain {
    private static let account = "budsjett-session"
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
}
