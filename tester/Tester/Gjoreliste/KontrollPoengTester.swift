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

    func testLagtBortISamtalenGirPoengSomIAppen() async {
        s.tasks = [oppgave("a"), oppgave("b")]
        await s.utsett(s.tasks[0], til: Day.add(idag, 3))
        XCTAssertEqual(hent("a").snooze, Day.add(idag, 3))
        XCTAssertEqual(s.wins.map(\.id), ["utsatt-a-\(idag)"], "«på lørdag» i Ring meg-samtalen gir poeng, som Ikke nå i appen")
        await s.utsett(s.tasks[1], til: Day.add(idag, 1))
        XCTAssertEqual(s.wins.count, 1, "én dag fram gir ikke poeng, heller ikke i appen")
    }
}
