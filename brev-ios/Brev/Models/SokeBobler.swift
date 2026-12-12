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
        if let navn = SokeBobler.kjenteNavn[tekst.lowercased()], !navn.isEmpty { return navn }
        let verdi = tekst.drop(while: { $0 != ":" }).dropFirst()
        return verdi.trimmingCharacters(in: CharacterSet(charactersIn: "\""))
    }
}

enum SokeBobler {
    /// Navn på personer valgt fra forslagene, så fra:adresse vises med navnet
    nonisolated(unsafe) static var kjenteNavn: [String: String] = [:]

    static func husk(navn: String, for token: String) {
        let t = token.trimmingCharacters(in: .whitespaces).lowercased()
        let n = navn.trimmingCharacters(in: CharacterSet(charactersIn: "\" "))
        if !n.isEmpty { kjenteNavn[t] = n }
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
