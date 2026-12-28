# Kilder og handlinger for menyene og hele veggen
Mangler en kilde, sier menyen det kort eller skjuler valget. Ingenting her henter noe før det trengs.

## Kilder
| Navn | Form | Hvor |
|---|---|---|
| `kilder` | `{ [kilde]: 'klar' \| 'mangler' \| 'laast' }` | Broen. Hva som er koblet til, uten å hente noe. Gir «Koble til …» i «Legg til» |
| `broen` | `{ kan: ('toppmeny' \| 'naerProfil' \| 'tastatur')[] }` | Valg som trenger ny Swift, vises først når de står her |
| `innstillinger` | `InnGruppe[]` (`meny/Innstillinger.tsx`) | `InnstillingerView.swift` som en liste: samme grupper, rekkefølge, fotnoter og `if` som i dag. `apning` kan være med, men vises på «Overganger» |
| `tilganger` | `{ id, status: 'ja' \| 'nei' \| 'spor' \| 'finnesIkke' }[]` | Id-er: `mikrofon tale kamera bilder posisjon varsler bluetooth lokaltnett kalender paaminnelser kontakter bevegelse helse musikk hjem ansikt nfc`. Spør aldri ved oppstart |
| `skjerm` | som i `data.ts` | `naer` = `aapen`, `sistRort` = siste trykk på skjermen, også i Swift-flisene |
| `tast` | `{ nr: '1'–'4', tid }` | `UIKeyCommand` på iPaden |
| `lyder` | `{ v, navn }[]` | Lydfilene i appen ut over `ring`, `pling`, `ferdig`, `tikk`: treklikk, stasjonspling |
| `stemmer` | `{ v, navn }[]` | De norske stemmene i `AVSpeechSynthesisVoice` |
| `bilder` | som i `data.ts`, gjerne med `album?` | «Eget bilde» og «Bilder på rad» |

Brukes også, fra de andre gruppene: `vakter`, `kalender`, `vaer`, `musikk`, `spillelister`, `hus`, `gjoremal`, `handleliste`, `penger`, `lager.sover`.

## Handlinger
| Navn | Data | Hva |
|---|---|---|
| `hus.lysnivaa` | `{ prosent: 0–100, varmt?: boolean }` | Alle lysene. 0 = av. `angre` må sette hvert lys slik det var. Samme kode som `hus.flereLys`. `RNBro.trygtHuskall` må slippe `brightness_pct` og `color_temp_kelvin` gjennom for `light.turn_on`; i dag er bare av og på lov |
| `musikk.spill` | `{ liste?, volum? }` | Uten `liste`: det som sist ble spilt |
| `musikk.pause` | `{}` | |
| `musikk.bytt` | `{}` | Spill eller pause. Dobbelttrykk på Spotify |
| `hus.lysAv`, `bil.varme`, `hus.stovsuger` | som hos de andre gruppene | Dobbelttrykk («favoritten») |
| `innstilling.sett` | `{ id, verdi }` | Lagrer, og kilden `innstillinger` sendes på nytt |
| `innstilling.trykk` | `{ id }` | Knappene: posisjon, logg ut. Er det endringer som ikke er sendt, kommer to nye rader i gruppa («Send endringene først, så logg ut», «Logg ut og forkast 3 endringer»), ingen boks |
| `innstilling.side` | `{ id }` | Åpner en side som må være i Swift, som innlogging |
| `tilgang.be`, `tilgang.aapne` | `{ id }` | Spør, eller åpner appens side i iOS. Bare iOS kan slå på noe som er avslått |

Rett gjennom broen, og finnes i dag: `lyd`, `les_opp`, `lysstyrke`, `besok`, `laas`, `profil`, `rediger`, `aapneApp`, `velgVegg`, `aapneInnstillinger`. `les_opp` kan få `stemme`.

## Pakker
Ingen nye trengs. `expo-audio` ville gitt lyder uten nytt bygg for hver lyd, og Skia mykere snø og regn.
