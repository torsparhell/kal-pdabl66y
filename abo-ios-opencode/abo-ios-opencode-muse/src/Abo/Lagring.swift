import Foundation

/// Lista som tekst. Signaturene kan ikke endres.
enum Lagring {
    static func skriv(_ alle: [Abonnement]) -> String {
        alle.map { a in
            let felt = ["A2", a.id, a.navn, String(a.prisOre), a.start.description, String(a.hverMaaned), String(a.delesMed), a.stoppet?.description ?? ""]
            return felt.map(escape).joined(separator: ";")
        }.joined(separator: "\n")
    }
    static func les(_ tekst: String) -> [Abonnement] {
        var ut: [Abonnement] = []
        for linje in tekst.components(separatedBy: "\n") {
            let l = linje.hasSuffix("\r") ? String(linje.dropLast()) : linje
            if l.trimmingCharacters(in: .whitespaces).isEmpty { continue }
            if let a = lesNy(l) { ut.append(a); continue }
            if let a = lesGammel(l) { ut.append(a) }
        }
        return ut
    }
    private static func escape(_ s: String) -> String {
        var ut = ""
        for c in s {
            switch c {
            case "\\": ut += "\\\\"
            case ";": ut += "\\;"
            case "\n": ut += "\\n"
            case "\r": ut += "\\r"
            case "\"": ut += "\\\""
            default: ut += String(c)
            }
        }
        return ut
    }
    private static func feltFra(_ linje: String) -> [String] {
        var felt: [String] = []
        var nå = ""
        var i = linje.startIndex
        while i < linje.endIndex {
            let c = linje[i]
            if c == "\\" && linje.index(after: i) < linje.endIndex {
                let neste = linje.index(after: i)
                let n = linje[neste]
                switch n {
                case "n": nå += "\n"
                case "r": nå += "\r"
                case "\\": nå += "\\"
                case ";": nå += ";"
                case "\"": nå += "\""
                default: nå += "\\"; nå += String(n)
                }
                i = linje.index(after: neste)
            } else if c == ";" {
                felt.append(nå); nå = ""
                i = linje.index(after: i)
            } else {
                nå += String(c)
                i = linje.index(after: i)
            }
        }
        felt.append(nå)
        return felt
    }
    private static func lesNy(_ linje: String) -> Abonnement? {
        let f = feltFra(linje)
        guard f.count == 8, f[0] == "A2", let pris = Int(f[3]), let start = Dag(f[4]), let hver = Int(f[5]), let deles = Int(f[6]) else { return nil }
        let stoppet: Dag?
        if f[7].isEmpty { stoppet = nil }
        else if let d = Dag(f[7]) { stoppet = d }
        else { return nil }
        return Abonnement(id: f[1], navn: f[2], prisOre: pris, start: start, hverMaaned: hver, delesMed: deles, stoppet: stoppet)
    }
    private static func lesGammel(_ linje: String) -> Abonnement? {
        let f = linje.split(separator: ";", omittingEmptySubsequences: false).map(String.init)
        guard f.count == 4, !f[0].isEmpty, let pris = prisFra(f[2]), let start = Dag(f[3]) else { return nil }
        return Abonnement(id: f[0], navn: f[1], prisOre: pris, start: start, hverMaaned: 1, delesMed: 1, stoppet: nil)
    }
    private static func prisFra(_ tekst: String) -> Int? {
        let s = tekst.replacingOccurrences(of: " ", with: "").replacingOccurrences(of: "\t", with: "")
        guard !s.isEmpty else { return nil }
        let tegn = s.hasPrefix("-") ? "-" : ""
        let rest = s.hasPrefix("-") || s.hasPrefix("+") ? String(s.dropFirst()) : s
        guard !rest.isEmpty else { return nil }
        var deler: [String] = []
        var nå = ""
        for c in rest {
            if c == "," || c == "." {
                if !nå.isEmpty || !deler.isEmpty { deler.append(nå); nå = "" }
                else { return nil }
                if deler.count == 1 { /* neste del */ }
            } else if c.isNumber { nå += String(c) } else { return nil }
        }
        deler.append(nå)
        guard deler.count == 1 || deler.count == 2 else { return nil }
        guard let helt = Int(deler[0]), deler[0].allSatisfy({ $0.isNumber }) else { return nil }
        if deler.count == 1 { return (tegn == "-" ? -1 : 1) * helt * 100 }
        let brøk = deler[1]
        guard brøk.allSatisfy({ $0.isNumber }) else { return nil }
        let brøkTall = brøk.isEmpty ? 0 : Int(brøk) ?? 0
        var skala = 1
        for _ in 0..<brøk.count { skala *= 10 }
        let oreBrøk = (brøkTall * 100 + skala / 2) / skala
        return (tegn == "-" ? -1 : 1) * (helt * 100 + oreBrøk)
    }
}
