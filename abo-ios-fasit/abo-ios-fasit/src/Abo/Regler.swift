import Foundation

enum Regler {
    private static func trekk(_ a: Abonnement, til: Dag) -> [Dag] {
        var ut: [Dag] = [], n = 0
        while true { let m = a.start.maaned - 1 + n * a.hverMaaned, aar = a.start.aar + m / 12, mnd = m % 12 + 1, d = Dag(aar, mnd, min(a.start.dag, Dag.antall(aar, mnd))); if d > til || (a.stoppet.map { d >= $0 } ?? false) { return ut }; ut.append(d); n += 1 }
    }
    static func nesteTrekk(_ a: Abonnement, iDag: Dag) -> Dag? { trekk(a, til: Dag(max(iDag.aar, a.start.aar) + a.hverMaaned / 12 + 2, 12, 31)).first { $0 >= iDag } }
    static func minAndel(_ a: Abonnement) -> Int { (a.prisOre + a.delesMed - 1) / a.delesMed }
    static func iMaaned(_ alle: [Abonnement], aar: Int, maaned: Int) -> [Trekk] {
        alle.flatMap { a in trekk(a, til: Dag(aar, maaned, 31)).filter { $0.aar == aar && $0.maaned == maaned }.map { Trekk(abonnementId: a.id, navn: a.navn, dato: $0, ore: minAndel(a)) } }
            .sorted { $0.dato != $1.dato ? $0.dato < $1.dato : $0.navn.compare($1.navn, options: [.caseInsensitive], range: nil, locale: Locale(identifier: "nb_NO")) == .orderedAscending }
    }
    static func perAar(_ a: Abonnement) -> Int { (minAndel(a) * 24 + a.hverMaaned) / (2 * a.hverMaaned) }
    static func beloep(_ ore: Int) -> String {
        var k = String(ore / 100), i = k.count - 3; while i > 0 { k.insert(" ", at: k.index(k.startIndex, offsetBy: i)); i -= 3 }
        return ore % 100 == 0 ? "\(k) kr" : "\(k),\(String(format: "%02d", ore % 100)) kr"
    }
}
