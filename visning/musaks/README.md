# Museakselerasjon av mens Moonbum er koblet til

Tor 22.12.2026: slå av museakselerasjonen («Forbedre pekerpresisjon») når Moonbum kobler til PC-en Visning, og sett tilbake det som var
før når den kobler fra. Moonbum regner ut hvor pekeren er, og det går bare når ett musepunkt alltid er like langt.

**Installer** (PowerShell på Visning, svar Ja når Windows spør):
```
irm https://raw.githubusercontent.com/torsparhell/kal-pdabl66y/main/visning/musaks/installer.ps1 | iex
```
**Fjern:**
```
$env:MUSAKS='fjern'; irm https://raw.githubusercontent.com/torsparhell/kal-pdabl66y/main/visning/musaks/installer.ps1 | iex
```

## Slik virker det
- `F:\Musaks\musaks.exe` er `Musaks.cs`, oversatt på PC-en av Windows selv. Ingen vinduer.
- Vibepollo starter det via **State Commands** (`global_state_cmd` i `sunshine.conf`): når første klient kobler til, uansett app.
- Programmet blir stående til strømmen er slutt, og setter tilbake nøyaktig det gamle ca. 6 sekunder etterpå. Det ser på portene
  Vibepollo bare har åpne under strømming, så brudd på nettet, krasj og to klienter samtidig går bra.
- Ingenting skrives til Windows-innstillingene. Etter omstart gjelder alltid Tors egen innstilling.
- En kopi av `sunshine.conf` legges i `F:\Musaks` før den endres. Starter ikke Vibepollo etterpå, settes den tilbake.
- Logges PC-en inn mens Moonbum alt er koblet til, starter det fra påloggingen (`Musaks` i `HKLM\…\Run`).

**Hvorfor State Commands** (lest i Vibepollo 2.18.9): «Command Preparations» angres først når appen avsluttes, ikke når du kobler fra.
«Connect/Disconnect Commands» per klient kjøres av hver klient for seg, så den første som gikk ut, ville slått den på for den andre.
Alle kjøres som den påloggede brukeren, også når Vibepollo er en tjeneste. Derfor virker innstillingen i riktig økt.

## Målt (Windows hos GitHub, pekerfart på midten): piksler per musepunkt
| Musepunkter i én hendelse | Med akselerasjon | Uten |
|---|---|---|
| 1 | 0,57 | 1,00 |
| 6 | 0,90 | 1,00 |
| 15 | 1,27 | 1,00 |
| 30 | 1,99 | 1,00 |
| 60 | 2,33 | 1,00 |

Spill som leser musa rått (raw input), bryr seg ikke om akselerasjonen og påvirkes ikke.

**Indre skjerm (23.12.2026):** akselerasjonen i Windows er av også der, men Moonbum (fra 0.1.25) lager den samme kurven selv ut fra tabellen over. Endres tabellen, endre `MoonbumAcceleration` i forken.
