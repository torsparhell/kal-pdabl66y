import Foundation

/// Når et utkast som er lagt til side, skal stå som knapp i søylen (Tor 22.12.2026: «hvorfor egen knapp på den måten?»).
/// Knappen er for det han nettopp la fra seg. Alt annet ligger i Kladd. Ingen av reglene sletter tekst: den lokale
/// kopien slippes bare når det samme ligger i Kladd på serveren, eller når han ikke har skrevet noe eget i den.
enum LagtTilSide {
    /// Etter så lang tid flyttes utkastet til Kladd
    static let vises: TimeInterval = 24 * 3600

    /// Han har ikke skrevet noe eget siden utkastet ble åpnet fra Kladd eller «Fra Claude»
    static func utenEgneEndringer(_ c: ComposeContext) -> Bool {
        if let åpnet = c.apnetInnhold { return åpnet == c.heltInnhold }
        // Lagt til side før 0.241: bare teksten kan sammenlignes, og bare når kladden på serveren er den han åpnet
        guard c.serverDraft != nil, let kladd = c.kladdTekst else { return false }
        return kladd.trimmingCharacters(in: .whitespacesAndNewlines) == c.body.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Dratt ned uten endringer på noe som alt ligger i Kladd: ingen knapp, det ligger jo der fra før
    static func trengerKnapp(_ c: ComposeContext) -> Bool {
        !(c.serverDraft != nil && c.apnetInnhold != nil && utenEgneEndringer(c))
    }

    /// Claude-utkastet er sendt eller slettet. `apne`: radene som fortsatt er åpne (nil = vet ikke, da ryddes ingenting)
    static func claudeFerdig(_ rad: UUID?, apne: Set<UUID>?) -> Bool {
        guard let rad, let apne else { return false }
        return !apne.contains(rad)
    }

    /// En e-post med samme emne, sendt etter at utkastet sist ble endret på enheten
    static func sendtEtter(_ sendt: Date, emne: String, utkast: String, endret: Date) -> Bool {
        sendt >= endret && Emne.rent(emne).lowercased() == Emne.rent(utkast).lowercased()
    }

    static func skalTilKladd(endret: Date, nå: Date = Date()) -> Bool { nå.timeIntervalSince(endret) > vises }

    /// Lagrer i Kladd og slipper den lokale kopien først når serveren har vist at den ligger der. Svarer om den ble sluppet.
    @MainActor
    static func flytt(lagre: @MainActor () async -> Bool, ligger: @MainActor () async -> Bool, uendret: @MainActor () -> Bool,
                      slipp: @MainActor () -> Void) async -> Bool {
        if await !ligger() {
            guard await lagre(), await ligger() else { return false }
        }
        // Åpnet eller skrevet i mens serveren svarte: da eier skrivevinduet utkastet
        guard uendret() else { return false }
        slipp()
        return true
    }
}
