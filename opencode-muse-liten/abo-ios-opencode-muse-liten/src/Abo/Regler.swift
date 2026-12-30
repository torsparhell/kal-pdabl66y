import Foundation

/// Regnestykkene. Signaturene kan ikke endres.
enum Regler {
    static func nesteTrekk(_ a: Abonnement, iDag: Dag) -> Dag? {
        let intervall = max(1, a.hverMaaned)
        var antall = 0
        while true {
            let totalMaaneder = (a.start.aar * 12 + (a.start.maaned - 1)) + antall * intervall
            let aar = totalMaaneder / 12
            let maaned = totalMaaneder % 12 + 1
            let dag = min(a.start.dag, Dag.antall(aar, maaned))
            let kandidat = Dag(aar, maaned, dag)
            if kandidat < iDag { antall += 1; continue }
            if let stoppet = a.stoppet, kandidat >= stoppet { return nil }
            return kandidat
        }
    }
    static func minAndel(_ a: Abonnement) -> Int {
        let deles = max(1, a.delesMed)
        if a.prisOre >= 0 { return (a.prisOre + deles - 1) / deles }
        return -((-a.prisOre + deles - 1) / deles)
    }
    static func iMaaned(_ alle: [Abonnement], aar: Int, maaned: Int) -> [Trekk] {
        var trekk: [Trekk] = []
        for a in alle {
            let intervall = max(1, a.hverMaaned)
            let diff = (aar - a.start.aar) * 12 + (maaned - a.start.maaned)
            guard diff >= 0, diff % intervall == 0 else { continue }
            let dato = Dag(aar, maaned, min(a.start.dag, Dag.antall(aar, maaned)))
            if let stoppet = a.stoppet, dato >= stoppet { continue }
            trekk.append(Trekk(abonnementId: a.id, navn: a.navn, dato: dato, ore: minAndel(a)))
        }
        let locale = Locale(identifier: "nb_NO")
        return trekk.enumerated().sorted { x, y in
            if x.element.dato != y.element.dato { return x.element.dato < y.element.dato }
            let cmp = x.element.navn.compare(y.element.navn, locale: locale)
            if cmp != .orderedSame { return cmp == .orderedAscending }
            return x.offset < y.offset
        }.map { $0.element }
    }
    static func perAar(_ a: Abonnement) -> Int {
        let intervall = max(1, a.hverMaaned)
        let num = minAndel(a) * 12
        let q = num / intervall
        let r = num % intervall
        if r < 0 { return 2 * r <= -intervall ? q - 1 : q }
        return 2 * r >= intervall ? q + 1 : q
    }
    static func beloep(_ ore: Int) -> String {
        let sign = ore < 0 ? "-" : ""
        let absOre = abs(ore)
        let kroner = absOre / 100
        let rest = absOre % 100
        var tekst = String(kroner)
        var grupper: [String] = []
        while tekst.count > 3 {
            let idx = tekst.index(tekst.endIndex, offsetBy: -3)
            grupper.append(String(tekst[idx..<tekst.endIndex]))
            tekst = String(tekst[..<idx])
        }
        grupper.append(tekst)
        let krTekst = grupper.reversed().joined(separator: " ")
        if rest == 0 { return "\(sign)\(krTekst) kr" }
        return "\(sign)\(krTekst),\(String(format: "%02d", rest)) kr"
    }
}
