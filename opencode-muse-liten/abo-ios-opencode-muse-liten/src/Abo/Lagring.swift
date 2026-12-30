import Foundation

/// Lista som tekst. Signaturene kan ikke endres.
enum Lagring {
    static func skriv(_ alle: [Abonnement]) -> String {
        alle.map { a in
            let stoppet = a.stoppet.map { String(describing: $0) } ?? ""
            return [escaper(a.id), escaper(a.navn), String(a.prisOre), String(describing: a.start), String(a.hverMaaned), String(a.delesMed), escaper(stoppet)].joined(separator: ";")
        }.joined(separator: "\n")
    }
    static func les(_ tekst: String) -> [Abonnement] {
        var resultat: [Abonnement] = []
        for linje in tekst.components(separatedBy: "\n") {
            let linje = linje.hasSuffix("\r") ? String(linje.dropLast()) : linje
            if linje.isEmpty { continue }
            if let a = lesNy(linje) { resultat.append(a); continue }
            if let a = lesGammel(linje) { resultat.append(a) }
        }
        return resultat
    }
    private static func escaper(_ s: String) -> String {
        var ut = ""
        for c in s {
            switch c {
            case "\\": ut += "\\\\"
            case ";": ut += "\\;"
            case "\n": ut += "\\n"
            case "\r": ut += "\\r"
            default: ut.append(c)
            }
        }
        return ut
    }
    private static func lesNy(_ linje: String) -> Abonnement? {
        var felt: [String] = []
        var innevaerende = ""
        var i = linje.startIndex
        while i < linje.endIndex {
            let c = linje[i]
            if c == "\\" {
                let neste = linje.index(after: i)
                if neste < linje.endIndex {
                    switch linje[neste] {
                    case "\\": innevaerende.append("\\")
                    case ";": innevaerende.append(";")
                    case "n": innevaerende.append("\n")
                    case "r": innevaerende.append("\r")
                    default: innevaerende.append(linje[neste])
                    }
                    i = linje.index(after: neste)
                } else {
                    return nil
                }
            } else if c == ";" {
                felt.append(innevaerende); innevaerende = ""
                i = linje.index(after: i)
            } else {
                innevaerende.append(c)
                i = linje.index(after: i)
            }
        }
        felt.append(innevaerende)
        guard felt.count == 7 else { return nil }
        guard let prisOre = Int(felt[2]), let start = Dag(felt[3]), let hverMaaned = Int(felt[4]), let delesMed = Int(felt[5]), hverMaaned >= 1, delesMed >= 1 else { return nil }
        var stoppet: Dag? = nil
        if !felt[6].isEmpty {
            guard let d = Dag(felt[6]) else { return nil }
            stoppet = d
        }
        return Abonnement(id: felt[0], navn: felt[1], prisOre: prisOre, start: start, hverMaaned: hverMaaned, delesMed: delesMed, stoppet: stoppet)
    }
    private static func lesGammel(_ linje: String) -> Abonnement? {
        let felt = linje.split(separator: ";", omittingEmptySubsequences: false).map { String($0) }
        guard felt.count == 4, !felt[0].isEmpty, !felt[1].isEmpty, let prisOre = prisIkr(felt[2]), let start = Dag(felt[3]) else { return nil }
        return Abonnement(id: felt[0], navn: felt[1], prisOre: prisOre, start: start, hverMaaned: 1, delesMed: 1, stoppet: nil)
    }
    private static func prisIkr(_ s: String) -> Int? {
        let deler = s.split(separator: ",", omittingEmptySubsequences: false).map { String($0) }
        if deler.count == 1 {
            guard let kroner = Int(deler[0]), kroner >= 0 else { return nil }
            return kroner * 100
        }
        if deler.count == 2 {
            guard let kroner = Int(deler[0]), kroner >= 0, !deler[1].isEmpty, deler[1].count <= 2, deler[1].allSatisfy({ $0.isNumber }), let oere = Int(deler[1]) else { return nil }
            let oere2 = deler[1].count == 1 ? oere * 10 : oere
            return kroner * 100 + oere2
        }
        return nil
    }
}
