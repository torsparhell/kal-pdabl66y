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

## Ikke gjort ennå (første del, 12.12.2026)
- Forsiden i Superføring har flisene i én kolonne (skissen viste to).
- Innboks, Salg og Oppfølging er iPhone-skjermene i Mac-vinduet – ikke tilpasset med liste til venstre og innhold til høyre.
- Liten tekst (`.footnote`, `.caption`, `.subheadline`) er 10–11 pt på Mac. Regelen er minst 12 pt.

Bundle-ID er den samme som iPhone-appen (`no.sparhell.regnskap`), så Mac-utgaven er samme app i App Store Connect
(Tor må legge til macOS som plattform der før første opplasting går). Bygges av `.github/workflows/regnskap-mac.yml`.
