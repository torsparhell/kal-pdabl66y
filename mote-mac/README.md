# Møter for Mac

Mac-utgaven av Møter (sakspapirer). Den bruker **all koden** fra iPhone-appen (`mote-ios/Mote`) unntatt
`MoteApp.swift` og ikonet, så de to appene har alltid de samme funksjonene. Det eneste Mac-egne ligger i
`mote-mac/MoteMac/MoteMacApp.swift` (vindu, menylinje, hurtigtaster og Innstillinger).

- Samme data som telefonen (Supabase-prosjektet `gjoreliste`, tabellene `mote_*`): standpunkt, notater, nye
  dokumenter og møter synkes med en gang. Appen er live (9.12.2026): Supabase Realtime skyver beskjed når noe i
  `mote_moter`, `mote_saker` eller `mote_dokumenter` endres, og appen henter bare det møtet på nytt (`Live.swift`). Ingen KI.
- Ingen sidemeny: møtelista til venstre og møtet til høyre, og Ta stilling, Spør, Politikk og Søk som en
  segmentert knapperad i verktøylinja (som Dag/Uke/Måned i Kalender). Møtet vises som Magasin eller Klassisk liste.
- Hurtigtaster: ⌘N nytt møte, ⌘R oppdater, ⌘1–4 Møter / Ta stilling / Spør / Politikk, ⇧⌘F søk, ⌘F finn,
  ⌘P skriv ut sakslista med notater, ⌘, innstillinger.
- Innstillinger (⌘,) er den samme siden som tannhjulet på iPhone (`mote-ios/Mote/Innstillinger.swift`):
  konto og Logg ut, OpenAI-nøkkelen og standard visning av sakslista.
- Dra PDF/Word-filer inn i et møte, eller slipp dem på Dock-ikonet – Claude leser dem inn.
- Dokumenter åpnes i Kvikkvisning.

Bundle-ID er den samme som iPhone-appen (`no.sparhell.mote`), så Mac-utgaven er samme app i App Store Connect.
**Tor må legge til plattformen macOS på Møter i App Store Connect før første opplasting går gjennom.**

Bygges av `.github/workflows/mote-mac.yml` når noe i `mote-mac/` eller `mote-ios/Mote/` endres.

## Når du endrer iPhone-appen
Koden er felles. Bruk `.oppe` / `.nede` (i `Plattform.swift`) i stedet for `.topBarTrailing` / `.bottomBar`,
`.innebygdTittel()` i stedet for `navigationBarTitleDisplayMode(.inline)`, og legg ting som bare finnes på
iPhone (tastaturlinja, haptikk-spesifikt osv.) i `#if os(iOS)`.
