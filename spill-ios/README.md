# Spill (iPhone)

Appen for spillene: Ordet, Sudoku, Bokstavbrikker, 2048 og Minesveiper. Bundle-ID `no.sparhell.spill`, workflow `.github/workflows/spill-ios.yml`.

- **Spill eier spillene.** Koden ligger i `felles/Pausespill/`, og Gjøreliste henter dem derfra. Endringer og nye spill gjøres der, for Spill.
- Mac-utgaven ligger i `spill-mac/` og er samme app i App Store Connect.
- Fremgangen deles med Gjøreliste på samme enhet gjennom app-gruppen `group.no.sparhell.gjoreliste`. Derfor signeres appen lokalt i bygget, som Gjøreliste.
- Design og Tors valg: `spill-ios/DESIGN.md`.

**Første gang:** bygget registrerer bundle-ID-en hos Apple. Opplastingen til TestFlight feiler til Tor har laget appen i App Store Connect med nøyaktig `no.sparhell.spill`, med både iOS og macOS.
