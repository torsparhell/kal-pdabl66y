# Lokal KI (iPhone og Mac)

Tors egen chat mot språkmodellene på Windows-PC-en hans. Ingenting går til en skytjeneste: appen snakker med tjenesten på PC-en gjennom Tailscale. Tatt i bruk av reserven ny1 26.12.2026, så mappene, workflowene (`ny1-ios.yml`, `ny1-mac.yml`) og bundle-ID-en (`no.sparhell.ny1`) heter fortsatt ny1. Navnet Tor ser, står i `App.xcconfig`.

| Mappe | Innhold |
|---|---|
| `Delt/Motor/` | Alt bak skjermene: kontakt, modeller, samtaler, svar, lyd. Testes i `tester/Tester/LokalKI` |
| `Delt/Skjermer/` | Skjermene, felles for iPhone og Mac. `Rot.swift` har navigasjonen og Siri |
| `Kobling/` | Det appen, widgetene og delingen har felles |
| `Ny1/` | iPhone: oppstart, bakgrunnstid, låst skjerm og widgetdata |
| `Ny1Widgets/`, `Ny1Del/` | Widget, låst skjerm og Kontrollsenter (`no.sparhell.ny1.widgets`), «Send til Lokal KI» (`no.sparhell.ny1.del`) |
| `../ny1-mac/` | Mac-appens oppstart og ikon |

**Kø, steg og rydding** (`Motor+Ko.swift`, `Motor+Rydd.swift`): bruker bare det tjenesten alt har. Køen ligger i `ko.json` (inkognito aldri). Ryddingen ber `/api/chat` om et sammendrag og legger det inn som et `hentet`-notat med `rydd`; modellen får da bare det og det som kommer etter. Stegene er `verktoy`-tekstene, lagret som `steg` på svaret.

**Varsler** (`Motor/Varsler.swift`, `Motor+Varsel.swift`, `Skjermer/Varsel.swift`, `VarslerSide.swift`): PC-tjenesten (`varsler.mjs`) sender gjennom Edge-funksjonen `lokalki-push` til APNs, så varslene kommer også når appen er lukket. Krever innlogging og at tjenesten melder `varsler.klar`. Ellers lages lokale varsler mens appen lever (`no.sparhell.ny1.sjekk`). Bare hendelsestype og samtale-id går ut av PC-en.

**Regler**
- **Inkognito ligger aldri på enheten** (`Inkognito.swift`): ikke i `Lager`, `valg`, iCloud, widget, låst skjerm, Siri, søk eller feillogg, heller ikke når Tor trykker Lagre. Ny kode i Motor som skriver noe til disk, må spørre `Motor.erInk` først. `testInkognitoLiggerAldriPaaEnheten` vokter det.
- Adressen kommer bare fra koden Tor skanner eller adressen han selv skriver, og må være https på `*.ts.net` (`Tailnett.godkjent` i felles). Lenken `lokalki://` åpner bare skjermer.
- Ingen nøkkel til PC-en: Tailscale sier hvem som spør. Innloggingen (Gjøreliste-kontoen) brukes bare til å vekke PC-en (`vekk-visning`) og til feilloggen.
- `app_feil` får bare tjeneste og feilkode, aldri tekst fra samtaler, filer eller programnavn (`Motorfeil.logg`).
- Samtalene har samme form som nettsiden på PC-en (`Samtale.swift`), og ukjente felt følger med tilbake.
- Mac har ikke widget, låst skjerm eller deling. Der brukes dra og slipp og menylinja.

**Samme samtale på flere enheter:** PC-en sier fra i tilstanden (`inkStand`, `samtalerStand`), og appen henter den åpne samtalen på nytt. Det appen sender, bærer `rev` (inkognito) eller `basis` (vanlig); en eldre utgave flettes inn på PC-en og sletter ingenting.
