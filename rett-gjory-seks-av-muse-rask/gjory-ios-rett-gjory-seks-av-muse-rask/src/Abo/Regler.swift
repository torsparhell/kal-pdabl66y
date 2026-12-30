import Foundation
enum Regler {
    private static func neste(_ fra: Dag, _ m: Set<Int>) -> Dag { var a = fra.aar, x = fra.maaned; repeat { x += 1; if x > 12 { x = 1; a += 1 } } while !m.contains(x); return Dag(a, x, 1) }
    static func forfall(_ o: Oppgave, iDag: Dag, ferier: [Ferie] = []) -> Dag? {
        if o.pauset || o.slettet { return nil }; var f = iDag
        if let s = o.sistGjort { var igjen = o.intervallDager; f = s; while igjen > 0 { f = f.pluss(1); if !ferier.contains(where: { f >= $0.fra && f <= $0.til }) { igjen -= 1 } } }
        if !o.maaneder.isEmpty { if !o.maaneder.contains(f.maaned) { f = neste(f, o.maaneder) }; if f < iDag, !o.maaneder.contains(iDag.maaned) { f = neste(iDag, o.maaneder) } }
        return f
    }
    static func dagerIgjen(_ o: Oppgave, iDag: Dag, ferier: [Ferie] = []) -> Int? { forfall(o, iDag: iDag, ferier: ferier).map { iDag.dager(til: $0) } }
    static func statusTekst(_ o: Oppgave, iDag: Dag, ferier: [Ferie] = []) -> String { guard let n = dagerIgjen(o, iDag: iDag, ferier: ferier) else { return "På pause" }; if n == 0 { return o.sistGjort == nil ? "Aldri gjort" : "I dag" }; return n == 1 ? "I morgen" : n > 1 ? "Om \(n) dager" : n == -1 ? "1 dag over" : "\(-n) dager over" }
    private static func norskRang(_ c: Character) -> Int { switch c { case "a": return 1; case "b": return 2; case "c": return 3; case "d": return 4; case "e": return 5; case "f": return 6; case "g": return 7; case "h": return 8; case "i": return 9; case "j": return 10; case "k": return 11; case "l": return 12; case "m": return 13; case "n": return 14; case "o": return 15; case "p": return 16; case "q": return 17; case "r": return 18; case "s": return 19; case "t": return 20; case "u": return 21; case "v": return 22; case "w": return 23; case "x": return 24; case "y": return 25; case "z": return 26; case "æ": return 27; case "ø": return 28; case "å": return 29; default: return 1000 + Int(c.unicodeScalars.first?.value ?? 0) } }
    private static func norskMindre(_ a: String, _ b: String) -> Bool { let x = Array(a.lowercased()), y = Array(b.lowercased()); var i = 0; while i < x.count && i < y.count { let r1 = norskRang(x[i]), r2 = norskRang(y[i]); if r1 != r2 { return r1 < r2 }; i += 1 }; return x.count < y.count }
    static func aaGjore(_ oppgaver: [Oppgave], iDag: Dag, bare: Person? = nil, ferier: [Ferie] = []) -> [Oppgave] {
        let n = { (o: Oppgave) in dagerIgjen(o, iDag: iDag, ferier: ferier) ?? 1 }
        return oppgaver.filter { o in n(o) <= 0 && (bare == nil || o.hvem == .begge || o.hvem.rawValue == (bare == .anna ? "anna" : "bjorn") || o.hvem == .annenhver && o.tur == bare) }.sorted { n($0) != n($1) ? n($0) < n($1) : norskMindre($0.navn, $1.navn) }
    }
    static func perDag(_ gjort: [Gjort], aar: Int, maaned: Int) -> [DagSum] { (1...Dag.antall(aar, maaned)).map { n in let g = gjort.filter { $0.dato == Dag(aar, maaned, n) }; return DagSum(dag: n, anna: g.filter { $0.person == .anna }.count, bjorn: g.filter { $0.person == .bjorn }.count) } }
    static func samlet(_ gjort: [Gjort], aar: Int, maaned: Int) -> [DagSum] { var a = 0, b = 0; return perDag(gjort, aar: aar, maaned: maaned).map { a += $0.anna; b += $0.bjorn; return DagSum(dag: $0.dag, anna: a, bjorn: b) } }
}
