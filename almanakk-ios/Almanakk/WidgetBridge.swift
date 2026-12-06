import Foundation
import WidgetKit

/// Skriver kalenderdata og vær til widgetene når noe endres i appen.
@MainActor
final class WidgetBridge {
    static let shared = WidgetBridge()

    weak var calendar: CalendarStore?
    var weather: [Date: DayWeather] = [:]
    private var pending = false

    /// Samler opp endringer og skriver én gang
    func scheduleWrite() {
        guard !pending else { return }
        pending = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            self?.pending = false
            self?.write()
        }
    }

    private func write() {
        guard let store = calendar else { return }
        let start = CalendarMath.cal.startOfDay(for: Date())
        // Widgetene på iPhone: i går og en måned fram
        snapshot(store, from: CalendarMath.add(.day, -1, to: start), days: 33).save()
        WidgetCenter.shared.reloadAllTimelines()
        // Apple Watch: en uke tilbake og to måneder fram, så du kan bla med kronen (6.12.2026)
        KlokkeSynk.shared.send(snapshot(store, from: CalendarMath.add(.day, -7, to: start), days: 70))
    }

    private func snapshot(_ store: CalendarStore, from: Date, days: Int) -> WidgetSnapshot {
        let settings = store.settings
        let to = CalendarMath.add(.day, days, to: from)

        var seen = Set<String>()
        var events: [WidgetSnapshot.Event] = []
        for (day, list) in store.byDay where day >= from && day < to {
            for e in list where !store.erSkjult(e) && seen.insert(e.id).inserted {
                events.append(.init(id: e.id, calendarKey: e.calendarKey, title: e.title,
                                    start: e.start, end: e.end, allDay: e.allDay,
                                    location: e.location, birthday: e.isBirthday))
            }
        }
        events.sort { $0.start < $1.start }

        return WidgetSnapshot(
            updated: Date(),
            calendars: store.calendars.map { .init(key: $0.id, name: $0.name, colorHex: $0.colorHex) },
            sets: settings.calendarSets.map { .init(id: $0.id.uuidString, name: $0.name, keys: $0.calendarKeys) },
            activeSetID: settings.activeCalendarSet?.uuidString,
            hideBirthdays: settings.hideBirthdays,
            events: events,
            weather: settings.showWeather
                ? weather.map { .init(day: $0.key, icon: $0.value.icon, high: $0.value.high, low: $0.value.low) }
                : []
        )
    }
}
