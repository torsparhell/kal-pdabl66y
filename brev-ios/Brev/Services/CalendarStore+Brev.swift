import Foundation

/// Brevs egne kalenderfunksjoner oppå den felles kalenderen i felles/Kalender (3.12.2026):
/// egne kalendere, kalenderforslag fra e-post og invitasjoner.
extension CalendarStore {
    /// Dine egne kalendere: hovedkalenderen i hver av kontoene dine. Kalendere andre har delt med deg
    /// (for eksempel «Leder Foreningen») er ikke dine, selv om du ser dem (Tor 2.12.2026).
    var ownCalendarIDs: Set<String> { Set(calendars.filter(\.primary).map(\.id)) }
    func isOwn(_ calendarKey: String) -> Bool { ownCalendarIDs.contains(calendarKey) }


    /// Kalenderen de neste fire månedene som korte linjer til Claude («2026-12-10 17:30 SV FSmøte»)
    func utdrag() -> [String] {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd HH:mm"
        let nå = CalendarMath.cal.startOfDay(for: Date())
        let slutt = CalendarMath.add(.month, 4, to: nå)
        return byDay.filter { $0.key >= nå && $0.key < slutt }
            .flatMap(\.value)
            .filter { isOwn($0.calendarKey) }
            .sorted { $0.start < $1.start }
            .map { e in
                let s = f.string(from: e.start)
                return (e.allDay ? String(s.prefix(10)) + " hele dagen" : s) + " " + e.title
            }
    }

    /// Hendelsen i kalenderen som er det samme som forslaget: samme dag og under en halvtime fra
    /// hverandre, eller samme eller lignende navn (Tor 3.12.2026)
    func samme(som s: EventSuggestion) -> CalEvent? {
        let dag = events(on: s.start).filter { isOwn($0.calendarKey) }
        if let navn = s.iKalenderen?.lowercased(), let e = dag.first(where: { $0.title.lowercased() == navn }) { return e }
        let ord = Self.ord(s.title)
        return dag.first { e in
            (!s.allDay && !e.allDay && abs(e.start.timeIntervalSince(s.start)) < 30 * 60)
                || e.title.lowercased() == s.title.lowercased()
                || !ord.isDisjoint(with: Self.ord(e.title))
        }
    }

    /// Ord som sier noe (minst 5 bokstaver, ikke «møte» o.l.)
    fileprivate static func ord(_ t: String) -> Set<String> {
        let vanlige: Set<String> = ["møte", "møtet", "invitasjon", "innkalling", "påminnelse"]
        return Set(t.lowercased().split(whereSeparator: { !$0.isLetter }).map(String.init)
            .filter { $0.count >= 5 && !vanlige.contains($0) })
    }

    /// Henter måneden forslaget gjelder, og gir tittelen på hendelsen hvis møtet alt står der
    func finnes(_ s: EventSuggestion) async -> String? {
        await ensureLoaded(around: s.start)
        return samme(som: s)?.title
    }

    // MARK: Invitasjoner

    enum InvitationResult {
        case added(String)          // lagt i kalenderen (navn)
        case alreadyThere(String)   // fantes fra før (f.eks. lagt inn av Google selv)
        case removed(String)
        case nothing
    }

    /// Henter kalenderen på nytt før Brev sier «nytt» eller legger noe inn, så møter du har lagt inn
    /// et annet sted (en annen e-post, Almanakk, Google) synes og ikke blir lagt inn dobbelt (Tor 4.12.2026).
    /// Høyst én gang per 20 sekunder.
    func oppdaterFersk(around dato: Date) async {
        if Date().timeIntervalSince(Self.sistFersk) > 20 {
            Self.sistFersk = Date()
            await reloadEvents()
        }
        await ensureLoaded(around: dato)
    }
    private static var sistFersk = Date.distantPast

    /// Ja/Kanskje: legg møtet i standardkalenderen (én gang). Nei: ta bort det Brev la inn.
    func applyInvitation(_ inv: Invitation, response: Invitation.Response, sourceItemID: String,
                         accountID: UUID, attendee: String) async throws -> InvitationResult {
        let key = Self.koblingsnøkkel(inv)
        var stored = UserDefaults.standard.string(forKey: key)

        if response == .declined {
            if let stored {
                let parts = stored.components(separatedBy: "||")
                // Har Tor selv kalt inn andre til møtet i mellomtiden, slettes det ikke herfra
                // (en serie ligger som forekomster, og kalenderen her kan være gammel: hent den fersk først)
                await oppdaterFersk(around: inv.start)
                let egetMøte = allEvents.values.contains {
                    ($0.eventID == parts.last || $0.recurringEventID == parts.last) && SlettValg.senderAvlysning($0)
                }
                if parts.count == 2, !egetMøte, let target = calendar(parts[0]) {
                    // Fjern koblingen og si «fjernet» bare når slettingen gikk – ellers ser Tor feilen (feiljakt gj-b06-10)
                    try await GoogleCalendarAPI.delete(parts[1], in: target, send: false)
                    UserDefaults.standard.removeObject(forKey: key)
                    await reloadEvents()
                    return .removed(target.name)
                }
            }
            // Ingen kobling på denne enheten: Ja ble gitt på en annen enhet, eller møtet sto der fra før.
            // Samme oppslag som for avlyste møter (egen kalender, samme start og tittel), så kalenderen og
            // svaret til arrangøren ikke sier forskjellige ting (fl-brev-02)
            Self.sistFersk = .distantPast
            await oppdaterFersk(around: inv.start)
            // Et møte Tor selv har kalt inn andre til, slettes aldri herfra: det ville forsvunnet for alle uten beskjed
            // (kontroll 22.12.2026)
            guard let e = avlystHendelse(inv), !SlettValg.senderAvlysning(e), let target = calendar(e.calendarKey) else { return .nothing }
            try await GoogleCalendarAPI.delete(Self.slettID(e, inv), in: target, send: false)
            UserDefaults.standard.removeObject(forKey: key)
            allEvents[e.id] = nil
            rebuild()
            await reloadEvents()
            return .removed(target.name)
        }

        if let lagret = stored, let target = calendar(lagret.components(separatedBy: "||").first ?? ""), isOwn(target.id) {
            // Endret møte (nytt tidspunkt eller ny tittel, Tor 6.12.2026): ta bort det gamle og legg inn det nye
            let eventID = lagret.components(separatedBy: "||").last ?? ""
            await oppdaterFersk(around: inv.start)
            // En serie vises som forekomster, så serien selv hentes fra Google. Er hendelsen slettet der, er koblingen
            // gammel og møtet legges inn på nytt – før sa Brev «står allerede» (kontroll 22.12.2026)
            var gammel = allEvents.values.first(where: { $0.eventID == eventID })
            if gammel == nil {
                do {
                    gammel = try await GoogleCalendarAPI.get(eventID, in: target).event
                } catch CalendarAPIError.server(let t) where t.hasPrefix("HTTP 404") || t.hasPrefix("HTTP 410") {
                    UserDefaults.standard.removeObject(forKey: key)
                    stored = nil
                }
            }
            if stored == nil {
                // går videre og legger inn møtet
            } else if let gammel, !SlettValg.senderAvlysning(gammel),
               abs(gammel.start.timeIntervalSince(inv.start)) >= 60
                || abs(gammel.end.timeIntervalSince(inv.end)) >= 60 && !inv.allDay
                || Self.renTittel(gammel.title) != Self.renTittel(inv.title) {
                try await GoogleCalendarAPI.delete(eventID, in: target, send: false)
                allEvents[gammel.id] = nil
                UserDefaults.standard.removeObject(forKey: key)
            } else {
                return .alreadyThere(target.name)
            }
        }
        await loadCalendarsIfNeeded()
        Self.sistFersk = .distantPast
        await oppdaterFersk(around: inv.start)
        // Står møtet der allerede? Gmail legger ofte invitasjoner inn selv, og Tor (eller Claude) legger
        // møter inn for hånd med et annet navn og tid. Samme sjekk som kortet over viser (KalenderTreff),
        // så Ja aldri legger inn et møte kortet sier står der (Tor 9.12.2026: «Møte i Svingen med
        // baneservice» ble lagt inn på nytt som «VS: Møte Tillitsvalgte i Baneservice»).
        // Bare i dine egne kalendere – ikke i kalendere andre har delt med deg
        if let existing = KalenderTreff.finn(tittel: inv.title, start: inv.start, slutt: inv.end, heleDagen: inv.allDay, i: self)
            ?? allEvents.values.first(where: {
            isOwn($0.calendarKey)
                && abs($0.start.timeIntervalSince(inv.start)) < 60
                && Self.renTittel($0.title) == Self.renTittel(inv.title)
        }) {
            // Koblingen huskes bare for møter Brev la inn selv: med den ble Tors egen (eller Googles) hendelse slettet og
            // laget på nytt når møtet ble endret (kontroll 22.12.2026). Et senere Nei finner møtet på start og tittel.
            return .alreadyThere(calendar(existing.calendarKey)?.name ?? "kalenderen")
        }
        // Samme kalender som invitasjonen kom til (Tor 30.11): kalenderen med invitert adresse som id
        // (Googles hovedkalender heter det samme som e-postadressen), ellers hovedkalenderen til
        // kontoen e-posten kom til, og først til sist standardkalenderen.
        let address = attendee.lowercased()
        let target = writableCalendars.first { isOwn($0.id) && $0.calendarID.lowercased() == address }
            ?? writableCalendars.first { $0.accountID == accountID && $0.primary }
            ?? writableCalendars.first { $0.accountID == accountID }
            ?? defaultCalendar
        guard let target else { throw CalendarAPIError.server("ingen kalender å legge møtet i") }
        let end = inv.allDay ? max(inv.start, (Calendar.current.date(byAdding: .day, value: -1, to: inv.end) ?? inv.end.addingTimeInterval(-86400))) : inv.end   // kalenderdag, ikke 24 t (sommertid)
        let draft = EventDraft(title: inv.title, start: inv.start, end: end, allDay: inv.allDay,
                               location: inv.location ?? "", notes: inv.notes ?? "", sourceItemID: sourceItemID)
        var fields = GoogleCalendarAPI.fields(for: draft, start: draft.start, end: draft.end)
        // Møteserie: hele serien i kalenderen, ikke bare første møte (gk-brev-35)
        if let regel = inv.gjentakelse { fields["recurrence"] = [regel] }
        let created: CalEvent
        // Samme id i begge forsøkene: kom det første fram likevel, svarer Google med det møtet i stedet for å lage ett til
        let id = GoogleCalendarAPI.klientId(UUID())
        do {
            created = try await GoogleCalendarAPI.create(fields, in: target, send: false, id: id)
        } catch let feil as URLError where [.networkConnectionLost, .timedOut, .notConnectedToInternet].contains(feil.code) {
            // Forbindelsen brøt (Tor 4.12.2026): prøv én gang til
            try? await Task.sleep(for: .seconds(1.5))
            created = try await GoogleCalendarAPI.create(fields, in: target, send: false, id: id)
        }
        allEvents[created.id] = created
        rebuild()
        UserDefaults.standard.set(target.id + "||" + created.eventID, forKey: key)
        if inv.gjentakelse != nil { await reloadEvents() }   // en serie vises som forekomster
        return .added(target.name)
    }

    // MARK: Avlyste møter (Tor 6.12.2026)

    /// Tittelen til sammenligning. Digitale møter får «(digitalt)» bak i kalenderen, så et Teams-møte så endret ut hver gang:
    /// Ja slettet det og la det inn på nytt, og Nei eller avlysning fant det ikke (kontroll 22.12.2026).
    static func renTittel(_ t: String) -> String {
        t.replacingOccurrences(of: Digitalt.merke, with: "", options: .caseInsensitive)
            .replacingOccurrences(of: Digitalt.gammeltMerke, with: "")
            .trimmingCharacters(in: .whitespaces).lowercased()
    }

    /// Nøkkelen koblingen huskes under. Gjelder invitasjonen bare én dag i en møteserie, har den egen kobling: ellers slettet
    /// Nei på den ene dagen hele serien (kontroll 22.12.2026).
    static func koblingsnøkkel(_ inv: Invitation) -> String {
        let dag = inv.rawLines["RECURRENCE-ID"].flatMap { $0.components(separatedBy: ":").last }.map { "|" + $0 } ?? ""
        return "brev.rsvp.event." + (inv.uid ?? inv.title + "\(inv.start.timeIntervalSince1970)") + dag
    }

    /// Det som skal slettes: hele serien når invitasjonen gjelder en serie, ellers bare denne hendelsen
    static func slettID(_ e: CalEvent, _ inv: Invitation) -> String {
        guard let serie = e.recurringEventID else { return e.eventID }
        if inv.gjentakelse != nil { return serie }
        // Avlysningen av en serie mangler ofte regelen: er det serien Brev la inn, er det hele den som er avlyst
        let lagtInn = UserDefaults.standard.string(forKey: koblingsnøkkel(inv))?.components(separatedBy: "||").last
        return inv.rawLines["RECURRENCE-ID"] == nil && lagtInn == serie ? serie : e.eventID
    }

    /// Møtet som er avlyst, hvis det står i en av dine egne kalendere (lagt inn fra Brev, eller samme start og tittel)
    func avlystHendelse(_ inv: Invitation) -> CalEvent? {
        let key = Self.koblingsnøkkel(inv)
        if let stored = UserDefaults.standard.string(forKey: key),
           let eventID = stored.components(separatedBy: "||").last,
           let e = allEvents.values.first(where: { $0.eventID == eventID })
            // Serier ligger som forekomster
            ?? allEvents.values.filter({ $0.recurringEventID == eventID }).min(by: { $0.start < $1.start }) { return e }
        let tittel = Self.renTittel(inv.title)
        return allEvents.values.first {
            isOwn($0.calendarKey) && abs($0.start.timeIntervalSince(inv.start)) < 60
                && Self.renTittel($0.title) == tittel
        }
    }

    /// Tar det avlyste møtet ut av kalenderen. Gir tilbake navnet på kalenderen.
    func fjernAvlyst(_ inv: Invitation) async throws -> String {
        await oppdaterFersk(around: inv.start)
        guard let e = avlystHendelse(inv), let target = calendar(e.calendarKey) else { return "" }
        let id = Self.slettID(e, inv)
        try await GoogleCalendarAPI.delete(id, in: target, send: false)
        allEvents[e.id] = nil
        if id != e.eventID { await reloadEvents() }
        rebuild()
        UserDefaults.standard.removeObject(forKey: Self.koblingsnøkkel(inv))
        return target.name
    }
}
