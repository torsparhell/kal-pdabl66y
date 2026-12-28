# Prøveveggen til Hjemme i React Native (Tor 28.12.2026)
Vises på den indre skjermen: Innstillinger → «Veggskjerm» → «Indre skjerm» → «React Native (prøve)» (`hjem-ios/Hjem/ReactVegg.swift`).

- `skript/bygg.sh` lager biblioteket før hvert bygg av hjem-ios.
- **Motor:** det som ikke kan endres over nett (`package-lock.json`, `app.json`, `skript/`). Endres noe av dette, trengs en ny versjon av appen.
- **Hvor koden hentes fra:** vår egen server. Fila ligger i tabellen `public.hjem_rn_filer` (`sha`, `kode`), og appen henter den med funksjonen `public.hjem_rn_kode(sha)`: `<Supabase-adressen>/rest/v1/rpc/hjem_rn_kode?sha=<sha>&apikey=<publishable-nøkkelen>`. Den adressen skal stå i `kode` i raden under. Releasen på GitHub er bare en kopi.
- **Kode over nett:** en push til `hjem-rn/` pakker `App.tsx` og resten (`publiser/pakk.sh`, workflowen `hjem-rn-kode.yml`) og legger fila i releasen `hjem-rn-kode`. Sha og motor står i sammendraget.
- **Bytte koden i appen:** sett raden `hjem.prove.rn` i `hjem_innstillinger` til `{"v": {"kode": "<adressen til fila>", "sha": "<sha>", "motor": "<motor>", "bro": <bro>}}`. Appen bytter uten omstart. Starter koden ikke to ganger på rad, går den tilbake til den som fulgte med. Slettes raden, går appen også tilbake til koden som fulgte med.
- **Bro:** heltallet `RNKode.bro` i `hjem-ios/Hjem/ReactVegg.swift` (nå 3). Bare en rad med samme tall brukes; en rad uten `bro` regnes som 1 og virker bare i 0.5.1 og eldre. **Øk tallet i hver ny appversjon som har endringer i `hjem-rn/` eller i broen (`RNBro.swift`)**, ellers slår den gamle raden ut den nyere koden i appen. Når appen er oppdatert, begynner den alltid med koden som fulgte med.

- **Feil og bytte:** app_feil, sted `vegg.rn.henting` (nettfeil, feil sha), `vegg.rn.byttet` (ny kode er i bruk) og `vegg.rn.kode` (feil i koden).

## Meldinger mellom React Native og appen (bro 3)
Fra appen: `tilstand` (sendes på nytt når noe er endret) har `profil`, `naer` (oppsettet som vises), `aapen` (e-post og penger er synlige), `rediger`, `besok`, `profiler` (`[{id, navn, ikon, bunn, tekst}]`, farger som hex), `enhet` (`ipad`/`iphone`), `versjon` og `bro`. `trykk` har `id`, `x`, `y`, `b` og `h` i flisas mål. `nyFlis` har typen og størrelsen han valgte.

Til appen:
- `{"type":"topp","egen":true}` skjuler Swift-linja øverst og gir React Native hele flaten. `false`, ny kode eller en feil i koden setter den tilbake. Bruk `settTopp()` i `bro.ts`, og tegn egen meny bare når `egenTopp` i tilstanden er sann: appen sier fra når den tar menyen tilbake, så det aldri blir to.
- `profil` og `aapneProfil` (`id`), `aapneInnstillinger`, `besok` (`paa`), `rediger` (`paa`), `laas`, `laasOpp` (spør om fingeren), `oppsett` (`v`: `naer`/`borte`, bare i Rediger og bare Tor), `velgStorrelse` (`flis`: typen).
- `rammer`: hver ramme kan også ha `farger` (hex-liste, bakgrunnen på flisa når den er livlig) og `alfa` (0–1), og `vugg` (grader, vuggingen i Rediger). `runde` i samme melding: øk tallet, og åpningen spilles på de ekte flisene.
- `les` (`nr`, `tabell`: `hjem_liste`, `hjem_beskjed` eller `hjem_fullfort`, `valg`), `leggPaaListe` (`nr`, `liste`: `handle`/`huske`, `tekst`, `frist`), `aapneApp` (`nr`, `app`: `gjoreliste`, `almanakk`, `brev`, `jobb`, `budsjett`, `moter`, `regnskap`, `loft`).
- `hjem` (`nr`, `handling`: `ha-status` eller `ha-tjeneste`, `data`: `{domene, tjeneste, data}`): lys, støvsuger, bilvarme og musikk. Aldri låser, porter eller brytere. Bare `entity_id` fra samme domene slippes gjennom (og `volume_level` til `volume_set`); `area_id`, `device_id` og «all» avvises.
- `lyd` (`navn`: `ring`, `pling`, `ferdig`, `tikk`), `les_opp` (`tekst`), `lysstyrke` (`v`: 0,05–1, bare iPaden på veggen).
- Svar kommer som `{"type":"svar","nr":…,"svar":…}` eller med `feil`. `be()` i `bro.ts` venter på det. Fra appen kommer også `hold` (`id`).
- `lagre` for `hjem.prove.rn.innhold.<id>` kan ha `grunn`: innholdet endringen bygger på. Appen slår sammen med det den andre skjermen har skrevet, punkt for punkt (`RNBro.flett`), og sender `rad` tilbake når noe kom med.
- `tilstand` har også `apning` (valget i Innstillinger), og hver type i `typer` har `innstillinger` (om blyanten skal vises). `vegg` er id-en til veggen som vises (null: de gamle radene), `vegger` er alle (`[{id, navn, vist}]`). `velgVegg` (`id`) og `aapneVegger` virker bare på iPhone.
- Koden kan aldri åpne e-posten og pengene selv: det gjør bare fingeren eller en knyttet Bluetooth-enhet.

## Maksimer en flis (Tor prøver ut, 28.12.2026)
Raden `hjem.prove.rn.valg.stor` velger måten, og kan byttes over nett: `{"v": "knapp"}` (standard, øverst til høyre), `{"v": "tittel"}` (øverste 44 punkter) eller `{"v": "overalt"}` (krever 0.6.0 eller nyere, som sender «trykk»). Med «overalt» minimerer et trykk i den store flisa den igjen, når trykket ikke treffer en knapp eller avkrysning. «Minimer» øverst til høyre; går tilbake av seg selv etter 15 minutter.

## Data
Rader i `hjem_innstillinger`: `hjem.prove.rn.vegg.<vegg>.<Tor|Elisabeth>.<borte|naer>` er flisene på veggen med den id-en (iPaden i gangen er `gang`; id og navn står i radene `hjem.vegger.<id>`). De gamle radene uten vegg-id leses bare av 0.6.0 og eldre. Flisene er (`[{id,type,x,y,b,h}]`, rutenett 3 × 4), og `hjem.prove.rn.innhold.<id>` er innholdet i de nye flisene (`bro.ts`, typen `Innhold`). Formen er `{"v": …}`. Chatten kan lage lister og nedtellinger ved å skrive disse radene; skjermene oppdateres med en gang.
