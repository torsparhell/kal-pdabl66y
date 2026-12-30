import Foundation

enum Regler {

    static func nesteTrekk(_ abonnement: Abonnement, iDag: Dag) -> Dag? {
        for k in 0..<1200 {
            let dato = datoFor(abonnement, k)
            if dato >= iDag {
                if let stoppet = abonnement.stoppet, dato >= stoppet { return nil }
                return dato
            }
        }
        return nil
    }

    static func minAndel(_ abonnement: Abonnement) -> Int {
        let d = max(1, abonnement.delesMed)
        return (abonnement.prisOre + d - 1) / d
    }

    static func iMaaned(_ abonnementer: [Abonnement], aar: Int, maaned: Int) -> [Trekk] {
        var treff: [Trekk] = []
        for a in abonnementer {
            for k in 0..<1200 {
                let dato = datoFor(a, k)
                if dato.aar > aar || (dato.aar == aar && dato.maaned > maaned) { break }
                if dato.aar < aar || (dato.aar == aar && dato.maaned < maaned) { continue }
                if let stoppet = a.stoppet, dato >= stoppet { break }
                treff.append(Trekk(abonnementId: a.id, navn: a.navn, dato: dato, ore: minAndel(a)))
            }
        }
        return treff.sorted { l, r in
            if l.dato != r.dato { return l.dato < r.dato }
            return foer(l.navn, r.navn)
        }
    }

    static func perAar(_ abonnement: Abonnement) -> Int {
        let h = max(1, abonnement.hverMaaned)
        return (2 * minAndel(abonnement) * 12 + h) / (2 * h)
    }

    static func beloep(_ ore: Int) -> String {
        let belop = abs(ore)
        let kroner = belop / 100
        let rest = belop % 100
        var gruppert = ""
        var posisjon = 0
        for s in String(kroner).reversed() {
            if posisjon > 0 && posisjon % 3 == 0 { gruppert = " " + gruppert }
            gruppert = String(s) + gruppert
            posisjon += 1
        }
        let desimaler = rest < 10 ? "0\(rest)" : "\(rest)"
        if rest == 0 { return (ore < 0 ? "-" : "") + "\(gruppert) kr" }
        return (ore < 0 ? "-" : "") + "\(gruppert),\(desimaler) kr"
    }

    private static func datoFor(_ abonnement: Abonnement, _ k: Int) -> Dag {
        let h = max(1, abonnement.hverMaaned)
        let m = abonnement.start.maaned - 1 + k * h
        let aar = abonnement.start.aar + m / 12
        let maaned = m % 12 + 1
        let dag = min(abonnement.start.dag, Dag.antall(aar, maaned))
        return Dag(aar, maaned, dag)
    }

    private static func navnNokkel(_ navn: String) -> [Int] {
        navn.lowercased().unicodeScalars.map { s in
            switch s.value {
            case 0x30...0x39: return Int(s.value - 0x30)
            case 0x61...0x7A: return Int(s.value - 0x61 + 10)
            case 0xE6: return 36
            case 0xF8: return 37
            case 0xE5: return 38
            default: return 1000 + Int(s.value)
            }
        }
    }

    private static func foer(_ venstre: String, _ hoyre: String) -> Bool {
        let l = navnNokkel(venstre), r = navnNokkel(hoyre)
        for i in 0..<min(l.count, r.count) where l[i] != r[i] { return l[i] < r[i] }
        return l.count < r.count
    }
}