# Vis det før du retter det
At prov.sh er grønn, beviser bare det testene dine prøver. Jobb slik for hvert punkt som er meldt:
1. Skriv en test som feiler på grunn av feilen. Feil i regler og lager: AboTester/. Feil man ser eller trykker på: en skjermtest i AboUITester/.
2. Kjør prov.sh og se at testen feiler av riktig grunn. Feiler den ikke, har du ikke funnet feilen.
3. Rett årsaken, kjør igjen, og se at den er grønn.
4. Behold testene. Når alle punktene er rettet, kjør alt en siste gang.
Bygger du en ny app, skriv i stedet en skjermtest for hver side: trykk på knappene som en bruker, og sjekk at bare det riktige skjer.

En skjermtest ser slik ut. GJ_IDAG er dagen i dag, og GJ_NY starter med ferske eksempeldata:
```
import XCTest
final class SkjermTest: XCTestCase {
    func test_gjort_krysser_av() {
        let app = XCUIApplication(); app.launchEnvironment = ["GJ_IDAG": "2026-12-29", "GJ_NY": "1"]; app.launch()
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "Kjøkken")).firstMatch.tap()
        let knapp = app.buttons["Gjort: Rengjøre vask"]; XCTAssertTrue(knapp.waitForExistence(timeout: 6)); knapp.tap()
        XCTAssertTrue(app.buttons["Angre"].waitForExistence(timeout: 6))
        XCTAssertTrue(app.buttons["Ny oppgave"].exists, "gikk til en annen side")
    }
}
```
