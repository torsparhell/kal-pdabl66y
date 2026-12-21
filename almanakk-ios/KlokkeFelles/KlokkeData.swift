import Foundation
import Security
import SwiftUI

/// Felles for Almanakk på Apple Watch og Smart Stack-widgeten (6.12.2026).
/// Dataene er det samme øyeblikksbildet som iPhone-widgetene bruker (WidgetSnapshot),
/// sendt fra iPhonen og lagret i den delte nøkkelringen på klokka.

/// Kalendersettet som er valgt på klokka. nil = som på iPhonen, «all» = alle kalendere.
enum KlokkeValg {
    private static var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: "no.sparhell.almanakk",
         kSecAttrAccount as String: "klokke-sett",
         kSecAttrAccessGroup as String: WidgetSnapshot.accessGroup]
    }

    static func hent() -> String? {
        var q = query
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data, let id = String(data: data, encoding: .utf8), !id.isEmpty else { return nil }
        return id
    }

    static func lagre(_ id: String?) {
        let data = Data((id ?? "").utf8)
        let update: [String: Any] = [kSecValueData as String: data,
                                     kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]   // bare denne enheten (designreglene pkt. 7, gjennomgang 21.12.2026)
        if SecItemUpdate(query as CFDictionary, update as CFDictionary) == errSecItemNotFound {
            var add = query
            add.merge(update) { $1 }
            SecItemAdd(add as CFDictionary, nil)
        }
    }
}

enum KlokkeFormat {
    static let cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.locale = Locale(identifier: "nb_NO")
        c.firstWeekday = 2
        c.minimumDaysInFirstWeek = 4
        c.timeZone = .current
        return c
    }()

    static let tid = lag("HH:mm")
    static let ukedag = lag("EEEE")
    static let kortUkedag = lag("EEE")
    static let maned = lag("LLLL")
    static let forsteIManed = lag("d. MMM")
    static let dagTittel = lag("EEEE d. MMMM")
    static let kortDag = lag("EEE d. MMM")

    private static func lag(_ mønster: String) -> DateFormatter {
        let f = DateFormatter()
        f.locale = Locale(identifier: "nb_NO")
        f.dateFormat = mønster
        return f
    }

    /// «I dag 14:00», «Nå · til 15:00», «I morgen 09:00», «Torsdag 10:00»
    static func når(_ e: WidgetSnapshot.Event, nå: Date) -> String {
        if e.start <= nå { return "Nå · til " + tid.string(from: e.end) }
        let t = tid.string(from: e.start)
        if cal.isDate(e.start, inSameDayAs: nå) { return "I dag " + t }
        if let imorgen = cal.date(byAdding: .day, value: 1, to: nå), cal.isDate(e.start, inSameDayAs: imorgen) {
            return "I morgen " + t
        }
        return ukedag.string(from: e.start).capitalized + " " + t
    }

    /// «10» for hele timer, ellers «15:45» (ukevisning B på klokka, Tor 7.12.2026)
    static func kortTid(_ d: Date) -> String {
        cal.component(.minute, from: d) == 0 ? String(format: "%02d", cal.component(.hour, from: d)) : tid.string(from: d)
    }

    /// «om 6 t 23 min» / «om 12 min»
    static func om(_ sek: TimeInterval) -> String {
        let min = max(0, Int(sek / 60))
        return min >= 60 ? "om \(min / 60) t \(min % 60) min" : "om \(min) min"
    }

    static func tidsrom(_ e: WidgetSnapshot.Event) -> String {
        tid.string(from: e.start) + "–" + tid.string(from: e.end)
    }

    /// For VoiceOver: «Styremøte, 18:00 til 20:00»
    static func tilgjengelig(_ e: WidgetSnapshot.Event) -> String {
        var t = e.title + ", " + (e.allDay ? "hele dagen" : tid.string(from: e.start) + " til " + tid.string(from: e.end))
        if e.jobbAvvik != nil { t += ", endret i TPO" }
        return t
    }
}

extension WidgetSnapshot {
    /// Hendelsene i settet som er valgt på klokka, uten bursdager hvis de er skjult på iPhonen
    func synlige(sett: String?) -> [Event] {
        let keys = visibleKeys(setID: sett)
        return events.filter { (keys?.contains($0.calendarKey) ?? true) && !(hideBirthdays && $0.birthday) }
    }

    func kalendernavn(_ key: String) -> String? { calendars.first { $0.key == key }?.name }

    /// Neste eller pågående hendelse med klokkeslett den neste uka
    func nesteHendelse(sett: String?, etter nå: Date) -> Event? {
        synlige(sett: sett)
            .filter { !$0.allDay && $0.end > nå && $0.start < nå.addingTimeInterval(7 * 86400) }
            .min { $0.start < $1.start }
    }
}

extension WidgetSnapshot.Event {
    /// Som i appen: heldags, flerdags og hendelser som går over midnatt (nattevakter) blir bånd (Tor 1.12.2026)
    var erBånd: Bool {
        if allDay || end.timeIntervalSince(start) >= 20 * 3600 { return true }
        let siste = end.addingTimeInterval(-1)
        return siste > start && !KlokkeFormat.cal.isDate(start, inSameDayAs: siste)
    }

    /// Hendelsen er (delvis) på denne dagen
    func gjelder(_ dag: Date) -> Bool {
        guard let neste = KlokkeFormat.cal.date(byAdding: .day, value: 1, to: dag) else { return false }
        return start < neste && (end > dag || start == dag)
    }
}

/// Farger som i iPhone-appen (Theme.accent og kalenderfargene)
enum KlokkeTema {
    static let accent = Color(red: 0.13, green: 0.45, blue: 0.95)

    /// Lys tekstfarge for kalenderen på mørk bakgrunn. Blandes bare 30 % mot hvitt, så fargen
    /// beholder metningen – med 60 % ble blått og rosa for bleke (Tor 7.12.2026).
    static func lysTekst(_ hex: String) -> Color {
        var s = hex.trimmingCharacters(in: CharacterSet(charactersIn: "# "))
        if s.count == 3 { s = s.map { "\($0)\($0)" }.joined() }
        let v = UInt64(s, radix: 16) ?? 0x2E73F2
        func c(_ x: UInt64) -> Double {
            let base = Double(x & 0xff) / 255
            return base + (1 - base) * 0.3
        }
        return Color(red: c(v >> 16), green: c(v >> 8), blue: c(v))
    }
}

extension WidgetSnapshot {
    func hex(for key: String) -> String { calendars.first { $0.key == key }?.colorHex ?? "#2173F2" }
}
