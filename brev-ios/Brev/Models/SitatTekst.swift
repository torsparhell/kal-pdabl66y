import Foundation

/// Sitert historikk i e-post som bare har ren tekst (Tor 9.12.2026: «masse haker og rot og er uleselig»).
/// Mange kjeder har gått gjennom klienter som bryter linjene på nytt, så «>»-merkene havner midt i
/// setningene («totalt :-) > > Med»). Her lages HTML: det nye står som før, og historikken legges i et
/// sitat (`blockquote`) uten hakene, med linjeskift der en ny e-post, en hilsen eller et videresendt
/// hode starter. Da tar `Historikk` resten som for HTML-e-post: «Navn · dato»-hoder, «Signatur …»,
/// skjult historikk i samtaler og «Ryddet av Brev · Vis original». Delt mellom iPhone og Mac.
enum SitatTekst {
    /// Markør i HTML-en så `Historikk.ryddJS` vet at teksten er endret (gir «Vis original»)
    static let markør = "<meta name=\"brev-ren-tekst\">"

    /// HTML for ren tekst med sitert historikk, eller nil når teksten ikke har noen historikk
    static func html(_ tekst: String) -> String? {
        let ren = RenTekst.ryddet(tekst).replacingOccurrences(of: "\r", with: "")
        let linjer = ren.components(separatedBy: "\n")
        guard let i = startPåHistorikk(linjer) else { return nil }
        let delt = delSitat(Array(linjer[i...]))
        var hist = delt.sitat
        let under = delt.under
        // Svar skrevet UNDER sitatet (eller mellom sitatene) er ny tekst og skal vises, mens sitatet
        // skjules – samme hvor avsenderen svarte (Tor 21.12.2026: Egil Dammen svarte under, og svaret
        // forsvant sammen med Tors egen tekst)
        var topp = linjer[..<i].joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        // «Notert! Den 2026-12-05 13:05, skrev Tor Sparhell:» på samme linje: hodet hører til historikken
        if let r = topp.range(of: #"(?:(?:Den|On)\s|\d{1,2}\.\s+[A-Za-zæøåÆØÅ]+\.?,?\s+\d{4})[^\n]{0,160}\b(?:skrev|wrote)\b[^:\n]{0,120}:\s*$"#,
                              options: .regularExpression) {
            hist.insert(String(topp[r.lowerBound...]), at: 0)
            topp = String(topp[..<r.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        let nytt = [topp, under].filter { !$0.isEmpty }.joined(separator: "\n\n")
        let historikk = rydd(hist)
        guard !historikk.isEmpty else { return nil }
        // Bare historikk (f.eks. videresendt uten egen tekst): ryddes, men legges ikke i et sitat,
        // ellers ville alt forsvunnet når historikken skjules i en samtale
        guard !nytt.isEmpty else {
            return markør + "<div style=\"white-space: pre-line\">\(lenk(esc(historikk)))</div>"
        }
        return markør
            + "<div style=\"white-space: pre-wrap\">\(lenk(esc(nytt)))</div>"
            + "<blockquote type=\"cite\" style=\"white-space: pre-line; margin: 14px 0 0; padding: 0 0 0 10px;"
            + " border-left: 2px solid rgba(128,128,128,.35)\">\(lenk(esc(historikk)))</blockquote>"
    }

    /// Som `html`, men mellomlagret per e-post, så regex-ene ikke kjøres hver gang visningen tegnes
    @MainActor private static var cache: [String: String?] = [:]
    @MainActor static func html(id: String, _ tekst: String) -> String? {
        if let ferdig = cache[id] { return ferdig }
        let ut = html(tekst)
        if cache.count > 40 { cache.removeAll() }
        cache[id] = ut
        return ut
    }

    /// Teksten nøyaktig som den kom, for «Vis original»
    static func original(_ tekst: String) -> String {
        "<div style=\"white-space: pre-wrap\">\(lenk(esc(tekst)))</div>"
    }

    /// Skiller sitatet (hodet «… skrev:» og linjene med «>») fra tekst avsenderen har skrevet under
    /// eller mellom sitatene. Gjelder bare sitat med «>»: videresendinger og Outlooks «Fra:»-hoder har
    /// ingen haker, og der er alt under hodet historikk.
    static func delSitat(_ hist: [String]) -> (sitat: [String], under: String) {
        let harHaker = { (l: String) in l.trimmingCharacters(in: .whitespaces).hasPrefix(">") }
        guard hist.contains(where: harHaker) else { return (hist, "") }
        let første = hist[0].trimmingCharacters(in: .whitespaces).lowercased()
        let svarHode = harHaker(hist[0]) || første.hasSuffix("skrev:") || første.hasSuffix("wrote:")
        guard svarHode else { return (hist, "") }
        var sitat: [String] = [], under: [String] = []
        var sistISitat = true
        for (k, linje) in hist.enumerated() {
            let t = linje.trimmingCharacters(in: .whitespaces)
            if k == 0 || harHaker(linje) {
                sitat.append(linje); sistISitat = true
            } else if t.isEmpty {
                if sistISitat { sitat.append(linje) } else { under.append(linje) }
            } else {
                // Et nytt «… skrev:»-hode midt i (sitat i sitatet uten haker) hører til sitatet
                let l = t.lowercased()
                if l.hasSuffix(" skrev:") || l.hasSuffix(" wrote:") { sitat.append(linje); sistISitat = true; continue }
                under.append(linje); sistISitat = false
            }
        }
        return (sitat, under.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines))
    }

    // MARK: - Hvor historikken starter (samme tegn som iPhone-leseren bruker for «Vis historikk»)

    static func startPåHistorikk(_ linjer: [String]) -> Int? {
        let markører = ["-----original message-----", "-----opprinnelig melding-----", "________________________________"]
        for (i, linje) in linjer.enumerated() {
            let t = linje.trimmingCharacters(in: .whitespaces)
            let l = t.lowercased()
            let skrev = (l.hasPrefix("on ") && l.hasSuffix("wrote:")) || (l.hasPrefix("den ") && l.hasSuffix("skrev:"))
                || (l.hasSuffix(" skrev:") && t.count < 200)
            let fra = l.hasPrefix("fra:") && i > 0 && linjer[i - 1].trimmingCharacters(in: .whitespaces).isEmpty
            if skrev || t.hasPrefix(">") || markører.contains(l) || fra || l.hasPrefix("---------- forwarded message") {
                // Bare sitat (ingen ny tekst over) er en videresending: da er alt historikk
                return i
            }
        }
        return nil
    }

    // MARK: - Rydding av historikken

    private static func erstatt(_ s: String, _ mønster: String, _ med: String) -> String {
        s.replacingOccurrences(of: mønster, with: med, options: .regularExpression)
    }

    static func rydd(_ linjer: [String]) -> String {
        // 1. Hakene først på linja bort; linjene innenfor et avsnitt slås sammen (de er brutt på nytt
        //    av klientene underveis), tomme linjer blir avsnitt
        var avsnitt: [String] = []
        var nå: [String] = []
        for linje in linjer {
            let t = erstatt(linje, #"^[\s>]*"#, "").trimmingCharacters(in: .whitespaces)
            if t.isEmpty {
                if !nå.isEmpty { avsnitt.append(nå.joined(separator: " ")); nå = [] }
            } else {
                nå.append(t)
            }
        }
        if !nå.isEmpty { avsnitt.append(nå.joined(separator: " ")) }
        var s = avsnitt.joined(separator: "\n\n")

        // 2. Haker som har havnet midt i teksten («totalt :-) > > Med», «Kasserer >>»)
        s = erstatt(s, #"(?<=\s)>+(?:[ \t]*>+)*[ \t]*"#, "")
        s = erstatt(s, #"(?m)[ \t]+>+[ \t]*$"#, "")
        // Fotnotene til lenker som noen klienter legger inn («Org.nr [1]: …», «www.x.no [2]»)
        s = erstatt(s, #"[ \t]?\[\d{1,2}\](?=[:\s]|$)"#, "")
        s = erstatt(s, #"[ \t]{2,}"#, " ")

        // 3. Ny e-post i kjeden: «Den 2026-11-26 15:04, skrev …:», «On 26. nov. 2026, 14:56 +0100, … wrote:»,
        //    «27. november 2026 kl. 12:04 skrev Asylet:» – på egen linje, med linjeskift etter kolonet
        s = erstatt(s, #"(?<!\bDen)(?<!\bOn)(?<!\n)[ \t]+(?=(?:Den|On)\s[^\n]{0,90}?\b(?:skrev|wrote)\b)"#, "\n\n")
        s = erstatt(s, #"(?<!\bDen)(?<!\n)[ \t]+(?=\d{1,2}\.\s+[A-Za-zæøåÆØÅ]+\.?,?\s+\d{4},?\s+(?:kl\.\s*)?\d{1,2}[:.]\d{2}\s+(?:skrev|wrote)\b)"#, "\n\n")
        s = erstatt(s, #"(\b(?:skrev|wrote)\b[^:\n]{0,120}:)[ \t]+(?=\S)"#, "$1\n")

        // 4. Videresendte hoder: hvert felt på egen linje
        s = erstatt(s, #"[ \t]*(-{5,}\s*(?:Forwarded message|Videresendt melding|Opprinnelig melding|Original Message)\s*-{5,})[ \t]*"#, "\n\n$1\n")
        s = erstatt(s, #"(?<!\n)[ \t]+(?=(?:From|Fra|Date|Dato|Sent|Sendt|Subject|Emne|To|Til|Cc|Kopi):[ \t])"#, "\n")

        // 5. Hilsenen på egen linje, og navnet (opptil to ord med stor forbokstav) på linja under,
        //    så resten av signaturen kan foldes sammen
        let hilsen = #"(Med vennlig hilsen|Vennlig hilsen|Med hilsen|Beste hilsen|Venlig hilsen|Mvh\.?|MVH|Best regards|Kind regards)"#
        s = erstatt(s, #"(?<!\n)[ \t]+(?="# + hilsen + #"\b)"#, "\n\n")
        s = erstatt(s, hilsen + #"[ \t,.!]*[ \t]+((?:[A-ZÆØÅ][\wæøåÆØÅ.-]*[ \t]+)?[A-ZÆØÅ][\wæøåÆØÅ.-]*)(?:[ \t]+(?=\S)|(?=\n|$))"#, "$1\n$2\n")

        s = erstatt(s, #"\n{3,}"#, "\n\n")
        return s.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: - HTML

    private static func esc(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
    }

    /// Nettadresser blir lenker (e-postadressene tar `Historikk.ryddJS`)
    private static func lenk(_ s: String) -> String {
        var ut = erstatt(s, #"(?<![\w/@.])(https?://[^\s<>"]+[^\s<>".,;:!?)\]])"#, "<a href=\"$1\">$1</a>")
        ut = erstatt(ut, #"(?<![\w/@.>"])(www\.[\w-]+(?:\.[\w-]+)+(?:/[^\s<>"]*[^\s<>".,;:!?)\]])?)"#, "<a href=\"https://$1\">$1</a>")
        return ut
    }
}
