import Foundation

/// «Ikke spam» (Tor 7.12.2026): avsendere Tor har hentet ut av Søppelpost. Offentlige domener
/// (Stortinget, kommuner, NAV …) lagres som hele domenet, alle andre som enkeltadresse.
///
/// Adressen lagres i Supabase-tabellen `brev_ikke_spam`. Edge-funksjonen `brev-spam` leser den og
/// - lar e-post fra adressen ligge i innboksen hos sparhell, selv om Google eller Haiku mener det er spam,
/// - henter e-post fra adressen tilbake fra Søppelpost i alle kontoene (også Gmail) ca. hvert 10. minutt.
/// Felles med Mac.
enum IkkeSpam {
    private struct Rad: Codable { let adresse: String; let navn: String?; let type: String }

    /// Offentlige avsendere: hele domenet regnes som trygt (Tor 7.12.2026: «Stortingets mailer må være
    /// whitelistet»). Gjelder også underdomener (f.eks. oslo.kommune.no). Alle andre: bare den ene adressen.
    static let tryggeDomener: [String] = [
        "stortinget.no", "regjeringen.no", "dep.no", "kommune.no", "fylkeskommune.no", "nav.no",
        "skatteetaten.no", "politiet.no", "domstol.no", "lo.no", "banenor.no", "jernbanedirektoratet.no",
        "statsforvalteren.no", "udir.no", "helsenorge.no", "brreg.no", "altinn.no",
    ]

    /// Hva regelen gjelder: domenet for offentlige avsendere, ellers adressen.
    static func regel(for adresse: String) -> (nøkkel: String, type: String) {
        let a = adresse.trimmingCharacters(in: .whitespaces).lowercased()
        let domene = a.split(separator: "@").last.map(String.init) ?? ""
        if let trygt = tryggeDomener.first(where: { domene == $0 || domene.hasSuffix("." + $0) }) {
            return (trygt, "domene")
        }
        return (a, "adresse")
    }

    private static func request(_ path: String, method: String, body: Data? = nil, prefer: String? = nil) async -> Int? {
        guard let tilgang = await GjorelisteInnlogging.tilgang(),
              let url = URL(string: Secrets.supabaseURL + path) else { return nil }
        var r = URLRequest(url: url, timeoutInterval: 20)
        r.httpMethod = method
        r.setValue(Secrets.supabaseAnonKey, forHTTPHeaderField: "apikey")
        r.setValue("Bearer " + tilgang, forHTTPHeaderField: "Authorization")
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let prefer { r.setValue(prefer, forHTTPHeaderField: "Prefer") }
        r.httpBody = body
        guard let (_, response) = try? await URLSession.shared.data(for: r) else { return nil }
        return (response as? HTTPURLResponse)?.statusCode
    }

    /// Lagrer avsenderen som «ikke spam». Prøver én gang til hvis første forsøk feiler.
    @discardableResult
    static func lagre(_ adresse: String, navn: String?) async -> Bool {
        guard adresse.contains("@") else { return false }
        let (nøkkel, type) = regel(for: adresse)
        let body = try? JSONEncoder().encode([Rad(adresse: nøkkel, navn: type == "domene" ? nil : navn, type: type)])
        for _ in 0..<2 {
            if let s = await request("/rest/v1/brev_ikke_spam?on_conflict=adresse", method: "POST", body: body,
                                     prefer: "resolution=merge-duplicates,return=minimal"), (200..<300).contains(s) {
                return true
            }
            try? await Task.sleep(for: .seconds(2))
        }
        return false
    }

    /// Angre: avsenderen er ikke lenger på lista.
    /// Offentlige domener blir stående: de er trygge uansett, og kan ha vært på lista fra før.
    static func fjern(_ adresse: String) async {
        let (nøkkel, type) = regel(for: adresse)
        guard type == "adresse" else { return }
        let q = nøkkel.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? nøkkel
        _ = await request("/rest/v1/brev_ikke_spam?adresse=eq.\(q)", method: "DELETE")
    }
}
