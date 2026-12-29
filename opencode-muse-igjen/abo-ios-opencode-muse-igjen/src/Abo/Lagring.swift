import Foundation

/// Lista som tekst. Signaturene kan ikke endres.
enum Lagring {
    private static func koder(_ tekst: String) -> String {
        var resultat = ""
        for tegn in tekst {
            switch tegn {
            case "\\": resultat += "\\\\"
            case "\n": resultat += "\\n"
            case "\r": resultat += "\\r"
            case "\t": resultat += "\\t"
            case ";": resultat += "\\;"
            case "\"": resultat += "\\\""
            default: resultat.append(tegn)
            }
        }
        return resultat
    }

    private static func delOpp(_ linje: String) -> [String] {
        var felter: [String] = []
        var felt = ""
        var i = linje.startIndex
        while i < linje.endIndex {
            let tegn = linje[i]
            if tegn == "\\" {
                let neste = linje.index(after: i)
                if neste < linje.endIndex {
                    switch linje[neste] {
                    case "n": felt.append("\n")
                    case "r": felt.append("\r")
                    case "t": felt.append("\t")
                    case "\\": felt.append("\\")
                    case ";": felt.append(";")
                    case "\"": felt.append("\"")
                    default: felt.append(linje[neste])
                    }
                    i = linje.index(after: neste)
                } else {
                    felt.append("\\")
                    i = neste
                }
            } else if tegn == ";" {
                felter.append(felt)
                felt = ""
                i = linje.index(after: i)
            } else {
                felt.append(tegn)
                i = linje.index(after: i)
            }
        }
        felter.append(felt)
        return felter
    }

    private static func prisTilOre(_ tekst: String) -> Int? {
        let renset = tekst.split(separator: " ", omittingEmptySubsequences: true).joined(separator: "")
        guard !renset.isEmpty else { return nil }
        var tegn = renset
        var negativ = false
        if tegn.hasPrefix("-") {
            negativ = true
            tegn.removeFirst()
        } else if tegn.hasPrefix("+") {
            tegn.removeFirst()
        }
        guard !tegn.isEmpty else { return nil }
        let deler = tegn.replacingOccurrences(of: ".", with: ",").split(separator: ",", omittingEmptySubsequences: false)
        guard deler.count <= 2 else { return nil }
        let kroneTekst = deler[0]
        guard kroneTekst.allSatisfy({ $0.isNumber }) else { return nil }
        let kroner = kroneTekst.isEmpty ? 0 : Int(kroneTekst)
        guard kroner != nil else { return nil }
        var ore = kroner! * 100
        if deler.count == 2 {
            let brøk = deler[1]
            guard brøk.allSatisfy({ $0.isNumber }) else { return nil }
            if brøk.isEmpty {
                // "99," regnes som 99 kr
            } else if brøk.count == 1 {
                ore += Int(brøk)! * 10
            } else {
                let førsteTo = Int(String(brøk.prefix(2)))!
                ore += førsteTo
                if brøk.count > 2 && brøk[brøk.index(brøk.startIndex, offsetBy: 2)] >= Character("5") {
                    ore += 1
                }
            }
        }
        return negativ ? -ore : ore
    }

    static func skriv(_ alle: [Abonnement]) -> String {
        alle.map { a in
            [
                koder(a.id),
                koder(a.navn),
                String(a.prisOre),
                a.start.description,
                String(a.hverMaaned),
                String(a.delesMed),
                a.stoppet?.description ?? ""
            ].joined(separator: ";")
        }.joined(separator: "\n")
    }

    static func les(_ tekst: String) -> [Abonnement] {
        var resultat: [Abonnement] = []
        for linje in tekst.components(separatedBy: "\n") {
            let linje = linje.hasSuffix("\r") ? String(linje.dropLast()) : linje
            if linje.isEmpty { continue }
            let felter = delOpp(linje)
            if felter.count == 7 {
                guard !felter[0].isEmpty, let pris = Int(felter[2]), let start = Dag(felter[3]),
                      let hver = Int(felter[4]), hver >= 1, let deles = Int(felter[5]), deles >= 1,
                      felter[6].isEmpty || Dag(felter[6]) != nil else { continue }
                resultat.append(Abonnement(id: felter[0], navn: felter[1], prisOre: pris, start: start, hverMaaned: hver, delesMed: deles, stoppet: felter[6].isEmpty ? nil : Dag(felter[6])))
            } else if felter.count == 4 {
                guard !felter[0].isEmpty, let pris = prisTilOre(felter[2]), let start = Dag(felter[3]) else { continue }
                resultat.append(Abonnement(id: felter[0], navn: felter[1], prisOre: pris, start: start, hverMaaned: 1, delesMed: 1, stoppet: nil))
            }
        }
        return resultat
    }
}
