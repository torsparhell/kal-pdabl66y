import Foundation
import Security

/// Innlogging i Supabase-prosjektet «gjoreliste» (oqdjxiokzjepznvhbvkn), felles for alle appene (3.12.2026).
/// Nøkkelen er den offentlige (publishable) nøkkelen – dataene er beskyttet av innlogging og radtilgang (RLS).
/// Hver app lagrer fortsatt innloggingen i sin egen nøkkelring, så ingen blir logget ut av omleggingen.
public enum Supabase {
    public static let url = URL(string: "https://oqdjxiokzjepznvhbvkn.supabase.co")!
    public static let nokkel = ""

    /// Logg inn med e-post og passord (Gjøreliste-kontoen)
    public static func loggInn(epost: String, passord: String) async throws -> SupabaseOkt {
        let r = try await token(grant: "password", body: ["email": epost, "password": passord])
        return SupabaseOkt(access_token: r.access_token, refresh_token: r.refresh_token,
                           expires_at: Date().timeIntervalSince1970 + (r.expires_in ?? 3600),
                           email: r.user?.email ?? epost)
    }

    /// Ny tilgangsnøkkel. Kaster `SupabaseFeil` med `erUtlopt` når innloggingen ikke gjelder lenger.
    public static func forny(_ okt: SupabaseOkt) async throws -> SupabaseOkt {
        let r = try await token(grant: "refresh_token", body: ["refresh_token": okt.refresh_token])
        return SupabaseOkt(access_token: r.access_token, refresh_token: r.refresh_token,
                           expires_at: Date().timeIntervalSince1970 + (r.expires_in ?? 3600),
                           email: r.user?.email ?? okt.email)
    }

    /// E-postadressen kontoen faktisk har i Supabase (nil uten nett)
    public static func epost(tilgang: String) async -> String? {
        var req = URLRequest(url: url.appendingPathComponent("auth/v1/user"))
        req.timeoutInterval = 20
        req.setValue(nokkel, forHTTPHeaderField: "apikey")
        req.setValue("Bearer \(tilgang)", forHTTPHeaderField: "Authorization")
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              (resp as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return (try? JSONDecoder().decode(Bruker.self, from: data))?.email
    }

    private struct Svar: Decodable {
        let access_token: String
        let refresh_token: String
        let expires_in: Double?
        let user: Bruker?
    }
    private struct Bruker: Decodable { let email: String? }

    private static func token(grant: String, body: [String: String]) async throws -> Svar {
        var comps = URLComponents(url: url.appendingPathComponent("auth/v1/token"), resolvingAgainstBaseURL: false)!
        comps.queryItems = [URLQueryItem(name: "grant_type", value: grant)]
        var req = URLRequest(url: comps.url!)
        req.httpMethod = "POST"
        req.timeoutInterval = 20
        req.setValue(nokkel, forHTTPHeaderField: "apikey")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, resp) = try await URLSession.shared.data(for: req)
        let kode = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(kode) else {
            throw SupabaseFeil.http(kode, String(data: data, encoding: .utf8) ?? "")
        }
        return try JSONDecoder().decode(Svar.self, from: data)
    }
}

/// En innlogging. Feltnavnene er de samme som appene alltid har lagret, så lagrede innlogginger leses som før.
public struct SupabaseOkt: Codable, Sendable, Equatable {
    public var access_token: String
    public var refresh_token: String
    public var expires_at: Double
    public var email: String?

    public init(access_token: String, refresh_token: String, expires_at: Double, email: String?) {
        self.access_token = access_token
        self.refresh_token = refresh_token
        self.expires_at = expires_at
        self.email = email
    }

    /// Går ut innen et minutt
    public var gaarUtSnart: Bool { expires_at - 60 < Date().timeIntervalSince1970 }
}

public enum SupabaseFeil: LocalizedError {
    case http(Int, String)

    /// Feil passord, eller innloggingen er utløpt/trukket tilbake
    public var erUtlopt: Bool {
        if case .http(let kode, _) = self { return kode == 400 || kode == 401 }
        return false
    }

    public var errorDescription: String? {
        switch self {
        case .http(let kode, let tekst):
            if let d = tekst.data(using: .utf8),
               let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any] {
                for felt in ["msg", "message", "error_description"] {
                    if let m = j[felt] as? String { return m }
                }
            }
            return "Feil \(kode): " + String(tekst.prefix(200))
        }
    }
}

/// Én lagret innlogging i appens nøkkelring, med fornying ved behov (som Brev og Almanakk har brukt).
/// Hver app beholder sin egen oppføring (tjeneste + konto), så ingen blir logget ut.
public struct LagretInnlogging: Sendable {
    public let tjeneste: String
    public let konto: String

    public init(tjeneste: String, konto: String) {
        self.tjeneste = tjeneste
        self.konto = konto
    }

    public struct Feil: LocalizedError {
        public let errorDescription: String?
    }

    private var base: [String: Any] {
        var q: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                kSecAttrService as String: tjeneste,
                                kSecAttrAccount as String: konto]
        #if os(macOS)
        q[kSecUseDataProtectionKeychain as String] = true
        #endif
        return q
    }

    public func les() -> SupabaseOkt? {
        let arg = ProcessInfo.processInfo.arguments
        if arg.contains("-skjermbilde") {
            return arg.contains("logginn") ? nil : SupabaseOkt(access_token: "test", refresh_token: "test", expires_at: Date().timeIntervalSince1970 + 86_400, email: "ola@example.com")
        }
        var q = base
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var ut: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &ut) == errSecSuccess, let d = ut as? Data else { return nil }
        return try? JSONDecoder().decode(SupabaseOkt.self, from: d)
    }

    public func lagre(_ o: SupabaseOkt?) {
        if ProcessInfo.processInfo.arguments.contains("-skjermbilde") { return }
        guard let o, let d = try? JSONEncoder().encode(o) else { SecItemDelete(base as CFDictionary); return }
        // Oppdater på stedet i stedet for slett-og-legg-inn: feilet innleggingen før, var innloggingen borte (gjennomgang 21.12.2026)
        var status = SecItemUpdate(base as CFDictionary, [kSecValueData as String: d] as CFDictionary)
        if status == errSecItemNotFound {
            var q = base
            q[kSecValueData as String] = d
            q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            status = SecItemAdd(q as CFDictionary, nil)
        }
        // Ingen Feillogg her: Jobb bruker denne fila uten Feillogg (personvernløftet – ingenting sendes til serveren)
        if status != errSecSuccess { print("Nøkkelring: kunne ikke lagre innloggingen (\(tjeneste)), OSStatus \(status)") }
    }

    public var innloggetSom: String? { les()?.email }

    public func loggInn(epost: String, passord: String) async throws {
        do {
            lagre(try await Supabase.loggInn(epost: epost.trimmingCharacters(in: .whitespaces).lowercased(), passord: passord))
        } catch let f as SupabaseFeil {
            if f.erUtlopt { throw Feil(errorDescription: "Feil e-post eller passord.") }
            // Serverens egen tekst er engelsk eller rå JSON: bare koden vises (designgjennomgang 22.12.2026)
            let kode: Int
            switch f { case .http(let k, _): kode = k }
            throw Feil(errorDescription: "Innloggingen feilet (feilkode \(kode)). Prøv igjen.")
        } catch let u as URLError {
            let ute: [URLError.Code] = [.notConnectedToInternet, .networkConnectionLost, .dataNotAllowed, .internationalRoamingOff]
            throw Feil(errorDescription: (ute.contains(u.code) ? "Ingen nettforbindelse. Prøv igjen når du er på nett."
                                          : "Fikk ikke kontakt med innloggingen. Prøv igjen.") + " (feilkode \(u.code.rawValue))")
        }
    }

    public func loggUt() { lagre(nil) }

    /// Gyldig tilgangsnøkkel, fornyet ved behov. nil = ikke logget inn.
    public func tilgang() async -> String? {
        guard var o = les() else { return nil }
        if o.gaarUtSnart {
            // Én fornying om gangen per innlogging: samtidige kall venter på den samme i stedet for å bruke den samme
            // fornyingsnøkkelen hver for seg (da fikk én 200 og de andre 400/409 – gjennomgang 21.12.2026)
            do { o = try await Fornyingsvakt.felles.forny(tjeneste + "/" + konto, o); lagre(o) }
            catch let f as SupabaseFeil where f.erUtlopt { lagre(nil); return nil }   // utløpt (400/401): logg inn på nytt
            catch { return o.access_token }   // uten nett eller Supabase nede et øyeblikk (429/5xx): behold innloggingen
            // (Gjennomgangen 7.12.2026: før logget en 502 under fornyingen Tor ut av Brev, Almanakk og Gjøreliste.)
        }
        return o.access_token
    }
}

/// Sørger for at bare én fornying av samme innlogging går om gangen (single-flight).
private actor Fornyingsvakt {
    static let felles = Fornyingsvakt()
    private var pagaar: [String: Task<SupabaseOkt, Error>] = [:]

    func forny(_ nokkel: String, _ okt: SupabaseOkt) async throws -> SupabaseOkt {
        if let t = pagaar[nokkel] { return try await t.value }
        let t = Task { try await Supabase.forny(okt) }
        pagaar[nokkel] = t
        defer { pagaar[nokkel] = nil }
        return try await t.value
    }
}
