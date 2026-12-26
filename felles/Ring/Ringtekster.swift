#if os(iOS)
import Foundation

/// Alt som sies og vises i «Ring meg» (Tor 24.12.2026: «alt dette skal ligge i skyen»). Fasiten er config-raden
/// «ring_tekster» i databasen; appene henter den og lagrer den her, så endringer virker uten ny versjon.
/// Verdiene under brukes bare før raden er hentet første gang.
@MainActor
enum Ringtekster {
    static let configId = "ring_tekster"
    private static let nokkel = "ringTekster"

    private static let reserve: [String: String] = [
        "ofreord": "Hei, ",
        "ventetid_ms": "600",
        "navn": "Husk: {tittel}",
        "innledning": "Dette er en påminnelse om følgende gjøremål: ",
        "sporsmal": " Er det gjort?",
        "uklart": "Jeg forsto ikke. Den blir stående.",
        "innledning_igjen": "Fikk du gjort dette: ",
        "tar_det": "Den blir stående.",
        "prove_tar_det": "Jeg hørte jeg tar det. Alt virker.",
        "bedt_av": " {hvem} ba deg om det.",
        "gjort": "Krysset av.",
        "ikke_naa": "Lagt bort.",
        "uten_svar": "Den blir stående.",
        "vent": "Et øyeblikk.",
        "avslutning": "God tur.",
        "prove": "Dette er et prøveanrop fra Gjøreliste.",
        "prove_gjort": "Jeg hørte gjort. Alt virker.",
        "prove_ikke_naa": "Jeg hørte ikke nå. Alt virker.",
        "prove_uten_svar": "Jeg hørte ikke noe svar.",
        "handle_navn": "Handle: {vare}",
        "handle_navn_flere": "Handle: {vare} og {antall} til",
        "handle_liste": "Du er ved {butikk}. På handlelista står: {varer}.",
        "handle_igjen": "En gang til: {varer}.",
    ]

    /// Teksten fra config-raden (et JSON-objekt med tekster). Ugyldig innhold lagres ikke.
    static func lagre(_ json: String) {
        let data = Data(json.utf8)
        guard (try? JSONDecoder().decode([String: String].self, from: data)) != nil else { return }
        UserDefaults.standard.set(data, forKey: nokkel)
    }

    static func tekst(_ id: String, _ verdier: [String: String] = [:]) -> String {
        let lagret = UserDefaults.standard.data(forKey: nokkel)
            .flatMap { try? JSONDecoder().decode([String: String].self, from: $0) }
        var t = lagret?[id] ?? reserve[id] ?? ""
        for (navn, verdi) in verdier { t = t.replacingOccurrences(of: "{\(navn)}", with: verdi) }
        return t
    }
}
#endif
