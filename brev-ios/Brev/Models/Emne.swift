import Foundation

/// Rydder emnefelt med lange kjeder av «Svar: Svar: SV: Re: Fwd: …» (Tor 3.12.2026).
/// Visning: høyst ett forstavelse («Sv: » eller «Vs: »). Svar og videresending: alltid nøyaktig ett.
enum Emne {
    private static let svarOrd = ["re", "sv", "svar", "aw", "antw"]
    private static let videresendOrd = ["vs", "fw", "fwd", "wg", "videresend", "videresendt"]

    /// Én forstavelse: ord, valgfritt teller ([2] eller (2)), kolon. Også fullbreddekolon.
    private static let forstavelse = try! NSRegularExpression(
        pattern: "^\\s*(" + (svarOrd + videresendOrd).joined(separator: "|") + ")\\s*(\\[\\d+\\]|\\(\\d+\\))?\\s*[:：]\\s*",
        options: .caseInsensitive)

    /// Spam-merker som spamfilteret hos webhotellet (sparhell.no) setter foran emnet: «***SPAM***»,
    /// «*****SPAM*****», «[SPAM]», «{Spam?}», «SPAM:» o.l. Fjernes alltid – også i svar og videresending –
    /// så e-post som tas ut av Søppelpost ser normal ut (Tor 7.12.2026). Også midt i en Sv:-kjede.
    private static let spamMerke = try! NSRegularExpression(
        pattern: "^\\s*(\\*+\\s*spam\\s*\\*+|\\[\\s*spam\\??\\s*\\]|\\{\\s*spam\\??\\s*\\}|\\(\\s*spam\\??\\s*\\)|spam\\s*[:：])\\s*",
        options: .caseInsensitive)

    /// Emnet uten spam-merke foran
    static func utenSpamMerke(_ emne: String) -> String {
        var s = emne
        while let m = spamMerke.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)),
              let hele = Range(m.range, in: s), !hele.isEmpty {
            s = String(s[hele.upperBound...])
        }
        return s
    }

    /// Emnet uten noen Sv:/Re:/Vs:-forstavelser
    static func rent(_ emne: String) -> String {
        splitt(emne).rest
    }

    /// Til visning: «Sv: » eller «Vs: » én gang foran, avhengig av den ytterste forstavelsen.
    /// Svaret huskes per råtekst: `MailItem.subject` leses for hver e-post hver gang lista og samtalene regnes
    /// ut, og hvert kall var 3–5 regex-søk (yt-brev-01).
    static func ryddet(_ emne: String) -> String {
        ryddetHusk.verdi(emne) { ryddetUtenHusk(emne) }
    }
    private static let ryddetHusk = Husk()

    private static func ryddetUtenHusk(_ emne: String) -> String {
        let (første, rest) = splitt(emne)
        let helt = utenSpamMerke(emne).trimmingCharacters(in: .whitespacesAndNewlines)
        guard let første else { return helt }
        if rest.isEmpty { return helt }
        return (videresendOrd.contains(første) ? "Vs: " : "Sv: ") + rest
    }

    /// Emnefeltet og andre felt på én linje som brytes (axis: .vertical): «Neste» og linjeskift-tasten setter inn et
    /// linjeskift der markøren står. Er linjeskift det eneste som er nytt, tas det bort uten noe i stedet – før ble det et
    /// mellomrom midt i ordet («kontingent» ble «konti ngent», og mottakeren fikk emnet slik). Innlimt tekst over flere
    /// linjer får fortsatt mellomrom mellom linjene (2026-12-25-gj-brev-emne-neste-midt-i-ord).
    static func paaEnLinje(_ ny: String, forrige: String) -> String {
        guard ny.contains(where: \.isNewline) else { return ny }
        if ny.filter({ !$0.isNewline }) == forrige { return forrige }
        return ny.split(whereSeparator: \.isNewline).joined(separator: " ")
    }

    static func svar(_ emne: String) -> String {
        let r = rent(emne)
        return r.isEmpty ? "Sv:" : "Sv: " + r
    }

    static func videresend(_ emne: String) -> String {
        let r = rent(emne)
        return r.isEmpty ? "Vs:" : "Vs: " + r
    }

    /// (første forstavelse i små bokstaver, resten av emnet)
    private static func splitt(_ emne: String) -> (første: String?, rest: String) {
        var s = utenSpamMerke(emne).trimmingCharacters(in: .whitespacesAndNewlines)
        var første: String?
        while let m = forstavelse.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)),
              let hele = Range(m.range, in: s), let ord = Range(m.range(at: 1), in: s) {
            if første == nil { første = s[ord].lowercased() }
            s = utenSpamMerke(String(s[hele.upperBound...]))
        }
        return (første, s.trimmingCharacters(in: .whitespacesAndNewlines))
    }
}

/// Lite, trådsikkert mellomlager for tekst → tekst som regnes ut med regex (emner). Tømmes når det er fullt.
final class Husk: @unchecked Sendable {
    private var lager: [String: String] = [:]
    private let lås = NSLock()
    private let tak: Int
    init(tak: Int = 5000) { self.tak = tak }

    func verdi(_ nøkkel: String, _ regn: () -> String) -> String {
        lås.lock()
        if let v = lager[nøkkel] { lås.unlock(); return v }
        lås.unlock()
        let v = regn()
        lås.lock()
        if lager.count >= tak { lager.removeAll(keepingCapacity: true) }
        lager[nøkkel] = v
        lås.unlock()
        return v
    }
}
