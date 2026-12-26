# Symptomer (Android) – Elisabeths symptomlogg

Startet 21.12.2026.

- Pakkenavn: `no.sparhell.symptomer` (kan ikke endres etter at appen er laget i Play Console)
- Workflow: `.github/workflows/symptomer-android.yml` – funksjonstester som sperre, signert AAB (release `symptomer-android`, fila `Symptomer.aab`). Grener `symptomer-test/**` kjører bare tester og bygg.
  Automatisk opplasting til Intern testing er PÅ fra 21.12.2026 (også første versjon, som for Løft). Skrus av med repo-variabelen `PLAY_SYMPTOMER=nei`.
- **Fellesmodul:** `../elisabeth-felles/` (chat, innlogging, tema, oppdatering, varsler, krasj). Første app som bruker den. Se `elisabeth-felles/README.md`.
- Konto: samme som Vaner. Data: `trening_data` med `app = 'symptomer'`, låst per bruker; telefonen har en kopi; to telefoner flettes per ting (sist endret vinner, slettet står igjen som merke).
- Chat: `trening_meldinger` (`app = 'symptomer'`), live-svar fra `trening-claude`. I Symptomer kan hun også spørre om helsa: svarene bygger på loggen hennes, ingen diagnoser, tydelig om lege/legevakt (`HELSE_REGLER` i `trening/supabase/trening-claude/index.ts`). Ønsker bygges av `trening-claude.yml` med den harde kontrollen.
- **Personvern:** skjermbildet til Claude gjøres uskarpt med «Tallene dine er skjult» (`Skjul`, `SkjulForSkjermbilde`).
- Elisabeths data er hellige: Tor skal aldri se dem. Testene bruker bare oppdiktede data. Ingenting privat i repoet: se `vaner-android/REGLER.md`.

## Slik er appen bygget (0.1.0)
- **I dag** (`IDag.kt`): «Hjalp det?»-kort, Pågår nå (Bedre/Verre/Over), Faste plager (liten graf 14 dager, vanlig nivå, fysio «x av y denne uka» med Gjort), Syklus-rad (når på), Logg noe nytt (episoder som brikker, Nytt, Bra dag), dagens logg.
- **Loggearket**: ett trykk på 1–10 lagrer med en gang (angre-boble). Detaljer etterpå: sted (hodepine), side av hodet, vondt i/rundt øyet og sparklies (hodepine, 0.1.2; telles i Mønstre og PDF), hva hun tok (spør om 2 timer: `Oppfolging`, varsel med Ja/Litt/Nei → `VirketSvar`), utløsere, notat, Over, Slett.
- **Rette tid i ettertid** (0.1.3): i loggearket under «Tid» trykker hun på Start eller Slutt, velger dato og klokkeslett. Glemte hun «Over», legger hun inn sluttiden (`Handling.settTid`: slutt ikke før start, ingenting fram i tid, angre-boble). Varighet, mønstre og PDF bruker de nye tidene.
- **Rette mens i ettertid** (0.1.5): i Kalender (når syklus er på) ligger kortet «Mens» med de siste periodene. «Legg inn mens» og «Rett» åpner et ark med start og slutt (datovelger, ikke fram i tid, slutt ikke før start, ingen overlapp), «Slett mens» fjerner. Angre-boble. `Handling.leggInnMens/settMens/slettMens`.
- **Episoder** pågår til «Over» (rydder seg selv etter 24 t uten sluttid). **Faste plager** logges når de er verre enn vanlig.
- **Kalender** (`Oversikt.kt`): prikk per dag (sterkere farge = verre), blad = bra dag, farget dag = mens; dagen under med vann/kaffe/søvn.
- **Mønstre** (`Analyse.kt`): varighet, hva som hjelper, sammenheng med vann < 1 l og kaffe ≥ 4 (Vaner), søvn < 6 t (Health Connect), mensstart ±2 dager. Krever 20 kjente dager. **PDF til legen** (`Rapport`).
- **Innstillinger**: symptomene (navn, type, vanlig nivå, fysio per uke, fjern), syklus av/på, Health Connect (søvn + mens, bare lesing), kveldsspørsmål kl. 20 (av som standard), tema og pynt, hva er nytt, konto.
- **Første oppstart** (`OppstartSkjerm`): velg symptomer og hvilke som er faste plager, Start.
- **Ikon**: svart hjerte med flaggermusvinger og pulslinje; eget monokromt lag for tematiske ikoner.

## Ikke med ennå
- Fysioøvelser logget i Løft (i dag: «Gjort» i Symptomer). Bygges når Elisabeth ber om det.
- Vaner, Løft og 75 Hard er ikke flyttet over på `elisabeth-felles/` ennå – én om gangen, hver med egne tester.
