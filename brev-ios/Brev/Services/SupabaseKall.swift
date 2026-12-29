import Foundation

/// Den ene veien fra Brev til Supabase (REST, rpc og Edge-funksjoner) med Tors innlogging i gjørelista.
/// Før var det samme kallet bygget for hånd femten steder (gk-brev-1-06). Hver kaller avgjør selv hva et feilsvar betyr.
enum SupabaseKall {
    struct Svar {
        let data: Data
        let status: Int
        /// Nøkkelen kallet ble sendt med. Logges aldri.
        var nokkel = ""
        var ok: Bool { (200..<300).contains(status) }
        /// Serverens svar, kortet ned til feilloggen
        var tekst: String { String((String(data: data, encoding: .utf8) ?? "").prefix(500)) }
    }

    /// `sti` begynner med «/», for eksempel «/rest/v1/tabell?select=id». Kaster `PushAPI.Feil.ikkeInnlogget` uten
    /// innlogging og `URLError` uten nett. 20 sekunder er nok til vanlige kall (standarden på 60 s ga lang venting).
    static func send(_ sti: String, metode: String = "GET", json: Any? = nil, kropp: Data? = nil,
                     prefer: String? = nil, frist: TimeInterval = 20) async throws -> Svar {
        let innhold = try json.map { try JSONSerialization.data(withJSONObject: $0) } ?? kropp
        let svar = try await enGang(sti, metode, innhold, prefer, frist)
        // Nøkkelen var utløpt fordi fornyingen feilet et øyeblikk (app_feil 22.12.2026): kallet ble ikke utført,
        // så det er trygt å fornye og prøve én gang til
        guard svar.status == 401, PushAPI.erUtloptNokkel(svar.data) else {
            // Avvist for noe annet: økta kan være avsluttet, eller kontoen har fått tofaktor. Da fornyes den én gang, eller
            // innloggingen vises neste gang appen spør (29.12.2026). Kallet er ikke utført.
            guard svar.status == 401 || svar.status == 403,
                  await GjorelisteInnlogging.lagret.etterAvslag(svar.nokkel, kode: svar.status) != nil else { return svar }
            return try await enGang(sti, metode, innhold, prefer, frist)
        }
        try await Task.sleep(for: .seconds(2))
        return try await enGang(sti, metode, innhold, prefer, frist)
    }

    private static func enGang(_ sti: String, _ metode: String, _ kropp: Data?, _ prefer: String?,
                               _ frist: TimeInterval) async throws -> Svar {
        guard let tilgang = await GjorelisteInnlogging.tilgang() else { throw PushAPI.Feil.ikkeInnlogget }
        guard let url = URL(string: Secrets.supabaseURL + sti) else { throw PushAPI.Feil.server("ugyldig adresse") }
        var r = URLRequest(url: url, timeoutInterval: frist)
        r.httpMethod = metode
        r.setValue(Secrets.supabaseAnonKey, forHTTPHeaderField: "apikey")
        r.setValue("Bearer " + tilgang, forHTTPHeaderField: "Authorization")
        if let kropp {
            r.setValue("application/json", forHTTPHeaderField: "Content-Type")
            r.httpBody = kropp
        }
        if let prefer { r.setValue(prefer, forHTTPHeaderField: "Prefer") }
        let (data, response) = try await URLSession.shared.data(for: r)
        return Svar(data: data, status: (response as? HTTPURLResponse)?.statusCode ?? 0, nokkel: tilgang)
    }
}
