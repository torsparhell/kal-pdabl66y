# e5 (Android) – en av Elisabeths apper

- Pakkenavn i Google Play `no.sparhell.app02` (kan aldri endres; appen tok over en tom venneapp). I koden heter pakka `no.sparhell.e5`. Navnet hun ser, står bare i `app_navn` i `app/src/main/res/values/verdier.xml`.
- Workflow `.github/workflows/e5-android.yml`: funksjonstester som sperre, signert AAB (`E5.aab`), intern testing når kjøringen startes med valget «Send til intern testing i Google Play» (byggejobben gjør det selv).
- Fellesmodul `../elisabeth-felles/`: chat, innlogging, tema, oppdatering, varsler, krasj og feilbanner. Bruk den, lag ikke egne kopier.
- Skallet er en tom app som viser hvor langt den er kommet (`Startskjerm` i fellesmodulen), med innstillinger og Claude-chatten. Første utgave med innhold bytter det ut. Ikonet lages av `trening/ny-app/ikon.py`. Innholdet bygges ut fra det hun ber om.
- Lagring: `trening_data` med `app = 'e5'`, låst til henne. Gjør det som `Sky.kt` og `Modell.kt` i `symptomer-android/`: kopi på telefonen, fletting
  mellom telefoner, `AppInfo.harUlagret`, `sendNaa`, `vedNyBruker` og `vedUtlogging`, og «Slett alle dataene mine» i Innstillinger.
- Personvern: `Skjul.iDenneAppen` og `SkjulForSkjermbilde` fjernes aldri. Ingenting hun har skrevet eller lagt inn, skal i repoet.
