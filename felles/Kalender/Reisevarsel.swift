// FELLES KALENDER (felles/Kalender) – se felles/README.md.
import Foundation
import UserNotifications

/// «Tid å dra»-varselet fra hendelseskortet (ReisetidRad). Lagres med hendelsens start, så det kan ryddes bort når
/// hendelsen slettes eller flyttes (gjennomgang 21.12.2026: varselet ble liggende).
enum Reisevarsel {
    static func nokkel(_ eventID: String) -> String { "reisevarsel-" + eventID }

    /// Starttiden varselet ble lagt for, eller nil når det ikke finnes noe varsel
    static func lagtFor(_ eventID: String) -> Date? {
        let t = UserDefaults.standard.double(forKey: nokkel(eventID))
        return t > 0 ? Date(timeIntervalSince1970: t) : nil
    }

    static func merk(_ eventID: String, start: Date) {
        UserDefaults.standard.set(start.timeIntervalSince1970, forKey: nokkel(eventID))
    }

    /// Fjerner varselet (hendelsen er slettet eller flyttet, eller Tor trykket bort «Varsles»)
    static func fjern(_ eventID: String) {
        guard UserDefaults.standard.object(forKey: nokkel(eventID)) != nil else { return }
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [nokkel(eventID)])
        UserDefaults.standard.removeObject(forKey: nokkel(eventID))
    }

    /// Ved lagring: er starttiden endret, stemmer ikke varselet lenger
    static func flyttet(_ eventID: String, nyStart: Date) {
        if let gammel = lagtFor(eventID), abs(gammel.timeIntervalSince(nyStart)) > 30 { fjern(eventID) }
    }
}
