# Kilder og handlinger til gruppen «hus» (Home Assistant)

13 fliser i `register-hus.ts`. Alt leses fra kilden `hus` (`Enhet[]`), med noen slag i tillegg. Flisene finner selv riktig enhet etter slag. Valg bak blyanten er frivillige.
Flisene viser aldri rå tilstander: en ukjent kode blir «Klar», «På» eller «Trenger hjelp», og `unavailable`, `unknown` og `none` blir «Svarer ikke nå».
**Ingenting av dette er prøvd mot det ekte huset.** Kodene for støvsugeren er lest i kildekoden til tillegget `dreame-vacuum` (Tasshack, grenen `master`), 28.12.2026. Det er ikke sjekket at det er akkurat det tillegget som er installert.

## Det broen må gjøre i dag for at noe skal virke
Edge-funksjonen `hjem` slipper nå bare gjennom seks attributter (`HA_ATTR`), ikke `binary_sensor` eller `person`, og ingen brytere, temperatur eller rom (`HA_TJENESTER`, også `husTjenester` i `RNBro.swift`). Det må utvides etter tabellene under. Send bare det som står her.

## Kilden `hus`
Felles: `id` (entity_id), `navn` (friendly_name), `rom` (området i Home Assistant, om det er satt), `tilstand` (state, uendret), `attr`, `kan`.

| slag | fra | attributter flisene leser |
|---|---|---|
| `stovsuger` | `vacuum.*` | `battery_level`; rommene: `rooms` og `selected_map` slik støvsugeren gir dem, eller `rom` som liste med navn eller `{id, navn}` |
| `lys` | `light.*` | `brightness` (0–255), `color_temp_kelvin`, `rgb_color`, `last_changed` (bare plantelys) |
| `uttak` | `switch.*` som er ekte uttak. Ikke innstillingsbrytere (barnesikring, modus o.l.) | `last_changed` (bare plantelys) |
| `varme` | `climate.*`, ikke bilen (den er `bil`) | `current_temperature`, `temperature`, `min_temp`, `max_temp`, `target_temp_step`, `hvac_action` |
| `tv` | `media_player.*` med `device_class: tv` (slaget `musikk` med samme device_class godtas også) | `source`, `media_title`, `lysstyrke` (0–100, broen regner om fra TV-ens egen måler. Uten den vises ikke skyveren) |
| `lydbok` | `script.lydbok`, eller spilleren den bruker | `media_title`, `kapittel` eller `media_artist`, `igjen` (sekunder). `tilstand`: `playing` eller `paused`. Et skript står alltid `off`; da vises «Fortsett» |
| `maler` | `sensor.*` under, og `binary_sensor` med `device_class: battery` | `device_class`, `unit_of_measurement`, `gruppe` (device_id, valgfri: holder tallene fra samme boks sammen), `lades` (true for det som lades), `batteritype` (f.eks. «AAA», valgfri) |
| `bevegelse` | `binary_sensor.*` med `device_class: motion` eller `occupancy` | **Ingen.** Bare `on`/`off` og rommet. Ikke send `last_changed`: flisa skal ikke kunne brukes til historikk |
| `person` | `person.*` | **Ingen.** Broen må gjøre alt annet enn `home` om til `not_home` før det sendes. Sonenavn og koordinater skal aldri forlate serveren. Navnet: bare fornavn |

Målere som hører til støvsugeren, finnes ved navnet: `vacuum.X` har `sensor.X_<del>`. Er en av dem omdøpt, må broen gi den dette navnet i `id`.

## Flisene
| type | trenger |
|---|---|
| `hermann` | `stovsuger` + `_state`, `_error`, `_current_room`, `_cleaning_progress`, `_battery_level`, `_cleaning_history` (**med alle attributtene**: hver tur er et objekt med `timestamp` i sekunder, `cleaning_time` «41 min», `cleaned_area` «36 m²», `completed`) |
| `hermannstell` | `_low_water_warning`, `_dust_bag_status`, `_dirty_water_tank_status`, og `_main_brush_left`, `_side_brush_left`, `_filter_left`, `_mop_pad_left`, `_sensor_dirty_left`, `_detergent_left`, `_silver_ion_left`, `_tank_filter_left`, `_wheel_dirty_left`, `_dirty_water_channel_dirty_left`, `_onboard_dirty_water_tank_left`, `_washboard_cleaning_left`, `_deodorizer_left`, `_scale_inhibitor_left`. De som ikke finnes, utelates |
| `romstov` | `stovsuger` med rommene, `_current_room`, og `lager.romkart` |
| `hermannrekord` | `_cleaning_count`, `_total_cleaned_area` (m²), `_total_cleaning_time` (minutter), `_cleaning_history` |
| `inneluft` | `maler` med `device_class` `carbon_dioxide`, `pm25`, `volatile_organic_compounds_parts` (ppb), `humidity`, `temperature`, og radon (har ingen device_class: `id` må inneholde `radon`, Bq/m³) |
| `varme` | `varme`. Utetemperaturen: `maler` med `device_class: temperature` og «ute» i navnet, ellers kilden `vaer` |
| `husetpaa` | `lys`, `uttak`, `tv`, `musikk` |
| `plantelys` | `uttak` eller `lys` med «plant» eller «vekstlys» i navnet, og `hus.tidsplan` |
| `livihuset` | `bevegelse` med `rom` (uten rom brukes navnet), rommene fra støvsugeren, og `lager.romkart` |
| `batterier` | `maler` med `device_class: battery`. Telefoner, nettbrett, klokker, bil og støvsuger regnes som ladbare og er ikke med |
| `hjemmenaa` | `person`, `lys`, `stovsuger` |
| `husstrom` | `hus.strom`. Mangler den: `maler` med `device_class: power` (W eller kW), da vises bare «akkurat nå» |
| `tvlydbok` | `tv`, `lydbok` |

## Andre kilder
- `hus.strom`: `{ id, navn, idag, vanlig?, naa?, timer?, vanligeTimer? }[]`. kWh. `vanlig` er snittet av de siste 7 dagene **fram til samme klokkeslett**. `timer` er kWh per time så langt i dag, `vanligeTimer` 24 tall. Fra langtidsstatistikken i Home Assistant (`recorder/statistics_during_period`, `period: hour`) for energimålerne til varmepumpa og stua. Finnes bare en effektmåler (W), trengs en energimåler der først.
- `hus.tidsplan`: som i `Hjemmet`, med to felt til: `enhet` (entity_id den styrer) og `gjor` (`paa` eller `av`). Fra automatikkene i Home Assistant. Mangler den, viser plantelyset «På siden 07.00».
- `lager.romkart`: `{ rom: { "<navn med små bokstaver>": [x, y, b, h] } }` på et rutenett på 12 × 12. Felles for `romstov` og `livihuset`. Uten lager ligger kartet i valgene til flisa.
- Valgene med «hus.…» (`hus.stovsuger`, `hus.varme`, `hus.luft`, `hus.uttak`, `hus.lysOgUttak`, `hus.bevegelse`, `hus.person`, `hus.tv`, `hus.lydbok`) er ikke egne kilder: menyen får svarene fra `husMulige(kilde, hus)` i `hus-krok.ts`.

## Handlinger
Alle svarer `{ ok, feil? }`. Flisene viser endringen med en gang, og går tilbake hvis svaret er nei. Angre sender motsatt handling.

| handling | data | i Home Assistant |
|---|---|---|
| `hus.stovsuger` | `{ id, hva: 'start' \| 'pause' \| 'hjem' \| 'finn' }` | `vacuum.start`, `pause`, `return_to_base`, `locate` |
| | `{ id, hva: 'rom', rom: string[], romId: string[] }` | `dreame_vacuum.vacuum_clean_segment` med `segments` = `romId` som heltall. (`Hjemmet` sender `rom` som én tekst: godta begge) |
| | `{ id, hva: 'nullstill', del }` | `dreame_vacuum.vacuum_reset_consumable` med `consumable` = `del` (samme navn som i tillegget: `main_brush`, `side_brush`, `filter`, `sensor`, `mop_pad` osv.). Kan ikke gjøres om, så flisa venter 6 sekunder med Angre før den sender. Tjenesten er lest i kildekoden, ikke prøvd |
| `hus.varme` | `{ id, grader }` | `climate.set_temperature`. Sjekk mot `min_temp` og `max_temp` på serveren |
| | `{ id, paa, modus? }` | `climate.turn_on`/`turn_off`. Er `modus` med (Angre): `climate.set_hvac_mode` |
| `hus.flereLys` | `{ lys: { id, paa, styrke?, kelvin?, farge? }[] }` | `light.turn_on`/`turn_off`, `styrke` i prosent. Samme som `Hjemmet` |
| `hus.uttak` | `{ uttak: { id, paa }[] }` | `switch.turn_on`/`turn_off`. Flisa sender bare uttak han har valgt, og aldri fryser, kjøleskap, ruter, modem, nettverk, server, NAS eller alarm (`alltidPaa` i `hus-felles.tsx`, etter navnet). **Serveren bør stoppe de samme** |
| `hus.tv` | `{ id, paa }` eller `{ id, lysstyrke }` | `media_player.turn_on`/`turn_off`, og TV-ens `number` eller `select` for lysstyrke |
| `hus.lydbok` | `{ id, hva: 'fortsett' \| 'pause' \| 'neste' \| 'tilbake' }` | `script.lydbok` har i dag `trykk` (spill/pause), `neste` og `stopp`. `fortsett` og `pause` = `trykk`. «30 sekunder tilbake» finnes ikke der ennå |
| `handleliste.leggTil` | `{ tekst }` | som i Handleliste-flisa |
| `lager.sett` | `{ navn: 'romkart', verdi, grunn }` | som i de andre gruppene |

## Skjul når alt er i orden
«Hermann trenger stell» og «Batterier» har valget `tom`: `staa` (standard, viser «Alt i orden») eller `skjul`. Med `skjul` tegner flisa ingenting. Veggen kan spørre `husTom(type, hus, valg)` i `hus-krok.ts` og gi plassen til naboene. Uten det blir det et tomt felt.

## Grensene i Inneluft (kontrollert på nett 28.12.2026)
| måling | «i orden» | mye over | kilde |
|---|---|---|---|
| CO₂ | under 1000 ppm (kan endres bak blyanten) | over 1500 (vårt eget trinn) | Folkehelseinstituttet, [Anbefalte faglige normer for inneklima 2015](https://www.fhi.no/globalassets/dokumenterfiler/rapporter/2015/anbefalte-faglige-normer-for-inneklima-pdf.pdf) |
| Svevestøv PM2,5 | under 15 µg/m³ | over 30 (vårt eget trinn) | [Folkehelseinstituttet, svevestøv](https://fhi.no/nettpub/luftkvalitet/temakapitler/svevestov). Gjelder snitt per døgn, flisa viser målingen nå |
| Radon | under 100 Bq/m³ | over 200 | [DSA, StrålevernInfo 25:2009](https://dsa.no/publikasjoner/straleverninfo-25-2009-stralevernets-nye-anbefalinger-for-radon-i-norge/StralevernInfo_25-2009.pdf). Gjelder snitt per år, så send helst langtidssnittet |
| Gasser (VOC) | under 250 ppb | over 2000 | [Airthings](https://www.airthings.com/resources/voc-software-update). Produsentens grense, ingen norsk |
| Fukt | 20–60 % | over 70 | Folkehelseinstituttet 2015, avsnitt 3.10 |
| Varme | 19–26 ° | | [Bergen kommune](https://www.bergen.kommune.no/hvaskjer/tema/miljorettet-helseverns-temaside/helsevern-i-barnehage/inneklimamalinger-i-skoler-og-barnehager), som viser til samme rapport |

## Pakker
Ingen nye. Med Skia kunne luftstrømmene i Inneluft beveget seg; nå står de stille.
