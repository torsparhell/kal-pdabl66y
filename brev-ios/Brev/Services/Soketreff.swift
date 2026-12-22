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

// MARK: - Flere søkekilder

/// Et treff fra en søkekilde utenfor telefonen og e-postserverne. Bare det som trengs for å finne e-posten igjen:
/// Brev slår den opp på Message-ID i indeksen, så treffet vises og arkiveres som alle andre.
struct EksterntTreff: Sendable, Equatable {
    var messageID: String
    /// Mappene e-posten ligger i (Gmail: etikettene). Trengs når den ligger i en egen mappe Brev ikke har i indeksen
    var mapper: [String] = []

    /// De nyeste treffene som ikke ligger i indeksen på enheten, og må finnes på serveren for å kunne vises og åpnes
    static func mangler(_ treff: [EksterntTreff], funnet: [MailItem], høyst: Int = 60) -> [EksterntTreff] {
        let har = Set(funnet.compactMap(Søketreff.messageID))
        return Array(treff.filter { t in Søketreff.messageID(t.messageID).map { !har.contains($0) } ?? false }.prefix(høyst))
    }
}

/// En ekstra søkekilde. Brukes av `VisningSok` (søketjenesten på PC-en til Tor), som er av til Tor har skannet koden på PC-en.
/// Kilden svarer med de nyeste treffene først, kaster feil når den ikke er tilgjengelig, og stopper når oppgaven avbrytes.
protocol Søkekilde: Sendable {
    var navn: String { get }
    func søk(_ spørring: MailSearchQuery, kontoer: [String], høyst: Int) async throws -> [EksterntTreff]
}

enum Søkekilder {
    /// Spørres samtidig med serverne og slås sammen uten doble. Er en kilde av eller nede, merkes det ikke.
    /// Byttes bare av testene
    nonisolated(unsafe) static var ekstra: [any Søkekilde] = [VisningSok.delt]
}
