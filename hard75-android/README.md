# 75 Hard (Android) – Elisabeths app for 75-dagersutfordringen

- Pakkenavn: `no.sparhell.hard75` (kan ikke endres etter at appen er laget i Play Console)
- Workflow: `.github/workflows/hard75-android.yml` bygger en signert AAB (GitHub-release `hard75-android`, fila `Hard75.aab`).
  Distribusjon: Google Play Console → Intern testing (Elisabeth som tester). Første versjon lastes opp for hånd.
- Signering: samme opplastingsnøkkel som Vaner/Hjem (alias `hjem`), via miljøvariablene `HARD75_KEYSTORE` og `HARD75_KEYSTORE_PASSWORD`.
- Konto: samme konto som Vaner (Supabase-innlogging). Appen lager ingen nye kontoer.
- Data: `trening_data` med `app = 'hard75'`, låst per bruker. Telefonen har en kopi, så appen virker uten nett; to telefoner flettes per del (regler, start, hver dag).
- Bilder: lagres bare på telefonen (`filesDir/bilder`), komprimert til høyst 1280 px. Kontoen vet bare at bildet er tatt.
- Claude-knapp: chatten ligger i `trening_meldinger` (`app = 'hard75'`), live-svar fra Edge-funksjonen `trening-claude`,
  ønsker bygges av `.github/workflows/trening-claude.yml` med den harde kontrollen (hvert ønske = ett krav).
- Elisabeths data er hellige: Tor skal aldri se dem. Testene bruker bare oppdiktede data. Ingenting privat i repoet: se `vaner-android/REGLER.md`.

## Nytt i 0.1.9
- **Kosthold med navn:** `Regler.kostholdNavn` (fritekst, lagres i `trening_data` sammen med reglene, beholdes når variant byttes). Felt i Profil under «Følg kostholdet»; navnet står som undertekst på kostholdsflisa på I dag og i regelsammendraget.
- **Daglig påminnelse** (`Paminnelse.kt`): lokalt varsel, standard kl. 20:00, av/på og klokkeslett i Profil › Daglig påminnelse (lagres på telefonen, `paminnelse`). WorkManager-jobb med forsinkelse til neste klokkeslett som planlegger seg selv på nytt; planlegges også ved appstart og når innstillingen endres. Varselet uteblir når runden ikke er startet eller dagen er fullført. Ber om varseltillatelse når bryteren slås på.

## Nytt i 0.1.8
- **Logg:** `Dag.bok` og `Dag.trente` (per økt) lagres i `trening_data` sammen med dagen. Når sidene når målet spør `LoggSporsmal` «Hvilken bok leste du?»; når en økt krysses av spør den «Hva trente du?». Spørsmålene står inne på skjermen rett under kortet (ikke i et eget vindu). Hopp over er alltid mulig, og svaret kan endres på I dag (Bok-linjen i Sider-kortet, Treningslogg-kortet). Forslag kommer fra tidligere svar (`Data.forslag`).
- **Statistikk** (`Data.logg()`, `LoggKort` i Reisen): leste bøker med dato, dager med lesing, treningstyper med antall økter og siste dagers logg.

## Nytt i 0.1.7
- Vann i glass à 2,5 dl (`GLASS_ML`, `glassTall` i `Modell.kt`), standardmål 10 glass = 2,5 l (Hard-varianten er nå 2,5 l). `snapVann` runder målet til 0,25 l-trinn: lagret 2,55 l (og gammel standard 3,8 l) leses som 2,5 l. Vann-kortet viser «x av 10 glass», knappene er +1/+2/+4 glass, og dagen krysses av ved 10 glass. Vaner-synken (`VanerVann.kt`) er uendret.
- `Hard75Tema` setter `LocalContentColor` til temaets tekstfarge, så overskrifter utenfor kort er lyse på de mørke temaene.

## Nytt i 0.1.6
- Chibi-vampyren er fjernet. `FlaggermusFlokk` (`Tema.kt`) tegner flere chibi-flaggermus i ulik størrelse og blåtone (`tone` 0–2) ved «75 Hard», i tom tilstand, i ringen og som feiring.
- «Du starter i morgen» bruker `p.tekst` (lys i de mørke temaene).

## Nytt i 0.1.5
- **Tema «Creepy-cute»** (standard, satt én gang ved første start etter oppdateringen; Søt goth, Mørk lime og Lyst finnes fortsatt): svart, mørk rød og mørk blå.
  Bak alle skjermene tegnes (`SkogBakgrunn` i `Tema.kt`) stjernehimmel, fullmåne og silhuett av mørk granskog; Scaffold er gjennomsiktig når `Palett.tegning` er satt.
- **Chibi-figurer** (`Figur.CHIBI_FLAGGERMUS`, tegnet i Canvas): ved «75 Hard»-tittelen, i ringen, på «Du starter i morgen» og som feiring når dagen er fullført.

## Nytt i 0.1.4
- **Varsler etter meldingstype** (`velgVarsel` i `SvarSjekk.kt`): har det nyeste uleste svaret en varseltekst (`trening_meldinger.varsel`),
  brukes den med tittelen «75 Hard». Ellers ved ny versjon (`knapp = 'oppdater'`): «Ny versjon av 75 Hard er klar» – ikke når Play-varselet
  for samme versjon alt er vist, og aldri i tillegg «Claude har svart». Ellers «Claude har svart».

## Nytt i 0.1.3
- **App-ikoner** i kawaii-klistremerkestil (tykk mørk kontur #2A1A34): «Flaggermus» (standard – søt flaggermus med rosa sløyfe som holder
  et hvitt skilt med rosa 75), «Skalle på 75», «Skalle med 75» og «Ring». «Søt goth» (skalle i ring) og «Rutenett» er fjernet.
  `AppIkon.sikre()` rydder ved første start etter en oppdatering, så bare det valgte ikonet er på (gammelt valg som ikke finnes → Flaggermus).
- **Feiring:** i søt goth vises flaggermusa når en dag er fullført.

## Nytt i 0.1.2
- **App-ikoner** (`AppIkon.kt`): «Søt goth» (standard), «Ring» og «Rutenett» som adaptive vektorikoner (`res/drawable/ikon_*_forgrunn.xml`,
  `res/mipmap-anydpi-v26/ic_*.xml`). Hvert ikon er et `activity-alias` med launcher-intenten (MainActivity har den ikke);
  bare ett er slått på om gangen. Profil › App-ikon bytter med `setComponentEnabledSetting(..., DONT_KILL_APP)`, valget lagres på telefonen.

## Nytt i 0.1.1
- **Design:** mørkt design som i Løft (`Tema.kt`, `Palett`): stor fremdriftsring med dagnummer, fliser i to kolonner som fylles med
  aksentfarge når de er gjort, Reisen med kortene Lengste rekke og Vann totalt. Fanene heter I dag, Reisen og Profil.
- **Temaer** under Profil › Tema: «Søt goth» (standard første gang), «Mørk lime» og «Lyst», og bryteren «Pynt (skaller, flaggermus)»:
  egne søte figurer tegnet i Canvas (hodeskalle med rosa sløyfe i ringen, flaggermus, spøkelser, hjerte i stedet for hake).
- **Vann fra Vaner** (`VanerVann.kt`): finnes en teller-vane med «vann» i navnet i Vaner (samme konto), vises vannet som det største av
  75 Hards logg og Vaners verdi (glass/tomt = 0,25 l, dl, l/liter, ml). Vann lagt til i 75 Hard skrives til Vaner (rundet opp, med
  tidsstempel `l:<vane>:<dato>`, lagret bare hvis raden ikke er endret imens – ellers nytt forsøk, høyst 3).
- **Live synk** (`Sanntid.kt`): Supabase Realtime over OkHttp-websocket på `vaner_data` og `trening_data` mens appen er i forgrunnen
  (hjerteslag hvert 25. s, ny tilgangsnøkkel når den fornyes, ny tilkobling med økende pause).

## Funksjoner (0.1.0)
- **I dag:** «Dag X av N» med fremdrift, og dagens oppgaver ut fra reglene: kosthold, ingen alkohol, økter (én kan være ute),
  vann med +0,25/+0,5/+1 l og egen mengde, sider lest, dagens bilde (kamera eller galleri). Alt lagres med en gang, med angre-boble.
- **Reisen:** rutenett med alle dagene (fullført, i dag, kommende, ikke fullført i nøytral grå), trykk på en dag for å rette den, bildeserie.
- **Profil › Regler:** antall dager, vann i liter, økter per dag, minutter, én ute, sider, bilde, kosthold, alkohol,
  og om en glippet dag betyr ny start eller bare fortsett. Ferdige varianter Hard, Medium og Soft; endrer hun noe, blir det «Egen».
- **Glippet dag:** med «start på nytt» starter runden fra i dag med en angre-boble (ingen popup). Angrer hun, regnes dagen som tilgitt.
- Konto (bytt passord, logg ut), hva er nytt, Claude.
