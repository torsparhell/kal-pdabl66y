import Foundation

/// Almanakks kroker for den felles kalenderen i felles/Kalender (3.12.2026).
/// Ligger i Services, så både iPhone- og Mac-appen får den.
@MainActor
enum KalenderApp {
    /// Almanakk har egne knapper for kalendersett med ikon (Tor 6.12.2026)
    static let hurtigknapper = true

    static let navn = "Almanakk"

    /// Dagene første skjerm åpner på: månedene rundt leses fra disk før appen tegner, resten i bakgrunnen
    /// (ytelse 22.12.2026). Måneden åpner alltid på i dag; listevisningen der Tor var sist (samme nøkler som
    /// `RootView.startDag`). Mac: også der Tor var sist i lista, når den er valgt.
    static func startMaaneder() -> [Date] {
        var ut = [Date()]
        let d = UserDefaults.standard
        #if os(macOS)
        let sist = d.double(forKey: "almanakk.mac.listeDag")
        if sist > 0, d.string(forKey: "almanakk.mac.visning") == "liste" { ut.append(Date(timeIntervalSince1970: sist)) }
        #endif
        let lagret = d.double(forKey: "almanakkListeDag")
        if lagret > 0, d.bool(forKey: "almanakkListeKnapp"), d.string(forKey: "almanakkVisning") == "liste" {
            ut.append(Date(timeIntervalSince1970: lagret))
        }
        return ut
    }

    /// Feiltekst til brukeren
    static func beskriv(_ error: Error) -> String { ErrorText.describe(error) }

    /// Kalles når CalendarStore lages
    static func koble(_ store: CalendarStore) { WidgetBridge.shared.calendar = store }

    /// Kalles når hendelsene eller innstillingene er endret
    static func oppdatert() { WidgetBridge.shared.scheduleWrite() }

    /// Innlogging i Supabase (samme som synken) – til forslag om å oppdatere hendelser fra Brev (Tor 7.12.2026)
    static func supabaseTilgang() async -> String? { await AlmanakkSynk.Innlogging.tilgang() }
}
