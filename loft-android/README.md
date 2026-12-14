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
- **Innstillinger › Feiring:** seks spillmoduser som slås av hver for seg – rekordfeiring med konfetti, ukerekke, nivå og XP,
  merker, «du har løftet en elefant», ukesmål-ring. Også ukesmål, hviletid, fargetema, hva er nytt, konto.
- Claude-knapp øverst på hver fane (som i Vaner).

Skjermene er enkle Material-skjermer foreløpig; nytt design (inspirert av Hevy) kommer fra hovedchatten.
