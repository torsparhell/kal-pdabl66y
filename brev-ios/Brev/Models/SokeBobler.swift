import Foundation

/// En person i søkefeltet vist som boble (som navnene i e-posthodet), felles for iOS og Mac (Tor 12.12.2026).
/// Søket er fortsatt bare tekst («fra:"Navn" resten»); boblene er bare visningen av fra:/til: først i teksten.
struct SokeBoble: Identifiable, Hashable {
    /// Selve søkeordet, f.eks. fra:"Ola Nordmann Nestleder" eller fra:nestleder@…
    let tekst: String
    var id: String { tekst }

    var erTil: Bool { tekst.lowercased().hasPrefix("til:") }
    var ikon: String { erTil ? "paperplane" : "person.crop.circle" }

    /// Navnet i boblen: kjent navn, ellers verdien uten fra:/til: og anførselstegn
    var visning: String {
        let navn = fulltNavn
        #if os(iOS)
        return Self.kort(navn)
        #else
        return navn
        #endif
    }

    /// Uten forkorting. Navnet huskes fra da boblen ble valgt, ellers er det Tors eget navn på adressen (S15)
    var fulltNavn: String {
        let verdi = tekst.drop(while: { $0 != ":" }).dropFirst().trimmingCharacters(in: CharacterSet(charactersIn: "\""))
        return NameBook.name(for: verdi) ?? SokeBobler.kjenteNavn[tekst.lowercased()].flatMap { $0.isEmpty ? nil : $0 } ?? verdi
    }

    /// iOS kutter boblen med prikker ved en fast bredde, også når feltet har plass (Tor 23.12.2026). Lengre navn vises derfor
    /// til kommaet eller med de ordene som får plass, og en adresse til første punktum: «Leder», «leder@oslo»
    static func kort(_ s: String, plass: Int = 18) -> String {
        guard s.count > plass else { return s }
        if s.contains("@"), !s.contains(" ") {
            let lokal = s.prefix { $0 != "@" }
            let kort = lokal + s.dropFirst(lokal.count).prefix { $0 != "." }
            return kort.count <= plass ? String(kort) : String(lokal)
        }
        let før = s.prefix { $0 != "," }
        var ut = ""
        for ord in før.split(separator: " ") {
            guard ut.isEmpty || ut.count + 1 + ord.count <= plass else { break }
            ut += (ut.isEmpty ? "" : " ") + ord
        }
        return ut.isEmpty ? s : ut
    }
}

enum SokeBobler {
    /// Navn på personer valgt fra forslagene, så fra:adresse vises med navnet
    nonisolated(unsafe) static var kjenteNavn: [String: String] =
        UserDefaults.standard.dictionary(forKey: navnNøkkel) as? [String: String] ?? [:]
    private static let navnNøkkel = "brev.sokenavn"

    static func husk(navn: String, for token: String) {
        let t = token.trimmingCharacters(in: .whitespaces).lowercased()
        let n = navn.trimmingCharacters(in: CharacterSet(charactersIn: "\" "))
        if !n.isEmpty { kjenteNavn[t] = n }
    }

    /// Navnene på personene i nylige søk ligger på enheten, så «Kari Nordmann» ikke blir en adresse etter omstart (S15)
    static func lagreNavn(for nylige: [String]) {
        let alle = nylige.joined(separator: " ").lowercased()
        UserDefaults.standard.set(kjenteNavn.filter { alle.contains($0.key) }, forKey: navnNøkkel)
    }

    /// Søket slik det leses: «Kari Nordmann budsjett» i stedet for «fra:kari@… budsjett»
    static func lesbart(_ tekst: String) -> (tekst: String, ikon: String?) {
        let (bobler, rest) = del(tekst.trimmingCharacters(in: .whitespaces) + " ")
        let navn = bobler.map { ($0.erTil ? "til " : "") + $0.fulltNavn }.joined(separator: ", ")
        return ([navn, rest.trimmingCharacters(in: .whitespaces)].filter { !$0.isEmpty }.joined(separator: " "), bobler.first?.ikon)
    }

    /// Et lagret søk som slutter med en person, trenger et mellomrom til slutt for å bli en boble igjen
    static func ferdig(_ tekst: String) -> String {
        let t = tekst.trimmingCharacters(in: .whitespaces) + " "
        let (bobler, rest) = del(t)
        return !bobler.isEmpty && rest.trimmingCharacters(in: .whitespaces).isEmpty ? t : tekst
    }

    private static let monster = try! NSRegularExpression(
        pattern: #"^\s*((?:fra|til):(?:"[^"]*"|[^\s"]+))\s+"#, options: [.caseInsensitive])

    /// Fullførte fra:/til: først i teksten blir bobler; resten er det du skriver videre
    static func del(_ tekst: String) -> (bobler: [SokeBoble], rest: String) {
        var rest = tekst
        var bobler: [SokeBoble] = []
        while let treff = monster.firstMatch(in: rest, range: NSRange(rest.startIndex..., in: rest)),
              let ord = Range(treff.range(at: 1), in: rest),
              let hele = Range(treff.range, in: rest) {
            bobler.append(SokeBoble(tekst: String(rest[ord])))
            rest = String(rest[hele.upperBound...])
        }
        return (bobler, rest)
    }

    /// Setter bobler og resten sammen til søketeksten igjen
    static func sett(_ bobler: [String], _ rest: String) -> String {
        bobler.map { $0 + " " }.joined() + rest
    }
}
