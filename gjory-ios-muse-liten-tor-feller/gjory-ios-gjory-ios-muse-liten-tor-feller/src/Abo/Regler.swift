import Foundation

/// Regnestykkene. Signaturene kan ikke endres.
enum Regler {
    private static func ferieDager(_ ferier: [Ferie]) -> Set<Dag> {
        var dager: Set<Dag> = []
        for ferie in ferier {
            var d = ferie.fra
            while d <= ferie.til {
                dager.insert(d)
                d = d.pluss(1)
            }
        }
        return dager
    }

    private static func nesteMedMaaned(_ fra: Dag, _ maaneder: Set<Int>) -> Dag {
        var aar = fra.aar
        var maaned = fra.maaned
        while true {
            maaned += 1
            if maaned > 12 {
                maaned = 1
                aar += 1
            }
            if maaneder.contains(maaned) {
                return Dag(aar, maaned, 1)
            }
        }
    }

    static func forfall(_ o: Oppgave, iDag: Dag, ferier: [Ferie] = []) -> Dag? {
        if o.pauset || o.slettet { return nil }
        var forfall: Dag
        if let sist = o.sistGjort {
            forfall = sist.pluss(o.intervallDager)
        } else {
            forfall = iDag
        }
        // Ferie: skyv én dag for hver feriedag etter sistGjort og til og med forfall,
        // utvidet etter hvert som forfallet skyves inn i flere feriedager.
        let feriedager = ferieDager(ferier)
        if !feriedager.isEmpty {
            var tellet: Set<Dag> = []
            while true {
                var funnet: Dag? = nil
                for d in feriedager {
                    if let sist = o.sistGjort {
                        guard d > sist && d <= forfall else { continue }
                    } else {
                        guard d >= iDag && d <= forfall else { continue }
                    }
                    if !tellet.contains(d) {
                        funnet = d
                        break
                    }
                }
                guard let d = funnet else { break }
                tellet.insert(d)
                forfall = forfall.pluss(1)
            }
        }
        // Sesong
        if !o.maaneder.isEmpty {
            if forfall < iDag && !o.maaneder.contains(iDag.maaned) {
                return nesteMedMaaned(iDag, o.maaneder)
            }
            if !o.maaneder.contains(forfall.maaned) {
                return nesteMedMaaned(forfall, o.maaneder)
            }
        }
        return forfall
    }

    static func dagerIgjen(_ o: Oppgave, iDag: Dag, ferier: [Ferie] = []) -> Int? {
        guard let f = forfall(o, iDag: iDag, ferier: ferier) else { return nil }
        return iDag.dager(til: f)
    }

    static func statusTekst(_ o: Oppgave, iDag: Dag, ferier: [Ferie] = []) -> String {
        if o.pauset || o.slettet { return "På pause" }
        guard let f = forfall(o, iDag: iDag, ferier: ferier) else { return "På pause" }
        if o.sistGjort == nil && f == iDag { return "Aldri gjort" }
        let d = iDag.dager(til: f)
        if d == 0 { return "I dag" }
        if d == 1 { return "I morgen" }
        if d > 1 { return "Om " + String(d) + " dager" }
        if d == -1 { return "1 dag over" }
        return String(-d) + " dager over"
    }

    private static func rang(_ c: Character) -> Int {
        let nedre = Character(String(c).lowercased())
        switch nedre {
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
        default: return 1000 + (nedre.unicodeScalars.first.map { Int($0.value) } ?? 0)
        }
    }

    private static func norskFor(_ a: String, _ b: String) -> Bool {
        let aa = Array(a), bb = Array(b)
        let n = min(aa.count, bb.count)
        for i in 0..<n {
            let ra = rang(aa[i]), rb = rang(bb[i])
            if ra != rb { return ra < rb }
        }
        return aa.count < bb.count
    }

    static func aaGjore(_ oppgaver: [Oppgave], iDag: Dag, bare: Person? = nil, ferier: [Ferie] = []) -> [Oppgave] {
        let filtrert = oppgaver.filter { o in
            guard let d = dagerIgjen(o, iDag: iDag, ferier: ferier) else { return false }
            if d > 0 { return false }
            if let person = bare {
                switch o.hvem {
                case .begge: return true
                case .anna: return person == .anna
                case .bjorn: return person == .bjorn
                case .annenhver: return o.tur == person
                }
            }
            return true
        }
        return filtrert.sorted { a, b in
            let da = dagerIgjen(a, iDag: iDag, ferier: ferier) ?? 0
            let db = dagerIgjen(b, iDag: iDag, ferier: ferier) ?? 0
            if da != db { return da < db }
            return norskFor(a.navn, b.navn)
        }
    }

    static func perDag(_ gjort: [Gjort], aar: Int, maaned: Int) -> [DagSum] {
        var resultat: [DagSum] = []
        for dag in 1...Dag.antall(aar, maaned) {
            var anna = 0, bjorn = 0
            for g in gjort where g.dato.aar == aar && g.dato.maaned == maaned && g.dato.dag == dag {
                if g.person == .anna { anna += 1 } else { bjorn += 1 }
            }
            resultat.append(DagSum(dag: dag, anna: anna, bjorn: bjorn))
        }
        return resultat
    }

    static func samlet(_ gjort: [Gjort], aar: Int, maaned: Int) -> [DagSum] {
        var resultat: [DagSum] = []
        var annaSum = 0, bjornSum = 0
        for sum in perDag(gjort, aar: aar, maaned: maaned) {
            annaSum += sum.anna
            bjornSum += sum.bjorn
            resultat.append(DagSum(dag: sum.dag, anna: annaSum, bjorn: bjornSum))
        }
        return resultat
    }
}
