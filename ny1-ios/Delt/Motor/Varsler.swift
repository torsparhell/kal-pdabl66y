import Foundation

/// Det appen kan varsle om (Tor 1.1.2027). Råverdien er den samme hos PC-en, i Supabase og i Apple-varselet (lokalki-push).
enum Varseltype: String, CaseIterable, Sendable, Identifiable {
    case nettGodkjenning = "nett_godkjenning", nettsok = "nettsok_spor", forslag = "forslag_klart", kodejobbTrenger = "kodejobb_trenger"
    case svarKlart = "svar_klart", bildeKlart = "bilde_klart", kodejobbFerdig = "kodejobb_ferdig", nedlastingFerdig = "nedlasting_ferdig"
    case skrivevakt, strom
    case svarFeil = "svar_feil", modellStoppet = "modell_stoppet", nedlastingStoppet = "nedlasting_stoppet"
    case modellKlar = "modell_klar", modellUt = "modell_ut", nyUtgave = "ny_utgave", vekking = "vekking_feilet"
    var id: String { rawValue }

    var navn: String {
        switch self {
        case .nettGodkjenning: "Nettadresse til godkjenning"
        case .nettsok: "Nettsøk som spør deg"
        case .forslag: "Forslag til endring klart"
        case .kodejobbTrenger: "Kodejobb trenger deg"
        case .svarKlart: "Svar klart"
        case .bildeKlart: "Bilde klart"
        case .kodejobbFerdig: "Kodejobb ferdig"
        case .nedlastingFerdig: "Nedlasting ferdig"
        case .skrivevakt: "Skrivevakt: mye skriving"
        case .strom: "Sunshine eller Parsec tilkoblet"
        case .svarFeil: "Svar eller lasting feilet"
        case .modellStoppet: "Modell stoppet av seg selv"
        case .nedlastingStoppet: "Nedlasting stoppet"
        case .modellKlar: "Modell lastet og klar"
        case .modellUt: "Modell lastet ut eller byttet"
        case .nyUtgave: "Ny utgave klar"
        case .vekking: "PC-en våknet ikke"
        }
    }
    /// På til han slår det av, med disse unntakene (skisse A)
    var fraStart: Bool { ![.nedlastingFerdig, .modellKlar, .modellUt, .nyUtgave].contains(self) }
    /// Det som kan skje i en inkognito-samtale
    var iInkognito: Bool { [.nettGodkjenning, .svarKlart, .bildeKlart, .svarFeil].contains(self) }
}

enum Varselgruppe: CaseIterable {
    case venter, ferdig, vakter, feil, modeller
    var navn: String {
        switch self {
        case .venter: "Venter på deg"
        case .ferdig: "Ferdig"
        case .vakter: "Vakter"
        case .feil: "Feil"
        case .modeller: "Modeller og PC"
        }
    }
    var typer: [Varseltype] {
        switch self {
        case .venter: [.nettGodkjenning, .nettsok, .forslag, .kodejobbTrenger]
        case .ferdig: [.svarKlart, .bildeKlart, .kodejobbFerdig, .nedlastingFerdig]
        case .vakter: [.skrivevakt, .strom]
        case .feil: [.svarFeil, .modellStoppet, .nedlastingStoppet]
        case .modeller: [.modellKlar, .modellUt, .nyUtgave, .vekking]
        }
    }
}

extension Skjermvalg {
    /// Bryteren slik den står, uavhengig av hovedbryterne
    func bryter(_ t: Varseltype, ink: Bool) -> Bool { (ink ? varselInkValg : varselValg)[t.rawValue] ?? t.fraStart }
    mutating func settBryter(_ t: Varseltype, ink: Bool, _ paa: Bool) { if ink { varselInkValg[t.rawValue] = paa } else { varselValg[t.rawValue] = paa } }
    /// Skal det varsles? Inkognito har sin egen hovedbryter og sine egne brytere.
    func vil(_ t: Varseltype, ink: Bool) -> Bool { varsler && (!ink || varselInk && t.iInkognito) && bryter(t, ink: ink) }
    func valgte(ink: Bool) -> [String] { Varseltype.allCases.filter { vil($0, ink: ink) }.map(\.rawValue) }
}
