# Design – Almanakk

> Les først `design/IOS-DESIGNREGLER.md` (felles for alle iOS-appene) og designreglene i `CLAUDE.md`. Denne fila har beslutninger bare for denne appen. Endre ikke noe som står her uten at Tor har bedt om det. Før endringer i `design/ENDRINGSLOGG.md`.

**Farge:** blå (`#2173F2`), årstallet i rødt.

## Vedtatt (Tor 30.11.2026)
- **«+» (ny hendelse) nederst i søylen**, der tommelen hviler. Søk øverst.
- «I dag», Kalendere og visning nederst i søylen sammen med «+».
- Ukenummer som tall, norske ukedager som én bokstav (M T O T F L S). Aldri «CW».
- Månedsnavnet lavere (ca. 22 pt), ikke 34 pt.
- Innstillinger ligger i Kalendere-arket, ikke som egen knapp.
- Indre skjerm: måned på venstre halvdel og dagen på høyre, delt ved bretten.
- Trykk på dag gir trykkmarkering og valg-haptikk. Ny hendelse åpnes direkte, uten fast pause mellom ark.
- Kalendermodulen er delt med Brev; endringer der gjøres i begge (helst som felles pakke).

- **Bånd** (Tor 1.12.2026): heldags, flerdags og hendelser med klokkeslett som går over midnatt (nattevakter) vises som ett bånd med navnet én gang. Hendelser innen én dag er prikk + tekst.
- **Nattevakter i Jobb-kalenderen** (Tor 8.12.2026): i månedsvisningen er båndet én dag bredt og midtstilt på midten av vakta, så det ligger over datoskiftet (halvveis inn i kvelden den starter og halvveis inn i morgenen den slutter). To netter på rad får plass på samme linje. Gjelder bare hendelser med klokkeslett i kalenderen «Tor jobbkalender» som går over midnatt og varer under 20 t (`felles/Kalender/Nattbaand.swift`). Alle andre bånd dekker hele dager som før. Hendelser med prikk tar første ledige linje under båndene i sin dag. iPhone og Mac.
- **Hendelseskortet** (Tor 2.12.2026, skisse B): forrige hendelse øverst og neste nederst som dempede rader med klokkeslett og kalenderfarge (som i dagsbolken), hendelsen uthevet i midten, og under den fire like knapper med ikon og tekst: Rediger, Dupliser, Del, Slett (rød, med bekreftelse). Ingen tilbakeknapp og ingen «…»-meny når kortet er et ark – sveip ned eller trykk på kalenderen. Trykk på et felt endrer det.
- **Alle hendelsene den dagen i hendelseskortet** (Tor 10.12.2026): over og under hendelsen står alle de andre hendelsene samme dag (heldags først, så etter klokkeslett), ikke bare forrige og neste. Bare samme dag – aldri hendelser fra dagen før eller etter (Tor 10.12.2026).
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

