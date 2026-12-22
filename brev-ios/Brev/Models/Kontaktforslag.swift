import Foundation

/// Kontaktforslagene i søket (Tor 23.12.2026: «den burde foreslått den åpenbare leder-adressen»). Før kom de bare fra e-posten
/// som tilfeldigvis var lastet, traff midt i ord («Fylkeslederne» på «leder») og sto alfabetisk.
enum Kontaktforslag {
    struct Person: Sendable, Equatable {
        var adresse: String
        /// Navnene adressen er sett med, det beste først: ditt eget, det personen selv sender med, så Kontakter
        var navn: [String] = []
        /// E-poster fra personen, og den siste
        var fått: Int = 0
        var sist: Date?
        /// E-poster du har sendt til personen
        var sendt: Int = 0

        /// Mest og nyligst kontakt. Å skrive til noen teller mer enn å få e-post fra dem (nyhetsbrev)
        func styrke(_ nå: Date) -> Double {
            let dager = sist.map { nå.timeIntervalSince($0) / 86400 } ?? 400
            let fersk = dager < 30 ? 1 : dager < 120 ? 0.6 : dager < 365 ? 0.3 : 0.1
            return Double(min(fått, 200)) * fersk + Double(sendt) * 3 * max(fersk, 0.3)
        }
    }

    enum Treff: Int, Comparable {
        case ordstart, midtIOrd
        static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
    }

    /// Starten av et ord i teksten («leder» i «leder.vy@…» og «Leder Klubb»), eller midt i et ord («nestleder»)
    static func treff(_ søk: String, i tekst: String) -> Treff? {
        let s = Søketekst.normaliser(søk), t = Søketekst.normaliser(tekst)
        guard !s.isEmpty, t.contains(s) else { return nil }
        return Søketekst.starterOrd(s, i: t) ? .ordstart : .midtIOrd   // samme regel som søket
    }

    /// Et nylig søk passer når alle ordene starter et ord i det
    static func nyligPasser(_ søk: String, _ nylig: String) -> Bool {
        let ord = søk.split(whereSeparator: \.isWhitespace)
        return !ord.isEmpty && ord.allSatisfy { treff(String($0), i: nylig) == .ordstart }
    }

    /// Tjenester som sender på vegne av andre («Kari Nordmann (via Google Dokumenter)»): du skriver aldri til dem
    static func tjeneste(_ adresse: String) -> Bool {
        let lokal = adresse.lowercased().prefix { $0 != "@" }.filter { $0 != "-" && $0 != "_" }
        return lokal.contains("noreply") || lokal.contains("donotreply")
    }

    static func velg(_ søk: String, blant folk: [Person], egne: Set<String> = [], høyst: Int = 5, nå: Date = Date()) -> [(name: String, address: String)] {
        struct Rad { var treff: Treff; var styrke: Double; var navn: String; var adresse: String }
        var rader: [Rad] = []
        for p in folk where p.adresse.contains("@") && !egne.contains(p.adresse.lowercased()) {
            // Navnet som passer med det som er skrevet, vises; ellers det beste
            var best: (treff: Treff, navn: String)?
            if !tjeneste(p.adresse) {
                for n in p.navn {
                    guard let t = treff(søk, i: n) else { continue }
                    if best == nil || t < best!.treff { best = (t, n) }
                }
            }
            guard let t = [treff(søk, i: p.adresse), best?.treff].compactMap({ $0 }).min() else { continue }
            let navn = best?.treff == .ordstart ? best!.navn : (p.navn.first ?? p.adresse)
            rader.append(Rad(treff: t, styrke: p.styrke(nå), navn: navn, adresse: p.adresse))
        }
        rader.sort {
            if $0.treff != $1.treff { return $0.treff < $1.treff }
            if $0.styrke != $1.styrke { return $0.styrke > $1.styrke }
            return $0.navn.localizedCaseInsensitiveCompare($1.navn) == .orderedAscending
        }
        return rader.prefix(høyst).map { (name: $0.navn, address: $0.adresse) }
    }
}
