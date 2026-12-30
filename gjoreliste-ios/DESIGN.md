# Design – Gjøreliste

> Les først `design/IOS-DESIGNREGLER.md` (felles for alle iOS-appene) og designreglene i `CLAUDE.md`. Denne fila har beslutninger bare for denne appen. Endre ikke noe som står her uten at Tor har bedt om det. Før endringer i `design/ENDRINGSLOGG.md`.

**Farge:** grønn (`accent`, mørk skogsgrønn). **Nettsiden `gjoreliste/` skal alltid være lik appen** i funksjon og design.

## GJELDER NÅ (sammendrag – les dette først)
Skrevet 18.12.2026 ut fra seksjonene under (ikke fra koden). Sier sammendraget og en seksjon forskjellige ting, gjelder den NYESTE seksjonen og koden – rett da sammendraget. Ny beslutning: ny seksjon nederst OG oppdater punktet her. Navnet i parentes er seksjonen med detaljene; les den før du endrer akkurat den delen.
Dekker til og med: «Runde 21.12.2026» (høyre rute, Venter, Gi til, Pausespill) (les også Runde 2 og 3 og «Ønskene fra 19.12.2026» – mye er endret der)
- **Innlogging (29.12.2026):** passkey, eller passord og kode. Oppsett: Innstillinger › Kontoer › Tofaktor. Se nederst.
- **Plakaten (24.12.2026, skisse A):** fridag eller feriemodus dekker hele appen, widgetene og klokka med en grønn plakat; bare «Ring meg»-oppgaver synes på den: sirkelen krysser av, teksten åpner (26.12). Se seksjonen «Plakaten» nederst.
- **Hva appen er for:** leken og gamified – det store tallet skal gå opp. Hyggelig å åpne, aldri stressende. Fjern ikke poengtallet og gjør det ikke mindre uten Tors OK. (Hva appen er for, Ikke gjør)
- **Aldri rødt og aldri dårlig samvittighet:** ikke rødt på datoer eller frister (dagens dato grønn og fet, frister grå), aldri «forsinket i X dager», aldri hele bunken eller antall åpne. Rødt bare på «Stryk» og ekte feilmeldinger. «Viktig» er grønn. Annet oransje er ikke endret – Tor avgjør. (Tor 12.12.2026, Designvalg fra feiljakten)
- **Plattformer (Tor 29.12.2026):** iPhone, Mac og nettsiden `gjoreliste/` trenger ikke være like. Spør hvilke som skal endres; avvik føres i `design/PLATTFORMER.md`.
- **Toppen:** «Poengtavla» er standard, «Dagens strekning» kan velges i Innstillinger (også på Mac). Ikke gjør toppen mindre, og slå den ikke sammen med tittelen. Grønn med konfetti når dagsmålet er nådd, med teksten «X gjøremål gjort og Y andre ting». Ingen hilsen øverst. Brikkene står på én lav linje som aldri ruller sideveis (tekstene kortes når det er trangt), aldri stablet: «X gjort», «+Y andre», Ajour med pil («4 til»), «Siden sist». Ukas beste vises når du trykker på tallet. «Dager på rad» og flammen er fjernet. (Runde 19.12.2026) Hjemme-ringen står til høyre for det store tallet; e-post kan ikke fylle den. (Vedtatt, Gjøremål og andre ting, Nye poeng)
- **Dagsmålet** følger dagtypen, ikke poeng. Stiger i små steg, aldri ned. (Dagsmålet: trappa)
- **Siden sist:** tallet teller opp fra der det sto, én grønn linje under, og oppgavene som ga poengene står øverst som avkryssede rader på lys grønn bunn til tallet har tellet opp. Ikke eget kort eller feiring. (Siden sist)
- **Tor ser bare hovedlista.** Legg aldri noe viktig bare i sidelister eller menyer. Rekkefølgen: forfalt fontene aller øverst, så «Dagens hjemmeting» (2–3 husarbeid, «Vis N andre», borte 20 sekunder etter krysset som fylte ringen – 27.12.2026), så Gjøremål, 12 om gangen og «Vis 5 til». Husarbeid-seksjonen nederst er borte; hele husarbeidslista ligger i sidepanelet og i raden «Husarbeid» nederst på den ytre skjermen. Husarbeid må aldri fortrenge viktige gjøremål. (Nye poeng)
- **«Klar til å trykke»:** opptil fire kort i Gjøremål – hele punktet står ordrett i seksjonen «GJELDER NÅ – Klar til å trykke (flyttet ordrett)» nederst (flyttet 21.12.2026 for taket i start.py). Les den før du rører kortet.
- **Knapper med ramme bruker alltid `KnappEtikett`, aldri `Label`** – samme feil har kommet fem ganger. Knappetekst brytes eller kuttes aldri (`ViewThatFits`). (Flere valg, Flere «Klar til å trykke»-kort)
- **Radene:** «+poeng»-kapsel som viser poengene du får (regnes i `Store.pts()`/`poengDeler()`, synker aldri mens oppgaven ligger), fylt grønn når oppgaven er hevet; trykk på kapselen = Hev/Demp. Liten skrift (`.subheadline`). Titler kuttes aldri – lange titler brytes (erstatter «maks to linjer»). Innstillingen «Første oppgave stor» finnes. (Vedtatt, Bygget 1.12.2026, Tor 12.12.2026, Nye poeng, Trykk på en rad 21.12.2026)
- **Prioritet:** bare Hevet, Normal og Dempet (`tasks.imp` 5/3/1) – ikke 1–5. (Prioritet)
- **Å huke av:** sirkelen fylles, suksesshaptikk, raden står ca. ett sekund og klapper sammen. Angre i boblen nederst i 3 sekunder. Spørsmålsboblen står samme sted, aldri samtidig. (Vedtatt, Spill og eksperimenter)
- **«Ny oppgave»** er uthevet nederst i søylen og åpner et lite ark. Ikke noe fast tekstfelt i lista. (Vedtatt, Bygget 1.12.2026)
- **Husarbeid-knappene** (oppvask, klesvask, søppel, fontene) ligger i verktøylinja/søylen som SF Symbols med systemets `.badge()`, og kan trykkes flere ganger samme dag. (Vedtatt, Husarbeid-knappene)
- **Åpen oppgave (21.12.2026):** se «GJELDER NÅ – Åpen oppgave (flyttet ordrett)» nederst.
- **«Ikke nå» (endret 21.12.2026, Tor: «stressende at jeg ikke vet hvor lenge»):** grå knapp som åpner en liten meny med vage valg: ✦ gjennomgangens forslag (`tasks.ikke_naa_forslag`), Noen dager (`ikkeNaaDato()`), En ukes tid, årstidsvalget (Etter jul / Etter nyttår / Etter påske / Etter ferien), Noen uker, På ubestemt tid, Velg dato. Boblen sier valget, ikke datoen; aldri «i morgen» eller ukedag. Sveip gir «Noen dager». «Legg bort» er tatt ut av ⋯. Ingen dag-båser og ingen «I morgen»-lister. Lista «Lagt bort» med grå «Kommer tilbake om N dager», grunnen først når den finnes, og «Hent tilbake». «Legg bort til en dato» for det som har en ekte dato. («Ikke nå», Grunnen i «Lagt bort»)
- **Flere valg (⋯):** Legg bort «Noen uker» eller «På ubestemt tid»; Stryk fordi «Var allerede gjort», «Ikke viktig», «Stemmer ikke» eller «Ikke lag flere sånne». «Det Claude har lært» ligger i Innstillinger og vises bare når den har innhold. Innstillinger: Lista, så Historikk (tre siste + Vis alle; husarbeid krysset av i lista står der også, også gjentatt, med «Angre»); «Standard prioritet» er fjernet. (Runde 19.12.2026) Sveip til venstre spør «Stryk fordi». (20.12)
- **Indre skjerm og Mac:** tre kolonner; se «GJELDER NÅ – Indre skjerm og Mac (flyttet ordrett)» nederst.
- **«Ring meg» (23.12.2026):** telefonsymbol på raden; se seksjonen «Ring meg» nederst.
- **Venter og «Gi til»:** én rad per person, den som skal purres øverst: hvem i fet · første setning, resten som punkter bak «Vis mer» (aldri grå tekstvegg), knappene «Har svart», «Purr senere» og «Ikke purr». «Gi til» (21.12.2026): Claude skriver et e-postutkast til personen i det stille (tasks.hjelp med gi_til, samme kø som «Lag utkastet»), oppgaven blir «Send utkastet til X: …», og når e-posten er sendt krysser databasen den av og legger saken under Venter (trigger `gjoreliste_gi_til_sendt`). Navnene kommer fra config `gjoreliste-personer`, aldri fra koden. (Venter, Gjort og «Gi til»)
- **Innbokser (tellere):** av som standard; slått på står de under gjøremålene, aldri øverst. Aldri hele bunken, og poeng bare én gang. (Tellere)
- **Spill og eksperimenter:** hvert spill er et eksperiment med Auto/På/Av og 👍/👎. Gull ×3, sorteringsrunde (Stryk / Ikke nå / Behold, flagget `tasks.sorteres`, merket viser høyst 20), widgeten «Dagsmålet» og merket på ikonet (antall igjen til dagsmålet, aldri hele bunken). Kombo er fjernet 18.12.2026; om kombo-nedtellingen i Dynamic Island også er borte, står ikke – sjekk koden. (Spill og eksperimenter, Nye poeng)
- **Widgeter:** når dagsmålet er nådd får stor og mellomstor widget den grønne poengtoppen og bonuskort. Widgeter og klokke kan kutte titler (trange flater); poengtallet krymper i stedet for å kuttes. (Grunnen i «Lagt bort», Tor 12.12.2026)
- **Varsel:** trykk åpner gjøremålet, ellers et infopunkt i arket til en åpen oppgave. (Trykk på et varsel)
- **Handlelista (21.12.2026, skisse 3A):** én rad «Handle N ting» øverst i Gjøremål, borte når lista er tom; åpner den felles lista. (Handlelista)
- **Del til Gjøreliste:** arket er som «Ny oppgave» med tittelen fylt ut, virker uten nett, og «Avbryt» lagrer ingenting. («Del til Gjøreliste», Designvalg fra feiljakten)

## Hva appen er for (Tor 30.11.2026)
- Gjøreliste skal være **leken og gamified**. Hovedpoenget er at Tor ser hvor mye han har fått gjort, og at **det store tallet går opp**. Det motiverer ham.
- Den skal være **hyggelig å åpne, ikke stressende**. Ingen store røde tall, ingen skremmende lister over alt som ikke er gjort.

## Vedtatt
- **Brikkene under poengtallet** (gjort, «+N andre», ukas beste – «dager på rad» er tatt ut 16.12.2026) står alltid på én lav linje og ruller sideveis – aldri stablet (Tor 1.12.2026).
- **Toppen (Tor 30.11 kl. 22:48):** Variant **A «Poengtavla»** er standard: hilsen, stort poengtall, «+N» som spretter opp ved avkryssing, tykk fremdriftsstripe, brikker for streak, antall gjort og rekord. Variant **B «Dagens strekning»** (tog som kjører mot dagsmålet, stasjon hver 25. poeng) skal kunne velges i Innstillinger. Når dagsmålet nås, blir toppen grønn med konfetti i begge variantene («alt etter målet er bonus»). Utkastene ligger i design-rapporten. Ikke gjør toppen mindre, og ikke slå den sammen med tittelen.
- **Radene viser bonuspoengene (+25), ikke 1–5-tallet** (Tor 1.12.2026: det mest dopaminvennlige). Viktighet 4–5 har fylt grønn kapsel, resten lys grønn. Trykk på kapselen for å endre viktigheten. Ingen rødt eller oransje.
- Gjøremål og husarbeid kan vises i hver sin liste eller samlet (innstilling `tody_samlet`). **Standard er hver sin seksjon på samme skjerm**: gjøremålene først, så husarbeid fra Tody under. Husarbeid må aldri fortrenge viktige gjøremål som e-poster som skal besvares. Husarbeid gir poeng til det store tallet.
- Husarbeid-knappene (oppvask, klesvask, søppel) ligger i verktøylinja og havner i søylen på Duo. De skal være SF Symbols med systemets `.badge()`, ikke bilder tegnet med `UIGraphicsImageRenderer`.
- «Ny oppgave» er uthevet nederst i søylen.
- Å huke av: sirkelen fylles med farge og gir suksesshaptikk, raden blir stående ca. ett sekund, så klapper den sammen. Angre i 3 sekunder (Tor 7.12.2026).
- Indre skjerm: sidepanel med lister (I dag, Gjøremål, Husarbeid, Lagt bort, Gjort, Venter, prosjekter), som Påminnelser. **Én rad «Gjort»** (`checkmark.circle`, antall gjort i dag): dagens gjort øverst, historikken per dag under – «Gjort i dag» finnes ikke lenger som egen side (Tor 13.12.2026, se seksjonen nederst). Venter og «Gi til …» i oppgaven: se seksjonen «Venter, Gjort og «Gi til» i appene».

## Siden sist (Tor 7.12.2026, skisse B)
- Når appen/nettsiden kommer fram og poeng har kommet fra andre apper eller enheter (Regnskap, Fiken-telleren, Brev, husarbeid, andre enheter), **teller tallet opp** fra der det sto, og **én grønn linje** under tallet sier «+214 fra Regnskap, Fiken og Brev mens du var borte». Fremdriftsstripa (og toget i «Dagens strekning») starter like langt nede som tallet og går opp sammen med det (Tor 7.12.2026). Ikke noe eget kort eller feiring.
- Neste gang appen kommer fram (uten nye poeng) blir linja en brikke «✨ Siden sist +214» blant de andre brikkene, resten av dagen.
- **Hvilke oppgaver (Tor 15.12.2026, skisse B):** samtidig står oppgavene som ga poengene øverst i lista (over Gjøremål) som avkryssede rader på lys grønn bunn: grønn hake, tittelen, kilden i grått under (Påminnelser, Regnskap, Brev, husarbeid …) og «+N» i grønn kapsel. De står til tallet har tellet opp, og klapper så sammen én og én (ca. 0,45 s mellom), som når Tor krysser av selv. Trykk åpner oppgaven. Vises én gang per «siden sist». Likt på iPhone (begge skjermer), Mac og nettsiden (`SidenSistKort` i SpillViews.swift, `sidenKort()` i nettsiden).
- «Sett» huskes per enhet (UserDefaults/localStorage): alt som hadde gitt poeng i dag da appen sist var framme. Felles logikk i `Spill.swift` (`SidenSist`, `sjekkSidenSist`, `merkSidenSistSett`), nettsiden har den samme.

## Ikke gjør
- Ikke vis rødt, «forsinket i X dager» eller andre ting som lager dårlig samvittighet.
- Ikke fjern poengtallet eller gjør det mindre fremtredende uten Tors OK.

## Bygget 1.12.2026
- **Kompakt liste (Tor 1.12.2026, forslag A):** oppgavene i litt mindre skrift (`.subheadline`) og maks to linjer. Ingen fast tekstfelt i lista: «Ny oppgave» nederst i søylen åpner et lite ark (Retur = legg til, «Neste», «Gjort med en gang»). Toppen skal ikke endres.
- **Innstillingen «Første oppgave stor»** (`forste_stor`, forslag C): den viktigste står øverst under «Neste» med hele teksten i `.headline`.
- **Indre skjerm:** `NavigationSplitView` med tre kolonner som Påminnelser – sidepanel med poengtoppen og listene (I dag, Gjøremål, Husarbeid, Senere i dag, Lagt bort, Gjort, Venter, prosjekter med antall), oppgavene i midten med kilde og frist på radene og 5 flere før «Vis 5 til», oppgaven til høyre. Dra en oppgave til en liste i sidepanelet: I morgen/Senere utsetter, I dag/Gjøremål henter tilbake, Gjort huker av, et prosjekt flytter den. Tre kolonner bryter «partall kolonner»-regelen, men er bestilt av Tor. Nettsiden har det samme i et bredt vindu (≥ 1100 px).

## Mac (Tor 2.12.2026)
Mac-appen (`gjoreliste-mac/`) har samme designspråk tilpasset Mac: tre kolonner som Påminnelser (poengtoppen uendret og listene i sidepanelet | oppgavene | oppgaven), viktighet som «+poeng»-pille til høyre, høyreklikk-meny, sveip på styreflaten (venstre stryker, høyre «Ikke nå»), husarbeid-kjedene i verktøylinja, angre-boble nederst, menyer og hurtigtaster, innstillinger i ⌘,. Nye funksjoner på iPhone og nettsiden skal også inn på Mac.

## Spill og eksperimenter (Tor 3.12.2026)
Tor vil ha mer dopamin og teste hva som virker. Hver spillfunksjon er et eksperiment med tommel opp/ned (`Spill.swift`, `SpillViews.swift`, tabellen `spill_logg`), likt på iPhone, Mac og nettsiden:
- **Dagsmål «mer ut enn inn»:** det som kom inn i dag + 5 (8–20 oppgaver), gjort og strøket teller likt. Toppen er uendret i oppsett: stort poengtall og «poeng i dag», men linja under og stripa viser «N oppgaver til dagsmålet». Av = 100 poeng som før.
- **Ajour-dato** som brikke (🎯 «Ajour 21. des»), ut fra de siste sju dagene. Aldri det totale antallet åpne.
- **Gull ×3** (ca. 12 %) og **kombo** (3+ oppgaver med under 10 min mellom: +5 til +20) som bonus i angre-boblen. Bonusen lagres som en `wins`-rad (`spill-…`) og fjernes ved angre. I Auto er de på ca. 7 av 10 dager (fast per dag), så dager med og uten kan sammenlignes.
- **Sorteringsrunde:** kort for kort, 20 om gangen: Stryk til venstre, Ikke nå i midten, Behold til høyre (sveip eller piltaster). Knappen i verktøylinja/søylen har merke med antallet i runden (maks 20), aldri hele bunken.
- **Spørsmålsboblen** står der angre-boblen står (aldri samtidig), med 👍/👎, i 10 sekunder. Maks én gang per eksperiment per dag og tre om dagen.
- Innstillinger → «Spill og eksperimenter»: Auto/På/Av per eksperiment, med 👍/👎, «fortsatte innen 10 min» mot vanlig, og snitt på dager med/uten.
- **Widget «Dagsmålet»** (Tor 3.12.2026): låseskjerm rund (ring med antall unna), låseskjerm rektangel («9 av 14 unna», stripe, 🎯 ajour) og liten på hjemskjermen.
- **Kombo-nedtelling i Dynamic Island** (Live Activity): starter etter to oppgaver med under 10 minutter mellom, viser ×k og nedtelling til komboen ryker, og hva neste gir. Ingen varsler.
- **Brev** har poeng i samme system (Brev iOS 0.59 / Mac 0.24, se `brev-ios/README.md`): svar på e-post (`brev-svar-…`) teller som unna i dagsmålet her; arkiv og tom innboks er bare bonuspoeng.
- **Merke på ikonet** (Tor 5.12.2026): systemets røde merke på app-ikonet (iPhone) og i Dock (Mac) viser hvor mange oppgaver som er igjen **til dagsmålet** – aldri hele bunken – og forsvinner når målet er nådd. Nettsiden viser det samme som «(N) Gjøreliste» i fanen. Eget eksperiment (`merke`) med Auto/På/Av og 👍/👎; åpning av appen mens tallet står logges som «utløst», så «fortsatte» måler om det fikk ham i gang. Ingen varsler eller lyder.
- **Flagget for sorteringsrunden er `tasks.sorteres`**, ikke `needs_triage` (som er Claudes triage av det Tor skriver inn).

## Prioritet i stedet for viktighet 1–5 (Tor 3.12.2026)
- Bare tre nivåer: **Hevet** (↑), **Normal** og **Dempet** (↓). I oppgaven: to knapper, «↑ Hev» og «↓ Demp», ett trykk; trykk på den valgte igjen for normal. I raden: poengkapselen (fylt grønn når hevet), trykk for Hev/Demp. Langt trykk / høyreklikk: Hev og Demp. Mac: ⌥⌘↑ og ⌥⌘↓.
- Lagres i `tasks.imp`: dempet 1, normal 3, hevet 5 (gir 10, 30 eller 50 poeng i scoren). Gamle 2 og 4 er gjort om til 1 og 5.
- «Vis hvorfor»: hele teksten kan trykkes/klikkes, ikke bare pila.

## Nettbrettmodus – bare nettsiden (Tor 3.12.2026)
Tor bestilte en egen visning **bare for nettsiden** (`gjoreliste/`), til nettbrettet (Android, Chrome, liggende) som står foran ham. Unntak fra «nettside og app skal være like»: Tor ba uttrykkelig om at den bare skal finnes på nettsiden. Valgt: skisse **A «Kortvegg»** (design-canvas claude.ai/artifact/36JHLmM3uLqPQy4JtaxKMb).
- Stor grønn knapp «Nettbrettmodus» til høyre i fanelinja (skjult under 700 px). Valget huskes i nettleseren (`localStorage gl-nb`). «Vanlig visning» går tilbake.
- Venstre: poengtoppen (større tall, samme innhold), neste møte, de tre øverste husarbeidene som store knapper (trykk = gjort).
- Høyre: «I dag» med «Ny oppgave» (og «Sorter nye» når runden er aktiv), seks store kort i rutenett (to kolonner under 1000 px): hvor (Ved PC-en / På telefonen / Hjemme / E-post / Melding), tittel i maks tre linjer, poengkapselen og en stor sirkel å huke av. «Vis 6 til».
- Trykk på kortet åpner oppgaven i et ark over kortene (samme innhold som ellers). Ingen rødt.

## Forslag fra Claude – prøveprosjekt (Tor 3.12.2026)
Kolonnen `tasks.forslag` (liste) holder Claudes forslag til neste steg i en oppgave: legge en sak inn i et dokument, et e-postutkast, osv. Vises som «Forslag fra Claude» i oppgaven (grønn ramme, utkastet i en boks) med **Godkjenn/Avvis**. E-postforslag har **«Åpne som e-post»** (mailto) – Tor sender selv; Claude sender aldri. Godkjente dokumentforslag gjør Claude i neste kjøring (`config instruks-forslag`). Nettbrettkortene har merket «Forslag».
**Mangler i iPhone- og Mac-appen** (bevisst, prøveprosjekt på nettsiden først). Virker det, skal det inn der også.
Nettbrettmodus: oppgaven åpnes i et stort ark i nettbrettstil (stor tittel og tekst, store knapper Gjort / Ikke nå / Stryk / Hev / Demp, forslagene, «Flere valg» viser resten).

## Tellere i stedet for «Ta 10 e-poster» (Tor 7.12.2026)
Tor syntes telleoppgavene var feil: «Ta 10» når det bare var 8, poeng både per e-post og for oppgaven, 0 poeng hvis han tok noe annet, og ingen synlig framdrift. Kompromiss (canvas claude.ai/artifact/EmHfE83dSdPYQM3HTgtvXy):
- **Av som standard, under gjøremålene (Tor 7.12.2026 kl. 07:51):** «jeg vil åpne den og se listen over gjøremål». Slås på i Innstillinger → Lista → «Vis innbokser under gjøremålene» (`innbokser`); da står den under Gjøremål og Husarbeid, aldri øverst.
- Seksjonen **«Innbokser»** (opprinnelig over Gjøremål), én rad per innboks (tabellen `tellere`, view `tellere_vis`, `Tellere.swift`, `tellerBox` på nettsiden): ring med tallet, «8 igjen · 2 tatt i dag», stripe for dagens porsjon, «+N» poeng i dag, og «Tom innboks +20». Trykk på raden åpner Brev / Regnskap (Fiken på nettet på Mac og nettsiden).
- Tallet **teller ned av seg selv**: «Innboksene i Brev» er alle fire kontoene lagt sammen, telt hvert andre minutt (Edge `teller-innboks`, samtaler som i Gmail). Fiken-innboksen telles når Fiken-synken går. (Tor 7.12.2026: ikke bare kasserer.)
- **Aldri hele bunken** (regelen over): er innboksen større enn porsjonen (e-post 10, Fiken 5), teller ringen ned dagens porsjon («3 igjen i dag»). Når porsjonen er tatt: «Dagens porsjon er tatt», men hver ting gir fortsatt poeng.
- **Poeng én gang**: e-post gir poeng bare i Brev, som før (+30 for e-post med gjøremål, arkiv, svar, +25 for tom innboks) – Tor liker det systemet, så telleren gir ingen e-postpoeng. Fiken: +5 per vedlegg (wins `teller-…`) og +20 når innboksen blir tom. Tellerpoengene er bonus (teller ikke som «gjort» i dagsmålet), som arkiv i Brev.
- Kjøringene lager ikke lenger «Ta N …»-oppgaver for innboksene.

## Trinnvis hjelp fra Claude (Tor 7.12.2026)
`tasks.hjelp`: Claude legger inn trinn på oppgaver det kan gjøre for Tor (utkast, mottakere, tekst, bilde, send). I oppgaven: «Claude kan hjelpe», ett trinn per seksjon med bryter (av/på), valgene som rader med hake (flervalg der det passer), og knappen «Lag utkastet» + «Jeg gjør det selv». Bestilt hjelp gjøres av timesjekken; e-post havner i Brev (blå KI-knapp), Tor sender selv. Likt på iPhone, Mac og nettsiden (også nettbrettarket).

## Redigerbare felt skal se redigerbare ut (Tor 7.12.2026)
Tittelen i en åpen oppgave har en liten blyant (SF Symbol `pencil`, tertiær farge) som forsvinner mens du skriver; notatfeltet heter «Legg til notat» når det er tomt. Mac: tittel og notat er felt som på iPhone (før bare tekst). Nettsiden: klikk på tittelen i en åpen oppgave for å endre (✎ og lys bakgrunn ved pekeren).

## Tor 12.12.2026 (designgjennomgangen)
- **Aldri rødt** – heller ikke dagens dato i ukeoversikten eller frister. Påminnelser skal være hyggelige. Dagens dato: appens grønne og fet. Frister: grått.
- **Titler kuttes aldri** (Tor valgte skisse C, erstatter «maks to linjer» fra 1.12): lange titler brytes over flere linjer. Claude skriver korte titler som beholder det som skiller oppgaven, og høyst én grå linje når det finnes noe ekstra.
- **Ikke flere dag-båser.** Tor liker ikke å sette ting til «i dag» eller «i morgen» – døgnet hans er ikke så firkantet. Foreslå ikke egne «I morgen»-lister. Løst samme dag med «Ikke nå», se under.
- **Bygget 12.12.2026 (iPhone 1.5.19, Mac 1.1.15, nettsiden):** titlene i listene brytes over så mange linjer de trenger (også kortene og husarbeid-knappene i nettbrettmodus, som før hadde maks tre linjer). Dagens dato i ukeoversikten og «i dag» under Kommende er grønn og fet. Frist «i dag» på nettsiden er grønn, «snart» grå. «Reise» i ukeoversikten er nøytral grå (var rød). Rødt står bare igjen på «Stryk» og på ekte feilmeldinger. Widgeter og klokke kutter fortsatt titler (trange flater). Oransje («viktig», vakt, flamme, prikk på husarbeid) er ikke endret – Tor avgjør («I morgen»-knappene er borte, se «Ikke nå» under).
- **Slipp på «Husarbeid» og «Senere i dag»** godtas ikke (kan ikke flytte en oppgave dit).

## «Ikke nå» – Tor valgte skisse A (12.12.2026 kl. 12:45)
iPhone 1.5.20, Mac 1.1.16 og nettsiden. Erstatter alt som het «I morgen», «Mandag» og «Om en uke».
- **Én knapp: «Ikke nå»** (nøytral grå, aldri oransje) ved siden av «Gjort» i oppgaven, i sveip til høyre, i langt trykk/høyreklikk, i sorteringsrunden (Stryk / Ikke nå / Behold), i nettbrettarket og i varselet. Mac: ⌘T.
- **Appen velger dagen selv:** den dagen blant de neste 2–6 dagene som har færrest bortlagte oppgaver (ved likt: den tidligste). Én funksjon: `ikkeNaaDato()` i `Score.swift` (og i `index.html`); `Store.ikkeNaa(_:)` bruker den. Kolonnen `snooze` (dato) som før.
- **Boblen sier «Lagt bort.» + Angre.** Datoen vises aldri som «i morgen» eller ukedag i knappen eller boblen.
- **Lista «Lagt bort»** erstatter «I morgen» og «Senere» i sidepanelet (indre skjerm, Mac, nettsiden): nærmeste først, ingen dag-overskrifter, bare en grå «Kommer tilbake om N dager». Ytre skjerm og smal nettside: én rad nederst, «Lagt bort» med antall, som åpner samme liste.
- **«Hent tilbake»** står på raden i «Lagt bort» (knapp, sveip, langt trykk) og i stedet for «Ikke nå» i oppgaven.
- **«Legg bort til en dato»** i oppgaven: bare datovelgeren og «Legg bort til valgt dag», for det som har en ekte dato.
- Gjentakende oppgaver og annet som setter `snooze` selv, virker som før.

## Funksjonsgjennomgangen, runde 2 (Tor 12.12.2026)
iPhone 1.5.22, Mac 1.1.18 og nettsiden.
- **Lenker i notatet:** i en åpen oppgave står hver nettlenke i notatet som egen rad rett under notatfeltet (link-symbol, domenet og kort sti, grønn) mens notatet ikke redigeres. Trykk åpner lenken; trykk i notatet redigerer som før. Nettsiden: lenkene i notatteksten er klikkbare. Felles visning `NotatLenker` i `Tellere.swift`.
- **Innbokser:** raden har en liten grønn «Åpne Brev» / «Åpne Fiken» til høyre når noe er igjen (som nettsiden). Hele raden er fortsatt knappen.
- **Mac har «Dagens strekning»** som iPhone og nettsiden; velges i Innstillinger → Lista → «Toppen» (samme innstilling, `topp`). Det store tallet er like stort i begge.
- **Logg ut / Legg til konto med usendte endringer:** valgboks uten tittel med «Send endringene først, så …» og «… og forkast N endringer». Uten usendte endringer: som før. (Mac viser valgboksen som varsel og har derfor en kort tittel.)
- **Nettsiden:** blokken for møtesaker med sakstype og «Mitt standpunkt» er fjernet – standpunkt hører hjemme i Møter. Møter med saker vises som vanlig møteblokk.

## «Sett tilbake» – skisse 5 valgt av Tor 12.12.2026
iPhone 1.5.23, Mac 1.1.19 og nettsiden.
- I en gjort eller strøket oppgave (åpnet fra søk eller «Gjort») står den grå linja «Gjort»/«Strøket», og til høyre på samme linje en liten grå knapp **«Sett tilbake»** (`arrow.uturn.backward`). Trykk gjør oppgaven åpen igjen, lukker arket og viser boblen «Tilbake i lista.» med Angre.
- Samme valg i langt trykk/høyreklikk på radene i «Gjort» (der heter det «Angre», som på nettsiden) og på søketreff som er gjort eller strøket.
- Én funksjon: `Store.settTilbake(_:)` (nettsiden: `settTilbake(id)`, som «Angre» i Gjort-fanen også bruker). Poengene og rekken regnes ut fra oppgavene og går tilbake av seg selv; bonus fra gull/kombo blir stående.
- Gjentakende oppgaver har ikke knappen: de blir aldri «gjort», de får bare ny dato og en linje i loggen.
- Nettsiden: radene i «Gjort i dag» (bredt vindu) kan nå klikkes og åpner oppgaven til høyre, der knappen står.

## «Del til Gjøreliste» – skisse 8 valgt av Tor 12.12.2026
iPhone 1.5.24. Mac fra 1.1.23 (se nederst). Nettsiden har den ikke.
- **Gjøreliste står i systemets Del-ark** (Safari, Brev, Bilder, Notater): en lenke, en tekst eller et bilde blir en oppgave.
- **Arket er som «Ny oppgave»:** tittelfeltet er fylt ut med sidens tittel eller første linje av teksten og kan rettes. Under står én grå rad med `globe` og domenet. «Avbryt» og «Legg til» i navigasjonslinja; retur legger også til. Ingen andre felt.
- **Lenken blir første kilde** under «Hvor kommer dette fra» i oppgaven (`src`, k = «delt»). Lengre tekst går i notatet. Bilder: bare filnavnet i notatet (første versjon), selve bildet tas ikke med, og tittelfeltet står tomt med tastaturet oppe.
- **Virker uten nett og innlogging:** utvidelsen legger oppgaven i en kø i app-gruppa (`Shared.addDelt`), og appen lager den gjennom den vanlige køen neste gang den åpnes (`Store.hentDelte()`). Oppgaven er som en du har skrevet selv (`origin` = ios): rett i innboksen, ikke i sorteringsrunden.
- «Avbryt» lagrer ingenting. Ingen angre-boble i Del-arket (systemet lukker det); oppgaven kan strykes i appen.
- Kode: målet `GjorelisteDel` (`no.sparhell.gjoreliste.del`), `GjorelisteDel/DelViewController.swift`, `GjorelisteDel-Info.plist`, `GjorelisteDel.entitlements`.

## Designvalg fra feiljakten – Tor sa ja 12.12.2026
iPhone 1.5.29, Mac 1.1.23.
- **«Viktig» er grønn** (`accent`), ikke oransje: stjerna og ordet «viktig» på radene, på Mac og iPhone. Nettsiden har fortsatt gul `--star` (ikke endret i denne omgangen).
- **Gjøreliste står i Del-menyen på Mac** (Safari, Notater, Mail osv.), som på iPhone: lite ark som «Ny oppgave» i Mac-appen – tittelen fylt ut, grå lenkerad med `globe`, «Avbryt» og «Legg til» nederst (Esc / Retur). Samme kø og modell som iPhone (`GjorelisteDel/DelModell.swift`, `Shared.addDelt`); Mac-appen lager oppgaven når den kommer fram. Målet `GjorelisteMacDel` (`no.sparhell.gjoreliste.del`, samme ID som iPhone-utvidelsen), og Mac-appen har fått app-gruppa `group.no.sparhell.gjoreliste`.
- **Innboks-tellerne** har den synlige knappen «Åpne Brev» / «Åpne Fiken» til høyre på raden på iPhone og Mac (fantes alt i `Tellere.swift`, delt kode).
## Vedlegg og lenkerader – designvalg fra feiljakten, punkt 6 og 7 (Tor 12.12.2026)
iPhone 1.5.29, Mac 1.1.23 og nettsiden.
- **Lenker i notatet** (erstatter punktet i «Funksjonsgjennomgangen, runde 2»): hver nettlenke står som egen trykkbar rad under notatet: lenkesymbol, «domene – kort sti» (som «fiken.no – kjøp 123») og › til høyre. Notatteksten står som før. Nettsiden har nå de samme radene (lenkene i teksten er fortsatt klikkbare).
- **Vedlegg (bilde eller PDF):** rett under tittelen en rad med små knapper, én per vedlegg, med PDF-symbol (`doc.richtext`) eller bildesymbol (`photo`) og navnet («kvittering», «bilde»). Trykk åpner vedlegget (Kikk på iPhone/Mac, ny fane på nettsiden). Sist i raden en liten grå «Legg ved» (binders): Bilder eller Filer på iPhone og Mac, filvelger på nettsiden. Langt trykk / høyreklikk på et vedlegg: «Fjern vedlegget fra oppgaven», med Angre i boblen.
- Bilder lagres som JPEG (høyst 2400 punkter), PDF som de er. PDF-er får filnavnet som navn (uten endelse og bindestreker), bilder heter «bilde», «bilde 2» osv.
- Lagring: privat Storage-bøtte `gjoreliste` (bare eier), stien `<oppgave-id>/<uuid>.pdf|jpg`, og kolonnen `tasks.vedlegg` = `[{n, sti, type: "pdf"|"bilde"}]`. Felles visning `VedleggRad` i `Tellere.swift`, `Store.leggVed`/`fjernVedlegg`, `API.lastOpp`/`hentFil`; nettsiden `vedleggBox`.

## Venter, Gjort og «Gi til» i appene – skisse 2026-12-12-fg-gjoreliste-07, Tor sa Ja 13.12.2026
iPhone 1.5.35, Mac 1.1.30. Nettsiden hadde det fra før og er forbildet.
- **Sidepanelet «Lister»** (indre skjerm og Mac), under «Gjort i dag»: **«Venter»** (`person.2.wave.2`, antall til høyre, undertekst «2 · purr i dag» når noen skal purres) og **«Gjort»** (`clock.arrow.circlepath`, undertekst «Hele historikken»). Ytre skjerm: radene nederst sammen med «Lagt bort» (Venter bare når noe venter). Mac: ⌘7 og ⌘8.
- **Venter:** én rad per person, den som skal purres først øverst: navnet (med «(gitt av deg)» for oppgaver du har gitt bort), hva det gjelder, «purr nå» (grønn) eller «purr man 16.12» (grå) til høyre. Knapper på raden: «Har svart» (uthevet) og «Purr senere» (+3 dager); for oppgaver gitt bort «Ferdig» og «Tilbake til meg». Samme handlinger i sveip og langt trykk/høyreklikk, med Angre i boblen.
- **Gjort:** linje med «N ting gjort i dag» og «poeng siste 7 dager · beste dag før i dag», så én seksjon per dag («I dag · 120 poeng», «fre 12.12 · 85 poeng») med alt som er gjort, strøket (gjennomstreket), svart på, gjentatt og ekstrapoeng («ekstra · kilde»). «Angre» på raden der nettsiden har den (gjort, strøket og «svarte» – ikke gjentakelser og ekstrapoeng).
- **«Gi til …»** (`person.crop.circle.badge.arrow.forward`) ved «Ikke nå» i oppgaven: meny med navnene fra config `gjoreliste-personer` (hentes etter innlogging, aldri i koden). Oppgaven forsvinner fra lista og ligger under Venter; boblen sier «Gitt til X. Ligger under Venter, og jeg minner deg på <dag>.» med Angre.
- Ikke med (som bestilt): Datoer, Notater, Bakgrunn, Prosjekter-fanen og «Forslag fra Claude». Purringene som nettsiden viser i «Nå»-lista («Purr X», «Sjekk med X») er ikke lagt inn i appens hovedliste.

## «Gjort i dag» og «Gjort» slått sammen til én side – Tor 13.12.2026 («Ja slå sammen gjort og gjort i dag»)
iPhone og Mac (kommer med i neste bygg). Regelen «aldri samme side to ganger».
- **Én rad «Gjort»** i sidepanelet «Lister» (indre skjerm og Mac) og nederst på den ytre skjermen, der «Gjort i dag» sto. Symbol `checkmark.circle` (det appen bruker for «Gjort» ellers; `clock.arrow.circlepath` er «Purr senere» i Venter). Antallet til høyre er det som er gjort i dag. Å slippe en oppgave på raden huker den av, som før.
- **Siden:** «I dag · N poeng» øverst med alt som er gjort i dag (det «Gjort i dag» viste), og under den linja «N ting gjort i dag · X poeng siste 7 dager · beste dag før i dag: Y». Tomt: «Ingenting gjort ennå i dag. Den første gir poeng.» Så én seksjon per tidligere dag med poeng.
- **Handlingene er de samme som før:** trykk (iPhone) eller klikk (Mac) på en gjort eller strøket oppgave åpner den, med «Sett tilbake» i arket/til høyre. «Angre» på raden og i langt trykk/høyreklikk setter tilbake (samme funksjon som «Sett tilbake»). Svar, gjentakelser og ekstrapoeng kan ikke åpnes.
- **Mac-snarveier:** ⌘6 Gjort, ⌘7 Venter. ⌘8 er borte (ingen hull).
- Nettsiden er ikke endret: der er «Gjort» en fane, og «Gjort i dag» en liste i sidepanelet i nettbrettmodus.

## Husarbeid-knappene kan trykkes flere ganger (Tor 14.12.2026)
- Et steg som er gjort (f.eks. Oppvask → «Ta ut»), låses ikke. Nytt trykk starter en ny runde, så alt gjort i løpet av dagen kan hurtigregistreres. Sperre mot dobbelttrykk i 1,5 sekunder. Gjelder iPhone og Mac (nettsiden har ikke kjedeknappene).

## «Flere valg» – skisse B valgt av Tor 15.12.2026
iPhone 1.5.43, Mac 1.1.38 og nettsiden. Tors måte å sortere (triage) på.
- **Tre prikker** (`ellipsis`, grå, ingen tekst) til høyre for «Ikke nå» og «Gi til» i oppgaven. Apples egen meny (`FlereValgMeny`/`FlereValgInnhold` i `Tellere.swift`). Samme innhold under «Flere valg» i langt trykk / høyreklikk. Nettsiden: ⋯-knapp som folder ut samme liste (også i nettbrettarket).
- **Legg bort:** «Noen uker» (fire uker) og «På ubestemt tid». Lagres i `lang_bort`/`lang_til` (+ `snooze`; ubestemt = 9999-12-31). Teller som unna i ajour-datoen den dagen, som ny den dagen den kommer tilbake (eller hentes tilbake), og er ikke en åpen oppgave mens den er borte. I «Lagt bort» står «På ubestemt tid» eller «Kommer tilbake om N dager». Ikke for gjentakende.
- **Stryk fordi:** «Var allerede gjort» (= Gjort), «Ikke viktig», «Stemmer ikke», «Ikke lag flere sånne» (`stryk_grunn`). Boblen: «Strøket.» (+ «Lager ikke flere sånne.») med Angre. Sveip til venstre stryker uten grunn som før.
- **«Det Claude har lært»** i Innstillinger (Mac: fanen «Lært», nettsiden: under innstillingene): Claudes snevre regler fra «Ikke lag flere sånne» (config `gjoreliste-laert`), med «Glem» + angre. Gjelder bare nye oppgaver.
- **Rettet 15.12.2026 (iPhone 1.5.44):** med fire knapper ble «Gjort» og «Ikke nå» brutt bokstav for bokstav på den ytre skjermen. På iPhone ligger «Gi til» nå øverst i ⋯-menyen (seksjonen «Gi til» med navnene), og knappetekstene brytes aldri (`fixedSize`). Mac og nettsiden har plass og beholder «Gi til» som egen knapp. «Hev»/«Demp» brytes heller ikke lenger.
- **Rettet 15.12.2026 (iPhone 1.5.48):** `fixedSize` alene gjorde Gjort/Ikke nå/⋯ og Hev/Demp til sirkler og ovaler uten tekst. Nå `ViewThatFits`: én linje når det er plass, ellers Gjort øverst og Ikke nå + ⋯ under; Hev/Demp under ordet «Prioritet». Teksten brytes eller kuttes aldri.


## Gjøremål og andre ting (Tor 16.12.2026)
- Den grønne boksen «Dagsmålet er nådd!» viser ikke lenger «dager på rad» og «ny ukerekord». I stedet: «X gjøremål gjort og Y andre ting».
- «Andre ting» er alt fra de andre appene som ikke er gjøremål: svar og arkiverte e-poster i Brev, føringer i Regnskap, vedlegg tatt fra Fiken-innboksen (tabellen `wins`, ikke spill-, chore- eller brev-tom-). «Arkiverte 41 e-poster» teller 41. De blir aldri oppgaver i lista og gir poeng som før.
- Brikken «+Y andre» står ved siden av «X gjort» når dagsmålet ikke er nådd. Flamme-brikken (dager på rad) er fjernet.
- Samme på iPhone, Mac og nettsiden (`andreTing`/`gjortLinje`).

## Grunnen i «Lagt bort» (Tor 17.12.2026)
- Kjøringene skjuler oppgaver som ikke kan gjøres ennå (bursdag, noe som åpner seg senere, venter på andre) og skriver en kort grunn i `tasks.snooze_grunn`.
- I «Lagt bort» står grunnen først på den grå linja: «Bursdagen er 16.1. Den kommer tilbake om 30 dager.» Uten grunn: som før.
- Grunnen tømmes av en databasetrigger når `snooze` endres uten at grunnen endres (Ikke nå, Hent tilbake, ny dato). Ingen ny side, ingen ny knapp. Samme på iPhone, Mac og nettsiden (`lagtBortTekst`).

- **Widgeten når dagsmålet er nådd (Tor 17.12.2026, skisse A):** stor og mellomstor hjemskjerm-widget får den grønne poengtoppen fra appen («Dagsmålet er nådd!», stort poengtall, «N gjort · Ajour»). Oppgavene under blir bonuskort: mykt grønt kort, stiplet grønn sirkel, symbol for stedet (telefon, PC, hjemme) med minutter, og «+poeng»-pille. Titlene er uendret. Før målet er nådd ser widgeten ut som før. Poengtallet i ringen krymper i stedet for å kuttes med «…».

## Nye poeng, Hjemme-ringen, «Dagens hjemmeting» og «Klar til å trykke» (Tor 18.12.2026)
- **Poengene på radene** = poengene du får: halve scoren (prioritet 5/15/25, frist 0–10, Claudes høyeste hast 0–10) + 1 poeng annenhver dag den har ligget, uten tak, alltid heltall. Synker aldri mens oppgaven ligger. Husarbeid: 15 + min/3 (maks 25). Regnes i `Store.pts()`/`poengDeler()` (appene) og `ptsTask()`/`poengDeler()` (nettsiden); visningen `poeng_logg` har samme regning.
- **Hjemme-ringen** står til høyre for det store tallet (Poengtavla og Dagens strekning), hvit nederst til høyre i den grønne «Dagsmålet er nådd»-boksen. Egen ring – e-post kan ikke fylle den. Tallet og stripa er like store som før.
- **«Dagens hjemmeting»** står øverst (over Gjøremål) med 2–3 husarbeid til ringen er full, og forsvinner da. Husarbeid-seksjonen nederst er borte; hele lista ligger i sidepanelet og i raden «Husarbeid» nederst på den ytre skjermen.
- **«Klar til å trykke»**: ett kort etter de tre første gjøremålene, aldri egen meny. Grønn ramme, «Klar til å trykke · ligget N dager», tittelen (trykk = åpne), utkastet på to linjer (trykk = hele), én hovedknapp (Purr, Ring, Åpne eller Godkjenn) og ⋯ med resten. Kan rulles forbi som en vanlig rad.
- **Kombo er fjernet** og står ikke i innstillingene.
- **Tor ser bare hovedlista (Tor 18.12.2026):** han har aldri åpnet husarbeidslista, «Lagt bort» eller prosjektlistene. Det han skal velge mellom, må stå i hovedlista. Derfor har «Dagens hjemmeting» knappen «Vis N andre», som blar videre i husarbeidet på samme sted. Legg aldri noe viktig bare i sidelister eller menyer.
- **Del opp i steg og kortet, versjon 2 (Tor 18.12.2026, skisse v2/v3):** kortet «Klar til å trykke» har sirkel (krysse av), tittel, +poeng, to likestilte knapper med ferdige handlinger fra Claude (knappeteksten kan komme fra Claude), en grå linje med hva forslagene bygger på, og ⋯ med Gjør noe annet, Åpne oppgaven, Lagre i Kontakter, Del opp, Legg bort noen uker og Stryk. «Del opp» bruker oppdelingen Claude har laget på forhånd (forslag type del_opp): stegene blir oppgaver med en gang (kjede_id/steg/steg_av), bare det laveste åpne steget vises – i kortet, med «Steg 1 av 3» som viser resten rett under. Stegene arver alder (liggepoeng), prioritet, hast og frist. «Gjør noe annet» er et lite ark med ett tekstfelt; teksten blir oppgaven og Claude gjør den klar.
- **«Si noe om denne» (Tor 18.12.2026, skissen gjoreliste_si_noe_om_oppgaven):** et fritekstfelt nederst i kortet og øverst i en åpen oppgave (erstatter «Gjør noe annet» i ⋯). Tor skriver eller dikterer; en spinner og en stripe viser «Claude ser på det» (Opus, 10–20 s); så kommer 2–3 valg (skriv om, del opp, nye forslag, legg bort, stryk, gjort, ny oppgave) som trykkbare rader. Trykk = det skjer med en gang, med Angre. «Ingen passer – skriv igjen» setter teksten tilbake i feltet. Feil vises som linje med tjeneste og «Prøv igjen». Edge-funksjonen `gjoreliste-si`, loggen `gjoreliste_si`.
- **«Si noe om denne» i bakgrunnen og «lootbox light» (Tor 18.12.2026, interaktiv skisse gjoreliste_si_noe_lootbox_light):** sendt tekst går til Claude i bakgrunnen; han kan jobbe videre. Raden (og kortet) er låst grønn, sirkelen er en spinnende grønn ring og under tittelen står «Claude jobber med den». Klart: ringen spretter til en grønn gave, raden rister lett to ganger, telefonen gir et dunk, og merket sier «3 valg klare». Trykk på raden åpner boksen med et glimt; valgene glir inn ett og ett. Trykk et valg = det skjer, valget får grønn hake og boksen står (flere valg kan tas; valg som ikke lenger gir mening forsvinner). Sveip et valg til siden = bort (ingen hjelpetekst om det – det er logisk, Tor). «Fortell mer» (aldri «Nei, det er ikke det» – nøytralt språk, Tor) åpner feltet med forrige runde som kontekst. «Ferdig» lukker boksen med en animasjon. Animasjonene spilles én gang per runde (ikke på nytt når lista tegnes om). Ingen lyd, ingen konfetti.

## Flere «Klar til å trykke»-kort og ✦ (Tor 18.12.2026, skisse godkjent)
- Opptil fire kort i Gjøremål, spredt etter rad 3, 6, 9 og 12. Aktive steg først, så de eldste som er klare. Kortets oppgave står ikke også som rad.
- Klare oppgaver uten kort får et lite grønt ✦ (sparkles) etter tittelen – vink om at de kommer som kort når du har tatt en av de andre.
- Lista viser 12 om gangen (var 5), «Vis 5 til» som før.
- Knappene i kortet brytes aldri over to linjer: får de ikke plass side om side, står de under hverandre (ViewThatFits). Claude skriver knappetekster på ett–to korte ord.
- ⋯-menyen i kortet har ikke «Åpne oppgaven» – trykk på kortet åpner den.
- **Rettet 18.12.2026 (iPhone 1.5.70) – femte gang samme feil:** knappene i «Klar til å trykke»-kortet ble høye piller med bare hake, fordi de var `Label(...)` i `.bordered` (samme feil som 15.12, rettet da med `KnappEtikett` i Gjort/Ikke nå/Hev/Demp – kortet ble laget senere og brukte Label igjen). **Regel: alle knapper med ramme i Gjøreliste bruker `KnappEtikett`, aldri `Label`.** Sorteringsrunden (Stryk/Ikke nå/Behold) og «Sett tilbake» er rettet i samme omgang. `feil-sjekk.py --nye` stopper nå nye `Label` i knapper med ramme (kategori label-knapp).
- **Knapperaden i klar-kortet (Tor 18.12.2026):** ⋯ står oppe i overskriften («Klar til å trykke · …», til høyre). Knappeteksten har samme størrelse som oppgavene (subheadline), ikke større. Symbol bare når det sier noe (konvolutt, telefon, kompass) – ingen hake på «annet». Claude skriver knappetekst med vanlige ord, verb + ting, aldri bilder eller påfunn («Skriv spørsmålene», ikke «Lag huskelapp»); de to deler rundt 24 tegn, men klar tekst går foran kort. Ingen vannrett dragging (det som er utenfor kanten er usynlig, og en halv knapp ser avkuttet ut) – får de ikke plass, står de under hverandre.

## Runde 19.12.2026 (Tor, skisse A valgt)
- **Toppen:** ingen hilsen («God dag» o.l.) på Poengtavla, og Dagens strekning viser bare «N gjort». Ukas beste er ikke lenger en brikke: trykk på det store tallet viser den i en liten boble (Mac: klikk, nettsiden: angre-boblen). Brikkene står på én linje som **aldri** ruller sideveis: er det trangt, kortes tekstene («5» i stedet for «5 gjort», «24. des» i stedet for «Ajour 24. des»). Ajour har en liten pil: grønn ned når datoen kommer nærmere enn for tre dager siden, grå opp når den flytter seg fram (aldri rød). Datoene lagres per dag på enheten.
- **Innstillinger:** Lista uten forklaringstekst, så **Historikk** (de tre siste – husarbeid-trykk og valgene i «Claude foreslår» – og «Vis alle»), så Hvor mye teller osv. «Standard prioritet» er fjernet (poengene styrer det). «Det Claude har lært» vises bare når den har innhold. Mac: fanen «Husarbeid» heter Historikk og viser samme liste. Valgene lagres i tabellen `gjoreliste_hendelser`.
- **«Claude foreslår»:** valgene glir inn bare første gang (`siVist`); boksen lukker seg ikke av seg selv – Tor trykker Ferdig; et valg som legger bort, stryker eller krysser av, lar oppgaven stå i lista til Ferdig (`siHold`). Sveip bort et valg er en UIKit-pan som bare starter sideveis (DragGesture stjal den loddrette rullingen). Enter-tasten heter Send og sender; når feltet får fokus, rulles oppgaven helt opp.
- **«(Tody)»** i titler vises som et lite hus-ikon; raden prøver én linje, så litt mindre skrift, så bryting – aldri «…».
- **Husarbeid-menyen (søppel o.l.):** alle stegene i ett rutenett med lik avstand (`ChainGrid`), bonuslinjene under. Aldri sideveis rulling i menyen.
- **Lagt bort ut av lista** (Ikke nå, Legg bort til en dato, noen uker/ubestemt) teller som én oppgave i dagsmålet og gir en tredjedel av poengene, én gang per oppgave per dag, ikke når den bare flyttes én dag. Angre tar poengene bort. Teller ikke i ajour.
- **Varsler:** ingen push for nye gjøremål fra e-post (epost-live).

## Runde 2, 19.12.2026 (Tor, skisse godkjent med «gå videre med at et trykk åpner tekstfeltet»)
- **Lista** beholder grå bunn med hvite bokser (gruppert liste). Prøvd som hvit liste helt ut i kantene 19.12.2026 og trukket tilbake samme dag – Tor: «tung og firkantet», toppen uten luft, ingen skille mellom listene. **Ikke prøv `.listStyle(.plain)` igjen.**
- **Trykk på en oppgave** i lista på den ytre skjermen: «Si noe»-feltet spretter ut under tittelen, med fokus; ⓘ ved feltet åpner hele oppgaven. Indre skjerm og Mac: trykk åpner oppgaven ved siden av som før. Feltet er aldri synlig hele tiden i lista eller kortet. Enter = Send; feltet tømmes, tastaturet lukkes og «Claude jobber med den» vises med en gang.
- **«Claude foreslår»** har ingen egen boks: valgene er rader med tynne skillelinjer inne i det grønne kortet, valgt = hake og grønn tekst. Kortet står til Ferdig etter hvert valg (`siHold`).
- **Toppen:** linja ved tallet sier «5 av 23 oppgaver» (dagsmålet) i stedet for brikken «5 gjort». «Siden sist» forsvinner heller enn å kortes når det er trangt; «Ajour» beholder ordet.
- **Hjemme-ringen** teller bare husarbeid krysset av i lista – ikke hurtigknappene (oppvask, klesvask, søppel) eller Tody-oppgavene et kjedesteg krysser av. Dagsmål og poeng uendret.
- **Søylen:** Innstillinger er et tannhjul i egen kapsel øverst; husarbeidsknappene samlet i én kapsel under. Ikonene er grønne (Tor: de hører til appen).
- **Ark** lukkes med systemets lukkeknapp (`Button(role: .close)`), ikke «Ferdig» som tekst.
- **Historikk:** tiden under teksten; valg fra «Claude foreslår» har «Angre» (oppgaven tilbake slik den var, ny oppgave strøkes). Lagres i `gjoreliste_hendelser.angre`.
- **Lagt bort:** «Hent tilbake» står på linja under tittelen ved «Kommer tilbake om …», så tittelen får bredden.
- **Venter:** knappene bruker `KnappEtikett` (Label i knapper med ramme ble tomme piller – sjette gang).
- «Innlogget som …» er tatt ut av lista; kontoen står under Kontoer i Innstillinger. Ikke innlogget: tydelig linje som før.
- **Husarbeidsmenyen (19.12.2026, rettet):** rutenettet fra runde 1 er borte (regnet feil i menyen). To oppsett, valgt i Innstillinger > Lista > «Husarbeidsmenyen»: *Vannrett* (én rad, like knapper 76 pt, ingen rulling) og *Loddrett* (smal kolonne, én lav rad per steg). Menyen åpner seg til venstre for søylen (`arrowEdge: .trailing`), og nytt trykk på ikonet lukker den.
- **Dagens hjemmeting (19.12.2026, skisse A):** raden «Vis 3 andre» er borte; stokke-knappen (`shuffle`) står helt til høyre i overskriften. Brikkene (Ajour, Siden sist) blir på sin egen linje under stripa – ikke slå dem sammen med overskriften (prøvd i skisse, Ajour hoppet). Tody-titler skrives «Gjøremål · rom (Tody)» så de får plass på én linje; rommet vises grått. Regelen står i instruks-time og instruks-brief (og epost-live).

## Runde 3, 19.12.2026 (etter kjøreturen)
- **Hjemme-ringen:** større (70 pt), uten ordet «Hjemme» under – huset og «2/3» i midten (skisse A).
- **Ringeknapp (skisse B):** når du trykker på en oppgave og feltet spretter ut, står «Ring Navn · nummer» og nettsideknapper over feltet. Navn og nummer vises alltid, så Tor ser at det er rett kontakt før han trykker. Claude legger bare inn ring-forslag med nummer fra Tors kontakter eller en kilde han har bekreftet.
- **Avtale og kollisjon:** oppgaver med `tasks.avtale` viser uka (ma–sø) fra Tors egne kalendere øverst i oppgaven, og hendelsene som kolliderer med «Behold». Den andre strykes over, «Angre» tar valget tilbake. Claude lager utkast til å flytte den.
- **Tastaturet:** «Lukk tastaturet» over tastaturet (søylen kan ikke nås mens det er oppe). Tomt felt lukkes når det mister tastaturet.
- **Toppen:** «+N andre» med grønn hake; Ajour viser = når datoen står stille.

## Ønskene fra 19.12.2026, bygget 20.12.2026 (Tor: «bygg alt som står der»)
- **Datoforslag i ukevisningen:** setter Claude `tasks.avtale.forslag_dato` (og `forslag_tekst`), får dagen en grønn ramme i uka, og under uka står datoen («Tirsdag 5. januar», aldri «i morgen») med hva den gjelder og knappen «Godta». Godtatt: «Angre» og grønn linje «Claude lager e-postutkastet». `avtale.godtatt` lagres; kjøringen (instruks-time) lager Gmail-utkastet og legger det som forslag på oppgaven. Likt på iPhone, Mac og nettsiden.
- **Sidemarg (test), bare iPhone:** Innstillinger > Lista > «Sidemarg (test)» – Standard, 16, 12 eller 8 pt på den ytre skjermens liste (`SidemargTest`, `contentMargins`). Midlertidig: Tor prøver, velger én, så settes verdien fast og innstillingen fjernes (Claude frarådet en varig innstilling).

## Designgjennomgang 20.12.2026
- Sveip «Stryk» spør nå om grunnen med de samme valgene som «Stryk fordi» i ⋯ (Var allerede gjort, Ikke viktig, Stemmer ikke, Ikke lag flere sånne, Avbryt) – iPhone og Mac som valgark, nettsiden som den samme lille menyen under raden. Erstatter «Sveip til venstre stryker uten grunn».
- Titlene på husarbeid-stegene (kjedeknappene) kuttes ikke lenger med «…» – de går over flere linjer.

## Trykk på et varsel (Tor 20.12.2026: «fiks gjøremål så slike varsler kan trykkes på»)
- Trykk på et varsel med gjøremål (`task_id` i push-nyttelasten) åpner gjøremålet, som et trykk i lista.
- Varsel uten gjøremål (kreditt-vakta, morgenhilsenen, andre fra `planlagt_push`): et **infopunkt** i det samme arket som en åpen oppgave – tittel, hele teksten, grå linje med tid og kilde, og detaljene som ble sendt med (problemene kreditt-vakta fant, tallene). Ingen knapper for Gjort/Ikke nå, lukkes med ✕. Ingen popup og ingen ny skjermtype.
- Hvert varsel med tekst lagres i `gjoreliste_varsler` (gjoreliste-push og `planlagt_push`); varsler fra før 20.12.2026 uten id viser det siste varselet med samme tittel.
- Mac får ikke push-varsler (bare lokale påminnelser med oppgave-id), så Mac trenger ikke infopunktet.
## Gjentakelse i appen selv (Tor sa ja 20.12.2026)
- Åpen oppgave (iPhone, Mac og nettsiden): ny del «Gjentakelse» over «Tidspunkt» med velgeren «Gjentas»: Aldri, Hver dag, Annenhver dag, Hver uke, Annenhver uke, Hver måned, Hvert kvartal, Hvert år. Endringen gir angreboble.
- Bruker det samme feltet (`tasks.e`, dager) som gjentakende oppgaver fra Påminnelser, så «Gjort» flytter oppgaven frem som før.

## «Claude foreslår»: valgene som tar oppgaven ut av lista, venter til Ferdig (feiljakt 21.12.2026)
- «Legg bort», «Stryk» og «Gjort» i boksen får grønn hake med en gang, men gjøres først når Tor trykker **Ferdig** – før forsvant kortet under fingeren. Ferdig lukker boksen og gjør dem i samme bevegelse (iPhone, Mac og nettsiden).
- Valgene glir inn ett og ett bare når de nettopp ble klare mens Tor så på. Rulles boksen inn på skjermen, står den ferdig utvidet (før vokste den under rullingen, og lista hakket).
- Bare den nyeste runden for en oppgave vises; eldre åpne runder lukkes. «Legg bort til <dag>» som alt er passert, vises ikke.

## «Klar til å trykke» kompakt, knappene bak et trykk (Tor 21.12.2026: «bygg du det du føler er best»)
- Tor syntes knappene ikke hjalp så mye og ville ha dem bak et trykk. Kortet viser nå bare overskrift, sirkel, tittel og +poeng. Trykk på tittelen eller ⌄ i overskriften: knappene, linja om hva de bygger på og «Si noe»-feltet glir ned; trykk igjen skjuler dem. Ikke flyttet til Innstillinger.
- Kortet har fått lys grønn bunn (grønt 7 %) i tillegg til rammen, så det skiller seg tydelig fra vanlige rader.
- Åpne runder med «Claude foreslår» vises fortsatt med en gang.


## Runde 21.12.2026 (Tor: «Ja bygg dette med skissene og så bare lag meg de spillene»)
- **Høyre rute / oppgavearket** etter skissen (se «Åpen oppgave» i GJELDER NÅ). Delte visninger i `SpillViews.swift`: `PrioritetVelger`, `PoengRad`, `KildeLinje`, `GjentasRad`, `IkkeForKlRad`. «Til en dato» i ⋯ åpner `LeggBortDatoVelger`.
- **Mac:** sidemenyen viser de to største prosjektene og «Vis alle prosjekter»; Esc (og klikk i tomt område) fjerner valget; tom høyre rute har «Pausespill». «Klar til å trykke»-kortene er egne rader som ikke kan velges (før ble kortet farget sammen med raden over, og de svake tekstene forsvant). Midtkolonnen er minst 470 pt, så knappene øverst ikke flyter over streken.
- **iPhone:** samme oppgaveark; indre skjerm har samme sidemeny og tom rute med Pausespill; ytre skjerm har raden «Pausespill» nederst.
- **Avkryssing:** haken fylles og spretter, tittelen strekes over og blekner, raden står ca. ett sekund og glir ut – også på kortene. Kortene er med i listeanimasjonen, og et kort med et valg som venter på Ferdig blir stående på plassen sin.
- **Claude foreslår:** trykk på et valgt forslag angrer det; ✕ på hvert forslag forkaster det (sveip gjør det samme). «mandag 21.12» vises som «i dag». Lenker med engangskode (…/auth?code=) åpner forsiden i stedet, og knappen blir stående etter trykk.
- **Ajour-pila** synes alltid (→ når datoen står stille eller det mangler historikk).
- **Pausespill** (`felles/Pausespill`): Ordet, Sudoku, Bokstavbrikker, 2048, Minesveiper. Bare iPhone og Mac – ikke nettsiden. Fra 22.12.2026 eier appen Spill spillene (`spill-ios/DESIGN.md`); Gjøreliste viser dem som før og beholder sin egen fremgang.
- **Runde 2 samme dag (skisser godkjent kl. 12:12):** «Ikke nå»-menyen (se GJELDER NÅ). Uka fra kalenderen glir ned under avtale-oppgaver i lista (`UkeLinje` + `UkeKort`), og viser uka rundt datoen Claude foreslår (før: feil uke). Innstillinger › Lista › Ukevisning: I lista og i oppgaven / Bare i lista / Bare i oppgaven, og hvilke kalendere som tas med (lagres på enheten). Utkastet som hører til oppgaven vises i høyre rute/oppgavearket (`UtkastKort`, edge `gjoreliste-utkast`, leser Gmail-kladdene). Mac: «Dagens hjemmeting» legges sammen når kalenderen sier møte eller kontordag (`oppdaterBorte`), med «Vis N hjemmeting».

## GJELDER NÅ – Klar til å trykke (flyttet ordrett 21.12.2026 fra sammendraget øverst, for taket)
- **«Klar til å trykke»:** opptil fire kort i Gjøremål, etter rad 3, 6, 9 og 12, aldri egen meny; klare oppgaver uten kort får et lite grønt ✦. Kompakt kort: sirkel, tittel, +poeng, lys grønn bunn, ⌄ og ⋯ i overskriften. **Ett trykk hvor som helst på kortet (unntatt sirkelen og ⋯) åpner alt på én gang: alle stegene i rekkefølge, notatet, knappene og feltet; neste trykk lukker alt. Tastaturet kommer først når han trykker i feltet (22.12).** Knappetekst i samme størrelse som oppgavene, vanlige ord (verb + ting), aldri over to linjer og aldri vannrett dragging – får de ikke plass, står de under hverandre. «Del opp» gir steg der bare det laveste åpne vises. «Si noe om denne» (fritekstfelt i kortet og øverst i en åpen oppgave) går til Claude i bakgrunnen og kommer tilbake som en gave med 2–3 valg («lootbox light»); «Fortell mer», aldri «Nei, det er ikke det». Mange detaljer – les begge seksjonene før du rører kortet. (Nye poeng, Flere «Klar til å trykke»-kort)

## GJELDER NÅ – Åpen oppgave (flyttet ordrett 21.12.2026 fra sammendraget øverst, for taket)
- **Åpen oppgave (21.12.2026):** tittel med liten blyant, én grå linje «Fra …» (kildene bak et trykk), så knappene Gjort, Ikke nå, Gi til (Mac/nett; iPhone i ⋯) og ⋯, så notatet i vanlig tekst og venstrestilt, lenkene og vedleggene. Så «Si noe», «Claude kan hjelpe» og detaljene som korte rader: Prioritet (Dempet / Normal / Hevet – «Viktig for meg» og «Kan vente» er slått sammen med den), Poeng (trykk viser delene med Full/Halv/Av), Gjentas, Ikke før kl., Prosjekt (Mac). Ingen forklaringstekster under seksjonene. «Legg bort til en dato» og «Stryk» ligger bare i ⋯. Gjort eller strøket oppgave har «Sett tilbake». (Redigerbare felt, Vedlegg og lenkerader, Trinnvis hjelp, Flere valg, «Sett tilbake»)

## Trykk på en rad, ukevisningen og kjedemenyen (Tor 21.12.2026)
- **Trykk på en rad (ytre skjerm):** over «Si noe»-feltet står nå litt kontekst: notatet (`tasks.w`) i vanlig tekst, høyst tre linjer (forhåndsvisning, som i Mail), og kilde og frist på én grå linje. Tor: «trenger mer kontekst nå som alt er 1 linje … men ikke gi meg 8 linjer». Nettsiden viste alt notatet når oppgaven åpnes.
- **Uka fra kalenderen** i avtale- og kollisjonsoppgaver får hele radens bredde, fra sirkelen til poengkapselen (før bare tekstkolonnen). iPhone og Mac.
- **Kjedemenyen** (Søppel, Oppvask, Klesvask) har tykt frostet glass (`.thickMaterial`) i stedet for systemets tynne glass, så kortet bak ikke skinner gjennom. Tor: «litt mer opak Liquid Glass».

## Handlelista (Tor 21.12.2026, skisse 3A: «Bygg handlelista med 3A: én rad i Gjøreliste som åpner lista»)
- ÉN rad øverst i seksjonen Gjøremål (iPhone og Mac): handlekurv, «Handle N ting», varene i grått under («Melk, egg, kaffe og kattemat» – brytes, kuttes aldri; mer enn seks varer: de fem første «og N til»), +15 i kapsel. Borte når handlelista er tom.
- Trykk åpner den felles lista som ark (`HandleArk` → `HandleListeView` i `felles/Handle/`) – samme side som Handle-appen og Hjem. Lag aldri en egen handleliste her.
- Poeng: 15 når Tor krysser av siste vare, én gang per dag, uansett app eller nettside (`wins`-raden `handle-<dato>`, «Handlet N ting» med antallet handlet den dagen). Gis av databasen (triggeren `hjem_liste_handle_poeng`, 22.12.2026); Angre tar dem tilbake.
- Nettsiden `gjoreliste/` har samme rad (22.12.2026) og åpner den felles nettlista `felles/HandleWeb/handle.js` (samme data, «Pleier å kjøpe», Handlet og angre). Plasseringen øverst i Gjøremål er Claudes valg – skissen sa bare «i hovedlista».

## «Gjort» viser 60 dager, med «Vis eldre» under (Tor 22.12.2026)
- iPhone, Mac og nettsiden: siden «Gjort» viser i dag og de 59 dagene før. Under står «Vis eldre» (samme knapp som «Vis 5 til» i Gjøremål), som henter fram 60 dager til om gangen, og så langt at minst én dag til kommer fram.
- Det som mangler dato, kommer helt til slutt, under «Uten dato» (nå også på nettsiden).
- Når alt er vist, står «Vis færre» der, som i Gjøremål (Claudes valg, for at knappene skal være like).
- Søket finner fortsatt alt, også det som er eldre. Poeng, rekord og ukesum er uendret.

## Dagsmålet etter behov og dagtype (Tor 22.12.2026: «slå på nytt dagsmål»)
Gjelder fra 23.12.2026 på iPhone, Mac, nettsiden, widgetene og i Brev. Ingen skjerm er endret; målet regnes i databasen hver natt. Erstatter «det som kom inn i dag + 5» (3.12) og den faste porsjonen (4.12).
- **Formålet (Tor kl. 09:25):** «dagsmålet skal jo ikke settes ut i fra hvor flink jeg var dagen før? Den skal settes så jeg blir ajour på et fornuftig tidspunkt? Du skal vel sette den dynamisk så jeg holder tritt med livet mitt og ikke havner uttapp og den skal motivere og hjelpe meg?» Og senere: «dagsmål må jo hjelpe meg komme ajour, det er hele målet til Gjøremål.»
- **Behovet setter målet:** bunken + det som ventes inn + frister, fram til en ajour-dato. **Dagtypen fordeler det:** kontor, hverdag, møte, tog, helg, ferie og helligdag, lest av kalenderen. En rolig dag flyttes til de andre. **Tempoet er bare et tak:** en god dag hever ikke målet merkbart, og en dårlig periode gir en senere dato, ikke en vegg.
- Målet står fast hele dagen, også når det kommer nye oppgaver.
- **Bunker (Tor kl. 09:24):** «Ja avkryssinger i bunker kan få telle litt mindre men ikke ignorer de! Det å rydde i Gjøremål er en viktig og riktig og god ting i seg selv og må ha en belønning. Det er å senke min mentale belastning og gir jo et riktig bilde av ting som er blitt gjort.» Hver avkryssing teller fullt i dagsmålet, ajour og poeng. Bare i tempoet teller bunker 0,75 (minst 5 avkrysset med høyst 60 sekunder mellom, uansett hvor gamle de er).
- **Uendret:** husarbeid teller som én oppgave, lagt bort teller i dagsmålet men ikke i ajour, det som kommer etter nådd mål er morgendagens, og Ajour-brikken er ekte og viser effekt samme dag.
- **Ingen ajour-dato (endret 22.12.2026):** kommer det inn mer enn han får unna, sier brikken hvor mange flere han må gjøre om dagen – se «Ajour uten dato» nederst. Finner modellen ingen dato, vises det aldri i appene.
- **Slå av:** sett `"modell": "gammel"` i config `dagsmal-knotter` (gjelder fra neste natt). Feiler den nye, brukes den gamle av seg selv, og det meldes i feilregisteret. Detaljer: `supabase/migrasjoner/2026-12-22-dagsmal_modell_skygge.sql`.

## Dagsmålet: trappa (Tor 22.12.2026 kl. 10:24: «Ja»)
Tor: «Da må jeg trenes opp til å gjøre mer og øke min arbeidskapasitet og produktivtet.» Gjelder fra 23.12.2026. Ingen skjerm er endret.
- **Start:** kontor 40, hverdag 20, togdag 14, møtedag 13, helg 8, helligdag 3. Hver dagtype har sitt eget nivå.
- **Opp:** 5 % av startmålet etter en dag målet ble nådd, og bare den dagtypen. Høyst til det som trengs for å bli ajour på 45 dager med det som faktisk kommer inn (snitt av de siste 14 dagene, ingen kvote).
- **Aldri ned** fordi han bommet eller akkurat traff. Ferie og helligdager står fast og teller verken for eller mot. Er lista nesten tom, er målet lavere den dagen, men nivået står.
- **Frister og ukedag** hever ikke målet mens trappa er på. Dagsmålet er aldri grunn til å lage færre ekte gjøremål.
- **Slå av:** sett `ny.trapp.paa` til `false` i config `dagsmal-knotter`; da gjelder formelen i seksjonen over fra neste natt. Detaljer: `supabase/migrasjoner/2026-12-22-dagsmal_trapp.sql`.

## Ajour uten dato (Tor 22.12.2026 kl. 10:24 og 10:31)
- «N/A» er borte. Tor: «kan det ikke bare stå det ekte tallet?»
- Vokser bunken, viser brikken hvor mange flere han må gjøre om dagen for at den skal slutte å vokse: «Ajour: 4 til om dagen». Den lange linja: «Du må gjøre 4 til om dagen for å komme ajour.»
- Tallet regnes av det samme som ajour-datoen (inn minus unna per dag, de nyeste dagene veier mest), rundet opp, minst 1. Det er alltid det ekte tallet.
- Finnes det en dato, vises den som før. Pila hører til datoen og vises ikke her. Likt på iPhone, Mac, nettsiden, widgetene og klokka.

## «Klar til å trykke»: ett trykk åpner alt (Tor 22.12.2026 kl. 11:59)
- Tor: «Når jeg trykker på den forventer jeg mer kontekst. Trinnene 1-3 bør expande. Men når jeg da trykker igjen så vises bare trinn 2 og 3 og det er jarring og dårlig UI og det ser ut som om jeg har gått glipp av noe».
- Ett trykk hvor som helst på kortet, unntatt sirkelen og ⋯, åpner alt på én gang: ALLE stegene i rekkefølge (gjorte med hake, det han er på i grønt og fet skrift), hele notatet til steget (ett punkt per setning), knappene med linja under, og «Si noe»-feltet. Neste trykk lukker alt. «Steg 1 av 3» og ⌄ gjør det samme.
- Tastaturet spretter ikke opp. Det kommer når han trykker i feltet. ⓘ ved feltet åpner hele oppgaven, også på nettsiden.
- Aldri to utvidelser i samme kort som slår av hverandre.

## Uka i avtalekortet: hele ord (Tor 9.12 og 21.12.2026: aldri ellipser)
- I ruta for hver dag står timen og så mange hele ord som får plass. Aldri «…».
- Under uka står alle avtalene den valgte dagen med hele navnet. Uten trykk er det dagen Claude foreslår. Trykk på en annen dag viser den.

## «Almanakk» på datoforslaget (Tor 22.12.2026 kl. 12:00: «så jeg kan se forslaget der»)
- Knappen «Almanakk» (kalendersymbol, kantlinje, ikke fylt) står til venstre for «Godta», eller under datoen når linja er for smal. Den åpner Almanakk på dagen som er valgt i uka, med forslaget blant avtalene. «Godta» står fortsatt bare i Gjøreliste.
- Nettsiden viser knappen bare på iPhone, iPad og Mac.

## «Ring meg» (Tor 23.12.2026, skisse A)

- Oppgaver som skal huskes når Tor drar hjemmefra får et lite telefonsymbol etter tittelen. Lista ellers som før.
- Bryteren «Ring meg når jeg drar hjemmefra» står på den åpne oppgaven. Claude/databasen slår den på, Tor kan slå den av.
- iPhonen ringer som et vanlig anrop (CallKit) når han går ut av ringen rundt hjemmet og oppgaven ikke er krysset av. Én samtale per avreise. Norsk stemme på telefonen.
- Svar i samtalen (Tor 23.12.2026): «gjort» krysser av, «ikke nå» legger bort, stillhet lar den stå. Én oppgave om gangen. Ingen ny skjerm.
- Ingen alarm (Tor: «jeg vil ikke ha alarm»). Mac og nett har symbolet og bryteren; bare iPhonen ringer.
- Har oppgaven et hentested eller en butikk (pakker), ringer den når han kommer dit i stedet (Tor 23.12.2026).

## GJELDER NÅ – Indre skjerm og Mac (flyttet ordrett)

- **Indre skjerm og Mac:** tre kolonner som Påminnelser (bestilt unntak fra regelen om partall kolonner). Sidepanelet: I dag, Gjøremål, Husarbeid, Lagt bort, Gjort, Venter, prosjekter. Én side «Gjort» (`checkmark.circle`) med dagens øverst og historikken per dag – «Gjort i dag» finnes ikke som egen side. Nyeste øverst også innenfor dagen (21.12.2026). 60 dager + «Vis eldre». Dra en oppgave til en liste; slipp på «Husarbeid» og «Senere i dag» godtas ikke. Mac: ⌘6 Gjort, ⌘7 Venter, ⌘T Ikke nå, ⌥⌘↑/↓ Hev/Demp. (Bygget 1.12.2026, Mac, «Gjort i dag» og «Gjort» slått sammen)

## Ring meg: åpningen (Tor 23.12.2026)
Samtalen starter med «Dette er en påminnelse om følgende gjøremål:» og går rett over i gjøremålet, uten egen pause.
Navnet på anropsskjermen har det viktigste først, høyst fire ord («Skoop før du drar»); Haiku lager det (`tasks.ringtittel`).

## Ring meg: navn og lyd (Tor 24.12.2026)
Anropsskjermen heter «Husk: …» (Siri kutter starten). Samtalen går i headsettet når det er koblet til (`felles/Ring`, gjelder også Handle).
Stemmen begynner med ofreordet «Hei,», fordi starten kuttes mens headsettet bytter lyd (gjelder også Handle).

- **Navnet på anropsskjermen ved anropspush (24.12.2026, 1.6.30):** serveren sender det med i pushet (`navn`), for lista på telefonen kan være gammel.
- **Fritt svar i samtalen (24.12.2026):** han svarer med egne ord etter «Er det gjort?», Haiku tolker (`gjoreliste-ring`): gjort, tar det (ringer igjen neste gang han drar), når han kommer hjem, en senere dag, ikke viktig/feil (slutter å ringe). Uten nett: «gjort», «jeg tar det», «ikke nå».

## Plakaten: fridager og ferie (Tor 24.12.2026, skisse A)
- Julaften, 1. juledag, nyttårsaften, 1. nyttårsdag, 1. mai, 17. mai, bursdagen og feriemodus. Hele flaten er plakaten («A»), også poengtoppen er borte.
- «Ta ned plakaten» gjelder resten av dagen på alle enheter. Da får søylen til høyre en knapp med dagens symbol som setter den opp igjen.
- Oppgaver med «Ring meg» er «spesialgjøremål»: de står på plakaten, i widgetene og på klokka, kan krysses av der (ikke på klokka), og ringer som vanlig.
- Ellers stille: ingen varsler med tekst, ingen morgenhilsen, ikke noe tall på ikonet.
- Innstillinger: «Feriemodus» og «Fridager med plakat» (av/på per dag og bursdagsdato). Bursdagsdatoen ligger bare i databasen (repoet er offentlig).
- «Ny oppgave» finnes på plakaten i alle tre utgavene, Innstillinger på iPhone og nettsiden (Mac: ⌘,). En oppgave åpnet med lenke mens plakaten er oppe, vises i et ark over den (iPhone og Mac).
- Trykk på en oppgave på plakaten (Tor 26.12.2026: «ja gjør det»): sirkelen krysser av, resten av raden åpner oppgaven, som i widgeten. iPhone og Mac: det samme arket som en lenke åpner, og plakaten står når arket lukkes. Nettsiden: raden blir det vanlige kortet, åpent; trykk på tittelen lukker det. VoiceOver: «Merk … som gjort» på sirkelen, tittelen med hintet «Åpner oppgaven» på resten.
- Dagene står tre steder som må være like: `PlakatDag` (Shared/WidgetShared.swift), `PLAKATDAGER` (nettsiden), `gjoreliste_plakat_oppe()`.

## Fontene-knappen (Tor 25.12.2026)
- Egen hurtigmeny i søylen (`drop.fill`) etter søppel, lik de andre: Bytt vann, Rengjør, Nytt filter.
- Knappene krysser av de vanlige oppgavene (`fontvann`, `fontrens`, `fontfilter`), som er koblet til Påminnelser. Angre i boblen nederst.
- Oppgavene teller i Hjemme-ringen som før.

## Husarbeid i Historikk og hjemmeting som blir stående (Tor 27.12.2026)
Tor krysset av to husarbeid, trykket feil på det ene, rakk ikke Angre-boblen (3 sekunder), og hele «Dagens hjemmeting» forsvant fordi ringen ble full. Han fant ikke avkryssingene i Historikk og trodde de ikke var lagret. Tor sa ja til begge:
- **Historikk** viser også husarbeid krysset av i lista de siste 30 dagene (hus-symbol, tittel uten «(Tody)», tiden under), med knappen «Angre» som åpner oppgaven igjen (`settTilbake`). Kjedestegene står som før som trykk. iPhone, Mac og nettsiden.
- **«Dagens hjemmeting»** blir stående i 20 sekunder etter krysset som fylte ringen (`hjemmeHoldTil` / `HJEMHOLD`), og tas så bort. Angrer han, står den som før.

## Fontenen øverst, og husarbeid som gjentas i Historikk (Tor 28.12.2026)
- **Fontenen:** er en av de tre fontene-oppgavene (`fontvann`, `fontrens`, `fontfilter`) forfalt, står den aller øverst i alle lister til den er krysset av – over «Siden sist», «Dagens hjemmeting» og handleraden, uten egen overskrift, og også øverst i Husarbeid, widgetene, klokka og flisene i Hjem. Prioritet og score spiller ingen rolle. Lagt bort med «Ikke nå» er den ikke forfalt før dagen kommer. Regelen: `fonteneNaa`/`fontenenForst` (Score.swift), `fonteneNa` (nettsiden) og `Oppgave.fonteneNaa` (Hjem).
- **Historikk:** husarbeid som gjentas, blir aldri «gjort», så hver avkryssing føres i `gjoreliste_hendelser` (symbol `house`) med oppgaven slik den var, i 30 dager. «Angre» tar bort akkurat den avkryssingen og gir datoen tilbake. Kjedestegene står som før som trykk. Koblede påminnelser flyttes tilbake ved neste synk på iPhone.

## Innlogging med passkey og kode (Tor 29.12.2026, godkjent skisse)
- «Bruk passkey» øverst, «Eller med passord og kode» under, så e-post og passord. Har kontoen tofaktor: «Skriv koden». Delene er felles (`felles/Sources/Felles/Innloggingsdeler.swift`). Oppsettet: Innstillinger › Kontoer › Tofaktor, bare her (iPhone og Mac). Utløpt innlogging beholder lista og køen per konto.
