@_exported import Felles
import Foundation

/// Hjems kroker for den felles kalenderen i felles/Kalender (Tor 27.12.2026: veggen skal vise kalenderne som Almanakk).
@MainActor
enum KalenderApp {
    static let hurtigknapper = false
    static let navn = "Hjem"
    static func startMaaneder() -> [Date] { [Date()] }
    static func beskriv(_ error: Error) -> String { ErrorText.describe(error) }
    static func koble(_ store: CalendarStore) {}
    static func oppdatert() {}
    static func supabaseTilgang() async -> String? { try? await API.shared.token() }
}
