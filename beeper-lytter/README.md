# Beeper-lytter

Henter nye meldinger fra Beeper Desktop hvert 10. minutt og legger dem i databasen (`innsamling.beeper`).
Live-løpet (Edge-funksjonen `epost-live`) tar én samtale om gangen i én bolk: Haiku sorterer bort prat,
Sonnet lager gjøremål og krysser av det Tor selv har svart på. **Den leser bare – den sender aldri meldinger.**

Hver runde leser minst et døgn bakover, så meldinger Beeper henter sent (etter at PC-en har sovet) kommer med.
Har PC-en vært av, leses hele pausen (høyst 14 dager) om igjen i hver runde det neste døgnet.

Samtaler der meldingene er satt til å forsvinne, hoppes over (Tor 23.12.2026). Krever Beeper 4.2.808 eller nyere; eldre sier ikke fra.
På PC-en oppdateres lytteren av `epostkopi/windows/installer.ps1` (valg 1).

Kjører på PC-en Visning (Windows), der Beeper Desktop står på. Er PC-en eller Beeper av, tar morgenkjøringen det som ble liggende.

## Oppsett (én gang)
1. Beeper → Settings → Developers → slå på Beeper Desktop API → «+» ved Approved connections → lag et token
   **uten** «Allow sensitive actions» (da kan det ikke sende).
2. Nøkkelen til databasen ligger i Vault som `beeper_lytter` (be Claude hente den).
3. Lag `%USERPROFILE%\beeper-lytter\start.cmd` (ikke i repoet):
   ```
   set BEEPER_TOKEN=<token>
   set BEEPER_LYTTER_NOKKEL=<nøkkel>
   node "%USERPROFILE%\beeper-lytter\beeper.mjs" >> "%USERPROFILE%\beeper-lytter\logg.txt" 2>&1
   ```
4. Planlagt oppgave i Windows som starter `start.cmd` ved pålogging og starter på nytt om den stopper.

Fra 23.12.2026 bruker meldingskopien (`epostkopi/`, «Meldingene fra Beeper») den samme nøkkelen, `token.dpapi`. Flytt eller slett den ikke uten å rette begge.

Status: `select * from innsamling.beeper_status;` – nye meldinger: `innsamling.beeper`, køen: `innsamling.live_beeper`.
