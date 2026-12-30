import Foundation
import Security

/// Innlogging i Supabase-prosjektet «gjoreliste» (oqdjxiokzjepznvhbvkn), felles for alle appene (3.12.2026).
/// Nøkkelen er den offentlige (publishable) nøkkelen – dataene er beskyttet av innlogging og radtilgang (RLS).
/// Hver app lagrer fortsatt innloggingen i sin egen nøkkelring, så ingen blir logget ut av omleggingen.
public enum Supabase {
    public static let url = URL(string: "https://oqdjxiokzjepznvhbvkn.supabase.co")!
    public static let nokkel = "sb_publishable_PxQBW9-6M1Xm3YKiSWI6ow_1XNsT0YH"

    /// Logg inn med e-post og passord (Gjøreliste-kontoen). Svaret kan være en HALVFERDIG innlogging når kontoen har
    /// tofaktor: appene bruker `startInnlogging`, som sjekker det. (Elisabeths innlogging på veggen i Hjem bruker denne.)
    public static func loggInn(epost: String, passord: String) async throws -> SupabaseOkt {
        lagOkt(try await token(grant: "password", body: ["email": epost, "password": passord]), epost: epost)
    }

    /// Ny tilgangsnøkkel. Kaster `SupabaseFeil` med `erUtlopt` når innloggingen ikke gjelder lenger.
    /// Har kontoen fått tofaktor og økta ikke er bekreftet, er `sperre` satt: økta lagres, men brukes ikke før koden er skrevet.
    public static func forny(_ okt: SupabaseOkt) async throws -> SupabaseOkt {
        let r = try await token(grant: "refresh_token", body: ["refresh_token": okt.refresh_token])
        var ny = lagOkt(r, epost: okt.email)
        if !ny.bekreftet, let f = r.user?.bekreftetTotp { ny.sperre = .kode(faktor: f) }
        return ny
    }

    private static func lagOkt(_ r: Svar, epost: String?) -> SupabaseOkt {
        SupabaseOkt(access_token: r.access_token, refresh_token: r.refresh_token,
                    expires_at: Date().timeIntervalSince1970 + (r.expires_in ?? 3600),
                    email: r.user?.email ?? epost)
    }

    // MARK: Tofaktor (kode fra Proton Authenticator, 29.12.2026)

    /// Første steg: e-post og passord. Har kontoen en bekreftet faktor, er innloggingen halvferdig og skal ikke lagres,
    /// bytte konto eller starte synk før `bekreft` har svart.
    public static func startInnlogging(epost: String, passord: String) async throws -> Innloggingssvar {
        let okt = try await loggInn(epost: epost, passord: passord)
        guard !okt.bekreftet, let f = try await bekreftetFaktor(tilgang: okt.access_token) else { return .ferdig(okt) }
        return .trengerKode(HalvInnlogging(okt: okt, faktor: f))
    }

    /// Andre steg: koden. Gir en ny, bekreftet økt. Brukes også når tofaktor slås på første gang.
    public static func bekreft(_ halv: HalvInnlogging, kode: String) async throws -> SupabaseOkt {
        struct Utfordring: Decodable { let id: String }
        let sti = "factors/" + halv.faktor
        let u = try JSONDecoder().decode(Utfordring.self, from: await auth("POST", sti + "/challenge", tilgang: halv.okt.access_token, body: [:]))
        let d = try await auth("POST", sti + "/verify", tilgang: halv.okt.access_token, body: ["challenge_id": u.id, "code": kode])
        return lagOkt(try JSONDecoder().decode(Svar.self, from: d), epost: halv.okt.email)
    }

    /// Den bekreftede TOTP-faktoren til kontoen (nil = tofaktor er ikke på)
    public static func bekreftetFaktor(tilgang: String) async throws -> String? {
        try await bruker(tilgang: tilgang).bekreftetTotp
    }

    /// Navnet på faktoren i Supabase. Bare en uferdig faktor med dette navnet ryddes bort.
    static let faktornavn = "Tors apper"

    /// Starter oppsettet av tofaktor. Nøkkelen vises bare på skjermen: den lagres og logges aldri.
    public static func startOppsett(tilgang: String) async throws -> TotpOppsett {
        // Et oppsett som ble avbrutt, ligger igjen med samme navn og stopper et nytt. En bekreftet faktor røres aldri.
        for f in try await bruker(tilgang: tilgang).factors ?? [] where f.status == "unverified" && f.factor_type == "totp" && f.friendly_name == faktornavn {
            _ = try await auth("DELETE", "factors/" + f.id, tilgang: tilgang)
        }
        struct Ny: Decodable { struct Totp: Decodable { let secret: String; let uri: String }; let id: String; let totp: Totp }
        let d = try await auth("POST", "factors", tilgang: tilgang,
                               body: ["factor_type": "totp", "friendly_name": faktornavn, "issuer": "Tors apper"])
        let n = try JSONDecoder().decode(Ny.self, from: d)
        return TotpOppsett(faktor: n.id, nokkel: n.totp.secret, adresse: n.totp.uri)
    }

    // MARK: Passkey (29.12.2026)

    /// Nettstedet passkeyen hører til (relying party). Må stå i apple-app-site-association og i appens entitlements.
    public static let passkeySted = "torsparhell.github.io"

    public static func startPasskeyInnlogging() async throws -> PasskeyUtfordring {
        try PasskeyUtfordring(svar: await auth("POST", "passkeys/authentication/options", body: ["gotrue_meta_security": [String: String]()]))
    }

    /// `svar`: feltene fra systemet, rå. En passkey er bekreftet i seg selv, så det spørres aldri om kode etterpå.
    public static func fullforPasskeyInnlogging(_ utfordring: String, id: Data, klientdata: Data, autentisering: Data,
                                                signatur: Data, bruker: Data) async throws -> SupabaseOkt {
        let d = try await auth("POST", "passkeys/authentication/verify", body: [
            "challenge_id": utfordring,
            "credential": passkey(id, ["clientDataJSON": Base64Url.kode(klientdata), "authenticatorData": Base64Url.kode(autentisering),
                                       "signature": Base64Url.kode(signatur), "userHandle": Base64Url.kode(bruker)]),
        ])
        return lagOkt(try JSONDecoder().decode(Svar.self, from: d), epost: nil)
    }

    public static func startPasskeyOppsett(tilgang: String) async throws -> PasskeyUtfordring {
        try PasskeyUtfordring(svar: await auth("POST", "passkeys/registration/options", tilgang: tilgang, body: [:]))
    }

    public static func fullforPasskeyOppsett(_ utfordring: String, tilgang: String, id: Data, klientdata: Data, attestering: Data) async throws {
        _ = try await auth("POST", "passkeys/registration/verify", tilgang: tilgang, body: [
            "challenge_id": utfordring,
            "credential": passkey(id, ["clientDataJSON": Base64Url.kode(klientdata), "attestationObject": Base64Url.kode(attestering)]),
        ])
    }

    /// Hvor mange passkeyer kontoen har
    public static func antallPasskeyer(tilgang: String) async throws -> Int {
        struct Rad: Decodable { let id: String }
        return try JSONDecoder().decode([Rad].self, from: await auth("GET", "passkeys", tilgang: tilgang)).count
    }

    private static func passkey(_ id: Data, _ response: [String: String]) -> [String: Any] {
        let i = Base64Url.kode(id)
        return ["id": i, "rawId": i, "type": "public-key", "response": response, "clientExtensionResults": [String: String]()]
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
    private struct Bruker: Decodable {
        struct Faktor: Decodable { let id: String; let status: String; let factor_type: String; let friendly_name: String? }
        let email: String?
        let factors: [Faktor]?
        var bekreftetTotp: String? { factors?.first { $0.status == "verified" && $0.factor_type == "totp" }?.id }
    }

    private static func bruker(tilgang: String) async throws -> Bruker {
        try JSONDecoder().decode(Bruker.self, from: await auth("GET", "user", tilgang: tilgang))
    }

    /// Ett kall til innloggingstjenesten. Kaster `SupabaseFeil` ved alt annet enn 2xx.
    private static func auth(_ metode: String, _ sti: String, tilgang: String? = nil, body: [String: Any]? = nil) async throws -> Data {
        var req = URLRequest(url: url.appendingPathComponent("auth/v1/" + sti))
        req.httpMethod = metode
        req.timeoutInterval = 20
        req.setValue(nokkel, forHTTPHeaderField: "apikey")
        if let tilgang { req.setValue("Bearer \(tilgang)", forHTTPHeaderField: "Authorization") }
        if let body {
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        let (data, resp) = try await URLSession.shared.data(for: req)
        let kode = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(kode) else { throw SupabaseFeil.http(kode, String(data: data, encoding: .utf8) ?? "") }
        return data
    }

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
    /// Satt når økta ligger lagret, men ikke kan brukes før Tor har logget inn igjen eller skrevet koden (29.12.2026).
    /// Kontoen blir husket, så køen med usendte endringer beholdes. nil i alle innlogginger lagret før.
    public var sperre: OktSperre?

    public init(access_token: String, refresh_token: String, expires_at: Double, email: String?, sperre: OktSperre? = nil) {
        self.access_token = access_token
        self.refresh_token = refresh_token
        self.expires_at = expires_at
        self.email = email
        self.sperre = sperre
    }

    /// Innholdet i tilgangsnøkkelen (JWT). Bare til å lese, ikke kontrollert.
    private var innhold: [String: Any] {
        let deler = access_token.split(separator: ".", omittingEmptySubsequences: false)
        guard deler.count == 3, let d = Base64Url.les(String(deler[1])) else { return [:] }
        return (try? JSONSerialization.jsonObject(with: d) as? [String: Any]) ?? [:]
    }
    /// Bekreftet med kode (aal2). Trengs for å legge til en passkey.
    public var medKode: Bool { innhold["aal"] as? String == "aal2" }
    /// Bekreftet med kode eller passkey
    public var bekreftet: Bool {
        let i = innhold
        if i["aal"] as? String == "aal2" { return true }
        return (i["amr"] as? [[String: Any]] ?? []).contains { $0["method"] as? String == "passkey" }
    }
    /// Det som mangler når økta er lagret, men venter på koden
    public var halv: HalvInnlogging? {
        if case .kode(let f) = sperre { return HalvInnlogging(okt: self, faktor: f) }
        return nil
    }

    /// Går ut innen et minutt
    public var gaarUtSnart: Bool { expires_at - 60 < Date().timeIntervalSince1970 }
}

/// Hvorfor en lagret økt ikke kan brukes nå
public enum OktSperre: Codable, Sendable, Equatable {
    /// Serveren godtar den ikke lenger: logg inn på nytt
    case utlopt
    /// Kontoen har tofaktor, og økta er ikke bekreftet: skriv koden
    case kode(faktor: String)
}

/// Riktig passord, men koden mangler. Aldri en innlogging i seg selv.
public struct HalvInnlogging: Sendable, Equatable {
    public let okt: SupabaseOkt
    public let faktor: String
    public init(okt: SupabaseOkt, faktor: String) { self.okt = okt; self.faktor = faktor }
}

/// Svaret på e-post og passord
public enum Innloggingssvar: Sendable {
    case ferdig(SupabaseOkt)
    case trengerKode(HalvInnlogging)
}

/// Det som vises mens tofaktor settes opp. Skal aldri lagres eller logges.
public struct TotpOppsett: Sendable {
    public let faktor: String
    public let nokkel: String
    /// otpauth-adressen QR-koden tegnes av
    public let adresse: String
}

/// Det systemet trenger for å bruke eller lage en passkey
public struct PasskeyUtfordring: Sendable {
    public let id: String
    public let utfordring: Data
    /// Bare når en passkey lages
    public let bruker: Data
    public let navn: String
    /// Passkeyer kontoen alt har, så den samme ikke lages to ganger
    public let finnes: [Data]

    init(svar: Data) throws {
        struct Kjent: Decodable { let id: String }
        struct Bruker: Decodable { let id: String; let name: String? }
        struct Valg: Decodable { let challenge: String; let user: Bruker?; let excludeCredentials: [Kjent]? }
        struct Rad: Decodable { let challenge_id: String; let options: Valg }
        let r = try JSONDecoder().decode(Rad.self, from: svar)
        guard let u = Base64Url.les(r.options.challenge) else {
            throw DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "Utfordringen kunne ikke leses"))
        }
        id = r.challenge_id
        utfordring = u
        bruker = r.options.user.flatMap { Base64Url.les($0.id) } ?? Data()
        navn = r.options.user?.name ?? ""
        finnes = (r.options.excludeCredentials ?? []).compactMap { Base64Url.les($0.id) }
    }
}

/// base64url uten fyll, slik WebAuthn og JWT bruker det
enum Base64Url {
    static func kode(_ d: Data) -> String {
        d.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
    static func les(_ s: String) -> Data? {
        var b = s.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/").replacingOccurrences(of: "=", with: "")
        while b.count % 4 != 0 { b += "=" }
        return Data(base64Encoded: b)
    }
}

public enum SupabaseFeil: LocalizedError {
    case http(Int, String)

    /// Feil passord, eller innloggingen er utløpt/trukket tilbake
    public var erUtlopt: Bool {
        if case .http(let kode, _) = self { return kode == 400 || kode == 401 }
        return false
    }

    /// Databasen svarer 401 også etter en fornying: må Tor logge inn? Ja, unntatt når nøkkelen bare er et øyeblikk for ny eller
    /// gammel (PGRST303, klokkene går ulikt) – det går over av seg selv, og skal ikke logge ut veggen.
    public static func maaLoggeInn(_ svar: Data) -> Bool {
        !String(decoding: svar.prefix(500), as: UTF8.self).contains("PGRST303")
    }

    /// Supabases navn på feilen, for eksempel «mfa_verification_failed»
    public var navn: String? {
        guard case .http(_, let tekst) = self,
              let j = try? JSONSerialization.jsonObject(with: Data(tekst.utf8)) as? [String: Any] else { return nil }
        return j["error_code"] as? String ?? j["code"] as? String
    }

    /// Norsk tekst for alle feil under innlogging, kode og passkey – den samme i alle appene.
    /// `passord`: feilen kom fra e-post og passord, ikke fra koden eller passkeyen.
    public static func innloggingstekst(_ e: Error, passord: Bool = false) -> String {
        if let u = e as? URLError {
            let ute: [URLError.Code] = [.notConnectedToInternet, .networkConnectionLost, .dataNotAllowed, .internationalRoamingOff]
            return (ute.contains(u.code) ? "Ingen nettforbindelse. Prøv igjen når du er på nett."
                    : "Fikk ikke kontakt med innloggingen. Prøv igjen.") + " (feilkode \(u.code.rawValue))"
        }
        guard let f = e as? SupabaseFeil, case .http(let kode, _) = f else { return "Innloggingen feilet. Prøv igjen." }
        switch f.navn {
        case "mfa_verification_failed", "mfa_challenge_expired", "mfa_verification_rejected":
            return "Koden stemte ikke. Skriv den som står i Proton nå."
        case "mfa_ip_address_mismatch": return "Nettet byttet underveis. Skriv koden en gang til."
        case "mfa_factor_not_found": return "Tofaktor er endret på kontoen. Logg inn på nytt."
        case "mfa_totp_enroll_not_enabled", "mfa_totp_verify_not_enabled": return "Tofaktor er ikke slått på hos Supabase ennå."
        case "passkey_disabled": return "Passkey er ikke slått på hos Supabase ennå. Bruk passord og kode."
        case "webauthn_credential_exists": return "Denne passkeyen er alt lagt til."
        case "too_many_passkeys": return "Kontoen har ikke plass til flere passkeyer."
        case "insufficient_aal": return "Skriv koden fra Proton først."
        case let n? where n.hasPrefix("webauthn"): return "Passkeyen ble ikke godtatt. Prøv igjen, eller bruk passord og kode."
        default: break
        }
        if kode == 429 { return "For mange forsøk. Vent litt og prøv igjen." }
        if passord, f.erUtlopt { return "Feil e-post eller passord." }
        if kode == 401 || kode == 403 { return "Det tok for lang tid. Gå tilbake og logg inn på nytt." }
        // Serverens egen tekst er engelsk eller rå JSON: bare koden vises (designgjennomgang 22.12.2026)
        return "Innloggingen feilet (feilkode \(kode)). Prøv igjen."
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

    /// Innloggingen som kan brukes nå. nil når den mangler, eller når koden må skrives først (`ventende`).
    public func les() -> SupabaseOkt? { lesLagret().flatMap { $0.sperre == nil ? $0 : nil } }

    /// Kontoen er kjent, men koden mangler: innloggingen viser kodefeltet med en gang
    public var ventende: HalvInnlogging? { lesLagret()?.halv }

    private func lesLagret() -> SupabaseOkt? {
        var q = base
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var ut: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &ut) == errSecSuccess, let d = ut as? Data else { return nil }
        return try? JSONDecoder().decode(SupabaseOkt.self, from: d)
    }

    public func lagre(_ o: SupabaseOkt?) {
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

    /// E-post og passord. Svarer nil når innloggingen er ferdig og lagret. Ellers mangler koden, og INGENTING er lagret:
    /// vis `KodeDel`, og lagre økta den gir med `lagre`.
    public func loggInn(epost: String, passord: String) async throws -> HalvInnlogging? {
        do {
            switch try await Supabase.startInnlogging(epost: epost.trimmingCharacters(in: .whitespaces).lowercased(), passord: passord) {
            case .ferdig(let o): lagre(o); return nil
            case .trengerKode(let h): return h
            }
        } catch is CancellationError { throw CancellationError() } catch {
            throw Feil(errorDescription: SupabaseFeil.innloggingstekst(error, passord: true))
        }
    }

    public func loggUt() { lagre(nil) }

    /// Gyldig tilgangsnøkkel, fornyet ved behov. nil = ikke logget inn.
    public func tilgang() async -> String? {
        guard var o = les() else { return nil }
        if o.gaarUtSnart {
            // Én fornying om gangen per innlogging: samtidige kall venter på den samme i stedet for å bruke den samme
            // fornyingsnøkkelen hver for seg (da fikk én 200 og de andre 400/409 – gjennomgang 21.12.2026)
            do {
                let ny = try await Fornyingsvakt.felles.forny(tjeneste + "/" + konto, o)
                lagre(ny, etter: o)
                if ny.sperre != nil { return les()?.access_token }   // kontoen har fått tofaktor: be om koden
                o = ny
            }
            catch let f as SupabaseFeil where f.erUtlopt { lagre(nil, etter: o); return les()?.access_token }   // utløpt (400/401): logg inn på nytt
            catch { return o.access_token }   // uten nett eller Supabase nede et øyeblikk (429/5xx): behold innloggingen
            // (Gjennomgangen 7.12.2026: før logget en 502 under fornyingen Tor ut av Brev, Almanakk og Gjøreliste.)
        }
        return o.access_token
    }

    /// Lagrer svaret på en fornying, men aldri over en innlogging Tor har gjort i mellomtiden.
    private func lagre(_ ny: SupabaseOkt?, etter gammel: SupabaseOkt) {
        if lesLagret()?.refresh_token == gammel.refresh_token { lagre(ny) }
    }

    /// Serveren avviste nøkkelen (401, eller 403 fra Edge-funksjonene). Gir en ny nøkkel å prøve ÉN gang til med.
    /// nil: svaret står. Er `les()` da også nil, må Tor logge inn eller skrive koden – alt lokalt beholdes.
    public func etterAvslag(_ brukt: String, kode: Int = 401) async -> String? {
        guard kode == 401 || kode == 403, let o = les() else { return nil }
        if o.access_token != brukt { return o.access_token }   // et annet kall har alt fornyet den
        if kode == 403, o.bekreftet { return nil }             // et ekte nei, ikke en økt som mangler koden
        do {
            let ny = try await Fornyingsvakt.felles.forny(tjeneste + "/" + konto, o)
            lagre(ny, etter: o)
        } catch let f as SupabaseFeil where f.erUtlopt { lagre(nil, etter: o) } catch { return nil }
        return les()?.access_token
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
