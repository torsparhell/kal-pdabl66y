import XCTest

/// Trykker i den ekte appen. At noe er lagret, prøves ved å lukke appen og åpne den igjen.
final class SkjultAppTest: XCTestCase {
    private let app = XCUIApplication(), gammel = "a1;Strøm;1299,50;2026-10-31\na2;Avis;99;2026-02-20"
    override func setUp() { continueAfterFailure = false }
    private func start(_ t: String?) { app.launchEnvironment = ["ABO_IDAG": "2027-01-12"]; if let t { app.launchEnvironment["ABO_LAGRET"] = t }; app.launch() }
    private func finnes(_ s: String, _ sek: Double = 6) -> Bool { app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", s)).firstMatch.waitForExistence(timeout: sek) }
    private func bilde(_ n: String) { guard let m = ProcessInfo.processInfo.environment["BILDER"] else { return }; try? FileManager.default.createDirectory(atPath: m, withIntermediateDirectories: true); FileManager.default.createFile(atPath: "\(m)/skjult-\(n).png", contents: XCUIScreen.main.screenshot().pngRepresentation) }
    private func knapp(_ s: String) -> XCUIElement { app.buttons.matching(NSPredicate(format: "label == %@", s)).firstMatch }
    private func fyll(_ pris: String) { XCTAssertTrue(knapp("Nytt abonnement").waitForExistence(timeout: 6)); knapp("Nytt abonnement").tap(); XCTAssertTrue(knapp("Lagre abonnementet").waitForExistence(timeout: 6)); let f = app.textFields; XCTAssertGreaterThanOrEqual(f.count, 2); f.element(boundBy: 0).tap(); f.element(boundBy: 0).typeText("Musikk"); f.element(boundBy: 1).tap(); f.element(boundBy: 1).typeText(pris) }
    func test_s8_liste() { start(gammel); XCTAssertTrue(finnes("Strøm")); bilde("1-liste"); XCTAssertTrue(finnes("Denne måneden: 1 398,50 kr"), "sum"); XCTAssertTrue(finnes("Trekkes 31. januar"), "dato"); let y = { (s: String) in self.app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", s)).firstMatch.frame.minY }; XCTAssertLessThan(y("20. januar"), y("31. januar"), "rekkefølge") }
    func test_s9_tom() { start(""); XCTAssertTrue(finnes("Ingen abonnementer ennå")); bilde("2-tom") }
    func test_s10_nytt() { start(""); fyll("119,50"); bilde("3-nytt"); knapp("Lagre abonnementet").tap(); XCTAssertTrue(finnes("Trekkes 12. januar")); XCTAssertTrue(finnes("119,50 kr")); app.terminate(); app.launchEnvironment["ABO_LAGRET"] = nil; app.launch(); XCTAssertTrue(finnes("Musikk"), "ble ikke lagret") }
    func test_s10_tull_krasjer_ikke() { start(""); fyll("1,2,3"); if knapp("Lagre abonnementet").isEnabled { knapp("Lagre abonnementet").tap() }; XCTAssertEqual(app.state, .runningForeground); XCTAssertFalse(finnes("Trekkes 12. januar", 2)) }
    func test_s11_stopp_og_angre() { start(gammel); XCTAssertTrue(knapp("Stopp Avis").waitForExistence(timeout: 6)); knapp("Stopp Avis").tap(); XCTAssertTrue(knapp("Angre").waitForExistence(timeout: 4)); bilde("4-stoppet"); XCTAssertFalse(knapp("Stopp Avis").exists); knapp("Angre").tap(); XCTAssertTrue(knapp("Stopp Avis").waitForExistence(timeout: 4)) }
}
