import Foundation

/// Regnestykkene. Signaturene kan ikke endres.
enum Regler {
    static func nesteTrekk(_ a: Abonnement, iDag: Dag) -> Dag? {
        guard a.hverMaaned > 0 else { return nil }
        var k = 0
        while true {
            let total = a.start.aar * 12 + (a.start.maaned - 1) + k * a.hverMaaned
            let aar = total / 12
            let maaned = total % 12 + 1
            let dag = min(a.start.dag, Dag.antall(aar, maaned))
            let trekk = Dag(aar, maaned, dag)
            if let stoppet = a.stoppet, trekk >= stoppet { return nil }
            if trekk >= iDag { return trekk }
            k += 1
        }
    }
    static func minAndel(_ a: Abonnement) -> Int {
        let deles = max(1, a.delesMed)
        guard a.prisOre > 0 else { return 0 }
        return (a.prisOre + deles - 1) / deles
    }
    static func iMaaned(_ alle: [Abonnement], aar: Int, maaned: Int) -> [Trekk] {
        guard (1...12).contains(maaned) else { return [] }
        var trekk: [Trekk] = []
        for a in alle {
            guard a.hverMaaned > 0 else { continue }
            var k = 0
            while true {
                let total = a.start.aar * 12 + (a.start.maaned - 1) + k * a.hverMaaned
                let tAar = total / 12
                let tMaaned = total % 12 + 1
                if (tAar, tMaaned) > (aar, maaned) { break }
                let dag = min(a.start.dag, Dag.antall(tAar, tMaaned))
                let dato = Dag(tAar, tMaaned, dag)
                if dato.aar == aar && dato.maaned == maaned && (a.stoppet == nil || dato < a.stoppet!) {
                    trekk.append(Trekk(abonnementId: a.id, navn: a.navn, dato: dato, ore: minAndel(a)))
                }
                k += 1
            }
        }
        return trekk.sorted(by: { x, y in
            if x.dato != y.dato { return x.dato < y.dato }
            return x.navn.compare(y.navn, options: [], locale: Locale(identifier: "nb_NO")) == .orderedAscending
        })
    }
    static func perAar(_ a: Abonnement) -> Int {
        let deles = max(1, a.hverMaaned)
        let tall = minAndel(a) * 12
        let kvotient = tall / deles
        let rest = tall % deles
        return 2 * rest >= deles ? kvotient + 1 : kvotient
    }
    static func beloep(_ ore: Int) -> String {
        let tegn = ore < 0 ? "-" : ""
        let absolutt = abs(ore)
        let kroner = absolutt / 100
        let rest = absolutt % 100
        var tekst = ""
        let tall = String(kroner)
        var i = 0
        while i < tall.count {
            if i > 0 && (tall.count - i) % 3 == 0 { tekst += " " }
            tekst += String(tall[tall.index(tall.startIndex, offsetBy: i)])
            i += 1
        }
        if rest == 0 { return tegn + tekst + " kr" }
        return tegn + tekst + "," + String(format: "%02d", rest) + " kr"
    }
}
