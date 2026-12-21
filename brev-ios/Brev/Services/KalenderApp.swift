import Foundation

/// Brevs kroker for den felles kalenderen i felles/Kalender (3.12.2026).
/// Ligger i Services, så både iPhone- og Mac-appen får den.
@MainActor
enum KalenderApp {
    /// Brev har ikke knapper for kalendersett i søylen (det har Almanakk)
    static let hurtigknapper = false

    static let navn = "Brev"

    /// Kalenderen er ikke Brevs første skjerm: ingenting av kalenderlageret leses før appen tegner,
    /// alt leses i bakgrunnen rett etter (ytelse 22.12.2026, felles/Kalender/CalendarStore.swift).
    static func startMaaneder() -> [Date] { [] }

    /// Feiltekst til brukeren
    static func beskriv(_ error: Error) -> String { MailStore.describe(error) }

    /// Kalles når CalendarStore lages
    static func koble(_ store: CalendarStore) {}

    /// Kalles når hendelsene eller innstillingene er endret
    static func oppdatert() {}

    /// Innlogging i Supabase (Gjøreliste-kontoen) – til forslag om å oppdatere hendelser (Tor 7.12.2026)
    static func supabaseTilgang() async -> String? { await GjorelisteInnlogging.tilgang() }
}

/// Brev har ikke «Skjul bursdager» (det har Almanakk); den felles kalenderen spør etter innstillingen.
extension SettingsStore {
    var hideBirthdays: Bool { false }
    /// Uker på skjermen i månedsvisningen (Almanakk har det som innstilling; Brev viser 5 som før)
    var visibleWeeks: Int { 5 }
}
