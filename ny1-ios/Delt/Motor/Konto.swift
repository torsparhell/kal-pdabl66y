import Felles
import Foundation

/// Tors vanlige innlogging. Trengs bare for å vekke PC-en og for at feil blir merket som hans. Chatten virker uten.
enum Konto {
    static let innlogging = LagretInnlogging(tjeneste: "no.sparhell.ny1", konto: "supabase")
}

/// Ber huset vekke PC-en (Edge-funksjonen vekk-visning, supabase/functions/vekk-visning). Appen vet verken adressen til PC-en
/// hjemme eller hvordan den vekkes.
enum Vekkesignal {
    static func send(nett: URLSession = .shared, tilgang: @Sendable () async -> String? = { await Konto.innlogging.tilgang() }) async throws {
        guard let t = await tilgang() else { throw Motorfeil(tjeneste: "Vekking", kode: "LOGG_INN", tekst: "Logg inn for å vekke PC-en.") }
        var r = URLRequest(url: Supabase.url.appendingPathComponent("functions/v1/vekk-visning"), timeoutInterval: 45)
        r.httpMethod = "POST"
        r.setValue(Supabase.nokkel, forHTTPHeaderField: "apikey")
        r.setValue("Bearer " + t, forHTTPHeaderField: "Authorization")
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        r.httpBody = Data("{}".utf8)
        let (d, s) = try await nett.data(for: r)
        struct Svar: Decodable { var sendt: Bool?; var kode: String? }
        let kode = (s as? HTTPURLResponse)?.statusCode ?? 0, svar = try? JSONDecoder().decode(Svar.self, from: d)
        if kode == 200, svar?.sendt == true { return }
        if svar?.kode == "for_tett" { return }   // signalet er nettopp sendt
        throw Motorfeil(tjeneste: "Vekking", kode: (svar?.kode ?? "HTTP \(kode)").uppercased(), tekst: tekst(kode, svar?.kode))
    }
    private static func tekst(_ http: Int, _ kode: String?) -> String {
        switch (http, kode) {
        case (401, _), (403, _): "Logg inn på nytt for å vekke PC-en."
        case (_, "ha_svarer_ikke"): "Huset svarer ikke, så PC-en kan ikke vekkes nå."
        case (_, "ha_avviste"): "Home Assistant tok ikke imot."
        case (_, "ikke_satt_opp"): "Vekkingen er ikke satt opp."
        default: "Fikk ikke sendt signalet."
        }
    }
}
