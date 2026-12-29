# Hjem – Android

Native Android-app (Kotlin + Jetpack Compose, Material 3) for hjem-huben: Elisabeths telefon og e-ink-skjermen på veggen.
Samme data og strekformat for tegninger som iPhone-appen og nettsiden.

- Pakke-ID: `no.sparhell.hjem` · Workflow: `.github/workflows/hjem-android.yml`
- Visninger: Vanlig, Veggskjerm (skjermen holdes på) og E-ink-skjerm (rent svart-hvitt)
- Google Play: ligger som «Hjemme» i intern testing, pakken `no.sparhell.app01` (et skall som lå klart, tatt over 29.12.2026). Hvert bygg på main sendes dit.
  Den og appen fra lenken er to forskjellige apper på en telefon, og kan ligge der samtidig. Bruk bare én av dem.
- Appen fra den faste lenken:
  https://github.com/torsparhell/kal-pdabl66y/releases/download/hjem-android/Hjem.apk
- Signeres med nøkkelen i GitHub-hemmelighetene `ANDROID_KEYSTORE_B64` og `ANDROID_KEYSTORE_PASSWORD` (alias `hjem`).
  Samme nøkkel må brukes hver gang, ellers må appen avinstalleres før oppdatering. Nøkkelen ligger aldri i repoet.
- Posisjonen for været settes fra iPhone-appen eller nettsiden.
- Hemmelighetene ble lagt inn 29.11.2026.

## Uten nett (0.2)
- Siste lister, beskjeder og posisjon ligger på enheten. Endringer uten nett legges i en kø som sendes når nettet er tilbake.
- Kortet «Uten nett» øverst viser hvor gamle dataene er og hvor mange endringer som venter.
- `allowBackup` er slått av, så innloggingen ikke følger med i Androids sikkerhetskopi.

## Varsler (0.3, 2.12.2026)
- Android har ikke push fra serveren. Appen sjekker i stedet hvert 15. minutt i bakgrunnen (WorkManager) og varsler om nye beskjeder til deg og ting andre har lagt på listene siden sist.
- Slås av og på i Innstillinger. Veggskjerm og e-ink varsler ikke. Android 13+ spør om lov til varsler første gang.

## Kryptert innlogging (0.3.4, 12.12.2026)
- Tilgangs- og fornyelsesnøkkelen ligger nå kryptert (`EncryptedSharedPreferences`, nøkkel i Android Keystore), ikke i de vanlige innstillingene.
- Ved første oppstart flyttes nøklene fra de gamle innstillingene, så ingen blir logget ut. Andre innstillinger og bufferen ligger der de lå.

## Huset og Sparing (0.3.16, 22.12.2026)
- Tor så skissene (`HjemForside`, `HjemHuset`) og skrev «Og skissene er gode bygg det». Nederst på forsiden: «Hjemme» med «Huset» og «Sparing». Reglene er de samme som `HusetView` og `SparingView` på iPhone: `Hjemme.kt` (regning), `HjemmeData.kt` (henting og sending), `HjemmeSkjermer.kt` (skjermene).
- **Hvem ser det:** bare en enhet som står på «Tor» og «Vanlig» i Innstillinger. Står den på «Elisabeth», «Veggskjerm» eller «E-ink-skjerm», vises og hentes ingenting av det. Grunn: Tor 30.11.2026, bare han skal se Hjem og Home Assistant. Dette er en visningsregel, ikke en sperre: alle enhetene bruker samme innlogging, og valget kan byttes i Innstillinger.
- Med flere kolonner (600 dp og bredere, også telefonen på tvers) er forsiden som før, uten de nye radene.
- Kalenderen kom i 0.3.18, se under.
- Dra ned for å oppdatere på forsiden, Huset og Sparing. Ikke på veggskjerm og e-ink.
- Huset hentes høyst hvert minutt og sparingen hvert 5. minutt i de faste rundene.
- Et sparemål som lagres uten nett, ligger på telefonen og sendes ved neste henting.

## Kalenderen på forsiden (0.3.18, 22.12.2026)
- Tor fikk spørsmålet «Skal kalenderen på forsiden hente fra kalenderne på telefonen?» og svarte «5: ja». Kode: `Kalender.kt` (lesing og tilgang), reglene i `Hjemme.kt`, tester i `KalenderTest.kt`.
- **Kilde:** kalenderne som er synlige i telefonens kalenderapp (`CalendarContract.Instances`). Resten av i dag og alt i morgen; er begge tomme, den neste hendelsen de neste 30 dagene. Avlyste og avslåtte er ikke med. Ingen hendelser: ingen seksjon.
- **Alt blir på telefonen:** bare lesetilgang, hendelsene ligger bare i minnet, og ingenting – heller ikke feil ved lesing – går til serveren, feilloggen eller krasjrapportene. Det eneste som lagres på enheten, er om kalenderen er på eller av, og om noen har svart på spørsmålet før.
- **Tilgang:** spørres aldri ved oppstart, bare ved trykk på «Vis kalenderen» eller bryteren «Kalenderen på forsiden» i Innstillinger. Nei: raden forsvinner. Er tilgangen avslått for godt, åpnes appens side i telefonens innstillinger («Tillatelser» ligger der; Android har ingen lenke rett til selve tillatelsen).
- Gjelder alle som bruker telefonen («Tor» og «Elisabeth»), bare «Vanlig» i én kolonne. Veggskjerm og e-ink leser og spør aldri, også når tilgangen er gitt.
- Leses når appen åpnes, når kalenderen endres, ved midnatt og ved dra for å oppdatere. Det som er over, forsvinner innen et minutt.

## Album til veggen (0.3.21, 27.12.2026)
- Innstillinger → «Album til veggen». Bildene i albumet vises på iPaden når bildeflisa står på kilden «Telefonen». Kode: `VeggBilder.kt` og `VeggValg.kt`.
- Synker ved valg, når appen åpnes, når bildene på telefonen endres, og ellers hver time. Det som tas ut av albumet, fjernes fra veggen. Høyst de 500 nyeste.
- Høyst 2048 × 1536 JPEG uten EXIF. Privat Storage-bøtte `hjem-veggbilder`, bare eier-innloggingen (`is_owner()`), én mappe per person.
- Med «Velg bilder» (Android 14) synkes ingenting; appen ber om «Tillat alle».

## Tester
`src/test` har bare oppdiktede data; ingen test styrer noe i huset. Prøv uten å gi ut noe: `git push origin HEAD:refs/heads/hjem-android-prove/<navn>` (workflow `hjem-android-prove.yml`: bygg, tester, skjermbilder).

## Oppstart og bevegelse (0.3.17, 22.12.2026)
- Nøkkellageret og den lagrede kopien leses utenfor hovedtråden. Androids eget startbilde står til den første ekte skjermen er bygget, så ingenting blinker.
- Radene glir når noe krysses av, slettes eller legges til (`Rader.kt`). E-ink tegner uten bevegelse.

## Koden ved innlogging (tofaktor, 29.12.2026)
- Etter riktig e-post og passord, når kontoen har kode-app: «Skriv koden», «Fra Proton Authenticator», ett felt og «Tilbake». Sender av seg selv ved siste siffer.
- Koden ligger i `tofaktor/` og er delt med Handle for Android (`KodeSkjema.kt`, `Tofaktor.kt`). Ingenting lagres, hentes eller sendes før koden er godtatt; køen og listene blir liggende.
- Endringer i `tofaktor/` bygger bare Hjem av seg selv. Handle må startes for hånd.
