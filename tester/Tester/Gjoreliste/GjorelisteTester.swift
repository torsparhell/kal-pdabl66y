import XCTest
import Felles
@testable import GjorelisteKjerne


/// Felles for testene: en innlogget, tom gjøreliste uten nett. Alle oppgaver er oppdiktede.
@MainActor
class ListeTest: XCTestCase {
    var s: Store!
    /// I dag, slik appen skriver det
    let idag = Day.today

    override func setUp() async throws {
        FalsktNett.utenNett()
        let okt = SupabaseOkt(access_token: "a", refresh_token: "r", expires_at: 4e9, email: "test@test.no")
        Keychain.saveAll([okt])
        API.shared.switchTo("test@test.no")
        if !API.shared.isLoggedIn { FalsktNett.sett { _ in (200, #"{"access_token":"a","refresh_token":"r","expires_in":99999999,"user":{"email":"test@test.no"}}"#) }
            try await API.shared.signIn(email: "test@test.no", password: "x"); FalsktNett.utenNett() }
        for n in ["dagsmalNadd", "dagsmalPlan", "listSettings", Store.ajourNokkel] { UserDefaults.standard.removeObject(forKey: n) }
        LocalCache.clear()
        s = Store()
        s.syncReminders = false
        s.naddKart = [:]; s.dagsmalPlan = nil
        s.settings.spill = ["gull": "av", "dagsmal": "pa", "ajour": "pa", "merke": "av"]
    }

    func oppgave(_ id: String, _ t: String = "Test", _ endre: (inout TaskRow) -> Void = { _ in }) -> TaskRow {
        var r = TaskRow(id: id, t: t, p: "inn", i: 1, done: false, dropped: false, log: [], created_at: Day.add(idag, -4) + "T10:00:00Z")
        endre(&r); return r
    }
    func hent(_ id: String) -> TaskRow { s.tasks.first { $0.id == id }! }
    func stille() async { await s.ventPaKo() }
}

/// Innloggingen går ut eller mangler koden (29.12.2026): lista og køen beholdes
@MainActor
final class KontoTester: ListeTest {
    override func setUp() async throws { try await super.setUp(); Store.ettForsok = true }
    override func tearDown() async throws { Store.ettForsok = false }
    func konto(_ e: String) -> SupabaseOkt { SupabaseOkt(access_token: "a", refresh_token: "r-" + e, expires_at: 4e9, email: e) }

    func testUtloptInnloggingBeholderKoOgKonto() async {
        s.tasks = [oppgave("a")]
        await s.iKo(.oppdater("tasks", "a", ["i": 2])); await stille()
        FalsktNett.sett { k in k.sti.hasSuffix("/token") ? (400, "{}") : (401, "{}") }
        await s.load()
        XCTAssertFalse(s.loggedIn); XCTAssertEqual(s.ko.map(\.radId), ["a"]); XCTAssertEqual(s.tasks.count, 1)
        XCTAssertEqual(API.shared.email, "test@test.no")
        FalsktNett.utenNett(); API.shared.taInn(konto("test@test.no")); await s.accountAdded()
        XCTAssertTrue(s.loggedIn); XCTAssertEqual(s.ko.map(\.radId), ["a"], "samme konto: køen sendes når nettet er der")
    }
    func testAnnenKontoFaarIkkeKoenOgDenKommerTilbake() async {
        s.tasks = [oppgave("a")]
        await s.iKo(.oppdater("tasks", "a", ["i": 2])); await stille()
        API.shared.taInn(konto("annen@test.no")); await s.accountAdded()
        XCTAssertTrue(s.ko.isEmpty); XCTAssertTrue(s.tasks.isEmpty)
        API.shared.taInn(konto("test@test.no")); await s.accountAdded()
        XCTAssertEqual(s.ko.map(\.radId), ["a"]); XCTAssertEqual(s.tasks.map(\.id), ["a"])
    }
}

@MainActor
final class DagTester: ListeTest {
    func testDatoregningOverAarsskifteOgSommertid() {
        XCTAssertEqual(Day.add("2026-12-31", 1), "2027-01-01")
        XCTAssertEqual(Day.add("2027-01-01", -1), "2026-12-31")
        XCTAssertEqual(Day.add("2027-03-27", 2), "2027-03-29")
        XCTAssertEqual(Day.add("2026-10-24", 2), "2026-10-26")
        XCTAssertEqual(Day.diff("2027-01-02", "2026-12-30"), 3)
        XCTAssertEqual(Day.diff("2027-03-29", "2027-03-27"), 2, "døgnet med 23 timer")
        XCTAssertEqual(Day.diff("2026-10-26", "2026-10-24"), 2)
        XCTAssertEqual(Day.label("2027-01-05", today: "2026-12-31"), "tir 5.1")
    }
    func testRettEtterMidnattTellerPaaDenNyeDagen() {
        XCTAssertEqual(s.lokalDag("2026-12-31T23:30:00Z"), "2027-01-01")
        XCTAssertEqual(s.lokalDag("2026-12-31T22:59:59.123456+00:00"), "2026-12-31")
        s.tasks = [oppgave("a") { $0.done = true; $0.done_at = "2026-12-31T23:30:00Z" }]
        XCTAssertEqual(s.stats(on: "2027-01-01").n, 1)
        XCTAssertEqual(s.stats(on: "2026-12-31").n, 0)
    }
}

@MainActor
final class AvkryssingTester: ListeTest {
    func testVanligOppgave() async {
        s.tasks = [oppgave("a")]
        await s.complete(s.tasks[0])
        XCTAssertEqual(hent("a").done, true)
        XCTAssertEqual(s.lokalDag(hent("a").done_at), idag)
        XCTAssertEqual(s.todayStats().n, 1)
        XCTAssertFalse(s.openList().contains { $0.id == "a" })
        await stille()
        XCTAssertEqual(s.ko.map(\.radId), ["a"])
        XCTAssertEqual(Set(s.ko[0].dict.keys), ["done", "done_at"], "bare det som er endret sendes")
    }

    func testDobbelttrykkGirEnAvkryssing() async {
        s.tasks = [oppgave("a") { $0.e = 7 }]
        let t = s.tasks[0]
        await s.complete(t); await s.complete(t)
        XCTAssertEqual(hent("a").log, [idag])
    }

    func testGjentakendeKommerTilbakeOgAngreTarBortDagen() async throws {
        s.tasks = [oppgave("a") { $0.e = 14; $0.log = ["2026-01-01"]; $0.next = self.idag }]
        await s.complete(s.tasks[0])
        XCTAssertEqual(hent("a").next, Day.add(idag, 14))
        XCTAssertEqual(hent("a").snooze, Day.add(idag, 14))
        XCTAssertNotEqual(hent("a").done, true)
        XCTAssertFalse(s.isOpen(hent("a")))
        XCTAssertEqual(s.todayStats().n, 1)
        await s.undo(try XCTUnwrap(s.undoItem))
        XCTAssertEqual(hent("a").log, ["2026-01-01"])
        XCTAssertEqual(hent("a").next, idag)
        XCTAssertEqual(s.todayStats().n, 0)
        XCTAssertTrue(s.isOpen(hent("a")))
    }

    func testAvkryssetIWidgetenIGaarForesPaaIGaar() async {
        s.tasks = [oppgave("a") { $0.e = 7 }]
        await s.complete(s.tasks[0], fromReminders: true, nar: Date().addingTimeInterval(-86400))
        XCTAssertEqual(hent("a").log, [Day.add(idag, -1)])
        XCTAssertEqual(hent("a").next, Day.add(idag, 6))
    }

    func testAlleredeGjortFraSiri() {
        XCTAssertEqual(Store.alleredeGjort("at jeg har kjøpt tannbørste"), "Kjøpt tannbørste")
        XCTAssertEqual(Store.alleredeGjort("Gjort: ringt banken"), "Ringt banken")
        XCTAssertNil(Store.alleredeGjort("kjøpe tannbørste"))
        XCTAssertNil(Store.alleredeGjort("jeg har møte i morgen"))
    }

    func testStegVisesEttOmGangen() {
        s.tasks = (1...3).map { n in oppgave("s\(n)") { $0.kjede_id = "k"; $0.steg = n } }
        XCTAssertEqual(s.openList().map(\.id), ["s1"])
        s.tasks[0].done = true
        XCTAssertEqual(s.openList().map(\.id), ["s2"])
    }
}

@MainActor
final class LagtBortTester: ListeTest {
    func testIkkeNaaVelgerDagenMedFaerrest() {
        s.tasks = [2, 2, 3, 5, 6].enumerated().map { i, d in oppgave("a\(i)") { $0.snooze = Day.add(self.idag, d) } }
        XCTAssertEqual(s.ikkeNaaDato(), Day.add(idag, 4))
        s.tasks = []
        XCTAssertEqual(s.ikkeNaaDato(), Day.add(idag, 2))
    }
    func testKommerTilbakeSammeDag() {
        s.tasks = [oppgave("a") { $0.snooze = self.idag }, oppgave("b") { $0.snooze = Day.add(self.idag, 1) }]
        XCTAssertEqual(s.openList().map(\.id), ["a"])
        XCTAssertEqual(s.lagtBortList().map(\.id), ["b"])
    }
    func testTekstenSierAldriDato() async {
        s.tasks = [oppgave("a"), oppgave("b")]
        await s.leggBortLenge(s.tasks[0], ubestemt: true)
        await s.leggBortLenge(s.tasks[1], ubestemt: false)
        XCTAssertEqual(s.lagtBortTekst(hent("a")), "På ubestemt tid")
        XCTAssertEqual(s.lagtBortTekst(hent("b")), "Kommer tilbake om 28 dager")
        XCTAssertTrue(s.erLangtBort(hent("a")))
    }
}

/// Dagsmål, poeng og ajour (DESIGN: «mer ut enn inn»)
@MainActor
final class DagsmalTester: ListeTest {
    let na = Day.nowISO()

    func testUtenPlanErMaaletDetSomKomInnPlussFem() {
        XCTAssertEqual(s.dagsmal, 8, "minst åtte")
        s.tasks = (0..<6).map { oppgave("n\($0)") { $0.created_at = self.na } }
        XCTAssertEqual(s.dagsmal, 11)
        s.tasks = (0..<40).map { oppgave("n\($0)") { $0.created_at = self.na } }
        XCTAssertEqual(s.dagsmal, 20, "høyst tjue")
    }

    func testPlanenGjelderBareIDag() {
        s.dagsmalPlan = DagsmalPlan(dag: idag, ned: 4, min: 6, maks: 15, lose: 2)
        XCTAssertEqual(s.dagsmal, 8)
        s.dagsmalPlan = DagsmalPlan(dag: Day.add(idag, -1), ned: 12, min: 6, maks: 15, lose: 2)
        XCTAssertEqual(s.dagsmal, 8, "gårsdagens plan brukes ikke")
        s.dagsmalPlan = DagsmalPlan(dag: idag, ned: 30, min: 6, maks: 15)
        XCTAssertEqual(s.dagsmal, 15)
    }

    func testHvaSomTellerSomUnna() {
        s.tasks = [oppgave("gjort") { $0.done = true; $0.done_at = self.na }, oppgave("strøket") { $0.dropped = true; $0.done_at = self.na },
                   oppgave("rutine") { $0.e = 1; $0.log = [self.idag] }, oppgave("åpen"),
                   oppgave("tody-x") { $0.done = true; $0.done_at = self.na }]
        XCTAssertEqual(s.lukketEkte(on: idag), 3)
        XCTAssertEqual(s.lukket(on: idag), 4, "husarbeid teller i dagsmålet")
        s.wins = [Win(id: "brev-svar-1", d: idag, pts: 10), Win(id: "utsatt-a-\(idag)", d: idag, pts: 3), Win(id: "spill-1", d: idag, pts: 500),
                  Win(id: "regnskap-1", d: idag, pts: 34)]
        XCTAssertEqual(s.lukket(on: idag), 6, "svar i Brev og lagt bort teller, bonus gjør ikke, 34 løse poeng er ikke en oppgave ennå")
        s.wins.append(Win(id: "regnskap-2", d: idag, pts: 1))
        XCTAssertEqual(s.lukket(on: idag), 7)
        XCTAssertEqual(s.lukket(on: Day.add(idag, -1)), 0)
    }

    func testNyttEtterAtMaaletErNaaddTellerIMorgen() {
        s.tasks = [oppgave("før") { $0.created_at = self.idag + "T00:10:00+01:00" }]
        XCTAssertEqual(s.innPaDag(idag), 1)
        s.naddKart[idag] = ISO8601DateFormatter().string(from: Date().addingTimeInterval(-60))
        s.tasks = [oppgave("etter") { $0.created_at = self.na }]
        XCTAssertEqual(s.innPaDag(idag), 0)
        XCTAssertEqual(s.innPaDag(Day.add(idag, 1)), 1)
        XCTAssertEqual(s.etterMal, 1)
    }

    func testLagtBortGirPoengEnGangPerDag() async {
        s.tasks = [oppgave("a")]
        let en = await s.utsattPoeng(s.tasks[0], til: Day.add(idag, 1)); XCTAssertNil(en, "én dag fram teller ikke")
        let to = await s.utsattPoeng(s.tasks[0], til: Day.add(idag, 2)); XCTAssertNotNil(to)
        let igjen = await s.utsattPoeng(s.tasks[0], til: Day.add(idag, 5)); XCTAssertNil(igjen)
        XCTAssertEqual(s.wins.count, 1)
    }

    func testPoengeneSynkerAldriMensOppgavenLigger() {
        let t = oppgave("a") { $0.hast = 4; $0.hast_maks = 16 }, uten = oppgave("a") { $0.hast = 4 }
        XCTAssertEqual(s.pts(t) - s.pts(uten), 6)
        let eldre = oppgave("a") { $0.created_at = Day.add(self.idag, -20) + "T10:00:00Z" }
        XCTAssertEqual(s.pts(eldre) - s.pts(oppgave("a")), 8, "ett poeng annenhver dag")
    }

    func testAjourdato() {
        // 10 åpne. I dag er 4 gjort: 7·4/28 = 1 per dag → ajour om 10 dager
        let gjort = (0..<4).map { oppgave("g\($0)") { $0.done = true; $0.done_at = self.na } }
        s.tasks = (0..<10).map { oppgave("å\($0)") { $0.created_at = "2026-01-01T10:00:00Z" } } + gjort.map { var t = $0; t.created_at = "2026-01-01T10:00:00Z"; return t }
        XCTAssertEqual(s.apneGjoremal, 10)
        XCTAssertEqual(s.ajourDato(), Day.add(idag, 10))
        let t = s.ajourTidligere()
        XCTAssertEqual(t?.antall, 1)
        s.tasks = (0..<3).map { oppgave("å\($0)") { $0.created_at = "2026-01-01T10:00:00Z" } }
        XCTAssertNil(s.ajourDato(), "uten fart finnes ingen dato")
        XCTAssertEqual(s.ajourTekst(), "Ajour: 1 til om dagen")
        s.tasks = (0..<8).map { oppgave("n\($0)") { $0.created_at = self.na } }
        XCTAssertEqual(s.ajourTekst(), "Ajour: 2 til om dagen", "8 inn i dag veier 7 av 28: to per dag for mye (Tor 22.12.2026: det ekte tallet)")
        s.tasks = []
        XCTAssertEqual(s.ajourTekst(), "Ajour!")
    }

    func testDagerPaaRadBrytesIkkeOmMorgenen() {
        s.tasks = [oppgave("a") { $0.e = 1; $0.log = [Day.add(self.idag, -1), Day.add(self.idag, -2), Day.add(self.idag, -4)] }]
        XCTAssertEqual(s.streak(), 2)
        s.tasks[0].log?.append(idag)
        XCTAssertEqual(s.streak(), 3)
    }

    func testRekkefolgenFolgerPrioritetOgFrist() {
        s.tasks = [oppgave("vanlig"), oppgave("dempet") { $0.imp = 1 }, oppgave("hevet") { $0.imp = 5 }, oppgave("frist") { $0.frist = self.idag }]
        XCTAssertEqual(s.ranked(s.tasks).map(\.id), ["hevet", "frist", "vanlig", "dempet"])
    }
}

/// Køen: ingenting Tor gjør uten nett går tapt, og ingenting låser den
@MainActor
final class GjorelisteKoTester: ListeTest {
    func testNettfeilOgServerfeilBeholderKoen() async {
        for svar in [nil, 401, 408, 429, 500, 503] as [Int?] {
            s.ko = [.oppdater("tasks", "a", ["t": "x"]), .slett("tasks", "b")]
            FalsktNett.sett { k in
                if k.sti.contains("auth") { throw URLError(.timedOut) }
                guard let svar else { throw URLError(.networkConnectionLost) }
                return (svar, "")
            }
            await s.sendKo()
            XCTAssertEqual(s.ko.map(\.radId), ["a", "b"], "svar \(String(describing: svar))")
        }
    }

    func testAvvistEndringTasUtOgTorFaarBeskjed() async {
        s.ko = [.oppdater("tasks", "a", ["t": "x"]), .oppdater("tasks", "b", ["t": "y"])]
        FalsktNett.sett { k in k.sporsmal("id") == "eq.a" ? (400, "{}") : (200, "[]") }
        await s.sendKo()
        XCTAssertTrue(s.ko.isEmpty)
        XCTAssertNotNil(s.error)
        XCTAssertEqual(FalsktNett.endringer, ["PATCH tasks", "PATCH tasks"])
    }

    func testInnsettingSomAltFinnesRegnesSomSendt() async {
        s.ko = [.settInn("tasks", "a", ["id": "a", "t": "x"])]
        FalsktNett.sett { _ in (409, "{}") }
        await s.sendKo()
        XCTAssertTrue(s.ko.isEmpty); XCTAssertNil(s.error)
    }

    func testKoenOverleverAtAppenLukkes() async {
        _ = await s.add("Kjøp melk")
        await stille()
        LocalCache.flush()
        let ny = Store()
        XCTAssertEqual(ny.ko.map(\.art), [.settInn])
        XCTAssertEqual(ny.tasks.map(\.t), ["Kjøp melk"])
    }

    /// ⌘Q på Mac mens Tor skriver i notatet (kontroll 26.12.2026, tekst-1): teksten og køen skal være på disk idet
    /// funksjonen svarer. Testen venter ikke på noe – slik er det når appen lukkes.
    func testTekstenVedAvslutningErPaaDiskMedEnGang() {
        s.tasks = [oppgave("a", "Ring banken") { $0.w = "gammelt notat" }, oppgave("b")]
        s.endreTekstStraks(s.tasks[0], tittel: "Ring banken", notat: "  Spør om kortet\n")
        let ny = Store()
        XCTAssertEqual(ny.tasks.first { $0.id == "a" }?.w, "Spør om kortet")
        XCTAssertEqual(ny.ko.map(\.radId), ["a"])
        XCTAssertEqual(Set(ny.ko[0].dict.keys), ["w"], "bare notatet er endret")
        // Uendret tekst og tom tittel gir ingen ny endring i køen
        s.endreTekstStraks(hent("a"), tittel: "Ring banken", notat: "Spør om kortet")
        s.endreTekstStraks(hent("b"), tittel: "  ", notat: "x")
        XCTAssertEqual(s.ko.count, 1)
        XCTAssertEqual(hent("b").t, "Test")
    }

    /// Det siste Tor gjorde før ⌘Q: kopien skrives ellers i bakgrunnen, så her ventes det til den er på disk
    func testSkrivForAvslutningTarMedKoen() {
        s.tasks = [oppgave("a")]
        s.ko = [.oppdater("tasks", "a", ["done": true])]
        s.skrivForAvslutning()
        XCTAssertEqual(Store().ko.map(\.radId), ["a"])
    }

    /// Kopien leses før første skjerm, så gamle ferdige oppgaver skal ikke med i den (yt-gjoreliste-13)
    func testGamleFerdigeErUteAvKopienSomLesesVedStart() {
        s.tasks = [oppgave("apen"), oppgave("nylig") { $0.done = true; $0.done_at = Day.add(self.idag, -59) + "T10:00:00Z" },
                   oppgave("gammel") { $0.done = true; $0.done_at = Day.add(self.idag, -61) + "T10:00:00Z" },
                   oppgave("gjentas") { $0.e = 7; $0.done = true; $0.done_at = Day.add(self.idag, -90) + "T10:00:00Z" }]
        s.saveCache(); LocalCache.flush()
        XCTAssertEqual(Store().tasks.map(\.id), ["apen", "nylig", "gjentas"])
    }

    func testEndringerSomVenterLeggesOppaaDetSomHentes() async {
        s.tasks = [oppgave("a"), oppgave("ny", "Laget uten nett"), oppgave("c")]
        s.ko = [.oppdater("tasks", "a", ["t": "Endret her", "snooze": NSNull()]), .settInn("tasks", "ny", [:]), .slett("tasks", "b")]
        let ut = s.medKo([oppgave("a", "Fra serveren") { $0.snooze = "2027-01-01"; $0.hast = 9 }, oppgave("b"), oppgave("d")])
        XCTAssertEqual(ut.map(\.id), ["a", "d", "ny"])
        XCTAssertEqual(ut[0].t, "Endret her"); XCTAssertNil(ut[0].snooze)
        XCTAssertEqual(ut[0].hast, 9, "det Claude har endret i mellomtiden blir stående")
    }
}

/// Handlelista (Handle, Gjøreliste og Hjem)
@MainActor
final class HandleTester: XCTestCase {
    var l: HandleLager!
    override func setUp() async throws {
        FalsktNett.utenNett(); HandleOppsett.tilgang = { "a" }
        HandleLager.felles.tomAlt(); l = HandleLager()
    }

    func testSammeVareLeggesIkkeTilToGanger() {
        XCTAssertEqual(l.leggTil(" Melk "), .ny); XCTAssertEqual(l.leggTil("melk"), .fantes); XCTAssertEqual(l.leggTil("  "), .tom)
        XCTAssertEqual(l.varer.map(\.tekst), ["Melk"])
    }

    func testAvkryssetOgAngret() async {
        l.leggTil("Melk"); try? await Task.sleep(for: .milliseconds(5)); l.leggTil("Egg")
        await vent { self.l.frakoblet != nil }
        l.kryssAv(l.varer[0])
        XCTAssertEqual(l.varer.map(\.tekst), ["Egg"]); XCTAssertEqual(l.handlet.map(\.tekst), ["Melk"])
        l.angreSiste()
        XCTAssertEqual(l.varer.map(\.tekst), ["Melk", "Egg"], "tilbake på sin gamle plass")
        XCTAssertTrue(l.handlet.isEmpty)
    }

    func testSlettingSendesForstNaarAngrefristenErUte() async {
        FalsktNett.sett { _ in (201, "") }
        l.leggTil("Melk"); await vent { self.l.ko.isEmpty }
        let id = l.varer[0].id
        l.slett(l.varer[0])
        XCTAssertEqual(l.antallVenter, 1); XCTAssertTrue(l.ko.isEmpty)
        let ferdig = await l.sendForUtlogging()
        XCTAssertTrue(ferdig)
        XCTAssertEqual(FalsktNett.kall.filter { $0.json["id"] as? String == id || $0.sporsmal("id") == "eq." + id }.map(\.metode), ["POST", "DELETE"])
    }

    func testKoenSendesIRekkefolgeOgOverleverOmstart() async {
        l.leggTil("Melk"); l.kryssAv(l.varer[0])
        await vent { self.l.frakoblet != nil }
        let ny = HandleLager()
        XCTAssertEqual(ny.ko.map(\.art), [.settInn, .oppdater])
        FalsktNett.sett { _ in (200, "") }
        await ny.sendVentende()
        XCTAssertTrue(ny.ko.isEmpty)
        XCTAssertEqual(FalsktNett.endringer, ["POST hjem_liste", "PATCH hjem_liste"])
        XCTAssertEqual(FalsktNett.kall.last?.json["done"] as? Bool, true)
    }

    func testEldreSvarFraServerenOverskriverIkkeNyEndring() async {
        FalsktNett.sett { k in
            if k.metode != "GET" { return (200, k.sti.contains("rpc") ? "[]" : "") }
            Thread.sleep(forTimeInterval: 0.3)
            return (200, k.sporsmal("done") == "eq.false" ? #"[{"id":"x","tekst":"Gammel","done":false,"created_at":"2026-12-01T10:00:00Z"}]"# : "[]")
        }
        async let henting: Void = l.last(alt: true)
        try? await Task.sleep(for: .milliseconds(100))
        l.leggTil("Ny")
        await henting
        XCTAssertEqual(l.varer.map(\.tekst), ["Ny"])
    }

    func testTekst() {
        XCTAssertEqual(HandleLager.varetekst(["Melk", "Egg", "Kaffe"]), "Melk, egg og kaffe")
        XCTAssertEqual(HandleLager.varetekst((1...8).map { "V\($0)" }), "V1, v2, v3, v4, v5 og 3 til")
    }
}

final class LagtBortTekstTester: XCTestCase {
    func testGrunnenFaarPunktum() {
        XCTAssertEqual(Store.medPunktum("Venter på bilder fra fotografen"), "Venter på bilder fra fotografen.")
        XCTAssertEqual(Store.medPunktum("Er det klart? "), "Er det klart?")
    }
}

private typealias UserDefaults = GjorelisteKjerne.UserDefaults
