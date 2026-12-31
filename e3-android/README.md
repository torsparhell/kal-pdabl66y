# e3 (Android) – en av Elisabeths apper

- Pakkenavn i Google Play `no.sparhell.app06` (kan aldri endres; appen tok over en tom venneapp). I koden heter pakka `no.sparhell.e3`. Navnet hun ser, står bare i `app_navn` i `app/src/main/res/values/verdier.xml`.
- Workflow `.github/workflows/e3-android.yml`: funksjonstester som sperre, signert AAB (`E3.aab`), intern testing når kjøringen startes med valget «Send til intern testing i Google Play» (byggejobben gjør det selv).
- Fellesmodul `../elisabeth-felles/`: chat, innlogging, tema, oppdatering, varsler, krasj og feilbanner. Bruk den, lag ikke egne kopier.
- **Innholdet (0.2.0):** ønskelister. Hvert ønske har navn, kategori, pris, lenke og bilde (kamera, galleri eller fra nett). Alt lagres mens hun skriver.
- **Lagring:** `trening_data` med `app = 'e3'` (`Modell.kt`, `Sky.kt`, som i Symptomer). Bildene ligger i den private bøtta `e3-bilder`
  (`Bilder.kt`, `supabase/migrasjoner/2026-12-31-e3_bilder.sql`), som base64-tekst. Bilder ingen ønsker bruker, ryddes etter et døgn.
- **Fra de andre appene (`Kilder.kt`):** langtidspoengene fra Vaner og dager på rad fra 75 Hard. Reglene er de samme som `Data.langPoeng` i Vaner og
  `Dag.fullfort` i 75 Hard: endres de der, må de endres her. Brukes et ønske som belønning, legges trekket i `brukt` i `vaner_data`, med egen id, så det
  aldri trekkes to ganger og kan angres. 75 Hard leses bare.
- **Bilde fra nett:** telefonen henter siden selv og leter etter bildene (`Nettbilder`). Noen butikker stenger for det; da peker appen på Galleri.
- Ikonet lages av `trening/ny-app/ikon.py`. Endres aldri for hånd.
- Personvern: `Skjul.iDenneAppen` og `SkjulForSkjermbilde` fjernes aldri. Ingenting hun har skrevet eller lagt inn, skal i repoet.
