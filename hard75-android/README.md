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
- Elisabeths data er hellige: Tor skal aldri se dem. Testene bruker bare oppdiktede data.

## Funksjoner (0.1.0)
- **I dag:** «Dag X av N» med fremdrift, og dagens oppgaver ut fra reglene: kosthold, ingen alkohol, økter (én kan være ute),
  vann med +0,25/+0,5/+1 l og egen mengde, sider lest, dagens bilde (kamera eller galleri). Alt lagres med en gang, med angre-boble.
- **Reisen:** rutenett med alle dagene (fullført, i dag, kommende, ikke fullført i nøytral grå), trykk på en dag for å rette den, bildeserie.
- **Innstillinger › Regler:** antall dager, vann i liter, økter per dag, minutter, én ute, sider, bilde, kosthold, alkohol,
  og om en glippet dag betyr ny start eller bare fortsett. Ferdige varianter Hard, Medium og Soft; endrer hun noe, blir det «Egen».
- **Glippet dag:** med «start på nytt» starter runden fra i dag med en angre-boble (ingen popup). Angrer hun, regnes dagen som tilgitt.
- Konto (bytt passord, logg ut), hva er nytt, Claude.
