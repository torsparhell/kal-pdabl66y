import Foundation
import PDFKit
import Vision

/// Forslag til hvordan et bilag skal bokføres, laget på telefonen (gratis, ingen KI-kreditter):
/// tekst fra PDF (PDFKit), bilde (Apples tekstgjenkjenning) eller EHF (XML), sammenlignet med
/// hva foreningen har bokført fra hver leverandør før.
struct Forslag: Equatable {
    var leverandor: Leverandormonster?
    var kontakt: Kontakt?
    var hvorfor: String = ""
    var sikkerhet: Double = 0
    var belop: Double?
    var dato: Date?
    var forfall: Date?
    var kid: String?
    var fakturanr: String?
    var konto: String?
    var mva: String?
    var tekst: String?
    /// Beløpet er uvanlig for leverandøren
    var avvik: String?
    /// Fakturaen er i utenlandsk valuta («EUR»); nil = kroner (Tor 11.12.2026: Google-fakturaen i euro)
    var valuta: String?
    /// Bilaget er en kreditnota: penger tilbake, ikke en regning å betale (feiljakt 25.12.2026)
    var kreditnota = false

    var leverandornavn: String? { kontakt?.navn ?? leverandor?.leverandor }
    var kontaktId: Int? { kontakt?.id ?? leverandor?.kontakt_id }
}

enum Tolker {
    // MARK: Tekst fra filen

    static func tekst(fra data: Data, type: String, qos: DispatchQoS.QoSClass = .userInitiated) async -> String {
        let t = type.lowercased()
        if t.contains("pdf") || data.starts(with: [0x25, 0x50, 0x44, 0x46]) {
            if let pdf = PDFDocument(data: data) {
                let s = pdf.string ?? ""
                if s.trimmingCharacters(in: .whitespacesAndNewlines).count > 40 { return s }
                // Skannet PDF uten tekst: les første side som bilde
                if let side = pdf.page(at: 0) {
                    let bilde = side.thumbnail(of: CGSize(width: 1700, height: 2200), for: .mediaBox)
                    return await gjenkjenn(bilde, qos: qos)
                }
            }
            return ""
        }
        if t.contains("xml") || data.starts(with: [0x3C, 0x3F, 0x78, 0x6D]) {
            return String(data: data, encoding: .utf8) ?? ""
        }
        if let bilde = PlattformBilde(data: data) { return await gjenkjenn(bilde, qos: qos) }
        return String(data: data, encoding: .utf8) ?? ""
    }

    private static func gjenkjenn(_ bilde: PlattformBilde, qos: DispatchQoS.QoSClass = .userInitiated) async -> String {
        guard let cg = bilde.cgBilde else { return "" }
        return await withCheckedContinuation { fortsett in
            let ferdig = Engang()
            let req = VNRecognizeTextRequest { req, _ in
                let linjer = (req.results as? [VNRecognizedTextObservation] ?? [])
                    .compactMap { $0.topCandidates(1).first?.string }
                if ferdig.forste() { fortsett.resume(returning: linjer.joined(separator: "\n")) }
            }
            req.recognitionLevel = .accurate
            req.recognitionLanguages = ["nb-NO", "en-US"]
            req.usesLanguageCorrection = true
            DispatchQueue.global(qos: qos).async {
                do { try VNImageRequestHandler(cgImage: cg).perform([req]) }
                catch { if ferdig.forste() { fortsett.resume(returning: "") } }
            }
        }
    }

    // MARK: Forslag

    /// `tekst` er alt vi vet om bilaget: navn, filnavn, avsender, emne og innholdet i filen.
    static func forslag(tekst: String, data: RegnskapData) -> Forslag {
        var f = Forslag()
        let ehf = tekst.contains("<cbc:") || tekst.contains("Invoice xmlns")
        f.kreditnota = erKreditnota(tekst)
        // Fiken kaller bilder fra Fiken-appen «fiken-bilag-<dato>.jpg» – det er ikke leverandøren (Tor 9.12.2026: Asylet ble «Fiken AS»)
        let liten = tekst.lowercased().replacingOccurrences(of: #"fiken-bilag-[\w.-]*"#, with: " ", options: .regularExpression)

        // 1. Leverandør: organisasjonsnummer først (sikrest), så navn
        let orgnumre = Set(finnAlle(#"(?<!\d)(\d{3}\s?\d{3}\s?\d{3})(?!\d)"#, i: tekst).map { $0.filter(\.isNumber) })
        // Ordene i teksten deles opp én gang, så navnetreff slår opp i settet i stedet for å kjøre en regex per ord i hvert
        // navn mot hele teksten (ytelse 2026-12-22-yt-regnskap-08: rundt 600 regex-søk per bilag)
        let ordITekst = ordSett(liten)
        var best: (Double, Leverandormonster?, Kontakt?, String) = (0, nil, nil, "")
        for m in data.monstre {
            if let o = m.orgnr, orgnumre.contains(o) { best = beste(best, (1.0, m, nil, "org.nr. \(o)")); continue }
            let s = navnetreff(m.leverandor, liten, ord: ordITekst)
            if s > best.0 { best = (s, m, nil, "navnet «\(m.leverandor)»") }
        }
        if best.0 < 1 {
            for k in data.kontakter where k.leverandor {
                if let o = k.orgnr?.filter(\.isNumber), o.count == 9, orgnumre.contains(o) {
                    best = (1.0, data.monstre.first { $0.kontakt_id == k.id }, k, "org.nr. \(o)"); break
                }
                let s = navnetreff(k.navn, liten, ord: ordITekst) * 0.95
                if s > best.0 { best = (s, data.monstre.first { $0.kontakt_id == k.id }, k, "navnet «\(k.navn)»") }
            }
        }
        if best.0 >= 0.45 {
            f.sikkerhet = best.0
            f.leverandor = best.1
            f.kontakt = best.2 ?? data.kontakter.first { $0.id == best.1?.kontakt_id }
            f.hvorfor = "Kjente igjen \(best.3)"
            f.konto = best.1?.konto
            f.mva = best.1?.mva
            f.tekst = best.1?.siste_tekst
        }

        // 2. Beløp, datoer, KID og fakturanummer
        if ehf {
            // Uten dette ble 1 000 euro ført som 1 000 kr (feiljakt 25.12.2026)
            f.valuta = ehfValuta(tekst)
            f.belop = tall(forste(#"<cbc:PayableAmount[^>]*>([0-9.]+)<"#, i: tekst), ehf: true)
            f.forfall = dato(forste(#"<cbc:DueDate>([0-9-]+)<"#, i: tekst))
            f.dato = dato(forste(#"<cbc:IssueDate>([0-9-]+)<"#, i: tekst))
            f.kid = forste(#"<cbc:PaymentID>([0-9 ]+)<"#, i: tekst)?.filter(\.isNumber)
            f.fakturanr = forste(#"<cbc:ID>([^<]+)<"#, i: tekst)
        } else {
            f.valuta = valuta(tekst)
            f.belop = finnBelop(tekst, typisk: f.valuta == nil ? f.leverandor : nil)
            f.forfall = dato(forste(#"(?i)(?:forfall\w*|betalingsfrist|due date)[^0-9]{0,25}(\d{1,2}[./]\d{1,2}[./]\d{2,4}|\d{4}-\d{2}-\d{2})"#, i: tekst))
            // Fakturadato først; løst «dato» bare som eget ord – ellers traff det inne i «Forfallsdato»
            let datoMonster = #"(\d{1,2}[./]\d{1,2}[./]\d{2,4}|\d{4}-\d{2}-\d{2})"#
            f.dato = dato(forste(#"(?i)(?:fakturadato|faktura dato|invoice date)[^0-9]{0,20}"# + datoMonster, i: tekst)
                          ?? forste(#"(?i)(?<![\p{L}])dato[^0-9]{0,20}"# + datoMonster, i: tekst))
            if let k = forste(#"(?i)\bkid(?:[- ]?(?:nr|nummer))?[^0-9]{0,15}(\d[\d ]{0,28}\d)"#, i: tekst) {
                f.kid = gyldigKid(k)
            }
            // Minst ett siffer, og ikke en dato: overskrifter på samme linje ga «Kundenummer», og «oppgi fakturanummeret ved» ga «et»
            // (feiljakt 25.12.2026)
            f.fakturanr = forste(#"(?i)faktura\s?(?:nr|nummer)(?!\p{L})\.?\s*:?\s*(?!\d{1,2}[./]\d{1,2}[./]\d{2,4})((?=[A-Za-z-]*\d)[A-Za-z0-9-]{2,20})"#, i: tekst)
        }

        // 3. Er beløpet vanlig for denne leverandøren?
        // Mønsteret er i kroner, så et beløp i euro kan ikke sammenlignes med det
        if f.valuta == nil, let b = f.belop, let m = f.leverandor, m.antall >= 2, let lo = m.min_belop, let hi = m.max_belop {
            if b > hi * 1.5 || b < lo * 0.5 {
                f.avvik = "Uvanlig beløp for \(m.leverandor) (pleier å være \(kr(lo))–\(kr(hi)))"
            }
        }
        return f
    }

    private static let stoppord: Set<String> = ["as", "asa", "sa", "ba", "ans", "da", "norge", "norway", "avd", "og", "the", "for", "i", "av", "drift", "service", "services", "no", "com", "se", "dk", "eu", "ab", "oy", "ltd", "inc", "gmbh", "nr", "co"]

    /// Bokstav eller siffer slik regex-en `[\p{L}\d]` regner det
    private static func erOrdtegn(_ u: Unicode.Scalar) -> Bool {
        switch u.properties.generalCategory {
        case .uppercaseLetter, .lowercaseLetter, .titlecaseLetter, .modifierLetter, .otherLetter, .decimalNumber: return true
        default: return false
        }
    }

    /// Alle hele ord i teksten (sammenhengende bokstaver og sifre) – det samme som regex-en med ordgrenser fant før
    static func ordSett(_ liten: String) -> Set<String> {
        var ut = Set<String>()
        var naa = String.UnicodeScalarView()
        for u in liten.unicodeScalars {
            if erOrdtegn(u) { naa.append(u) } else if !naa.isEmpty { ut.insert(String(naa)); naa = String.UnicodeScalarView() }
        }
        if !naa.isEmpty { ut.insert(String(naa)) }
        return ut
    }

    /// 0–1: hvor godt et leverandørnavn finnes i teksten. `ord` er ordSett(liten), laget én gang av den som kaller.
    static func navnetreff(_ navn: String, _ liten: String, ord ordITekst: Set<String>? = nil) -> Double {
        let n = navn.lowercased()
        guard n.count >= 3 else { return 0 }
        if liten.contains(n) { return 0.95 }
        // Korte ord teller også (Tor 11.12.2026): «Klubb SJ» ble før bare «klubb», så en skannet faktura
        // videresendt av «Leder Klubb Vy» ble gjettet som Klubb SJ. Nå må både «klubb» og «sj» stå i teksten.
        let ord = n.split { !$0.isLetter && !$0.isNumber }.map { String($0) }.filter { $0.count >= 2 && !stoppord.contains($0) }
        guard !ord.isEmpty else { return 0 }
        let treff = ord.filter { o in
            // Ord med bare bokstaver og sifre slås opp i settet; alt annet (sjeldne tegn) går den gamle veien
            if let ordITekst, o.unicodeScalars.allSatisfy(erOrdtegn) { return ordITekst.contains(o) }
            return liten.range(of: #"(?<![\p{L}\d])"# + NSRegularExpression.escapedPattern(for: o) + #"(?![\p{L}\d])"#, options: .regularExpression) != nil
        }
        guard !treff.isEmpty, treff.contains(where: { $0.count >= 4 }) else { return 0 }
        return 0.85 * Double(treff.count) / Double(ord.count)
    }

    /// Utenlandsk valuta på fakturaen: står det EUR/€ (osv.) og verken NOK eller kr, er den i den valutaen
    static func valuta(_ tekst: String) -> String? {
        func har(_ monster: String) -> Bool { tekst.range(of: monster, options: .regularExpression) != nil }
        if har(#"(?i)\bNOK\b"#) { return nil }
        // Svenske og danske fakturaer skriver også «kr» og «kroner»: der avgjør koden ved siden av et beløp (feiljakt 25.12.2026)
        for kode in ["SEK", "DKK"] where har(#"\b"# + kode + #"[ \u00a0]?\d|\d[ \u00a0]?"# + kode + #"\b"#) { return kode }
        // «Att betala: 1 250,00 kr» med «Valuta SEK» et annet sted: koden etter ordet valuta, ellers språket på fakturaen
        if let kode = forste(#"(?i)\b(?:valuta(?:kode|kod)?|currency)\b[^\S\n]*:?[^\S\n]*\n?[^\S\n]*(SEK|DKK|EUR|USD|GBP|CHF)\b"#, i: tekst) {
            return kode.uppercased()
        }
        if har(#"(?i)\bkr\b|kronor|kroner"#) {
            if har(#"(?i)\batt betala\b|\bförfallo(?:dag|datum)"#) { return "SEK" }
            if har(#"(?i)\bforfaldsdato\b|\bbeløb\b"#) { return "DKK" }
        }
        guard !har(#"(?i)\bkr\b|kroner"#) else { return nil }
        for (kode, tegn) in [("EUR", "€"), ("USD", "$"), ("GBP", "£"), ("SEK", ""), ("DKK", ""), ("CHF", "")] {
            if har(#"\b"# + kode + #"\b"#) || (!tegn.isEmpty && tekst.contains(tegn)) { return kode }
        }
        return nil
    }

    /// Valutaen i en EHF (DocumentCurrencyCode, ellers currencyID på beløpet å betale). nil = kroner
    static func ehfValuta(_ tekst: String) -> String? {
        let kode = (forste(#"<cbc:DocumentCurrencyCode[^>]*>\s*([A-Za-z]{3})\s*<"#, i: tekst)
                    ?? forste(#"<cbc:PayableAmount[^>]*currencyID=["']([A-Za-z]{3})["']"#, i: tekst))?.uppercased()
        return kode == "NOK" ? nil : kode
    }

    /// Kreditnota i EHF (CreditNote, eller type 381) eller PDF. I løpende tekst («krever kreditnota») teller det ikke: ordet må
    /// stå først på en linje, som overskrift eller emne, eller foran nummeret eller datoen.
    static func erKreditnota(_ tekst: String) -> Bool {
        for m in [#"<(?:\w+:)?CreditNote[\s>]"#, #"<cbc:InvoiceTypeCode[^>]*>\s*381\s*<"#,
                  // Mange skriver «kredittnota» med to t-er: da gikk den som en vanlig regning (kontroll 26.12.2026)
                  #"(?im)^[^\S\n]*(?:(?:emne|vs|sv|fw|fwd|re):[^\S\n]*)*(?:kreditt?(?:nota|faktura)|credit (?:note|memo))(?!\p{L})"#,
                  #"(?i)(?<!\p{L})kreditt?nota[- ]?(?:nr|nummer|dato)(?!\p{L})"#] where forste(m, i: tekst) != nil { return true }
        return false
    }

    /// Beløpet å betale: etter ord som «Å betale» og «Totalt», ellers et beløp som står flere ganger (totalen gjentas
    /// gjerne), ellers det største beløpet med øre.
    /// Mellomrom som tusenskille godtas bare som hardt mellomrom eller i tall uten noe foran på linja – ellers ble
    /// «Antall 36» + «Beløp 122,40» lest som 36 122,40 (Tor 11.12.2026, Google-fakturaen på 124,10 €).
    static func finnBelop(_ tekst: String, typisk: Leverandormonster?) -> Double? {
        // «1,250.00» (engelsk skrivemåte) prøves først, og det skal aldri stå et siffer etter ørene: før ble det 1,25 kr (feiljakt 25.12.2026)
        let engelsk = #"-?\d{1,3}(?:,\d{3})+\.\d{2}(?!\d)"#
        // Et tall med to desimaler er ikke et beløp når det er dag og måned i en dato: «12.12.2026» ble lest som 12,12 kr, og
        // sto forfallsdatoen mellom «Å betale» og beløpet, ble det forslaget (kontroll 26.12.2026)
        let enkelt = #"(?<!\d)(?<!\d[./])-?\d+(?:[.,]\d{2})(?![./]?\d)"#
        let belop = "(" + engelsk + #"|-?\d{1,3}(?:[.\u00a0]\d{3})+(?:,\d{2})(?!\d)|"# + enkelt + ")"
        // Etter nøkkelordet kan det stå en dato før beløpet («Å betale innen 12.12.2026: 1 250,00»)
        let hale = #"[^0-9\n]{0,30}(?:\d{1,2}[./]\d{1,2}[./](?:\d{4}|\d{2})(?!\d)[^0-9\n]{0,12})?(?:\n[^0-9\n]{0,12})?"#
        let nokkel = #"(?i)(?:å betale|beløp å betale|til betaling|totalt å betale|sum å betale|totalbeløp|total|totalt|delsum|sum inkl\.? mva|amount due|beløp)"# + hale
        // Etter et nøkkelord er vanlig mellomrom som tusenskille trygt («Å betale 1 250,00»)
        // … også med punktum foran ørene («Total 1 250.00», før lest som 250)
        let medNokkel = "(" + engelsk + #"|-?\d{1,3}(?:[ \u00a0]\d{3})+\.\d{2}(?!\d)|-?\d{1,3}(?:[ .\u00a0]\d{3})*(?:,\d{2})(?!\d)|"# + enkelt + ")"
        let kandidater = finnAlle(nokkel + medNokkel, i: tekst).compactMap { tall($0) }.filter { $0 > 0 }
        // De sikre ordene først – ellers vant «Herav mva-beløp 250,00» over «Totalt 1250,00» når det sto sist
        let sterk = #"(?i)(?:å betale|beløp å betale|til betaling|totalt å betale|sum å betale|amount due)"# + hale
        if let k = finnAlle(sterk + medNokkel, i: tekst).compactMap({ tall($0) }).filter({ $0 > 0 }).last { return k }
        if let k = kandidater.last { return k }
        // Vanlig mellomrom som tusenskille bare når tallet står alene på linja («1 250,00»), aldri etter en annen kolonne.
        // De linjene tas ut før resten leses: ellers telte halen «250,00» med, og sammen med «Mva 250,00» så den gjentatt ut.
        let alene = #"(?m)^[^\S\n]*(-?\d{1,3}(?:[ \u00a0]\d{3})+[.,]\d{2})(?:[^\S\n]*(?:kr|NOK|€|EUR))?[^\S\n]*$"#
        let resten = tekst.replacingOccurrences(of: alene, with: "", options: .regularExpression)
        let alle = (finnAlle(belop, i: resten) + finnAlle(alene, i: tekst)).compactMap { tall($0) }.filter { $0 > 0 && $0 < 10_000_000 }
        if let t = typisk, let lo = t.min_belop, let hi = t.max_belop,
           let naer = alle.filter({ $0 >= lo * 0.8 && $0 <= hi * 1.2 }).max() { return naer }
        let antall = Dictionary(alle.map { (Int(($0 * 100).rounded()), 1) }, uniquingKeysWith: +)
        if let gjentatt = alle.filter({ antall[Int(($0 * 100).rounded()), default: 0] >= 2 }).max() { return gjentatt }
        return alle.max()
    }

    // MARK: Hjelpere

    static func tall(_ s: String?, ehf: Bool = false) -> Double? {
        guard var s else { return nil }
        s = s.replacingOccurrences(of: "\u{00a0}", with: "").replacingOccurrences(of: " ", with: "")
        // Norsk tallformat skriver minus som «−» (U+2212). Uten dette ble et negativt beløp appen selv hadde skrevet i feltet,
        // lest som tomt (feiljakt 2026-12-22-ko-regnskap-32)
        s = s.replacingOccurrences(of: "\u{2212}", with: "-").replacingOccurrences(of: "\u{202f}", with: "")
        if ehf { return Double(s) }
        // Engelsk skrivemåte: «1,250.00» og «1,250,000»
        if s.range(of: #"^-?\d{1,3}(?:(?:,\d{3})+\.\d{2}|(?:,\d{3}){2,})$"#, options: .regularExpression) != nil {
            return Double(s.replacingOccurrences(of: ",", with: ""))
        }
        if s.contains(",") { s = s.replacingOccurrences(of: ".", with: "").replacingOccurrences(of: ",", with: ".") }
        else if s.filter({ $0 == "." }).count > 1 { s = s.replacingOccurrences(of: ".", with: "") }
        return Double(s)
    }

    /// Én ferdig formaterer per datoformat (yt-regnskap-08: før ble en ny DateFormatter laget ved hvert kall).
    /// De endres aldri etter at de er laget, så de er trygge å lese fra flere tråder.
    private static let datoformaterere: [DateFormatter] = ["yyyy-MM-dd", "dd.MM.yyyy", "d.M.yyyy", "dd.MM.yy", "d.M.yy", "dd/MM/yyyy", "d/M/yyyy"].map { format in
        let f = DateFormatter()
        f.locale = Locale(identifier: "nb_NO")
        f.timeZone = TimeZone(identifier: "Europe/Oslo")
        f.dateFormat = format
        return f
    }

    static func dato(_ s: String?) -> Date? {
        guard let s else { return nil }
        for f in datoformaterere {
            if let d = f.date(from: s), (2000...2100).contains(Calendar.current.component(.year, from: d)) { return d }
        }
        return nil
    }

    /// KID-en kan stå med mellomrom («1234 5678 90»), men tallet etter (en dato, et beløp) må ikke bli med.
    /// Prøver lengste gruppe-rekke først og tar den første som har riktig kontrollsiffer (MOD10 eller MOD11).
    static func gyldigKid(_ funnet: String) -> String? {
        let grupper = funnet.split(separator: " ").map(String.init)
        guard !grupper.isEmpty else { return nil }
        for n in stride(from: grupper.count, through: 1, by: -1) {
            let k = grupper[0..<n].joined()
            if (2...25).contains(k.count), kidKontroll(k) { return k }
        }
        return nil
    }

    static func kidKontroll(_ k: String) -> Bool {
        let siffer = k.compactMap { $0.wholeNumberValue }
        guard siffer.count == k.count, let siste = siffer.last else { return false }
        let resten = siffer.dropLast().reversed()
        // MOD10 (Luhn)
        var sum10 = 0
        for (i, d) in resten.enumerated() {
            let v = i % 2 == 0 ? d * 2 : d
            sum10 += v > 9 ? v - 9 : v
        }
        if (10 - sum10 % 10) % 10 == siste { return true }
        // MOD11 (vekter 2–7); rest 1 gir «-», som ikke er et siffer
        var sum11 = 0
        for (i, d) in resten.enumerated() { sum11 += d * (2 + i % 6) }
        let r = 11 - sum11 % 11
        return (r == 11 ? 0 : r) == siste
    }

    // MARK: Kontonummer (feiljakt 2026-12-22-fe-regnskap-12)

    /// Norske kontonumre på fakturaen (11 sifre): det som står ved «konto», «bankgiro» eller IBAN, i EHF-ens betalingskonto,
    /// eller er skrevet som 1234 56 78901 / 1234.56.78901. `merket`: står ved et slikt ord – da er det sikkert ment som en konto.
    static func kontonumre(_ tekst: String) -> [(nr: String, merket: Bool)] {
        let nr = #"(\d{4}[ .\u00a0]?\d{2}[ .\u00a0]?\d{5})(?!\d)"#
        var ut: [(nr: String, merket: Bool)] = []
        func ta(_ monster: String, merket: Bool) {
            for t in finnAlle(monster, i: tekst) {
                let n = String(t.filter(\.isNumber).suffix(11))
                if n.count == 11, !ut.contains(where: { $0.nr == n }) { ut.append((n, merket)) }
            }
        }
        ta(#"(?s)<cac:PayeeFinancialAccount>\s*<cbc:ID[^>]*>\s*(?:NO\d{2})?\s*([\d .]{11,14})\s*<"#, merket: true)
        ta(#"(?i)(?<![\p{L}])(?:bank)?(?:konto(?:nummer|nr)?|giro)\.?[^0-9\n]{0,25}"# + nr, merket: true)
        ta(#"(?i)\bNO\d{2} ?(\d{4} ?\d{4} ?\d{3})(?!\d)"#, merket: true)
        ta(#"(?<![\d.])(\d{4}[ .\u00a0]\d{2}[ .\u00a0]\d{5})(?!\d)"#, merket: false)
        return ut
    }

    /// Hvor lange IBAN-ene er i landene det er sannsynlig å få en faktura fra (Norge er med i `kontonumre`)
    private static let ibanLengde = ["AT": 20, "BE": 16, "BG": 22, "CH": 21, "CY": 28, "CZ": 24, "DE": 22, "DK": 18, "EE": 20, "ES": 24, "FI": 18,
                                     "FR": 27, "GB": 22, "GR": 27, "HR": 21, "HU": 28, "IE": 22, "IS": 26, "IT": 27, "LI": 21, "LT": 20, "LU": 20,
                                     "LV": 21, "MC": 27, "MT": 31, "NL": 18, "PL": 28, "PT": 25, "RO": 24, "SE": 24, "SI": 19, "SK": 24, "TR": 26]

    /// Første gyldige utenlandske IBAN i teksten, uten mellomrom (kontrollsifrene er sjekket, så vanlig tekst ikke gir treff)
    static func utenlandskIBAN(_ tekst: String) -> String? {
        for t in finnAlle(#"(?<![A-Za-z0-9])([A-Z]{2}\d{2}[A-Z0-9 \u00a0]{11,45})"#, i: tekst) {
            let tegn = t.filter { $0.isLetter || $0.isNumber }
            guard let n = ibanLengde[String(tegn.prefix(2))], tegn.count >= n else { continue }
            let iban = String(tegn.prefix(n))
            // MOD97: landkoden og kontrollsifrene flyttes bakerst, bokstaver blir tall (A = 10)
            var rest = 0
            for c in iban.dropFirst(4) + iban.prefix(4) {
                guard let v = c.wholeNumberValue ?? c.asciiValue.map({ Int($0) - 55 }) else { rest = 0; break }
                rest = (v > 9 ? rest * 100 + v : rest * 10 + v) % 97
            }
            if rest == 1 { return iban }
        }
        return nil
    }

    /// Kontrollsifferet i et norsk kontonummer (MOD11, vekter 5432765432)
    static func gyldigKonto(_ k: String) -> Bool {
        let s = k.compactMap(\.wholeNumberValue)
        guard s.count == 11, k.count == 11 else { return false }
        let sum = zip([5, 4, 3, 2, 7, 6, 5, 4, 3, 2], s).reduce(0) { $0 + $1.0 * $1.1 }
        let r = 11 - sum % 11
        return (r == 11 ? 0 : r) == s[10]
    }

    static func kontoVis(_ k: String) -> String {
        guard k.count == 11 else { return k }
        return "\(k.prefix(4)) \(k.dropFirst(4).prefix(2)) \(k.suffix(5))"
    }

    /// Det Tor må sjekke før han betaler, eller nil: kontonummeret på fakturaen er et annet enn det leverandøren har i Fiken,
    /// eller kontrollsifferet stemmer ikke. `egne` er foreningens egne kontoer (de kan stå på fakturaen uten at det betyr noe).
    /// `iban`: utenlandsk konto på fakturaen. Har leverandøren norsk konto i Fiken, er det like mistenkelig (feiljakt 25.12.2026).
    static func kontonummerAdvarsel(_ funnet: [(nr: String, merket: Bool)], iFiken: String?, egne: Set<String> = [], iban: String? = nil) -> String? {
        let mulige = funnet.filter { !egne.contains($0.nr) }
        let gyldige = mulige.filter { gyldigKonto($0.nr) }
        let fiken = iFiken?.filter(\.isNumber) ?? ""
        if fiken.count == 11, !mulige.contains(where: { $0.nr == fiken }), let f = gyldige.first(where: \.merket) ?? gyldige.first {
            return "Fakturaen har kontonummer \(kontoVis(f.nr)), men leverandøren har \(kontoVis(fiken)) i Fiken. Sjekk med leverandøren før du betaler."
        }
        if fiken.count == 11, !mulige.contains(where: { $0.nr == fiken }), let iban {
            return "Fakturaen har utenlandsk konto (\(iban)), men leverandøren har \(kontoVis(fiken)) i Fiken. Sjekk med leverandøren før du betaler."
        }
        if gyldige.isEmpty, let feil = mulige.first(where: \.merket) {
            return "Kontonummeret på fakturaen (\(kontoVis(feil.nr))) er ikke gyldig. Sjekk det mot fakturaen før du betaler."
        }
        return nil
    }

    static func forste(_ monster: String, i tekst: String) -> String? { finnAlle(monster, i: tekst).first }

    /// Første fangegruppe for hvert treff
    static func finnAlle(_ monster: String, i tekst: String) -> [String] {
        guard let re = RegexLager.hent(monster) else { return [] }
        let ns = tekst as NSString
        return re.matches(in: tekst, range: NSRange(location: 0, length: ns.length)).compactMap { m in
            let r = m.numberOfRanges > 1 ? m.range(at: 1) : m.range
            return r.location == NSNotFound ? nil : ns.substring(with: r).trimmingCharacters(in: .whitespaces)
        }
    }
}

private func beste(_ a: (Double, Leverandormonster?, Kontakt?, String), _ b: (Double, Leverandormonster?, Kontakt?, String))
    -> (Double, Leverandormonster?, Kontakt?, String) { a.0 >= b.0 ? a : b }

/// Sørger for at noe bare skjer én gang, selv om to tråder kommer samtidig
private final class Engang: @unchecked Sendable {
    private var brukt = false
    private let laas = NSLock()
    func forste() -> Bool {
        laas.lock(); defer { laas.unlock() }
        if brukt { return false }
        brukt = true
        return true
    }
}

/// Ferdig bygde regex-er, én per mønster (ytelse 2026-12-22-yt-regnskap-14 og -08). Før ble regex-en bygget på nytt ved HVERT
/// kall til Tolker.finnAlle – opptil flere tusen bygginger for ett langt bilag. NSRegularExpression er trygg å dele mellom tråder.
enum RegexLager {
    private static let las = NSLock()
    private static var lager: [String: NSRegularExpression] = [:]
    private static var ugyldige: Set<String> = []

    static func hent(_ monster: String, _ valg: NSRegularExpression.Options = []) -> NSRegularExpression? {
        let nokkel = valg.isEmpty ? monster : "\(valg.rawValue)|\(monster)"
        las.lock()
        defer { las.unlock() }
        if let r = lager[nokkel] { return r }
        if ugyldige.contains(nokkel) { return nil }
        guard let r = try? NSRegularExpression(pattern: monster, options: valg) else { ugyldige.insert(nokkel); return nil }
        // Mønstre med innsatte verdier (beløp, navn) kan bli mange: tøm heller enn å vokse uten grense
        if lager.count > 600 { lager.removeAll() }
        lager[nokkel] = r
        return r
    }
}

extension String {
    /// Som range(of:options: .regularExpression), men med ferdig bygget regex fra RegexLager (bygges én gang per mønster)
    func treff(_ monster: String, _ valg: NSRegularExpression.Options = []) -> Range<String.Index>? {
        guard let re = RegexLager.hent(monster, valg) else { return nil }
        let ns = self as NSString
        guard let m = re.firstMatch(in: self, range: NSRange(location: 0, length: ns.length)) else { return nil }
        return Range(m.range, in: self)
    }

    func treffer(_ monster: String, _ valg: NSRegularExpression.Options = []) -> Bool {
        guard let re = RegexLager.hent(monster, valg) else { return false }
        return re.firstMatch(in: self, range: NSRange(location: 0, length: (self as NSString).length)) != nil
    }
}
