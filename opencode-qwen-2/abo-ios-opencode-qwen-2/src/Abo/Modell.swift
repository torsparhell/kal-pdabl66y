import Foundation

// LÅST FIL: typene er gitt og kan ikke endres.
/// En dato uten klokkeslett og tidssone.
struct Dag: Hashable, Comparable, Codable, CustomStringConvertible {
    let aar: Int, maaned: Int, dag: Int
    init(_ aar: Int, _ maaned: Int, _ dag: Int) { self.aar = aar; self.maaned = maaned; self.dag = dag }
    /// «2027-01-31». nil når datoen ikke finnes.
    init?(_ tekst: String) {
        let d = tekst.split(separator: "-", omittingEmptySubsequences: false)
        guard d.count == 3, d[0].count == 4, d[1].count == 2, d[2].count == 2, let a = Int(d[0]), let m = Int(d[1]), let g = Int(d[2]), (1...12).contains(m), g >= 1, g <= Dag.antall(a, m) else { return nil }
        self.init(a, m, g)
    }
    var description: String { String(format: "%04d-%02d-%02d", aar, maaned, dag) }
    static func < (a: Dag, b: Dag) -> Bool { (a.aar, a.maaned, a.dag) < (b.aar, b.maaned, b.dag) }
    /// Antall dager i måneden.
    static func antall(_ aar: Int, _ maaned: Int) -> Int { [31, aar % 4 == 0 && (aar % 100 != 0 || aar % 400 == 0) ? 29 : 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31][maaned - 1] }
}
struct Abonnement: Identifiable, Equatable { var id: String; var navn: String; var prisOre: Int; var start: Dag; var hverMaaned = 1; var delesMed = 1; var stoppet: Dag? = nil }
struct Trekk: Equatable { var abonnementId: String; var navn: String; var dato: Dag; var ore: Int }
