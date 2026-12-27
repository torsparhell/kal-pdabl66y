# Arkivet: OCR på MacBooken (Tor 23.12.2026)

Leser bilder, skannede PDF-er og det Edge-funksjonen `arkiv-indekser` ikke klarer, så `arkiv.sok('…')` finner innholdet. Gratis: Apples Vision på MacBooken, ingen språkmodell.

**Slik går det av seg selv**
1. Hver natt (cron `arkiv-finn`): fillista på de to diskene sammenlignes med arkivet. Nye og endrede filer legges i kø, flyttede får ny sti, slettede fjernes fra søket.
2. Edge-funksjonen leser det den kan (Google-dokumenter, Office, gamle .doc/.xls/.ppt, PDF med tekst). Resten går til MacBooken (`dokument.mac = 'ko'`).
3. `.github/workflows/arkiv-ocr.yml` prøver hver time om kvelden og annenhver time om natten på MacBooken. Er den av, tas det når den er på igjen. Leser også på batteri så lenge det er over 20 % (Tor 25.12.2026); ellers, eller når nettet er borte, prøver den igjen etter 40 minutter. GitHubs plan er ofte mange timer forsinket, så den kan også gå på dagtid (én runde, lav prioritet). 20 minutter om gangen med lav prioritet; er det mer igjen, starter den en ny (ikke av seg selv på hverdager 07–17).
4. Står det stille i flere dager, melder `public.arkiv_vakt()` det i `feiljakt_funn` (aldri varsel på telefonen).

**Når noe feiler (25.12.2026):** forbigående feil hos Google eller på nettet prøves igjen neste natt, høyst åtte ganger (`arkiv.forbigaaende`). Faller nettet ut mens MacBooken leser en fil, teller det ikke som et forsøk på fila, men etter fem slike gis den opp. Alt som gis opp, går gjennom `arkiv.mac_gi_opp`, merkes «feilet» og står i `arkiv.les_paa_nytt`.

**Personvern:** filene går aldri til GitHubs maskiner, og loggen har bare antall. Workflowen har ingen nøkkel: Edge-funksjonen kontrollerer GitHubs OIDC-token (repo, main, denne workflowen, plan/manuelt, selvdrevet maskin) og gir bare én engangsbillett per fil – aldri navn eller Google-tokenet, og fil-ID-en bare når filene hentes rett fra Google. Midlertidige filer slettes alltid.

**Rett fra Google (Tor 27.12.2026: «Ja les resten av Disk»):** MacBooken henter filene selv, så de ikke går gjennom Supabase. Ingen nøkkel finnes noe sted: GitHubs bevis byttes hos Google mot en lesetilgang som varer høyst en time, for en egen robotkonto som bare er Leser på de to diskene. Google-siden er låst til dette repoet, `main`, `arkiv-ocr.yml`, plan/manuelt og selvdrevet maskin.
1. Tor kjører `oppsett-google.sh` i Google Cloud Shell, legger robotkontoen til som Leser på de to diskene og kopierer linja «ARKIV …» til chatten.
2. `select arkiv.direkte_sett('<linja>');`
3. Kontroll: slå på workflowen og kjør den med `prov_tilgang` = ja. Den prøver leseren og sier hvor mange av de to diskene den ser, og at den ikke ser andre. Leser ingenting fra køen. (Planen til workflowen er da også på, men stopper på trafikktaket til punkt 4 er gjort.)
4. `select arkiv.direkte_start();` (nekter uten bestått kontroll den siste uka), og kjør workflowen på vanlig måte. Er køen tom, slås den nattlige oppdateringen (`arkiv-finn`) på av seg selv. Av igjen: `select arkiv.direkte_stopp();` – da gjelder trafikktakene.
- Google må selv si at fila ligger på en av de to diskene, og størrelse og kontrollsum må stemme. Slipper Google oss ikke inn, stopper kjøringen med feil, fila legges tilbake, og `arkiv_vakt` melder det. Den gamle veien er stengt så lenge direkte er på.
- Store PDF-er leses i omganger på fire minutter. Sidene som er lest, ligger i `arkiv.mac_del` til fila er ferdig, så en ny kjøring fortsetter der (fila lastes ned på nytt).
- Prøver (oppdiktede filer, falsk Google): `DENO=<deno> bash arkiv-ocr/tester/kjor.sh`.

**Trafikktaket (når direkte er av):** alt som sendes til MacBooken teller på Supabase-kvoten (gratisplanen: 5 GB ut i måneden for alle appene; brukes den opp, kan alle appene bli stengt ute). Derfor høyst `trafikk_mb_dogn` og `trafikk_mb_30d` i `arkiv.oppsett`, små filer først, og bilder hentes nedskalert fra Google.

**Kvalitet per side** (`arkiv.side`): god · usikker · dårlig · ingen tekst · feilet, med grunn, metode (`vision`, `tekstlag`) og målingene.
- `select * from arkiv.kvalitet_tall();` antall per filtype og kvalitet
- `select * from arkiv.les_paa_nytt;` sidene som bør leses på nytt · `arkiv.kvalitet_dokument` per dokument
- `arkiv.side_bytt(dokument, side, metode, kvalitet, biter)` legger inn en ny lesing av én side, bare når den er bedre enn den gamle
- Grensene står i `arkiv.kvalitet(…)`. Endrer du dem: `select arkiv.kvalitet_beregn();` regner alt om uten å lese filene på nytt.

**Endrer du `les.swift`:** push til en gren `arkiv-ocr-prove/<navn>` – da bygges den og selvtesten kjøres på MacBooken med oppdiktede sider (ikke når workflowen er slått av). `prov_tilgang` kjører den samme selvtesten.
