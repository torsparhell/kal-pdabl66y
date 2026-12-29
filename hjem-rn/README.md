# Prøveveggen til Hjemme i React Native (Tor 28.12.2026)
Vises på den indre skjermen: Innstillinger → «Veggskjerm» → «Indre skjerm» → «React Native (prøve)» (`hjem-ios/Hjem/ReactVegg.swift`).

- `skript/bygg.sh` lager biblioteket før hvert bygg av hjem-ios.
- **Motor:** det som ikke kan endres over nett (pakkene med innebygd kode og versjonene deres, `app.json` og `skript/`, regnet ut av `publiser/motor.py`; en ren JavaScript-pakke kan sendes over nett). Endres noe av dette, trengs en ny versjon av appen.
- **Hvor koden hentes fra:** vår egen server. Fila ligger i tabellen `public.hjem_rn_filer` (`sha`, `kode`), og appen henter den med funksjonen `public.hjem_rn_kode(sha)`: `<Supabase-adressen>/rest/v1/rpc/hjem_rn_kode?sha=<sha>&apikey=<publishable-nøkkelen>`. Den adressen skal stå i `kode` i raden under. Releasen på GitHub er bare en kopi. **Gamle utgaver ryddes hver gang en ny legges ut (Tor 29.12.2026):** de tre nyeste beholdes, og alle som en rad i `hjem_innstillinger` nevner (gjeldende, forrige og det skjermene sist meldte). Tabellen har ingen angring.
- **Alt som bare er endret i `hjem-rn/`, sendes over nett (Tor 28.12.2026), aldri som et nytt bygg:** commit, så `python3 .github/scripts/send-rn.py --bestilt "<Tors ord>"`. Den kjører prøvene, pusher, og `hjem-rn-kode.yml` pakker koden, legger den i `hjem_rn_filer`, peker raden `hjem.prove.rn` på den og sier hvilke skjermer som har byttet. Tilbake til den forrige: `python3 .github/scripts/send-rn.py --tilbake`. `[ikke-ut]` i commit-meldingen: bare pakk.
- **Ingen filer i koden:** bilder, fonter og lyd som ligger i `hjem-rn/`, følger ikke med over nett. Pakkingen stopper. Bruk en https-adresse, eller ta dem med i et bygg.
- **Raden:** `{"v": {…, "utgaver": [{"bro", "sha", "motor", "kode", "forrige"}]}}`, én utgave for hver bro. Feltene øverst i `v` er til appene fra før bro 4. Starter koden ikke to ganger på rad, går appen tilbake til den som fulgte med. Slettes hele raden, går alle tilbake til den.
- **Bro:** heltallet `RNKode.bro` i `hjem-ios/Hjem/ReactVegg.swift` (nå 5). Bare en rad med samme tall brukes; en rad uten `bro` regnes som 1 og virker bare i 0.5.1 og eldre. **Øk tallet i hver ny appversjon som har endringer i `hjem-rn/` eller i broen (`RNBro.swift`)**, ellers slår den gamle raden ut den nyere koden i appen. Når appen er oppdatert, begynner den alltid med koden som fulgte med.

- **Feil og bytte:** app_feil, sted `vegg.rn.henting` (nettfeil, feil sha), `vegg.rn.byttet` (ny kode er i bruk) og `vegg.rn.kode` (feil i koden).

## Nye ønsker løses over nett når broen har det (bro 4)
Alle flisene skal tegnes her. `koble.ts` oversetter flisenes navn til det appen kan, og kan endres over nett. Mangler flisa en kilde eller handling, legg den der først.

**Kan endres uten nytt bygg:** utseende, fliser, menyer, innstillinger, «Legg til», rekkefølge, regler, nye kilder fra tabeller, databasefunksjoner og Edge-funksjoner (raden `hjem.tillatt`), alt i Home Assistant (raden `hus` i `hjem_server`), Spotify, kamera, opptak, kart, Lottie, Skia, Reanimated, nye helsemålinger, siden «Fliser til iPaden» og egne fliser som widget.

**Krever nytt bygg:** en ny pakke med innebygd kode, en ny tillatelse i iOS, en ny type widget eller låseskjerm, nye lyder uten nett, ny innlogging, bilens nøkkel, og appikonet.

**Rader på serveren**
- `hjem.tillatt`, nytt fra bro 5 (skrives bare med SQL): `laas` (`{"iphone": {"finger": false, "husk": true}, "ipad": {"finger": true, "husk": false}}`, det som mangler, er som her), `regler` (tallene i `HjemRegel`, `FingerTid.swift`, og standarden for `HjemValg`: `{"naerGlem": 12, "angreTid": 6}`), `sider` (flere sider på telefonen, som `telefon`).
- `hjem.tillatt` (`hjem_innstillinger`, koden her kan bare lese den): `kilder` (`{navn: {tabell, valg, hvert, kunTor, vern}}`, `vern`: `post`, `penger` eller `elisabeth`), `tabeller`, `skrivbare`, `rpc`, `funksjoner`, `elisabeth`, `apper`, `helse` (`{navn: {hk, slag, enhet, gang, dager}}`), `telefon` (`{side, navn, ikon}`: raden på den ytre skjermen).
- `hus` i `hjem_server` (bare Edge leser den): brytere, `aldri` (uttak som aldri kan styres), `bareLes`, `skjul`, `maalere`, `strom`, `tidsplan`, navn, bilder og bilen. Enhetsnavn skal aldri i repoet.
- `hjem.rn.valg.topp.<vegg>`: `{orden, skjult}` for toppmenyen.
- `hjem.rn.valg.lyder`: flere lyder over nett, `[{v, navn, adresse}]` (https). De vises i Innstillinger → Lyder.
- `taGjort {paa}`: React Native viser bobla for det som gjøres i Swift-fliser. Appen sender `gjort {id, hva, tekst, kan, stille}` og `gjortUt {id}`; Angre er `angreGjort {id}` (`SwiftGjort.swift`, `nylig.ts`).
- `hvem` i tilstanden: profilen til den som er tett ved skjermen. Åpner ingenting.
- `hjem.rn.valg.sendt.<vegg>`: `{id, tid, …}` fra en telefon. iPaden svarer med `hjem.rn.valg.mottatt.<vegg>`. Samme form fra iPhone og Android.
- `hjem.rn.valg.elisabeth`: `{fliser: {type: bool}, paa: [kilder], av: [kilder]}`. Bare Tors profil kan endre den, og den virker straks.

**Meldinger som er nye i bro 4** (`be()` i `bro.ts`): `abonner` (`kilder`; svar som `kilde`), `utfor` (`handling`, `data`; svar `{ok, feil?, angre?, frist?, ukjent?}`: `frist` er sekundene Angre virker, `ukjent` betyr at vi ikke vet om det gikk), `rest` (`metode`, `tabell`, `valg`, `kropp`, `som: "elisabeth"`), `funksjon` (`navn`, `data`, `tid`), `sett`, `tilgang`/`beOmTilgang`, `aapneSide`, `varsle`/`avlys`, `lytt`, `tale`, `bakgrunn`, `bevegelser`, `tast`, `oppdater`, `vaaken`. `kall` i tilstanden er handlingene appen kan nå: `useHar('navn')` eller `<Kan navn>` (`fliser/kan.tsx`) skjuler knapper uten noe bak seg. Send `oppe` når veggen eller telefonsiden er tegnet, og svar på `puls`; ellers tar appen tilbake menyen.
- Fra bro 5: `aapneLenke` (`adresse`, https, bare rett etter et trykk), `lukkArk`, `tast` med `alle: true` (andre taster kommer som `k<tallet>`), `varsle` med `knapper` (`[{id, tekst, framme}]`), `lyd: "stille"` og `data`. Fra appen, som `hendelse`: `laast`, `aapnet`, `varsel` (`id`, `knapp`, `data`) og `lenke` (`sted`, `sti`, `felt` fra `hjemme://sted/sti?felt=…`). **En lenke kan komme fra hvem som helst:** vis noe, men utfør aldri noe fra den uten et trykk. `laas` i tilstanden sier om låsen spør om fingeren.
- Pakker som er med i appen fra bro 5, men ikke brukt ennå: slider, datetimepicker, pager-view, masked-view, safe-area-context, screens, view-shot, expo-crypto, -localization, -web-browser, -auth-session, -image-manipulator, -speech og -keep-awake.
- `rammer` tar `id` (to fliser av samme slag) og `stor`.
- Startsteder: `side` (`vegg`, `fliser` …) og `lag: "bak"` i `App.tsx`.

**Personvern i koden her:** e-post, helse og alt fra Elisabeths egne apper skal aldri i `lager`, `lagreRad`, `funksjon`, logger eller til Claude. Åpne aldri bilen fra en regel, «Spol fram», en modus eller en scene: det skal alltid være et trykk han gjør nå (appen sjekker at en finger faktisk er på skjermen).

**Uhell:** aldri hold, kode, bekreftelse eller ekstra trykk for å hindre et uhell. Vis hva som skjedde, gi `angre` i svaret, og la det synes på flisa til det er rettet. `angretid.ts` styrer hvor lenge boblen står, og `nylig.ts` fører «Nylig gjort».

## Meldinger mellom React Native og appen (fra bro 3)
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
