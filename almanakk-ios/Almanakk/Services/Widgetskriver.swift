import Foundation
import WidgetKit
import Felles

/// Lager øyeblikksbildet widgetene viser, og legger det i den delte nøkkelringen. Delt av iPhone og Mac
/// (skilt ut fra WidgetBridge 22.12.2026, da Mac fikk widgeter).
@MainActor
final class Widgetskriver {
    private var sist: Int?

    /// I går og en måned fram.
    /// Koding og nøkkelringen skjer utenfor hovedtråden, så rullingen ikke hakker (gjennomgang 21.12.2026)
    /// Uendret innhold lagres og sendes ikke på nytt (ytelse 22.12.2026): før ble alle widgetene tegnet på nytt
    /// etter hver henting, også når ingenting var endret. Dagen er med, så det alltid skrives etter midnatt.
    /// Vaktdetaljene fra Jobb er ikke med her: bare klokka viser dem
    func skriv(_ store: CalendarStore, vaer: [Date: DayWeather]) {
        let start = CalendarMath.cal.startOfDay(for: Date())
        let nytt = Self.bilde(store, vaer: vaer, from: CalendarMath.add(.day, -1, to: start), days: 33, jobb: nil)
        let avtrykk = Self.avtrykk(nytt, dag: start)
        guard avtrykk != sist else { return }
        sist = avtrykk
        Task.detached(priority: .utility) {
            nytt.save()
            // Bare i selve appen: testene kjører uten app, og har ingen widgeter
            if Bundle.main.bundlePath.hasSuffix(".app") { WidgetCenter.shared.reloadAllTimelines() }
        }
    }

    /// Alt i bildet unntatt tidspunktet det ble laget
    static func avtrykk(_ s: WidgetSnapshot, dag: Date) -> Int {
        var h = Hasher()
        h.combine(dag); h.combine(s.calendars); h.combine(s.sets); h.combine(s.activeSetID); h.combine(s.hideBirthdays)
        h.combine(s.events.sorted { ($0.start, $0.id) < ($1.start, $1.id) })
        h.combine(s.weather.sorted { $0.day < $1.day })
        h.combine(s.klokkeTider)
        return h.finalize()
    }

    static func bilde(_ store: CalendarStore, vaer: [Date: DayWeather], from: Date, days: Int, jobb: JobbDetaljer?) -> WidgetSnapshot {
        let settings = store.settings
        let to = CalendarMath.add(.day, days, to: from)

        // Vaktene i jobbkalenderen får detaljene fra Jobb-appen (Tor 7.12.2026)
        let jobbKeys = Set(store.calendars.filter { JobbNotat.erJobb($0.name) }.map(\.id))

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
                ? vaer.map { .init(day: $0.key, icon: $0.value.icon, high: $0.value.high, low: $0.value.low) }
                : [],
            klokkeTider: settings.klokkeTider
        )
    }
}
