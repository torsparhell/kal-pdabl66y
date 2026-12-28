import Foundation

/// To skjermer kan ha endret det samme samtidig. Prøvd i tester/Tester/Hjem.
enum Fletting {
    /// Slår sammen to utgaver av det samme innholdet. `b` er det begge startet med, `m` er endret her, `t` på den andre skjermen.
    /// Punktene i en liste slås sammen hver for seg. Er det samme feltet endret begge steder, vinner det som er endret her.
    /// Slettet ett sted og endret det andre: punktet blir stående.
    static func flett(_ b: [String: Any]?, _ m: [String: Any], _ t: [String: Any]) -> [String: Any] {
        var ut = t
        for k in Set(m.keys).union(b?.keys.map { $0 } ?? []).union(t.keys) {
            guard let v = flettVerdi(b?[k], m[k], t[k], utenGrunn: b == nil) else { ut[k] = nil; continue }
            ut[k] = v
        }
        return ut
    }

    private static func ulikt(_ x: Any?, _ y: Any?) -> Bool {
        let x = x is NSNull ? nil : x, y = y is NSNull ? nil : y
        guard let x, let y else { return x != nil || y != nil }
        return !(x as AnyObject).isEqual(y)
    }
    /// Lister der alt har «id» (punkter, trykk på en teller), slås sammen punkt for punkt. Objekter (avkryssinger) felt for
    /// felt. Alt annet: det som er endret her, vinner.
    private static func flettVerdi(_ b: Any?, _ m: Any?, _ t: Any?, utenGrunn: Bool) -> Any? {
        if let mo = m as? [String: Any], let to = t as? [String: Any] { return flett(b as? [String: Any], mo, to) }
        func punkter(_ v: Any?) -> [[String: Any]]? { v == nil ? [] : (v as? [[String: Any]]).flatMap { l in l.allSatisfy { $0["id"] is String } ? l : nil } }
        if m is [Any] || t is [Any], let mine = punkter(m), let deres = punkter(t), !(mine.isEmpty && deres.isEmpty) { return flettListe(punkter(b) ?? [], mine, deres) }
        if utenGrunn { return m ?? t }
        return ulikt(m, b) ? m : t
    }
    private static func flettListe(_ grunn: [[String: Any]], _ mine: [[String: Any]], _ deres: [[String: Any]]) -> [[String: Any]] {
        func id(_ p: [String: Any]) -> String { p["id"] as? String ?? "" }
        let før = Dictionary(grunn.map { (id($0), $0) }, uniquingKeysWith: { a, _ in a })
        let her = Dictionary(mine.map { (id($0), $0) }, uniquingKeysWith: { a, _ in a })
        let der = Set(deres.map(id))
        var rader: [[String: Any]] = []
        for p in deres {
            if let mitt = her[id(p)] { rader.append(flett(før[id(p)], mitt, p)) }
            else if før[id(p)] == nil || ulikt(p, før[id(p)]) { rader.append(p) }   // nytt der, eller slettet her og endret der
        }
        // Det som bare finnes her: nytt, eller slettet der og endret her. Settes etter det punktet det sto etter.
        for (i, p) in mine.enumerated() where !der.contains(id(p)) && (før[id(p)] == nil || ulikt(p, før[id(p)])) {
            let foran = mine[..<i].reversed().compactMap { q in rader.firstIndex { id($0) == id(q) } }.first
            rader.insert(p, at: foran.map { $0 + 1 } ?? (i == 0 ? 0 : rader.count))
        }
        return rader
    }
}
