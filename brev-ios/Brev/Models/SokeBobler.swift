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
        let verdi = tekst.drop(while: { $0 != ":" }).dropFirst().trimmingCharacters(in: CharacterSet(charactersIn: "\""))
        let navn = SokeBobler.kjenteNavn[tekst.lowercased()].flatMap { $0.isEmpty ? nil : $0 } ?? verdi
        #if os(iOS)
        return Self.kort(navn)
        #else
        return navn
        #endif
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
