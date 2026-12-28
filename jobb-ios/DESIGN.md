# Design – Jobb

> Les først `design/IOS-DESIGNREGLER.md` (felles for alle iOS-appene) og designreglene i `CLAUDE.md`. Denne fila har beslutninger bare for denne appen. Endre ikke noe som står her uten at Tor har bedt om det. Før endringer i `design/ENDRINGSLOGG.md`.

**Farge:** oransje.

## GJELDER NÅ (sammendrag – les dette først)
Skrevet 18.12.2026 ut fra seksjonene under (ikke fra koden). Sier sammendraget og en seksjon forskjellige ting, gjelder den NYESTE seksjonen og koden – rett da sammendraget. Ny beslutning: ny seksjon nederst OG oppdater punktet her. Navnet i parentes er seksjonen med detaljene; les den før du endrer akkurat den delen.
Dekker til og med: Kartknappene i søylen og Apples valgark
- **Fanene** er systemets `TabView` med `.sidebarAdaptable`, så søylen kommer fra systemet. Lag aldri egen fanelinje eller meny – designsjekken stopper bygget hvis `TabView` forsvinner. Indre skjerm har alle sidene i sidepanelet. Oransje. Bak «Mer»: tilbakepil i søylen (25.12.2026). **Fra 28.12.2026: høyst sju sider + de tre prikkene.** Bryteren i Innstillinger = står i sidemenyen; av = bak prikkene. (Færre knapper)
- **Forsiden er Dagsverk**, tegnet i `Scripts/topas-skall.js`: systemfarger, oppgavene i én gruppert liste med tynne skillelinjer, pågående oppgave med farget kant til venstre, skjema i lista med oransje markering når det haster, runde knapper. Ikke tilbake til egne kort per rad eller stiplede rammer. (Vedtatt)
- **Ingenting står to ganger i toppen.** Dagsverk: nummeret i navigasjonstittelen og dagen i undertittelen, forrige/neste dag som to knapper i verktøylinja, oppdatering med «Last inn på nytt» eller dra ned. Skallet tegner ikke egen tittellinje når appen setter `window.__jobbNativ`. Samme for Sirkulærer og togsiden. (Toppen, togsøk og angre) Fra 21.12.2026: Dagsverk har ingen knapper i søylen – forrige/neste dag står vannrett øverst i siden (‹ dag ›), oppdatering ved å dra ned, telefonliste/koder/kolleger under Innstillinger. (Runde 21.12.2026)
- **iPhone og Android er ulike med vilje:** Android setter ikke `__jobbNativ` og har toppen, knappene og den gamle menyen i siden som før, sender skjema med en gang og ignorerer kvitteringstallet. (Toppen, togsøk og angre; Innsett og uttak; Tall for det som må kvitteres; Kartknappene)
- **Tog:** Sanntid og Trafikk står fast øverst, også under rulling; søket «Tognummer» er bare en søkeknapp til den trykkes (28.12.2026). Uten valgt tog og mens søket er åpent vises «Dine tog i dag». Langt trykk på et tog i Dagsverk gir Apples valgark «Tog 5732» med Vis toget, Åpne vognopptak, Hent lokparkering på nytt og Avbryt. (Toppen, togsøk og angre; Kartknappene)
- **Varsler om tog – ingen alarmer** (Tor vil ikke ha alarmer i Jobb): «Varsle før toget kommer hit» (20/30/45/60 min) og «Varsle når toget går herfra» ved trykk på en stasjon, 🔔 på raden mens det står på. Togfløyte (`togfloyte.wav`) på varslene om selve toget. Bare telefonen, ingen server. Lokparkering leses hvert 2. minutt under en «Kjør»-oppgave og varsler når sporet eller planen endres. (Tog og Dagsverk)
- **Koder på et sted:** én kompakt rad per kode (nøkkel-ikon, sted og navn, koden stort til høyre, trykk = endre). Ingen grå boks med svarte fliser. (Tog og Dagsverk)
- **Skjemaraden «Lok til stamme»:** knappene heter «Send Ja» og «Send Nei». På iPhone ventes det 5 sekunder før sending, med boblen «Sender Ja om 5 s» og «Angre» – et sendt skjema kan ikke trekkes tilbake. (Toppen, togsøk og angre)
- **Angre-boblen er `AngreBoble`** i `ContentView.swift`. Bruk den samme for alt nytt som skal kunne angres – lag ikke en ny. (Toppen, togsøk og angre)
- **Feil:** feilmeldinger i skallet har alltid den korte knappen «Prøv igjen». Nedlastingsfeil: banner med feilkode (21.12.2026). Uten nett står «Lagret kopi fra … – uten nett» nederst; over ett døgn gammel er linja oransje, aldri rød. (Toppen, togsøk og angre; Del fil og lagret kopi)
- **TPO:** systemets søkefelt, «Hentet …» i undertittelen, dra ned for å oppdatere (28.12.2026). Den fargede knappen «Logg inn i TPO og hent nå» vises bare når kopien er over 12 timer gammel eller TPO har logget ut. Vakter endret i TPO med forslag: Før/Nå, strekning og tog, og knappene Godta og Avvis (svaret går til Almanakk); andre avvik har «Sett». (Toppen, togsøk og angre; Vakter endret i TPO) **Kalender** i søylen (TPO og dagssiden) åpner den ene kalenderen – samme som «Ledige tjenester» – med dagsverknummeret stort og fri/koder i grått som i TPO; trykk på en dag åpner dagssiden. Dagssiden har ▲▼ i søylen som i Dagsverk og viser også private avtaler og ledige tjenester. «Kommende» viser alle dagene TPO har. (Kalender og piler i TPO)
- **Dagsverk-forsiden:** gult banner «⚠ N vakter endret i TPO» med én linje per dag øverst, over det oransje sirkulærbanneret; trykk åpner TPO. Sirkulærbanneret viser bare antallet og «Les ›», ikke numrene. (Vakter endret i TPO)
- **Det som må kvitteres:** banneret i Dagsverk står som før, og i tillegg har fanen «Dagsverk» og app-ikonet systemets tall. Ingen annen rødfarge i appen enn systemets merke. (Tall for det som må kvitteres)
- **Innsett og uttak:** nettside-fane der Tor selv skriver inn adressen i Innstillinger → Interne adresser – adressen står aldri i koden. Uten adresse: tom-tilstand med «Legg inn». I Dagsverk har uttak- og innsett-oppgaver den dempede runde knappen «Registrer uttak» / «Registrer innsett». «Fullført» og mobilvennlig omskriving er ikke bygget og skal ha skisse. (Innsett og uttak)
- **Lokhjelp:** egen visning, skjult til API-nøkkelen er lagt inn. Én liste ovenfra og ned: loktype, Håndbøker, spørsmål, bilde, «Spør», svaret, Kilder. Ingenting hentes fra jobbsystemene – Tor importerer PDF-ene selv, søket skjer gratis på telefonen, og bare «Spør» sender noe til Anthropic. Feil står igjen som tekst med «Prøv igjen». (Lokhjelp)
- **GTPS og FIDO:** kartet fyller hele fanen; «Velg lok» står ved siden av tittelen (28.12.2026), «Mobilvisning» er en bryter i Innstillinger (28.12.2026). Ingen flytende knapper på iPhone. Også Lokparkering og SharePoint (21.12.2026). Fra vanlig TOPAS går tilbakepilen til skallet. (Kartknappene)
- **Søylen (28.12.2026):** ingen «Last inn på nytt» (dra ned), ingen ⋯-meny, Tilbake bare når den gjør noe. (Færre knapper)
- **Del:** knapp ved tittelen (ikke i SharePoint, 28.12.2026), bare når fanen viser en PDF eller annen fil; fila slettes fra telefonen etterpå. (Del fil og lagret kopi)
- **Widgeter, live-aktivitet og klokke:** «Neste tog», Oppmøte, Brief før jobb og live-aktivitet under vakta; trykk åpner Dagsverk på riktig dag. Mens Tor kjører et tog viser klokka én linje: tognummer og siste stasjon, avviket stort til høyre – også når toget går før tiden i dagsverket (28.12.2026). Mange detaljer – les seksjonen før du endrer dem. (Widgeter og live-aktivitet)

## Vedtatt (Tor 30.11.2026)
- **Fanene skal være systemets `TabView` med `.sidebarAdaptable`.** Søylen til høyre på Duo kommer fra systemet. Lag aldri egen fanelinje eller meny. Designsjekken stopper bygget hvis `TabView` forsvinner.
- Ytre skjerm: «I dag», TOPAS, FIDO, Lok + søk. De andre sidene i meny/sidepanel.
- Indre skjerm: alle sidene i sidepanelet.
- «I dag» viser neste dagsverk, avvik og hvem som er på jobb.
- **Forsiden er Dagsverk** (Tor 1.12.2026): den dekker det han trenger, men skal være ryddig. Den er tegnet i `Scripts/topas-skall.js`. Stil: systemfarger, oppgavene i én gruppert liste med tynne skillelinjer (som Påminnelser), pågående oppgave med farget kant til venstre, skjema i lista med oransje markering når det haster, runde knapper. Ikke gå tilbake til separate kort per rad eller stiplede rammer.

## Widgeter og live-aktivitet (Tor 7.12.2026, valgt fra skisser A, B, D og E)
- «Neste tog» står uendret. Nye ved siden av: **Oppmøte** (liten, låseskjerm, linje), **Brief før jobb** (middels) og **live-aktivitet** under vakta.
- Før vakta: oppmøtet stort, sted · dv, og første gjøremål (med lok og plass når brief har funnet dem). Under vakta: det som pågår og det neste.
- Trykk åpner Dagsverk på riktig dag (`jobb://dagsverk?dato=`).
- Live-aktiviteten går fra 1 t før oppmøte til økta er slutt, kan slås av i Innstillinger. Uten server oppdateres den bare når Jobb er åpen; framdriftslinja går av seg selv.
- Sirkulærer er ikke med i Brief: appen vet ikke hvor mange som er ulest.
- Apple Watch: Smart Stack-widget (Oppmøte) i egen klokke-app som får data fra telefonen.
- Live-aktiviteten på klokka (Tor 7.12.2026, skisse A): egen visning i stedet for Dynamic Islands ikon + nedtelling. Samme oppsett hele dagen, innholdet følger oppgaven: tittel og klokkeslett øverst, lok/vogner/sted under, «om 25:17» eller «Pågår · ferdig 14:10» nederst. Neste oppgave regnes ut fra klokka, ikke bare fra da Jobb sist var åpen.

- **Mens Tor kjører et tog** (Tor 7.12.2026, valgt fra skisse): klokka viser bare én linje, «5732 – Jessheim +5» – tognummer og siste stasjon til venstre, avviket stort til høyre (rødt når forsinket, grønt for 0 og minus). Står toget på en stasjon: avgangstiden grå rett etter stasjonen, avviket er det toget hadde ved ankomst. Ingen strekning, lok eller ankomst/avgang-linjer – de er uleselige på klokka. Lange stasjonsnavn krymper teksten litt. Starter av seg selv for «Kjør»-oppgaver (`Kjoring.swift`), TOPAS hvert minutt, posisjon i bakgrunnen holder appen våken. **Går toget tidlig** (Tor 28.12.2026): Jobb følger toget fra 90 min før, og linja vises så snart toget har gått fra stasjonen Tor kjører fra, selv om oppgaven før ikke er ferdig.

## Tog og Dagsverk (Tor 7.12.2026)
- **Koder på et sted** (f.eks. Alnabru → Utstyrscontainer gruppe 5) vises som én kompakt rad per kode i oppgavelista: nøkkel-ikon, sted og navn på koden, koden stort til høyre, trykk = endre. Ingen grå boks med svarte fliser.
- **«Varsle før toget kommer hit»** (uten «…» fra 20.12.2026; Tor 7.12.2026, uten alarmer – Tor vil ikke ha alarmer i Jobb): valg 20/30/45/60 min. Varselet legges inn i iOS på forhånd og flyttes etter TOPAS' beregning, aldri senere enn tidligste tid sett. Følger i opptil 18 t (natta før på utestasjon). Avgang og «før toget kommer» kan stå på samtidig, også på flere stasjoner; live-aktiviteten viser den stasjonen toget kommer til først. Varsel også når toget er på stasjonen, og ett varsel hvis TOPAS ikke svarer på 15 min.
- **«Varsle når toget går herfra»:** trykk på en stasjon toget ikke har gått fra ennå → systemets valgark. Mens det står på, vises 🔔 på raden. Bare telefonen (posisjon i bakgrunnen holder appen våken, TOPAS sjekkes hvert minutt), ingen server. Mens det står på, viser live-aktiviteten toget (Tor 7.12.2026, valgt fra skisse): «Følger 5732 · til <neste stasjon>», status (Står på / Gått fra / Ved), tid, avvik og en linje fra togets første stasjon til neste stoppestasjon etter den valgte. Varsel når toget går; går tilbake til dagsverket når toget er ved neste stasjon, eller etter 3 timer.
- «Nye togdata lagt inn» vises bare der Tor tar over på togets første stasjon.
- **Lokparkering mens han kjører** (Tor 7.12.2026): under en «Kjør»-oppgave leses lokparkering hvert 2. minutt, og det kommer et varsel hver gang sporet eller planen for loket endrer seg. At han selv parkerer det (planlagt → står der) gir ikke varsel. Ingen knapp – det går av seg selv sammen med klokkevisningen.
- Er toget framme i TOPAS, sier forklaringen under lista at det ikke er noe varsel å slå på; ellers «trykk på en stasjon for varsel».

## Toppen, togsøk og angre (12.12.2026 – Tor: «kjør på, kan angres»)
- **Ingenting står to ganger i toppen.** I Dagsverk står dagsverknummeret i navigasjonstittelen («Dagsverk 1234») og dagen («I morgen») i undertittelen. Forrige/neste dag er to knapper i verktøylinja (pil opp/ned, som forrige/neste e-post i Mail), og oppdatering er verktøylinjas «Last inn på nytt» eller dra ned. Skallet tegner ikke egen tittellinje når appen setter `window.__jobbNativ` – oppmøtet står øverst. Android setter ikke flagget og har toppen i siden som før. Det samme gjelder Sirkulærer (tittelen bare i navigasjonslinja, «N publisert» sist i filterraden) og togsiden («Tog 1234» i navigasjonstittelen, ikke i siden) fra 0.4.15. Fra 21.12.2026: Dagsverk har ingen knapper i søylen – forrige/neste dag står vannrett øverst i siden (‹ dag ›), oppdatering ved å dra ned, telefonliste/koder/kolleger under Innstillinger. (Runde 21.12.2026)
- **Tog har systemets søkefelt «Tognummer»** (`.searchable`). Søk åpner den vanlige togsiden for nummeret (dagens dato). Mens søkefeltet er åpent, og når ingen tog er valgt, viser siden «Dine tog i dag»: én rad per kjøreoppgave fra dagsverket som alt er hentet. Trykk åpner togsiden. Finnes ikke toget, står feilen med «Prøv igjen» og dine tog under.
- **TPO:** søket er systemets søkefelt («Søk navn, lok, tog») og viser bare treffene i «På jobb». «Hentet …» står i undertittelen. Raden «Hentet … Oppdater» er borte; den fargede knappen «Logg inn i TPO og hent nå» vises bare når kopien er over 12 timer gammel eller TPO har logget ut. Ellers oppdaterer du med «Oppdater fra TPO» i verktøylinja.
- **Skjemaraden «Lok til stamme»:** knappene heter «Send Ja» og «Send Nei». På iPhone sendes skjemaet først etter 5 sekunder; i mellomtiden står boblen «Sender Ja om 5 s» med «Angre» nederst. Det ventes *før* sending fordi et sendt skjema ikke kan trekkes tilbake. På Android sendes det med en gang som før.
- **Angre-boblen** er `AngreBoble` i `ContentView.swift` (kort tekst + «Angre», glasskapsel nederst, som i Regnskap). Bruk den samme for nye handlinger som skal kunne angres – lag ikke en ny.
- **Feilmeldinger i skallet** har alltid en kort knapp «Prøv igjen».
- Knappen ved avvik i TPO heter «Sett» (kort, Tor 12.12.2026) – ikke «Merk som sett».

## Del fil og lagret kopi uten nett (0.4.18)
Skisse 10 valgt av Tor 12.12.2026:
- **Del:** prikke-menyen (⋯, VoiceOver «Flere valg») i nettfanene har «Del» øverst, bare når fanen viser en PDF eller en annen fil. Fila hentes med innloggingen fanen har, og systemets delingsark åpnes (Skriv ut, Arkiver i Filer, AirDrop). Fila slettes fra telefonen når arket lukkes (etter utskrift: ved neste oppstart).
- **Lagret kopi uten nett:** feiler hentingen i Dagsverk, bytter linja nederst i kopien fra «henter nytt …» til «Lagret kopi fra <tid> – uten nett» med den korte knappen «Prøv igjen». Er kopien over ett døgn gammel, er linja oransje – aldri rød.

## Innsett og uttak (0.4.19, Tor 12.12.2026)
- **Fanen «Innsett og uttak»** er en nettside-fane som de andre (`Site.innsettuttak`, symbol `arrow.up.arrow.down.square`), valgbar og flyttbar under «Sider i menyen». Adressen står aldri i koden: Tor skriver den inn under Innstillinger → Interne adresser (nøkkelringen, `Oppsett.innsettUttak`).
- **Uten adresse** viser fanen en tom-tilstand («Legg inn adressen i Innstillinger») med den korte knappen «Legg inn», som åpner Interne adresser direkte – aldri en blank nettside.
- **Dagsverk:** uttak- og innsett-oppgaver har den runde knappen «Registrer uttak» / «Registrer innsett» til høyre på raden – samme form som «Send Ja», men dempet (grå bunn, oransje tekst) så skjemaraden fortsatt er den som roper. Blir det trangt, går knappen ned på egen linje. Ikke eget kort. Bare på iPhone (`NATIV`); Android er uendret.
- **Ikke bygget ennå** (nettsiden finnes ikke): «Fullført»-knapp og mobilvennlig omskriving av siden. Det skal ha skisse når det kommer.

## Lokhjelp (0.4.20, Tor 12.12.2026 – skisse B, kilden endret til egne håndbøker)
- **Fanen «Lokhjelp»** (`Site.lokhjelp`, symbol `wrench.and.screwdriver`) er en egen visning (`LokhjelpPage`), ikke en nettside. Den er **skjult til API-nøkkelen er lagt inn** under Innstillinger → «Lokhjelp (KI)»; raden under «Sider i menyen» er grå til da. Nøkkelen vises aldri igjen etter «Lagre» – bare «Lagt inn» og «Fjern».
- **Én liste, ovenfra og ned:** Loktype (systemets velger) og raden «Håndbøker» → spørsmålsfeltet, «Ta bilde» / «Velg bilde» og den fargede knappen «Spør» → svaret → «Kilder». Mens det spørres, står knappen igjen (slått av) med hjulet ved siden av. Feil står igjen på skjermen som tekst som kan kopieres, med «Prøv igjen» – ikke en boks som forsvinner.
- **Kilder:** én rad per side («Håndbok · side 12»). Trykk åpner siden i systemets PDF-visning i et ark. Oppgir ikke Claude kilder, vises «Sidene Claude fikk» i stedet.
- **Håndbøker** (egen side): én seksjon per loktype med navnet som redigerbart felt, bøkene med sidetall og søppelbøtte, «Importer håndbok» og «Slett loktypen» bak tre prikker. Sletting bruker `AngreBoble` (filene slettes først når boblen er borte). «Ny loktype» er et felt nederst med «Legg til».
- **Ingenting hentes fra jobbsystemene.** Tor importerer PDF-ene selv. Teksten leses én gang ved import; søket etter sider skjer på telefonen og er gratis. Bare «Spør» sender noe (spørsmål, de sidene som passer, eventuelt bilde) til Anthropic.
- **Ikke bygget i v1:** historikk over spørsmål, skannede PDF-er uten tekst (avvises med forklaring), og oversetting av søkeord (norsk spørsmål mot håndbok på et annet språk finner bare feilkoder og tall). Modell og grenser står øverst i `Lokhjelp.swift` (`LokhjelpOppsett`).

## Tall for det som må kvitteres (0.4.24, Tor 12.12.2026 – «OK til … det du foreslår i Jobb»)
- **Kvitteringsbanneret i Dagsverk står som før** («N sirkulærer må kvitteres · Les ›» og «Dagsverket må kvitteres»).
- **I tillegg** har fanen «Dagsverk» i søylen systemets tall (`.badge`), og app-ikonet har et merke med det samme antallet: ukvitterte sirkulærer + dagsverk (forrige/denne/neste) som må kvitteres i TOPAS. Det forsvinner av seg selv når alt er kvittert (0 = intet merke).
- Skallet (`topas-skall.js`, `tellAppKvitter`) sender `{kvitter: {antall, sirkulaerer, dagsverk}}` bare når sirkulærene og ferske dagsverk er hentet, og bare ved endring. Appen lagrer antallet og tidspunktet (`kvitter.antall`, `kvitter.oppdatert`). Android ignorerer meldingen.
- Ingen annen rødfarge i appen; bare systemets eget merke. Lov til merker spørres om sammen med varslene.

## Kartknappene i søylen og Apples valgark (0.4.29, Tor 13.12.2026 – Ja i Skisser til valg)
Skissene «Kartknappene flyttes til søylen» (2026-12-07-gj-b25-09) og «Langt trykk på et tog gir Apples valgark» (2026-12-07-gj-b27-04):
- **GTPS:** ingen egen grå stripe (⤢, «Velg lok», ✕) og ingen flytende «Mobilvisning»-knapp i siden på iPhone; kartet fyller hele fanen. I søylen, bare i GTPS-fanen: **«Velg lok»** (`tram.fill`) og **«Vis alle»** (`arrow.up.left.and.arrow.down.right`). «Velg lok» åpner systemets ark (`.searchable` «Lok, tognummer eller stasjon», halv/hel høyde) med de samme gruppene som før: Alle lok, Sist valgt, I tog nå og per serie. Lok uten posisjon siste døgn er dempet.
- **«Mobilvisning»** er en bryter (`iphone`) under «Flere valg» i GTPS, og **«Mobilvisning i FIDO»** i FIDO. Den flytende «Drakt av/på»-knappen i FIDO er borte på iPhone.
- **Langt trykk på et tog i Dagsverk** gir Apples valgark (`confirmationDialog`) med tittelen «Tog 5732»: «Vis toget», «Åpne vognopptak», «Hent lokparkering på nytt» og Avbryt. Valgene kaller de samme funksjonene i skallet som menyen gjorde.
- **Vanlig TOPAS** (etter «Åpne original», feil eller innlogging): ingen flytende «Skall»-knapp. «Kompakt visning» (`rectangle.compress.vertical`) står øverst i søylen så lenge vanlig TOPAS vises, og «Til start» under «Flere valg» går også tilbake til skallet.
- Styres med flagget `window.__jobbNativ` (appen setter det også for GTPS og FIDO) og meldingene `gtpsMobil`, `fidoDrakt`, `topasOriginal` og `lpmeny`. **Android setter ikke flagget og har knappene i siden og den gamle menyen som før.**

## Vakter endret i TPO (Tor valgte skissene 20.12.2026)
- TPO-lista: avvik som Almanakk kan rette (nye tider eller slett vakta) vises som Før (gjennomstreket), Nå og det nye dagsverkets strekning og tog – ikke dagsverknummeret – med Godta (grønn, «Slett vakta» i rødt ved fri/930) og Avvis. Avvik uten slikt forslag har fortsatt «Sett».
- Jobb skriver aldri i kalenderen: Godta/Avvis legges i nøkkelringen (`jobb-svar`), og Almanakk endrer vakta eller lager gjøremålet om e-post til Tjenestekontoret. Svaret vises som grønn linje med «Angre».
- Dagsverk: gult banner øverst (gult, så det skiller seg fra det oransje sirkulærbanneret), én linje per dag («Fre. 8. Jan.: Kveld → Tidlig 11:10–18:17»), «Godta eller avvis ›» åpner TPO. Android får ikke banneret (appen sender ikke listen).
- Sirkulærbanneret: høyst to linjer – antallet og «Les ›».

## Kalender og piler i TPO (Tor valgte skisse B 21.12.2026)
- Én kalender: den som fantes for ledige tjenester. Dine dagsverk vises som i TPO – nummeret stort i blått, «Fri», «Fri T», «930» o.l. i grått når dagen ikke har dagsverk. Ledige tjenester og Almanakk-kalendere kan fortsatt slås av og på under «Kalendere».
- «Kalender» i søylen på TPO-fanen og på dagssiden (ikke når dagssiden er åpnet fra kalenderen).
- Trykk på en dag åpner den samme dagssiden som lista i TPO (`TPODagDetalj`). Arket med dagens detaljer i kalenderen er borte – private avtaler og ledige tjenester (med Passer/Krasjer) står nå på dagssiden.
- Dagssiden: ▲ forrige dag, ▼ neste dag i søylen, én dag om gangen også over fridager, så langt TPO har data (i går til 60 dager fram).
- «Kommende» i TPO viser alle dagene, ikke bare 30.

## Runde 21.12.2026 (Tor: «push og bygg» etter en rekke ønsker – bygget uten skisse etter regelen om mange endringer på én gang)
- Faner: fire på ytre skjerm + «Mer» (`MerSide`, bruker verdien til Innstillinger). Sider utenfor de fire åpnes under «Mer», også fra varsler og Almanakk. Engangsflytting av rekkefølgen (`innst.fireFaner`).
- «Flere valg»-menyen mistet Koder og telefonnumre, telefonliste og Synk kolleger – de står i Innstillinger → Telefonliste og koder. Dagsverk har ingen ⋯, Tilbake eller Last inn.
- Dagsverk (skallet, bare iOS): linja ‹ dag › øverst i siden.
- TPO-fanen: Endret i TPO → Frikjøp-linja (kan trykkes bort, kommer igjen når dagene endrer seg) → ukeslinje fra kalenderen som i Brev («Uka før og etter», månedsnavnet åpner hele kalenderen, trykk på dag åpner dagssiden) → Mine dagsverk → … → Ramme (bare rammene, trykk viser dagsverket deres, «Alle på jobb» åpner hele lista med søk) → Ledige tjenester (tom: «Ingen ledige tjenester nå») → Kommende. Ingen Kalender-knapp i søylen.
- Dagssiden: ‹ dag › 📅 vannrett øverst, ingen piler i søylen. Dagsverket som i TPO: farget topp «Dagsverk …», tider stort med varighet og Tidlig/Kveld/Natt, strekningen stort, én tett rad per oppgave (tid, strekning, tekst, type). Like private avtaler vises én gang; «Lagret fra TPO» vises ikke ved siden av «Fra TPO, hentet».


## Kodegjennomgang 21.12.2026 (rettet etter Tors regler, uten skisse)
- Lokparkering og SharePoint-snarveien: appen setter `__jobbNativ` også der. Lokparkering mister topplinja (tittel, Oppdater, Original) – dra ned oppdaterer, «Mobilvisning» står under «Flere valg». SharePoint beholder Tilbake og tittel (navigasjon inne i snarveien), men X-en og den flytende pillen er borte; «Mobilvisning» under «Flere valg».
- Innstillinger: «Glem» (innlogging) og «Fjern» (API-nøkkel) har Angre-boble i 6 s. Bryteren «Oppdater Kontakter av seg selv» etter første synk.
- Koder og telefonnumre: søppelbøtte-meny i overskriften på hvert sted (slett én kode/ett nummer eller hele stedet); sveip og langt trykk virker fortsatt.
- Lokhjelp: fargeringen som går rundt med gnister mens Claude tenker; svaret glir fram.
- Dagsverk-skallet: ikoner i stedet for tegn på knappene (‹ › ↻ ⌃ ⇄ ☎), skjemaraden spretter grønt når den er sendt, «Slik leser du lista» på togsiden og lokparkeringens forklaring ligger bak et trykk.
- Skjemaet venter de 5 sekundene også når Kontrollsenter dras ned; bare når appen går i bakgrunnen sendes det med en gang.

## Feilregisteret 22.12.2026 (0.4.50, ingen ny flate)
- «Lok til stamme»: skjemaet fylles ut mens de 5 sekundene går, og «Send» trykkes først når fristen er ute eller appen går i bakgrunnen. «Angre» lukker det uten å sende. Går utfyllingen galt, prøves det fra start når det skal sendes, som før.
- Faner iOS har stengt i bakgrunnen, lastes etter tur: den som vises først, de skjulte én om gangen eller når noe trenger dem (`Nettvinduer`).

## Togfløyte på togvarslene (Tor 23.12.2026)
- Varslene «er ventet på», «er på» og «har gått fra» spiller en togfløyte (to tut). Feilmeldinger og lokparkering har vanlig lyd.

## Skjermbildegjennomgangen 25.12.2026 (0.4.54, ingen ny flate)
- Dagsverk: får ikke forsinkelsen og «NÅ» plass på raden, går «NÅ» ned til høyre på egen linje.
- To dager vises som ett delt dagsverk bare når turen går ut fra stasjonen du hører til og hjem neste dag. Stasjonen læres av dagsverk som starter og slutter samme sted, og lagres bare på telefonen.
- Tog: stasjonsraden vokser med navnet. SharePoint: ingen tom knapp øverst til høyre.
- 0.4.55: gult TPO-banner med over fem dager viser de fire første og «og N til». Nummerfeltet for teamleder og lokoppsetter står på egen linje. Widgetene krymper eller bryter teksten i stedet for prikker, og stedet vises ikke når det er det samme som oppmøtet. Dagsverknumrene i månedsruta vokser ikke med stor skrift.

## Feilregisteret 25.12.2026 (0.4.57, Tor valgte)
- Appfargen er oransje (AccentColor): knapper, valgt fane og lenker. Kalenderens blå dagsmarkering er uendret.
- Sidene bak «Mer» på ytre skjerm har synlig tilbakepil øverst i søylen (valg 3A – unntak fra «ingen egne tilbake-knapper»). I nettsider går pilen først tilbake i nettsiden, ellers til lista.
- Widgeter, live-aktivitet og klokke kutter aldri med prikker: lange stedsnavn forkortes («gt.»), så bare stedsnavnet, så linjebryting (`HelTekst`).

## Dagsverk og vakter til Hjemme gjennom iCloud (Tor 27.12.2026: «Ja synk via iCloud»)

Unntaket fra «alt ligger på telefonen»: de neste vaktene og Dagsverk-skjermen legges i Tors iCloud-nøkkelring, som bare Jobb og Hjem leser (`felles/Sources/Felles/JobbDeling.swift`). Fortsatt ingenting til noen server.

## Færre knapper i søylen, fem sider i menyen (Tor 28.12.2026, valgte skissen av Tog-siden og sa ja til resten)
- **Tog:** `.tfast` i skallet (bare iPhone) holder Sanntid/Trafikk fast øverst, oransje på den valgte. Søkefeltet er systemets søkeknapp (`searchToolbarBehavior(.minimize)`). Android er uendret.
- **Borte fra alle nettsidene:** «Last inn på nytt», «Til start», «Åpne i Safari» og «Kompakt visning» (tilbakepilen gjør det samme). `dra-ned.js` gjør at dra ned virker også i sider som ruller inne i seg selv.
- **Tilbake** vises bare når nettsiden har noe å gå tilbake til, når vanlig TOPAS vises, eller bak de tre prikkene.
- **Mobilvisning** for FIDO, SharePoint, GTPS og Lok er brytere i Innstillinger og huskes på telefonen (før bare til appen ble lukket). «Del» står ved tittelen når en fil er åpen, men ikke i SharePoint.
- **Sidemenyen:** høyst sju på. Slås en åttende på, går den nederste av de sju bak prikkene. Unntak fra «maks 4 faner»: med høyst én knapp over er det plass. To knapper i søylen går ikke – legg den andre ved tittelen (`TittelKnapp`).
- **GTPS (Tor 28.12.2026):** «Velg lok» er en knapp med tekst ved siden av tittelen (`TittelKnapp`), og «Vis alle» er borte («Alle lok» øverst i Velg lok gjør det samme). «ATC-tabell» i SharePoint står på samme plass.
- **Kalenderen i TPO (Tor 28.12.2026, unntak fra «ingen flytende knapper», bare her):** «Kalendere» er en flytende pille nederst over kalenderen.
- **Gjaldt til 28.12.2026, flyttet ordrett fra «GJELDER NÅ»:** Ytre skjerm har noen få faner + søk og resten i menyen; indre skjerm har alle sidene i sidepanelet. Hvilke faner som står hvor, er endret siden 30.11 (Tor velger under «Sider i menyen») – sjekk koden. Ytre skjerm (smal): høyst fire faner – de fire øverste under «Sider i menyen» (Dagsverk, Tog, FIDO, SharePoint fra 21.12.2026) – pluss «Mer» med resten og Innstillinger; med flere la systemets meny seg over knappene. (Runde 21.12.2026)
