import Foundation
import EventKit
import CoreLocation

/// Synk med Påminnelser (endret av Tor 3.12.2026 – ikke dobbel liste, ikke flere varsler):
/// - Bare oppgaver med sted (f.eks. «når jeg kommer til butikken») ligger i Påminnelser, uten dato,
///   så det eneste varselet er stedsvarselet. Alle andre oppgaver holdes utenfor Påminnelser.
/// - Det du sier til Siri («minn meg på at jeg har tatt oppvasken»), blir hentet inn som oppgave
///   (krysset av hvis det er gjort) og forsvinner så fra Påminnelser. Har påminnelsen et sted, beholdes den.
/// - Krysser du av en påminnelse (også på klokka eller med Siri), blir oppgaven gjort i databasen.
/// - En ny påminnelse du lager i listen, blir en ny oppgave som Claude sorterer (needs_triage).
/// - Utsetter eller stryker du en oppgave, forsvinner påminnelsen.
/// - Unntak (Tor 15.12.2026): noen få utvalgte påminnelser i hans egne lister er koblet begge veier til én
///   oppgave hver via tabellen paaminnelse_kobling – se `koblinger`.
@MainActor
final class RemindersSync {
    static let shared = RemindersSync()
    let ek = EKEventStore()
    private var running = false
    static let listName = "Gjøreliste"

    private func calendar() -> EKCalendar? {
        if let c = ek.calendars(for: .reminder).first(where: { $0.title == Self.listName }) { return c }
        let c = EKCalendar(for: .reminder, eventStore: ek)
        c.title = Self.listName
        guard let source = ek.defaultCalendarForNewReminders()?.source
                ?? ek.sources.first(where: { $0.sourceType == .local }) else { return nil }
        c.source = source
        do { try ek.saveCalendar(c, commit: true); return c } catch { return nil }
    }

    private func fetch(_ cal: EKCalendar) async -> [EKReminder] {
        let pred = ek.predicateForReminders(in: [cal])
        return await withCheckedContinuation { cont in
            ek.fetchReminders(matching: pred) { cont.resume(returning: $0 ?? []) }
        }
    }

    private func access() async -> Bool {
        switch EKEventStore.authorizationStatus(for: .reminder) {
        case .fullAccess: return true
        case .notDetermined: return (try? await ek.requestFullAccessToReminders()) ?? false
        default: return false
        }
    }

    private func fill(_ r: EKReminder, from t: TaskRow, _ s: Store, isNew: Bool) -> Bool {
        var changed = false
        if r.title != t.t { r.title = t.t; changed = true }
        // Ingen dato i Påminnelser (Tor 3.12.2026): en dato gir et ekstra varsel. Stedsvarselet er nok.
        if r.dueDateComponents != nil { r.dueDateComponents = nil; changed = true }
        if isNew, let w = t.w, !w.isEmpty { r.notes = w; changed = true }
        let prio = t.star == 1 ? 1 : (t.i == 2 ? 5 : 0)   // 1 = høy, 5 = middels
        if r.priority != prio { r.priority = prio; changed = true }
        if stedAlarm(r, t.sted) { changed = true }
        return changed
    }

    /// Steds-påminnelse (Tor 1.12.2026): har oppgaven et sted, får påminnelsen et varsel når Tor kommer fram
    /// (geofence i Påminnelser, som «Når jeg kommer fram» i Apples app). Fjernes når stedet tas bort.
    private func stedAlarm(_ r: EKReminder, _ sted: Sted?) -> Bool {
        let lok = (r.alarms ?? []).filter { $0.structuredLocation != nil }
        guard let st = sted else {
            lok.forEach { r.removeAlarm($0) }
            return !lok.isEmpty
        }
        let radius = st.radius ?? 150
        let finnes = lok.count == 1 && lok.contains { a in
            guard let s = a.structuredLocation, let g = s.geoLocation else { return false }
            return a.proximity == .enter && abs(s.radius - radius) < 1
                && abs(g.coordinate.latitude - st.lat) < 0.00005 && abs(g.coordinate.longitude - st.lon) < 0.00005
        }
        if finnes { return false }
        lok.forEach { r.removeAlarm($0) }
        let sl = EKStructuredLocation(title: st.navn ?? "Hjemme")
        sl.geoLocation = CLLocation(latitude: st.lat, longitude: st.lon)
        sl.radius = radius
        let a = EKAlarm()
        a.structuredLocation = sl
        a.proximity = .enter
        r.addAlarm(a)
        return true
    }

    /// Stedet fra et stedsvarsel på påminnelsen (f.eks. laget med Siri: «når jeg kommer til butikken»).
    private func sted(_ r: EKReminder) -> Sted? {
        guard let a = (r.alarms ?? []).first(where: { $0.structuredLocation?.geoLocation != nil }),
              let sl = a.structuredLocation, let g = sl.geoLocation else { return nil }
        return Sted(navn: sl.title, lat: g.coordinate.latitude, lon: g.coordinate.longitude,
                    radius: sl.radius > 0 ? sl.radius : nil)
    }

    /// Den eksterne id-en overlever iCloud-synk bedre enn den interne.
    private func rid(_ r: EKReminder) -> String { r.calendarItemExternalIdentifier ?? r.calendarItemIdentifier }
    private func norm(_ s: String?) -> String { (s ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }

    func run(store s: Store) async {
        guard !running, s.syncReminders, s.loggedIn else { return }
        running = true
        defer { running = false }
        guard await access(), let cal = calendar() else { return }

        let reminders = await fetch(cal)
        var byId: [String: EKReminder] = [:]
        for r in reminders {
            byId[r.calendarItemIdentifier] = r
            if let ext = r.calendarItemExternalIdentifier { byId[ext] = r }
        }
        // Bare oppgaver med sted ligger i Påminnelser (Tor 3.12.2026). Toppen av lista synkes ikke lenger.
        let top = s.tasks.filter { $0.sted != nil && $0.done != true && $0.dropped != true && !s.isHist($0) }
        let topIds = Set(top.map(\.id))
        var linked = Set<String>()

        // 1. Oppgaver som allerede har en påminnelse
        for t in s.tasks {
            guard let rid = t.reminder_id else { continue }
            guard let r = byId[rid] else {
                // Påminnelsen er borte. Trengs den, lages den på nytt i steg 3.
                if !topIds.contains(t.id) { await s.setReminderId(t.id, nil) }
                continue
            }
            if linked.contains(r.calendarItemIdentifier) {
                // To oppgaver peker på samme påminnelse – slipp den andre
                await s.setReminderId(t.id, nil)
                continue
            }
            linked.insert(r.calendarItemIdentifier)
            let finished = t.done == true || t.dropped == true
            if r.isCompleted {
                if !finished && !s.isHist(t) {
                    await s.complete(t, fromReminders: true)
                    // Gjentakende oppgaver blir aldri «ferdige»: åpne påminnelsen igjen, ellers ble oppgaven
                    // krysset av på nytt ved hver synk (poeng og logg vokste)
                    if t.e != nil { r.isCompleted = false; try? ek.save(r, commit: false) }
                }
                continue
            }
            if finished {
                r.isCompleted = true
                try? ek.save(r, commit: false)
                continue
            }
            if !topIds.contains(t.id) {
                try? ek.remove(r, commit: false)
                await s.setReminderId(t.id, nil)
                continue
            }
            if fill(r, from: t, s, isNew: false) { try? ek.save(r, commit: false) }
        }

        // 2. Påminnelser uten kobling: finnes en ÅPEN oppgave med samme tittel, kobles de sammen.
        //    En gjort eller strøket oppgave med samme tittel teller ikke – «minn meg på å ta ut søpla» igjen
        //    skal bli en ny oppgave, ikke krysses av (feiljakt gj-b18-04). Bare helt nye påminnelser blir nye oppgaver.
        for r in reminders where !r.isCompleted && !linked.contains(r.calendarItemIdentifier) {
            let title = norm(r.title)
            if let match = s.tasks.first(where: { norm($0.t) == title && $0.done != true && $0.dropped != true && !s.isHist($0) }) {
                if let other = match.reminder_id, let o = byId[other], o.calendarItemIdentifier != r.calendarItemIdentifier {
                    try? ek.remove(r, commit: false)          // en ekstra kopi av samme oppgave
                } else if topIds.contains(match.id) {
                    linked.insert(r.calendarItemIdentifier)
                    await s.setReminderId(match.id, rid(r))
                } else if let st = sted(r) {
                    // Den åpne oppgaven har ikke sted, men påminnelsen har: stedet føres over, så det ikke går tapt
                    linked.insert(r.calendarItemIdentifier)
                    await s.setStedFraPaaminnelse(match.id, st, reminderId: rid(r))
                } else {
                    try? ek.remove(r, commit: false)
                }
                continue
            }
            linked.insert(r.calendarItemIdentifier)
            await s.addFromReminder(title: r.title ?? "", reminderId: rid(r), due: r.dueDateComponents, sted: sted(r))
        }

        // 3. Oppgaver øverst i lista som mangler påminnelse
        for t in top {
            guard let cur = s.tasks.first(where: { $0.id == t.id }) else { continue }
            if let id = cur.reminder_id, byId[id] != nil { continue }
            let r = EKReminder(eventStore: ek)
            r.calendar = cal
            _ = fill(r, from: t, s, isNew: true)
            do {
                try ek.save(r, commit: true)
                await s.setReminderId(t.id, rid(r))
            } catch {}
        }
        try? ek.commit()
        await koblinger(s)
    }

    // MARK: Toveis kobling for noen få utvalgte påminnelser (Tor 15.12.2026)

    /// Rad i tabellen paaminnelse_kobling. id = oppgavens id. Claude legger inn radene når Tor ber om det.
    struct Kobling: Decodable {
        let id: String
        let liste: String
        let tittel: String
        let sist_paaminnelse: String?
        let sist_oppgave: String?
    }

    /// Hva som sist er gjort på oppgaven: antall ganger for gjentakende, ellers gjort-tidspunktet.
    private func merke(_ t: TaskRow) -> String {
        if t.e != nil { return "logg:\((t.log ?? []).count)" }
        return t.done == true ? "gjort:\(t.done_at ?? "")" : "åpen"
    }

    /// Er oppgaven gjort siden sist? Gjentakende: bare når telleren har ØKT – Angre (4→3) skal ikke krysse av
    /// påminnelsen en gang til og hoppe over en periode (feiljakt 2026-12-16).
    private func okt(_ forrige: String, _ t: TaskRow) -> Bool {
        guard t.e != nil else { return t.done == true }
        func antall(_ s: String) -> Int? { s.hasPrefix("logg:") ? Int(s.dropFirst(5)) : nil }
        guard let na = antall(merke(t)) else { return false }
        return na > (antall(forrige) ?? Int.max)
    }

    /// Er en avkryssing angret siden sist (færre ganger i loggen)?
    private func angret(_ forrige: String?, _ t: TaskRow) -> Bool {
        guard t.e != nil, let f = forrige, f.hasPrefix("logg:"), let for_ = Int(f.dropFirst(5)) else { return false }
        return (t.log ?? []).count < for_
    }

    /// Utvalgte påminnelser i Tors egne lister (f.eks. fontenen og NLF-kontingenten i «Påminnelser») holdes
    /// i takt med én oppgave hver, begge veier:
    /// - Krysser han av påminnelsen, blir oppgaven gjort (gjentakende: neste gang).
    /// - Krysser han av oppgaven, blir påminnelsen krysset av og flyttet til neste gang som i Apples app.
    /// - Datoen kommer fra påminnelsen, så de to viser samme neste gang.
    private func koblinger(_ s: Store) async {
        guard let rader: [Kobling] = try? await API.shared.select("paaminnelse_kobling"), !rader.isEmpty else { return }
        let iso = ISO8601DateFormatter()
        for k in rader {
            guard let t = s.tasks.first(where: { $0.id == k.id }),
                  let cal = ek.calendars(for: .reminder).first(where: { $0.title == k.liste }) else { continue }
            // Den nyeste av serverens og den som er husket på telefonen: feiler lagringen i tabellen, skal ikke
            // samme avkryssede påminnelse krysse av oppgaven en gang til ved neste synk (feiljakt 2026-12-16)
            let server = k.sist_paaminnelse.flatMap { iso.date(from: $0) ?? Self.isoBrok.date(from: $0) }
            let sist = [server, Self.lokalSist(k.id)].compactMap { $0 }.max() ?? Date().addingTimeInterval(-86_400)
            let tittel = norm(k.tittel)

            // Påminnelser med denne tittelen som er krysset av siden sist
            let predF = ek.predicateForCompletedReminders(withCompletionDateStarting: sist.addingTimeInterval(1),
                                                          ending: Date().addingTimeInterval(60), calendars: [cal])
            let alleFerdige: [EKReminder] = await withCheckedContinuation { (cont: CheckedContinuation<[EKReminder], Never>) in
                ek.fetchReminders(matching: predF) { (r: [EKReminder]?) in cont.resume(returning: r ?? []) }
            }
            let predA = ek.predicateForIncompleteReminders(withDueDateStarting: nil, ending: nil, calendars: [cal])
            let alleApne: [EKReminder] = await withCheckedContinuation { (cont: CheckedContinuation<[EKReminder], Never>) in
                ek.fetchReminders(matching: predA) { (r: [EKReminder]?) in cont.resume(returning: r ?? []) }
            }
            let ferdige = alleFerdige.filter { (r: EKReminder) in norm(r.title) == tittel }
            let apne = alleApne.filter { (r: EKReminder) in norm(r.title) == tittel }

            var felt: [String: Any] = [:]
            if let siste = ferdige.compactMap(\.completionDate).max() {
                // 1. Krysset av i Påminnelser → gjort i Gjøreliste
                // Gjentakende: allerede ført den dagen (f.eks. krysset av begge steder) → ikke dobbel logg og poeng
                let alleredeLogget = t.e != nil && (t.log ?? []).contains(Day.iso(min(siste, Date())))
                if !(t.e == nil && (t.done == true || t.dropped == true)) && !alleredeLogget {
                    await s.complete(t, fromReminders: true, nar: siste)
                }
                Self.huskSist(k.id, siste)
                felt["sist_paaminnelse"] = iso.string(from: siste)
            } else if let m = k.sist_oppgave, m != merke(t), t.dropped != true, okt(m, t), let r = apne.first {
                // 2. Krysset av i Gjøreliste → krysses av i Påminnelser
                let na = Date()
                if krysseAv(r, cal: cal, na: na) {
                    try? ek.commit()
                    Self.huskSist(k.id, na)
                    felt["sist_paaminnelse"] = iso.string(from: na)
                }
            }

            // Angret i Gjøreliste (boblen eller Historikk): påminnelsen flyttes tilbake til dagen oppgaven igjen står på.
            // Uten dette dro steg 3 oppgaven fram til påminnelsens nye dato, og Angre ble borte (Tor 28.12.2026).
            if ferdige.isEmpty, angret(k.sist_oppgave, t), let r = apne.first, !flyttTilbake(r, til: s.dueOf(t)) { continue }

            // 3. Samme neste gang som påminnelsen (Apple-datoen er fasit for disse)
            //    Ikke når påminnelsen står på en dag oppgaven alt er gjort (eller tidligere): da henger Påminnelser etter
            //    (f.eks. en regel krysseAv ikke kan flytte), og oppgaven skulle ellers blitt dratt tilbake til forfall.
            if let cur = s.tasks.first(where: { $0.id == k.id }), cur.e != nil,
               let r = apne.first, r.isCompleted == false,
               let due = r.dueDateComponents.flatMap({ Calendar.current.date(from: $0) }),
               Day.iso(due) > ((cur.log ?? []).max() ?? "") {
                await s.settNesteFraPaaminnelse(cur.id, Day.iso(due))
            }

            if let cur = s.tasks.first(where: { $0.id == k.id }), merke(cur) != k.sist_oppgave { felt["sist_oppgave"] = merke(cur) }
            if !felt.isEmpty { try? await API.shared.update("paaminnelse_kobling", id: k.id, felt) }   // feiler den, holder lokalSist
        }
    }

    /// Sist avkryssede påminnelse per kobling, husket på telefonen (i tilfelle lagringen i tabellen feiler)
    private static func lokalSist(_ id: String) -> Date? {
        let v = UserDefaults.standard.double(forKey: "paaminnelse-sist-" + id)
        return v > 0 ? Date(timeIntervalSince1970: v) : nil
    }
    private static func huskSist(_ id: String, _ d: Date) {
        if let gammel = lokalSist(id), gammel >= d { return }
        UserDefaults.standard.set(d.timeIntervalSince1970, forKey: "paaminnelse-sist-" + id)
    }

    private static let isoBrok: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]; return f
    }()

    /// Flytter en åpen påminnelse tilbake til en tidligere dag (klokkeslettet beholdes). Står den alt der eller før, røres den ikke.
    /// Svarer false når den ikke lot seg lagre; da prøves det igjen ved neste synk.
    private func flyttTilbake(_ r: EKReminder, til dag: String) -> Bool {
        guard let comps = r.dueDateComponents, let due = Calendar.current.date(from: comps), Day.iso(due) > dag else { return true }
        // Dagen settes i kalenderen, ikke i sekunder, så sommertid ikke flytter klokkeslettet
        var c = Calendar.current.dateComponents([.year, .month, .day], from: Day.parse(dag))
        if comps.hour != nil { c.hour = comps.hour; c.minute = comps.minute }
        r.dueDateComponents = c
        let flytt = (Calendar.current.date(from: c) ?? due).timeIntervalSince(due)
        for a in r.alarms ?? [] where a.absoluteDate != nil {
            let nyA = EKAlarm(absoluteDate: a.absoluteDate!.addingTimeInterval(flytt))
            r.removeAlarm(a); r.addAlarm(nyA)
        }
        do { try ek.save(r, commit: true); return true } catch { return false }
    }

    /// Krysser av som Apples app: en gjentakende påminnelse får en avkrysset kopi, og selve påminnelsen
    /// flyttes til neste gang etter i dag (EventKit ville ellers avsluttet hele serien).
    /// Svarer false når påminnelsen er latt i fred: regler med faste ukedager/månedsdager/posisjoner eller slutt
    /// («hver mandag og torsdag», «siste fredag i måneden», «til 1. mars») kan ikke flyttes riktig bare med
    /// frekvens og intervall (feiljakt 2026-12-16). Å krysse av selv ville avsluttet serien, å flytte ville gitt feil
    /// dato – så den står urørt til Tor krysser den av i Påminnelser (steg 3 drar da ikke oppgaven tilbake).
    @discardableResult
    private func krysseAv(_ r: EKReminder, cal: EKCalendar, na: Date) -> Bool {
        guard let regel = r.recurrenceRules?.first, let comps = r.dueDateComponents,
              let due = Calendar.current.date(from: comps) else {
            if r.hasRecurrenceRules { return false }   // gjentakende uten dato: lukking ville avsluttet serien
            r.isCompleted = true
            try? ek.save(r, commit: false)
            return true
        }
        func brukt<T>(_ a: [T]?) -> Bool { !(a ?? []).isEmpty }
        let enkel = (r.recurrenceRules ?? []).count == 1 && regel.recurrenceEnd == nil
            && !brukt(regel.daysOfTheWeek) && !brukt(regel.daysOfTheMonth) && !brukt(regel.daysOfTheYear)
            && !brukt(regel.weeksOfTheYear) && !brukt(regel.monthsOfTheYear) && !brukt(regel.setPositions)
        guard enkel else { return false }
        let kopi = EKReminder(eventStore: ek)
        kopi.calendar = cal
        kopi.title = r.title
        kopi.notes = r.notes
        kopi.dueDateComponents = comps
        kopi.isCompleted = true
        kopi.completionDate = na
        try? ek.save(kopi, commit: false)

        let steg: DateComponents = {
            var d = DateComponents(); let n = max(regel.interval, 1)
            switch regel.frequency {
            case .daily: d.day = n
            case .weekly: d.day = 7 * n
            case .monthly: d.month = n
            case .yearly: d.year = n
            @unknown default: d.day = 7 * n
            }
            return d
        }()
        let iDag = Calendar.current.startOfDay(for: na)
        var ny = due
        repeat { ny = Calendar.current.date(byAdding: steg, to: ny) ?? ny.addingTimeInterval(86_400) }
        while Calendar.current.startOfDay(for: ny) <= iDag
        let flytt = ny.timeIntervalSince(due)
        let deler: Set<Calendar.Component> = comps.hour != nil ? [.year, .month, .day, .hour, .minute] : [.year, .month, .day]
        r.dueDateComponents = Calendar.current.dateComponents(deler, from: ny)
        // Faste varsler (f.eks. kl. 9) flyttes like langt, så de ringer neste gang også
        for a in r.alarms ?? [] where a.absoluteDate != nil {
            let nyA = EKAlarm(absoluteDate: a.absoluteDate!.addingTimeInterval(flytt))
            r.removeAlarm(a); r.addAlarm(nyA)
        }
        try? ek.save(r, commit: false)
        return true
    }
}
