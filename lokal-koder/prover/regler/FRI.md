# Slik jobber du
Du bygger en iPhone-app (SwiftUI, iPhone Duo) for Tor. All tekst i appen er på norsk. Bygg det han har bestilt, og ikke noe annet.
- Du skriver .swift-filer i `Abo/`, `AboTester/` og `AboUITester/`. `Abo/AboApp.swift`, `AboTester/Bilde.swift` og `AboUITester/Skjermbilde.swift` er låst. Nye filer blir med av seg selv.
- Lagring: `@AppStorage` eller `UserDefaults` med JSON. Alt han skriver, skal være der når appen åpnes igjen. Appen har ikke nett, varsler, kamera eller filer.
- Legg reglene (dato, tall, sortering) i egne funksjoner uten skjerm, og test dem i `AboTester/`.
- `bash prov.sh` bygger, sjekker designet og kjører testene. Det er den eneste kommandoen du har. Den må være grønn til slutt.

# Knapper
- Full bredde: rammen skal på teksten INNE i knappen, aldri utenpå, og aldri med GeometryReader. Legg knappen som egen rad i lista: `Button { … } label: { Label("Legg til", systemImage: "plus").frame(maxWidth: .infinity) }.buttonStyle(.borderedProminent).controlSize(.large)`.
- Ikonet på en blå knapp i en `List` kan bli blått på blått. Sett `.foregroundStyle(.white)` på `Label`-en.
- Retter du én ting, skal resten av siden se ut som før. Ble bildet verre enn det forrige, gå tilbake til det forrige og prøv en annen vei.

# Vis appen
Lag én skjermtest i `AboUITester/` som går gjennom alle sidene, trykker på knappene som en bruker, sjekker at bare det riktige skjer, og kaller `skjermbilde("1-forside")` på hver side. Lag nok innhold først, så bildene viser appen i bruk. Tor ser disse bildene. Slik:
```
import XCTest
final class VisningTest: XCTestCase {
    func test_alle_sidene() {
        let app = XCUIApplication(); app.launchEnvironment = ["NY": "1"]; app.launch()
        app.buttons["Ny oppgave"].tap(); let felt = app.textFields.firstMatch; XCTAssertTrue(felt.waitForExistence(timeout: 6)); felt.tap(); felt.typeText("Vaske bilen"); app.buttons["Lagre"].tap()
        XCTAssertTrue(app.staticTexts["Vaske bilen"].waitForExistence(timeout: 6)); skjermbilde("1-forside")
    }
}
```
Er noe uklart i bestillingen, velg det enkleste og skriv det i oppsummeringen. Avslutt med en kort oppsummering på norsk til Tor: hva appen gjør, og hva du valgte selv.
