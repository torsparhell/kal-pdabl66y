// FELLES KALENDER (felles/Kalender) – se felles/README.md.
// Digitale møter har «(digitalt)» bak tittelen (Tor 7.12.2026). Merket settes av serveren (supabase/functions/innsamler/digitalt.ts),
// aldri av appene (Tor 30.12.2026): da hadde hver enhet sin egen hukommelse, og merket kom tilbake når noen fjernet det.
// Her står bare det appene trenger for å kjenne igjen et digitalt møte.
import Foundation
#if os(iOS)
import UIKit
#endif

enum Digitalt {
    static let merke = "(digitalt)"

    /// Om tittelen allerede sier at møtet er digitalt (merket, eller ord som «digitalt», «Teams», «Zoom»)
    static func erMerket(_ tittel: String) -> Bool {
        let t = tittel.lowercased()
        if t.contains(merke) { return true }
        return t.range(of: #"\b(digital[te]?|teams|zoom|google meet|webex|videomøte|nettmøte)\b"#,
                       options: .regularExpression) != nil
    }

    /// Om hendelsen er et digitalt møte: videolenke, eller sted som «Microsoft Teams-møte» / «Digitalt»
    static func erDigital(sted: String?, notater: String?, video: URL?, gjester: [Attendee] = []) -> Bool {
        // Booket møterom = fysisk møte, også når Google har lagt til en Meet-lenke av seg selv (Tor 15.12.2026). Rommet står ofte
        // bare som gjest, ikke i stedet (30.12.2026: kasserermøtene i Møllergata ble merket digitale)
        if sted?.lowercased().contains("møterom") == true { return false }
        if gjester.contains(where: { $0.name?.lowercased().contains("møterom") == true }) { return false }
        if video != nil || CalEvent.videoLenke([sted, notater]) != nil { return true }
        guard let s = sted?.lowercased(), !s.isEmpty else { return false }
        return s.range(of: #"\b(teams|zoom|google meet|webex|whereby|digital[te]?|videomøte|nettmøte)\b"#,
                       options: .regularExpression) != nil
    }
}

// MARK: - Alarm før digitale møter (Tor 7.12.2026, variant B)
// Tor setter alarm litt før digitale møter. Almanakk kan ikke se alarmene i Klokke-appen (iOS tillater det ikke),
// så dagslista viser «Husk alarm» på kommende digitale møter. Trykk åpner Klokke på Alarmer, og merket
// regnes da som satt (grønt) – Tor: «anta at etter at jeg har trykket så er den satt».
// Flyttes møtet til et annet tidspunkt, kommer påminnelsen tilbake. Bare iPhone (Mac har ingen Klokke-app med alarmer).
@MainActor
final class AlarmMerker: ObservableObject {
    static let shared = AlarmMerker()
    private let nokkel = "digitaltAlarmSatt"
    @Published private(set) var satt: Set<String>

    private init() {
        satt = Set(UserDefaults.standard.stringArray(forKey: nokkel) ?? [])
    }

    static func nokkel(_ e: CalEvent) -> String { "\(e.id)|\(Int(e.start.timeIntervalSince1970))" }

    /// Om hendelsen skal ha alarmmerket: kommende, ikke heldags, digitalt møte
    static func gjelder(_ e: CalEvent, naa: Date = Date()) -> Bool {
        !e.allDay && e.start > naa
            && (Digitalt.erMerket(e.title) || Digitalt.erDigital(sted: e.location, notater: e.notes, video: e.videoURL))
    }

    func erSatt(_ e: CalEvent) -> Bool { satt.contains(Self.nokkel(e)) }

    func merkSatt(_ e: CalEvent) {
        satt.insert(Self.nokkel(e))
        UserDefaults.standard.set(Array(satt.suffix(500)), forKey: nokkel)
    }

    /// Klokke-appen på Alarmer-fanen. Apple har ingen offisiell adresse, og iOS har sluttet å godta noen av de
    /// uoffisielle (Tor 9.12.2026: «clock-alarm://» åpnet ingenting). Prøver derfor flere etter tur, Alarmer først,
    /// så bare Klokke-appen.
    nonisolated static let klokkeAdresser: [URL] = [
        "clock-alarm:", "clock-alarm://", "clock-sleep-alarm:", "clock:", "clock://", "clock-worldclock:"
    ].compactMap(URL.init(string:))

    #if os(iOS)
    /// Åpner Klokke (Alarmer hvis iOS lar oss). `ferdig(true)` når en adresse ble åpnet.
    static func apneKlokke(_ adresser: ArraySlice<URL> = ArraySlice(klokkeAdresser), ferdig: @escaping @MainActor @Sendable (Bool) -> Void = { _ in }) {
        guard let url = adresser.first else { ferdig(false); return }
        UIApplication.shared.open(url, options: [:]) { ok in
            if ok { ferdig(true) } else { apneKlokke(adresser.dropFirst(), ferdig: ferdig) }
        }
    }
    #endif
}
