# Ny1 – tom app som ligger klar (iPhone)

Reserve til Tors neste app (Tor 23.12.2026). Bundle-ID `no.sparhell.ny1`, workflow `.github/workflows/ny1-ios.yml`. Mac-utgaven ligger i `ny1-mac/` og er samme app i App Store Connect.

**Ta den i bruk**
1. Navnet under ikonet og på Mac: `APP_NAVN` i `App.xcconfig`. Navnet i TestFlight: App Store Connect → appen → App Information → Name.
2. Bytt `Delt/Start.swift` med den første ekte skjermen. `Delt/` er med i både iPhone og Mac.
3. Ikon (`Ny1/Assets.xcassets` og `ny1-mac/Ny1Mac/Assets.xcassets`), farge (`AccentColor` begge steder), navnet i `Krasjrapport.start` og `DESIGN.md`.
4. Bruker appen mer fra `felles/`: legg stiene i begge workflowene.
5. Lag neste reserve: `python3 .github/scripts/reserve.py lag`.

**Bytt aldri** mappenavnene, filnavnene på workflowene eller bundle-ID-en. Byggenummeret følger workflowens filnavn, og ID-en kan ikke endres hos Apple. Ingen av dem synes i appen.
