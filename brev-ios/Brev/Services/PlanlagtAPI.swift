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
                        raw: String, messageID: String?, emne: String, lagreSendt: Bool, pakke: String? = nil) async throws -> UUID {
        let iso = ISO8601DateFormatter().string(from: sendAt)
        var row: [String: Any] = [
            "konto_id": konto.uuidString.lowercased(), "send_at": iso, "smtp_host": smtpHost, "smtp_port": smtpPort,
            "fra": fra, "mottakere": mottakere, "raw": raw, "emne": emne, "lagre_sendt": lagreSendt,
        ]
        if let messageID { row["message_id"] = messageID }
        // E-posten slik Brev kan åpne den igjen, så den kan rettes fra den andre enheten (Tor 26.12.2026)
        if let pakke { row["pakke"] = pakke }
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

    // MARK: Planlagt på en annen enhet (Tor 26.12.2026: «Send senere» vises i Utboks på både iPhone og Mac)

    /// En rad i brev_planlagt uten selve e-posten
    struct Rad: Decodable, Sendable {
        let id: UUID
        var konto_id: UUID? = nil
        let send_at: String
        var fra: String? = nil
        var mottakere: [String]? = nil
        var emne: String? = nil
        var message_id: String? = nil
        let status: String
        var feil: String? = nil
        var tatt_av: String? = nil
        var tatt: String? = nil
        var opprettet: String? = nil
    }

    /// Tidsstempel fra databasen
    static func dato(_ tekst: String?) -> Date? {
        guard let tekst else { return nil }
        let t = tekst.replacingOccurrences(of: " ", with: "T")
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f.date(from: t) ?? ISO8601DateFormatter().date(from: t)
    }

    /// Alt som ikke er sendt: venter, sendes nå, feilet, eller stoppet/tatt for retting på en enhet
    static func liste() async throws -> [Rad] {
        let data = try await request("/rest/v1/brev_planlagt?status=in.(venter,sender,feil,stoppet,tatt)"
            + "&select=id,konto_id,send_at,fra,mottakere,emne,message_id,status,feil,tatt_av,tatt,opprettet&order=send_at&limit=100", body: nil)
        return try JSONDecoder().decode([Rad].self, from: data)
    }

    private static func tekstsvar(_ navn: String, _ body: [String: Any]) async throws -> String {
        let data = try await request("/rest/v1/rpc/" + navn, body: body)
        guard let svar = try? JSONDecoder().decode(String.self, from: data) else { throw PushAPI.Feil.server("uventet svar fra " + navn) }
        return svar
    }

    /// «Send nå» fra en annen enhet enn den som planla: serveren sender i neste minutt. «ok», ellers statusen raden har
    /// (sender, sendt, feil, stoppet, tatt) eller «borte». Enheten sender aldri selv – da kunne begge sendt.
    static func sendNaa(_ id: UUID) async throws -> String {
        try await tekstsvar("brev_planlagt_send_na", ["p_id": id.uuidString.lowercased()])
    }

    /// Stopper sendingen på serveren. «ok», ellers statusen raden har.
    static func stopp(_ id: UUID) async throws -> String {
        try await tekstsvar("brev_planlagt_stopp", ["p_id": id.uuidString.lowercased(), "p_enhet": BrevEnhet.id])
    }

    static func angreStopp(_ id: UUID) async throws -> String {
        try await tekstsvar("brev_planlagt_stopp_angre", ["p_id": id.uuidString.lowercased(), "p_enhet": BrevEnhet.id])
    }

    struct Tatt: Decodable, Sendable {
        let tatt: Bool
        var status: String? = nil
        var pakke: String? = nil
    }

    /// Tar e-posten ut av køen på serveren for å rette den her. Bare én får den: serveren, den andre enheten eller denne.
    /// Samme enhet kan spørre igjen når svaret ikke kom fram.
    static func ta(_ id: UUID) async throws -> Tatt {
        let data = try await request("/rest/v1/rpc/brev_planlagt_ta", body: ["p_id": id.uuidString.lowercased(), "p_enhet": BrevEnhet.id])
        return try JSONDecoder().decode(Tatt.self, from: data)
    }
}

/// Fast id for denne enheten (iPhone eller Mac). Samme som reglene for videresending bruker.
enum BrevEnhet {
    static var id: String {
        let nøkkel = "brev.videresend.enhet"
        if let e = UserDefaults.standard.string(forKey: nøkkel) { return e }
        let ny = UUID().uuidString
        UserDefaults.standard.set(ny, forKey: nøkkel)
        return ny
    }
}
