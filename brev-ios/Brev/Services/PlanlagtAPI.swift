import Foundation

/// «Send senere» fra serveren (Tor 2.12.2026): e-posten legges i tabellen brev_planlagt i Supabase,
/// og brev-push sender den når tidspunktet kommer, også når telefonen sover.
/// Bruker innloggingen i gjørelista (samme som Ekte push).
enum PlanlagtAPI {
    struct Status: Decodable {
        let id: UUID
        let status: String
        let feil: String?
    }

    private static func request(_ path: String, body: Any?, prefer: String? = nil) async throws -> Data {
        // 60 s: opplastingen har hele e-posten med vedlegg
        let svar = try await SupabaseKall.send(path, metode: body == nil ? "GET" : "POST", json: body, prefer: prefer, frist: 60)
        guard svar.ok else { throw PushAPI.Feil.fraHTTP(svar.status, svar.data, sted: "planlagt " + path) }
        return svar.data
    }

    static func lastOpp(konto: UUID, sendAt: Date, smtpHost: String, smtpPort: Int, fra: String, mottakere: [String],
                        raw: String, messageID: String?, emne: String, lagreSendt: Bool) async throws -> UUID {
        let iso = ISO8601DateFormatter().string(from: sendAt)
        var row: [String: Any] = [
            "konto_id": konto.uuidString.lowercased(), "send_at": iso, "smtp_host": smtpHost, "smtp_port": smtpPort,
            "fra": fra, "mottakere": mottakere, "raw": raw, "emne": emne, "lagre_sendt": lagreSendt,
        ]
        if let messageID { row["message_id"] = messageID }
        let data = try await request("/rest/v1/brev_planlagt?select=id", body: row, prefer: "return=representation")
        struct Rad: Decodable { let id: UUID }
        guard let id = try JSONDecoder().decode([Rad].self, from: data).first?.id else {
            throw PushAPI.Feil.server("fikk ikke id tilbake")
        }
        return id
    }

    /// Raden som venter på serveren for denne Message-ID-en, hvis en tidligere opplasting kom fram selv om
    /// svaret forsvant (gj-25: ellers ble den lastet opp på nytt og kunne gå ut to–tre ganger)
    /// medSendte: også rader serveren alt sender eller har sendt (ikke feilede; avbrutte slettes) – brukes før telefonen sender selv
    static func finn(messageID: String, medSendte: Bool = false) async throws -> UUID? {
        var c = URLComponents()
        c.queryItems = [URLQueryItem(name: "message_id", value: "eq." + messageID),
                        URLQueryItem(name: "status", value: medSendte ? "neq.feil" : "eq.venter"),
                        URLQueryItem(name: "select", value: "id"), URLQueryItem(name: "limit", value: "1")]
        // «+» i Message-ID-en må kodes, ellers leses den som mellomrom
        let spørring = (c.percentEncodedQuery ?? "").replacingOccurrences(of: "+", with: "%2B")
        let data = try await request("/rest/v1/brev_planlagt?" + spørring, body: nil)
        struct Rad: Decodable { let id: UUID }
        return try JSONDecoder().decode([Rad].self, from: data).first?.id
    }

    /// Alle radene for denne Message-ID-en, uansett status – brukes når en slettet e-post skal stoppes og
    /// telefonen aldri fikk id-en tilbake (fe-brev-01)
    static func finnAlle(messageID: String) async throws -> [UUID] {
        var c = URLComponents()
        c.queryItems = [URLQueryItem(name: "message_id", value: "eq." + messageID),
                        URLQueryItem(name: "select", value: "id")]
        let spørring = (c.percentEncodedQuery ?? "").replacingOccurrences(of: "+", with: "%2B")
        let data = try await request("/rest/v1/brev_planlagt?" + spørring, body: nil)
        struct Rad: Decodable { let id: UUID }
        return try JSONDecoder().decode([Rad].self, from: data).map(\.id)
    }

    static func status(_ ids: [UUID]) async throws -> [Status] {
        let data = try await request("/rest/v1/rpc/brev_planlagt_status", body: ["p_ids": ids.map { $0.uuidString.lowercased() }])
        return try JSONDecoder().decode([Status].self, from: data)
    }

    /// true = tatt bort før den ble sendt
    static func avbryt(_ id: UUID) async throws -> Bool {
        let data = try await request("/rest/v1/rpc/brev_planlagt_avbryt", body: ["p_id": id.uuidString.lowercased()])
        return (try? JSONDecoder().decode(Bool.self, from: data)) ?? false
    }
}
