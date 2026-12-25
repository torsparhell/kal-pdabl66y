import SwiftUI

// FELLES KALENDERSKJERMER FOR MAC (felles/KalenderSkjermerMac, 3.12.2026): brukes av Almanakk for Mac og Brev for Mac.
// Tilstanden for kalendervinduet (MacUI) og flytting ved dra og slipp.

/// Visningene i hovedvinduet
enum Visning: String, CaseIterable, Identifiable {
    case dag, uke, maaned
    /// Dagene nedover (Tor 22.12.2026). Bare i Almanakk; kalendervinduet i Brev har `iBrev`.
    case liste
    static let iBrev: [Visning] = [.dag, .uke, .maaned]
    var id: String { rawValue }
    var tittel: String {
        switch self {
        case .dag: return "Dag"
        case .uke: return "Uke"
        case .maaned: return "Måned"
        case .liste: return "Liste"
        }
    }
}

/// En hendelse som er dratt til en ny dag eller tid og venter på svar (deltakere)
struct Flytting: Identifiable {
    let id = UUID()
    let event: CalEvent
    let start: Date
    let end: Date
}

/// Tilstanden i hovedvinduet (delt med menylinja, så hurtigtastene virker)
@MainActor
final class MacUI: ObservableObject {
    static let shared = MacUI()

    @Published var visning: Visning {
        didSet {
            UserDefaults.standard.set(visning.rawValue, forKey: "almanakk.mac.visning")
            valgtForslag = nil
        }
    }
    /// Møteforslaget som vises i midten (nil = kalenderen)
    @Published var valgtForslag: UUID?
    @Published var nyttForslag = false
    /// Dagen som er valgt (styrer hvilken uke/måned som vises og dagslista i panelet)
    @Published var dato = CalendarMath.cal.startOfDay(for: Date())
    /// Telles opp når han ber om å gå til en dag («I dag», pilene, widgeten). Lista ruller dit også når dagen er den samme.
    @Published private(set) var hopp = 0
    @Published var valgtHendelse: String?
    /// Måneden som fyller mest av månedsvisningen mens du ruller (tittelen følger den)
    @Published var synligMåned: Date?
    @Published var skjema: EventDraft?
    /// Hendelsen som dupliseres til andre dager (arket med kalenderen)
    @Published var dupliser: CalEvent?
    /// Kalenderen skjemaet skal starte med (fra «/jobb» i hurtigvinduet)
    @Published var skjemaKalender: String?
    @Published var hurtig = false
    @Published var søk = ""
    @Published var søkAktiv = false
    @Published var visPanel = true
    @Published var slettValgt = false
    @Published var flytting: Flytting?
    /// Innloggingsark for synk (vises ved oppstart når innloggingen mangler, og fra linja nederst i sidemenyen)
    @Published var visSynkInnlogging = false

    private init() {
        visning = Visning(rawValue: UserDefaults.standard.string(forKey: "almanakk.mac.visning") ?? "") ?? .maaned
    }

    func iDag() { gaaTil(Date()) }

    func gaaTil(_ dag: Date) {
        dato = CalendarMath.cal.startOfDay(for: dag)
        valgtForslag = nil
        hopp += 1
    }

    func bla(_ retning: Int) {
        valgtForslag = nil
        defer { hopp += 1 }
        switch visning {
        case .dag: dato = CalendarMath.add(.day, retning, to: dato)
        case .uke: dato = CalendarMath.add(.day, 7 * retning, to: dato)
        case .maaned:
            // Har du rullet til en annen måned, blar pilene fra den du ser
            if let s = synligMåned, !CalendarMath.sameMonth(s, dato) {
                dato = CalendarMath.add(.month, retning, to: s)
            } else {
                dato = CalendarMath.add(.month, retning, to: dato)
            }
        case .liste:
            // Tittelen viser måneden øverst i lista: pilene går til den første i måneden før eller etter
            dato = CalendarMath.startOfMonth(CalendarMath.add(.month, retning, to: CalendarMath.startOfMonth(synligMåned ?? dato)))
        }
    }

    func velg(_ e: CalEvent) {
        valgtHendelse = e.id
        visPanel = true
    }

    /// Dobbeltklikk eller «Rediger»: skjemaet, men bare for hendelser Tor kan endre. Ellers vises kortet (feiljakt 25.12.2026)
    func rediger(_ e: CalEvent, calendar: CalendarStore) {
        if calendar.kanEndres(e) { skjema = EventDraft.editing(e) } else { velg(e) }
    }

    func nyHendelse(_ dag: Date? = nil, time: Int? = nil) {
        let d = dag ?? dato
        if let time {
            let start = CalendarMath.cal.date(bySettingHour: time, minute: 0, second: 0, of: d) ?? d
            skjema = EventDraft(start: start, end: start.addingTimeInterval(3600))
        } else {
            skjema = EventDraft.at(d)
        }
    }

    var tittel: String {
        // Delte formattere (KalFmt) – å lage en DateFormatter for hver tegning er dyrt
        switch visning {
        case .dag:
            return KalFmt.nb("EEEE d. MMMM yyyy").string(from: dato).capitalizedFirst
        case .uke:
            let man = CalendarMath.monday(of: dato)
            let søn = CalendarMath.add(.day, 6, to: man)
            let måned = CalendarMath.sameMonth(man, søn)
                ? KalFmt.nb("MMMM yyyy").string(from: man)
                : KalFmt.nb("MMM").string(from: man) + "–" + KalFmt.nb("MMM yyyy").string(from: søn)
            return "Uke \(CalendarMath.weekNumber(dato)) · " + måned
        case .maaned, .liste:
            return KalFmt.nb("LLLL yyyy").string(from: synligMåned ?? dato).capitalizedFirst
        }
    }
}

/// Flytte en hendelse som er dratt til en annen dag eller tid
enum MacFlytt {
    /// Spør først når hendelsen har deltakere. Gjentakende: bare denne forekomsten.
    @MainActor
    static func start(_ e: CalEvent, til start: Date, calendar: CalendarStore) {
        // Dra og slipp skal ikke flytte en kollegas vakt (feiljakt 25.12.2026)
        guard calendar.kanEndres(e) else { MacUI.shared.velg(e); return }
        let slutt: Date
        if e.allDay {
            // Heldags regnes i dager, ikke sekunder, så overgangen til vintertid (25 timer) ikke kutter en dag
            let dager = CalendarMath.cal.dateComponents([.day], from: CalendarMath.cal.startOfDay(for: e.start),
                                                        to: CalendarMath.cal.startOfDay(for: e.end)).day ?? 1
            slutt = CalendarMath.add(.day, max(1, dager), to: CalendarMath.cal.startOfDay(for: start))
        } else {
            slutt = start.addingTimeInterval(e.end.timeIntervalSince(e.start))
        }
        guard abs(start.timeIntervalSince(e.start)) >= 60 else { return }
        if e.attendees.contains(where: { !$0.isSelf }) {
            MacUI.shared.flytting = Flytting(event: e, start: start, end: slutt)
        } else {
            utfør(e, start: start, end: slutt, send: false, calendar: calendar)
        }
    }

    @MainActor
    static func utfør(_ e: CalEvent, start: Date, end: Date, send: Bool, calendar: CalendarStore) {
        // Heldags: skjemaet bruker siste dag, ikke dagen etter.
        // Flyttes med en gang og sendes i bakgrunnen, som skjemaet (gjennomgang 21.12.2026: hendelsen stod på
        // gammel plass til Google svarte). Avviser Google, kommer feilbanneret med «Prøv igjen».
        calendar.flytt(e, start: start, slutt: e.allDay ? max(start, CalendarMath.add(.day, -1, to: end)) : end, send: send)
    }
}

