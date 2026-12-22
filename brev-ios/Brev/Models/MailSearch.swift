import Foundation
import SwiftMail

/// Hvor det søkes: bare i mappen du står i (som Spark), eller i alle mapper
enum SearchScope: String, Hashable, Sendable {
    case current, all
}

/// Et søk tolket fra fritekst.
///
/// - `ord ord` – alle ordene må finnes (i emne, avsender, mottaker eller tekst), fra starten av et ord
/// - `"eksakt frase"` – nøyaktig denne teksten
/// - `fra:ola@eksempel.no` – bare fra nøyaktig den adressen. `fra:Ola` – fra en med det navnet
/// - `til:kari@eksempel.no` – til en bestemt person
/// - `emne:faktura` – bare i emnefeltet
struct MailSearchQuery: Equatable, Sendable {
    var words: [String] = []
    var phrases: [String] = []
    var from: [String] = []
    var to: [String] = []
    var subject: [String] = []

    init(_ text: String) {
        var rest = Substring(text)
        while let start = rest.firstIndex(where: { !$0.isWhitespace }) {
            rest = rest[start...]
            var token: String
            var quoted = false
            // Operator, f.eks. fra:"Ola Nordmann"
            var op: String?
            let space = rest.firstIndex(where: \.isWhitespace) ?? rest.endIndex
            if let colon = rest.firstIndex(of: ":"), colon < space {
                let key = rest[..<colon].lowercased()
                if ["fra", "from", "til", "to", "emne", "subject"].contains(key) {
                    op = key
                    rest = rest[rest.index(after: colon)...]
                }
            }
            if rest.first == "\"" || rest.first == "“" || rest.first == "«" {
                let close: Character = rest.first == "«" ? "»" : (rest.first == "“" ? "”" : "\"")
                let inner = rest.dropFirst()
                if let end = inner.firstIndex(where: { $0 == close || $0 == "\"" }) {
                    token = String(inner[..<end])
                    rest = inner[inner.index(after: end)...]
                } else {
                    token = String(inner)
                    rest = inner[inner.endIndex...]
                }
                quoted = true
            } else {
                let end = rest.firstIndex(where: \.isWhitespace) ?? rest.endIndex
                token = String(rest[..<end])
                rest = rest[end...]
            }
            token = token.trimmingCharacters(in: .whitespaces)
            guard !token.isEmpty else { continue }
            switch op {
            case "fra", "from": from.append(token)
            case "til", "to": to.append(token)
            case "emne", "subject": subject.append(token)
            default: if quoted { phrases.append(token) } else { words.append(token) }
            }
        }
    }

    var isEmpty: Bool { words.isEmpty && phrases.isEmpty && from.isEmpty && to.isEmpty && subject.isEmpty }

    /// Treff i det som allerede er hentet. Brødteksten søkes i indeksen (Epostindeks).
    /// `tekst`: brødteksten (Søketekst.brødtekst) når den er hentet for å avgjøre om ordet står utenfor vedleggene.
    func matches(_ item: MailItem, tekst: String = "") -> Bool {
        let felt = Self.søkefelt(item)
        guard hodetPasser(item) else { return false }
        let ord = (words + phrases).map(Søketekst.normaliser)
        guard !ord.isEmpty else { return true }
        let forhåndsvisning = Søketekst.normaliser(item.preview ?? "")
        for o in ord where !Søketekst.starterOrd(o, i: felt.alt) && !Søketekst.starterOrd(o, i: forhåndsvisning)
            && !Søketekst.starterOrd(o, i: tekst) { return false }
        return true
    }

    /// En hel adresse etter fra: eller til:, som i kontaktboblen, er et rent filter på nøyaktig den adressen (Tor 23.12.2026)
    static func erAdresse(_ s: String) -> Bool {
        s.wholeMatch(of: #/[^\s@"<>,;]+@[^\s@"<>,;]+\.[^\s@"<>,;.]{2,}/#) != nil
    }
    var harAdresse: Bool { (from + to).contains(where: Self.erAdresse) }

    /// I Sendt og Kladd er alle avsenderne deg selv, så kontaktboblen betyr mottakeren der
    var tilMottaker: MailSearchQuery {
        var q = self
        q.to += q.from.filter(Self.erAdresse)
        q.from.removeAll(where: Self.erAdresse)
        return q
    }

    /// fra:, til: og emne:
    func hodetPasser(_ item: MailItem) -> Bool {
        let felt = Self.søkefelt(item)
        return from.allSatisfy {
            Self.erAdresse($0) ? item.senderAddress.lowercased() == $0.lowercased() : Søketekst.starterOrd(Søketekst.normaliser($0), i: felt.avsender)
        } && to.allSatisfy { t in
            Self.erAdresse(t)
                ? (MailItem.all(item.info.toAddresses) + MailItem.all(item.info.ccAddresses)).contains { $0.address.lowercased() == t.lowercased() }
                : Søketekst.starterOrd(Søketekst.normaliser(t), i: felt.mottakere)
        } && subject.allSatisfy { Søketekst.starterOrd(Søketekst.normaliser($0), i: felt.emne) }
    }

    /// Søkeordene som passer med navn Tor selv har gitt en adresse (NameBook): ord → adressene
    var egneNavn: [String: [String]] {
        var ut: [String: [String]] = [:]
        let navn = NameBook.alle.map { (adresse: $0.key, navn: Søketekst.normaliser($0.value)) }
            + NameBook.alleTidligere.flatMap { a in a.value.map { (adresse: a.key, navn: Søketekst.normaliser($0.navn)) } }
        for ord in Set(words + phrases + from) {
            let n = Søketekst.normaliser(ord)
            guard n.count > 1 else { continue }
            let treff = Set(navn.filter { $0.navn.contains(n) }.map(\.adresse))
            if !treff.isEmpty { ut[ord] = Array(treff.sorted().prefix(200)) }
        }
        return ut
    }

    /// Søket slik søketjenesten på Visning forstår det (samme ord som i søkefeltet)
    var norsk: String {
        func sitat(_ t: String) -> String {
            // Uten anførselstegn holder starten av ordet, som i resten av søket
            let ren = t.replacingOccurrences(of: "\"", with: " ")
            return ren.contains(where: \.isWhitespace) ? "\"" + ren + "\"" : ren
        }
        return (words + phrases.map(sitat) + from.map { "fra:" + sitat($0) } + to.map { "til:" + sitat($0) } + subject.map { "emne:" + sitat($0) })
            .joined(separator: " ")
    }

    /// Søket slik du ville skrevet det på gmail.com (X-GM-RAW)
    var gmail: String {
        func sitat(_ t: String) -> String { "\"" + t.replacingOccurrences(of: "\"", with: " ") + "\"" }
        return (words.map { $0.replacingOccurrences(of: "\"", with: "") }.filter { !$0.isEmpty } + phrases.map(sitat)
            + from.map { "from:" + sitat($0) } + to.map { "to:" + sitat($0) } + subject.map { "subject:" + sitat($0) })
            .joined(separator: " ")
    }

    /// Emne, avsender og mottakere med små bokstaver, laget én gang per e-post. Før ble de bygget på nytt for
    /// hver post i årsindeksen (titusenvis) for hvert tastetrykk i søkefeltet (yt-brev-11).
    private struct Søkefelt { let emne: String; let avsender: String; let mottakere: String; let alt: String }
    private static let feltLås = NSLock()
    nonisolated(unsafe) private static var feltLager: [String: Søkefelt] = [:]

    /// Tors egne navn på adresser er med i avsenderfeltet: endres et navn, bygges feltene på nytt. Ellers fant søket
    /// ikke det nye navnet før appen ble startet på nytt (kontroll 22.12.2026)
    static func glemSøkefelt() {
        feltLås.lock(); feltLager.removeAll(keepingCapacity: true); feltLås.unlock()
    }

    private static func søkefelt(_ item: MailItem) -> Søkefelt {
        // E-postens id er fast for emne, avsender og mottakere (ny mappe gir ny id); egne navn: se glemSøkefelt
        feltLås.lock()
        if let f = feltLager[item.id] { feltLås.unlock(); return f }
        feltLås.unlock()
        let emne = Søketekst.normaliser(item.subject)
        let avsender = Søketekst.normaliser(item.senderName + " " + (item.sender?.name ?? "") + " " + item.senderAddress)
        // Også kopimottakerne og vedleggsnavnene, som i indeksen
        let mottakere = Søketekst.normaliser((MailItem.all(item.info.toAddresses) + MailItem.all(item.info.ccAddresses))
            .map { ($0.name ?? "") + " " + $0.address }.joined(separator: " "))
        let vedlegg = Søketekst.normaliser(item.info.parts.compactMap(\.filename).joined(separator: " "))
        let f = Søkefelt(emne: emne, avsender: avsender, mottakere: mottakere, alt: emne + " " + avsender + " " + mottakere + " " + vedlegg)
        feltLås.lock()
        if feltLager.count >= 80_000 { feltLager.removeAll(keepingCapacity: true) }
        feltLager[item.id] = f
        feltLås.unlock()
        return f
    }

    /// Søket slik IMAP-serveren forstår det (TEXT søker i både overskrifter og innhold)
    var criteria: [SearchCriteria] {
        var list: [SearchCriteria] = []
        list += from.map { .from($0) }
        list += to.map { .to($0) }
        list += subject.map { .subject($0) }
        list += (words + phrases).map { .text($0) }
        return list.isEmpty ? [.all] : list
    }
}
