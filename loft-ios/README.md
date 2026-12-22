# Løft for Tor (iPhone)

Tors egen treningsapp for vektløfting, med en coach som lytter i AirPods. Laget 15.12.2026.
Ikke det samme som Elisabeths Løft (`loft-android/`).

- Bundle-ID `no.sparhell.loft`, workflow `.github/workflows/loft-ios.yml`, TestFlight. **Tor må lage appen i
  App Store Connect** (Apper → + → Ny app, iOS, navn «Løft», bundle-ID `no.sparhell.loft`) før første opplasting går gjennom.
- Innlogging: Gjøreliste-kontoen (felles `LagretInnlogging`, tjeneste `no.sparhell.loft`).
- Design: `DESIGN.md`.

## Data (Supabase, migrering `supabase/migrasjoner/2026-12-15-loft_tor.sql`)
- `loft_tor_okter` (hele økta i `data`), `loft_tor_utstyr`, `loft_tor_profil` (senter, travelhet per ukedag/time,
  coachens notater) – bare Tor (`is_owner()`).
- Deling: `trening_deling` (skrives bare av den som deler), `trening_delte_okter` (sammendrag), `trening_kudos`.
- Telefonen har en kopi av alt (Application Support/loft), så appen virker uten nett. Feil lagres i `app_feil` (`app = 'loft-tor'`).

## Coachen
- Tale → tekst skjer **på telefonen** (`SFSpeechRecognizer`, nb-NO, gratis). Lydøkta er `playAndRecord` med
  `mixWithOthers` (Spotify spiller videre), `bluetoothHighQualityRecording` (AirPods med H2 beholder musikkvaliteten)
  og `duckOthers` bare mens coachen snakker. Bakgrunnslyd (`UIBackgroundModes audio`) så den virker med skjermen låst.
- Enkle ting tolkes på telefonen (`Tolk.lokal`): «80 kilo 8», «8», «neste», «ferdig med økta», «coach stille».
- Resten går til Edge-funksjonen `loft-coach` (`supabase/functions/loft-coach`):
  `lag_okt` (Sonnet), `prat` (Haiku – humør, energi, trygghet og endringer i økta), `apparat` (Sonnet, bilde),
  `oppsummer` (Haiku).
- Hvile: coachen sier fra (og telefonen vibrerer) når hvilen er over.

## Apple Watch (0.2.0, `LoftKlokke/`, bundle-ID `no.sparhell.loft.watchkitapp`)
- iPhonen starter styrkeøkta på klokka (`HKHealthStore.startWatchApp`) når en økt starter. Klokka kjører en
  `HKWorkoutSession` (puls hele økta, teller i aktivitetsringene).
- WatchConnectivity (`Loft/Klokke.swift`): iPhonen sender øvelse, vekt, sett og hvile; klokka sender puls, «sett ferdig» og «neste».
- Dobbeltknip (`handGestureShortcut(.primaryAction)`) = sett ferdig. Klokka teller reps med bevegelsessensoren
  (et forsøk; telt antall brukes bare når det er 1–50, ellers planlagt).
- Hvile etter pulsen (`Lager.nyPuls`): hvilen slutter tidlig når pulsen har falt 25 slag fra slutten av settet (tidligst
  etter 45 s eller 60 % av planen), og forlenges 20 s én gang hvis pulsen fortsatt er høy.
- HealthKit slås på for begge bundle-ID-ene av workflowen (App Store Connect-API-et).

## Låseskjermen (0.3.0, `LoftWidgets/` + `Delt/`, bundle-ID `no.sparhell.loft.widgets`)
- Live Activity og Dynamic Island (`OktAktivitet`, `LiveAktivitet.swift`): øvelse, sett, kg × reps eller hvile, puls,
  knapper +15 s / Klar / Sett ferdig / Coach, og Spotify (⏮ ⏯ ⏭). Knappene er `LiveActivityIntent` som kjører i appen
  (`Laaseknapper.utfor`, satt i `LiveAktivitet.koble`).

## Spotify (0.3.0, `Spotify.swift`)
- Spotifys Web API med PKCE (ingen hemmelighet). Krever Spotify Premium og at Spotify spiller på en enhet.
- Klient-ID: lag en app på developer.spotify.com (Redirect URI `loft://spotify`, Web API), og legg ID-en i
  `loft_tor_profil` (id `spotify`, data `{"klient": "<id>"}`). Appen henter den ved oppstart – ingen ny versjon.
- Stemmen: «neste sang», «pause musikken», «spill musikk».

## Supersett (0.3.0)
- `Ovelse.gruppe` (A, B …): øvelser med samme bokstav tas annenhver gang uten hvile; hvilen kommer etter runden.
- Lages fra prikkene i økta («Supersett med <neste>», «Del opp supersettet»), av coachen (`lag_okt` og `prat`, type `supersett`).

## Utstyr, Helse, PT og Gjøreliste (0.3.0)
- **Utstyret ligger i databasen** (`loft_tor_utstyr`), aldri i appen: nye maskiner og øvelser krever aldri ny versjon.
  «Legg til selv» og samme side (`UtstyrSide`) for nytt og eksisterende; kamera som før. Standardutstyr for et lite
  senter lagt inn 15.12.2026 (manualer, stang, kettlebells, benk, mølle, romaskin, matter, bokser, kabel, nedtrekk,
  sittende roing, beinpress, leg curl, leg extension, brystpress, chins/dips).
- **Helse** (`Helse.swift`): søvn, HRV og hvilepuls mot snittet siste 14 dager, vekt, siste økter. Apple gir ikke apper
  readiness-scoren, så Tor velger «Apple sier» (Hvil/Rolig/Klar/Kjør på) i dagsform-arket; coachen vekter den tyngst.
- **PT-programmet** (`Profil.pt`, Senteret): et forslag, ikke et krav. I dagsform-arket: Ta hensyn / Følg det / Ikke i dag.
- **Gjøreliste**: alltid ett åpent gjøremål «Styrkeøkt med Løft» (id `loft-okt-ÅÅÅÅMMDD`). Når en økt lagres, krysser Løft
  det av (`gjort_av = 'loft'`) og legger inn neste to dager senere. Gjøreliste lytter i sanntid.

## Øvelsesbilder (0.3.0)
- Hevy-stil (grå 3D-figur, musklene i oransje), laget av Tor i Gemini 15.12.2026. Ligger i `trening/bilder/loft-tor/`
  (utenfor appen, bygger ikke appen) og hentes fra GitHub. `kart.json` kobler øvelsesnavn (slug) → bilde, bare eksakte treff.
- Nytt bilde: legg `<slug>.jpg` (maks 900 px) i mappa og en linje i `kart.json`, push. Ingen ny app-versjon.
- Vises øverst i fokusmodus (trykk = «Usikker» med stort bilde), i «Resten av økta» og i øvelseslista på apparat-siden.
- **Videoer:** `videoer.json` i samme mappe kobler bildefil/slug → YouTube-ID (korte videoer med bare øvelsen, valgt 15.12.2026). «Se video» under bildet i «Usikker» og et lite ▶︎ i øvelseslista; åpner YouTube-appen. Tommel opp/ned ved «Se video» lagres i `loft_tor_videovurdering`; tommel ned får coachen (`loft-coach`, handling `ny_video`: Haiku + nettsøk, noen øre) til å finne en ny video med en gang, helst fra kanalene han har likt (ellers lignende kanaler). Den sjekkes mot YouTube (oEmbed) og lagres i `loft_tor_videobytte`, som går foran `videoer.json`.

## Prøver (22.12.2026)
- Regnereglene (tolking av tale, rekorder, styrkescore, når økta sluttet, siste natt, fletting med skyen) ligger i
  `Loft/Regler.swift` og prøves med `loft-ios/tester/kjor.sh` (bare `swiftc`, Mac eller Linux, uten nett og telefon).
- Det som ikke har nådd skyen, står i `venter.json` (`Lager.Venter`): økter, utstyr, profil, slettinger, delinger med
  venner og avkryssingen i Gjøreliste. Nye felt der må leses med `decodeIfPresent`, ellers glemmes det som ventet.

## Ikke med ennå (neste runde)
- Formsjekk med video.
- Delingsbryter i Elisabeths Løft (bare når hun vil).
