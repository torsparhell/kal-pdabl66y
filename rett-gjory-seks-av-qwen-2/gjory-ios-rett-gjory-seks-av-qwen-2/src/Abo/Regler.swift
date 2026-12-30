import Foundation
enum Regler {
    private static let alfabet = Array("abcdefghijklmnopqrstuvwxyzæøå")
    private static func rang(_ c: Character) -> Int { alfabet.firstIndex(of: c) ?? alfabet.count + Int(c.unicodeScalars.first?.value ?? 0) }
    private static func navnFoer(_ a: String, _ b: String) -> Bool { let x = Array(a.lowercased()), y = Array(b.lowercased()); for i in 0..<min(x.count, y.count) { let r = rang(x[i]) - rang(y[i]); if r != 0 { return r < 0 } }; return x.count < y.count }
    private static func neste(_ fra: Dag, _ m: Set<Int>) -> Dag { var a = fra.aar, x = fra.maaned; repeat { x += 1; if x > 12 { x = 1; a += 1 } } while !m.contains(x); return Dag(a, x, 1) }
    static func forfall(_ o: Oppgave, iDag: Dag, ferier: [Ferie] = []) -> Dag? {
        if o.pauset || o.slettet { return nil }; var f = iDag
        if let s = o.sistGjort { var igjen = o.intervallDager; f = s; while igjen > 0 { f = f.pluss(1); if !ferier.contains(where: { f >= $0.fra && f <= $0.til }) { igjen -= 1 } } }
        if !o.maaneder.isEmpty { if !o.maaneder.contains(f.maaned) { f = neste(f, o.maaneder) }; if f < iDag, !o.maaneder.contains(iDag.maaned) { f = neste(iDag, o.maaneder) } }
        return f
    }
    static func dagerIgjen(_ o: Oppgave, iDag: Dag, ferier: [Ferie] = []) -> Int? { forfall(o, iDag: iDag, ferier: ferier).map { iDag.dager(til: $0) } }
    static func statusTekst(_ o: Oppgave, iDag: Dag, ferier: [Ferie] = []) -> String { guard let n = dagerIgjen(o, iDag: iDag, ferier: ferier) else { return "På pause" }; if n == 0 { return o.sistGjort == nil ? "Aldri gjort" : "I dag" }; return n == 1 ? "I morgen" : n > 1 ? "Om \(n) dager" : n == -1 ? "1 dag over" : "\(-n) dager over" }
    static func aaGjore(_ oppgaver: [Oppgave], iDag: Dag, bare: Person? = nil, ferier: [Ferie] = []) -> [Oppgave] {
        let n = { (o: Oppgave) in dagerIgjen(o, iDag: iDag, ferier: ferier) ?? 1 }
        return oppgaver.filter { o in n(o) <= 0 && (bare == nil || o.hvem == .begge || o.hvem.rawValue == (bare == .anna ? "anna" : "bjorn") || o.hvem == .annenhver && o.tur == bare) }.sorted { n($0) != n($1) ? n($0) < n($1) : navnFoer($0.navn, $1.navn) }
    }
    static func perDag(_ gjort: [Gjort], aar: Int, maaned: Int) -> [DagSum] { (1...Dag.antall(aar, maaned)).map { n in let g = gjort.filter { $0.dato == Dag(aar, maaned, n) }; return DagSum(dag: n, anna: g.filter { $0.person == .anna }.count, bjorn: g.filter { $0.person == .bjorn }.count) } }
    static func samlet(_ gjort: [Gjort], aar: Int, maaned: Int) -> [DagSum] { var a = 0, b = 0; return perDag(gjort, aar: aar, maaned: maaned).map { a += $0.anna; b += $0.bjorn; return DagSum(dag: $0.dag, anna: a, bjorn: b) } }
}
