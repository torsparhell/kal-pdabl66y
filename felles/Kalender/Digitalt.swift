// FELLES KALENDER (felles/Kalender) – se felles/README.md.
// Digitale møter merkes i tittelen (Tor 7.12.2026): «Styremøte (digitalt)» – slik Tor selv skriver det. Merket ligger i selve tittelen
// hos Google, så det synes også der kalenderen deles – selv om Tor glemmer å skrive det.
//  - Når Tor lagrer en hendelse med videolenke (Teams, Meet, Zoom, Webex) eller «Teams»/«digitalt» i sted,
//    får tittelen merket (GoogleCalendarAPI.fields).
//  - Hendelser laget andre steder (Google Kalender, invitasjoner) merkes i bakgrunnen når de er hentet,
//    men bare i kalendere Tor eier (ikke delte kalendere som «Leder Foreningen»), bare kommende hendelser,
//    og uten å sende e-post til deltakerne. Går det ikke (f.eks. invitasjoner fra andre i Google), prøves
//    hendelsen ikke igjen.
//  - Merket fjernes aldri automatisk.
import Foundation
#if os(iOS)
import UIKit
#endif

enum Digitalt {
    static let merke = "(digitalt)"
    /// Første utgave (0.13.9) satte «💻 » foran – byttes til «(digitalt)» bak
    static let gammeltMerke = "💻 "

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

    /// Tittelen med merket foran, hvis møtet er digitalt og ikke allerede merket
    static func tittel(_ tittel: String, digital: Bool) -> String {
        var t = tittel
        if t.hasPrefix(gammeltMerke) { t = String(t.dropFirst(gammeltMerke.count)) }
        guard digital, !erMerket(t) else { return t }
        return t + " " + merke
    }

    static func tittel(for draft: EventDraft, tittel: String) -> String {
        Self.tittel(tittel, digital: erDigital(sted: draft.location, notater: draft.notes,
                                               video: draft.existing?.videoURL, gjester: draft.attendees))
    }

    /// Hendelser som er forsøkt merket (lykkes eller ikke) – prøves ikke igjen
    fileprivate static let forsoktNokkel = "digitaltMerketForsokt2"
    fileprivate static var forsokt: Set<String> {
        get { Set(UserDefaults.standard.stringArray(forKey: forsoktNokkel) ?? []) }
        set { UserDefaults.standard.set(Array(newValue.suffix(2000)), forKey: forsoktNokkel) }
    }
    @MainActor fileprivate static var kjorer = false
}

extension CalendarStore {
    /// Merker kommende digitale møter i Tors egne kalendere (kalles etter henting)
    func merkDigitaleMoter() async {
        guard !Digitalt.kjorer else { return }
        Digitalt.kjorer = true
        defer { Digitalt.kjorer = false }

        let egne = Set(calendars.filter { $0.writable && $0.eier == true && !$0.erAnnens && !erMoterom($0.id) }.map(\.id))
        guard !egne.isEmpty else { return }
        let naa = Date()
        var forsokt = Digitalt.forsokt
        var sett = Set<String>()
        var kandidater: [(kalender: String, googleID: String, tittel: String)] = []
        var vanligTittel: [String: String] = [:]
        for e in allEvents.values
        where egne.contains(e.calendarKey) && !e.allDay && e.end > naa && !e.id.hasPrefix("lokal-")
            && (!Digitalt.erMerket(e.title) || e.title.hasPrefix(Digitalt.gammeltMerke))
            && Digitalt.erDigital(sted: e.location, notater: e.notes, video: e.videoURL, gjester: e.attendees) {
            // Gjentakende serie: endre serien én gang, ikke hver forekomst – men bare når alle forekomstene har
            // samme tittel. Har én forekomst fått egen tittel, endres bare den, så serien ikke får tittelen til én
            // forekomst (feiljakt gk-felles-15).
            // Har én forekomst fått egen tittel, endres serien likevel én gang (forekomstene med den vanlige tittelen),
            // og bare de avvikende forekomstene hver for seg. Før ble hver forekomst endret for seg – mange kall og
            // et unntak i serien for hver av dem (feiljakt 2026-12-13-almanakk-digitalt-serie).
            var googleID = e.recurringEventID ?? e.eventID
            if let serie = e.recurringEventID {
                let sk = e.calendarKey + "|" + serie
                if vanligTittel[sk] == nil {
                    var antall: [String: Int] = [:]
                    for f in allEvents.values where f.calendarKey == e.calendarKey && f.recurringEventID == serie { antall[f.title, default: 0] += 1 }
                    vanligTittel[sk] = antall.max { $0.value < $1.value || ($0.value == $1.value && $0.key > $1.key) }?.key ?? e.title
                }
                if e.title != vanligTittel[sk] { googleID = e.eventID }
            }
            let nokkel = e.calendarKey + "|" + googleID
            guard !forsokt.contains(nokkel), sett.insert(nokkel).inserted else { continue }
            kandidater.append((e.calendarKey, googleID, e.title))
        }
        guard !kandidater.isEmpty else { return }

        var endret = false
        // Få om gangen (Google-kvoten); resten tas neste gang kalenderen hentes
        for k in kandidater.prefix(15) {
            guard let kal = calendar(k.kalender) else { continue }
            let ny = Digitalt.tittel(k.tittel, digital: true)
            // Nettfeil: prøv igjen neste gang. Andre feil (Google sier nei): ikke prøv igjen, men logg det
            // (gjennomgang 21.12.2026: et nettbrudd stoppet merkingen for godt)
            do {
                _ = try await GoogleCalendarAPI.patch(k.googleID, in: kal, fields: ["summary": ny], send: false)
                forsokt.insert(k.kalender + "|" + k.googleID)
            } catch let feil where Self.erNettfeil(feil) {
                continue
            } catch {
                forsokt.insert(k.kalender + "|" + k.googleID)
                KalenderFeil.logg("digitalt", KalenderApp.beskriv(error), detaljer: ["feil": String(describing: error), "tittel": k.tittel])
                continue
            }
            for (id, e) in allEvents where e.calendarKey == k.kalender
                && (e.eventID == k.googleID || e.recurringEventID == k.googleID) && e.title == k.tittel {
                allEvents[id]?.title = ny
                merkLagret(id)   // en henting som startet før, skal ikke ta tilbake den gamle tittelen
            }
            endret = true
        }
        Digitalt.forsokt = forsokt
        if endret { rebuild() }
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
