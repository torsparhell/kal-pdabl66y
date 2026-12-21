import Foundation
import AlarmKit

/// Alarmfunksjonen er fjernet (Tor 30.11.2026: stoler ikke på den).
/// Dette rydder bort alarmer som fortsatt står fra før, så de ikke ringer.
enum JobbAlarm {
    @MainActor
    static func removeAll() {
        for a in (try? AlarmManager.shared.alarms) ?? [] { try? AlarmManager.shared.cancel(id: a.id) }
        for k in ["alarm.ids", "alarm.tid", "alarm.oppmote", "alarm.info", "alarm.id"] { UserDefaults.standard.removeObject(forKey: k) }
    }

    /// Ryddingen trengs bare én gang per telefon, ikke hver gang appen åpnes (kodegjennomgang 21.12.2026)
    @MainActor
    static func ryddEnGang() {
        guard !UserDefaults.standard.bool(forKey: "alarm.ryddet") else { return }
        removeAll()
        UserDefaults.standard.set(true, forKey: "alarm.ryddet")
    }
}
