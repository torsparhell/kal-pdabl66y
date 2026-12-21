# Løft – treningslogg for vektløfting (Android, for Elisabeth)

- Pakkenavn: `no.sparhell.loft` (kan ikke endres etter at appen er laget i Play Console). Første versjon: 0.1.0 (15.12.2026).
- Workflow: `.github/workflows/loft-android.yml` (tester som sperre, signert AAB som GitHub-release `loft-android`).
- Distribusjon: Google Play → Intern testing. Automatisk opplasting når Tor har laget appen i Play (repo-variabelen `PLAY_LOFT`).
- Signering: samme opplastingsnøkkel som Vaner og Hjem (alias `hjem`), lest fra `LOFT_KEYSTORE`/`LOFT_KEYSTORE_PASSWORD`.
- Regler for endringer: `KVALITET.md` (samme som Vaner).

## Konto og data
- Samme konto som Vaner (Supabase auth, e-post og passord). Appen lager ingen nye kontoer.
- Data: tabellen `trening_data` (`app = 'loft'`), låst per bruker. Telefonen har en kopi, så appen virker uten nett.
  Synk og fletting mellom telefoner per post (øvelse, økt, innstillinger) med tidsstempel; slettede er merket `slettet`.
- Chat med Claude: `trening_meldinger` (`app = 'loft'`), live-svar fra Edge-funksjonen `trening-claude`,
  byggejobb `trening-claude.yml`.

## Illustrasjoner
Nye øvelser trenger bare navn. Illustrasjonen hentes fra
`…/storage/v1/object/public/trening/loft/ovelser/<slug>.svg` (offentlig bøtte `trening`). Mangler den, ber appen
Edge-funksjonen `loft-illustrasjon` tegne den (én gang per navn), og henter den på nytt. Ingen ny app-versjon trengs.
slug: små bokstaver, æ→ae, ø→o, å→a, alt annet enn a–z og 0–9 blir «-».

## Funksjoner (0.1.0)
- **Økt:** start/fortsett, legg til øvelser (søk eller lag ny rett fra arket), sett med Forrige, kg og reps (tid for tidsøvelser),
  hake, +Sett, hviletimer som starter når et sett hakes av, Ferdig. Historikk over økter; slett med angre.
- **Øvelser:** liste med illustrasjon; ny/rediger (navn, muskelgruppe, utstyr, måles i kg × reps, tid eller reps), slett med angre.
- **Fremgang:** graf per øvelse (beste kg, estimert 1RM etter Epley, volum), løftet per uke (8 uker), rekorder, merker.
- **Rekorder:** tyngste vekt, 1RM, flest reps på samme eller høyere vekt, mest volum → boble nederst (+XP) og konfetti.
- **Profil › Feiring:** seks spillmoduser som slås av hver for seg – rekordfeiring med konfetti, ukerekke, nivå og XP,
  merker, «du har løftet en elefant», ukesmål-ring. Også ukesmål, hviletid, fargetema, hva er nytt, konto.
- Claude-knapp øverst på hver fane (som i Vaner).

## Økter (0.1.6, 21.12.2026 – ønsket av Elisabeth)
Fane «Økter» mellom Fremgang og Profil (`Okter.kt`). **Gjennomførte:** legg inn en økt i etterkant (dato med ‹ › eller datovelger, varighet,
øvelser med sett) og rett/slett loggede økter (angre-boble). Lagres som vanlige ferdige økter, så de teller i ukemål, muskelkart, XP og Fremgang.
**Bygg økt:** `Mal` (navn + øvelser med planlagte sett) i `Data.maler`, synket og flettet som øvrige poster (`m:<id>`); rediger, slett, «Start»
lager en vanlig økt med kg/reps ferdig utfylt. Ett felles skjema (`OktRedigerSkjerm`) for begge deler.

## App-ikon (0.1.3, 15.12.2026 – valgt av Tor)
Tre adaptive ikoner (vektor-drawables `ikon_*_forgrunn.xml`, bakgrunnsfarger i `values/ikoner.xml`, `mipmap-anydpi-v26/ikon_*.xml`):
**Søt goth** (standard: lilla stang, rosa skiver, søt hodeskalle med rosa sløyfe), **Lime vektstang** og **Lime pil**.
Profil › App-ikon bytter ikon. Hvert ikon er et `activity-alias` i manifestet med startintenten (MainActivity har ingen),
og bare ett er på; `AppIkon.velg` slår på det nye og av de andre med `DONT_KILL_APP`. Valget gjelder telefonen og synkes ikke.

## Creepy-cute (0.1.5, 16.12.2026 – ønsket av Elisabeth, likt som i 75 Hard)
Valgbart under Profil › Tema (ikke standard), valget huskes. Svart #05070F, mørk rød #C4263F, mørk blå #7C95E8, lys tekst #F5ECF0.
`Palett.tegning = true` tegner `SkogBakgrunn` (Pynt.kt: stjernehimmel, fullmåne, granskog) bak alle skjermer i `LoftTema`; skjermflater bruker
`p.flate` (gjennomsiktig i dette temaet). Pynt-bryteren styrer tre chibi-flaggermus (`chibiFlaggermus`) i stedet for skallene. Ingen vampyr.

## Temaer (0.1.2, 15.12.2026 – godkjent av Tor)
- **Søt goth** (standard første gang appen åpnes): bakgrunn #0C0810, kort #1C1224/#2A1A34, rosa aksent #FFA8D8 (tekst på rosa
  #3A0A2C), lilla #C8A0FF, tekst #F6E4F2, dempet #B89AB4. Muskelkart: trent = rosa, delvis = #7A2A68. Ukesring rosa,
  ukerekke med hjerte. Rekordkort i rosa med sløyfeskalle, hjertekonfetti i rosa og lilla.
- **Pynt (skaller, flaggermus)** – bryter under Profil › Tema, på som standard: egne, originale Canvas-tegninger (`Pynt.kt`) av søte
  hodeskaller med rosa sløyfe, flaggermus, hjerter og spøkelser på Hjem øverst til høyre og bak rekordkortet. Ingen kjente figurer.
- **Mørk lime** og **Lyst** kan også velges. Nytt tema = ny `Palett` i `Tema.kt` og en linje i `enum class Tema`.

## Design (0.1.1, 15.12.2026 – godkjent av Tor, inspirert av Hevy)
Mørk bakgrunn #121417, kort #1D2126/#2A2F36, lime aksent #C6F432 (tekst på lime #121417), dempet tekst #8A9199, ferdige
sett-rader #1E3A1A, runde hjørner, store tall. Faner: Hjem, Øvelser, Fremgang, Profil. Fargene ligger i `Tema.kt` som en
`Palett` – et nytt tema (f.eks. goth) er en ny `Palett` og en ny linje i `enum class Tema`; skjermene bruker bare `LocalPalett`.
- **Hjem:** dato, «Hei, <navn>», ukeskort (ring, ukerekke, nivå), muskelkart forfra/bakfra (≥ 6 sett i uka = lime, færre = mørk lime),
  «Dine økter» med «Gjenta», stor lime «Start økt»/«Fortsett økt».
- **Aktiv økt:** lukk-pil (økta fortsetter), navn (trykk for å endre), lime «Ferdig», Tid/Volum/Sett, øvelseskort med illustrasjon,
  sett-rader som blir grønne når de hakes av, pokal på rekordsett, «+ Sett», hvilepille nederst med −15/+15.
- **Ny rekord:** lime kort nederst med «NY PERSONLIG REKORD», stort tall, øvelse og brikker (+kg, +XP · nivå), konfetti.
- **Økt ferdig:** Tid/Volum/Sett, elefantkortet, rekorder i dag, nye merker, «Lagre økta».
- **Fremgang:** øvelse og periode, «Beste løft» med endring, arealgraf, Beste kg/1RM/Volum/Reps, Est. 1RM og Økter, rekorder, merker.
- **Ny øvelse:** ark nedenfra (samme ark fra Øvelser og fra økta) med illustrasjonsflate, navn, muskelgruppe, utstyr og måling.
