import XCTest
import Felles
@testable import GjorelisteKjerne

/// Kontrollrunden 26.12.2026: poeng og ringer skal telle likt uansett hvor Tor gjør tingen. Oppdiktede oppgaver.
@MainActor
final class KontrollPoengTester: ListeTest {
    func testFontenenTellerIHjemmeRingen() {
        let na = Day.nowISO()
        s.tasks = [oppgave("fontvann") { $0.e = 7; $0.log = [self.idag] },
                   oppgave("fontfilter") { $0.done = true; $0.done_at = na },
                   oppgave("tody-bad-speil") { $0.e = 14; $0.log = [self.idag] },
                   oppgave("tody-kitchen-do-the-dishes") { $0.e = 1; $0.log = [self.idag] },
                   oppgave("kjede-12345678-oppvask-inn") { $0.done = true; $0.done_at = na },
                   oppgave("vanlig") { $0.done = true; $0.done_at = na }]
        XCTAssertEqual(s.hjemmeGjort(on: idag), 3, "fontenen (to) og speilet teller; oppvasken fra kjeden, «neste steg» og vanlige gjøremål gjør ikke")
        XCTAssertEqual(s.hjemmeGjort(on: Day.add(idag, -1)), 0)
    }

    // MARK: Fontenen øverst og husarbeid i Historikk (Tor 28.12.2026)

    func testFontenenStarOverstNarDenErForfalt() {
        s.tasks = [oppgave("hevet") { $0.imp = 5; $0.frist = self.idag },
                   oppgave("fontrens") { $0.e = 14; $0.next = Day.add(self.idag, -8); $0.snooze = $0.next; $0.imp = 1 },
                   oppgave("fontvann") { $0.e = 7; $0.next = Day.add(self.idag, -1); $0.snooze = $0.next },
                   oppgave("fontfilter") { $0.e = 28; $0.next = Day.add(self.idag, 6); $0.snooze = $0.next }]
        XCTAssertEqual(s.fonteneForfalt().map(\.id), ["fontrens", "fontvann"])
        XCTAssertEqual(s.todoList().map(\.id), ["fontrens", "fontvann", "hevet"])
        XCTAssertEqual(s.openList().map(\.id), ["fontrens", "fontvann", "hevet"])
        XCTAssertEqual(s.husarbeidListe().map(\.id), ["fontrens", "fontvann"])
        XCTAssertEqual(s.sideTall().husarbeid, 2)
    }

    func testHusarbeidSomGjentasIHistorikkMedAngre() async {
        let for_ = Day.add(idag, -8)
        s.tasks = [oppgave("fontrens") { $0.e = 14; $0.next = for_; $0.snooze = for_; $0.log = ["2026-01-02"] }, oppgave("vanlig") { $0.e = 7 }]
        await s.complete(s.tasks[0])
        await s.complete(s.tasks[1])
        XCTAssertEqual(hent("fontrens").next, Day.add(idag, 14))
        XCTAssertTrue(s.fonteneForfalt().isEmpty, "krysset av: ikke øverst lenger")
        let rader = s.historikk().filter { $0.hendelse != nil }
        XCTAssertEqual(rader.map { $0.hendelse?.task_id }, ["fontrens"], "vanlige gjentakende gjøremål er ikke husarbeid")
        await s.angreHendelse(rader[0].hendelse!)
        XCTAssertEqual(hent("fontrens").next, for_)
        XCTAssertEqual(hent("fontrens").snooze, for_)
        XCTAssertEqual(hent("fontrens").log, ["2026-01-02"])
        XCTAssertEqual(s.fonteneForfalt().map(\.id), ["fontrens"])
        XCTAssertEqual(s.historikk().first?.hendelse?.angret, true)
    }

    func testAngreEnEldreAvkryssingLarNesteGangSta() {
        let p = oppgave("fontvann") { $0.e = 7; $0.next = "2026-03-01"; $0.snooze = "2026-03-01"; $0.log = [] }
        let cur = oppgave("fontvann") { $0.e = 7; $0.next = "2026-03-17"; $0.snooze = "2026-03-17"; $0.log = ["2026-03-02", "2026-03-10"] }
        let n = Store.utenAvkryssing(cur, forrige: p, dag: "2026-03-02", today: "2026-03-11")
        XCTAssertEqual(n.log, ["2026-03-10"])
        XCTAssertEqual(n.next, "2026-03-17")
    }

    func testLagtBortISamtalenGirPoengSomIAppen() async {
        s.tasks = [oppgave("a"), oppgave("b")]
        await s.utsett(s.tasks[0], til: Day.add(idag, 3))
        XCTAssertEqual(hent("a").snooze, Day.add(idag, 3))
        XCTAssertEqual(s.wins.map(\.id), ["utsatt-a-\(idag)"], "«på lørdag» i Ring meg-samtalen gir poeng, som Ikke nå i appen")
        await s.utsett(s.tasks[1], til: Day.add(idag, 1))
        XCTAssertEqual(s.wins.count, 1, "én dag fram gir ikke poeng, heller ikke i appen")
    }
}
