# Mat (Android) – Elisabeths matlogg

Startet 22.12.2026. Tors egen Mat er en annen app (`mat-ios/`). De deler bare matoppslagene (Edge-funksjonen `mat`), aldri det noen har logget.

- Pakkenavn: `no.sparhell.mat` (kan ikke endres etter at appen er laget i Play Console)
- Workflow: `.github/workflows/mat-android.yml` – funksjonstester som sperre, signert AAB (release `mat-android`, fila `Mat.aab`). Grener `mat-test/**` kjører bare tester og bygg.
  Automatisk opplasting til Intern testing er **av** til repo-variabelen `PLAY_MAT` er `ja`. Første AAB lastes opp for hånd.
- **Fellesmodul:** `../elisabeth-felles/` (chat, innlogging, tema, oppdatering, varsler, krasj).
- Konto: samme som Vaner. Data: `trening_data` med `app = 'mat'`, låst per bruker; telefonen har en kopi; to telefoner flettes per måltid (sist endret vinner, slettet står igjen som et tomt merke).
- Chat: `trening_meldinger` (`app = 'mat'`), live-svar fra `trening-claude`. Chatten ser ikke matloggen.
- **Personvern:** skjermbildet til Claude gjøres uskarpt (`Skjul`, `SkjulForSkjermbilde`). Bildene av maten ligger bare på telefonen og sendes én gang til tolking. Elisabeths data er hellige: se `vaner-android/REGLER.md`.

## Slik er appen bygget (0.1.0)
- **I dag** (`IDag.kt`): Bilde (rett til kameraet), Skriv, Skann, «Velg et bilde fra galleriet», næringen hun har valgt (strek bare med mål), «Spiser du ofte» (logget minst to ganger siste 60 dager, ett trykk logger igjen), dagens måltider, vann og kaffe fra Vaner.
- **Måltid** (`MaltidSkjerm.kt`): alltid lagret allerede. Navn, tid, varer som brikker (gram, porsjoner, kilde, fjern), Legg til (søk i Matvaretabellen eller fritekst), Litt/Vanlig/Mye (0,7/1/1,4), oppfølgingsspørsmålet, slett med angre.
- **Tolking** (`Tolk.kt`): `Tolker` lever utenfor skjermene, så måltidet lagres selv om hun går videre. Uten nett ligger bildet eller teksten klar til «Prøv igjen».
- **Skann** (`Skann.kt`): CameraX + ZXing. Ukjent vare: bilde av næringstabellen. Uten kamera kan tallene skrives inn.
- **Kalender og Mønstre** (`Oversikt.kt`, `Analyse` i `Kilder.kt`): bolle på dager med logg, logging på en tidligere dag, snitt 7/30 dager, det hun spiser oftest, og mat sammen med plager når koblingen er på.
- **Innstillinger**: Næring og mål, Vis kalorier, påminnelse, Koble til Symptomer, kostholdet fra 75 Hard (bare lesing), tema og ikon, hva er nytt, konto.

## Hvorfor ZXing og ikke Google
Google Code Scanner og ML Kit henter modeller eller sender bruksdata via Google Play-tjenester. Telefonen er styrt av jobben, så det kan bli stoppet. ZXing er åpen kildekode, tolker på telefonen, sender ingenting og kan testes uten telefon.

## Felles tema
«Samme tema i alle appene» (`FellesTema` i `elisabeth-felles/Tema.kt`) er av til hun slår det på her. Symptomer og 75 Hard følger etter når de får neste versjon. Vaner og Løft har egne temaer og er ikke med ennå.
