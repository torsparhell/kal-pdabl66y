// FELLES KALENDER (felles/Kalender, fra 3.12.2026): kompileres inn i Almanakk og Brev (iOS og Mac).
// Appens egne tilpasninger ligger i <app>/Services/KalenderApp.swift. Se felles/README.md.
import Foundation
import SwiftUI

/// Én Google-kalender (fra en Gmail-konto med Google-innlogging).
struct GCalendar: Identifiable, Hashable, Sendable {
    let accountID: UUID
    let calendarID: String
    var name: String
    var colorHex: String
    var writable: Bool
    var primary: Bool
    /// Tor eier kalenderen (accessRole owner) – ikke delt fra andre. Valgfri, så gamle hurtigbuffere kan leses.
    var eier: Bool? = nil

    /// En annens jobbkalender i foreningens domene (funksjonsadressene). Tor er administrator, så Google kaller ham eier av dem også
    /// (30.12.2026: vakta til en annen sto på veggen hans, og «(digitalt)» ble skrevet i titlene deres).
    static func erAnnens(_ id: String) -> Bool {
        let id = id.lowercased()
        return id.hasSuffix("@oslo.lokmann.no") && !id.contains("kasserer")
    }
    var erAnnens: Bool { Self.erAnnens(calendarID) }

    var id: String { accountID.uuidString + "|" + calendarID }
    var color: Color { Color(hex: colorHex) }
    /// Mørkere utgave av fargen, så tekst er lesbar på lys bakgrunn
    var textColor: Color { Color(hex: colorHex, factor: 0.62) }
    /// Lys pastell for tekst i mørk modus (godt lesbar oppå den mørke fargede bakgrunnen)
    var lightTextColor: Color { Color(hex: colorHex, mix: 0.6) }
    func text(for scheme: ColorScheme) -> Color { scheme == .dark ? lightTextColor : textColor }
}

/// Én hendelse i kalenderen.
struct CalEvent: Identifiable, Hashable, Sendable {
    let id: String
    let calendarKey: String
    /// Googles id for hendelsen (for endring og sletting)
    let eventID: String
    var title: String
    var start: Date
    var end: Date
    var allDay: Bool
    var location: String?
    var notes: String?
    /// Satt når hendelsen er én forekomst av en gjentakende serie
    var recurringEventID: String?
    var attendees: [Attendee] = []
    /// Varsel før hendelsen (0.9): nil = kalenderens standard, -1 = ingen, ellers minutter før
    var alertMinutes: Int? = nil
    /// Teams-, Meet-, Zoom- eller Webex-lenke for «Bli med» (0.9)
    var videoURL: URL? = nil
    /// Vedlegg fra Google Kalender (Disk-dokumenter, møtenotater, filer) – Tor 2.12.2026
    var vedlegg: [Vedlegg]? = nil
    /// Alle varslene hendelsen har hos Google (useDefault = false). `alertMinutes` viser bare det tidligste;
    /// lista gjør at en endring av noe annet ikke tar bort de andre varslene (feiljakt gk-felles-16).
    var paaminnelser: [Paaminnelse]? = nil

    var recurring: Bool { recurringEventID != nil }

    /// Tegnes som bånd over dagene: heldags, flerdags og hendelser med klokkeslett over midnatt, som nattevakter
    /// (Tor 1.12.2026). Slutter den nøyaktig ved midnatt, går den ikke over. Samme regel på iPhone og Mac.
    var erBaand: Bool {
        if allDay || end.timeIntervalSince(start) >= 20 * 3600 { return true }
        let siste = end.addingTimeInterval(-1)
        return siste > start && !CalendarMath.cal.isDate(start, inSameDayAs: siste)
    }

    /// Når forekomsten opprinnelig skulle vært etter regelen. Googles id slutter på den («…_20261222T090000Z»). Er
    /// forekomsten flyttet, må «denne og senere» kutte serien her, ellers ble den gamle stående (kontroll 22.12.2026).
    var opprinneligStart: Date {
        guard recurringEventID != nil, let i = eventID.lastIndex(of: "_") else { return start }
        let hale = String(eventID[eventID.index(after: i)...])
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        if hale.count == 8, hale.allSatisfy(\.isNumber) {
            f.timeZone = CalendarMath.cal.timeZone
            f.dateFormat = "yyyyMMdd"
            return f.date(from: hale) ?? start
        }
        guard hale.count == 16, hale.hasSuffix("Z") else { return start }
        f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = "yyyyMMdd'T'HHmmss'Z'"
        return f.date(from: hale) ?? start
    }

    /// Finner en videomøte-lenke i sted eller notater
    /// Bygges én gang – før ble mønsteret laget på nytt for hver hendelse ved henting og for hver rad som ble tegnet
    /// (ytelse 22.12.2026)
    private static let videoMønster = try? NSRegularExpression(
        pattern: #"https://[^\s<>"']*(teams\.microsoft\.com|teams\.live\.com|zoom\.us/|meet\.google\.com|webex\.com|whereby\.com)[^\s<>"']*"#,
        options: [.caseInsensitive])

    static func videoLenke(_ tekster: [String?]) -> URL? {
        guard let re = videoMønster else { return nil }
        for t in tekster.compactMap({ $0 }) {
            let ns = t as NSString
            for m in re.matches(in: t, range: NSRange(location: 0, length: ns.length)) {
                let tekst = ns.substring(with: m.range).trimmingCharacters(in: CharacterSet(charactersIn: ".,);"))
                // Bare ekte møteverter (feiljakt b16-06): ikke «evilzoom.us» eller «zoom.us/» i en sti
                if let url = URL(string: tekst), erMoteVert(url.host) { return url }
            }
        }
        return nil
    }

    private static func erMoteVert(_ host: String?) -> Bool {
        guard let h = host?.lowercased() else { return false }
        return ["teams.microsoft.com", "teams.live.com", "zoom.us", "meet.google.com", "webex.com", "whereby.com"]
            .contains { h == $0 || h.hasSuffix("." + $0) }
    }

    /// «15 min før», «1 time før» osv.
    static func varselTekst(_ m: Int?) -> String {
        switch m {
        case nil: return "Standard"
        case -1: return "Ingen"
        case 0: return "Når den starter"
        case let m? where m % 1440 == 0: return m == 1440 ? "1 dag før" : "\(m / 1440) dager før"
        case let m? where m % 60 == 0: return m == 60 ? "1 time før" : "\(m / 60) timer før"
        case let m?: return "\(m) min før"
        }
    }

    /// Bursdager: «bursdag» i tittelen eller beskrivelsen
    var isBirthday: Bool {
        title.localizedCaseInsensitiveContains("bursdag")
            || (notes?.localizedCaseInsensitiveContains("bursdag") ?? false)
    }

    /// «fra 23:55 fre. 27. nov. 2026 / til 08:00 lør. 28. nov. 2026» eller «hele dagen …»
    var whenText: String {
        if allDay {
            let f = KalFmt.nb("EEEE d. MMMM yyyy")
            let last = CalendarMath.add(.day, -1, to: end)
            if CalendarMath.cal.isDate(last, inSameDayAs: start) || last < start {
                return "Hele dagen, " + f.string(from: start)
            }
            return "Hele dagen\nfra " + f.string(from: start) + "\ntil " + f.string(from: last)
        }
        let f = KalFmt.nb("HH:mm EEE d. MMM yyyy")
        return "fra " + f.string(from: start) + "\ntil " + f.string(from: end)
    }
}


/// Gjenbrukte datoformater (Tor 4.12.2026: hakking). Å lage en DateFormatter er dyrt, og
/// tekstene under regnes ut for hver hendelse hver gang en visning tegnes på nytt.
enum KalFmt {
    private static var cache: [String: DateFormatter] = [:]
    private static let laas = NSLock()
    /// Norsk formatter for `mønster` (lages én gang, deles etterpå)
    static func nb(_ mønster: String) -> DateFormatter {
        laas.lock(); defer { laas.unlock() }
        if let f = cache[mønster] { return f }
        let f = DateFormatter()
        f.locale = Locale(identifier: "nb_NO")
        f.dateFormat = mønster
        cache[mønster] = f
        return f
    }

    /// Tidsteksten slik den gjelder på dagen `dag`: begynte hendelsen dagen før, «til 10:00» eller «hele dagen»
    static func tid(_ e: CalEvent, paa dag: Date) -> String {
        if !e.allDay, e.start < CalendarMath.cal.startOfDay(for: dag) { return Listelogikk.tid(e, paa: dag) }
        return tid(e)
    }

    /// Tidsteksten for en hendelse i lister: «Hele dagen», «Hele dagen, til 9. des», «10:00–11:00»
    /// eller «22:00 – 7. des 06:00» over midnatt (samme som søket, gjennomgang 7.12.2026)
    static func tid(_ e: CalEvent) -> String {
        if e.allDay {
            let last = CalendarMath.add(.day, -1, to: e.end)
            guard last > e.start, !CalendarMath.cal.isDate(last, inSameDayAs: e.start) else { return "Hele dagen" }
            return "Hele dagen, til \(nb("d. MMM").string(from: last))"
        }
        let f = nb("HH:mm")
        if CalendarMath.cal.isDate(e.start, inSameDayAs: e.end) {
            return "\(f.string(from: e.start))–\(f.string(from: e.end))"
        }
        return "\(f.string(from: e.start)) – \(nb("d. MMM HH:mm").string(from: e.end))"
    }
}

extension Binding where Value == String {
    /// Notatfeltet viser lesbar tekst. Er den ikke endret, lagres originalen (med HTML og lenker) urørt.
    func somNotat(apnet original: String) -> Binding<String> {
        let vist = Notattekst.redigerbar(original)
        return Binding(get: { wrappedValue == original ? vist : wrappedValue },
                       set: { wrappedValue = $0 == vist ? original : $0 })
    }
}

/// Værsymbol. I lys modus er skyen i `.multicolor` hvit på hvit og borte (25.12.2026): der får skyen grå farge.
struct VaerIkon: View {
    let navn: String
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        if scheme == .dark || !navn.hasPrefix("cloud") {
            Image(systemName: navn).symbolRenderingMode(.multicolor)
        } else {
            let varm = navn.contains("sun") || navn.contains("moon") || navn.contains("bolt")
            Image(systemName: navn)
                .symbolRenderingMode(.palette)
                .foregroundStyle(Color.gray, varm ? Color.orange : (navn.contains("fog") ? Color.gray : Color.blue), Color.blue)
        }
    }
}

/// En hendelse som skal opprettes (fra «+» eller fra et forslag i en e-post).
// Lagres på telefonen (CalendarStore-hurtigbufferen), så kalenderen vises uten nett
extension GCalendar: Codable {}
extension CalEvent: Codable {}

/// Ett varsel hos Google («reminders.overrides»): popup eller e-post, minutter før
struct Paaminnelse: Codable, Hashable, Sendable {
    var metode: String
    var minutter: Int
}

struct EventDraft: Identifiable {
    let id = UUID()
    var title = ""
    var start: Date
    var end: Date
    var allDay = false
    var location = ""
    var notes = ""
    /// E-posten forslaget kom fra (forslaget fjernes når hendelsen er lagret)
    var sourceItemID: String?
    /// Hendelsen som endres (nil = ny hendelse)
    var existing: CalEvent?
    var recurrence: RecurrenceRule?
    var attendees: [Attendee] = []
    var alertMinutes: Int? = nil
    /// nil = vedleggene røres ikke ved lagring
    var vedlegg: [Vedlegg]? = nil
    /// Gjentakelsen for serien er hentet fra Google. Bare da betyr `recurrence == nil` «Gjentas: Aldri»; ellers
    /// (ikke hentet, eller hentingen feilet) beholdes seriens regel (feiljakt gk-felles-14).
    var gjentakelseHentet = false

    static func editing(_ e: CalEvent, recurrence: RecurrenceRule? = nil) -> EventDraft {
        // Heldags-hendelser lagres med slutt dagen etter; vis siste dag i skjemaet
        let end = e.allDay ? max(e.start, CalendarMath.add(.day, -1, to: e.end)) : e.end
        var d = EventDraft(title: e.title, start: e.start, end: end, allDay: e.allDay,
                          location: e.location ?? "", notes: e.notes ?? "", existing: e,
                          recurrence: recurrence, attendees: e.attendees, alertMinutes: e.alertMinutes)
        d.vedlegg = e.vedlegg
        d.gjentakelseHentet = recurrence != nil
        return d
    }

    static func at(_ day: Date) -> EventDraft {
        let start = CalendarMath.cal.date(bySettingHour: 9, minute: 0, second: 0, of: day) ?? day
        return EventDraft(start: start, end: start.addingTimeInterval(3600))
    }
}

/// En deltaker i et møte.
struct Attendee: Codable, Hashable, Identifiable, Sendable {
    var email: String
    var name: String?
    var status: String?
    var organizer = false
    var isSelf = false

    var id: String { email.lowercased() }
    var displayName: String { (name?.isEmpty == false ? name : nil) ?? email }

    var statusText: String {
        switch status {
        case "accepted": return "Kommer"
        case "declined": return "Kommer ikke"
        case "tentative": return "Kanskje"
        default: return "Ikke svart"
        }
    }

    /// Adressen slik den skal lagres, eller nil når den ikke er hel («ola», «ola@nlf»)
    static func helAdresse(_ skrevet: String) -> String? {
        let a = skrevet.trimmingCharacters(in: CharacterSet(charactersIn: " <>,;\n\t"))
        return a.range(of: #"^[^\s@<>,;]+@[^\s@<>,;.]+(\.[^\s@<>,;.]+)*\.[^\s@<>,;.]{2,}$"#, options: .regularExpression) == nil ? nil : a
    }
    /// Vises under feltet når adressen ikke er hel
    static func ugyldigTekst(_ skrevet: String) -> String {
        "«\(skrevet.trimmingCharacters(in: .whitespaces))» er ikke en hel e-postadresse. Rett den eller tøm feltet."
    }
}

/// En pakke med kalendere som vises sammen (f.eks. «Bare privat»).
struct CalendarSet: Codable, Identifiable, Hashable, Sendable {
    var id = UUID()
    var name: String
    var calendarKeys: [String]
    /// Egen knapp i søylen/verktøylinja for hurtigbytte (SF Symbol uten «.fill»; nil = ingen knapp).
    /// Bare Almanakk viser knappene (KalenderApp.hurtigknapper) – Tor 6.12.2026.
    var ikon: String? = nil

    /// Ikonene Tor kan velge mellom. Alle har en «.fill»-utgave, som brukes når settet vises.
    static let ikoner: [(navn: String, symbol: String)] = [
        ("Tog", "tram"), ("Person", "person"), ("Koffert", "briefcase"), ("Hus", "house"),
        ("Hjerte", "heart"), ("Stjerne", "star"), ("To personer", "person.2"), ("Bygning", "building.2"),
        ("Skole", "graduationcap"), ("Flagg", "flag"), ("Sol", "sun.max"), ("Blad", "leaf")
    ]

    /// Symbolet for knappen: fylt når settet vises (som filterknappene i Apples apper)
    static func symbol(_ ikon: String, aktiv: Bool) -> String { aktiv ? ikon + ".fill" : ikon }

    /// Nytt sett fra «Alle kalendere» når en kalender slås av: «Mitt kalendersett», eller «Mitt kalendersett 2» osv.
    /// når navnet er tatt. Et sett som finnes fra før, overskrives aldri (gjennomgang 7.12.2026).
    static func mitt(alleUnntatt keys: [String], blant sett: [CalendarSet]) -> CalendarSet {
        let navn = Set(sett.map(\.name))
        var kandidat = "Mitt kalendersett"
        var n = 2
        while navn.contains(kandidat) { kandidat = "Mitt kalendersett \(n)"; n += 1 }
        return CalendarSet(name: kandidat, calendarKeys: keys)
    }
}

enum RecurrenceFrequency: String, CaseIterable, Codable, Identifiable, Sendable {
    case daily = "DAILY", weekly = "WEEKLY", monthly = "MONTHLY", yearly = "YEARLY"
    var id: String { rawValue }
    var unit: String {
        switch self {
        case .daily: return "dag"
        case .weekly: return "uke"
        case .monthly: return "måned"
        case .yearly: return "år"
        }
    }
    var title: String {
        switch self {
        case .daily: return "Dager"
        case .weekly: return "Uker"
        case .monthly: return "Måneder"
        case .yearly: return "År"
        }
    }
}

/// Gjentakelse etter iCalendar-standarden (RRULE), slik Google bruker den.
struct RecurrenceRule: Codable, Hashable, Sendable {
    var frequency: RecurrenceFrequency
    var interval = 1
    var until: Date?
    var count: Int?
    var byDay: [String] = []
    /// Andre deler av regelen (f.eks. BYMONTHDAY) som beholdes uendret
    var extra: [String: String] = [:]
    /// Første dag i uka i regelen. Avgjør hvilke uker «annenhver uke» treffer når den ikke er mandag – falt før bort
    /// når serien ble lagret (kontroll 22.12.2026). Valgfri: eldre køfiler leses fortsatt.
    var ukestart: String?

    init(frequency: RecurrenceFrequency, interval: Int = 1) {
        self.frequency = frequency
        self.interval = interval
    }

    init?(rrule: String) {
        var text = rrule.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.uppercased().hasPrefix("RRULE:") { text = String(text.dropFirst(6)) }
        var parts: [String: String] = [:]
        for part in text.split(separator: ";") {
            let kv = part.split(separator: "=", maxSplits: 1).map(String.init)
            if kv.count == 2 { parts[kv[0].uppercased()] = kv[1] }
        }
        guard let f = parts.removeValue(forKey: "FREQ"), let freq = RecurrenceFrequency(rawValue: f.uppercased()) else { return nil }
        frequency = freq
        interval = Int(parts.removeValue(forKey: "INTERVAL") ?? "") ?? 1
        count = Int(parts.removeValue(forKey: "COUNT") ?? "")
        if let u = parts.removeValue(forKey: "UNTIL") { until = Self.parseUntil(u) }
        if let d = parts.removeValue(forKey: "BYDAY") { byDay = d.split(separator: ",").map(String.init) }
        ukestart = parts.removeValue(forKey: "WKST")
        extra = parts
    }

    func rrule(allDay: Bool) -> String {
        var parts = ["FREQ=\(frequency.rawValue)"]
        if interval > 1 { parts.append("INTERVAL=\(interval)") }
        if !byDay.isEmpty { parts.append("BYDAY=" + byDay.joined(separator: ",")) }
        for (k, v) in extra.sorted(by: { $0.key < $1.key }) { parts.append("\(k)=\(v)") }
        if let ukestart { parts.append("WKST=\(ukestart)") }
        if let until {
            parts.append("UNTIL=" + (allDay ? Self.dateFormat.string(from: until) : Self.utcFormat.string(from: until)))
        } else if let count {
            parts.append("COUNT=\(count)")
        }
        return "RRULE:" + parts.joined(separator: ";")
    }

    /// Regelen når serien flyttes til en annen dag. Ukedagen (BYDAY) og datoen (BYMONTHDAY) i regelen må flyttes med:
    /// ellers ble «hver mandag» flyttet til tirsdag til én hendelse på tirsdag og resten fortsatt på mandager
    /// (kontroll 22.12.2026).
    func flyttet(fra: Date, til: Date) -> RecurrenceRule {
        let cal = CalendarMath.cal
        let koder = ["SU", "MO", "TU", "WE", "TH", "FR", "SA"]
        var r = self
        let skift = (cal.component(.weekday, from: til) - cal.component(.weekday, from: fra) + 7) % 7
        switch frequency {
        case .weekly where skift != 0:
            r.byDay = byDay.map { d in koder.firstIndex(of: d.uppercased()).map { koder[($0 + skift) % 7] } ?? d }
        case .monthly where !cal.isDate(fra, inSameDayAs: til):
            // «Andre tirsdag» (2TU) eller «siste fredag» (-1FR)
            if byDay.count == 1, let d = byDay.first, d.count > 2 {
                let dag = cal.component(.day, from: til)
                let iMaaneden = cal.range(of: .day, in: .month, for: til)?.count ?? 31
                let nr = (d.hasPrefix("-1") && dag > iMaaneden - 7) || dag > 28 ? -1 : (dag - 1) / 7 + 1
                r.byDay = ["\(nr)" + koder[cal.component(.weekday, from: til) - 1]]
            }
            if extra["BYMONTHDAY"] == String(cal.component(.day, from: fra)) {
                r.extra["BYMONTHDAY"] = String(cal.component(.day, from: til))
            }
        default: break
        }
        return r
    }

    /// «Hver 6. uke til 27. nov. 2026»
    var description: String {
        var text: String
        switch interval {
        case 1: text = "Hver \(frequency.unit)"
        case 2: text = "Annenhver \(frequency.unit)"
        default: text = "Hver \(interval). \(frequency.unit)"
        }
        if frequency == .yearly && interval == 1 { text = "Hvert år" }
        if frequency == .weekly, !byDay.isEmpty {
            let names = ["MO": "man", "TU": "tir", "WE": "ons", "TH": "tor", "FR": "fre", "SA": "lør", "SU": "søn"]
            text += " (" + byDay.compactMap { names[String($0.suffix(2))] }.joined(separator: ", ") + ")"
        }
        if let until {
            text += " til " + KalFmt.nb("d. MMM yyyy").string(from: until)
        } else if let count {
            text += ", \(count) ganger"
        }
        return text
    }

    private static let utcFormat: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = "yyyyMMdd'T'HHmmss'Z'"
        return f
    }()

    private static let dateFormat: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = .current
        f.dateFormat = "yyyyMMdd"
        return f
    }()

    private static func parseUntil(_ s: String) -> Date? {
        if s.count <= 8 { return dateFormat.date(from: s) }
        if s.hasSuffix("Z") { return utcFormat.date(from: s) }
        return lokalFormat.date(from: s)
    }

    private static let lokalFormat: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = .current
        f.dateFormat = "yyyyMMdd'T'HHmmss"
        return f
    }()
}

/// En hendelse Brev har funnet i en e-post.
struct EventSuggestion: Codable, Hashable, Sendable {
    var title: String
    var start: Date
    var end: Date
    var allDay: Bool
    var location: String
    /// Står alt i kalenderen under dette navnet (Claude fant det, f.eks. «SV FSmøte» for «Fylkesstyremøte»)
    var iKalenderen: String? = nil
    /// Ukedagen i e-posten stemmer ikke med datoen («onsdag 9. desember 2027» er en torsdag) – Tor velger dagen (7.12.2026)
    var datoavvik: Datosjekk.Avvik? = nil
    /// Datosjekken er kjørt (gamle forslag i hurtigbufferen sjekkes når e-posten åpnes)
    var datoSjekket: Bool? = nil

    /// Flytter forslaget til en annen dag, med samme klokkeslett og varighet
    func flyttet(til dag: Date) -> EventSuggestion {
        let cal = CalendarMath.cal
        var s = self
        let fra = cal.startOfDay(for: start)
        let dager = cal.dateComponents([.day], from: fra, to: cal.startOfDay(for: dag)).day ?? 0
        s.start = cal.date(byAdding: .day, value: dager, to: start) ?? start
        s.end = cal.date(byAdding: .day, value: dager, to: end) ?? end
        s.datoavvik = nil
        s.iKalenderen = nil
        return s
    }

    var whenText: String {
        KalFmt.nb(allDay ? "EEEE d. MMMM" : "EEEE d. MMMM 'kl.' HH:mm").string(from: start).capitalizedFirst
    }

    func draft(from itemID: String, subject: String, sender: String) -> EventDraft {
        EventDraft(title: title, start: start, end: end, allDay: allDay, location: location,
                   notes: "Fra e-post: «\(subject)» – \(sender)", sourceItemID: itemID)
    }
}

enum CalendarMath {
    static let cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.locale = Locale(identifier: "nb_NO")
        c.firstWeekday = 2
        c.minimumDaysInFirstWeek = 4
        c.timeZone = .current
        return c
    }()

    static func startOfMonth(_ d: Date) -> Date {
        cal.date(from: cal.dateComponents([.year, .month], from: d)) ?? d
    }

    static func monday(of d: Date) -> Date {
        cal.dateInterval(of: .weekOfYear, for: d)?.start ?? cal.startOfDay(for: d)
    }

    static func add(_ component: Calendar.Component, _ n: Int, to d: Date) -> Date {
        cal.date(byAdding: component, value: n, to: d) ?? d
    }

    static func monthKey(_ d: Date) -> String {
        let c = cal.dateComponents([.year, .month], from: d)
        return String(format: "%04d-%02d", c.year ?? 0, c.month ?? 0)
    }

    static func weekNumber(_ d: Date) -> Int { cal.component(.weekOfYear, from: d) }

    /// Klokkeslettet som timer etter midnatt (0–24), slik det står på urskiven. Timelinjene tegnes med 24 like timer,
    /// så døgnene klokka stilles (23 eller 25 timer) må regnes etter klokka, ikke sekunder siden midnatt
    /// (feiljakt gk-felles-17). Før dagStart gir 0, fra dagen etter gir 24.
    static func klokketimer(_ d: Date, dagStart: Date) -> Double {
        if d <= dagStart { return 0 }
        if d >= add(.day, 1, to: dagStart) { return 24 }
        let c = cal.dateComponents([.hour, .minute, .second], from: d)
        return Double(c.hour ?? 0) + Double(c.minute ?? 0) / 60 + Double(c.second ?? 0) / 3600
    }

    /// Tidspunktet på dagen med dette klokkeslettet (minutter etter midnatt etter urskiven, ikke sekunder)
    static func klokkeslett(_ minutter: Int, på dagStart: Date) -> Date {
        let m = min(max(0, minutter), 24 * 60 - 1)
        return cal.date(bySettingHour: m / 60, minute: m % 60, second: 0, of: dagStart)
            ?? dagStart.addingTimeInterval(TimeInterval(m * 60))
    }
    static func day(_ d: Date) -> Int { cal.component(.day, from: d) }
    static func sameMonth(_ a: Date, _ b: Date) -> Bool { cal.isDate(a, equalTo: b, toGranularity: .month) }
}

extension String {
    var capitalizedFirst: String { String(self.prefix(1)).uppercased() + String(self.dropFirst()) }
}

extension Color {
    /// «#4285F4» → farge. factor < 1 gjør fargen mørkere, mix > 0 blander inn hvitt.
    init(hex: String, factor: Double = 1, mix: Double = 0) {
        var s = hex.trimmingCharacters(in: CharacterSet(charactersIn: "# "))
        if s.count == 3 { s = s.map { "\($0)\($0)" }.joined() }
        let v = UInt64(s, radix: 16) ?? 0x4285F4
        func c(_ x: UInt64) -> Double {
            let base = Double(x & 0xff) / 255 * factor
            return base + (1 - base) * mix
        }
        self.init(red: c(v >> 16), green: c(v >> 8), blue: c(v))
    }
}

/// Et vedlegg på en hendelse (Google Kalender: «attachments»)
struct Vedlegg: Codable, Hashable, Identifiable, Sendable {
    var tittel: String
    var url: URL
    var mimeType: String?
    var ikon: URL?
    var fileId: String?

    var id: String { url.absoluteString }

    /// SF Symbol ut fra filtypen
    var symbol: String {
        let m = mimeType ?? ""
        if m.contains("document") || m.contains("word") || m.hasPrefix("text/") { return "doc.text" }
        if m.contains("spreadsheet") || m.contains("excel") { return "tablecells" }
        if m.contains("presentation") || m.contains("powerpoint") { return "rectangle.on.rectangle" }
        if m.contains("pdf") { return "doc.richtext" }
        if m.hasPrefix("image/") { return "photo" }
        if m.hasPrefix("video/") { return "film" }
        if m.hasPrefix("audio/") { return "waveform" }
        return "paperclip"
    }
}

extension EventDraft {
    /// Tidene når «Hele dagen» slås av (som i Apples Kalender): 09:00 første dag. Én dag gir 09:00–10:00;
    /// flerdags beholder siste dag og slutter 17:00 der, så den ikke krymper til én time (Tor 13.12.2026).
    /// nil når starten alt har et klokkeslett.
    func tiderUtenHeleDagen() -> (start: Date, slutt: Date)? {
        let cal = CalendarMath.cal
        let dag = cal.startOfDay(for: start)
        guard start == dag else { return nil }
        let nyStart = cal.date(bySettingHour: 9, minute: 0, second: 0, of: dag) ?? dag
        let sisteDag = cal.startOfDay(for: end)
        if sisteDag > dag {
            return (nyStart, cal.date(bySettingHour: 17, minute: 0, second: 0, of: sisteDag) ?? end)
        }
        return (nyStart, nyStart.addingTimeInterval(3600))
    }
}
