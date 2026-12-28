# Gjøry (e1, Android) – husarbeidet, delt mellom Elisabeth og Tor

- Pakkenavn `no.sparhell.e1` (kan aldri endres). Navnet på telefonen står bare i `app_navn` i `app/src/main/res/values/verdier.xml`.
- Bestilt av Tor 28.12.2026 som prøveapp. Eget navn, eget design og egne tegninger.
- **Egne tabeller:** `gjory_personer`, `gjory_rom`, `gjory_oppgaver`, `gjory_historikk`, `gjory_oppsett`, `gjory_medlemmer` (hvem som har tilgang). Ingen kobling til gjørelista (`tasks`).
  Tor synker fortsatt til Tody fra gjørelista. Tody er fasit i prøvetiden.
- `Modell.kt` regnestykkene · `Lager.kt` kopien på telefonen, køen og databasen · `Handling.kt` alt som kan gjøres, med angre · `Deler.kt` drakten, måleren og tegningene ·
  `Rom.kt`, `Oppgave.kt`, `Lister.kt`, `Innstillinger.kt` skjermene · `Grafer.kt` grafene · `Varsel.kt` påminnelse og widget.
- Fellesmodul `../elisabeth-felles/`: chat, innlogging, oppdatering, varsler, krasj og feilbanner. Lag ikke egne kopier.
- Workflow `.github/workflows/e1-android.yml`: funksjonstester som sperre, signert AAB, intern testing når kjøringen startes med «Send til intern testing i Google Play».
- Personvern: `Skjul.iDenneAppen` og `SkjulForSkjermbilde` fjernes aldri. Ingenting de har lagt inn, skal i repoet.

## Kopien fra Tody
Alt i Tody ble lest 28.12.2026 (15 rom, 100 oppgaver, historikk fra 2023). Etterpå speiler `tody_gjory.py` på PC-en (mappa Tody-synk) det som er endret, når den vanlige synken
likevel har Tody åpent, høyst hver sjette time. Den leser bare. Frister, tur og historikk kommer med. Slettes noe i Tody, blir det stående her. `gjory_oppsett.speilet` viser når det sist skjedde.
