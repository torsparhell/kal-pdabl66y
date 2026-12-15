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

## Ikke med ennå (neste runde)
- Apple Watch-app: puls, hvile styrt av pulsen, telling av reps, dobbeltknip for å snakke.
- Live Activity på låseskjermen og i Dynamic Island.
- Spotify-knapper (pause/hopp) i appen.
- Formsjekk med video.
- Delingsbryter i Elisabeths Løft (bare når hun vil).
