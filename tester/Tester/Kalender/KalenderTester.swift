import XCTest
@testable import KalenderKjerne

private func hendelse(_ fra: String, _ til: String, heldag: Bool = false, id: String = "k|1", eventID: String = "1", serie: String? = nil) -> CalEvent {
    CalEvent(id: id, calendarKey: "k", eventID: eventID, title: "Test", start: tid(fra), end: tid(til), allDay: heldag, recurringEventID: serie)
}

/// Uker, måneder og døgn: årsskifte, uke 53 og dagene klokka stilles
final class DatoTester: XCTestCase {
    func testUke53OgUke1() {
        // 2026 har 53 uker: uke 53 er 28.12.2026–3.1.2027
        XCTAssertEqual(["2026-12-27", "2026-12-28", "2026-12-31", "2027-01-01", "2027-01-03", "2027-01-04", "2027-12-31", "2028-01-03"].map { CalendarMath.weekNumber(tid($0)) },
                       [52, 53, 53, 53, 53, 1, 52, 1])
        XCTAssertEqual(tekst(CalendarMath.monday(of: tid("2027-01-01"))), "2026-12-28 00:00")
        XCTAssertEqual(tekst(CalendarMath.monday(of: tid("2027-01-03 23:59"))), "2026-12-28 00:00")
        XCTAssertEqual(CalendarMath.monthKey(tid("2026-12-31 23:59")), "2026-12")
        XCTAssertEqual(CalendarMath.monthKey(tid("2027-01-01")), "2027-01")
    }

    func testKlokkeslettPaaDagerKlokkaStilles() {
        for dag in ["2027-03-28", "2026-10-25", "2026-12-22"] {
            let start = tid(dag)
            XCTAssertEqual(CalendarMath.klokketimer(tid(dag + " 18:30"), dagStart: start), 18.5, dag)
            XCTAssertEqual(tekst(CalendarMath.klokkeslett(18 * 60 + 30, på: start)), dag + " 18:30")
            XCTAssertEqual(CalendarMath.klokketimer(CalendarMath.add(.day, 1, to: start), dagStart: start), 24)
        }
    }

    func testMaanederEnHendelseDekker() {
        XCTAssertEqual(Maanedslager.maaneder(for: hendelse("2026-12-30", "2027-01-03", heldag: true)), ["2026-12", "2027-01"])
        XCTAssertEqual(Maanedslager.maaneder(for: hendelse("2026-12-31", "2027-01-01", heldag: true)), ["2026-12"], "heldag 31.12 slutter ved midnatt og er ikke i januar")
        XCTAssertEqual(Maanedslager.maaneder(for: hendelse("2026-12-31 22:00", "2027-01-01 06:00")), ["2026-12", "2027-01"])
        XCTAssertEqual(Maanedslager.maaneder(for: hendelse("2026-01-01", "2099-01-01")).count, 24)
    }

    func testHurtigbufferenSkriverBareHeleMaaneder() async {
        let l = Maanedslager()
        let e = hendelse("2026-12-31 22:00", "2027-01-01 06:00", id: "k|natt")
        await l.skriv(hendelser: [e], maaneder: ["2026-12"], kalendere: [])
        let lest = Maanedslager.les(["2026-12", "2027-01"])
        XCTAssertEqual(lest.funnet, ["2026-12"])
        XCTAssertEqual(lest.hendelser, [e])
    }

    func testNattevaktTegnesRundtMidnatt() {
        let natt = hendelse("2026-12-31 22:00", "2027-01-01 06:00")
        XCTAssertTrue(Nattbaand.gjelder(natt, kalenderNavn: Nattbaand.jobbKalender))
        XCTAssertFalse(Nattbaand.gjelder(natt, kalenderNavn: "Annen"))
        XCTAssertFalse(Nattbaand.gjelder(hendelse("2026-12-31 14:00", "2027-01-01 00:00"), kalenderNavn: Nattbaand.jobbKalender), "slutter ved midnatt")
        let p = Nattbaand.plass(natt, forsteDag: tid("2026-12-28"))
        XCTAssertEqual(p.fra, 4 + 2.0 / 24 - 0.5, accuracy: 0.001)
        XCTAssertEqual(p.til - p.fra, 1, accuracy: 0.001)
    }

    func testVaktSomStarterEtterMidnattHorerTilDagenFor() {
        // Fredag 01:07 i uka fra mandag 11. januar 2027: båndet ligger over torsdag/fredag, som andre nattevakter
        let sen = hendelse("2027-01-15 01:07", "2027-01-15 08:30")
        XCTAssertTrue(Nattbaand.gjelder(sen, kalenderNavn: Nattbaand.jobbKalender))
        XCTAssertFalse(Nattbaand.gjelder(sen, kalenderNavn: "Annen"))
        let p = Nattbaand.plass(sen, forsteDag: tid("2027-01-11"))
        XCTAssertEqual(p.fra, 3.6, accuracy: 0.001)
        XCTAssertEqual(p.til, 4.6, accuracy: 0.001)
        XCTAssertFalse(Nattbaand.gjelder(hendelse("2027-01-15 04:00", "2027-01-15 12:00"), kalenderNavn: Nattbaand.jobbKalender), "04:00 er tidligvakt")
        // Natt til mandag: hører til søndagen i uka før, og er bare en slutt i sin egen uke
        let mandag = hendelse("2027-01-11 01:07", "2027-01-11 08:30")
        XCTAssertTrue(Nattbaand.erSlutten(mandag, forsteDag: tid("2027-01-11")))
        XCTAssertEqual(Nattbaand.plass(mandag, forsteDag: tid("2027-01-04")).fra, 6.6, accuracy: 0.001)
        XCTAssertFalse(Nattbaand.erSlutten(sen, forsteDag: tid("2027-01-11")))
    }

    func testDobbelttur() {
        let navn = Nattbaand.jobbKalender
        let tur = hendelse("2027-09-01 07:23", "2027-09-02 06:30")
        XCTAssertTrue(Nattbaand.erDobbelttur(tur, kalenderNavn: navn))
        XCTAssertFalse(Nattbaand.erDobbelttur(tur, kalenderNavn: "Annen"))
        XCTAssertFalse(Nattbaand.gjelder(tur, kalenderNavn: navn), "for lang til å være nattevakt")
        XCTAssertEqual(Nattbaand.sluttKolonne(tur, forsteDag: tid("2027-08-30")), 3)
        XCTAssertFalse(Nattbaand.erDobbelttur(hendelse("2027-09-01 07:23", "2027-09-02 15:00"), kalenderNavn: navn), "slutter ikke tidlig")
        XCTAssertFalse(Nattbaand.erDobbelttur(hendelse("2027-09-01 22:00", "2027-09-02 06:00"), kalenderNavn: navn), "vanlig nattevakt")
    }

    func testTekstForTid() {
        XCTAssertEqual(KalFmt.tid(hendelse("2026-12-22", "2026-12-23", heldag: true)), "Hele dagen")
        XCTAssertTrue(KalFmt.tid(hendelse("2026-12-30", "2027-01-03", heldag: true)).hasPrefix("Hele dagen, til 2. jan"))
        XCTAssertEqual(KalFmt.tid(hendelse("2026-12-22 10:00", "2026-12-22 11:30")), "10:00–11:30")
    }
}

final class GjentakelseTester: XCTestCase {
    func testRegelenKommerUendretTilbake() throws {
        for r in ["RRULE:FREQ=WEEKLY;INTERVAL=2;BYDAY=MO,WE;WKST=SU", "RRULE:FREQ=MONTHLY;BYDAY=-1FR", "RRULE:FREQ=MONTHLY;BYMONTHDAY=31;COUNT=5",
                  "RRULE:FREQ=YEARLY", "RRULE:FREQ=DAILY;UNTIL=20270103T225959Z"] {
            XCTAssertEqual(try XCTUnwrap(RecurrenceRule(rrule: r)).rrule(allDay: false), r)
        }
        XCTAssertEqual(RecurrenceRule(rrule: "RRULE:FREQ=DAILY;UNTIL=20261231")?.rrule(allDay: true), "RRULE:FREQ=DAILY;UNTIL=20261231")
        XCTAssertNil(RecurrenceRule(rrule: "RRULE:FREQ=HOURLY"))
        XCTAssertNil(RecurrenceRule(rrule: "tull"))
    }

    func testDagenFlyttesMedNaarSerienFlyttes() throws {
        func flytt(_ r: String, _ fra: String, _ til: String) throws -> String {
            try XCTUnwrap(RecurrenceRule(rrule: r)).flyttet(fra: tid(fra), til: tid(til)).rrule(allDay: false)
        }
        // Mandag 28.12.2026 → tirsdag 5.1.2027
        XCTAssertEqual(try flytt("RRULE:FREQ=WEEKLY;BYDAY=MO", "2026-12-28", "2027-01-05"), "RRULE:FREQ=WEEKLY;BYDAY=TU")
        XCTAssertEqual(try flytt("RRULE:FREQ=WEEKLY;BYDAY=SA,SU", "2027-01-02", "2027-01-03"), "RRULE:FREQ=WEEKLY;BYDAY=SU,MO")
        XCTAssertEqual(try flytt("RRULE:FREQ=WEEKLY;BYDAY=MO", "2026-12-28", "2027-01-04"), "RRULE:FREQ=WEEKLY;BYDAY=MO")
        XCTAssertEqual(try flytt("RRULE:FREQ=MONTHLY;BYDAY=2TU", "2026-12-08", "2026-12-16"), "RRULE:FREQ=MONTHLY;BYDAY=3WE")
        XCTAssertEqual(try flytt("RRULE:FREQ=MONTHLY;BYDAY=-1FR", "2026-12-25", "2026-12-31"), "RRULE:FREQ=MONTHLY;BYDAY=-1TH")
        XCTAssertEqual(try flytt("RRULE:FREQ=MONTHLY;BYMONTHDAY=15", "2026-12-15", "2026-12-17"), "RRULE:FREQ=MONTHLY;BYMONTHDAY=17")
        XCTAssertEqual(try flytt("RRULE:FREQ=MONTHLY;BYMONTHDAY=1", "2026-12-15", "2026-12-17"), "RRULE:FREQ=MONTHLY;BYMONTHDAY=1")
    }

    func testOpprinneligStartFraGooglesId() {
        let flyttet = hendelse("2027-01-02 12:00", "2027-01-02 13:00", eventID: "abc_20261231T230000Z", serie: "abc")
        XCTAssertEqual(tekst(flyttet.opprinneligStart), "2027-01-01 00:00")
        XCTAssertEqual(tekst(hendelse("2027-01-02", "2027-01-03", heldag: true, eventID: "abc_20261231", serie: "abc").opprinneligStart), "2026-12-31 00:00")
        XCTAssertEqual(tekst(hendelse("2027-01-02 12:00", "2027-01-02 13:00", eventID: "abc_x").opprinneligStart), "2027-01-02 12:00")
    }

    func testBeskrivelse() {
        XCTAssertEqual(RecurrenceRule(rrule: "FREQ=WEEKLY;INTERVAL=2;BYDAY=MO,FR")?.description, "Annenhver uke (man, fre)")
        XCTAssertEqual(RecurrenceRule(rrule: "FREQ=YEARLY")?.description, "Hvert år")
    }
}

/// Hendelser skrevet på norsk
final class HurtigtolkTester: XCTestCase {
    let naa = tid("2026-12-22 14:00")   // tirsdag
    func tolk(_ s: String) -> String {
        let r = Hurtigtolk.tolk(s, nå: naa)
        return "\(r.title) | \(tekst(r.start)) | \(tekst(r.end))" + (r.allDay ? " | heldag" : "") + (r.location.isEmpty ? "" : " | @\(r.location)") + (r.calendarHint.map { " | /\($0)" } ?? "")
    }

    func testVanligeSetninger() {
        XCTAssertEqual(tolk("Styremøte fredag kl 18–20 på Folkets hus /jobb"), "Styremøte | 2026-12-25 18:00 | 2026-12-25 20:00 | @Folkets hus | /jobb")
        XCTAssertEqual(tolk("Lunsj med Per i morgen 12:30 i 1 time"), "Lunsj med Per | 2026-12-23 12:30 | 2026-12-23 13:30")
        XCTAssertEqual(tolk("Kino i kveld"), "Kino | 2026-12-22 19:00 | 2026-12-22 20:00")
        XCTAssertEqual(tolk("Tannlege om 2 uker kl 9"), "Tannlege | 2027-01-05 09:00 | 2027-01-05 10:00")
    }

    func testOverAarsskiftet() {
        XCTAssertEqual(tolk("Tannlege 14. jan kl 9"), "Tannlege | 2027-01-14 09:00 | 2027-01-14 10:00")
        XCTAssertEqual(tolk("Nyttår 31. desember kl 22 til 03"), "Nyttår | 2026-12-31 22:00 | 2027-01-01 03:00")
        XCTAssertEqual(tolk("Ferie 28.12-3.1"), "Ferie | 2026-12-28 00:00 | 2027-01-03 00:00 | heldag")
        XCTAssertEqual(tolk("Ferie 28. des - 3. jan"), "Ferie | 2026-12-28 00:00 | 2027-01-03 00:00 | heldag")
        XCTAssertEqual(tolk("Ferie 28.12.2026-3.1"), "Ferie | 2026-12-28 00:00 | 2027-01-03 00:00 | heldag")
        XCTAssertEqual(tolk("Ferie 28. des 2026 - 3. jan"), "Ferie | 2026-12-28 00:00 | 2027-01-03 00:00 | heldag")
        XCTAssertEqual(tolk("Ferie 3.7-17.7"), "Ferie | 2027-07-03 00:00 | 2027-07-17 00:00 | heldag")
    }

    func testKlokkeslettSomErPassertErIMorgen() {
        XCTAssertEqual(tolk("Ringe kl 9"), "Ringe | 2026-12-23 09:00 | 2026-12-23 10:00")
        XCTAssertEqual(tolk("Ringe kl 16"), "Ringe | 2026-12-22 16:00 | 2026-12-22 17:00")
    }

    func testNesteSammeUkedagErOmEnUke() {
        XCTAssertEqual(tolk("Trening neste tirsdag kl 17"), "Trening | 2026-12-29 17:00 | 2026-12-29 18:00")
        XCTAssertEqual(tolk("Trening tirsdag kl 17"), "Trening | 2026-12-22 17:00 | 2026-12-22 18:00")
    }

    func testMarkertDagBrukesNaarTekstenIkkeHarDag() {
        let r = Hurtigtolk.tolk("Møte kl 10", nå: naa, standardDag: tid("2027-02-03"))
        XCTAssertEqual(tekst(r.start), "2027-02-03 10:00")
        XCTAssertEqual(tekst(Hurtigtolk.tolk("Møte i morgen kl 10", nå: naa, standardDag: tid("2027-02-03")).start), "2026-12-23 10:00")
    }

    func testDagenKlokkaStilles() {
        XCTAssertEqual(tolk("Tur 28.3 kl 10"), "Tur | 2027-03-28 10:00 | 2027-03-28 11:00")
        XCTAssertEqual(tolk("Natt 24.10 kl 22-06"), "Natt | 2027-10-24 22:00 | 2027-10-25 06:00")
    }

    func testTittelenFyllerSkjemaetMenOverskriverIkkeDetTorHarEndret() {
        var d = EventDraft(start: tid("2026-12-22 09:00"), end: tid("2026-12-22 10:00")), key = "x"
        var t = TittelTolkning(d)
        d.title = "Middag i morgen"; t.oppdater(&d, kalenderKey: &key, kalendere: [], nå: naa)
        XCTAssertEqual(tekst(d.start), "2026-12-23 09:00"); XCTAssertFalse(d.allDay)
        d.start = tid("2026-12-23 19:00")
        d.title = "Middag i morgen "; t.oppdater(&d, kalenderKey: &key, kalendere: [], nå: naa)
        XCTAssertEqual(tekst(d.start), "2026-12-23 19:00")
        d.title = "Middag"; t.oppdater(&d, kalenderKey: &key, kalendere: [], nå: naa)
        XCTAssertEqual(tekst(d.start), "2026-12-22 09:00")
    }
}

final class DatosjekkTester: XCTestCase {
    func testFeilUkedagGirForslag() throws {
        // 9.12.2037 er en onsdag, 9.12.2038 en torsdag
        let a = try XCTUnwrap(Datosjekk.finn(i: "Møtet er onsdag 9. desember 2038 kl. 10", sendt: tid("2037-11-01")).first)
        XCTAssertEqual(a.faktiskUkedag, "torsdag")
        XCTAssertEqual(a.forslag.map { String(tekst($0).prefix(10)) }, ["2037-12-09", "2038-12-09", "2038-12-08"])
        XCTAssertTrue(Datosjekk.finn(i: "Møtet er torsdag 9. desember 2038", sendt: tid("2037-11-01")).isEmpty)
    }
    func testAarsskifteUtenAarstall() {
        // Sendt i desember: «mandag 4. januar» er neste år. 4.1.2038 er en mandag.
        XCTAssertTrue(Datosjekk.finn(i: "mandag 4. januar", sendt: tid("2037-12-20")).isEmpty)
        // Sendt i januar om forrige uke: onsdag 30.12.2037
        XCTAssertTrue(Datosjekk.finn(i: "onsdag 30. desember", sendt: tid("2038-01-04")).isEmpty)
        XCTAssertTrue(Datosjekk.finn(i: "onsdag 31.6", sendt: tid("2037-05-01")).isEmpty, "31. juni finnes ikke")
    }
}

final class KalenderfilTester: XCTestCase {
    func ics(_ linjer: String...) -> String { (["BEGIN:VCALENDAR", "BEGIN:VEVENT"] + linjer + ["END:VEVENT", "END:VCALENDAR"]).joined(separator: "\r\n") }

    func testTidssonerOgBretteLinjer() throws {
        let d = try XCTUnwrap(Kalenderfil.utkast(tekst: ics("SUMMARY:Møte om bud", " sjett\\, del 2", "DTSTART;TZID=\"W. Europe Standard Time\":20261231T230000", "DTEND:20270101T000000Z",
                                                            "BEGIN:VALARM", "DESCRIPTION:Påminnelse", "END:VALARM", "DESCRIPTION:Linje 1\\nLinje 2")))
        XCTAssertEqual(d.title, "Møte om budsjett, del 2")
        XCTAssertEqual([tekst(d.start), tekst(d.end)], ["2026-12-31 23:00", "2027-01-01 01:00"])
        XCTAssertEqual(d.notes, "Linje 1\nLinje 2")
        XCTAssertEqual(d.alertMinutes, -1, "aldri påminnelser Tor ikke har bedt om")
    }
    func testHeldagsferieOverNyttaar() throws {
        let d = try XCTUnwrap(Kalenderfil.utkast(tekst: ics("DTSTART;VALUE=DATE:20261230", "DTEND;VALUE=DATE:20270103")))
        XCTAssertTrue(d.allDay)
        XCTAssertEqual([tekst(d.start), tekst(d.end)], ["2026-12-30 00:00", "2027-01-02 00:00"])
        // Og tilbake til Google: sluttdagen er dagen etter
        let felt = GoogleCalendarAPI.fields(for: d, start: d.start, end: d.end)
        XCTAssertEqual((felt["end"] as? [String: Any])?["date"] as? String, "2027-01-03")
        XCTAssertEqual((felt["start"] as? [String: Any])?["date"] as? String, "2026-12-30")
        XCTAssertTrue((felt["start"] as? [String: Any])?["dateTime"] is NSNull)
    }
    func testVarighet() throws {
        XCTAssertEqual(tekst(try XCTUnwrap(Kalenderfil.utkast(tekst: ics("DTSTART:20261222T090000Z", "DURATION:PT1H30M"))).end), "2026-12-22 11:30")
        XCTAssertNil(Kalenderfil.utkast(tekst: "BEGIN:VCALENDAR\nEND:VCALENDAR"))
    }
}

final class HendelseTester: XCTestCase {
    func testVarsleneBeholdesNaarNoeAnnetEndres() throws {
        var e = hendelse("2026-12-22 10:00", "2026-12-22 11:00")
        e.alertMinutes = 60; e.paaminnelser = [.init(metode: "popup", minutter: 60), .init(metode: "email", minutter: 1440)]
        var d = EventDraft.editing(e)
        func varsler() -> [Int]? { ((GoogleCalendarAPI.fields(for: d, start: d.start, end: d.end)["reminders"] as? [String: Any])?["overrides"] as? [[String: Any]])?.compactMap { $0["minutes"] as? Int } }
        d.title = "Nytt navn"; XCTAssertEqual(varsler(), [60, 1440])
        d.alertMinutes = 15; XCTAssertEqual(varsler(), [15])
        d.alertMinutes = -1; XCTAssertEqual(varsler(), [])
    }

    func testDuplisertBeholderKlokkeslettetOverSommertid() {
        let ut = DupliserArk.utkast(hendelse("2027-03-26 10:00", "2027-03-26 12:00"), til: [tid("2027-03-29")], medDeltakere: false)
        XCTAssertEqual(ut.map { tekst($0.start) + "–" + tekst($0.end) }, ["2027-03-29 10:00–2027-03-29 12:00"])
        XCTAssertNil(ut[0].existing)
    }

    func testDigitaleMoterMerkesEnGang() {
        let teams = URL(string: "https://teams.microsoft.com/l/x")
        XCTAssertEqual(Digitalt.tittel("Styremøte", digital: Digitalt.erDigital(sted: nil, notater: nil, video: teams)), "Styremøte (digitalt)")
        XCTAssertEqual(Digitalt.tittel("Styremøte (digitalt)", digital: true), "Styremøte (digitalt)")
        XCTAssertEqual(Digitalt.tittel("Teams med Per", digital: true), "Teams med Per")
        XCTAssertFalse(Digitalt.erDigital(sted: "Møterom 3", notater: nil, video: teams), "booket møterom er et fysisk møte")
        XCTAssertFalse(Digitalt.erDigital(sted: "Møllergata 10", notater: nil, video: teams, gjester: [Attendee(email: "rom@test.no", name: "Møterom stort")]), "rommet er gjest")
        XCTAssertNil(CalEvent.videoLenke(["https://evilzoom.us/j/1", "https://test.no/zoom.us/"]))
        XCTAssertEqual(CalEvent.videoLenke([nil, "Bli med: https://us02web.zoom.us/j/12."])?.absoluteString, "https://us02web.zoom.us/j/12")
    }

    func testHeleDagenSlaasAv() {
        var d = EventDraft(start: tid("2026-12-31"), end: tid("2027-01-02"), allDay: true)
        XCTAssertEqual(d.tiderUtenHeleDagen().map { tekst($0.start) + "–" + tekst($0.slutt) }, "2026-12-31 09:00–2027-01-02 17:00")
        d.end = d.start
        XCTAssertEqual(d.tiderUtenHeleDagen().map { tekst($0.slutt) }, "2026-12-31 10:00")
    }
}

/// Køen til Google når Tor er uten nett
@MainActor
final class KalenderkoTester: XCTestCase {
    let konto = UUID()
    lazy var kal = GCalendar(accountID: konto, calendarID: "test", name: "Test", colorHex: "#000000", writable: true, primary: true, eier: true)
    func lager() async -> CalendarStore {
        await Maanedslager().skriv(hendelser: [], maaneder: [], kalendere: [kal])   // kalenderlista leses fra enheten ved start
        return CalendarStore(accounts: AccountStore(), settings: SettingsStore())
    }

    func testNyEndretOgSlettetUtenNettBlirIngenting() async {
        FalsktNett.utenNett()
        let s = await lager()
        let id = s.lagreIBakgrunnen(EventDraft(title: "Tur", start: tid("2026-12-31 10:00"), end: tid("2026-12-31 11:00")), in: kal, scope: .this, send: false)
        XCTAssertEqual(s.ko.count, 1)
        var e = try! XCTUnwrap(s.event(id))
        var d = EventDraft.editing(e); d.title = "Skitur"; d.start = tid("2027-01-01 10:00"); d.end = tid("2027-01-01 11:00")
        _ = s.lagreIBakgrunnen(d, in: kal, scope: .this, send: false)
        XCTAssertEqual(s.ko.map(\.title), ["Skitur"], "endringen skrives inn i den som venter")
        e = try! XCTUnwrap(s.event(id))
        XCTAssertEqual(tekst(e.start), "2027-01-01 10:00")
        s.slettIBakgrunnen(e, scope: .this, send: false)
        XCTAssertTrue(s.ko.isEmpty)
        XCTAssertNil(s.event(id))
    }

    func testInvitasjonenSendesSelvOmHendelsenRettesForDenErSendt() async {
        FalsktNett.utenNett()
        let s = await lager()
        var d = EventDraft(title: "Styremøte", start: tid("2026-12-31 10:00"), end: tid("2026-12-31 11:00"))
        d.attendees = [Attendee(email: "ola@test.no")]
        let id = s.lagreIBakgrunnen(d, in: kal, scope: .this, send: true)   // «Lagre og send invitasjon»
        var rettet = EventDraft.editing(try! XCTUnwrap(s.event(id))); rettet.location = "Møterom 2"
        _ = s.lagreIBakgrunnen(rettet, in: kal, scope: .this, send: false)   // «Lagre uten å sende» på rettingen
        XCTAssertEqual(s.ko.map(\.location), ["Møterom 2"])
        XCTAssertEqual(s.ko.map(\.send), [true], "gjestene har ikke fått invitasjonen ennå")
        s.slettIBakgrunnen(try! XCTUnwrap(s.event(id)), scope: .this, send: false)   // køen ligger på disk: rydd til neste test
        XCTAssertTrue(s.ko.isEmpty)
    }

    func testAngreSlettingFjernerDenFraKoen() async {
        FalsktNett.utenNett()
        let s = await lager()
        let e = hendelse("2026-12-31 10:00", "2026-12-31 11:00", id: kal.id + "|1")
        s.allEvents[e.id] = e
        s.slettIBakgrunnen(e, scope: .this, send: false)
        s.slettIBakgrunnen(e, scope: .this, send: false)   // dobbelttrykk
        XCTAssertEqual(s.ko.count, 1)
        XCTAssertNil(s.event(e.id))
        s.angreSlett()
        XCTAssertTrue(s.ko.isEmpty)
        XCTAssertNotNil(s.event(e.id))
    }

    /// Feiljakt 25.12.2026: «Flytt til dagen etter» regner fra hendelsens dag, kan angres og rører ikke andres eller skrivebeskyttede kalendere
    func testFlyttTilDagenEtterOgAngre() async {
        FalsktNett.utenNett()
        let s = await lager()
        let id = s.lagreIBakgrunnen(EventDraft(title: "Test", start: tid("2026-12-31 10:00"), end: tid("2026-12-31 11:00")), in: kal, scope: .this, send: false)
        let e = try! XCTUnwrap(s.event(id))
        s.flyttTilDagenEtter(e)
        XCTAssertEqual(s.event(id)?.start, tid("2027-01-01 10:00"))
        XCTAssertEqual(s.ferske([e]).map(\.start), [tid("2027-01-01 10:00")], "søket viser den nye tiden")
        s.angreFlytt()
        XCTAssertEqual(s.event(id)?.start, e.start); XCTAssertEqual(s.event(id)?.end, e.end)
        XCTAssertNil(s.melding.sistFlyttet)
        s.slettIBakgrunnen(try! XCTUnwrap(s.event(id)), scope: .this, send: false)   // køen ligger på disk: rydd til neste test
        XCTAssertTrue(s.ferske([e]).isEmpty, "slettet: borte fra søket")
        XCTAssertTrue(s.ko.isEmpty)
    }
    func testAndresOgSkrivebeskyttedeRoresIkke() async {
        FalsktNett.utenNett()
        let laast = GCalendar(accountID: konto, calendarID: "laast", name: "L", colorHex: "#000000", writable: false, primary: false, eier: false)
        let kollega = GCalendar(accountID: konto, calendarID: "kollega@oslo.lokmann.no", name: "K", colorHex: "#000000", writable: true, primary: false, eier: false)
        await Maanedslager().skriv(hendelser: [], maaneder: [], kalendere: [kal, laast, kollega])
        let s = CalendarStore(accounts: AccountStore(), settings: SettingsStore())
        let foer = s.ko.count
        for k in [laast, kollega] {
            let e = CalEvent(id: k.id + "|1", calendarKey: k.id, eventID: "1", title: "Vakt", start: tid("2026-12-31 10:00"), end: tid("2026-12-31 11:00"), allDay: false)
            s.allEvents[e.id] = e
            XCTAssertFalse(s.kanEndres(e))
            s.flyttTilDagenEtter(e)
            s.slettIBakgrunnen(e, scope: .this, send: false)
            XCTAssertEqual(s.event(e.id)?.start, e.start)
        }
        XCTAssertEqual(s.ko.count, foer)
        // Google kaller administratoren eier: kollegaens kalender kan likevel ikke velges til nye hendelser (30.12.2026)
        XCTAssertEqual(s.writableCalendars.map(\.id), [kal.id])
    }
    func testAndresJobbkalender() {
        XCTAssertEqual(["Kollega@oslo.lokmann.no", "kasserer@oslo.lokmann.no", "rom@resource.calendar.google.com", "ola@test.no"].map(GCalendar.erAnnens), [true, false, false, false])
    }
    func testHelAdresse() {
        XCTAssertEqual(["ola@test.no", " <ola@test.no>, ", "ola", "ola@test", "ola@test.", "a@b.no c@d.no"].map(Attendee.helAdresse), ["ola@test.no", "ola@test.no", nil, nil, nil, nil])
    }

    /// Google svarer på innloggingen; testen bestemmer resten
    private func google(_ svar: @escaping (NettKall) throws -> (Int, String)) {
        GoogleAuth.oppsett = GoogleOppsett(scopes: "", utgattTekst: "", refreshToken: { _ in "oppdiktet" })
        FalsktNett.sett { k in
            if k.url.host == "oauth2.googleapis.com" { return (200, #"{"access_token":"t","expires_in":3000}"#) }
            return try svar(k)
        }
    }
    private func ventTilKoenErTom(_ s: CalendarStore) async {
        for _ in 0..<50 where !s.ko.isEmpty { await s.sendKo(); try? await Task.sleep(for: .milliseconds(100)) }
        XCTAssertTrue(s.ko.isEmpty)
    }
    private func motet() -> EventDraft {
        EventDraft(title: "Møte", start: tid("2026-12-31 10:00"), end: tid("2026-12-31 11:00"), attendees: [Attendee(email: "ola@test.no")])
    }

    /// Google kan ha laget møtet selv om svaret ikke kom fram: sletting i appen må slette det der, med avlysning (22.12.2026)
    func testSlettetEtterUsikkertForsokSlettesOgsaaHosGoogle() async throws {
        let s = await lager()
        google { k in throw URLError(k.metode == "POST" ? .timedOut : .notConnectedToInternet) }
        let d = motet()
        let id = try await s.save(d, in: kal, scope: .this, send: true)
        try? await Task.sleep(for: .milliseconds(400))   // nettvakta kan prøve én gang til
        let e = try XCTUnwrap(id.flatMap { s.event($0) })
        google { k in k.metode == "DELETE" ? (204, "") : (200, #"{"items":[]}"#) }
        s.slettIBakgrunnen(e, scope: .this, send: true)
        XCTAssertNil(s.event(e.id))
        await ventTilKoenErTom(s)
        let slettet = try XCTUnwrap(FalsktNett.kall.last { $0.metode == "DELETE" })
        XCTAssertEqual(slettet.url.lastPathComponent, GoogleCalendarAPI.klientId(d.id))
        XCTAssertEqual(slettet.sporsmal("sendUpdates"), "all")
        XCTAssertFalse(FalsktNett.endringer.contains { $0.hasPrefix("POST events") }, "lages ikke på nytt")
    }

    func testEndretEtterUsikkertForsokMisterIkkeEndringen() async throws {
        let s = await lager()
        google { k in throw URLError(k.metode == "POST" ? .timedOut : .notConnectedToInternet) }
        let d = motet()
        let id = try await s.save(d, in: kal, scope: .this, send: true)
        try? await Task.sleep(for: .milliseconds(400))
        let e = try XCTUnwrap(id.flatMap { s.event($0) })
        let gid = GoogleCalendarAPI.klientId(d.id)
        google { k in
            func svar(_ tittel: String) -> String {
                #"{"id":"\#(gid)","status":"confirmed","summary":"\#(tittel)","start":{"dateTime":"2026-12-31T10:00:00+01:00"},"end":{"dateTime":"2026-12-31T11:00:00+01:00"},"attendees":[{"email":"ola@test.no"}]}"#
            }
            if k.metode == "POST" { return (409, "finnes") }
            if k.metode == "PATCH" { return (200, svar(k.json["summary"] as? String ?? "")) }
            return k.url.lastPathComponent == gid ? (200, svar("Møte")) : (200, #"{"items":[]}"#)
        }
        var ny = EventDraft.editing(e); ny.title = "Nytt navn"
        _ = s.lagreIBakgrunnen(ny, in: kal, scope: .this, send: true)
        await ventTilKoenErTom(s)
        let endret = try XCTUnwrap(FalsktNett.kall.last { $0.metode == "PATCH" })
        XCTAssertEqual(endret.url.lastPathComponent, gid)
        XCTAssertEqual(endret.json["summary"] as? String, "Nytt navn")
        XCTAssertEqual(s.event(kal.id + "|" + gid)?.title, "Nytt navn")
    }

    func testHvaSomErNettfeil() {
        XCTAssertTrue(CalendarStore.erNettfeil(CalendarAPIError.server("HTTP 503 x")))
        XCTAssertTrue(CalendarStore.erNettfeil(CalendarAPIError.needsCalendarAccess))
        XCTAssertFalse(CalendarStore.erNettfeil(CalendarAPIError.server("HTTP 400 x")))
    }
}

/// Kladden i hendelsesskjemaet (gk-felles-1-5), gjentakelse og tekster
final class SkjemaTester: XCTestCase {
    private func ny(_ tittel: String = "") -> EventDraft { var d = EventDraft.at(tid("2027-01-05")); d.title = tittel; return d }
    private func kladd(_ d: EventDraft, _ apnet: EventDraft, lagret: Date = tid("2027-01-05 12:00")) -> Hendelseskladd {
        Hendelseskladd(nokkel: Hendelseskladd.nokkel(for: d), lagret: lagret, grunnlag: d.existing == nil ? nil : .init(apnet), felt: .init(d), kalender: "k")
    }

    func testKladdenKommerTilbakeIEtTomtSkjema() {
        var d = ny("Tannlege"); d.location = "Eksempelgata 1"; d.start = tid("2027-01-08 10:00"); d.end = tid("2027-01-08 11:00")
        let k = kladd(d, ny())
        let naa = tid("2027-01-05 13:00")
        let ut = k.brukt(i: EventDraft.at(tid("2027-01-20")), naa: naa)
        XCTAssertEqual([ut?.title, ut?.location], ["Tannlege", "Eksempelgata 1"])
        XCTAssertEqual(ut?.start, d.start)
        XCTAssertNil(k.brukt(i: ny("Forslag fra e-post"), naa: naa), "et utfylt forslag beholder sin egen tekst")
        XCTAssertNil(k.brukt(i: ny(), naa: tid("2027-01-07")), "eldre enn et døgn")
    }

    func testKladdForHendelseSomFinnes() {
        let apnet = EventDraft.editing(hendelse("2027-01-08 10:00", "2027-01-08 11:00"))
        var d = apnet; d.notes = "Husk kortet"
        XCTAssertTrue(Hendelseskladd.erEndret(d, fra: apnet)); XCTAssertFalse(Hendelseskladd.erEndret(apnet, fra: apnet))
        let k = kladd(d, apnet), naa = tid("2027-01-05 13:00")
        XCTAssertEqual(k.brukt(i: EventDraft.editing(hendelse("2027-01-08 10:00", "2027-01-08 11:00")), naa: naa)?.notes, "Husk kortet")
        XCTAssertNil(k.brukt(i: EventDraft.editing(hendelse("2027-01-08 12:00", "2027-01-08 13:00")), naa: naa), "flyttet et annet sted siden")
        XCTAssertNil(k.brukt(i: ny(), naa: naa)); XCTAssertNil(k.brukt(i: EventDraft.editing(hendelse("2027-01-08 10:00", "2027-01-08 11:00", id: "k|2")), naa: naa))
    }

    @MainActor func testAvbrytForkasterOgLukkingBeholder() {
        let apnet = ny(); var d = apnet; d.title = "Halvferdig"
        let a = Kladdvakt()
        a.lagre(d, apnet: apnet, kalender: "k")
        XCTAssertEqual(Hendelseskladder.hent(for: ny())?.draft.title, "Halvferdig")
        a.slutt(d)                                        // Avbryt eller Lagre
        a.lagre(d, apnet: apnet, kalender: "k")           // arket forsvinner rett etterpå
        XCTAssertNil(Hendelseskladder.hent(for: ny()))
    }

    func testGjentakelse() {
        var r = GjentakelseValg.biweekly.regel(fra: nil)
        r?.sluttvalg = 2
        XCTAssertEqual(r?.count, 10); XCTAssertEqual(r?.sluttvalg, 2)
        XCTAssertEqual(GjentakelseValg.finn(r, egendefinert: false), .biweekly)
        XCTAssertEqual(GjentakelseValg.monthly.regel(fra: r)?.count, 10, "slutten beholdes")
        r?.veksle(dag: "FR"); r?.veksle(dag: "MO")
        XCTAssertEqual(r?.byDay, ["MO", "FR"]); XCTAssertEqual(GjentakelseValg.finn(r, egendefinert: false), .custom)
        r?.veksle(dag: "MO"); XCTAssertEqual(r?.byDay, ["FR"])
        XCTAssertNil(GjentakelseValg.none.regel(fra: r))
    }

    @MainActor func testLenkerOgKorteTekster() {
        XCTAssertEqual(["https://drive.google.com/x", "http://eksempel.no", "regnskap://bokfor", "javascript:alert(1)", "tel:123", ""].map { Notattekst.trygg($0) != nil },
                       [true, false, false, false, false, false])
        let lang = String(repeating: "ord ", count: 60)
        let kort = Endringer.kortet(lang)
        XCTAssertLessThanOrEqual(kort.count, 160); XCTAssertFalse(kort.contains("…")); XCTAssertTrue(kort.hasSuffix("ord"))
        XCTAssertEqual(Endringer.kortet("kl. 10 Åpning"), "kl. 10 Åpning")
        XCTAssertFalse(CalendarStore.erPrivatKonto("ola.nordmann@eksempel.no"))
    }
}

/// Listevisningen (Tor 22.12.2026): dagene, hvor den åpner, og klokkeslettet per dag
final class ListeTester: XCTestCase {
    let idag = tid("2026-12-22")

    func testDageneErEtAarBakoverOgToAarFram() {
        let d = Listelogikk.dager(idag: tid("2026-12-22 23:59"))
        XCTAssertEqual(d.count, 1096)
        XCTAssertEqual([tekst(d[0]), tekst(d[365]), tekst(d[1095])], ["2025-12-22 00:00", "2026-12-22 00:00", "2028-12-21 00:00"])
        XCTAssertEqual(Set(d).count, 1096, "dagene klokka stilles teller én gang")
        // Et gammelt søketreff: lista rekker dit
        XCTAssertTrue(Listelogikk.dager(idag: idag, med: tid("2023-03-01")).contains(tid("2023-03-01")))
        XCTAssertEqual(Listelogikk.dager(idag: idag, med: tid("2027-03-01")).count, 1096)
    }

    func testBareDagerMedHendelserOgEnRadForTommeMaaneder() {
        let dager = Listelogikk.dager(idag: idag).filter { $0 >= tid("2026-12-20") && $0 < tid("2027-04-01") }
        let med: Set<Date> = [tid("2026-12-24"), tid("2027-01-19"), tid("2027-03-02")]
        let r = Listelogikk.rader(dager, alltid: [idag]) { med.contains($0) }
        XCTAssertEqual(r.map { String(tekst($0.dag).prefix(10)) + ($0.tomMaaned ? " tom" : "") },
                       ["2026-12-22", "2026-12-24", "2027-01-19", "2027-02-01 tom", "2027-03-02"])
        // Valgt dag vises selv om den er tom, og da trengs ikke raden for måneden
        XCTAssertEqual(Listelogikk.rader(dager, alltid: [idag, tid("2027-02-10")]) { med.contains($0) }.map(\.dag)[3], tid("2027-02-10"))
    }

    func testAapnerDerHanVar() {
        typealias S = Listelogikk.Sted
        let sist = tid("2027-01-19")
        func start(_ forlot: S?, _ naa: S, lagret: Date? = tid("2027-01-19")) -> Date { Listelogikk.startdag(lagret: lagret, forlot: forlot, naa: naa, idag: idag) }
        XCTAssertEqual(start(nil, S(dato: idag, hopp: 0)), sist, "appen er startet på nytt")
        XCTAssertEqual(start(nil, S(dato: idag, hopp: 0), lagret: nil), idag, "første gang")
        XCTAssertEqual(start(S(dato: idag, hopp: 2), S(dato: idag, hopp: 2)), sist, "innom måneden uten å gå noe sted")
        XCTAssertEqual(start(S(dato: idag, hopp: 2), S(dato: idag, hopp: 3)), idag, "trykket «I dag» i en annen visning")
        XCTAssertEqual(start(S(dato: idag, hopp: 2), S(dato: tid("2027-05-03"), hopp: 2)), tid("2027-05-03"), "valgte en dag i måneden")
        XCTAssertEqual(start(nil, S(dato: tid("2027-05-03"), hopp: 1)), tid("2027-05-03"), "åpnet fra widgeten")
    }

    func testNotatetIRedigeringsfeltet() {
        XCTAssertEqual(Notattekst.redigerbar("Hei<br>du"), "Hei\ndu")
        XCTAssertEqual(Notattekst.redigerbar("<a href=\"https://x.no/a\">Saksliste</a>"), "Saksliste (https://x.no/a)")
        XCTAssertEqual(Notattekst.redigerbar("<a href=\"http://www.x.no/\">www.x.no</a>"), "www.x.no")
        XCTAssertEqual(Notattekst.redigerbar("Se <https://x.no>"), "Se <https://x.no>")
    }

    func testKlokkeslettForDagen() {
        let vakt = hendelse("2027-01-24 16:00", "2027-01-25 00:30")
        XCTAssertEqual(Listelogikk.tid(vakt, paa: tid("2027-01-24")), "16:00–00:30")
        XCTAssertEqual(Listelogikk.tid(vakt, paa: tid("2027-01-25")), "til 00:30")
        // Dagslista og tidslinjen (25.12.2026): ikke gårsdagens klokkeslett, og ikke start på kl. 00
        XCTAssertEqual(KalFmt.tid(vakt, paa: tid("2027-01-25")), "til 00:30")
        XCTAssertEqual(KalFmt.tid(vakt, paa: tid("2027-01-24")), KalFmt.tid(vakt))
        XCTAssertEqual(Listelogikk.tidslinjeStart([vakt], dagStart: tid("2027-01-25")), 7)
        XCTAssertEqual(Listelogikk.tidslinjeStart([vakt], dagStart: tid("2027-01-24")), 7)
        XCTAssertEqual(Listelogikk.tid(hendelse("2027-01-19 16:00", "2027-01-19 19:00"), paa: tid("2027-01-19")), "16:00–19:00")
        XCTAssertEqual(Listelogikk.tid(hendelse("2027-01-23", "2027-01-24", heldag: true), paa: tid("2027-01-23")), "hele dagen")
        let kurs = hendelse("2027-01-19 10:00", "2027-01-21 15:00")
        XCTAssertEqual(["2027-01-19", "2027-01-20", "2027-01-21"].map { Listelogikk.tid(kurs, paa: tid($0)) }, ["fra 10:00", "hele dagen", "til 15:00"])
    }

    func testForslagetTasBortEtterEnUke() {
        XCTAssertFalse(Listelogikk.forbiForslaget(idag, topp: tid("2026-12-29")))
        XCTAssertTrue(Listelogikk.forbiForslaget(idag, topp: tid("2026-12-30")))
        XCTAssertTrue(Listelogikk.forbiForslaget(idag, topp: tid("2026-12-14")))
    }

    @MainActor func testPileneGaarTilDenForsteIMaaneden() {
        let ui = MacUI.shared
        let (foer, dag) = (ui.visning, ui.dato)
        defer { ui.visning = foer; ui.dato = dag; ui.synligMåned = nil }
        ui.visning = .liste
        ui.dato = tid("2027-01-31"); ui.synligMåned = nil
        ui.bla(1); XCTAssertEqual(ui.dato, tid("2027-02-01"))
        ui.synligMåned = tid("2027-06-01")   // rullet til juni
        ui.bla(-1); XCTAssertEqual(ui.dato, tid("2027-05-01"))
        let hopp = ui.hopp
        ui.iDag(); ui.iDag()
        XCTAssertEqual(ui.hopp, hopp + 2, "«I dag» virker også når i dag alt er valgt")
        XCTAssertEqual(ui.tittel, "Juni 2027", "tittelen følger måneden øverst")
    }

    func testVaeretIOrd() {
        XCTAssertEqual(Vaerord.tekst(ikon: "sun.max.fill", hoy: -4.4), "–4°, sol")
        XCTAssertEqual(Vaerord.tekst(ikon: "cloud.fill", hoy: -0.3), "0°, skyet")
        XCTAssertEqual(["cloud.sun.snow.fill", "cloud.sleet.fill", "cloud.sun.rain.fill", "cloud.sun.fill"].map(Vaerord.ord), ["snø", "sludd", "regnbyger", "delvis skyet"])
    }
}

/// Widgetene på iPhone og Mac: hva som vises, hva som får plass, og lenkene inn i appen (22.12.2026)
final class WidgetTester: XCTestCase {
    private func bilde(_ h: [WidgetSnapshot.Event]) -> WidgetSnapshot {
        WidgetSnapshot(updated: tid("2027-01-18 08:00"), calendars: [.init(key: "k", name: "Test", colorHex: "#000000"), .init(key: "b", name: "Bursdager", colorHex: "#000000")],
                       sets: [.init(id: "s", name: "Bare test", keys: ["k"])], activeSetID: nil, hideBirthdays: false, events: h,
                       weather: [.init(day: tid("2027-01-18"), icon: "sun.max.fill", high: -4, low: -9)])
    }
    private func h(_ id: String, _ fra: String, _ til: String, heldag: Bool = false, kal: String = "k") -> WidgetSnapshot.Event {
        .init(id: id, calendarKey: kal, title: id, start: tid(fra), end: tid(til), allDay: heldag, location: nil, birthday: kal == "b")
    }
    private lazy var uke = bilde([h("kveld", "2027-01-18 13:00", "2027-01-18 22:10"), h("kontor", "2027-01-19 09:00", "2027-01-19 12:00"),
                                  h("mote", "2027-01-19 16:00", "2027-01-19 19:00"), h("kurs", "2027-01-20 15:00", "2027-01-20 17:00"),
                                  h("bursdag", "2027-01-19", "2027-01-20", heldag: true, kal: "b")])
    private func ider(_ d: [WidgetDay]) -> [[String]] { d.map { $0.items.map(\.id) } }

    func testDageneIWidgeten() {
        let e = EntryBuilder.entry(at: tid("2027-01-18 08:00"), settID: "app", visVaer: true, snap: .some(uke))
        XCTAssertEqual(ider(e.days), [["kveld"], ["bursdag", "kontor", "mote"], ["kurs"]])
        XCTAssertEqual(e.days[0].weather?.high, -4)
        XCTAssertEqual(e.next?.id, "kveld")
        XCTAssertEqual(ider(EntryBuilder.entry(at: tid("2027-01-18 08:00"), settID: "s", visVaer: false, snap: .some(uke)).days)[1], ["kontor", "mote"], "bare settet")
        XCTAssertEqual(ider(EntryBuilder.entry(at: tid("2027-01-18 22:30"), settID: nil, visVaer: false, snap: .some(uke)).days)[0], [], "i dag står der selv om alt er ferdig")
        XCTAssertFalse(EntryBuilder.entry(at: Date(), settID: nil, visVaer: true, snap: .some(nil)).hasData)
    }

    func testHvaSomFaarPlass() {
        let dager = EntryBuilder.entry(at: tid("2027-01-18 08:00"), settID: "s", visVaer: false, snap: .some(uke)).days
        // Middels på iPhone: sju linjer. Liten: seks, og den tredje dagen får ikke plass
        XCTAssertEqual(Widgetliste.fyll(dager, plass: 7) { _ in 1 }.days.map { $0.items.count }, [1, 2, 1])
        XCTAssertEqual(Widgetliste.fyll(dager, plass: 6) { _ in 1 }.days.map { $0.items.count }, [1, 2])
        // To linjer per hendelse og for lite plass: resten telles, og «2 hendelser til» får linja til den siste
        let lav = Widgetliste.fyll(dager, plass: 6) { _ in 2 }
        XCTAssertEqual(lav.days.map { $0.items.count }, [1, 0]); XCTAssertEqual(lav.hidden, 2)
        // Mac, punkter: liten (138 høy) viser i dag og i morgen, stor (350 høy) alle tre dagene
        let liten = Widgetliste.fyll(dager, plass: 138, hode: 27, linje: 21) { $0.id == "kveld" ? 36 : 21 }
        XCTAssertEqual(liten.days.map { $0.items.count }, [1, 2])
        XCTAssertEqual(Widgetliste.fyll(dager, plass: 350, hode: 27, linje: 21) { _ in 36 }.days.map { $0.items.count }, [1, 2, 1])
    }

    func testLenkeneInnIAppen() {
        let l = Kalenderlenke.hendelse(id: "konto|a+b@test.no&x|abc_20270119T150000Z", dato: tid("2027-01-19 16:00"))
        XCTAssertEqual(Kalenderlenke(l.url), l)
        XCTAssertEqual(Kalenderlenke(URL(string: "almanakk://new")!), .ny)
        XCTAssertEqual(Kalenderlenke(URL(string: "almanakk://today")!), .iDag)
        XCTAssertNil(Kalenderlenke(URL(string: "almanakk://event")!), "uten id")
        XCTAssertNil(Kalenderlenke(URL(string: "almanakk://forslag?dato=2027-01-19")!))
        XCTAssertNil(Kalenderlenke(URL(string: "https://new")!))
    }
}

@MainActor
final class WidgetskriverTester: XCTestCase {
    func testBildetTilWidgetene() async {
        let kal = GCalendar(accountID: UUID(), calendarID: "test", name: "Test", colorHex: "#000000", writable: true, primary: true, eier: true)
        await Maanedslager().skriv(hendelser: [], maaneder: [], kalendere: [kal])
        FalsktNett.utenNett()
        let s = CalendarStore(accounts: AccountStore(), settings: SettingsStore())
        for (id, dag) in [("1", "2027-01-19"), ("2", "2027-01-20"), ("3", "2027-03-01")] {
            let e = hendelse(dag + " 10:00", dag + " 11:00", id: kal.id + "|" + id, eventID: id)
            s.allEvents[e.id] = e
        }
        s.settings.hiddenEvents = ["2"]
        s.rebuild()
        let b = Widgetskriver.bilde(s, vaer: [:], from: tid("2027-01-18"), days: 33, jobb: nil)
        XCTAssertEqual(b.events.map(\.id), [kal.id + "|1"], "skjulte hendelser og måneden etter er ikke med")
        var senere = b; senere.updated = Date(timeIntervalSince1970: 0)
        XCTAssertEqual(Widgetskriver.avtrykk(b, dag: tid("2027-01-18")), Widgetskriver.avtrykk(senere, dag: tid("2027-01-18")), "tidspunktet alene gir ingen ny skriving")
        XCTAssertNotEqual(Widgetskriver.avtrykk(b, dag: tid("2027-01-18")), Widgetskriver.avtrykk(b, dag: tid("2027-01-19")), "ny dag skrives alltid")
        s.settings.hiddenEvents = []
        b.save()
        XCTAssertEqual(WidgetSnapshot.load()?.events, b.events)
    }
}
