import Foundation

enum Regler {
    private static func trekk(_ a: Abonnement, til: Dag) -> [Dag] {
        var ut: [Dag] = [], n = 0
        while true { 
            let m: Int = a.start.maaned - 1 + n * a.hverMaaned, aar: Int = a.start.aar + m / 12, mnd: Int = m % 12 + 1
            let d = Dag(aar, mnd, min(a.start.dag, Dag.antall(aar, mnd)))
            if d > til { return ut }
            if let s = a.stoppet, d >= s { return ut }
            ut.append(d); n += 1
        }
    }
    static func nesteTrekk(_ a: Abonnement, iDag: Dag) -> Dag? { trekk(a, til: Dag(max(iDag.aar, a.start.aar) + a.hverMaaned / 12 + 2, 12, 31)).first { $0 >= iDag } }
    static func minAndel(_ a: Abonnement) -> Int { (a.prisOre + a.delesMed - 1) / a.delesMed }
    static func iMaaned(_ alle: [Abonnement], aar: Int, maaned: Int) -> [Trekk] {
        var ut: [Trekk] = []
        for a in alle { for d in trekk(a, til: Dag(aar, maaned, 31)) where d.aar == aar && d.maaned == maaned { ut.append(Trekk(abonnementId: a.id, navn: a.navn, dato: d, ore: minAndel(a))) } }
        let nb = Locale(identifier: "nb_NO")
        return ut.sorted { (x: Trekk, y: Trekk) -> Bool in
            if x.dato != y.dato { return x.dato < y.dato }
            return x.navn.compare(y.navn, options: [.caseInsensitive], range: nil, locale: nb) == .orderedAscending
        }
    }
    static func perAar(_ a: Abonnement) -> Int { (minAndel(a) * 24 + a.hverMaaned) / (2 * a.hverMaaned) }
    static func beloep(_ ore: Int) -> String {
        var k = String(ore / 100), i = k.count - 3; while i > 0 { k.insert(" ", at: k.index(k.startIndex, offsetBy: i)); i -= 3 }
        return ore % 100 == 0 ? "\(k) kr" : "\(k),\(String(format: "%02d", ore % 100)) kr"
    }
}
