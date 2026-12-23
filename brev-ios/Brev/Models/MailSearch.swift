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
/// - `emne:faktura` – bare i emnefeltet. `vedlegg:kontrakt` – bare i filnavnene
/// - `har:vedlegg` – bare e-poster med vedlegg
/// - `etter:1.12.2026` – fra og med den dagen. `før:1.12.2026` – før den dagen. Også 2026-12-01, 1.12 og 2026
/// - `-ord`, `-"to ord"`, `-fra:ola@eksempel.no` – uten det
///
/// Flere `fra:` (to kontaktbobler) betyr «fra en av dem», og det samme med `til:`. Alt annet må stemme samtidig.
/// Reglene er de samme i det som er lastet, indeksen, på e-postserverne og på Visning (S19 og S27, 23.12.2026).
struct MailSearchQuery: Equatable, Sendable {
    var words: [String] = []
    var phrases: [String] = []
    var from: [String] = []
    var to: [String] = []
    var subject: [String] = []
    var filnavn: [String] = []
    var harVedlegg = false
    /// til: gjelder bare Til-feltet på serveren, ikke Kopi (ryddingen av utkast som er sendt)
    var bareTil = false
    /// Fra og med / før
    var etter: Date?
    var før: Date?

    enum Felt: String, Sendable { case fra, til, emne, vedlegg }
    /// Det e-posten ikke skal ha. Uten felt: ingen steder, heller ikke i teksten
    struct Uten: Equatable, Sendable {
        var felt: Felt?
        var tekst: String
        var frase = false
    }
    var uten: [Uten] = []

    private static let operatorer: [String: String] = [
        "fra": "fra", "from": "fra", "til": "til", "to": "til", "emne": "emne", "subject": "emne", "vedlegg": "vedlegg", "filename": "vedlegg",
        "har": "har", "has": "har", "før": "før", "before": "før", "etter": "etter", "after": "etter"]

    init(_ text: String) {
        var rest = Substring(text)
        while let start = rest.firstIndex(where: { !$0.isWhitespace }) {
            rest = rest[start...]
            var token: String
            var quoted = false
            // Operator, f.eks. fra:"Ola Nordmann"
            var op: String?
            // Minus rett foran et ord, en frase eller en operator: uten det. «e-post» og « - » er som før
            var minus = false
            if rest.first == "-", let neste = rest.dropFirst().first, neste.isLetter || neste.isNumber || "\"“«".contains(neste) {
                minus = true
                rest = rest.dropFirst()
            }
            let space = rest.firstIndex(where: \.isWhitespace) ?? rest.endIndex
            if let colon = rest.firstIndex(of: ":"), colon < space {
                let key = rest[..<colon].lowercased()
                if let kjent = Self.operatorer[key] {
                    op = kjent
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
            if minus {
                switch op {
                case nil: uten.append(Uten(felt: nil, tekst: token, frase: quoted))
                case let o?: if let felt = Felt(rawValue: o) { uten.append(Uten(felt: felt, tekst: token, frase: quoted)) }
                }
                continue
            }
            switch op {
            case "fra": from.append(token)
            case "til": to.append(token)
            case "emne": subject.append(token)
            case "vedlegg": filnavn.append(token)
            case "har": if ["vedlegg", "attachment"].contains(where: { $0.hasPrefix(token.lowercased()) }) { harVedlegg = true }
            // En dato som ikke er skrevet ferdig, betyr ingenting ennå
            case "før": før = Self.dato(token)
            case "etter": etter = Self.dato(token)
            default: if quoted { phrases.append(token) } else { words.append(token) }
            }
        }
    }

    /// 1.12.2026, 1.12.26, 1.12 (i år), 2026-12-01 eller 2026
    static func dato(_ tekst: String, nå: Date = Date()) -> Date? {
        let kal = CalendarMath.cal
        let tall = tekst.split(whereSeparator: { ".-/".contains($0) }).map { Int($0) ?? -1 }
        guard !tall.isEmpty, tall.count <= 3, !tall.contains(where: { $0 < 0 }) else { return nil }
        var d = DateComponents()
        if tall[0] >= 1900 {
            d.year = tall[0]; d.month = tall.count > 1 ? tall[1] : 1; d.day = tall.count > 2 ? tall[2] : 1
        } else {
            guard tall.count > 1 else { return nil }
            d.day = tall[0]; d.month = tall[1]
            d.year = tall.count > 2 ? (tall[2] < 100 ? 2000 + tall[2] : tall[2]) : kal.component(.year, from: nå)
        }
        guard let år = d.year, 1900...2200 ~= år, 1...12 ~= d.month!, 1...31 ~= d.day!, let ut = kal.date(from: d),
              kal.component(.day, from: ut) == d.day! else { return nil }
        return ut
    }

    var isEmpty: Bool { !harTekst && !harVedlegg && etter == nil && før == nil && uten.isEmpty }
    /// Noe å lete etter, ikke bare avgrensninger
    var harTekst: Bool { !(words.isEmpty && phrases.isEmpty && from.isEmpty && to.isEmpty && subject.isEmpty && filnavn.isEmpty) }
    /// Ord som ikke skal stå noe sted, heller ikke i brødteksten
    var utenOrd: [String] { uten.filter { $0.felt == nil }.map(\.tekst) }

    /// Treff i det som allerede er hentet. Brødteksten søkes i indeksen (Epostindeks).
    /// `tekst`: brødteksten (Søketekst.brødtekst) når den er hentet for å avgjøre om ordet står utenfor vedleggene.
    func matches(_ item: MailItem, tekst: String = "") -> Bool {
        let felt = Self.søkefelt(item)
        guard hodetPasser(item) else { return false }
        for u in utenOrd.map(Søketekst.normaliser) where Søketekst.starterOrd(u, i: tekst) { return false }
        let ord = (words + phrases).map(Søketekst.normaliser)
        guard !ord.isEmpty else { return true }
        let forhåndsvisning = Søketekst.normaliser(item.preview ?? "")
        for o in ord where !Søketekst.starterOrd(o, i: felt.alt) && !Søketekst.starterOrd(o, i: forhåndsvisning)
            && !Søketekst.starterOrd(o, i: tekst) { return false }
        return true
    }

    /// En hel adresse etter fra: eller til:, som i kontaktboblen, er et rent filter på nøyaktig den adressen (Tor 23.12.2026)
    static func erAdresse(_ s: String) -> Bool {
        s.contains("@") && s.wholeMatch(of: #/[^\s@"<>,;]+@[^\s@"<>,;]+\.[^\s@"<>,;.]{2,}/#) != nil
    }
    var harAdresse: Bool { (from + to).contains(where: Self.erAdresse) }

    /// I Sendt og Kladd er alle avsenderne deg selv, så kontaktboblen betyr mottakeren der
    var tilMottaker: MailSearchQuery {
        var q = self
        q.to += q.from.filter(Self.erAdresse)
        q.from.removeAll(where: Self.erAdresse)
        q.uten = q.uten.map { $0.felt == .fra && Self.erAdresse($0.tekst) ? Uten(felt: .til, tekst: $0.tekst, frase: $0.frase) : $0 }
        return q
    }

    private static func avsenderPasser(_ t: String, _ item: MailItem, _ felt: Søkefelt) -> Bool {
        erAdresse(t) ? item.senderAddress.lowercased() == t.lowercased() : Søketekst.starterOrd(Søketekst.normaliser(t), i: felt.avsender)
    }
    private static func mottakerPasser(_ t: String, _ item: MailItem, _ felt: Søkefelt) -> Bool {
        erAdresse(t)
            ? (MailItem.all(item.info.toAddresses) + MailItem.all(item.info.ccAddresses)).contains { $0.address.lowercased() == t.lowercased() }
            : Søketekst.starterOrd(Søketekst.normaliser(t), i: felt.mottakere)
    }

    /// Alt som står i hodet: fra:, til:, emne: og avgrensningene
    func hodetPasser(_ item: MailItem) -> Bool {
        let felt = Self.søkefelt(item)
        return (from.isEmpty || from.contains { Self.avsenderPasser($0, item, felt) })
            && (to.isEmpty || to.contains { Self.mottakerPasser($0, item, felt) })
            && subject.allSatisfy { Søketekst.starterOrd(Søketekst.normaliser($0), i: felt.emne) }
            && avgrensningPasser(item)
    }

    /// Dato, vedlegg og det som ikke skal være der. Gjelder svarene fra alle kildene, også når serveren ikke kan spørres om det
    func avgrensningPasser(_ item: MailItem) -> Bool {
        if let etter, item.date < etter { return false }
        if let før, item.date >= før { return false }
        if harVedlegg, item.vedleggNavn.isEmpty { return false }
        guard !uten.isEmpty || !filnavn.isEmpty else { return true }
        let felt = Self.søkefelt(item)
        guard filnavn.allSatisfy({ Søketekst.starterOrd(Søketekst.normaliser($0), i: felt.vedlegg) }) else { return false }
        return !uten.contains { u in
            let n = Søketekst.normaliser(u.tekst)
            switch u.felt {
            case nil: return Søketekst.starterOrd(n, i: felt.alt) || Søketekst.starterOrd(n, i: Søketekst.normaliser(item.preview ?? ""))
            case .fra: return Self.avsenderPasser(u.tekst, item, felt)
            case .til: return Self.mottakerPasser(u.tekst, item, felt)
            case .emne: return Søketekst.starterOrd(n, i: felt.emne)
            case .vedlegg: return Søketekst.starterOrd(n, i: felt.vedlegg)
            }
        }
    }
    var harAvgrensning: Bool { harVedlegg || etter != nil || før != nil || !uten.isEmpty || !filnavn.isEmpty }

    /// Søkeordene som passer med navn Tor selv har gitt en adresse (NameBook): ord → adressene
    var egneNavn: [String: [String]] {
        var ut: [String: [String]] = [:]
        let navn = NameBook.alle.map { (adresse: $0.key, navn: Søketekst.normaliser($0.value)) }
            + NameBook.alleTidligere.flatMap { a in a.value.map { (adresse: a.key, navn: Søketekst.normaliser($0.navn)) } }
        for ord in Set(words + phrases + from) {
            let n = Søketekst.normaliser(ord)
            guard n.count > 1 else { continue }
            // Starten av et ord, som i resten av søket: «leder» skal ikke gi den du har kalt «Nestleder» (kontroll 23.12.2026)
            let treff = Set(navn.filter { Søketekst.starterOrd(n, i: $0.navn) }.map(\.adresse))
            if !treff.isEmpty { ut[ord] = Array(treff.sorted().prefix(200)) }
        }
        return ut
    }

    private static func sitert(_ t: String) -> String {
        // Uten anførselstegn holder starten av ordet, som i resten av søket
        let ren = t.replacingOccurrences(of: "\"", with: " ")
        return ren.contains(where: \.isWhitespace) ? "\"" + ren + "\"" : ren
    }

    /// Det som skal finnes, slik søketjenesten på Visning forstår det (samme ord som i søkefeltet)
    var norsk: String {
        (words + phrases.map(Self.sitert) + from.map { "fra:" + Self.sitert($0) } + to.map { "til:" + Self.sitert($0) }
            + subject.map { "emne:" + Self.sitert($0) } + filnavn.map { "vedlegg:" + Self.sitert($0) }).joined(separator: " ")
    }
    /// Det som ikke skal finnes. Eget felt: en eldre utgave av tjenesten ville lett etter ordet i stedet
    var norskUten: String { uten.map { ($0.felt.map { $0.rawValue + ":" } ?? "") + Self.sitert($0.tekst) }.joined(separator: " ") }

    /// Søket slik du ville skrevet det på gmail.com (X-GM-RAW)
    var gmail: String {
        func sitat(_ t: String) -> String { "\"" + t.replacingOccurrences(of: "\"", with: " ") + "\"" }
        func enAv(_ felt: String, _ folk: [String]) -> [String] {
            guard !folk.isEmpty else { return [] }
            let ledd = folk.map { felt + ":" + sitat($0) }
            return [ledd.count == 1 ? ledd[0] : "{" + ledd.joined(separator: " ") + "}"]   // { } betyr «en av dem»
        }
        let navn: [Felt: String] = [.fra: "from:", .til: "to:", .emne: "subject:", .vedlegg: "filename:"]
        var ut = words.map { $0.replacingOccurrences(of: "\"", with: "") }.filter { !$0.isEmpty } + phrases.map(sitat)
        ut += enAv("from", from) + enAv("to", to) + subject.map { "subject:" + sitat($0) } + filnavn.map { "filename:" + sitat($0) }
        if harVedlegg { ut.append("has:attachment") }
        if let etter { ut.append("after:\(Int(etter.timeIntervalSince1970) - 1)") }   // «after» er etter sekundet
        if let før { ut.append("before:\(Int(før.timeIntervalSince1970))") }
        ut += uten.map { "-" + ($0.felt.flatMap { navn[$0] } ?? "") + sitat($0.tekst) }
        return ut.joined(separator: " ")
    }

    /// Emne, avsender og mottakere med små bokstaver, laget én gang per e-post. Før ble de bygget på nytt for
    /// hver post i årsindeksen (titusenvis) for hvert tastetrykk i søkefeltet (yt-brev-11).
    private struct Søkefelt { let emne: String; let avsender: String; let mottakere: String; let vedlegg: String; let alt: String }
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
        let f = Søkefelt(emne: emne, avsender: avsender, mottakere: mottakere, vedlegg: vedlegg, alt: emne + " " + avsender + " " + mottakere + " " + vedlegg)
        feltLås.lock()
        if feltLager.count >= 80_000 { feltLager.removeAll(keepingCapacity: true) }
        feltLager[item.id] = f
        feltLås.unlock()
        return f
    }

    /// Søket slik IMAP-serveren forstår det (TEXT søker i både overskrifter og innhold). «Uten» og `har:vedlegg` siles etterpå:
    /// serveren finner deler av ord, og «-leder» ville tatt bort nestlederen også. Datoen på serveren er dagen e-posten kom,
    /// så den får et par dager slakk
    var criteria: [SearchCriteria] {
        func enAv(_ ledd: [SearchCriteria]) -> [SearchCriteria] {
            ledd.first.map { [ledd.dropFirst().reduce($0) { .or($0, $1) }] } ?? []
        }
        var list: [SearchCriteria] = []
        list += enAv(from.map { .from($0) })
        list += enAv(to.map { bareTil ? .to($0) : .or(.to($0), .cc($0)) })
        list += subject.map { .subject($0) }
        list += (words + phrases + filnavn).map { .text($0) }
        if let etter { list.append(.since(etter.addingTimeInterval(-2 * 86400))) }
        if let før { list.append(.before(før.addingTimeInterval(2 * 86400))) }
        return list.isEmpty ? [.all] : list
    }
}
