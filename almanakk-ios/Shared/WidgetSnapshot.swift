import Foundation
import SwiftUI
import Security

/// Data appen legger igjen til widgetene (i en delt nøkkelring – krever ingen App Group hos Apple).
/// Widgetene henter ikke fra Google selv – de viser det appen sist hentet.
struct WidgetSnapshot: Codable {
    struct Cal: Codable, Hashable {
        var key: String
        var name: String
        var colorHex: String
    }
    struct CalSet: Codable, Hashable {
        var id: String
        var name: String
        var keys: [String]
        /// Ikonet settet har som hurtigknapp på iPhonen (SF Symbol uten «.fill»), vises på klokka (7.12.2026)
        var ikon: String? = nil
    }
    struct Event: Codable, Hashable, Identifiable {
        var id: String
        var calendarKey: String
        var title: String
        var start: Date
        var end: Date
        var allDay: Bool
        var location: String?
        var birthday: Bool
        /// Detaljer om vakta fra Jobb-appen (bare vakter i jobbkalenderen, Tor 7.12.2026)
        var jobb: [String]? = nil
        /// Endringer i TPO som ikke er merket «Sett» i Jobb
        var jobbAvvik: [String]? = nil
        /// Vakta som tidslinje med TPO-tidene (klokka, Tor 7.12.2026)
        var jobbPunkter: [JobbPunkt]? = nil
    }
    /// Én linje i vaktas tidslinje: oppgave med klokkeslett, eller slutt
    struct JobbPunkt: Codable, Hashable {
        var tid: Date?
        var tekst: String
        var kjøring: Bool
        var slutt: Bool
    }
    struct Weather: Codable, Hashable {
        var day: Date
        var icon: String
        var high: Double
        var low: Double
    }

    var updated: Date
    var calendars: [Cal]
    var sets: [CalSet]
    var activeSetID: String?
    var hideBirthdays: Bool
    var events: [Event]
    var weather: [Weather]
    /// Klokkeslett i ukevisningen på klokka: "A" = sluttid høyrestilt under navnet, "B" = start og slutt på én linje over (Tor 7.12.2026)
    var klokkeTider: String? = nil

    /// Delt nøkkelring-gruppe (team-prefiks + navn). Står også i .entitlements-filene (iPhone og Mac, app og widget).
    static let accessGroup = "58JTXHRBED.no.sparhell.almanakk.shared"
    static let kind = "AlmanakkEventList"
    private static let account = "widget-snapshot"

    private static var query: [String: Any] {
        var q: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                kSecAttrService as String: "no.sparhell.almanakk",
                                kSecAttrAccount as String: account,
                                kSecAttrAccessGroup as String: accessGroup]
        #if os(macOS)
        // Delte grupper finnes bare i den nye nøkkelringen på Mac (som Keychain.swift)
        q[kSecUseDataProtectionKeychain as String] = true
        #endif
        return q
    }

    static func load() -> WidgetSnapshot? {
        var q = query
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        return try? decoder.decode(WidgetSnapshot.self, from: data)
    }

    func save() {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        guard let data = try? encoder.encode(self) else { return }
        let update: [String: Any] = [kSecValueData as String: data,
                                     kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]   // bare denne enheten (designreglene pkt. 7, gjennomgang 21.12.2026)
        if SecItemUpdate(Self.query as CFDictionary, update as CFDictionary) == errSecItemNotFound {
            var add = Self.query
            add.merge(update) { $1 }
            SecItemAdd(add as CFDictionary, nil)
        }
    }

    func color(for key: String) -> Color {
        Color(widgetHex: calendars.first { $0.key == key }?.colorHex ?? "#2E73F2")
    }

    /// Kalenderne som skal vises: et bestemt sett («all» = alle, nil/«app» = samme som i appen)
    /// Samme Google-kalender fra flere kontoer vises bare én gang, som i appen (Tor 15.12.2026)
    func visibleKeys(setID: String?) -> Set<String>? {
        let id = (setID == nil || setID == "app") ? activeSetID : setID
        let valgt: [String]
        if let id, id != "all", let set = sets.first(where: { $0.id == id }) { valgt = set.keys }
        else { valgt = calendars.map(\.key) }
        var sett = Set<String>()
        var resultat = Set<String>()
        for key in valgt {
            let kalenderID = key.split(separator: "|", maxSplits: 1).last.map(String.init) ?? key
            if sett.insert(kalenderID).inserted { resultat.insert(key) }
        }
        return resultat
    }
}

extension Color {
    /// «#4285F4» → farge (egen variant for widgetene)
    init(widgetHex hex: String) {
        var s = hex.trimmingCharacters(in: CharacterSet(charactersIn: "# "))
        if s.count == 3 { s = s.map { "\($0)\($0)" }.joined() }
        let v = UInt64(s, radix: 16) ?? 0x2E73F2
        self.init(red: Double((v >> 16) & 0xff) / 255,
                  green: Double((v >> 8) & 0xff) / 255,
                  blue: Double(v & 0xff) / 255)
    }
}
