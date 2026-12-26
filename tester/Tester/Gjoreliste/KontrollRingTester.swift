import XCTest
import Felles
@testable import GjorelisteKjerne

/// Telefonen i testene: sier det den blir bedt om, og «hører» svarene testen har lagt inn.
@MainActor
final class FalskPrat: RingPrat {
    var kanLytte = true
    var svar: [String?]
    var sagt: [String] = []
    /// Kalles idet svaret er hørt (testen legger på her)
    var vedSvar: (() -> Void)?
    init(_ svar: [String?]) { self.svar = svar }
    func si(_ tekst: String) async { if !Task.isCancelled { sagt.append(tekst) } }
    func vent() async -> String? {
        vedSvar?()
        return svar.isEmpty ? nil : svar.removeFirst()
    }
}

/// Kontrollrunden 26.12.2026: «Ring meg»-samtalen. Oppdiktede oppgaver, ingen telefon og ikke noe nett.
@MainActor
final class KontrollRingTester: ListeTest {
    override func setUp() async throws {
        try await super.setUp()
        for n in ["ringTarDet", "ringNaarHjemme"] { UserDefaults.standard.removeObject(forKey: n) }
    }

    /// Tekstene er bare navnene sine, så testen ser hva som ble sagt
    func samtale() -> RingSamtale {
        RingSamtale(store: s, tekst: { id, _ in id },
                    utenNett: { $0.contains("ikke nå") ? "ikke_naa" : ($0.contains("gjort") ? "gjort" : nil) },
                    fristForSending: 0.2)
    }

    func testSvarHortForHanLaPaaLagres() async {
        s.tasks = [oppgave("a"), oppgave("b")]
        let prat = FalskPrat(["gjort", "gjort"])
        let sam = samtale(), liste = s.tasks
        let jobb = Task { await sam.manus(prat, liste) }
        prat.vedSvar = { jobb.cancel() }   // han legger på idet han har svart
        await jobb.value
        XCTAssertEqual(hent("a").done, true, "«gjort» og rett på: svaret gjelder")
        XCTAssertNotEqual(hent("b").done, true, "neste oppgave er ikke lest opp, og krysses ikke av")
        await stille()
    }

    func testSvarTolketAvServerenLagresSelvOmHanLaPaa() async {
        let dag = Day.add(idag, 3)
        s.tasks = [oppgave("a")]
        FalsktNett.sett { k in
            if k.sti.hasSuffix("/gjoreliste-ring") { return (200, "{\"handling\":\"utsett\",\"til\":\"\(dag)\",\"svar\":\"Lagt bort.\"}") }
            throw URLError(.notConnectedToInternet)
        }
        let prat = FalskPrat(["på lørdag"])
        let sam = samtale(), liste = s.tasks
        let jobb = Task { await sam.manus(prat, liste) }
        prat.vedSvar = { jobb.cancel() }
        await jobb.value
        XCTAssertEqual(hent("a").snooze, dag, "tolkingen på serveren avbrytes ikke når han legger på")
        XCTAssertEqual(s.wins.count, 1, "lagt bort tre dager gir poeng, som i appen")
        await stille()
    }

    func testIngentingHortNaarHanLaPaaGjorIngenting() async {
        s.tasks = [oppgave("a")]
        let prat = FalskPrat([nil])
        let sam = samtale(), liste = s.tasks
        let jobb = Task { await sam.manus(prat, liste) }
        prat.vedSvar = { jobb.cancel() }
        await jobb.value
        XCTAssertNotEqual(hent("a").done, true)
        XCTAssertTrue(s.ko.isEmpty)
    }

    func testSvaretSiesUtenAaVentePaaSendingen() async {
        s.tasks = [oppgave("a")]
        FalsktNett.sett { k in
            if k.metode == "PATCH" { Thread.sleep(forTimeInterval: 1.5); return (204, "") }   // tregt nett idet han går ut døra
            throw URLError(.notConnectedToInternet)
        }
        let prat = FalskPrat(["gjort"])
        let start = Date()
        await samtale().manus(prat, s.tasks)
        XCTAssertLessThan(Date().timeIntervalSince(start), 1.0, "stemmen venter ikke på at endringen er sendt")
        XCTAssertEqual(prat.sagt, ["innledningTest.sporsmal", "gjort", "avslutning"])
        XCTAssertEqual(hent("a").done, true)
        await stille()
        XCTAssertTrue(s.ko.isEmpty, "endringen sendes ferdig etterpå")
    }

    func testTregTolkingSierEtOyeblikk() async {
        s.tasks = [oppgave("a")]
        FalsktNett.sett { k in
            if k.sti.hasSuffix("/gjoreliste-ring") { Thread.sleep(forTimeInterval: 0.6); return (200, #"{"handling":"tar_det"}"#) }
            throw URLError(.notConnectedToInternet)
        }
        var sam = samtale()
        sam.tregTolking = 0.1
        let prat = FalskPrat(["jeg ordner det i kveld"])
        await sam.manus(prat, s.tasks)
        XCTAssertEqual(prat.sagt, ["innledningTest.sporsmal", "vent", "tar_det", "avslutning"])
        XCTAssertTrue(RingRegler.tarDet.contains("a"))
        XCTAssertNotEqual(hent("a").done, true)
    }

    func testToMinutterGjelderBareDetHanHarLovet() {
        // Oppgave «a» er lovet («jeg tar det»). En samtale om «b» et annet sted skal vente en halvtime, som ellers.
        XCTAssertFalse(RingRegler.kanRinge(sekunderSidenSist: 5 * 60, oppgaver: ["b"], lovet: ["a"]))
        XCTAssertTrue(RingRegler.kanRinge(sekunderSidenSist: 5 * 60, oppgaver: ["a", "b"], lovet: ["a"]))
        XCTAssertFalse(RingRegler.kanRinge(sekunderSidenSist: 60, oppgaver: ["a"], lovet: ["a"]), "aldri oftere enn hvert andre minutt")
        XCTAssertTrue(RingRegler.kanRinge(sekunderSidenSist: 31 * 60, oppgaver: ["b"], lovet: []))
        XCTAssertFalse(RingRegler.kanRinge(sekunderSidenSist: 29 * 60, oppgaver: ["b"], lovet: []))
    }

    func testEndretAvstandLeggerStedetInnPaaNytt() {
        let hjem = Ringsted(id: "hjemme", lat: 60.0, lon: 10.0, radius: 150, vedAnkomst: false)
        XCTAssertTrue(hjem.erSammeRing(lat: 60.0, lon: 10.0, radius: 150))
        XCTAssertFalse(hjem.erSammeRing(lat: 60.0, lon: 10.0, radius: 300), "ny avstand = stedet må legges inn på nytt")
        XCTAssertFalse(hjem.erSammeRing(lat: 60.001, lon: 10.0, radius: 150))
        let liten = Ringsted(id: "x", lat: 60.0, lon: 10.0, radius: 50, vedAnkomst: true)
        XCTAssertTrue(liten.erSammeRing(lat: 60.0, lon: 10.0, radius: 100), "under 100 meter brukes 100")
    }
}
