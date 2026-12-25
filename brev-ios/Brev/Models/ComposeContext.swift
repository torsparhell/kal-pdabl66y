import Foundation
import SwiftMail

/// Det som skal stå i skrivevinduet når det åpnes (ny, svar eller videresend).
struct ComposeContext: Identifiable {
    let id = UUID()
    /// Nøkkelen kladden lagres under på telefonen (LocalDrafts)
    var draftKey = UUID()
    var accountID: UUID?
    var to = ""
    var cc = ""
    /// Blindkopi (Tor 1.12.2026)
    var bcc = ""
    /// Visningsnavnene fra e-posten det svares på (adresse med små bokstaver → navn), til den sammenfoldede «Til»-linja
    var navn: [String: String] = [:]
    var subject = ""
    var body = ""
    var inReplyTo: MessageID?
    var references: [MessageID] = []
    /// Kladden dette skrivevinduet er åpnet fra (slettes når e-posten sendes eller lagres på nytt)
    var draft: MailItem?
    /// Kladden på serveren når vi bare vet hvor den ligger (åpnet fra Utboks → Rediger)
    var draftRef: DraftRef?
    /// Teksten slik den var i Kladd på serveren da den ble åpnet. Er teksten endret siden, har Tor skrevet
    /// videre lokalt, og utkastet ryddes aldri bort automatisk (se `MailStore.ryddSendteMinimerte`).
    var kladdTekst: String?
    /// Kladden som skal slettes når e-posten sendes eller lagres på nytt
    var serverDraft: DraftRef? { draftRef ?? draft.map { DraftRef(accountID: $0.accountID, uid: $0.uid, folder: $0.folder) } }
    /// Raden i «Fra Claude» utkastet kom fra. Før ble dette utledet av kladdens UID, som byttes når kladden
    /// synkes mens du skriver – da mistet utkastet koblingen (teller, poeng, Angre sending; fe-brev-05).
    var claudeRad: UUID?
    /// Revisjonen av live-kladden vi sist lagret OG så igjen på serveren (X-Brev-Kladd-Rev). Finnes den ikke
    /// der lenger, har en annen enhet tatt over, sendt eller forkastet kladden (fe-brev-04).
    var liveRev: String?
    /// `liveInnhold` da kladden sist ble synket (eller da den ble åpnet fra Kladd). Likt = ingenting nytt å synke.
    var liveSignatur: String?
    /// Kort avtrykk av det som synkes: mottakere, emne, tekst, antall vedlegg og konto
    var liveInnhold: String {
        let alt = "\(to)|\(cc)|\(bcc)|\(subject)|\(body)|\(attachments.count)|\(innlimteBilder.count)|\(accountID?.uuidString ?? "")"
        var h: UInt64 = 0xcbf29ce484222325   // FNV-1a: lik fra gang til gang (hashValue er det ikke)
        for b in alt.utf8 { h ^= UInt64(b); h = h &* 0x100000001b3 }
        return String(h, radix: 16) + "-" + String(alt.utf8.count)
    }
    /// `heltInnhold` da utkastet ble åpnet fra Kladd eller «Fra Claude». Likt = Tor har ikke endret noe (LagtTilSide)
    var apnetInnhold: String?
    /// `liveInnhold` og størrelsen på vedleggene, så et byttet vedlegg også regnes som en endring
    var heltInnhold: String {
        liveInnhold + "-" + String((attachments + innlimteBilder).reduce(0) { $0 + $1.data.count })
    }
    /// Signaturen som står i teksten nå (nil = ikke satt inn ennå)
    var insertedSignature: String?
    /// «Fra» er allerede valgt (ikke bytt til «send fra»-kontoen igjen)
    var accountResolved = false
    /// Vedlegg lagt ved i skrivevinduet
    var attachments: [Attachment] = []
    /// Videresendt e-post: vedleggene hentes med (Tor 01.12.2026). Lastes i skrivevinduet hvis
    /// e-posten ikke var hentet ennå da du trykket Videresend.
    var forwardSource: MailItem?
    var forwardAttachmentsLoaded = false
    /// Svar: e-posten det svares på, og gjøremålet som hukes av når svaret er sendt (Tor 1.12.2026)
    var replyItem: MailItem?
    var completeTaskID: String?
    /// Utkast Tor bestilte fra et gjøremål («Lag utkastet» i Gjøreliste): gjøremålet det hører til. Raden
    /// «Huk av gjøremålet når du sender» vises for det, og det krysses av når e-posten er levert (fl-brev-03).
    var utkastGjoremal: UtkastGjoremal?
    /// Mac: «Svar …»-gjøremålet er slått opp én gang for dette svaret (svaret i e-posten tegnes på nytt når du blar)
    var gjoremalSpurt = false
    /// «Påminn meg hvis ingen svarer» innen dette tidspunktet (Tor 2.12.2026)
    var followUp: Date?
    /// «Send og arkiver»: samtalen det svares på, arkiveres når svaret er sendt
    var archiveAfterSend = false
    /// «Send nå» på utkast-kortet i samtalen (Tor 21.12.2026): skrivevinduet åpnes og sender med en gang, med de
    /// samme sjekkene som Send (vedlegg nevnt, adresser, bilder). Stopper en sjekk, står vinduet åpent med spørsmålet.
    var sendStraks = false
    /// Formatert tekst (fet, kursiv …). Av som standard: ren tekst (Tor 2.12.2026)
    var richText = false
    /// Merket som viktig («!» hos mottakeren, Tor 6.12.2026)
    var viktig = false
    /// Be om lesekvittering (Tor 6.12.2026)
    var lesekvittering = false
    /// HTML-utgaven av teksten når formatering er på
    var richHTML: String? { didSet { richHTMLTekst = body } }
    /// Teksten HTML-utgaven ble laget av. Er teksten endret siden uten at skrivefeltet har laget ny HTML (signaturen
    /// byttes når «Fra» byttes), sendes ikke den gamle HTML-en – mottakeren fikk da den forrige kontoens signatur,
    /// mens ren tekst-utgaven og Sendt viste den nye (kontroll 22.12.2026)
    var richHTMLTekst: String?
    /// Bilder limt inn i teksten (Tor 6.12.2026), sendes som inline-vedlegg med Content-ID
    var innlimteBilder: [Attachment] = []
    /// Alt som sendes med: vanlige vedlegg + bildene inni teksten (bare med formatering på)
    var alleVedlegg: [Attachment] { attachments + (richText ? innlimteBilder : []) }
    /// Sitatet i et svar ligger utenfor teksten du skriver, og vises med en grønn strek under (som Spark),
    /// ikke som «>»-linjer (Tor 2.12.2026). Mottakeren får det som et vanlig sitat.
    var sitatHode: String?
    var sitat: String?
    var sitatHTML: String?
    /// Videresending (Tor 7.12.2026): mottakeren skal få e-posten slik den så ut, ikke Outlooks ren tekst-utgave
    /// med «<tel:…>» og «[cid:…]». Den videresendte delen står i teksten som før, men så lenge du ikke har
    /// endret den (og formatering er av), sendes originalens HTML med bildene (logo, banner) som inline-vedlegg.
    var videresendtHode: String?
    var videresendtTekst: String?
    var videresendtHTML: String?
    var videresendtBilder: [Attachment] = []
    static let videresendMerke = "---------- Videresendt e-post ----------"

    /// Det du har skrevet over den videresendte e-posten, når den videresendte delen er urørt
    private var egenTekstFørVideresending: String? {
        guard !richText, sitat == nil, let tekst = videresendtTekst, videresendtHTML != nil,
              let r = body.range(of: Self.videresendMerke, options: .backwards),
              String(body[r.lowerBound...]) == tekst else { return nil }
        return String(body[..<r.lowerBound])
    }

    /// Bildene i den videresendte e-posten, sendes med når originalens HTML brukes
    var videresendVedlegg: [Attachment] { egenTekstFørVideresending == nil ? [] : videresendtBilder }

    /// Henter HTML og bildene i teksten fra e-posten som videresendes
    mutating func settVideresendt(_ message: Message) {
        guard let html = message.htmlBody, !html.isEmpty else { return }
        videresendtHTML = html
        videresendtBilder = message.cids.compactMap { part in
            guard let cid = part.contentId?.trimmingCharacters(in: CharacterSet(charactersIn: "<> ")), !cid.isEmpty,
                  html.contains("cid:" + cid), let data = part.decodedData() else { return nil }
            let type = part.contentType.split(separator: ";").first.map {
                String($0).trimmingCharacters(in: .whitespaces)
            } ?? "application/octet-stream"
            return Attachment(filename: part.suggestedFilename, mimeType: type, data: data, contentID: cid, isInline: true)
        }
    }

    /// Innholdet i <body> (med stilene fra <head>), så det kan ligge inni vår egen HTML
    static func htmlInnhold(_ html: String) -> String {
        let stiler = (try? NSRegularExpression(pattern: #"<style[^>]*>[\s\S]*?</style>"#, options: .caseInsensitive))
            .map { re in re.matches(in: html, range: NSRange(html.startIndex..., in: html))
                .compactMap { treff in Range(treff.range, in: html).map { r in String(html[r]) } }.joined() } ?? ""
        if let re = try? NSRegularExpression(pattern: #"<body[^>]*>([\s\S]*)</body>"#, options: .caseInsensitive),
           let m = re.firstMatch(in: html, range: NSRange(html.startIndex..., in: html)),
           let r = Range(m.range(at: 1), in: html) {
            return stiler + String(html[r])
        }
        return html
    }

    /// Teksten som sendes som ren tekst: det du skrev + sitatet med «> » (standard for ren tekst)
    var fulltekst: String {
        // Bilder i teksten står som [Bilde] i ren tekst-utgaven, som «[image: …]» i Gmail
        let body = body.replacingOccurrences(of: "\u{FFFC}", with: "[Bilde]")
        guard let sitat, let sitatHode else { return body }
        let sitert = sitat.components(separatedBy: .newlines).map { "> " + $0 }.joined(separator: "\n")
        return body + "\n\n" + sitatHode + "\n" + sitert
    }

    /// HTML-utgaven som sendes: det du skrev, og sitatet i en blockquote med grønn strek. nil = bare ren tekst.
    var epostHTML: String? {
        if let egenTekst = egenTekstFørVideresending, let html = videresendtHTML, let hode = videresendtHode {
            let tekst = RikTekst.escape(egenTekst.replacingOccurrences(of: "\u{FFFC}", with: ""))
                .replacingOccurrences(of: "\n", with: "<br>")
            return "<div style=\"font-family: -apple-system, Helvetica, Arial, sans-serif\">" + tekst + "</div>"
                + "<div style=\"font-family: -apple-system, Helvetica, Arial, sans-serif; color: #6b7280\">"
                + RikTekst.escape(hode).replacingOccurrences(of: "\n", with: "<br>") + "</div><br>"
                + Self.htmlInnhold(html)
        }
        let egen: String? = richText ? ((richHTMLTekst == body ? richHTML : nil) ?? htmlFraTekst) : nil
        guard let sitat, let sitatHode else { return egen }
        let tekst = egen ?? RikTekst.escape(body.replacingOccurrences(of: "\u{FFFC}", with: "")).replacingOccurrences(of: "\n", with: "<br>")
        // HTML fra originalen brukes når den ikke peker på bilder vi ikke sender med
        let innhold = sitatHTML.flatMap { $0.contains("cid:") ? nil : $0 }
            // Linjeskift som <br>, ikke «white-space: pre-wrap»: Outlook dropper den stilen når det siterer
            // svaret videre, og da ble hele historikken én klump hos mottakerne (Tor 7.12.2026)
            ?? "<div>" + RikTekst.escape(sitat.replacingOccurrences(of: "\r\n", with: "\n"))
                .replacingOccurrences(of: #"\n{3,}"#, with: "\n\n", options: .regularExpression)
                .replacingOccurrences(of: "\n", with: "<br>") + "</div>"
        return "<div style=\"font-family: -apple-system, Helvetica, Arial, sans-serif\">" + tekst + "</div><br>"
            + "<div style=\"color: #6b7280\">" + RikTekst.escape(sitatHode) + "</div>"
            + "<blockquote type=\"cite\" style=\"margin: 6px 0 0 0; padding-left: 12px; border-left: 3px solid #34c759\">"
            + innhold + "</blockquote>"
    }

    /// HTML laget av teksten når skrivevinduet ikke har laget den ennå (kladd lagret uten nett):
    /// bildene på plassene der teksten har U+FFFC
    var htmlFraTekst: String? {
        guard !innlimteBilder.isEmpty else { return nil }
        var rest = innlimteBilder[...]
        var ut = ""
        for (n, del) in body.components(separatedBy: "\u{FFFC}").enumerated() {
            if n > 0, let fil = rest.popFirst() {
                ut += "<img src=\"cid:\(fil.contentID ?? "")\" alt=\"\(RikTekst.escape(fil.filename))\" style=\"max-width:100%;height:auto\">"
            }
            ut += RikTekst.escape(del).replacingOccurrences(of: "\n", with: "<br>")
        }
        return "<div style=\"font-family:-apple-system,Helvetica,Arial,sans-serif;font-size:14px;line-height:1.4\">\(ut)</div>"
    }

    /// Åpner en lagret kladd for videre redigering
    static func fromDraft(_ item: MailItem, _ message: Message?) -> ComposeContext {
        var c = ComposeContext(accountID: item.accountID)
        c.to = MailItem.all(item.info.toAddresses).map(\.address).joined(separator: ", ")
        c.cc = MailItem.all(item.info.ccAddresses).map(\.address).joined(separator: ", ")
        // Blindkopien lagres i kladden (Bcc-linja) og skal være med når kladden åpnes igjen (gk-brev-30)
        c.bcc = MailItem.all(item.info.bccAddresses).map(\.address).joined(separator: ", ")
        c.husk(MailItem.all(item.info.toAddresses))
        c.subject = item.info.subject ?? ""
        c.body = utenGoogleOmdirigering(bodyText(message))
        c.kladdTekst = c.body
        // Et svar lagt som kladd skal fortsatt henge i samtalen hos mottakeren når det sendes (gj-b05-04)
        c.inReplyTo = item.info.inReplyTo
        c.references = item.info.references ?? []
        if c.references.isEmpty, let svarPå = item.info.inReplyTo { c.references = [svarPå] }
        c.draft = item
        c.insertedSignature = ""
        c.accountResolved = true
        if let message { c.hentFiler(fraKladd: message) }
        // Kladden ble synket mens den ble skrevet (på denne eller den andre enheten): fortsett på den samme
        // nøkkelen, så det blir én kladd og ikke to som skriver over hverandre (fe-brev-04)
        if let nøkkel = item.info.additionalFields?["x-brev-kladd"]?.trimmingCharacters(in: .whitespacesAndNewlines),
           let id = UUID(uuidString: nøkkel) {
            c.draftKey = id
        }
        return c
    }

    /// Gmail-koblingen Claude lager kladder med, gjør alle lenker om til Google-viderekoblinger
    /// (www.google.com/url?q=<lenke>&source=gmail&ust=…&sa=E). Safari stopper dem med «Redirect Notice»,
    /// og mottakerne får den samme lange lenken (Tor 18.12.2026). Her blir de til den ekte adressen igjen.
    static func utenGoogleOmdirigering(_ tekst: String) -> String {
        guard tekst.contains("google.com/url?") else { return tekst }
        let mønster = #"https?://(?:www\.)?google\.com/url\?(?:[^\s"<>]*?&)?q=([^&\s"<>]+)[^\s"<>]*"#
        guard let rx = try? NSRegularExpression(pattern: mønster) else { return tekst }
        let ns = tekst as NSString
        var ut = tekst
        for treff in rx.matches(in: tekst, range: NSRange(location: 0, length: ns.length)).reversed() {
            let mål = ns.substring(with: treff.range(at: 1))
            let ekte = (mål.removingPercentEncoding ?? mål)
            guard ekte.hasPrefix("http://") || ekte.hasPrefix("https://"),
                  let r = Range(treff.range, in: ut) else { continue }
            // Lenker uten https i teksten får https (Google legger på http://)
            ut.replaceSubrange(r, with: ekte.hasPrefix("http://docs.google.com") ? "https://" + ekte.dropFirst(7) : ekte)
        }
        return ut
    }

    /// Vedlegg og bilder i teksten fra en kladd på serveren (Tor 6.12.2026: kladder skal ta vare på bildene).
    /// Bilder HTML-en viser med cid: settes inn igjen der ren tekst-utgaven har «[Bilde]».
    mutating func hentFiler(fraKladd message: Message) {
        let html = message.htmlBody ?? ""
        var inni: [(plass: String.Index, fil: Attachment)] = []
        func mime(_ part: MessagePart) -> String {
            part.contentType.split(separator: ";").first.map { String($0).trimmingCharacters(in: .whitespaces) }
                ?? "application/octet-stream"
        }
        var brukt = Set<String>()
        for part in message.cids {
            guard let cid = part.contentId?.trimmingCharacters(in: CharacterSet(charactersIn: "<> ")), !cid.isEmpty,
                  mime(part).hasPrefix("image/"), let r = html.range(of: "cid:" + cid),
                  let data = part.decodedData() else { continue }
            brukt.insert(cid)
            inni.append((r.lowerBound, Attachment(filename: part.suggestedFilename, mimeType: mime(part), data: data,
                                                  contentID: cid, isInline: true)))
        }
        for part in message.attachments {
            if let cid = part.contentId?.trimmingCharacters(in: CharacterSet(charactersIn: "<> ")), brukt.contains(cid) { continue }
            guard let data = part.decodedData() else { continue }
            attachments.append(Attachment(filename: part.suggestedFilename, mimeType: mime(part), data: data))
        }
        settInnBilder(inni.sorted { $0.plass < $1.plass }.map { $0.fil })
    }

    /// Setter bildene inni teksten igjen der ren tekst-utgaven har «[Bilde]» (kladd fra serveren,
    /// eller e-post fra Utboks som åpnes for retting – Tor 8.12.2026: «sendte på nytt, men uten bilder»)
    mutating func settInnBilder(_ bilder: [Attachment]) {
        guard !bilder.isEmpty else { return }
        innlimteBilder = bilder
        richText = true
        richHTML = nil   // skrivevinduet lager HTML-en på nytt med bildene
        // «[Bilde]» i ren tekst-utgaven er plassene; mangler de, havner bildene til slutt
        var tekst = body
        for _ in innlimteBilder {
            if let r = tekst.range(of: "[Bilde]") {
                tekst.replaceSubrange(r, with: "\u{FFFC}")
            } else {
                tekst += "\n\u{FFFC}"
            }
        }
        body = tekst
    }

    private mutating func husk(_ adresser: [EmailAddress]) {
        for a in adresser { if let n = NameBook.headerName(a) { navn[a.address.lowercased()] = n } }
    }

    static func new(accountID: UUID?) -> ComposeContext {
        ComposeContext(accountID: accountID)
    }

    /// En e-postadresse trykket i en e-post (mailto:) åpnes som ny e-post i Brev, ikke i Apples Mail (Tor 7.12.2026).
    /// Tar med til, kopi, emne og tekst fra lenka. Kontoen er den e-posten kom til.
    static func fraMailto(_ url: URL, accountID: UUID?) -> ComposeContext? {
        guard url.scheme?.lowercased() == "mailto" else { return nil }
        var c = ComposeContext(accountID: accountID)
        let deler = URLComponents(url: url, resolvingAgainstBaseURL: false)
        c.to = (deler?.path ?? "").removingPercentEncoding ?? deler?.path ?? ""
        for q in deler?.queryItems ?? [] {
            let v = q.value ?? ""
            switch q.name.lowercased() {
            case "to": c.to = [c.to, v].filter { !$0.isEmpty }.joined(separator: ", ")
            case "cc": c.cc = v
            case "bcc": c.bcc = v   // før forsvant blindkopien stille (gk-brev-3-27)
            case "subject": c.subject = v
            case "body": c.body = v
            default: break
            }
        }
        return c
    }

    static func reply(_ item: MailItem, _ message: Message?, all: Bool) -> ComposeContext {
        var c = ComposeContext(accountID: item.accountID)
        // Din egen e-post: til dem du sendte den til (Tor 9.12.2026)
        c.to = item.svarTil.map(\.address).joined(separator: ", ")
        if c.to.isEmpty { c.to = item.senderAddress }
        if all {
            // Uten deg selv og uten dem svaret alt går til (Tor 2.12.2026)
            c.cc = item.andreMottakere.map(\.address).joined(separator: ", ")
        }
        c.husk(item.svarTil + (all ? item.andreMottakere : []))
        if let avsender = item.senderName.isEmpty || item.senderName.contains("@") ? nil : item.senderName {
            c.navn[item.senderAddress.lowercased()] = c.navn[item.senderAddress.lowercased()] ?? avsender
        }
        c.subject = Emne.svar(item.subject)
        c.body = ""
        c.sitatHode = "\(DateText.long.string(from: item.date)) skrev \(item.senderName):"
        c.sitat = bodyText(message)
        c.sitatHTML = message?.htmlBody.flatMap { $0.isEmpty ? nil : $0 }
        c.inReplyTo = item.info.messageId
        c.references = (item.info.references ?? []) + [item.info.messageId].compactMap { $0 }
        c.replyItem = item
        return c
    }

    static func forward(_ item: MailItem, _ message: Message?) -> ComposeContext {
        var c = ComposeContext(accountID: item.accountID)
        c.subject = Emne.videresend(item.subject)
        let hode = """
        \(videresendMerke)
        Fra: \(item.senderName) <\(item.senderAddress)>
        Dato: \(DateText.long.string(from: item.date))
        Emne: \(item.subject)
        """
        let tekst = hode + "\n\n" + bodyText(message)
        c.body = "\n\n" + tekst
        c.videresendtHode = hode
        c.videresendtTekst = tekst
        c.forwardSource = item
        if let message {
            c.settVideresendt(message)
            c.attachments = forwardAttachments(message)
            c.forwardAttachmentsLoaded = true
        }
        return c
    }

    /// Vedleggene i e-posten som videresendes (ikke bilder som bare ligger inne i teksten)
    static func forwardAttachments(_ message: Message) -> [Attachment] {
        let html = message.htmlBody ?? ""
        return message.attachments.compactMap { part in
            if part.disposition?.lowercased() == "inline", part.contentId != nil, part.filename == nil { return nil }
            // Bilder som står inni teksten (logo, banner) følger med HTML-en, ikke som vedlegg
            if let cid = part.contentId?.trimmingCharacters(in: CharacterSet(charactersIn: "<> ")), !cid.isEmpty,
               html.contains("cid:" + cid) { return nil }
            guard let data = part.decodedData() else { return nil }
            let type = part.contentType.split(separator: ";").first.map {
                String($0).trimmingCharacters(in: .whitespaces)
            } ?? "application/octet-stream"
            return Attachment(filename: part.suggestedFilename, mimeType: type, data: data)
        }
    }

    static func bodyText(_ message: Message?) -> String {
        guard let message else { return "" }
        return message.textBody.map(RenTekst.ryddet) ?? message.htmlBody.map(HTMLText.plain) ?? ""
    }

}

/// Hvor en kladd ligger på serveren
/// Gjøremålet et utkast fra Claude ble bestilt fra (id og tittel fra `brev_claude_utkast_liste`)
struct UtkastGjoremal: Codable, Hashable, Sendable {
    let id: String
    let tittel: String
}

struct DraftRef: Codable, Hashable, Sendable {
    var accountID: UUID
    var uid: UInt32
    var folder: String
}

/// «Legg ved»-ord i teksten du har skrevet selv (ikke i sitatet) – til advarselen om manglende vedlegg (Tor 1.12.2026)
enum AttachmentHint {
    private static let words = ["vedlagt", "vedlegg", "vedlegger", "legger ved", "lagt ved", "ligger ved", "følger ved",
                                "se ved", "attached", "attachment", "attaching", "enclosed", "bifogad", "bilaga"]

    static func mentions(subject: String, body: String, signature: String?) -> Bool {
        var own = body
        if let sig = signature, !sig.isEmpty { own = own.replacingOccurrences(of: sig, with: "") }
        // Bare det du har skrevet: kutt ved sitatet eller den videresendte e-posten
        for marker in [ComposeContext.videresendMerke, "\n> "] {
            if let r = own.range(of: marker) { own = String(own[..<r.lowerBound]) }
        }
        if let r = own.range(of: #"\n[^\n]* skrev [^\n]*:\n"#, options: .regularExpression) {
            own = String(own[..<r.lowerBound])
        }
        let text = (subject + " " + own).lowercased()
        return words.contains { text.contains($0) }
    }
}

/// Forslagene i «Send senere» (Tor 1.12.2026), som i Spark og Apple Mail
enum SendLater {
    struct Choice { let title: String; let icon: String; let date: Date }

    static func choices(now: Date = Date()) -> [Choice] {
        let cal = Calendar.current
        func at(_ day: Date, _ hour: Int) -> Date { cal.date(bySettingHour: hour, minute: 0, second: 0, of: day) ?? day }
        let f = DateFormatter()
        f.locale = Locale(identifier: "nb_NO")
        f.dateFormat = "EEEE HH:mm"
        var list: [Choice] = [Choice(title: "Om 1 time", icon: "clock", date: now.addingTimeInterval(3600))]
        let evening = at(now, 18)
        if evening.timeIntervalSince(now) > 3600 { list.append(Choice(title: "I kveld kl. 18", icon: "moon", date: evening)) }
        if let tomorrow = cal.date(byAdding: .day, value: 1, to: now) {
            list.append(Choice(title: "I morgen kl. 08", icon: "sunrise", date: at(tomorrow, 8)))
        }
        // Mandag morgen (neste mandag, ikke i morgen)
        if let monday = cal.nextDate(after: cal.date(byAdding: .day, value: 1, to: now) ?? now,
                                     matching: DateComponents(weekday: 2), matchingPolicy: .nextTime) {
            let d = at(monday, 8)
            list.append(Choice(title: f.string(from: d).capitalized, icon: "calendar", date: d))
        }
        return list
    }

    static func defaultCustom() -> Date {
        let cal = Calendar.current
        let tomorrow = cal.date(byAdding: .day, value: 1, to: Date()) ?? Date()
        return cal.date(bySettingHour: 8, minute: 0, second: 0, of: tomorrow) ?? tomorrow
    }
}

/// Et vedlegg i skrivevinduet med stabil ID (filnavn, størrelse og nummer for dubletter), så fjern-knappen
/// aldri treffer feil vedlegg når lista endres (feiljakt b09-13, 12.12.2026)
struct VedleggRad: Identifiable {
    let id: String
    let indeks: Int
    let fil: Attachment

    static func liste(_ filer: [Attachment]) -> [VedleggRad] {
        var sett: [String: Int] = [:]
        return filer.enumerated().map { i, fil in
            let nøkkel = "\(fil.filename)|\(fil.data.count)"
            let n = sett[nøkkel, default: 0]
            sett[nøkkel] = n + 1
            return VedleggRad(id: "\(nøkkel)#\(n)", indeks: i, fil: fil)
        }
    }

    /// Skriver vedleggene til midlertidige filer (én mappe per vedlegg, så like filnavn ikke overskriver
    /// hverandre) utenfor hovedtråden, så skrivevinduet ikke henger med store vedlegg (gk-brev-32, 13.12.2026).
    /// Gir alle filene og den som ble trykket.
    static func skrivTilDisk(_ filer: [Attachment], rot: URL, valgt index: Int) async -> (alle: [URL], valgt: URL?) {
        await Task.detached(priority: .userInitiated) { () -> (alle: [URL], valgt: URL?) in
            try? FileManager.default.removeItem(at: rot)
            var urler: [URL] = []
            var valgt: URL?
            for (i, fil) in filer.enumerated() {
                var navn = (fil.filename as NSString).lastPathComponent
                if navn.isEmpty || navn == "." || navn == ".." { navn = "Vedlegg" }
                let mappe = rot.appendingPathComponent("\(i)", isDirectory: true)
                try? FileManager.default.createDirectory(at: mappe, withIntermediateDirectories: true)
                let url = mappe.appendingPathComponent(navn)
                guard (try? fil.data.write(to: url, options: .atomic)) != nil else { continue }
                urler.append(url)
                if i == index { valgt = url }
            }
            return (urler, valgt)
        }.value
    }

    /// Fjerner vedlegget med denne ID-en (regnet ut på nytt fra lista slik den er nå)
    static func fjern(_ id: String, fra filer: inout [Attachment]) {
        guard let rad = liste(filer).first(where: { $0.id == id }) else { return }
        filer.remove(at: rad.indeks)
    }
}
