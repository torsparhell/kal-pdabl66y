# Plattformer og avvik

Tor 29.12.2026: appene skal ikke ha like funksjoner og design på tvers av plattformer. Før designendringer, nye funksjoner og feilrettinger: list opp plattformene under og spør hvilke det gjelder. Bygg bare dem.

## Plattformene
| App | Har |
|---|---|
| Gjøreliste | iPhone, Apple Watch, Mac, nettside, Windows (frosset) |
| Brev | iPhone, Mac, Windows (bygges i batcher) |
| Almanakk | iPhone, Apple Watch, Mac, Windows (frosset) |
| Budsjett | iPhone, Mac, Windows (frosset) |
| Regnskap | iPhone, Mac |
| Møter | iPhone, Mac, artefakt |
| Hjem | iPhone/iPad, Mac, Android, nettside |
| Handle | iPhone, Mac, Android, nett |
| Jobb | iPhone, Apple Watch, Android (parkert) |
| Ro | iPhone, Mac |
| Spill | iPhone, Mac |
| Løft | iPhone, Apple Watch |
| Mat | iPhone (Tor), Android (Elisabeth) |
| Marit | iPhone, Android |

## Avvik fra og med 29.12.2026
| Dato | App | Hva | Finnes på | Finnes ikke på |
|---|---|---|---|---|
| 29.12.2026 | Alle med innlogging | Passkey | iPhone, Mac, nettsidene | Android, Windows (passord og kode) |
| 29.12.2026 | Gjøreliste | Oppsett av tofaktor med QR-kode | iPhone, Mac | Nettsiden, Windows |
| 30.12.2026 | Handle (og lista i Gjøreliste og Hjem) | Lenker vises med kort navn og domene og kan åpnes | iPhone, iPad, Mac, Android | Nettsidene (`felles/HandleWeb/handle.js`) |
| 31.12.2026 | Handle | Kompakt liste per butikk, forslag i butikken, dra mellom butikker, ny «Ny vare» | iPhone | iPad, Mac, Android, nettsidene, Gjøreliste og Hjem på iPhone får samme liste (felles kode) |
| 30.12.2026 | Lokal KI | «Lagre» på bilder: iPhone legger dem i Bilder, Mac spør hvor fila skal ligge | iPhone, Mac | |

## Ulikt fra før (ikke gjennomgått på nytt)
- Gjøreliste: unntakene i `gjoreliste-ios/DESIGN.md`; Windows: `gjoreliste-windows/PARITET.md`.
- Almanakk og Budsjett for Windows: `almanakk-windows/PARITET.md`, `budsjett-windows/PARITET.md`.
- Budsjett: «Budsjettet på PC-en» (lås opp med passkey, 1.1.2027) finnes på iPhone, Mac og Windows (2.1.2027). Windows slippes inn med kode fra iPhone («Slipp inn Windows», bare iPhone, ikke Mac) og har ingen «Flytt til PC-en».
- Brev for Windows: ctx `brev-windows-paritet`.
- Hjem: flisene på veggskjermen finnes ikke på nettsiden (`hjem-ios/DESIGN.md`).
- Hjem: «Legg til» med ikoner, samlet Smartflis og Smartflis låst/åpen er bestilt bare for iPad og iPhone (Tor 29.12.2026). Koden ligger i `hjem-rn/`, som Android deler, så den kan følge med neste Android-utgave.
- Hjem: «Når ikke alle får plass» på Bilder (Tor 29.12.2026) er laget for iPad og iPhone. Android får koden fra `hjem-rn/`, men sender ikke hodene i bildet, så der beskjæres det som før.
- Ro og Chrome-utvidelsen Tors verktøy er to egne apper.
