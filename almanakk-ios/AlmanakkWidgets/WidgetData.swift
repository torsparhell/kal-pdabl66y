import WidgetKit
import SwiftUI

// Dataene i widgetene og hvor mye som får plass. Delt av iPhone og Mac, og testet i tester/Tester/Kalender (22.12.2026).

/// Én linje i widgeten
struct WidgetItem: Identifiable, Hashable {
    enum Kind: Hashable { case timed, allDay, starts, ends }
    let id: String
    let title: String
    let color: Color
    let kind: Kind
    let start: Date
    let end: Date
    let location: String?

    /// Trykk på hendelsen åpner den i appen (Tor 7.12.2026)
    var lenke: URL { Kalenderlenke.hendelse(id: id, dato: start).url }

    var timeText: String {
        switch kind {
        case .allDay: return "hele dagen"
        case .starts: return "starter kl. " + WidgetFormat.time.string(from: start)
        case .ends: return "slutter kl. " + WidgetFormat.time.string(from: end)
        case .timed: return WidgetFormat.time.string(from: start) + " – " + WidgetFormat.time.string(from: end)
        }
    }
}

struct WidgetDay: Identifiable, Hashable {
    let day: Date
    let items: [WidgetItem]
    let weather: WidgetSnapshot.Weather?
    var id: Date { day }
}

struct CalendarEntry: TimelineEntry {
    let date: Date
    let days: [WidgetDay]
    /// Neste eller pågående hendelse med klokkeslett (for låseskjermen)
    let next: WidgetItem?
    let hasData: Bool
}

enum WidgetFormat {
    static let cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.locale = Locale(identifier: "nb_NO")
        c.firstWeekday = 2
        c.timeZone = .current
        return c
    }()

    static let time: DateFormatter = make("HH:mm")
    static let weekday: DateFormatter = make("EEEE")
    static let shortWeekday: DateFormatter = make("EEE")
    static let date: DateFormatter = make("dd.MM.yyyy")
    /// Mac: «Mandag 18. januar», og «Mandag 18.» i den lille
    static let langDag: DateFormatter = make("EEEE d. MMMM")
    static let kortDag: DateFormatter = make("EEEE d.")

    private static func make(_ format: String) -> DateFormatter {
        let f = DateFormatter()
        f.locale = Locale(identifier: "nb_NO")
        f.dateFormat = format
        return f
    }
}

enum EntryBuilder {
    /// `snap` lastes én gang per tidslinje og sendes inn (før ble hele øyeblikksbildet lest og dekodet fra
    /// nøkkelringen for hver oppføring – gjennomgang 21.12.2026)
    static func entry(at now: Date, settID: String?, visVaer: Bool, snap lastet: WidgetSnapshot?? = nil) -> CalendarEntry {
        guard let snap = lastet ?? WidgetSnapshot.load() else {
            return CalendarEntry(date: now, days: [], next: nil, hasData: false)
        }
        let cal = WidgetFormat.cal
        let keys = snap.visibleKeys(setID: settID)
        let events = snap.events.filter { e in
            (keys?.contains(e.calendarKey) ?? true) && !(snap.hideBirthdays && e.birthday)
        }
        let today = cal.startOfDay(for: now)

        var days: [WidgetDay] = []
        for offset in 0..<14 {
            guard let day = cal.date(byAdding: .day, value: offset, to: today),
                  let next = cal.date(byAdding: .day, value: 1, to: day) else { continue }
            var allDay: [WidgetItem] = []
            var timed: [WidgetItem] = []
            for e in events where e.start < next && e.end > day {
                // Hendelser som er ferdige i dag, vises ikke
                if offset == 0 && !e.allDay && e.end <= now { continue }
                let color = snap.color(for: e.calendarKey)
                if e.allDay {
                    allDay.append(WidgetItem(id: e.id, title: e.title, color: color, kind: .allDay,
                                             start: e.start, end: e.end, location: e.location))
                } else {
                    let startsToday = e.start >= day
                    let endsToday = e.end <= next
                    let kind: WidgetItem.Kind = startsToday && endsToday ? .timed
                        : startsToday ? .starts : endsToday ? .ends : .allDay
                    let item = WidgetItem(id: e.id, title: e.title, color: color, kind: kind,
                                          start: e.start, end: e.end, location: e.location)
                    if kind == .allDay { allDay.append(item) } else { timed.append(item) }
                }
            }
            timed.sort { sortTime($0) < sortTime($1) }
            let weather = visVaer ? snap.weather.first { cal.isDate($0.day, inSameDayAs: day) } : nil
            if offset == 0 || !(allDay.isEmpty && timed.isEmpty) {
                days.append(WidgetDay(day: day, items: allDay + timed, weather: weather))
            }
        }

        let upcoming = events
            .filter { !$0.allDay && $0.end > now && $0.start < now.addingTimeInterval(7 * 86400) }
            .sorted { $0.start < $1.start }
            .first
        let next = upcoming.map {
            WidgetItem(id: $0.id, title: $0.title, color: snap.color(for: $0.calendarKey), kind: .timed,
                       start: $0.start, end: $0.end, location: $0.location)
        }
        return CalendarEntry(date: now, days: days, next: next, hasData: true)
    }

    private static func sortTime(_ i: WidgetItem) -> Date {
        i.kind == .ends ? .distantPast : i.start
    }

    /// Tidspunkter da widgeten bør tegnes på nytt (når hendelser er ferdige, og ved midnatt)
    static func refreshPoints(after now: Date, snap lastet: WidgetSnapshot?? = nil) -> [Date] {
        var points: [Date] = [now]
        if let snap = lastet ?? WidgetSnapshot.load() {
            let limit = now.addingTimeInterval(12 * 3600)
            for e in snap.events where !e.allDay {
                if e.end > now && e.end < limit { points.append(e.end) }
                if e.start > now && e.start < limit { points.append(e.start) }
            }
        }
        if let midnight = WidgetFormat.cal.date(byAdding: .day, value: 1, to: WidgetFormat.cal.startOfDay(for: now)) {
            points.append(midnight)
        }
        return Array(Set(points)).sorted().prefix(24).map { $0 }
    }
}

/// Hva som får plass i «Hendelsesliste»
enum Widgetliste {
    struct Del {
        let day: WidgetDay
        let items: [WidgetItem]
    }

    /// Fyller plassen ovenfra og teller det som ikke får plass. Målene er linjer på iPhone og punkter på Mac.
    /// `hode`: dagsoverskriften, `linje`: én linje tekst, `pris`: høyden på en hendelse.
    static func fyll(_ dager: [WidgetDay], plass: Int, hode: Int = 1, linje: Int = 1,
                     pris: (WidgetItem) -> Int) -> (days: [Del], hidden: Int) {
        var left = plass
        var result: [Del] = []
        var hidden = 0
        for day in dager {
            let headerCost = hode + (day.items.isEmpty ? linje : 0)
            // Er det ikke plass til dagen, stopper lista her – senere dager telles ikke med
            if left < headerCost + (day.items.isEmpty ? 0 : linje) { break }
            left -= headerCost
            var shown: [WidgetItem] = []
            for item in day.items {
                let cost = pris(item)
                if cost <= left {
                    shown.append(item)
                    left -= cost
                } else {
                    hidden += 1
                }
            }
            result.append(Del(day: day, items: shown))
        }
        if hidden > 0 && left < linje, var last = result.popLast() {
            // Gi plass til «… til»-linja
            if !last.items.isEmpty {
                hidden += 1
                last = Del(day: last.day, items: Array(last.items.dropLast()))
            }
            result.append(last)
        }
        return (result, hidden)
    }
}
