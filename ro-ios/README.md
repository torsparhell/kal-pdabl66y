# Ro (iPhone)

Safari-utvidelse for roligere lesing, med appen som innstillingsside. Les `DESIGN.md` først.

| Mappe | Hva |
|---|---|
| `Ro/` | Appen (SwiftUI): Verktøy, Fokus, Nettsteder, første start |
| `RoUtvidelse/` | Broen mellom Safari og appen (`SafariWebExtensionHandler.swift`) |
| `Delt/` | Innstillingene og nøkkelringen, brukt av begge |
| `../felles/` | Swift-pakken Felles (feilloggen: det Ro viser av feil, lagres i `app_feil`, uten nettsted eller adresse) |
| `Utvidelse/` | Selve Safari-utvidelsen (manifest, bakgrunn, moduler, meny, blokkert side, vendor/) |

Mac-utgaven ligger i `ro-mac/` (workflow `ro-mac.yml`) og deler skjermene, `Delt/` og `Utvidelse/`.
**Før første Mac-opplasting:** plattformen macOS må legges til på Ro i App Store Connect.

Bundle-ID: `no.sparhell.ro` og `no.sparhell.ro.utvidelse`. Workflow: `.github/workflows/ro-ios.yml`.

**Tor må gjøre én gang:** lage appen i App Store Connect med bundle-ID `no.sparhell.ro` (navnet må være unikt i
App Store, f.eks. «Ro – roligere nett»). Før det feiler opplastingen med «Error Downloading App Information».
Etter installasjon: Innstillinger › Apper › Safari › Utvidelser › Ro: slå på og tillat på alle nettsteder.

Lisens: utvidelsen bruker uBlock Origins filterlister (GPL-3.0), derfor er `Utvidelse/` GPL-3.0 (`Utvidelse/LICENSE`).
Dark Reader er MIT og autoconsent MPL-2.0 (lisensene ligger i hver sin mappe i `Utvidelse/vendor/`).
Oppdatere bibliotekene: `python3 ro-ios/Utvidelse/vendor/<navn>/oppdater.py …` (slett `darkreader/proxy.js` etterpå).
