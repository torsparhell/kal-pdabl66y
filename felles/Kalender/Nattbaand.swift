import Foundation

/// Nattevakter i Jobb-kalenderen i månedsvisningen (Tor 8.12.2026, skisse «bare jobbnettene»):
/// båndet er én dag bredt og midtstilt på midten av vakta, så det ligger over datoskiftet –
/// halvveis i kvelden den starter og halvveis i morgenen den slutter. To netter på rad får
/// da plass på samme linje. Alle andre bånd tegnes som før, over hele dager.
enum Nattbaand {
    /// Kalenderen med turnusen. Kjennes igjen på navnet, så den virker også etter flytting
    /// fra batblib til torsparhell.
    static let jobbKalender = "Tor jobbkalender"

    /// Hendelse med klokkeslett i Jobb-kalenderen som går over midnatt og varer under 20 timer
    static func gjelder(_ e: CalEvent, kalenderNavn: String?) -> Bool {
        guard kalenderNavn == jobbKalender, !e.allDay else { return false }
        let varighet = e.end.timeIntervalSince(e.start)
        guard varighet > 0, varighet < 20 * 3600 else { return false }
        let siste = e.end.addingTimeInterval(-1)
        return !CalendarMath.cal.isDate(e.start, inSameDayAs: siste)
    }

    /// Plassen i dagkolonner (0 = starten av første dag i raden): midten av vakta ± en halv dag,
    /// klippet til raden.
    static func plass(_ e: CalEvent, forsteDag: Date, dager: Int = 7) -> (fra: Double, til: Double) {
        let cal = CalendarMath.cal
        let midt = e.start.addingTimeInterval(e.end.timeIntervalSince(e.start) / 2)
        let dagStart = cal.startOfDay(for: midt)
        let dagNr = cal.dateComponents([.day], from: cal.startOfDay(for: forsteDag), to: dagStart).day ?? 0
        let andel = min(1, max(0, midt.timeIntervalSince(dagStart) / 86400))
        let m = Double(dagNr) + andel
        return (max(0, m - 0.5), min(Double(dager), m + 0.5))
    }
}
