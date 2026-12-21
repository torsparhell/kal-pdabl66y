import Foundation
import Felles

/// Sjekker e-postadresser før sending (Tor 2.12.2026: «aud.oland@jbf@no» lå i utboksen og ble aldri sendt,
/// uten at Brev sa hvorfor). Gir forslag til retting når feilen er åpenbar.
enum AdresseSjekk {
    /// Adressene som ikke kan være ekte e-postadresser
    static func ugyldige(_ adresser: [String]) -> [String] {
        adresser.filter { !gyldig($0) }
    }

    static func gyldig(_ adresse: String) -> Bool {
        let a = adresse.trimmingCharacters(in: .whitespaces)
        let deler = a.split(separator: "@", omittingEmptySubsequences: false)
        guard deler.count == 2, !deler[0].isEmpty, !a.contains(" ") else { return false }
        let domene = deler[1]
        guard domene.contains("."), !domene.hasPrefix("."), !domene.hasSuffix("."), !domene.contains("..") else { return false }
        return domene.split(separator: ".").last.map { $0.count >= 2 && $0.allSatisfy(\.isLetter) } ?? false
    }

    /// Forslag når feilen er åpenbar: to @ («navn@firma@no» → «navn@firma.no»), komma i stedet for punktum,
    /// mellomrom eller punktum til slutt.
    static func forslag(_ adresse: String) -> String? {
        var a = adresse.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: " ", with: "")
        a = a.replacingOccurrences(of: ",", with: ".")
        while a.hasSuffix(".") { a.removeLast() }
        if a.filter({ $0 == "@" }).count == 2, let siste = a.lastIndex(of: "@") {
            a.replaceSubrange(siste...siste, with: ".")
        }
        return gyldig(a) && a != adresse ? a : nil
    }

    /// Tekst til varselet/dialogen: hva som er galt og hva du kan gjøre
    static func forklaring(_ adresse: String) -> String {
        if let f = forslag(adresse) { return "Adressen «\(adresse)» er ikke gyldig. Mente du «\(f)»?" }
        if !adresse.contains("@") { return "«\(adresse)» mangler @." }
        if adresse.filter({ $0 == "@" }).count > 1 { return "Adressen «\(adresse)» har mer enn én @." }
        return "Adressen «\(adresse)» er ikke gyldig – sjekk at domenet slutter på for eksempel .no eller .com."
    }
}

/// Gjør feil fra sendingen om til en forklaring du kan gjøre noe med (Tor 2.12.2026)
enum SendeFeil {
    /// Feil som ikke går over av seg selv: Brev slutter å prøve og sier fra med en gang
    static func varig(_ tekst: String) -> Bool {
        let t = utenAdresser(tekst.lowercased())
        // Mistet forbindelse er aldri varig, selv om teksten tilfeldigvis har et tall som ligner en 5xx-kode
        if nettbrudd(t) { return false }
        if t.range(of: #"\b5\d\d\b"#, options: .regularExpression) != nil { return true }
        return ["ugyldig", "invalid", "rejected", "recipient", "mailbox unavailable", "no such user",
                "user unknown", "does not exist", "message too large", "size limit"].contains { t.contains($0) }
    }

    /// Kort forklaring på norsk, med serverens egen tekst til slutt
    static func forklar(_ tekst: String) -> String {
        let t = utenAdresser(tekst.lowercased())
        // Forbindelsen falt (dårlig dekning, eller iOS stengte den da appen ble lagt bort): Brev prøver igjen selv.
        // Kort norsk tekst uten serverens engelske feiltekst – den ligger i app_feil (Tor 9.12.2026)
        if nettbrudd(t) { return mistetForbindelsen }
        let hva: String
        if t.contains("recipient") || t.contains("no such user") || t.contains("user unknown") || t.contains("mailbox unavailable") || t.contains("does not exist") {
            hva = "E-postserveren godtok ikke mottakeradressen"
        } else if t.contains("too large") || t.contains("size limit") || t.contains("552") {
            hva = "E-posten er for stor (vedleggene) for serveren"
        } else if t.contains("auth") || t.contains("passord") || t.contains("logg inn") || t.contains("535") {
            hva = "Innloggingen til e-postkontoen ble avvist"
        } else if t.contains("timed out") || t.contains("timeout") || t.contains("tidsavbrudd") || t.contains("network") || t.contains("offline") || t.contains("internet") {
            hva = "Fikk ikke kontakt med e-postserveren (nett/dekning)"
        } else if t.range(of: #"\b5\d\d\b"#, options: .regularExpression) != nil {
            hva = "E-postserveren avviste e-posten"
        } else {
            hva = "Sendingen feilet"
        }
        // Serverens rå engelske tekst lagres i app_feil, ikke i meldingen til Tor; bare feilkoden følger med (gk-brev-3-09)
        let rå = tekst.trimmingCharacters(in: .whitespacesAndNewlines)
        if rå.isEmpty || rå.lowercased() == hva.lowercased() { return hva }
        Feillogg.logg("sending", hva, detaljer: ["svar": String(rå.prefix(400))])
        if let kode = rå.range(of: #"\b[45]\d\d\b"#, options: .regularExpression) { return "\(hva) (kode \(rå[kode]))" }
        return hva
    }

    static let mistetForbindelsen = "Mistet forbindelsen – prøver igjen"

    /// Forbindelsen til serveren falt eller kom aldri opp (socket stengt, nett byttet, appen lagt bort)
    static func nettbrudd(_ t: String) -> Bool {
        ["socket is not connected", "bad file descriptor", "connection errors", "connection reset",
         "broken pipe", "connection refused", "network is unreachable", "network connection was lost",
         "not connected to the internet", "errno: 57", "errno: 9)", "errno: 54", "errno: 32", "errno: 50"].contains { t.contains($0) }
    }

    /// Fjerner servernavn, IP-adresser og portnumre, så «:587» eller «173.194.221.109» ikke leses som en SMTP-kode
    private static func utenAdresser(_ t: String) -> String {
        t.replacingOccurrences(of: #"\d{1,3}(\.\d{1,3}){3}"#, with: "", options: .regularExpression)
         .replacingOccurrences(of: #":\d{2,5}\b"#, with: "", options: .regularExpression)
    }
}
