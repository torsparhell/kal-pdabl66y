import Foundation

/// Lesbart navn på et bilag i Fiken-innboksen (Tor 11.12.2026: «bilaget må ha logisk navn – jeg driter i at
/// e-posten hadde det navnet»). Fiken setter beskrivelsen til e-postemnet («Epost-emne: Kvitteringer: Mr. Bowl,
/// aviser, Banh Mi XO») når bilag sendes inn på e-post, og det emnet gjelder ofte hele e-posten med mange bilag.
/// Rekkefølgen er derfor: navnet KI-sjekken/Claude har gitt (regnskap_vedlegg_navn, kommer som `navn` fra
/// regnskap_data), Fikens beskrivelse når den ikke er et e-postemne, og ellers filnavnet uten filendelse.
enum Bilagsnavn {
    /// Navnene fra regnskap_data (med KI-navnene), oppdatert hver gang Store henter – brukes for Fiken-dokumenter (J)
    @MainActor static var kjente: [Int: String] = [:]

    static func erEpostemne(_ s: String?) -> Bool {
        guard let s else { return false }
        return s.trimmingCharacters(in: .whitespaces).lowercased().hasPrefix("epost-emne:")
    }

    /// Filnavnet uten filendelse («Vipps Klassekampen 1 kr 19.09.2026.png» → «Vipps Klassekampen 1 kr 19.09.2026»)
    static func utenEndelse(_ s: String) -> String {
        guard let punkt = s.lastIndex(of: "."), s.distance(from: punkt, to: s.endIndex) <= 5 else { return s }
        return String(s[..<punkt])
    }

    static func tittel(id: Int?, beskrivelse: String?, navn: String?, filnavn: String? = nil, kjent: String? = nil) -> String {
        if let k = kjent?.trimmingCharacters(in: .whitespaces), !k.isEmpty, k != filnavn { return utenEndelse(k) }
        if let b = beskrivelse?.trimmingCharacters(in: .whitespaces), !b.isEmpty, !erEpostemne(b) { return b }
        if let n = (kjent ?? navn ?? filnavn)?.trimmingCharacters(in: .whitespaces), !n.isEmpty { return utenEndelse(n) }
        return "Bilag"
    }

    /// For et Fiken-dokument fra bilagssøket
    @MainActor static func tittel(_ d: J) -> String {
        let id = d["id"].i
        return tittel(id: id, beskrivelse: d["beskrivelse"].s, navn: d["navn"].s, filnavn: d["fil"]["name"].s,
                      kjent: id.flatMap { kjente[$0] })
    }

    /// For et bilag fra regnskap_data (navnet der har alt KI-navnet)
    static func tittel(_ b: Bilag) -> String {
        tittel(id: b.document_id, beskrivelse: b.beskrivelse, navn: b.navn, filnavn: b.filnavn,
               kjent: b.lokaltNavn ?? (b.navn != b.filnavn ? b.navn : nil))
    }
}
