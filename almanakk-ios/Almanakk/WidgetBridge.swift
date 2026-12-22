import Foundation
import WidgetKit

/// Skriver kalenderdata og vær til widgetene når noe endres i appen.
@MainActor
final class WidgetBridge {
    static let shared = WidgetBridge()

    weak var calendar: CalendarStore?
    var weather: [Date: DayWeather] = [:]

    /// Samler opp endringer og skriver én gang. Venter til det har vært stille et øyeblikk (en henting gir mange
    /// endringer på rad), i stedet for en fast pause etter den første (gjennomgang 21.12.2026).
    private var venter: Task<Void, Never>?
    func scheduleWrite() {
        venter?.cancel()
        venter = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            self?.write()
        }
    }

    private func write() {
        guard let store = calendar else { return }
        let start = CalendarMath.cal.startOfDay(for: Date())
        // Detaljene fra Jobb leses fra nøkkelringen ÉN gang per skriving og sendes videre (ytelse 22.12.2026:
        // før tre lesinger på hovedtråden etter hver kalenderendring)
        let harJobb = store.calendars.contains { JobbSynk.erJobb($0.name) }
        let jobb = harJobb ? JobbDetaljer.load() : nil
        // Widgetene på iPhone: i går og en måned fram
        // Koding og nøkkelringen skjer utenfor hovedtråden, så rullingen ikke hakker (gjennomgang 21.12.2026)
        // Uendret innhold lagres og sendes ikke på nytt (ytelse 22.12.2026): før ble alle widgetene tegnet på nytt og
        // klokka fikk en ny pakke etter hver henting, også når ingenting var endret. Dagen er med, så det alltid
        // skrives etter midnatt.
        // Vaktdetaljene fra Jobb er ikke med her: bare klokka viser dem
        let iPhone = snapshot(store, from: CalendarMath.add(.day, -1, to: start), days: 33, jobb: nil)
        let iPhoneBilde = Self.bilde(iPhone, dag: start)
        if iPhoneBilde != sistIPhone {
            sistIPhone = iPhoneBilde
            Task.detached(priority: .utility) {
                iPhone.save()
                WidgetCenter.shared.reloadAllTimelines()
            }
        }
        // Apple Watch: en uke tilbake og to måneder fram, så du kan bla med kronen (6.12.2026)
        let klokke = snapshot(store, from: CalendarMath.add(.day, -7, to: start), days: 70, jobb: jobb)
        let klokkeBilde = Self.bilde(klokke, dag: start)
        // Uendret, men hentet på nytt fra Google minst en halvtime etter forrige pakke: send likevel. Ellers sto klokka med
        // et gammelt tidspunkt og sa «Fra 09:12», selv om kalenderen nettopp var sjekket (kontroll 22.12.2026)
        let ferskere = (store.sistHentet ?? .distantPast).timeIntervalSince(sistKlokkeTid) > 1800
        if klokkeBilde != sistKlokke || ferskere {
            sistKlokke = klokkeBilde
            sistKlokkeTid = klokke.updated
            KlokkeSynk.shared.send(klokke)
        }
        // Detaljene fra Jobb lagres også i selve kalenderhendelsen i Google (Tor 7.12.2026)
        JobbSynk.shared.kjør(store, jobb: jobb)
    }

    private var sistIPhone: Int?
    private var sistKlokke: Int?
    private var sistKlokkeTid = Date.distantPast

    /// Alt i bildet unntatt tidspunktet det ble laget
    private static func bilde(_ s: WidgetSnapshot, dag: Date) -> Int {
        var h = Hasher()
        h.combine(dag); h.combine(s.calendars); h.combine(s.sets); h.combine(s.activeSetID); h.combine(s.hideBirthdays)
        h.combine(s.events.sorted { ($0.start, $0.id) < ($1.start, $1.id) })
        h.combine(s.weather.sorted { $0.day < $1.day })
        h.combine(s.klokkeTider)
        return h.finalize()
    }

    private func snapshot(_ store: CalendarStore, from: Date, days: Int, jobb: JobbDetaljer?) -> WidgetSnapshot {
        let settings = store.settings
        let to = CalendarMath.add(.day, days, to: from)

        // Vaktene i jobbkalenderen får detaljene fra Jobb-appen (Tor 7.12.2026)
        let jobbKeys = Set(store.calendars.filter { JobbSynk.erJobb($0.name) }.map(\.id))

        var seen = Set<String>()
        var events: [WidgetSnapshot.Event] = []
        for (day, list) in store.byDay where day >= from && day < to {
            for e in list where !store.erSkjult(e) && seen.insert(e.id).inserted {
                var ny = WidgetSnapshot.Event(id: e.id, calendarKey: e.calendarKey, title: e.title,
                                              start: e.start, end: e.end, allDay: e.allDay,
                                              location: e.location, birthday: e.isBirthday)
                if jobbKeys.contains(e.calendarKey), !e.allDay, let t = jobb?.treff(start: e.start, end: e.end) {
                    ny.jobb = t.linjer.isEmpty ? nil : t.linjer
                    ny.jobbAvvik = t.avvik.isEmpty ? nil : t.avvik
                    ny.jobbPunkter = jobb?.tidslinje(start: e.start, end: e.end)
                }
                events.append(ny)
            }
        }
        events.sort { $0.start < $1.start }

        return WidgetSnapshot(
            updated: Date(),
            calendars: store.calendars.map { .init(key: $0.id, name: $0.name, colorHex: $0.colorHex) },
            sets: settings.calendarSets.map { .init(id: $0.id.uuidString, name: $0.name, keys: $0.calendarKeys, ikon: $0.ikon) },
            activeSetID: settings.activeCalendarSet?.uuidString,
            hideBirthdays: settings.hideBirthdays,
            events: events,
            weather: settings.showWeather
                ? weather.map { .init(day: $0.key, icon: $0.value.icon, high: $0.value.high, low: $0.value.low) }
                : [],
            klokkeTider: settings.klokkeTider
        )
    }
}
