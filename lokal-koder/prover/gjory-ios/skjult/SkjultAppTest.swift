import XCTest

/// Trykker i den ekte appen. At noe er sendt, prøves ved å lukke appen og åpne den igjen, for tjeneren husker det.
final class SkjultAppTest: XCTestCase {
    private let app = XCUIApplication()
    override func setUp() { continueAfterFailure = false }
    private func start() { app.launchEnvironment = ["GJ_IDAG": "2026-12-29", "GJ_NY": "1"]; app.launch(); XCTAssertTrue(finnes("Kjøkken"), "rommene vises ikke") }
    private func igjen() { Thread.sleep(forTimeInterval: 1); app.terminate(); app.launchEnvironment["GJ_NY"] = nil; app.launch(); XCTAssertTrue(finnes("Kjøkken")) }
    private func alle(_ s: String) -> XCUIElementQuery { app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@ OR (value != nil AND value CONTAINS %@)", s, s)) }
    private func finnes(_ s: String, _ sek: Double = 6) -> Bool { alle(s).firstMatch.waitForExistence(timeout: sek) }
    /// Som finnes(), men blar nedover, for bestillingen sier ikke hvor på siden det skal stå.
    /// «Anna 12» som én tekst, eller navnet og tallet hver for seg på samme linje: begge deler ser likt ut for Tor (30.12.2026).
    private func viserAntall(_ navn: String, _ n: Int) -> Bool {
        func her() -> Bool {
            if finnes("\(navn) \(n)", 1) || finnes("\(navn), \(n)", 1) { return true }
            let t = app.staticTexts.matching(NSPredicate(format: "label == %@", String(n))).firstMatch, m = app.staticTexts.matching(NSPredicate(format: "label == %@", navn)).firstMatch
            return t.exists && m.exists && abs(t.frame.midY - m.frame.midY) < 12
        }
        if her() { return true }; for _ in 0..<4 { app.swipeUp(); if her() { return true } }; return false
    }
    private func finnesNedover(_ s: String) -> Bool { if finnes(s) { return true }; for _ in 0..<4 { app.swipeUp(); if finnes(s, 1) { return true } }; return false }
    private func toppen() { for _ in 0..<5 { app.swipeDown() } }
    private func borte(_ s: String) -> Bool { let slutt = Date().addingTimeInterval(4); while Date() < slutt { if !alle(s).firstMatch.exists { return true }; Thread.sleep(forTimeInterval: 0.3) }; return false }
    private func bilde(_ n: String) { Thread.sleep(forTimeInterval: 0.7); guard let m = ProcessInfo.processInfo.environment["BILDER"] else { return }; try? FileManager.default.createDirectory(atPath: m, withIntermediateDirectories: true); FileManager.default.createFile(atPath: "\(m)/skjult-\(n).png", contents: XCUIScreen.main.screenshot().pngRepresentation) }
    /// Trykker på det første som kan trykkes og heter dette, eller begynner med det.
    private func trykk(_ s: String, fil: StaticString = #filePath, linje: UInt = #line) {
        let slutt = Date().addingTimeInterval(6)
        while Date() < slutt {
            for q in [app.buttons.matching(NSPredicate(format: "label == %@", s)), app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", s)), app.staticTexts.matching(NSPredicate(format: "label == %@", s)), app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", s))] { for e in q.allElementsBoundByIndex where e.exists && e.isHittable { e.tap(); return } }
            Thread.sleep(forTimeInterval: 0.3)
        }
        XCTFail("Fant ikke noe å trykke på: \(s)", file: fil, line: linje)
    }
    /// Fanene ligger nederst eller i søylen på iPhone Duo.
    private func fane(_ s: String) { let f = app.tabBars.buttons[s]; if f.exists && f.isHittable { f.tap() } else { trykk(s) } }
    private func tilbake() { for q in [app.buttons.matching(identifier: "BackButton").firstMatch, app.navigationBars.buttons["Tilbake"], app.navigationBars.buttons["Rom"]] where q.exists && q.isHittable { q.tap(); return }; app.coordinate(withNormalizedOffset: CGVector(dx: 0.002, dy: 0.5)).press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.5))) }
    private func rommet() { trykk("Kjøkken"); XCTAssertTrue(finnes("Rengjøre vask")) }

    func test_a_rom() { start(); for r in ["Stue", "Bad", "Ute"] { XCTAssertTrue(finnes(r), r) }; bilde("1-rom") }
    func test_b_kryss_og_angre() {
        start(); rommet(); XCTAssertTrue(finnes("2 dager over"), "status"); bilde("2-rommet"); trykk("Gjort: Rengjøre vask"); bilde("3-krysset"); XCTAssertTrue(finnes("Angre")); XCTAssertTrue(borte("2 dager over"), "ble ikke krysset av")
        trykk("Angre"); XCTAssertTrue(finnes("2 dager over"), "angre")
    }
    func test_b2_kryss_blir_husket() { start(); rommet(); trykk("Gjort: Rengjøre vask"); XCTAssertTrue(borte("2 dager over")); igjen(); rommet(); XCTAssertFalse(finnes("2 dager over", 2), "ble ikke sendt til tjeneren") }
    func test_c_tilbake() { start(); rommet(); tilbake(); XCTAssertTrue(finnes("Stue")); trykk("Stue"); XCTAssertTrue(finnes("Vanne planter")) }
    func test_d_ny_oppgave() {
        start(); rommet(); trykk("Ny oppgave"); let f = app.textFields.firstMatch; XCTAssertTrue(f.waitForExistence(timeout: 6)); f.tap(); f.typeText("Pusse sølv"); bilde("4-ny"); trykk("Lagre"); XCTAssertTrue(finnes("Gjort: Pusse sølv"), "vises ikke i rommet"); igjen(); rommet(); XCTAssertTrue(finnes("Pusse sølv"), "ble ikke sendt til tjeneren")
    }
    func test_e_oppgaven() { start(); rommet(); let t = app.staticTexts["Rengjøre vask"].firstMatch; if t.exists && t.isHittable { t.tap() } else { trykk("Rengjøre vask") }; XCTAssertTrue(app.textFields.firstMatch.waitForExistence(timeout: 6), "kan ikke endres"); bilde("5-oppgaven") }
    func test_f_aa_gjore() { start(); fane("Å gjøre"); XCTAssertTrue(finnes("Vaske toalettet")); XCTAssertTrue(finnes("Alle")); bilde("6-aa-gjore"); trykk("Anna"); XCTAssertTrue(borte("Rengjøre vask"), "Bjørns tur vises hos Anna"); XCTAssertTrue(finnes("Støvsuge stua")) }
    func test_g_grafer() { start(); fane("Grafer"); bilde("7-grafer"); XCTAssertTrue(finnes("desember 2026")); XCTAssertTrue(viserAntall("Anna", 12)); XCTAssertTrue(viserAntall("Bjørn", 7)); toppen(); XCTAssertTrue(finnesNedover("Samlet i måneden")); toppen(); trykk("Forrige måned"); XCTAssertTrue(finnes("november 2026")) }
}
