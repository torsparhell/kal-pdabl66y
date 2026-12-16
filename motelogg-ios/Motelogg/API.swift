import Foundation
import Felles
import Security

/// Supabase-prosjektet som også brukes av gjørelista. Nøkkelen er den offentlige (publishable)
/// nøkkelen – dataene er beskyttet av innlogging og radtilgang (RLS) i databasen.
enum Config {
    static let url = Supabase.url
    static let key = Supabase.nokkel
}

/// Innloggingen (felles type i felles/Sources/Felles/Supabase.swift)
typealias AuthSession = SupabaseOkt


struct SessionRow: Decodable {
    let id: String
    let data: RecSession?
    let deleted: Bool
    let updated_at: String

    enum CodingKeys: String, CodingKey { case id, data, deleted, updated_at }
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        data = try? c.decode(RecSession.self, forKey: .data)
        deleted = (try? c.decode(Bool.self, forKey: .deleted)) ?? false
        updated_at = (try? c.decode(String.self, forKey: .updated_at)) ?? ""
    }
    var updatedMs: Double {
        let d = Datoformat.medBrok.date(from: updated_at) ?? Datoformat.utenBrok.date(from: updated_at)
        return (d?.timeIntervalSince1970 ?? 0) * 1000
    }
}

/// Felles datoformat, så lista ikke lager nye formatterere for hver sammenligning (feiljakt 7.12.2026).
/// Tidspunktet skrives med millisekunder, så det kan sammenlignes med `updated` i opptaket.
enum Datoformat {
    nonisolated(unsafe) static let medBrok: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()
    nonisolated(unsafe) static let utenBrok = ISO8601DateFormatter()
}

struct SettingsRow: Decodable { let gemini_key: String?; let vocab: String? }

enum APIError: LocalizedError {
    case http(Int, String)
    case notLoggedIn
    var errorDescription: String? {
        switch self {
        case .http(let code, let msg): return "Feil \(code): \(msg.prefix(200))"
        case .notLoggedIn: return "Du er ikke logget inn."
        }
    }
}

/// Snakker med Supabase over vanlig HTTPS (Auth og PostgREST). Ingen eksterne pakker.
final class API: @unchecked Sendable {
    static let shared = API()
    private(set) var session: AuthSession? {
        didSet { if let s = session { Keychain.save(s) } else { Keychain.clear() } }
    }
    init() { session = Keychain.load() }
    var isLoggedIn: Bool { session != nil }

    func signIn(email: String, password: String) async throws {
        session = try await Supabase.loggInn(epost: email, passord: password)
    }

    func signOut() { session = nil }

    private func refresh() async throws {
        guard let s = session else { throw APIError.notLoggedIn }
        do {
            session = try await Supabase.forny(s)
        } catch let feil as SupabaseFeil where feil.erUtlopt {
            session = nil
            throw APIError.notLoggedIn
        }
    }


    private func rest(_ method: String, _ path: String, query: [URLQueryItem] = [],
                      body: Data? = nil, prefer: String? = nil) async throws -> Data {
        guard let s = session else { throw APIError.notLoggedIn }
        if s.expires_at - 60 < Date().timeIntervalSince1970 { try await refresh() }
        for attempt in 0..<2 {
            guard let token = session?.access_token else { throw APIError.notLoggedIn }
            var comps = URLComponents(url: Config.url.appendingPathComponent("rest/v1/" + path), resolvingAgainstBaseURL: false)!
            if !query.isEmpty { comps.queryItems = query }
            var req = URLRequest(url: comps.url!)
            req.httpMethod = method
            req.setValue(Config.key, forHTTPHeaderField: "apikey")
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            if let prefer { req.setValue(prefer, forHTTPHeaderField: "Prefer") }
            req.httpBody = body
            req.timeoutInterval = 20   // dårlig nett skal ikke henge i et helt minutt (feiljakt 7.12.2026)
            let (data, resp) = try await URLSession.shared.data(for: req)
            let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
            if code == 401 && attempt == 0 { try await refresh(); continue }
            guard (200..<300).contains(code) else { throw APIError.http(code, String(data: data, encoding: .utf8) ?? "") }
            return data
        }
        throw APIError.notLoggedIn
    }

    // MARK: Referat

    /// Henter rader side for side: Supabase gir høyst 1000 rader per svar og kutter resten stille (feiljakt 7.12.2026)
    private func hentSider(_ select: String, filter: [URLQueryItem] = []) async throws -> [SessionRow] {
        let side = 500
        var fra = 0
        var alle: [SessionRow] = []
        while true {
            let q = [URLQueryItem(name: "select", value: select),
                     URLQueryItem(name: "order", value: "id"),
                     URLQueryItem(name: "limit", value: String(side)),
                     URLQueryItem(name: "offset", value: String(fra))] + filter
            let data = try await rest("GET", "referat_sessions", query: q)
            let rader = try JSONDecoder().decode([SessionRow].self, from: data)
            alle += rader
            if rader.count < side { break }
            fra += side
        }
        return alle
    }

    /// Bare id, slettemerke og tidspunkt for alle opptak (lett å hente hvert 10. sekund)
    func fetchSessionHeads() async throws -> [SessionRow] {
        try await hentSider("id,deleted,updated_at")
    }

    /// Hele innholdet for opptakene som er nye eller endret på serveren
    func fetchSessions(ids: [String]) async throws -> [SessionRow] {
        var ut: [SessionRow] = []
        var i = 0
        while i < ids.count {
            let bit = ids[i..<min(i + 40, ids.count)].map { "\"" + $0 + "\"" }
            ut += try await hentSider("id,data,deleted,updated_at",
                                      filter: [URLQueryItem(name: "id", value: "in.(" + bit.joined(separator: ",") + ")")])
            i += 40
        }
        return ut
    }

    func upsertSession(_ s: RecSession, deleted: Bool = false) async throws {
        let json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(s))
        let updated = Date(timeIntervalSince1970: (s.updated ?? nowMs()) / 1000)
        let row: [String: Any] = ["id": s.id, "data": json, "deleted": deleted,
                                  "updated_at": Datoformat.medBrok.string(from: updated)]
        _ = try await rest("POST", "referat_sessions", query: [URLQueryItem(name: "on_conflict", value: "id")],
                           body: try JSONSerialization.data(withJSONObject: [row]),
                           prefer: "resolution=merge-duplicates,return=minimal")
    }

    /// Merker et opptak som slettet på serveren uten å trenge innholdet (brukes når slettingen venter på nett).
    func markerSlettet(_ id: String) async throws {
        let row: [String: Any] = ["deleted": true, "updated_at": Datoformat.medBrok.string(from: Date())]
        _ = try await rest("PATCH", "referat_sessions", query: [URLQueryItem(name: "id", value: "eq." + id)],
                           body: try JSONSerialization.data(withJSONObject: row),
                           prefer: "return=minimal")
    }

    func fetchSettings() async throws -> SettingsRow? {
        let data = try await rest("GET", "referat_settings", query: [URLQueryItem(name: "select", value: "gemini_key,vocab"),
                                                                     URLQueryItem(name: "id", value: "eq.main")])
        return try JSONDecoder().decode([SettingsRow].self, from: data).first
    }

    /// Bare ordlista – gemini_key røres ikke (merge-duplicates oppdaterer bare kolonnene som sendes)
    func upsertSettings(vocab: String) async throws {
        let row: [String: Any] = ["id": "main", "vocab": vocab,
                                  "updated_at": ISO8601DateFormatter().string(from: Date())]
        _ = try await rest("POST", "referat_settings", query: [URLQueryItem(name: "on_conflict", value: "id")],
                           body: try JSONSerialization.data(withJSONObject: [row]),
                           prefer: "resolution=merge-duplicates,return=minimal")
    }
}

/// Lagrer innloggingen i nøkkelringen på telefonen.
enum Keychain {
    private static let account = "referat-session"
    private static var base: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrAccount as String: account]
    }
    static func save(_ s: AuthSession) {
        guard let data = try? JSONEncoder().encode(s) else { return }
        clear()
        var q = base
        q[kSecValueData as String] = data
        q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        SecItemAdd(q as CFDictionary, nil)
    }
    static func load() -> AuthSession? {
        var q = base
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let data = out as? Data else { return nil }
        return try? JSONDecoder().decode(AuthSession.self, from: data)
    }
    static func clear() { SecItemDelete(base as CFDictionary) }
}
