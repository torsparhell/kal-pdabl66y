# Sikkerhetskopi av Home Assistant (Pi-en)

Tor 22.12.2026: kopiene skal ligge på et bedre sted enn minnekortet i Pi-en – på PC-en Visning og hos Nabu Casa.
Home Assistant tar kopien selv, hver dag kl. 14:15 (før oppdateringene kl. 15:00 og 17:30). Med: alle tillegg (også
deCONZ, der Zigbee-knappene er paret), innstillinger, historikk, `share` og `ssl`. Uten `media` (lydbøkene).

| Sted | Beholder | Hvis stedet er nede |
|---|---|---|
| Pi-en | 10 nyeste | – |
| Nabu Casa | 1 (den nyeste) | hoppes over, de andre får kopien |
| Visning (`F:\HA-kopier`) | 30 nyeste | hoppes over til neste dag, de andre får kopien |

Bare de automatiske kopiene ryddes. Kopier tatt for hånd blir liggende til noen sletter dem.

**Hvorfor denne veien:** Home Assistant kan dette fra før (kryptering, rydding, flere steder). Skulle PC-en hentet kopiene
selv, måtte den hatt en nøkkel inn til Home Assistant. Nå har Pi-en bare tilgang til én mappe på PC-en.

**Vakta:** `call public.ha_kopi_vakt()` går kl. 03:40 UTC. Har Visning eller Nabu Casa ikke fått en kryptert kopi med
deCONZ på 8 dager, kommer det i feilregisteret (`feiljakt_funn`, nøkkel `ha-kopi-visning` / `ha-kopi-nabu`). Aldri varsel til
noen telefon. Siste kjente kopier: `select verdi from feiljakt_status where id = 'ha-kopi'`.

## Oppsett – rekkefølgen er viktig
Nøkkelen må settes **før** Visning slås på som sted. Uten nøkkel tar Nabu Casa ikke imot, og Visning ville fått en ukryptert kopi.

1. **Nøkkelen.** Home Assistant: Innstillinger > System > Sikkerhetskopier > Konfigurer (Configure backup settings). På kortet
   «Krypteringsnøkkel»: trykk **Angi** (Set), last ned nødpakken (Emergency kit) og fullfør med «Angi krypteringsnøkkel».
   Legg fila i passordhåndtereren og slett den fra Nedlastinger. **Uten nøkkelen kan ingen åpne kopiene, heller ikke Nabu Casa.**
2. **PC-en.** På Visning, i PowerShell (svar Ja når Windows spør):
   ```
   irm https://raw.githubusercontent.com/torsparhell/kal-pdabl66y/main/visning/ha-kopi/installer.ps1 | iex
   ```
3. **Koble til.** Skriptet åpner Innstillinger > System > Lagring. Legg til lagring med verdiene skriptet viser; passordet limes
   inn med Ctrl+V. Bruk må være **Sikkerhetskopi**. Trykk Enter i PowerShell etterpå.
4. **Slå på Visning.** Samme side som i punkt 1: slå på Visning under «Steder». Trykk så ⋮ øverst > «Endre standardsted»
   (Change default action location) og velg **dette systemet** – ellers stopper oppdateringer av tillegg når PC-en er av.
5. Si fra til Claude, som tar en prøvekopi og kontrollerer alle tre stedene.

Får PC-en en ny adresse fra ruteren, mister Home Assistant kontakten: rett «Server» på lagringen, eller gi PC-en fast
adresse i Deco-appen.

## Gjenopprette på en ny Pi
Du trenger: ny Pi 4 med nytt kort (større enn det gamle innholdet + 2 GB), ConBee-pinnen, nøkkelen fra passordhåndtereren og
innloggingen til den gamle Home Assistant.

1. Skriv Home Assistant OS (Raspberry Pi 4, 64-bit) til kortet med Raspberry Pi Imager.
2. Slå av den gamle Pi-en, flytt ConBee-pinnen, start den nye og åpne `http://homeassistant.local:8123`.
3. Velg **Last opp sikkerhetskopi** på velkomstsiden og ta den nyeste fila fra `F:\HA-kopier` (ikke pakk den ut), eller logg inn
   på Nabu Casa og hent den derfra.
4. Velg alt, skriv inn nøkkelen med bindestrekene og start. Det kan ta en time. Ikke last siden på nytt.
5. Logg inn med den gamle brukeren. Batteriknapper kan stå som utilgjengelige til de trykkes på. Lydbøkene (`media`) må kopieres
   inn på nytt.

## Prøve uten å røre den som kjører
- **Fila og nøkkelen (nok til vanlig):** i Home Assistant, Innstillinger > System > Sikkerhetskopier > Vis alle, åpne den nyeste og last
  den ned **fra Visning**. Home Assistant låser den opp med nøkkelen på vei ut. Åpnes fila etterpå i 7-Zip og deCONZ ligger der,
  er både fila og nøkkelen gode. Slett den nedlastede fila etterpå – den er ikke kryptert.
- **Full gjenoppretting (bare ved behov):** en virtuell maskin på PC-en uten ConBee-pinnen. Ikke gjør det uten videre: en
  gjenopprettet Home Assistant på nett kjører de samme automasjonene og styrer de samme lysene, støvsugeren og bilen som den
  ekte. Gjøres sammen med Claude, med automasjonene stoppet først. Zigbee kan bare prøves med pinnen flyttet.
