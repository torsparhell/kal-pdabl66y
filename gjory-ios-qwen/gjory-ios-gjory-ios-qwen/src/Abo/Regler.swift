import Foundation

/// Regnestykkene. Signaturene kan ikke endres.
enum Regler {
    static func forfall(_ o: Oppgave, iDag: Dag, ferier: [Ferie] = []) -> Dag? {
        if o.pauset || o.slettet { return nil }
        let grunn = o.sistGjort.map { $0.pluss(o.intervallDager) } ?? iDag
        var f = grunn
        if let sist = o.sistGjort, !ferier.isEmpty {
            let feriedager = feriedager(ferier)
            while true {
                let skyv = feriedager.filter { $0 > sist && $0 <= f }.count
                let ny = grunn.pluss(skyv)
                if ny == f { break }
                f = ny
            }
        }
        if !o.maaneder.isEmpty {
            if !o.maaneder.contains(f.maaned) {
                f = førsteDagISesong(med: o.maaneder, fraMaaned: f.maaned, fraAar: f.aar)
            }
            if f < iDag && !o.maaneder.contains(iDag.maaned) {
                f = førsteDagISesong(med: o.maaneder, fraMaaned: iDag.maaned, fraAar: iDag.aar)
            }
        }
        return f
    }

    static func dagerIgjen(_ o: Oppgave, iDag: Dag, ferier: [Ferie] = []) -> Int? {
        guard let f = forfall(o, iDag: iDag, ferier: ferier) else { return nil }
        return iDag.dager(til: f)
    }

    static func statusTekst(_ o: Oppgave, iDag: Dag, ferier: [Ferie] = []) -> String {
        if o.pauset || o.slettet { return "På pause" }
        guard let f = forfall(o, iDag: iDag, ferier: ferier) else { return "På pause" }
        let d = iDag.dager(til: f)
        if o.sistGjort == nil && d == 0 { return "Aldri gjort" }
        if d < 0 { let over = -d; return over == 1 ? "1 dag over" : "\(over) dager over" }
        if d == 0 { return "I dag" }
        if d == 1 { return "I morgen" }
        return "Om \(d) dager"
    }

    static func aaGjore(_ oppgaver: [Oppgave], iDag: Dag, bare: Person? = nil, ferier: [Ferie] = []) -> [Oppgave] {
        oppgaver.filter { o in
            guard let f = forfall(o, iDag: iDag, ferier: ferier), f <= iDag else { return false }
            guard let bare else { return true }
            switch o.hvem {
            case .begge: return true
            case .anna: return bare == .anna
            case .bjorn: return bare == .bjorn
            case .annenhver: return o.tur == bare
            }
        }
        .sorted { a, b in
            let fa = forfall(a, iDag: iDag, ferier: ferier)!, fb = forfall(b, iDag: iDag, ferier: ferier)!
            if fa != fb { return fa < fb }
            return norskForan(a.navn, b.navn)
        }
    }

    static func perDag(_ gjort: [Gjort], aar: Int, maaned: Int) -> [DagSum] {
        let antall = Dag.antall(aar, maaned)
        var telling = Array(repeating: (anna: 0, bjorn: 0), count: antall + 1)
        for g in gjort where g.dato.aar == aar && g.dato.maaned == maaned {
            switch g.person {
            case .anna: telling[g.dato.dag].anna += 1
            case .bjorn: telling[g.dato.dag].bjorn += 1
            }
        }
        return (1...antall).map { DagSum(dag: $0, anna: telling[$0].anna, bjorn: telling[$0].bjorn) }
    }

    static func samlet(_ gjort: [Gjort], aar: Int, maaned: Int) -> [DagSum] {
        var a = 0, b = 0
        return perDag(gjort, aar: aar, maaned: maaned).map {
            a += $0.anna; b += $0.bjorn
            return DagSum(dag: $0.dag, anna: a, bjorn: b)
        }
    }

    private static func feriedager(_ ferier: [Ferie]) -> Set<Dag> {
        var s = Set<Dag>()
        for f in ferier {
            var d = f.fra
            while d <= f.til { s.insert(d); d = d.pluss(1) }
        }
        return s
    }

    private static func førsteDagISesong(med: Set<Int>, fraMaaned: Int, fraAar: Int) -> Dag {
        for steg in 1...24 {
            let t = (fraMaaned - 1) + steg
            let m = t % 12 + 1
            if med.contains(m) { return Dag(fraAar + t / 12, m, 1) }
        }
        return Dag(fraAar, fraMaaned, 1)
    }

    private static func norskForan(_ a: String, _ b: String) -> Bool {
        let rekkefolge = Array("abcdefghijklmnopqrstuvwxyzæøå")
        func vekt(_ c: Character) -> Int {
            if let i = rekkefolge.firstIndex(of: c) { return i + 1 }
            let s = String(c).lowercased()
            if s.count == 1, let i = rekkefolge.firstIndex(of: s.first!) { return i + 1 }
            if let u = s.unicodeScalars.first, (0x30...0x39).contains(u.value) { return 31 + Int(u.value - 0x30) }
            return 0
        }
        let x = Array(a), y = Array(b)
        for i in 0..<min(x.count, y.count) {
            let p = vekt(x[i]), q = vekt(y[i])
            if p != q { return p < q }
        }
        return x.count < y.count
    }
}