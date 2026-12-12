import Foundation

/// Finner når navnet i e-postene fra en adresse har skiftet person (Tor 10.12.2026).
/// Foreningen flytter e-postkontoene videre ved vervbytte: «studieutvalg@» sendte som
/// «Ola Nordmann Lokomotivpersonalets Forening Oslo» fram til 26. november, og som
/// «Kari Hansen Lokomotivpersonalets Forening Oslo» etter det. Endre navn foreslår da
/// et eldre navn for e-postene før skiftet.
enum Navneskifte {
    struct Funn: Equatable {
        /// Første e-post med det nye navnet – det nye navnet gjelder fra her
        let fra: Date
        /// Siste e-post med det gamle navnet
        let sisteGamle: Date
        /// Det som skiller navnene: «Ola Nordmann» og «Kari Hansen»
        let gammelPerson: String
        let nyPerson: String
        /// Det gamle navnet slik det sto i e-posten
        let gammeltNavn: String
    }

    /// Fjerner «(via Google Disk)» o.l. Navn med «...»/«…» (avkortet av Google) hoppes over.
    static func renset(_ navn: String) -> String? {
        var n = navn
        if let r = n.range(of: " (via ", options: .caseInsensitive) { n = String(n[..<r.lowerBound]) }
        n = n.trimmingCharacters(in: .whitespaces)
        if n.isEmpty || n.hasSuffix("...") || n.hasSuffix("…") { return nil }
        return n
    }

    /// Det som skiller to navn når felles ord på slutten tas bort:
    /// («Ola Nordmann Lokomotivpersonalets Forening Oslo», «Kari Hansen Lokomotivpersonalets Forening Oslo»)
    /// → («Ola Nordmann», «Kari Hansen»)
    static func personDeler(_ a: String, _ b: String) -> (String, String) {
        var x = a.split(separator: " ").map(String.init)
        var y = b.split(separator: " ").map(String.init)
        while let s = x.last, let t = y.last, s.lowercased() == t.lowercased(), x.count > 1, y.count > 1 {
            x.removeLast(); y.removeLast()
        }
        return (x.joined(separator: " "), y.joined(separator: " "))
    }

    /// Siste gang navnet i e-postene skiftet person. `liste` er (dato, navn i e-posten), i hvilken som helst rekkefølge.
    static func finn(_ liste: [(dato: Date, navn: String)]) -> Funn? {
        let sortert = liste.compactMap { e in renset(e.navn).map { (dato: e.dato, navn: $0) } }
            .sorted { $0.dato < $1.dato }
        guard let nyest = sortert.last else { return nil }
        guard let i = sortert.lastIndex(where: { $0.navn.lowercased() != nyest.navn.lowercased() }),
              i + 1 < sortert.count else { return nil }
        let gammel = sortert[i]
        let (gp, np) = personDeler(gammel.navn, nyest.navn)
        guard !gp.isEmpty, !np.isEmpty, gp.lowercased() != np.lowercased() else { return nil }
        return Funn(fra: sortert[i + 1].dato, sisteGamle: gammel.dato,
                    gammelPerson: gp, nyPerson: np, gammeltNavn: gammel.navn)
    }

    /// Forslag til det eldre navnet ut fra ditt navn nå: «Kari Hansen Studieutvalg» → «Ola Nordmann Studieutvalg».
    /// Står ikke den nye personen i navnet ditt, foreslås navnet slik det sto i den gamle e-posten.
    static func forslag(_ funn: Funn, dittNavn: String) -> String {
        if let r = dittNavn.range(of: funn.nyPerson, options: [.caseInsensitive, .diacriticInsensitive]) {
            return dittNavn.replacingCharacters(in: r, with: funn.gammelPerson)
        }
        return funn.gammeltNavn
    }
}
