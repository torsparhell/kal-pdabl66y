# Design – Almanakk

> Les først `design/IOS-DESIGNREGLER.md` (felles for alle iOS-appene) og designreglene i `CLAUDE.md`. Denne fila har beslutninger bare for denne appen. Endre ikke noe som står her uten at Tor har bedt om det. Før endringer i `design/ENDRINGSLOGG.md`.

**Farge:** blå (`#2173F2`), årstallet i rødt.

## GJELDER NÅ (sammendrag – les dette først)
Skrevet 18.12.2026 ut fra seksjonene, ikke koden. Er sammendrag og seksjon uenige, gjelder den NYESTE seksjonen og koden – rett da sammendraget. Ny beslutning: ny seksjon nederst OG oppdater punktet her. Parentesen er seksjonen med detaljene; les den før du endrer den delen.
Dekker til og med: «Samme dag», møterom og andres jobbkalendere, og Liste og widgeter på Mac
- **Innlogging:** passkey/kode, se nederst.
- **Utgaver:** iPhone, Mac (`almanakk-mac/`) og Apple Watch. Kalendermodulen er delt med Brev (`felles/Kalender/`) – endringer der gjelder også Brevs kalender. Blå, årstallet i rødt. (Vedtatt, Mac)
- **Søylen (iPhone):** søk øverst. Nederst: Kalendere, hurtigknappene for kalendersett, Bursdager (gave) og «+». Kalendere og «+» står alltid; blir det trangt, flyttes hurtigknappene og Bursdager til «…» først. Innstillinger bak tannhjul øverst i søylen, som i de andre appene – ikke lenger i Kalendere-arket (Tor 20.12.2026). «I dag» flyter når den ikke synes, eller i søylen (valg). Liste/Måned-knappen øverst bare når bryteren i Innstillinger er på. (Vedtatt, Designvalg fra feiljakten, Bursdager-knappen, Ukeliste bak bryter)
- **Hurtigknapper for sett:** ikon Tor velger, omriss når settet ikke vises og fylt når det vises; trykk igjen går tilbake til alle. Aldri dobbelttrykk eller langt trykk på Kalendere-knappen – Tor valgte det bort. (Vedtatt)
- **Måneden:** ukenummer som tall, ukedager som én bokstav (M T O T F L S), aldri «CW». Månedsnavnet ca. 22 pt. Heldags, flerdags og hendelser over midnatt er ett bånd med navnet én gang; resten er prikk + tekst. Nattevakter i «Tor jobbkalender» er et bånd én dag bredt, midtstilt over datoskiftet (iPhone: litt før), også ved start 00–04. Går under søylen (bryter). (Vedtatt, Helt ut, Vakter 23.12)
- **Trykk på en dag (ytre skjerm):** hele dagsruta åpner dagen, også hendelseslinjene; har dagen bare én hendelse, åpnes hendelseskortet direkte. Bånd åpner hendelsen. Trykkmarkering og valg-haptikk. Indre skjerm: måneden til venstre og dagen til høyre, delt ved bretten. (Vedtatt, «Samme dag»)
- **Hendelseskortet:** hendelsen står alltid øverst. Er du invitert: «Invitert av …» og Ja / Kanskje / Nei rett under tittel og tid. Så sted (med knappen «Kart»), kalender, deltakere, vedlegg som bobler med «Møtenotater» og «Legg ved» rett i kortet (skisse B 21.12.2026), den opprinnelige e-posten og én rad per lenke i notatet. Fire like knapper: Rediger, Dupliser, Del, Slett. Slett virker med en gang med angre-boble; valgboks bare for serier og møter med andre, og knappene sier hele handlingen («Slett hele serien og send avlysning»). Feil vises som banner øverst med tjeneste, feilkode, «Prøv igjen» og ×, aldri popup. Dagens andre hendelser samlet under, med overskriften «Samme dag», uten dato og varighet – aldri over, og aldri fra andre dager. Ingen tilbakeknapp og ingen «…»-meny når kortet er et ark. Trykk på et felt endrer det. «+ Ny hendelse» nederst i søylen. (Vedtatt – punktet «ny rekkefølge» 12.12 går foran de eldre, «Samme dag»)
- **Endre tid:** tidsraden er en knapp med blyant som åpner det lille arket «Endre tid». Gjester får aldri noe uten at Tor velger det. Bare iPhone. (Vedtatt)
- **Skjemaet for ny hendelse:** alt skal synes over tastaturet på den ytre skjermen. Tittel, Sted og tidsraden i samme kort; tittelen tolkes mens du skriver (bare nye hendelser). Kalendervalget er én linje: Privat, Jobb, Kasserer og «Andre ›». Rediger åpner skjemaet øverst uten å rulle. Åpnes direkte, uten pause mellom ark. (Vedtatt)
- **Book møterom:** når Kasserer er valgt, står den blå knappen «Book Møterom» under kalendervalget med ledig/opptatt under. Rom-kalendere vises ellers ikke i skjemaet. (Vedtatt)
- **Dupliser:** ark med stor månedskalender og flervalg av dager, samme klokkeslett. Ingen snarveiknapper («i morgen», «om en uke»). (Vedtatt)
- **Del** sender en .ics-fil, og Almanakk kan åpne .ics-filer i det vanlige skjemaet for ny hendelse. Deltakere og varsler tas aldri med. (Vedtatt, Designvalg fra feiljakten)
- **Kalendere og sett:** trykk på et sett velger det og lukker arket, «Endre» på raden åpner det. «Standardkalender» står bare her. Sletting av sett og fjerning av konto spør først. (Vedtatt)
- **Finn et tidspunkt:** en spørreundersøkelse, aldri kalt «møteinnkalling». Inngangen er raden øverst i Kalendere-arket; ingen blir invitert før Tor velger et tidspunkt. iPhone har Avlys og Slett (rader nederst i detaljen, valgboks uten tittel), svarfrist og «Finn ledige tider» i steget Når (fra 20.12.2026). «E-post» til de inviterte (se E-post). Hvem som svarte hva står i «Svar · N av M» (iPhone) og tabellen (Mac). Åpen lenke, men nye adresser får ikke invitasjonen før Tor trykker «Legg til» under «Ny på lenken» (skisse B 21.12.2026). Samme navn på Mac. (Vedtatt, Mac, Hvem, E-post)
- **Vakter endret i TPO:** oransje bånd/linje med ⚠ i måneden (iPhone og Mac), ⚠ med antall øverst i søylen (Mac: verktøylinja) som åpner den første. Kortet åpner i full høyde; det oransje kortet viser Før, Nå og det nye dagsverkets strekning og tog, med Godta og Avvis. Avvis lager gjøremålet «Mail Tjenestekontoret og avvis vaktene». Godta/Avvis fra Jobb gjøres av Almanakk. Vaktbånd i mørk modus er lysere med tynn kant; bånd har høyere trykkflate og lyser opp når de trykkes. (Vakter endret i TPO)
- **Ny info fra e-post:** oransje kort: «Se endringer», «Åpne e-posten», «Sett». Ingenting endres av seg selv, og påminnelser røres aldri. (Ny info fra e-post)
- **Andres jobbkalendere** (oslo.lokmann.no utenom kasserer og møterom): kalendernavnet i grått under tittelen, og kortet har ikke Rediger, Dupliser, Del eller Slett. Møterombookinger har stiplet strek og dør-symbol. («Samme dag»)
- **Forslag fra Gjøreliste (22.12.2026):** oransje med stiplet kant, bare i minnet; trykk åpner gjøremålet. (Forslag fra Gjøreliste)
- **Mac:** sidemeny, kalenderen i midten, panel til høyre, verktøylinje med ‹ I dag › og Dag/Uke/Måned/Liste. Liste: dagene nedover; åpner der han var sist. Innstillinger og sett synkes med iPhone. (Mac, Liste på Mac)
- **Apple Watch:** én ukesrad og tre dagskolonner, bare visning; vaktkortet fra Jobb er en tidslinje med TPO-tidene; Smart Stack viser bare neste hendelse. Mange detaljer – les seksjonen før du endrer klokka. (Apple Watch)
- **Widgeten:** trykk på et møte åpner hendelseskortet direkte. Også på Mac. (Vedtatt, Widgeter på Mac)
- **Nøkkelring:** Almanakks egen gruppe står først, før den delte. (Innloggingen i Almanakks egen nøkkelring)

## Vedtatt (Tor 30.11.2026)
- **«+» (ny hendelse) nederst i søylen**, der tommelen hviler. Søk øverst.
- «I dag» (kalendersymbol fra 12.12.2026), Kalendere og visning nederst i søylen sammen med «+». Kalendere og «+» står alltid i søylen (12.12.2026).
- Ukenummer som tall, norske ukedager som én bokstav (M T O T F L S). Aldri «CW».
- Månedsnavnet lavere (ca. 22 pt), ikke 34 pt.
- Innstillinger bak tannhjul øverst i søylen, som i de andre appene – ikke lenger i Kalendere-arket (Tor 20.12.2026).
- Indre skjerm: måned på venstre halvdel og dagen på høyre, delt ved bretten.
- Trykk på dag gir trykkmarkering og valg-haptikk. Ny hendelse åpnes direkte, uten fast pause mellom ark.
- Kalendermodulen er delt med Brev; endringer der gjøres i begge (helst som felles pakke).

- **Bånd** (Tor 1.12.2026): heldags, flerdags og hendelser med klokkeslett som går over midnatt (nattevakter) vises som ett bånd med navnet én gang. Hendelser innen én dag er prikk + tekst.
- **Nattevakter i Jobb-kalenderen** (Tor 8.12.2026): i månedsvisningen er båndet én dag bredt og midtstilt på midten av vakta, så det ligger over datoskiftet (halvveis inn i kvelden den starter og halvveis inn i morgenen den slutter). To netter på rad får plass på samme linje. Gjelder bare hendelser med klokkeslett i kalenderen «Tor jobbkalender» som går over midnatt og varer under 20 t (`felles/Kalender/Nattbaand.swift`). Alle andre bånd dekker hele dager som før. Hendelser med prikk tar første ledige linje under båndene i sin dag. iPhone og Mac.
- **Hendelseskortet** (Tor 2.12.2026, skisse B): forrige hendelse øverst og neste nederst som dempede rader med klokkeslett og kalenderfarge (som i dagsbolken), hendelsen uthevet i midten, og under den fire like knapper med ikon og tekst: Rediger, Dupliser, Del, Slett (rød, med bekreftelse). Ingen tilbakeknapp og ingen «…»-meny når kortet er et ark – sveip ned eller trykk på kalenderen. Trykk på et felt endrer det.
- **Alle hendelsene den dagen i hendelseskortet** (Tor 10.12.2026): over og under hendelsen står alle de andre hendelsene samme dag (heldags først, så etter klokkeslett), ikke bare forrige og neste. Bare samme dag – aldri hendelser fra dagen før eller etter (Tor 10.12.2026).
- **Hendelseskortet, ny rekkefølge** (12.12.2026, Tor: kjør på, kan angres – går foran de to punktene over der de er uenige): hendelsen står alltid øverst. Er du invitert, kommer «Invitert av ‹arrangør›» og Ja / Kanskje / Nei rett under tittel og tid, deretter «Bli med …», sted, kalender, deltakere og e-posten. Dagens andre hendelser står samlet under kortet og knappene (overskrift «Samme dag»), aldri over. Mac: samme rekkefølge, forrige/neste-knappene nederst.
- **Endre tid** (12.12.2026, Tor: kjør på, kan angres): tidsraden på kortet er en knapp med blyant som åpner det lille arket «Endre tid»: Starter, Slutter, hurtigvalgene «30 min senere», «1 t senere», «Dagen etter» og hovedknappen «Lagre ny tid». Arket er redigeringsskjemaet i en liten utgave (`EventEditorView(bareTid:)`), så serie-spørsmålet og «Sende til deltakerne?» er de samme – gjester får aldri noe uten at Tor velger det. Bare iPhone (på Mac drar du hendelsen).
- **Kalendere og sett** (12.12.2026, Tor: kjør på, kan angres): trykk på et sett velger det og lukker arket; knappen «Endre» på raden åpner settet. «Vis alle» vises bare når et sett er valgt og mangler kalendere. «Standardkalender» står bare i «Kalendere og sett» (ikke i Innstillinger). Sletting av et kalendersett spør først («Slett kalendersettet «…»»), på iPhone og Mac. Google-kontoene i Innstillinger har knappen «Fjern», som spør med «Fjern kontoen fra denne iPhonen». Slår du av en kalender under «Alle kalendere», heter settet «Mitt kalendersett» på både iPhone og Mac.
- **Kart, vedlegg og lenker på hendelseskortet** (Skisse 3 valgt av Tor 12.12.2026): iPhone-kortet får det Mac-kortet alt har. Stedsraden har en liten knapp «Kart» til høyre som åpner stedet i Kart; trykk på selve teksten endrer stedet som før (ingen knapp når «stedet» er en nettadresse). Under deltakerne står «Vedlegg» med én boble per vedlegg (binders + navn, hele navnet); trykk åpner fila eller lenken. Vises bare når hendelsen har vedlegg. Under notatet står én trykkbar rad per lenke i notatet (lenkesymbol + domene + starten av stien, høyst seks); trykk på selve notatet endrer det som før. Samme kort i Brevs kalender.
- **Kalenderfiler (.ics)** (Skisse 11 valgt av Tor 12.12.2026): Almanakk kan åpne en .ics-fil fra Filer, Mail og Finder («Åpne i Almanakk»/«Åpne med»). Den første hendelsen i fila åpnes i det vanlige skjemaet for ny hendelse, ferdig utfylt med tittel, tid, sted og notat – ikke en egen side. «Legg til» lagrer i kalenderen du velger; «Avbryt» forkaster. Deltakere og varsler i fila tas ikke med: ingen invitasjon sendes, og Varsel står på «Ingen». iPhone og Mac (`almanakk-ios/Almanakk/Services/Kalenderfil.swift`). Ikke bygget: slipp av fil på kalenderen på Mac. («Del» sender .ics-fil fra 12.12.2026, se nederst.)
- **Finn et tidspunkt på iPhone** (Skisse 13 valgt av Tor 12.12.2026: «gjør det tydelig at dette er en doodle og ikke en vanlig møteinnkalling»): møteforslagene fra Mac finnes nå på iPhone. Inngangen er raden «Finn et tidspunkt» øverst i Kalendere-arket (undertekst «Spørreundersøkelse om når det passer – ikke en møteinnkalling», antall åpne til høyre; mangler innloggingen for synk, står «Logg inn for synk» der i stedet). Lista viser tittel og «3 har svart»; «Ny» nederst i søylen. Detaljen har forklaringen «Dette er en spørreundersøkelse. Ingen blir invitert før du velger et tidspunkt.» øverst, «Del lenke» og «Kopier», og tidene som rader med «4 ja · 1 kanskje» og knappen «Velg». «Velg» gir en valgboks uten tittel: «Lag møtet og send invitasjon til N», «Lag møtet uten å sende», Avbryt. Ny undersøkelse i tre steg: Hva (tittel, sted, varighet), Når (dag og klokkeslett legges i en liste), Hvem (adresser Tor skriver inn, kalender, «Hold av tidene»). Ordene er «spørreundersøkelse» og «Finn et tidspunkt», aldri «møteinnkalling». Ikke på iPhone ennå: Avlys og Slett, svarfrist, hvem som svarte hva, og «Finn ledige tider». Koden: `almanakk-ios/Almanakk/Views/MoteforslagView.swift` (tjenesten er den samme som på Mac).
- **Den opprinnelige e-posten** (Tor 10.12.2026, skisse B): kommer hendelsen fra en e-post (videresendt avtale i notatet eller invitasjon fra en annen arrangør), finner Almanakk e-posten i Gmail på kontoen som eier kalenderen og viser den i hovedkortet: avsender, tid, til, teksten (8 linjer, trykk for hele), vedlegg som bobler og knappen «Åpne i Brev». Notatet skjules når det bare er en kopi av e-posten. Mangler Gmail-tilgang: knappen «Gi Almanakk tilgang til e-posten for …». iPhone og Mac; samme kort i Brevs kalender (der heter knappen «Åpne e-posten»). Koden: `felles/Kalender/OpprinneligEpost.swift`.
- **Dupliser** (Tor 2.12.2026): ark med stor månedskalender, store piler for å bla måneder, prikker for hendelsene du har, flervalg av dager. Samme klokkeslett som originalen. Ingen snarveiknapper («i morgen», «om en uke»).

- **Hurtigknapper for kalendersett** (Tor 6.12.2026): et sett kan få en egen knapp i søylen, rett under Kalendere-knappen, med et ikon Tor velger i settets redigering («Knapp i søylen»). Ikonet er omrisset når settet ikke vises og fylt når det vises. Trykk viser settet; trykk igjen går tilbake til alle kalendere. Jobb = tog, Privat (settet heter «Hverdag») = person. På Mac ligger de samme knappene i verktøylinja. **Ikke dobbelttrykk** på Kalendere-knappen (gir forsinkelse på vanlig trykk) – Tor valgte bort både dobbelttrykk og langt trykk.
- **Skjemaet for ny hendelse** (Tor 7.12.2026, skisse A1 – alt skal synes over tastaturet på den ytre skjermen): Tittel, Sted og en tidsrad i samme kort: dato til venstre, start – slutt til høyre (heldags/flerdags: Starter og Slutter med dato). «Hele dagen» står lenger ned. Tittelen tolkes mens du skriver (`TittelTolkning` i `Hurtigtolk.swift`): «Middag med Christian fre 19 på Lorry /jobb» fyller ut tid, sted og kalender, og ordene tas ut av tittelen når du trykker Legg til. Gjelder bare nye hendelser. Kalendervalget er **én linje**: Privat ✓, Jobb, Kasserer (Tor 10.12.2026) og «Andre ›» (trening osv. først). Rediger fra hendelseskortet åpner skjemaet øverst uten å rulle (Tor 10.12.2026); bare tittel og sted får markøren. På Mac: samme tolkning; kalendervalget er der allerede segmentert hurtigvalg + meny.
- **Book møterom** (Tor 11.12.2026, skisse B): når Kasserer er valgt i skjemaet, står det alltid en blå knapp «Book Møterom» under kalendervalget, med «Møterom er ledig 17:00–19:00» (eller oransje «opptatt …») under. Trykk legger rommet inn som gjest og fyller Sted hvis det er tomt; da står «✓ Møterom booket» og «Fjern booking». Flere rom: «Velg et annet rom»/«Bytt rom». Husker sist brukte rom. Under: «Sendes fra kasserer-adressen». Rom-kalendere (navn med «møterom») vises ellers ikke i skjemaet. iPhone, Mac og Brevs kalender (`felles/Kalender/Moterom.swift`).
- **Widgeten** (Tor 7.12.2026): trykk på et møte åpner hendelseskortet direkte (almanakk://event?id=…&dato=…). Den lille widgeten kan ikke ha lenker per rad, så den åpner første hendelse som vises.

## Mac (Tor 2.12.2026)
- Egen Mac-utgave i `almanakk-mac/` med samme bundle-ID. Samme regler for bånd, farger og ukenummer som på iPhone.
- Mac-oppsett som Fantastical/Kalender: sidemeny (minikalender, sett, kalendere), kalenderen i midten, panel til høyre, verktøylinje med ‹ I dag › og Dag/Uke/Måned.
- Innstillinger og kalendersett synkes mellom iPhone og Mac via Supabase (`almanakk_oppsett`). På iPhone: Innstillinger → Synk med Mac.
- Møteforslag (Tor 2.12.2026): som Doodle, med svarside på GitHub Pages (`almanakk/forslag/`), «Holdt av»-hendelser og «Velg» som lager møtet. Mac først; iPhone kommer.
- Vedlegg og møtenotater (Tor 2.12.2026): som i Google Kalender (Google-dokument i Disk, lagt ved hendelsen).

## Apple Watch (Tor 5.12.2026)
- Klokke-appen ser ut som månedsvisningen i appen, men med **én ukesrad og tre dagskolonner**: ukenummer (blått i denne uka), ukedag som én bokstav, dagens dato i blå kapsel, den 1. i grå kapsel med månedsnavn, bånd for heldags/flerdags/nattevakter og navnet i kalenderfargen (uten prikk, Tor 7.12.2026) for resten. Måneden øverst med årstallet i rødt; trykk går til i dag.
- Kronen og sveip sidelengs blar tre dager om gangen. Trykk på en dag åpner dagslista, trykk på en hendelse viser den (bare visning – endringer gjøres på iPhonen).
- **Tider og trykk (Tor 7.12.2026):** to valg i Almanakk → Innstillinger → Apple Watch. **A (standard):** starttid på egen linje over navnet og sluttid høyrestilt på egen linje under. **B:** start til venstre og slutt til høyre på én linje over navnet, hele timer uten «:00». Navnet står i kalenderfargen, uten prikk. Bånd viser starttid foran navnet og sluttid til høyre. Månedsnavnet står i topplinja ved klokka (ikke egen linje), så kalenderen får mer høyde. Har en dag mer enn det er plass til, ruller du opp og ned med fingeren (kronen blar fortsatt dager). Trykk på en hendelse eller et bånd åpner hendelsen direkte; trykk på datoen eller tomrommet åpner dagen.
- **Vakter fra Jobb (Tor 7.12.2026):** vaktkortet er en tidslinje (skisse B): bare TPO-tidene (ikke kalendertidene), oppgavene med klokkeslett («Pass 222 → LLS», «Kjør 5732 → ALB»), pass dempet og kjøring uthevet, «Slutt» til slutt. Ikke dagsverknummer, varighet, kode for startsted eller gangtid. Er vakta i dag: neste oppgave har blå tid og «Neste: … om …» under. Tidene per oppgave kommer fra Jobb 0.3.3+ (TPO-oppgavene); eldre Jobb gir oppgavene uten tid. Er vakta endret i TPO og ikke merket «Sett» i Jobb: oransje trekant på forsiden og i dagslista, og en oransje boks «Endret i TPO – ikke kvittert i Jobb» øverst i hendelsen. Detaljene lagres også i notatene til hendelsen i Google (mellom «––– Fra Jobb –––» og «––– slutt Jobb –––»), så de synes på Mac og i Google Kalender.
- **Kalendersett** fra knappen øverst til høyre: «Som på iPhonen», «Alle kalendere» eller et sett. Knappen er grå (ikke knallblå) med samme ikon som på iPhonen; er et sett med hurtigknapp-ikon valgt (tog, person), vises det ikonet fylt.
- **Smart Stack** (widgeten) viser **bare neste hendelse**, i settet som er valgt på klokka.
- Klokka henter ikke fra Google selv. iPhonen sender kalenderen (en uke tilbake, to måneder fram) gratis via WatchConnectivity når den oppdateres.

## Ny info fra e-post (Tor 7.12.2026)
- Har Brev funnet nye detaljer om en hendelse i en e-post (sted, tid, program), står et oransje kort i hendelseskortet: «Ny info i e-post fra …» med «Se endringer» og «Åpne e-posten». «Se endringer» viser det samme kortet som i Brev (skisse A) med Oppdater / Ikke nå. Ingenting endres av seg selv, og påminnelser røres aldri.
- iPhone: under hovedkortet. Mac: under tittel og tid. Samme kort i Brevs kalender.

## Designvalg fra feiljakten (Tor 12.12.2026, «Ja, gjør dette» på tegnet skisse)
- **Søylen:** «I dag»-knappen er SF-symbolet `calendar` (tittel «I dag» i «…»), ikke teksten. «Kalendere» og «+» har høy `visibilityPriority` og står alltid i søylen; blir det trangt, er det hurtigknappene for kalendersett som flyttes til «…» først. Rekkefølgen er som før: søk øverst; I dag, Kalendere, hurtigknappene og «+» nederst. Bare iPhone (Mac har ‹ I dag › i verktøylinja som før).
- **Del sender en kalenderfil:** «Del» på hendelseskortet, i langt trykk på en hendelse i måneden og i Mac-panelet sender fila «‹Tittel›.ics» (VEVENT med tittel, start, slutt, sted og notat; heldags som datoer). Mottakeren trykker på fila for å legge hendelsen i sin kalender. Deltakere og varsler tas ikke med. Samme i Brevs kalender (`felles/Kalender/KalenderfilDeling.swift`).

## Innloggingen i Almanakks egen nøkkelring (Tor 13.12.2026, Ja i Skisser til valg, 2026-12-07-gj-b03-07)
- `Almanakk.entitlements` har Almanakks egen gruppe `58JTXHRBED.no.sparhell.almanakk` først i `keychain-access-groups`, før den delte `…almanakk.shared` (som designreglene punkt 7). Nye innlogginger og passord lagres da i Almanakks egen gruppe; bare det widgeten, klokka og Jobb skal lese, skrives med den delte gruppen uttrykkelig.
- Ingen synlig endring og ingen ny innlogging: oppslag uten gruppe søker i alle gruppene appen har, så gamle oppføringer i den delte gruppen finnes som før.
- Ikke endret: widgetens og Jobbs rettigheter, Mac (har ingen `keychain-access-groups`).


## Bursdager-knappen (Tor 14.12.2026: «Jeg må ha knapp i Almanakk for å vise bursdagene igjen»)
- Gave-knapp «Bursdager» i søylen rett etter hurtigknappene for sett (Mac: i verktøylinja ved dem). Omriss = bursdagene skjult, fylt = vises. Trykk slår «Skjul bursdager» av/på (samme innstilling, synkes iPhone/Mac). Samme lave prioritet som hurtigknappene, så Kalendere og «+» står alltid.

## «Samme dag», møterom og andres jobbkalendere (Tor 15.12.2026, skisse A1)
- Radene under «Samme dag» har ingen dato eller varighet (datoen står i kortet øverst).
- Møterombookinger: stiplet strek i kalenderfargen, dør i en farget rute foran tittelen og romnavnet under i samme farge.
- Andres jobbkalendere (kalendere på oslo.lokmann.no som ikke er kasserer eller møterom, f.eks. nestleder@, leder.vy@): kalendernavnet i grått under tittelen, og hendelseskortet har ingen Rediger/Dupliser/Del/Slett. Elisabeths og Tors egne kalendere er ikke jobbkalendere. iPhone, Mac og Brevs kalender.
- **«+» på hendelseskortet** (Tor 15.12.2026): nederst i søylen står «+ Ny hendelse», som åpner det vanlige skjemaet for ny hendelse på samme dag. Mac: knappen «Ny hendelse» mellom forrige/neste i panelet.
- **Dag med bare én hendelse** (Tor 15.12.2026): trykk på dagen i måneden åpner hendelseskortet direkte, ikke dagsvisningen. Gjelder den ytre skjermen (på den indre står dagen alltid til høyre).
- **Trykk hvor som helst i dagsruta** (Tor 15.12.2026): på den ytre skjermen åpner også trykk på en hendelseslinje dagen (eller kortet når dagen har én hendelse) – linjene dekket hele ruta, så det var nesten umulig å treffe dagen. Bånd (heldags, flerdags, nattevakter) åpner fortsatt hendelsen. «Åpne» i menyen ved langt trykk åpner alltid selve hendelsen. Indre skjerm: som før.

## Designgjennomgang 20.12.2026 (iPhone og Mac)
- Feil fra Google Kalender o.l. vises som banner øverst (`felles/Kalender/Feilbanner.swift`): tjeneste, feilkode, «Prøv igjen» (sender den avviste endringen på nytt, ellers hentes kalenderen på nytt) og ×. Lagres i `app_feil`. Ingen popup.
- Slett: enkelthendelse uten andre deltakere slettes med en gang med boblen «Hendelsen er slettet · Angre» (Google får slettingen etter ca. 6 s). Serie og møte med andre: valgboks uten tittel med hele handlingen på knappene. Gjelder også Mac og Brevs kalender.
- Finn et tidspunkt (iPhone): svarfristen står i detaljen; radene «Avlys» og «Slett» nederst gir valgboks uten tittel («Avlys og fjern «Holdt av»-tidene», «Slett undersøkelsen og alle svarene»); «Finn ledige tider» i steget Når legger til opptil seks ledige tider (hverdager kl. 8–16, to uker fram), samme utregning som Mac.
## Langt trykk på hendelsesrader og reisetid (Tor sa ja 20.12.2026)
Gjelder også Brevs kalender (felles/KalenderSkjermer).
- Langt trykk på en rad i dagslista (arket og panelet på den indre skjermen) og i søket: Åpne, Rediger, Dupliser, Del, så skillelinje og Slett. Slett spør som i kortet. Andres jobbkalendere: bare Åpne. Måneden har sin meny fra før (Åpne, Del, Flytt til i morgen).
- Hendelseskortet: rett under stedet en rad med bil-symbol: «Reisetid ca. 25 min» og under i grått «Dra kl. 13:35», og knappen «Varsle» (bjelle) til høyre. Trykk legger et varsel på telefonen 5 minutter før du må dra (fylt bjelle, «Varsles»); trykk igjen fjerner det. Bare kommende hendelser de neste to døgnene med et ekte sted, ikke videomøter og heldagshendelser. Reisetid med bil fra der telefonen er.
## FORSLAG: Uke- og listevisning (grenen forslag/almanakk-ukeliste, 20.12.2026 – ikke vedtatt)
Laget som kode uten skisse fordi Tor ba om det 20.12.2026; Tor velger om det slås sammen.
- Ny knapp øverst i søylen under Søk: «Liste» (list.bullet.below.rectangle) / «Måned» (calendar). Valget huskes.
- Listevisning (bare ytre skjerm; indre skjerm beholder måned + dag): ukestripe øverst (måned og ukenummer, sju dager med én bokstav, prikker i kalenderfarge, valgt dag i blå sirkel). Sveip sidelengs bytter uke, trykk på en dag ruller lista dit.
- Under: alle dagene som én liste med dagsoverskrift som blir stående øverst, vær fra Yr, og samme rader som dagslista. Tom dag viser «Ingen hendelser»; trykk lager ny hendelse den dagen. «I dag» i søylen ruller til i dag.

## Ukeliste bak bryter (Tor 20.12.2026)
- Listevisning med ukestripe på den ytre skjermen finnes, men er skjult: knappen Liste/Måned øverst i søylen vises bare når «Liste-knapp i søylen» er slått på i Innstillinger → Månedsvisning (av som standard). Slås bryteren av, går appen tilbake til måneden. Indre skjerm: alltid måned + dag.
- Langt trykk på rader og reisetid i hendelseskortet er vedtatt (se seksjonen over).

## Innstillinger bak tannhjul (Tor 20.12.2026, skisse 1 i «Gjennomgangen 20. desember»)
- Tannhjulet øverst i søylen åpner Innstillinger, likt med de andre appene. Kalendere-arket viser bare kalenderne og settene. Erstatter beslutningen fra 3.12. Brevs kalender har fortsatt tannhjulet i arket.
## Vakter endret i TPO (Tor valgte skissene 20.12.2026)
- Måneden: vakt i jobbkalenderen med «TPO-forslag» i notatet tegnes oransje med ⚠ (bånd med oransje kant, eller ⚠ i stedet for prikken). Andre bånd i mørk modus: sterkere farge (0,42) og tynn kant. Båndet er en knapp med 4 pt ekstra trykkflate over og under, blir lysere mens fingeren ligger på det, og gir valg-haptikk.
- Søylen: ⚠ med antallet øverst (bare når det finnes endringer); trykk åpner den tidligste i hendelseskortet. Mac: knappen «N vakter endret i TPO» i verktøylinja.
- Hendelseskortet åpner i full høyde (stor) når vakta har en endring. Under «Nå» står strekning og tog for det nye dagsverket (linjene «TPO-nå:» i notatet, fra Jobb). Togene fra Jobb vises ikke lenger under den gamle vakta når det finnes en endring.
- Avvis (i kortet eller i Jobb): ett åpent gjøremål «Mail Tjenestekontoret og avvis vaktene» (høy viktighet og hast, varsel) samler alle avviste vakter – `almanakk_tpo_avvist` i Supabase. Uten nett står det i kø.
- Godta/Avvis i Jobb: Jobb legger svaret i nøkkelringen (`jobb-svar`), og Almanakk gjør det samme som knappene i kortet neste gang den henter kalenderen.

## Hvem får invitasjonen – Finn et tidspunkt (Tor valgte skisse B 21.12.2026)
- Lenken er åpen: alle med den kan svare. Skriver noen inn en e-post uten å være invitert, står de under «Ny på lenken» (oransje kort: navn, «<e-post> vil få invitasjonen», knappene «Legg til» og «Avvis»). Bare de inviterte og de Tor har lagt til, får invitasjonen når tiden velges – tallet i «Lag møtet og send invitasjon til N» regnes likt. Bytter noen e-post etter at Tor la dem til, må de godkjennes på nytt (`mf_svar`, kolonnen `mote_forslag_svar.godkjent`).
- iPhone: seksjonen «Svar · N av M» viser navn og tidene de kan (grønt) eller «Kan ikke» (oransje); trykk viser e-post, svaret på hver tid og kommentaren. Inviterte som ikke har svart står i grått nederst. Mac: tabellen som før, med merke for nye og «Avvist».
- Mac bruker samme navn som iPhone: «Finn et tidspunkt» i sidemenyen, «Ny spørreundersøkelse», valgbokser uten tittel med hele handlingen på knappene. Svarsiden på nett heter også «Finn et tidspunkt».
- Feil i Finn et tidspunkt, synk, vær og innlogging vises som banner øverst (tjeneste, feilkode, «Prøv igjen», ×) og lagres i `app_feil` (`felles/Kalender/Feilbanner.swift`, `.feilbanner`).

## Vedlegg i kortet på iPhone og reisetid på Mac (Tor valgte skisse B 21.12.2026)
- Hendelseskortet: under «Vedlegg» står vedleggene som bobler, og for hendelser Tor kan endre to omrissbobler: «Møtenotater» (med deltakere: valgboks uten tittel «Lag notater bare for meg» / «Lag notater og del med de N») og «Legg ved» (meny: Fil fra iPhone, Lenke fra Google Disk). Mangler Disk-tilgangen, kommer boblen «Gi tilgang til Disk». Gjelder også Brevs kalender (felles/KalenderSkjermer/VedleggIKortet.swift).
- Mac: reisetidsraden (bil, «Reisetid ca. 25 min», «Dra kl.», «Varsle») står under stedet i panelet, som på iPhone (felles/Kalender/Reisetid.swift).

## Forslag fra Gjøreliste (Tor 22.12.2026 kl. 12:00: «Åpne i Almanakk her så jeg kan se forslaget der»)
- Lenken `almanakk://forslag?dato=ÅÅÅÅ-MM-DD&kl=HH:MM&tittel=…&id=<gjøremål>` (kl kan utelates) lukker søket, går til dagen og viser «Forslag: <tittel>» i oransje med stiplet kant blant de ekte avtalene. Ytre skjerm: dagsarket åpnes. Indre skjerm og Mac: dagen vises i panelet til høyre.
- Forslaget finnes bare i minnet. Det lagres aldri i kalenderen, synkes aldri, og regnes ikke med i varsler, widget, klokke eller ledig tid. Tittelen logges ikke.
- Trykk på det åpner gjøremålet i Gjøreliste, der «Godta» står. Det kan ikke endres, dras eller slettes.
- Det forsvinner når han går til en annen dag, trykker «I dag», ruller to måneder unna, åpner gjøremålet eller starter appen på nytt.
- Koden: `felles/Kalender/Gjoremalsforslag.swift`. Likt på iPhone og Mac.

## 22.12.2026 – hurtigvalg av kalender i hurtigvinduet på Mac (Tor 21.12.2026)
- Tor: «må kunne hurtigvelge hvilken kalender en ny hendelse havner i, også på Mac, slik det fungerer på iPhone». Samme linje som i skjemaet på iPhone (Privat, Jobb, Kasserer og «Andre») står under tekstfeltet i «Ny hendelse» og i menylinja. «/jobb» i teksten virker som før; det siste han gjør, gjelder.
- Hendelsesskjemaet lagrer det som skrives (iPhone og Mac): lukkes appen, kommer det tilbake neste gang innen et døgn. «Avbryt» forkaster, som vedtatt 12.12.
- Tekster i kalenderen brytes eller klippes ved kanten av blokka, aldri med prikker.

## Liste på Mac (Tor 22.12.2026 kl. 15:28: «Og skissene er gode bygg det»)
- Fjerde valg i verktøylinja (Dag, Uke, Måned, Liste) og i menyen, ⌘4. Sidemenyen og panelet til høyre er uendret; klikk på en hendelse viser den i panelet, dobbeltklikk åpner skjemaet, høyreklikk gir den vanlige menyen.
- Venstre: dato («18. jan.», i dag i blått), ukedag og vær i ord («–4°, sol»). Høyre: tid, fargestrek, navn og sted på én linje; er det for trangt, står stedet under navnet. Valgt hendelse har lys blå bakgrunn.
- Bare dager med hendelser vises, pluss i dag og valgt dag («Ingen hendelser»). En helt tom måned får én rad, så rullingen kommer videre. Heldags står først, som på iPhone.
- Tittelen er måneden øverst i lista. Pilene går til den første i måneden før eller etter, «I dag» til i dag. Går han innom en annen visning eller starter appen på nytt, åpner lista der han var – med mindre han har gått til en annen dag.
- Regnereglene er delt med iPhone: `felles/Kalender/Listelogikk.swift`. Visningen: `almanakk-mac/AlmanakkMac/MacListeVisning.swift`. Kalendervinduet i Brev for Mac har fortsatt bare Dag, Uke og Måned.
- Utskrift fra Liste gir måneden øverst i lista.

## Widgeter på Mac (Tor 22.12.2026 kl. 15:28: «Og skissene er gode bygg det»)
- «Hendelsesliste» i liten, middels og stor, på skrivebordet og i varslingssenteret. Samme data, kalendersett-valg og regler for hva som får plass som på iPhone. Låseskjerm-widgeten finnes bare på iPhone.
- Utseendet følger skissen: «Mandag 18. januar» (i dag i blått) med været i ord til høyre, fargestrek, navn og tid. Stor: tid og sted under navnet. Middels: tid og navn på én linje. Liten: «Mandag 18.», og bare den første hendelsen har tiden under.
- Klikk på en hendelse viser den i panelet i Almanakk, dagsoverskriften og tomrommet går til i dag, og «+» (middels og stor) åpner skjemaet for ny hendelse i dag. Den lille kan ikke ha flere lenker (macOS), så den åpner den første hendelsen.
- Appen skriver bildet til den delte nøkkelringen, som på iPhone – ingen app-gruppe. Koden: `almanakk-ios/AlmanakkWidgets/` (`WidgetData.swift` og `MacHendelsesliste.swift`), `Services/Widgetskriver.swift` og `Shared/Kalenderlenke.swift`.

## Måneden helt ut til kanten (Tor 22.12.2026, skissen «Forslag»)
- Den grå bakgrunnen, ukestrekene og den blå månedsstreken går under søylen helt ut til skjermkanten på den ytre skjermen. Datoer, hendelser og knapper står der de sto.
- Tor er usikker på hva han foretrekker, så det er en bryter: Innstillinger → Månedsvisning → «Måneden helt ut til kanten» (Brev: Innstillinger → Kalender). På som standard. Gjelder bare enheten den slås av på.
- Vaktbånd over midnatt (Kveld og Natt i jobbkalenderen) er flyttet 0,18 dagbredde til venstre (`WeekRow.vaktNudge`, ca. 10 punkter), så «Kveld» og «Natt» akkurat får plass på søndager (0,12 den 22.12, økt 23.12.2026 etter at Tor så det på telefonen). Bare iPhone; på Mac er dagene brede nok.

## Vakter 23.12 og flytende «I dag» (Tor 23.12.2026)
- **Vakter som begynner før 04:00** i «Tor jobbkalender» er natt fra dagen før: samme bånd over datoskiftet som de andre nattevaktene, ikke prikk på dagen de begynner. Natt til mandag står på søndagen i uka før. Dagslista og hendelseskortet viser fortsatt den egentlige tiden. Regelen: `Nattbaand.starterOmNatta` (iPhone, Mac og Brev).
- **Vaktslutt på mandag:** resten av en søndagsvakt vises ikke lenger på mandag (endrer valget fra 8.12.2026). Innstillinger → «Vaktslutt på mandag»: Ikke vis (standard), Avkortet (som før) eller Hele teksten (båndet er langt nok til navnet). Vises den, kommer «Utseende på vaktslutt»: Skravert (standard), Lysere farge eller Som andre vakter.
- **Dobbeltturer** (20 timer eller mer i «Tor jobbkalender», ferdig før kl. 12 siste dag): båndet slutter 0,48 inn i den siste dagen, omtrent som nattevaktene. Samme lengde for alle steder, akkurat lang nok til «Kristiansand». Innstillinger → «Kort slutt på dobbeltturer», på som standard. Er bare siste morgen igjen på mandag, gjelder «Vaktslutt på mandag».
- **«I dag»:** flytende knapp nede til høyre i måneden og lista, bare når dagen i dag ikke synes; pila viser veien. Innstillinger → «I dag-knappen»: Flytende (ny standard) eller I søylen (som før). Bare Almanakk på iPhone; på Mac står «I dag» i verktøylinja, og Brevs kalender har ikke hatt knappen.

## Kvittere ut «Ny info i e-post» (Tor 23.12.2026, bygget 25.12)
- Tor: «jeg må kunne "kvittere" ut disse». Det lukkede oransje kortet har «Sett» (hake) øverst til høyre. Trykk sender samme svar som «Ikke nå», viser «Kvittert ut» med «Angre» i noen sekunder, og kortet forsvinner. Samme kort i Brevs kalender, iPhone og Mac.

## E-post fra Finn et tidspunkt (Tor godkjente skisse 2, 25.12.2026)
- «Lenken deltakerne svarer på» har en tredje, fylt knapp «E-post» (konvolutt). Den åpner et ferdig utkast i standard e-postapp: Til = de inviterte, emne «Når passer det? <tittel>», samme tekst som «E-post» på Mac (`MoteforslagTekst.epostUtkast`). Tor sender selv. Blir det trangt, står det «Del» i stedet for «Del lenke»; med stor skrift står knappene under hverandre.

## Innlogging med passkey og kode (Tor 29.12.2026, godkjent skisse)
- «Bruk passkey» øverst, «Eller med passord og kode» under, så e-post og passord. Har kontoen tofaktor: «Skriv koden». Delene er felles (`felles/Sources/Felles/Innloggingsdeler.swift`).
- `AlmanakkApp.entitlements` (iPhone-appen) er `Almanakk.entitlements` pluss `webcredentials:torsparhell.github.io`. Klokka og klokke-widgetene bruker fortsatt `Almanakk.entitlements`; endres nøkkelring-gruppene, må begge endres.
