# Handle (iPhone)

Delt dagligvareliste for Tor og Elisabeth. Bundle-ID `no.sparhell.handle`, workflow `.github/workflows/handle-ios.yml`.

- Dataene: tabellen `hjem_liste` (`liste = 'handle'`) i Supabase-prosjektet `gjoreliste` – samme liste som Hjem.
- Lista og arket «Ny vare» ligger i `felles/Handle/` og deles med Hjem og Gjøreliste.
- Mac-utgaven ligger i `handle-mac/` og deler innloggingen (`Handle/HandleInnlogging.swift`).
- Design og Tors valg: `handle-ios/DESIGN.md`.

**Første gang:** bygget registrerer bundle-ID-en hos Apple. Opplastingen til TestFlight feiler til Tor har laget appen «Handle» i App Store Connect med nøyaktig `no.sparhell.handle`.

**Widget (31.12.2026):** «Handlelista» (`HandleWidgets/`, bundle-ID `no.sparhell.handle.widgets`). Legges til ved å holde på låst skjerm → Tilpass → Låst skjerm → legg til widgeter → Handle. Åpne appen én gang først. Detaljer i `DESIGN.md`.
