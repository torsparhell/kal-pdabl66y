# Regnskap for Mac

Mac-utgaven av Regnskap (Tor 12.12.2026: «Bygg en god versjon av Regnskap for macos»). Samme app som på iPhone:
skjermene og logikken er de samme filene (`regnskap-ios/Regnskap/` og `felles/Regnskap/`), lagt inn som synkroniserte mapper
i `RegnskapMac.xcodeproj`. Her ligger bare det som er Macens eget:

| Fil | Innhold |
|---|---|
| `MacHoved.swift` | Sidemenyen (de fem delene med merker, innloggingene nederst), `MacRegnskap` (lista til venstre, linja til høyre) og `MacBilagRute` (bilaget ved siden av føringen) |
| `MacKommandoer.swift` | Menyen «Gå til» og hurtigtastene |
| `MacBro.swift` | De få UIKit-navnene iPhone-skjermene bruker (farger, utklippstavle, PDF-tegning), så skjermene slipper `#if` |
| `MacBilagZoom.swift` | Zoom i vedlegget på søknadssiden (NSScrollView; iPhone har UIScrollView) |

Starten (`RegnskapApp`, `Hovedvisning`) er felles og ligger i `regnskap-ios/Regnskap/RegnskapApp.swift`.
iPhone/Mac-forskjeller i skjermene går gjennom `regnskap-ios/Regnskap/Plattform.swift` (`.soyleTopp`, `.soyleBunn`,
`listeGruppert()`, `skjulFaner()`, `tittelStor()`) og `felles/Regnskap/RegnskapPlattform.swift` (`tittelInline()`, `tastatur()`).
**Ny kode i skjermene må bruke disse** – `.topBarTrailing`, `.bottomBar`, `keyboardType` og `UIImage` finnes ikke på Mac,
og da stopper Mac-bygget.

## Slik er den annerledes enn iPhone
- **Sidemeny** i stedet for fanelinja: Superføring, Regnskap, Innboks, Salg, Oppfølging (⌘1–5), med de samme merkene.
- **Bilaget står åpent ved siden av føringen** på banklinjesiden (også i øktene).
- **Regnskap:** banklinjene blir stående til venstre, linja åpnes til høyre.
- **Hurtigtaster:** ⌘↩ Registrer/Godkjenn, ⌘→ Hopp over, ⌘R Oppdater fra Fiken.
- **Nytt bilag:** Velg fra Bilder, Velg fil, eller slipp en fil i Innboks. Ikke kamera.
- **Be om kvittering:** «Åpne i Mail» lager e-posten ferdig utfylt i Mail (ingenting sendes før Tor trykker Send).
- Innloggingene (Fiken, Google) står fast nederst i sidemenyen, og appen spør ved oppstart hvis en mangler.

## Magasin (13.12.2026, Mac 1.1)
Alternativt design, byttes med «Magasin»/«Klassisk» i verktøylinja eller ⇧⌘M. Ligger i `MacMagasin.swift`: `MagasinHoved` (den mørke
toppen og delene), `Arbeidsbord` (strømmen og linja), `KursTavle`. Bruker de samme skjermene som klassisk (BanklinjeView, KursView,
InnboksView, OversiktView, SalgView). Se seksjonen «Magasin» i `regnskap-ios/DESIGN.md`.

## Gjort i andre del (12.12.2026, Mac 1.0.2)
- Arkene har fast størrelse på Mac (`arkStorrelse()` i `Plattform.swift`) – «Logg inn på Fiken» var tomt uten. **Nye ark må ha `.arkStorrelse()`.**
- Flisene på forsiden står i to kolonner (`Flisrutenett` i `Superforing.swift`).
- Liten tekst er 12 pt: `.font(.footnote/.caption/.caption2/.subheadline)` treffer `MacSkrift` i `MacBro.swift`.

## Ikke gjort ennå
- Innboks, Salg og Oppfølging er iPhone-skjermene i Mac-vinduet – ikke tilpasset med liste til venstre og innhold til høyre.
- Arkene i `felles/Regnskap/BokforView.swift` (beløpssjekk, ny kontakt) har ikke fått `.arkStorrelse()` – fila deles med Brev.

Bundle-ID er den samme som iPhone-appen (`no.sparhell.regnskap`), så Mac-utgaven er samme app i App Store Connect
(Tor må legge til macOS som plattform der før første opplasting går). Bygges av `.github/workflows/regnskap-mac.yml`.
