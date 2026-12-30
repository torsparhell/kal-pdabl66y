import SwiftUI

enum DatoHjelp {
    static let maaneder = ["januar", "februar", "mars", "april", "mai", "juni", "juli", "august", "september", "oktober", "november", "desember"]
    static func tekst(_ d: Dag) -> String { "\(String(d.dag)). \(maaneder[d.maaned - 1]) \(String(d.aar))" }
    static func maanedTekst(_ aar: Int, _ maaned: Int) -> String { "\(maaneder[maaned - 1]) \(String(aar))" }
}
func norCompare(_ a: String, _ b: String) -> Bool {
    func rank(_ c: Character) -> Int {
        switch String(c).lowercased() {
        case "a": return 1
        case "b": return 2
        case "c": return 3
        case "d": return 4
        case "e": return 5
        case "f": return 6
        case "g": return 7
        case "h": return 8
        case "i": return 9
        case "j": return 10
        case "k": return 11
        case "l": return 12
        case "m": return 13
        case "n": return 14
        case "o": return 15
        case "p": return 16
        case "q": return 17
        case "r": return 18
        case "s": return 19
        case "t": return 20
        case "u": return 21
        case "v": return 22
        case "w": return 23
        case "x": return 24
        case "y": return 25
        case "z": return 26
        case "æ": return 27
        case "ø": return 28
        case "å": return 29
        default: return 30
        }
    }
    let aa = Array(a), bb = Array(b)
    for i in 0..<min(aa.count, bb.count) where rank(aa[i]) != rank(bb[i]) { return rank(aa[i]) < rank(bb[i]) }
    return aa.count < bb.count
}
func sorterOppgaver(_ oppgaver: [Oppgave], iDag: Dag) -> [Oppgave] {
    oppgaver.sorted { a, b in
        let da = Regler.dagerIgjen(a, iDag: iDag) ?? Int.max
        let db = Regler.dagerIgjen(b, iDag: iDag) ?? Int.max
        if da != db { return da < db }
        if a.navn != b.navn { return norCompare(a.navn, b.navn) }
        return a.id < b.id
    }
}
