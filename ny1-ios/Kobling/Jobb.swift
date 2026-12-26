import Foundation

/// En ferdig jobb på startsiden: Tor gir innholdet, instruksen er skrevet fra før
struct Jobb: Codable, Equatable, Hashable, Identifiable, Sendable {
    enum Inn: String, Codable, Sendable { case tekst, bilde, fil }
    var id: String
    var navn: String
    /// Én kort linje om hva han gir
    var om: String
    var instruks: String
    var inn: Inn
    var symbol: String
    var egen = false

    static let ferdige: [Jobb] = [
        Jobb(id: "rett", navn: "Rett teksten min", om: "Lim inn eller snakk", instruks: "Rett skrivefeil og tegnsetting i teksten under. Behold ordene, tonen og språket mitt. Svar bare med den rettede teksten.", inn: .tekst, symbol: "text.badge.checkmark"),
        Jobb(id: "bilde", navn: "Spør om et bilde", om: "Ta bilde eller velg ett", instruks: "Hva viser bildet? Er det tekst på det, så skriv den av.", inn: .bilde, symbol: "photo"),
        Jobb(id: "sammendrag", navn: "Kort sammendrag", om: "PDF, artikkel eller tekst", instruks: "Lag et kort sammendrag på norsk. Først én setning om hva det handler om, så høyst fem punkter med det viktigste.", inn: .fil, symbol: "text.line.first.and.arrowtriangle.forward"),
        Jobb(id: "for-imot", navn: "For og imot", om: "En sak, en idé eller et valg", instruks: "Sett opp de beste argumentene for og imot, i to korte lister på norsk. Si til slutt hva som veier tyngst.", inn: .tekst, symbol: "scale.3d"),
        Jobb(id: "oversett", navn: "Oversett til norsk", om: "Tekst på et annet språk", instruks: "Oversett til godt norsk bokmål. Svar bare med oversettelsen.", inn: .tekst, symbol: "character.bubble"),
        Jobb(id: "enklere", navn: "Skriv enklere", om: "Kortere og lettere å lese", instruks: "Skriv teksten kortere og enklere på norsk, uten å miste noe viktig. Svar bare med den nye teksten.", inn: .tekst, symbol: "scissors"),
    ]
    /// Valgene når noe deles fra en annen app
    static let deling = ["sammendrag", "for-imot", "oversett"].compactMap { id in ferdige.first { $0.id == id } }
}
