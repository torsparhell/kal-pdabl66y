import Foundation
import PDFKit
import Felles

/// «Send til Fiken» (Tor 1.12.2026): fakturaer videresendes med vedleggene til NLF Oslo sin
/// Fiken-adresse (settes i Innstillinger → Fiken). Brev husker hva som er sendt og hva du har sagt
/// ikke er en faktura.
/// Claude Haiku sin vurdering av om en e-post skal til Fiken (Edge-funksjonen brev-fiken-sjekk, Tor 21.12.2026).
/// Svaret lagres i databasen (brev_fiken_vurdering) og her på enheten, så hver e-post vurderes én gang.
/// Bare e-post til kasserer-kontoen leses (Tor 22.12.2026: «bare les fakturaer fra kasserer»), og bare når den har
/// vedlegg, fakturalenke eller ord som tyder på en regning.
@MainActor
final class FikenVurdering: ObservableObject {
    static let delt = FikenVurdering()

    struct Svar: Codable, Equatable {
        let til_fiken: Bool
        let type: String?
        let sikker: Bool?
        let hytte: String?
        let videre_til_hytte: Bool?
        let grunn: String?
        /// Vedlegget var ikke lest på serveren ennå: gjelder bare til Brev startes på nytt, så spørres det igjen
        var forelopig: Bool?
    }

    private static let lagerNøkkel = "brev.fiken.vurdering"
    @Published private(set) var svar: [String: Svar] = {
        guard let data = UserDefaults.standard.data(forKey: lagerNøkkel),
              let lagret = try? JSONDecoder().decode([String: Svar].self, from: data) else { return [:] }
        return lagret
    }()
    /// Haiku svarte ikke (nett, kvote): ordsjekken brukes for disse
    private(set) var feilet: Set<String> = []
    private var bestilt: Set<String> = []
    private var køen = 0

    /// Verdt et KI-kall? Bare e-post som kan være et bilag.
    func kandidat(_ item: MailItem) -> Bool {
        guard item.folder == "INBOX" || item.folder.lowercased().contains("all") else { return false }
        guard Fiken.erKasserer(item) else { return false }
        return Fiken.harBildeEllerPDF(item) || FikenLenkefaktura.gjelder(item)
            || Fiken.erKontingentfordeling(item) || Fiken.ordsjekk(item)
    }

    func bestill(_ item: MailItem) {
        let k = Fiken.key(item)
        guard svar[k] == nil, !bestilt.contains(k), køen < 6 else { return }
        bestilt.insert(k)
        køen += 1
        let konto = MailStore.aktiv?.accounts.account(item.accountID)?.email ?? ""
        let kropp: [String: Any] = [
            "nokkel": k,
            "message_id": item.info.messageId?.description ?? "",
            "konto": konto,
            "fra": "\(item.senderName) <\(item.senderAddress)>",
            "til": MailItem.all(item.info.toAddresses).map(\.address).joined(separator: ", "),
            "emne": item.subject,
            "filnavn": item.info.parts.compactMap(\.filename).joined(separator: ", "),
            "tekst": MailStore.aktiv?.lagretTekst(item) ?? item.preview ?? "",
        ]
        Task {
            defer { køen -= 1 }
            if let s = await Self.spør(kropp) {
                svar[k] = s
                lagre()
            } else {
                feilet.insert(k)
                bestilt.remove(k)
                objectWillChange.send()
            }
            MailStore.aktiv?.objectWillChange.send()
        }
    }

    private func lagre() {
        var alle = svar.filter { $0.value.forelopig != true }
        if alle.count > 3000 { alle = Dictionary(uniqueKeysWithValues: alle.prefix(3000).map { ($0.key, $0.value) }) }
        if let data = try? JSONEncoder().encode(alle) { UserDefaults.standard.set(data, forKey: Self.lagerNøkkel) }
    }

    private static func spør(_ kropp: [String: Any]) async -> Svar? {
        guard let tilgang = await GjorelisteInnlogging.tilgang(),
              let url = URL(string: Secrets.supabaseURL + "/functions/v1/brev-fiken-sjekk") else { return nil }
        var req = URLRequest(url: url, timeoutInterval: 30)
        req.httpMethod = "POST"
        req.setValue(Secrets.supabaseAnonKey, forHTTPHeaderField: "apikey")
        req.setValue("Bearer " + tilgang, forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try? JSONSerialization.data(withJSONObject: kropp)
        do {
            let (data, res) = try await URLSession.shared.data(for: req)
            let kode = (res as? HTTPURLResponse)?.statusCode ?? 0
            guard (200..<300).contains(kode) else {
                Feillogg.logg("fiken-sjekk", "Haiku-sjekken for Fiken svarte \(kode)",
                              detaljer: ["tjeneste": "Claude (Fiken-sjekk)", "kode": "\(kode)", "svar": String(decoding: data.prefix(300), as: UTF8.self)])
                return nil
            }
            return try JSONDecoder().decode(Svar.self, from: data)
        } catch {
            Feillogg.logg("fiken-sjekk", "Haiku-sjekken for Fiken feilet", feil: error)
            return nil
        }
    }
}

enum Fiken {
    private static let sentKey = "brev.fiken.sendt"
    private static let dismissedKey = "brev.fiken.ikkeFaktura"

    /// Fast nøkkel for e-posten (Message-ID om den finnes, ellers Brevs egen id)
    static func key(_ item: MailItem) -> String { item.info.messageId?.description ?? item.id }

    /// Bare kasserer-kontoen leses for fakturaer. På de andre kontoene kan Tor selv velge «Send til Fiken» i menyen.
    static func erKassererkonto(_ epost: String?) -> Bool { epost?.lowercased() == "kasserer@oslo.lokmann.no" }

    @MainActor
    static func erKasserer(_ item: MailItem) -> Bool {
        erKassererkonto(MailStore.aktiv?.accounts.account(item.accountID)?.email)
    }

    /// Skal «Send til Fiken» vises? Claude Haiku avgjør (Tor 21.12.2026: «slutt med den maskinelle sjekken og ta
    /// det via api calls»). Ordsjekken under (`ordsjekk`) brukes bare som reserve når Haiku ikke svarer.
    /// Mens Haiku leser, vises ingen knapp – langt trykk → Send til Fiken virker alltid.
    @MainActor
    static func looksLikeInvoice(_ item: MailItem) -> Bool {
        guard erKasserer(item), !isDismissed(item) else { return false }
        guard !sendtAvMegTilAndre(item) else { return false }
        let v = FikenVurdering.delt
        if let svar = v.svar[key(item)] {
            // Usikker: begge valgene vises (Send til Fiken og hytta), Tor avgjør
            return svar.til_fiken || svar.sikker == false
        }
        if v.kandidat(item) {
            if v.feilet.contains(key(item)) { return ordsjekk(item) }
            v.bestill(item)
        }
        return false
    }

    /// Haiku mener e-posten skal videre til en hyttekomité (Lillebu/Granholtet) – foreslås, Tor avgjør
    @MainActor
    static func hytte(_ item: MailItem) -> String? {
        guard erKasserer(item), !isDismissed(item), let svar = FikenVurdering.delt.svar[key(item)], let h = svar.hytte else { return nil }
        return (svar.videre_til_hytte == true || svar.sikker == false) ? h : nil
    }

    /// Den gamle ordsjekken: PDF-vedlegg og ord som tyder på en faktura. Bare reserve når Haiku ikke svarer.
    static func ordsjekk(_ item: MailItem) -> Bool {
        guard !isDismissed(item) else { return false }
        guard !sendtAvMegTilAndre(item) else { return false }
        // Signerte protokoller, referater, sakslister o.l. er aldri regninger (Tor 10.12.2026)
        guard !erDokumentIkkeFaktura(item) else { return false }
        if erKontingentfordeling(item) || erUtgiftsdekning(item) { return true }
        // Faktura som nettside med lenke til PDF-en, f.eks. fra Fiken (Tor 7.12.2026)
        if FikenLenkefaktura.gjelder(item) { return true }
        // Kvittering/utlegg med bilde eller PDF, også med rare filnavn og skrivefeil (Tor 16.12.2026: «Kvitering middag,
        // valgkomite. Kr 2322. Kontonr: …» med et bilde som vedlegg fikk ingen Fiken-knapp)
        if erKvittering(item) { return true }
        let hasPDF = item.info.parts.contains { part in
            (part.filename?.lowercased().hasSuffix(".pdf") ?? false)
                || part.contentType.lowercased().hasPrefix("application/pdf")
        }
        guard hasPDF else { return false }
        // Skannet PDF der tekstgjenkjenningen på enheten fant faktura-ord (Tor 8.12.2026)
        if erSkannetFaktura(item) { return true }
        let text = (item.subject + " " + (item.preview ?? "")).lowercased()
        if ["faktura", "invoice", "regning", "forfall", "betalingsfrist", "kreditnota"].contains(where: text.contains) {
            return true
        }
        // «kid» bare som helt ord – ikke «Skidagen» o.l. (feiljakt 2026-12-07-gj-b05-07)
        return text.range(of: #"\bkid\b"#, options: .regularExpression) != nil
    }

    /// Bilde eller PDF i vedleggene – ut fra innholdstypen, siden filnavnet kan være maskinlaget («…templateTenant»)
    static func harBildeEllerPDF(_ item: MailItem) -> Bool {
        item.info.parts.contains { part in
            let type = part.contentType.lowercased()
            let navn = (part.filename ?? "").lowercased()
            let disp = part.disposition?.lowercased()
            guard disp == "attachment" || (part.filename != nil && disp != "inline") else { return false }
            return type.hasPrefix("image/") || type.hasPrefix("application/pdf")
                || [".pdf", ".jpg", ".jpeg", ".png", ".heic", ".heif"].contains(where: navn.hasSuffix)
        }
    }

    /// Kvittering eller utlegg noen vil ha dekket: ord i emnet/teksten (også vanlige skrivefeil) og et bilde eller en PDF
    static func erKvittering(_ item: MailItem) -> Bool {
        guard harBildeEllerPDF(item) else { return false }
        let tekst = (item.subject + " " + (item.preview ?? "")).lowercased()
        return ["kvittering", "kvitering", "kvitteringer", "utlegg", "refusjon", "kontonr", "kontonummer",
                "tilbakebetal", "receipt"].contains(where: tekst.contains)
    }

    /// Møtedokumenter og signeringsvarsler (Adobe Acrobat Sign «Fullført: …», DocuSign o.l.) er ikke regninger, selv
    /// om PDF-en snakker om fakturaer og kontonumre (Tor 10.12.2026: «En signert protokoll er ikke en regning»).
    /// Står «faktura», «regning», «kvittering» o.l. i emnet eller filnavnet, gjelder det likevel som faktura.
    static func erDokumentIkkeFaktura(_ item: MailItem) -> Bool {
        let emne = item.subject.lowercased()
        let filer = item.info.parts.compactMap(\.filename).joined(separator: " ").lowercased()
        let tekst = emne + " " + filer
        if ["faktura", "invoice", "kreditnota", "regning", "kvittering", "kvitering", "utlegg", "kontingentfordeling"]
            .contains(where: tekst.contains) { return false }
        let dokumentord = ["protokoll", "referat", "saksliste", "sakspapir", "innkalling", "vedtekt",
                           "årsberetning", "årsmelding", "styremøte", "forretningsutvalg", "signert", "signed",
                           "kontrakt", "fullmakt"]
        if dokumentord.contains(where: tekst.contains) { return true }
        // Grunnlag for viderefakturering (Tor 11.12.2026: «Listekurs 14–15. oktober» fra studieutvalget med
        // deltakerliste og kursprogram – «Vi vil viderefakturere utgiftene …»). Det er info til Tors egen
        // viderefakturering i Regnskap, ikke en regning å betale. «viderefakturere» inneholder «faktura».
        let grunnlag = ["deltakerliste", "deltagerliste", "kursprogram", "oppmøteliste", "oppmøte"]
        let brodtekst = (item.preview ?? "").lowercased()
        if brodtekst.contains("viderefakturer") || grunnlag.contains(where: tekst.contains) { return true }
        let signering = ["fullført:", "completed:", "signert:", "signed:"]
        if signering.contains(where: emne.hasPrefix) { return true }
        let fra = item.senderAddress.lowercased()
        return ["echosign", "adobesign", "docusign", "signicat", "penneo", "verified.eu"].contains(where: fra.contains)
    }

    /// E-post du selv har sendt til andre (i Sendt, eller kopien i en samtale) er ikke en faktura som skal til
    /// Fiken – f.eks. EHF-PDF-en videresendt til kassereren på Granholtet (Tor 7.12.2026). Sendt til deg selv teller ikke.
    static func sendtAvMegTilAndre(_ item: MailItem) -> Bool {
        let egne = MailItem.egneAdresser
        guard egne.contains(item.senderAddress.lowercased()) else { return false }
        let mottakere = MailItem.all(item.info.toAddresses) + MailItem.all(item.info.ccAddresses)
        return !mottakere.contains { egne.contains($0.address.lowercased()) }
    }

    /// Søknad om utgiftsdekning: reiseregning/utlegg med skjema + kvitteringer (Tor 7.12.2026: «i Brev skal det bare
    /// stå at det skal sendes til Fiken. Mens i Regnskap som mottar den må den da forstå det som ett kjøp»).
    /// Brev sender den som vanlig og merker den i Supabase (regnskap_soknad_ny), så Regnskap viser filene som én søknad.
    static func erUtgiftsdekning(_ item: MailItem) -> Bool {
        guard !sendtAvMegTilAndre(item), item.info.messageId != nil else { return false }
        let filer = item.info.parts.compactMap(\.filename).filter { navn in
            let n = navn.lowercased()
            return n.hasSuffix(".pdf") || n.hasSuffix(".jpg") || n.hasSuffix(".jpeg") || n.hasSuffix(".png") || n.hasSuffix(".heic")
        }
        guard filer.count >= 2 else { return false }
        let tekst = (item.subject + " " + (item.preview ?? "") + " " + filer.joined(separator: " ")).lowercased()
        return ["reiseregning", "utlegg", "kvittering", "refusjon", "utgiftsdekning", "mine utgifter", "reiseutgift"]
            .contains { tekst.contains($0) }
    }

    /// Kontingentfordelingen fra forbundet (en i forbundet, «KONTINGENTFORDELING OKTOBER.pdf», Tor 6.12.2026):
    /// bilaget til kontingentinnbetalingen fra forbundet. Sendes til Fiken som en faktura, og Brev legger
    /// i tillegg Oslo-beløpet i Supabase (regnskap_bilag_kobling) så Regnskap velger bilaget på banklinja.
    static func erKontingentfordeling(_ item: MailItem) -> Bool {
        let fra = item.senderAddress.lowercased()
        // Nøyaktig domene og ingen falsk-avsender-advarsel (feiljakt 2026-12-07-gj-b05-02)
        guard fra.hasSuffix("@lokmann.no") || fra.hasSuffix(".lokmann.no"), item.avsenderAdvarsel == nil else { return false }
        let tekst = (item.subject + " " + item.info.parts.compactMap(\.filename).joined(separator: " ")).lowercased()
        return tekst.contains("kontingentfordeling") || tekst.contains("kontingent fordeling")
    }

    /// Beløpet på Oslo-linja i fordelingen (Forening utbetaling – siste beløp på linja «… FORENING OSLO»)
    static func osloBelop(iPDF data: Data) -> Double? {
        guard let doc = PDFDocument(data: data) else { return nil }
        var tekst = ""
        for i in 0..<doc.pageCount { tekst += (doc.page(at: i)?.string ?? "") + "\n" }
        return osloBelop(iTekst: tekst)
    }

    /// Teksten fra Oslo-navnet og fram til neste forening; PDF-teksten kan komme linje for linje eller celle for celle
    static func osloBelop(iTekst tekst: String) -> Double? {
        let enkel = tekst.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
        guard let start = enkel.range(of: "FORENING OSLO", options: .caseInsensitive) else { return nil }
        var del = String(enkel[start.upperBound...])
        if let neste = del.range(of: "FORENING", options: .caseInsensitive) { del = String(del[..<neste.lowerBound]) }
        let rx = try? NSRegularExpression(pattern: #"(?<![\d,])\d{1,3}(?:[ \u00A0\u202F.]\d{3})*,\d{2}(?!\d)"#)
        let ns = del as NSString
        guard let siste = rx?.matches(in: del, range: NSRange(location: 0, length: ns.length)).last else { return nil }
        let s = ns.substring(with: siste.range)
            .replacingOccurrences(of: "[ \u{00A0}\u{202F}.]", with: "", options: .regularExpression)
            .replacingOccurrences(of: ",", with: ".")
        guard let v = Double(s), v > 0 else { return nil }
        return v
    }

    // MARK: Skannede fakturaer (Tor 8.12.2026)
    // En videresendt skanning («Vs: Message from "RNP…"», «denne skulle til dere») har ingen faktura-ord i emnet
    // eller teksten, og PDF-en er bare et bilde. Brev leser den med tekstgjenkjenningen på enheten (gratis) og
    // husker svaret, så «Send til Fiken» vises som for andre fakturaer.
    private static let skannetKey = "brev.fiken.skannetFaktura"
    private static let skannSjekketKey = "brev.fiken.skannSjekket"

    /// Ord i PDF-teksten som betyr at det er en faktura/regning
    static func harFakturaord(_ tekst: String) -> Bool {
        // Både et faktura-ord og et betalingsord – ett ord alene traff møtedokumenter som nevner fakturaer (Tor 10.12.2026)
        let t = tekst.lowercased()
        let fakturaord = ["faktura", "invoice", "kreditnota", "regning"].contains(where: t.contains)
        let betalingsord = ["forfallsdato", "forfall", "betalingsfrist", "å betale", "kontonummer", "beløp"]
            .contains(where: t.contains) || t.range(of: #"\bkid\b"#, options: .regularExpression) != nil
        return fakturaord && betalingsord
    }

    static func erSkannetFaktura(_ item: MailItem) -> Bool {
        (UserDefaults.standard.stringArray(forKey: skannetKey) ?? []).contains(key(item))
    }

    static func skannSjekket(_ item: MailItem) -> Bool {
        (UserDefaults.standard.stringArray(forKey: skannSjekketKey) ?? []).contains(key(item))
    }

    static func lagreSkann(_ item: MailItem, faktura: Bool) {
        var sjekket = UserDefaults.standard.stringArray(forKey: skannSjekketKey) ?? []
        sjekket.append(key(item))
        UserDefaults.standard.set(Array(sjekket.suffix(3000)), forKey: skannSjekketKey)
        guard faktura else { return }
        var list = UserDefaults.standard.stringArray(forKey: skannetKey) ?? []
        list.append(key(item))
        UserDefaults.standard.set(Array(list.suffix(2000)), forKey: skannetKey)
    }

    // Sendte og avviste holdes i minnet (lest én gang, oppdatert når det skrives): hver rad i e-postlista leste
    // før hele ordboka og hele lista fra UserDefaults opptil tre ganger per tegning (yt-brev-03)
    private static let minneLås = NSLock()
    nonisolated(unsafe) private static var sendtMinne: [String: Double]?
    nonisolated(unsafe) private static var avvistMinne: Set<String>?

    private static func sendte() -> [String: Double] {
        minneLås.lock(); defer { minneLås.unlock() }
        if let m = sendtMinne { return m }
        let m = UserDefaults.standard.dictionary(forKey: sentKey) as? [String: Double] ?? [:]
        sendtMinne = m
        return m
    }

    private static func avviste() -> Set<String> {
        minneLås.lock(); defer { minneLås.unlock() }
        if let m = avvistMinne { return m }
        let m = Set(UserDefaults.standard.stringArray(forKey: dismissedKey) ?? [])
        avvistMinne = m
        return m
    }

    static func sentDate(_ item: MailItem) -> Date? {
        sendte()[key(item)].map(Date.init(timeIntervalSince1970:))
    }

    static func markSent(_ item: MailItem) { markSent(key: key(item)) }
    /// Lagres også i databasen (brev_fiken_sendt), så iPhone og Mac vet om hverandres sendinger (Tor 18.12.2026:
    /// kortet spurte igjen om en faktura han alt hadde sendt – før lå «sendt» bare på enheten han trykket på)
    static func markSent(key: String, dato: Date = Date(), tilServer: Bool = true) {
        var all = sendte()
        all[key] = dato.timeIntervalSince1970
        if tilServer {
            // Ett forsøk til ved feil, så den andre enheten ikke spør om samme faktura igjen (feiljakt 20.12.2026)
            Task {
                do {
                    try await PushAPI.rpc("brev_fiken_sendt_merk", ["p_nokkel": key])
                } catch PushAPI.Feil.ikkeInnlogget {
                    // Uten gjøreliste-kontoen finnes det ingen server å si fra til
                } catch {
                    try? await Task.sleep(for: .seconds(2))
                    do {
                        try await PushAPI.rpc("brev_fiken_sendt_merk", ["p_nokkel": key])
                    } catch {
                        Feillogg.logg("fiken-sendt", "Fikk ikke lagret «sendt til Fiken» på serveren", feil: error)
                    }
                }
            }
        }
        if all.count > 3000 {
            for k in all.sorted(by: { $0.value < $1.value }).prefix(all.count - 3000).map(\.key) { all[k] = nil }
        }
        minneLås.lock(); sendtMinne = all; minneLås.unlock()
        UserDefaults.standard.set(all, forKey: sentKey)
    }

    static func isDismissed(_ item: MailItem) -> Bool {
        avviste().contains(key(item))
    }

    /// «Angre» etter ×
    static func angreDismiss(_ item: MailItem) {
        let k = key(item)
        let igjen = (UserDefaults.standard.stringArray(forKey: dismissedKey) ?? []).filter { $0 != k }
        minneLås.lock(); avvistMinne = Set(igjen); minneLås.unlock()
        UserDefaults.standard.set(igjen, forKey: dismissedKey)
    }

    static func dismiss(_ item: MailItem) {
        var list = UserDefaults.standard.stringArray(forKey: dismissedKey) ?? []
        list.append(key(item))
        let beholdt = Array(list.suffix(2000))
        minneLås.lock(); avvistMinne = Set(beholdt); minneLås.unlock()
        UserDefaults.standard.set(beholdt, forKey: dismissedKey)
    }
}
