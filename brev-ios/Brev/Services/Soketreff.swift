import Foundation
import SwiftMail

/// Teksten slik søket sammenligner den: små bokstaver, og «å» skrevet som a + ring (filnavn fra Mac) blir vanlig å.
/// æ, ø, å, ä og ö beholdes («Ås» er ikke «As»), andre aksenter tas bort («café» finnes med «cafe»).
enum Søketekst {
    static func normaliser(_ tekst: String) -> String {
        let s = tekst.lowercased()
        if s.utf8.allSatisfy({ $0 < 0x80 }) { return s }
        var ut = ""
        ut.reserveCapacity(s.utf8.count)
        for tegn in s.precomposedStringWithCanonicalMapping {
            switch tegn {
            case "æ", "ø", "å", "ä", "ö": ut.append(tegn)
            case "\u{00AD}", "\u{200B}", "\u{200C}", "\u{200D}", "\u{FEFF}": continue   // usynlige fylltegn
            default:
                if tegn.isASCII { ut.append(tegn) } else {
                    ut += String(tegn).folding(options: .diacriticInsensitive, locale: nil)
                }
            }
        }
        return ut
    }

    /// Begynner et ord i `tekst` med `ord`? «leder» treffer «leder@…», «Leder,» og «lederen», ikke «nestleder» (Tor 23.12.2026).
    /// Begge må være normalisert. Begynner søket med et tegn («@lag»), holder det at det står der.
    static func starterOrd(_ ord: String, i tekst: String) -> Bool {
        guard let første = ord.first, var r = tekst.range(of: ord) else { return false }
        guard første.isLetter || første.isNumber else { return true }
        while r.lowerBound != tekst.startIndex {
            let før = tekst[tekst.index(before: r.lowerBound)]
            if !før.isLetter, !før.isNumber { return true }
            guard let neste = tekst.range(of: ord, range: tekst.index(after: r.lowerBound)..<tekst.endIndex) else { return false }
            r = neste
        }
        return true
    }

    /// Brødteksten til indeksen: uten sporingslenker og andre «ord» på over 80 tegn, som bare tar plass
    static func brødtekst(_ tekst: String, maks: Int = 30_000) -> String {
        var ut = ""
        for ord in normaliser(String(tekst.prefix(maks * 2))).split(whereSeparator: \.isWhitespace) where ord.utf8.count <= 80 {
            if !ut.isEmpty { ut.append(" ") }
            ut += ord
            if ut.utf8.count >= maks { break }
        }
        return ut
    }
}

/// Sammenslåing av treff fra telefonen, Gmail og andre servere (Tor 22.12.2026: «bare sørg for at jeg ikke da får
/// duplikater opp i søk»). Samme e-post ligger ofte flere steder: Innboks og «Alle e-poster», Sendt, og hos
/// tor@sparhell.no som videresendes til Gmail. Den vises én gang, i kopien der Svar og Arkiver virker riktig.
enum Søketreff {
    /// Det som trengs for å velge hvilken kopi som vises
    struct Kontoer: Sendable {
        /// Kontoer der innboksen er skjult i Brev (videresendes til en annen konto)
        var skjulte: Set<UUID> = []
        var adresser: [UUID: String] = [:]
    }

    /// Message-ID uten < > og med små bokstaver, eller nil når e-posten ikke har noen
    static func messageID(_ item: MailItem) -> String? {
        guard let rå = item.info.messageId?.description else { return nil }
        return messageID(rå)
    }
    static func messageID(_ rå: String) -> String? {
        let m = rå.trimmingCharacters(in: CharacterSet(charactersIn: "<> \t\r\n")).lowercased()
        return m.isEmpty ? nil : m
    }

    /// Reserve når Message-ID mangler: samme avsender, samme emne (uten Sv:/Vs:-kjeder) og samme sekund i Dato-feltet.
    /// Uten Dato-felt slås ingenting sammen – heller to rader enn at en ekte e-post forsvinner.
    static func reserve(_ item: MailItem) -> String? {
        guard let dato = item.info.date, let fra = item.sender?.address, !fra.isEmpty else { return nil }
        return "\(fra.lowercased())|\(Søketekst.normaliser(item.subject))|\(Int(dato.timeIntervalSince1970))"
    }

    /// Nøkkelen e-posten har i indeksen
    static func nøkkel(_ item: MailItem) -> String {
        if let m = messageID(item) { return "m:" + m }
        if let r = reserve(item) { return "r:" + r }
        return "i:" + item.id
    }

    /// Lavest er best. Først en konto som vises i Brev, så Innboks (der virker Arkiver), så kontoen e-posten er sendt
    /// fra eller til (riktig svaradresse), så arkivet, så Sendt og resten.
    static func rang(_ item: MailItem, _ k: Kontoer) -> Int {
        var r = k.skjulte.contains(item.accountID) ? 1000 : 0
        if item.folder != "INBOX" { r += 100 }
        if let egen = k.adresser[item.accountID]?.lowercased() {
            let gjelder = item.senderAddress.lowercased() == egen
                || (MailItem.all(item.info.toAddresses) + MailItem.all(item.info.ccAddresses)).contains { $0.address.lowercased() == egen }
            if !gjelder { r += 10 }
        }
        if item.folder != "INBOX" {
            r += MailStore.isArchived(item) ? 0 : (MailStore.erSendtMappe(item.folder) ? 1 : 2)
        }
        return r
    }

    /// Legger `nye` til det som alt vises. Det som står der, blir stående: samme rad, samme id og samme plass – det nye
    /// settes bare inn der datoen hører hjemme. Svarer med nøyaktig samme liste når ingenting var nytt.
    static func slåSammen(vist: [MailItem], nye: [MailItem], kontoer: Kontoer) -> [MailItem] {
        var ut = vist
        var ider: [String: Int] = [:]          // MailItem.id → plass
        var mider: [String: Int] = [:]         // Message-ID → plass
        var reserver: [String: Int] = [:]      // reservenøkkel → plass
        func husk(_ item: MailItem, _ i: Int) {
            ider[item.id] = i
            if let m = messageID(item) { mider[m] = i }
            if let r = reserve(item), reserver[r] == nil { reserver[r] = i }
        }
        for (i, item) in vist.enumerated() { husk(item, i) }
        for item in nye {
            var plass = ider[item.id]
            let mid = messageID(item)
            if plass == nil, let mid { plass = mider[mid] }
            // Reserven brukes bare når minst én av de to mangler Message-ID (noen servere legger på en selv).
            // To e-poster med hver sin Message-ID er alltid to e-poster.
            if plass == nil, let r = reserve(item), let i = reserver[r], mid == nil || messageID(ut[i]) == nil { plass = i }
            guard let i = plass else {
                husk(item, ut.count)
                ut.append(item)
                continue
            }
            // Bare de nye kan byttes innbyrdes; en rad som alt vises, røres aldri
            if i >= vist.count, item.id != ut[i].id, rang(item, kontoer) < rang(ut[i], kontoer) { ut[i] = item }
            husk(ut[i], i)
            ider[item.id] = i
            if let mid { mider[mid] = i }
        }
        guard ut.count > vist.count else { return vist }
        return ut.enumerated().sorted { a, b in
            a.element.date != b.element.date ? a.element.date > b.element.date : a.offset < b.offset
        }.map(\.element)
    }
}

// MARK: - Hva som hører med i treffene (Tor 23.12.2026)

/// Gmail søker selv inne i PDF-er, og «Alle e-poster» har også sendte og kladder. Før sto derfor e-poster Tor selv hadde
/// sendt, i et søk fra Innboks, og protokoller der ordet bare sto inne i vedlegget.
enum Søkeutvalg {
    /// Ligger bare i Sendt eller Kladd. En e-post til deg selv er også mottatt.
    static func bareSendt(_ item: MailItem) -> Bool {
        if item.folder == "INBOX" { return false }
        if item.erKladd || MailStore.erSendtMappe(item.folder) { return true }
        guard item.fraMeg else { return false }
        return !(MailItem.all(item.info.toAddresses) + MailItem.all(item.info.ccAddresses))
            .contains { MailItem.egneAdresser.contains($0.address.lowercased()) }
    }

    private static func viserTil(_ item: MailItem) -> Set<String> {
        Set(((item.info.references ?? []).map(\.description) + [item.info.inReplyTo?.description].compactMap { $0 })
            .compactMap { Søketreff.messageID($0) })
    }

    /// Søk fra innboksen: sendte e-poster er bare med når samtalen også har mottatt e-post. `sammen`: treffene som alt vises.
    /// `slåOpp` finner e-postene et svar viser til. Er en av dem ukjent (ikke i indeksen ennå), blir svaret stående.
    static func mottatt(_ funnet: [MailItem], sammen: [MailItem] = [],
                        slåOpp: ([String], Set<UUID>) async -> [MailItem]) async -> [MailItem] {
        let sendte = funnet.filter(bareSendt)
        guard !sendte.isEmpty else { return funnet }
        var samtaler = Set<String>()
        for m in funnet + sammen where !bareSendt(m) {
            samtaler.formUnion(viserTil(m))
            if let id = Søketreff.messageID(m) { samtaler.insert(id) }
        }
        let trengs = Set(sendte.filter { !$0.erKladd }.flatMap { viserTil($0) }).subtracting(samtaler)
        var kjent = Set<String>()
        let alle = Array(trengs)
        for start in stride(from: 0, to: alle.count, by: 400) {
            for p in await slåOpp(Array(alle[start..<min(start + 400, alle.count)]), Set(sendte.map(\.accountID))) {
                guard let id = Søketreff.messageID(p) else { continue }
                kjent.insert(id)
                if !bareSendt(p) { samtaler.insert(id) }
            }
        }
        return funnet.filter { i in
            guard bareSendt(i) else { return true }
            if i.erKladd { return false }
            let ider = viserTil(i)
            if let id = Søketreff.messageID(i), samtaler.contains(id) { return true }
            return ider.contains { samtaler.contains($0) || !kjent.contains($0) }
        }
    }

    static func harVedlegg(_ item: MailItem) -> Bool {
        item.info.parts.contains { $0.disposition?.lowercased() == "attachment" || !($0.filename ?? "").isEmpty }
    }

    /// Serveren sier ikke hvor ordet sto. Står det i emne, navn, adresse, filnavn eller teksten, er treffet sikkert. Ellers
    /// sto det bare i et vedlegg (`iVedlegg` av), eller midt i et ord: vanlige e-postservere (`delstreng`) finner «nestleder»
    /// på «leder», Gmail gjør ikke det. `usikre`: teksten må hentes for å vite det (`avgjør`).
    static func riktige(_ funnet: [MailItem], _ spørring: MailSearchQuery, iVedlegg: Bool = false, delstreng: Set<UUID> = [],
                        indeks: Epostindeks) async -> (sikre: [MailItem], usikre: [MailItem]) {
        // fra:/til:/emne: og avgrensningene står i hodet, som alltid er hentet. En hel adresse skal være nøyaktig den adressen
        var funnet = funnet.filter {
            delstreng.contains($0.accountID) || spørring.harAdresse ? spørring.hodetPasser($0) : spørring.avgrensningPasser($0)
        }
        // «-ord»: Gmail har alt tatt dem ut. For de andre må teksten sjekkes når indeksen ikke har den
        var uavklart: Set<String> = []
        if !spørring.utenOrd.isEmpty {
            let u = await indeks.medUtelatte(spørring, funnet)
            funnet.removeAll { u.har.contains($0.id) }
            uavklart = Set(funnet.filter { u.ukjent.contains($0.id) && delstreng.contains($0.accountID) }.map(\.id))
        }
        let sikre = funnet.filter { !uavklart.contains($0.id) }, vent = funnet.filter { uavklart.contains($0.id) }
        guard !(spørring.words + spørring.phrases).isEmpty else { return (sikre, vent) }
        let sjekk = sikre.filter { (delstreng.contains($0.accountID) || (!iVedlegg && harVedlegg($0))) && !spørring.matches($0) }
        guard !sjekk.isEmpty else { return (sikre, vent) }
        let svar = await indeks.iTeksten(spørring, sjekk)
        let sjekkes = Set(sjekk.map(\.id))
        return (sikre.filter { !sjekkes.contains($0.id) || svar.treff.contains($0.id) },
                vent + sjekk.filter { i in
                    guard !svar.treff.contains(i.id) else { return false }
                    // Indeksen har bare de første 30 000 tegnene
                    return svar.ukjent.contains(i.id) || (MailService.tekstdel(i.info.parts)?.size ?? 0) > 30_000
                })
    }

    /// Henter teksten (aldri vedleggene) i de usikre, og legger den i indeksen så neste søk vet det med en gang
    static func avgjør(_ usikre: [MailItem], _ spørring: MailSearchQuery, tjenester: [UUID: MailService],
                       indeks: Epostindeks) async -> (treff: [MailItem], feilet: Set<UUID>) {
        struct Sted: Hashable { var konto: UUID; var mappe: String }
        var ut: [MailItem] = [], feilet = Set<UUID>()
        for (sted, items) in Dictionary(grouping: usikre, by: { Sted(konto: $0.accountID, mappe: $0.folder) }) {
            guard !Task.isCancelled else { return (ut, feilet) }
            guard let t = tjenester[sted.konto], let tekster = try? await t.tekster(items, in: sted.mappe) else { feilet.insert(sted.konto); continue }
            var hentet: [(item: MailItem, tekst: String?)] = []
            for i in items {
                guard let tekst = tekster[i.id] else { feilet.insert(sted.konto); continue }
                hentet.append((item: i, tekst: tekst))
                if let tekst, spørring.matches(i, tekst: Søketekst.brødtekst(tekst, maks: 400_000)) { ut.append(i) }
            }
            await indeks.settTekst(hentet)
        }
        return (ut, feilet)
    }
}

/// Om lista skal gli ved en endring. Noen få rader (arkivert, ny e-post) glir; byttes hele lista, som når søket åpnes eller
/// lukkes, gjør den det ikke: da fór hundrevis av rader over skjermen (Tor 23.12.2026)
final class Radendring {
    private var ider: [String] = []
    private var glir = false
    func skalGli(_ nye: [String]) -> Bool {
        guard nye != ider else { return glir }
        let a = Set(ider), b = Set(nye)
        glir = !ider.isEmpty && !nye.isEmpty && a.symmetricDifference(b).count <= 12
        ider = nye
        return glir
    }
}

// MARK: - Flere søkekilder

/// Et treff fra en søkekilde utenfor telefonen og e-postserverne. Bare det som trengs for å finne e-posten igjen:
/// Brev slår den opp på Message-ID i indeksen, så treffet vises og arkiveres som alle andre.
struct EksterntTreff: Sendable, Equatable {
    var messageID: String
    /// Mappene e-posten ligger i (Gmail: etikettene). Trengs når den ligger i en egen mappe Brev ikke har i indeksen
    var mapper: [String] = []
    /// Teksten rundt treffet, og filnavnet når ordet bare står inne i et vedlegg (det siste fra utgave 2 av tjenesten)
    var utdrag: String?
    var iVedlegg: String?

    /// De nyeste treffene som ikke ligger i indeksen på enheten, og må finnes på serveren for å kunne vises og åpnes
    static func mangler(_ treff: [EksterntTreff], funnet: [MailItem], høyst: Int = 60) -> [EksterntTreff] {
        let har = Set(funnet.compactMap(Søketreff.messageID))
        return Array(treff.filter { t in Søketreff.messageID(t.messageID).map { !har.contains($0) } ?? false }.prefix(høyst))
    }
}

/// Én side fra en søkekilde
struct EksternSide: Sendable, Equatable {
    var treff: [EksterntTreff] = []
    /// Gis tilbake for å få neste side. nil = ikke flere
    var neste: String?
    /// Kilden rakk ikke alt
    var ufullstendig = false
}

/// En ekstra søkekilde. Brukes av `VisningSok` (søketjenesten på PC-en til Tor), som er av til Tor har skannet koden på PC-en.
/// Kilden svarer med de nyeste treffene først, kaster feil når den ikke er tilgjengelig, og stopper når oppgaven avbrytes.
protocol Søkekilde: Sendable {
    /// Slik den omtales ved antallet treff: «uten <navn>»
    var navn: String { get }
    func søk(_ spørring: MailSearchQuery, kontoer: [String], høyst: Int, iVedlegg: Bool, etter: String?) async throws -> EksternSide
    /// Tor vil prøve igjen: ikke vent ut en pause
    func nyttForsøk() async
}

enum Søkekilder {
    /// Spørres samtidig med serverne og slås sammen uten doble. Er en kilde nede, står det ved antallet treff.
    /// Byttes bare av testene
    nonisolated(unsafe) static var ekstra: [any Søkekilde] = [VisningSok.delt]
}

// MARK: - Hvorfor treffet er med (V4, 23.12.2026)

/// Teksten som vises i forhåndsvisningslinja i et søk: rundt treffet, eller hvilket vedlegg ordet står i
enum Søkeutdrag {
    /// nil = den vanlige forhåndsvisningen sier det alt, eller det er ikke kjent hvor treffet er
    /// `tekst`: brødteksten når den ligger på enheten. `ekstern`: det Visning sier om treffet
    static func lag(_ item: MailItem, _ spørring: MailSearchQuery, tekst: String?, iVedlegg: Bool, ekstern: EksterntTreff? = nil) -> String? {
        let ordene = (spørring.words + spørring.phrases).map(Søketekst.normaliser).filter { !$0.isEmpty }
        let filnavn = spørring.filnavn.map(Søketekst.normaliser)
        guard !ordene.isEmpty || !filnavn.isEmpty else { return nil }
        let hode = Søketekst.normaliser([item.subject, item.senderName, item.sender?.name ?? "", item.senderAddress].joined(separator: " ")
            + " " + (MailItem.all(item.info.toAddresses) + MailItem.all(item.info.ccAddresses)).map { ($0.name ?? "") + " " + $0.address }.joined(separator: " "))
        let igjen = ordene.filter { !Søketekst.starterOrd($0, i: hode) }
        // Det synlige i linja er de første femti tegnene
        let start = Søketekst.normaliser(String((item.preview ?? "").prefix(50)))
        if !igjen.isEmpty, igjen.contains(where: { Søketekst.starterOrd($0, i: start) }) { return nil }
        if let tekst, let r = rundt(igjen, i: tekst) { return r }
        let navn = item.vedleggNavn
        if let fil = navn.first(where: { n in (igjen + filnavn).contains { Søketekst.starterOrd($0, i: Søketekst.normaliser(n)) } }) { return "I vedlegg: " + fil }
        guard !igjen.isEmpty else { return nil }
        if let fil = ekstern?.iVedlegg { return "I vedlegg: " + fil }
        // Teksten er lest og har ikke ordet: da står det inne i et vedlegg
        if tekst != nil, iVedlegg, !navn.isEmpty { return navn.count == 1 ? "I vedlegg: " + navn[0] : "I et av \(navn.count) vedlegg" }
        return tekst == nil ? ekstern?.utdrag : nil
    }

    /// Et stykke av teksten som begynner et par ord før det første treffet, så treffet synes på én linje
    static func rundt(_ ordene: [String], i tekst: String) -> String? {
        guard !ordene.isEmpty else { return nil }
        let biter = tekst.prefix(60_000).split(whereSeparator: \.isWhitespace)
        var norm: [String] = []
        norm.reserveCapacity(biter.count)
        for b in biter { norm.append(Søketekst.normaliser(String(b))) }
        let delt = ordene.map { $0.split(whereSeparator: \.isWhitespace).map(String.init) }.filter { !$0.isEmpty }
        let treff = norm.indices.first { i in
            delt.contains { ord in
                guard Søketekst.starterOrd(ord[0], i: norm[i]) else { return false }
                if ord.count == 1 { return true }
                guard i + ord.count <= norm.count else { return false }
                return norm[i..<i + ord.count].joined(separator: " ").contains(ord.joined(separator: " "))
            }
        }
        guard let treff else { return nil }
        var fra = treff, plass = 24
        while fra > 0, treff - fra < 4, biter[fra - 1].count < plass { fra -= 1; plass -= biter[fra].count + 1 }
        var ut = ""
        for b in biter[fra...] {
            guard ut.isEmpty || ut.count + b.count < 160 else { break }
            ut += (ut.isEmpty ? "" : " ") + b.prefix(160)
        }
        return ut
    }
}
