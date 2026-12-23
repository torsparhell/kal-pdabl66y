import Foundation
import Felles

/// Kall til Supabase-funksjonene for ekte push (brev_push_*). Krever innloggingen i gjørelista.
enum PushAPI {
    enum Feil: LocalizedError {
        case ikkeInnlogget, server(String), http(Int)
        var errorDescription: String? {
            switch self {
            case .ikkeInnlogget: return "Logg inn i gjørelista først (Innstillinger → Gjøremål → Gjøreliste-konto)."
            case .server(let t): return "Push-serveren: \(t)"
            // Norsk tekst i stedet for rå HTTP-svar; detaljene ligger i feilloggen (feiljakt b09-05)
            case .http(let kode) where kode == 401 || kode == 403:
                return "Innloggingen i gjørelista har gått ut. Logg inn på nytt (Innstillinger → Gjøremål → Gjøreliste-konto)."
            case .http(let kode) where kode >= 500:
                return "Serveren har problemer akkurat nå (feil \(kode)). Prøv igjen litt senere."
            case .http(let kode): return "Serveren avviste forespørselen (feil \(kode))."
            }
        }

        /// HTTP-feil: logg hele svaret, vis bare norsk tekst
        static func fraHTTP(_ status: Int, _ data: Data, sted: String) -> Feil {
            Feillogg.logg(sted, "HTTP \(status)", detaljer: ["svar": String((String(data: data, encoding: .utf8) ?? "").prefix(500))])
            return .http(status)
        }
    }

    @discardableResult
    static func rpc(_ name: String, _ params: [String: Any] = [:]) async throws -> Data {
        try await rpc(name, params, nyttForsøk: true)
    }

    /// Supabase svarer 401 «JWT expired» (PGRST303) når appen sendte en nøkkel som alt var utløpt, fordi fornyingen
    /// feilet et øyeblikk. Kallet er ikke utført, så det kan trygt prøves på nytt med fornyet nøkkel.
    static func erUtloptNokkel(_ data: Data) -> Bool {
        let tekst = String(decoding: data.prefix(500), as: UTF8.self)
        return tekst.contains("PGRST303") || tekst.contains("JWT expired")
    }

    private static func rpc(_ name: String, _ params: [String: Any], nyttForsøk: Bool) async throws -> Data {
        guard let tilgang = await GjorelisteInnlogging.tilgang() else { throw Feil.ikkeInnlogget }
        guard let url = URL(string: Secrets.supabaseURL + "/rest/v1/rpc/" + name) else { throw Feil.server("ugyldig adresse") }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 20
        request.setValue(Secrets.supabaseAnonKey, forHTTPHeaderField: "apikey")
        request.setValue("Bearer " + tilgang, forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: params)
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        // Utløpt nøkkel etter en fornying som feilet et øyeblikk (app_feil 22.12.2026): forny og prøv én gang til
        if status == 401, nyttForsøk, erUtloptNokkel(data) {
            try await Task.sleep(nanoseconds: 2_000_000_000)
            return try await rpc(name, params, nyttForsøk: false)
        }
        guard (200..<300).contains(status) else {
            throw Feil.fraHTTP(status, data, sted: "push-rpc " + name)
        }
        return data
    }

    /// Nettbrudd eller tidsavbrudd som går over av seg selv (app_feil 21.–22.12.2026: synken ved åpning feilet
    /// mens nettet ennå ikke var oppe)
    static func erForbigaende(_ e: Error) -> Bool {
        guard let u = e as? URLError else { return false }
        return [.cancelled, .timedOut, .networkConnectionLost, .notConnectedToInternet, .dataNotAllowed,
                .cannotConnectToHost, .cannotFindHost, .dnsLookupFailed].contains(u.code)
    }

    /// Som `rpc`, men prøver én gang til etter 2 s ved nettbrudd. Bare for kall som trygt kan gjøres to ganger
    /// (push-token, konto, rydd, status) – aldri for sending.
    @discardableResult
    static func rpcMedNyttForsøk(_ name: String, _ params: [String: Any] = [:]) async throws -> Data {
        do { return try await rpc(name, params) } catch let feil where erForbigaende(feil) {
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            return try await rpc(name, params)
        }
    }

    /// Er ekte push slått på på denne enheten? (Brev varsler da ikke selv fra bakgrunnssjekken.)
    static let aktivNokkel = "brev.ektePush"
    static var aktiv: Bool { UserDefaults.standard.bool(forKey: aktivNokkel) }
}
