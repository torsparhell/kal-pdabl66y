# Design – Regnskap

> Les først `design/IOS-DESIGNREGLER.md` (felles for alle iOS-appene) og designreglene i `CLAUDE.md`. Denne fila har beslutninger bare for denne appen. Endre ikke noe som står her uten at Tor har bedt om det. Før endringer i `design/ENDRINGSLOGG.md`.

**Farge:** blågrønn (petrol), egen farge blant appene. Ikonet er et kassebok-ark uten tekst.

## Valgt av Tor (4.12.2026)
- Navn **Regnskap**, bundle-ID `no.sparhell.regnskap`. Bare iPhone.
- Appen skal virke så likt Fiken som mulig, men være bedre på mobil og på mønstergjenkjenning.
- **Ingenting går inn i regnskapet uten at Tor trykker.** Bokfør, Lag faktura og Send krever bekreftelse (`confirmationDialog`) og ligger øverst (bekreft-plassen), ikke der tommelen hviler.
- Tor skal kunne fullføre fra appen uten å åpne Fiken etterpå. Banklinjer og Superføring er et må (kommer i neste versjon, via Fikens egne nettside-kall).

## Oppsett (0.1)
- Fanelinja (systemets `TabView`): **Oversikt** (bank, å betale, kunder som ikke har betalt, gjøremål for økonomi), **Innboks** (Fiken-innboksen + vedlegg i kasserer-e-posten, med merke), **Bank** (Superføring: banklinjer per bankkonto, velges i menyen øverst til høyre), **Salg** (kurs, ubetalte fakturaer, søk i fakturalinjer – se 0.25.1).
- Innboks: hver rad viser hvilken leverandør appen tror det er (og vanlig konto). Trykk = Bokfør kjøp med forslaget ferdig utfylt. Undertittelen viser «N i Fiken · M fra e-post» (summen er merket på fanen). E-postvedlegg: sveip til høyre = send til Fiken-innboksen, til venstre = «Ferdig» (ikke et bilag) med angre-boble.
- Bokfør kjøp: bilaget øverst (Hurtigvisning), så hvorfor appen kjente igjen leverandøren og varsel ved uvanlig beløp, så leverandør med «Pleier: …», bilagsfelt, linje og betaling.
- Salg: «Ny faktura» nederst i søylen (uthevet). Kunde → «Pleier å fakturere» (vanlige linjer med siste pris) og fakturaene; sveip/langt trykk «Lik denne» lager ny faktura med samme linjer og referanser.
- Gjøremål: trykk eller sveip for å krysse av, angre-boble nederst.
- Innlogging: samme konto som Gjøreliste, spørres ved oppstart.

## Bank (0.2)
- Liste over linjer som ikke er ført, nyeste først; sveip til venstre = Ignorer (angre-boble). Ignorerte linjer nederst, dempet.
- Linje: beløp/dato/tekst, «Fikens forslag» (beste først, stjerne), «Bilag som kan passe» med eget søkefelt, «I e-posten, med samme beløp».
- «Legg til» og «Registrer» krever bekreftelse. «Registrer» ligger øverst (bekreft-plassen); «Lagre som utkast» er en vanlig rad.
- Fiken-innlogging spørres ved oppstart hvis den mangler, og står som første rad i Bank-fanen så lenge den mangler.

## Endret av Tor 4.12.2026 kl. 23:29 (0.3) – fokus: Superføring og regnskapet à jour
- Fanene: **Superføring** (først, med antall linjer), **Innboks**, **Salg**, **Oversikt**. Gjøremål er fjernet fra appen (Tor: «Fjern dem helt»).
- Superføring er sortert etter hvor lite jobb linjen er: «Klare – bare legg til» (samme beløp og dato som et registrert kjøp), «Bilag funnet», «Trenger deg», «Ignorert». Sveip til høyre på en klar linje = Legg til. «Legg til alle klare (N)» nederst (uthevet), med liste der hver linje kan tas bort, og bekreftelse.
- Linjen: Fikens forslag øverst med «Legg til i …», ellers ferdig utfylt kjøp med beste bilag valgt («Andre bilag» kan foldes ut). Feltene heter som i Fiken: Dato, Beskrivelse, Konto, Mva, Beløp, Betalt fra, Viderefakturer. «Registrer» øverst (bekreft-plassen), «Lagre som utkast» som rad.
- Konto foreslås fra det appen har lært (org.nr., mottaker, ord) og leverandørhistorikken, med en linje som sier hvorfor. Retter Tor kontoen, lærer appen det.
- «Registrert, ikke betalt» i Oversikt kan åpnes (linjer, bilag, KID).

## Kontingent (0.4)
- Overføringer til klubbene («Til: Klubb …») tas ut av de vanlige seksjonene og samles per utbetalingsdag i seksjonen «Kontingent til klubbene» øverst i Superføring.
- Siden for én utbetaling viser arket (velges automatisk ut fra datoen, kan byttes), klubbene med ✓/⚠, en «Kontroll»-seksjon med avvik og banklinjer som ikke står i arket. «Registrer» står i verktøylinja og spør først.
- Google-innloggingen vises som første rad på siden når den mangler (aldri bare i innstillinger).

## Kurs (0.5, redesignet 0.23 – Tor 7.12.2026: «Redesign denne fra grunnen opp»)
Bakgrunn: siden var «monokrom, likelydende, uoversiktlig, dårlig forklart, ikke-lesbar, ikke lett å se hva som er knapper og hva som er kontekst», «Lag faktura» krasjet, og lista viste langt flere kurs enn de 3–4 som manglet faktura.
- Inngang som før: øverste rad i Salg og «Før året kan lukkes» i Superføring.
- **Kronologisk, eldste først** (Tor 7.12.2026), både kursene og linjene i dem.
- **Oversikten:** undertittelen sier «N kurs klare til faktura · sum». **1.05 (Tor 11.12.2026: «For meg er det det samme»):** klare kurs og kurs som ligger i fakturautkast står i én seksjon «Til faktura», eldste først, med «N til faktura · <korte kundenavn>» – ingen egen utkast-seksjon og ingen «…». Seksjoner: «Klare til fakturautkast», «Kostnader som ikke er lagt til», «Ligger som utkast i Fiken», «Annen viderefakturering» (én rad), «Ferdige kurs» (én rad med antall). Hver kursrad har en farget firkant med symbol (som i Innstillinger): blågrønn = klar, oransje = noe er ikke lagt til, blå = i utkast, grønn = ferdig. Beløpet som er klart står i appens farge til høyre.
- **Bare det som faktisk mangler, varsles:** en kostnad er ferdig når den er fakturert via viderefakturering, fakturert på en vanlig faktura med samme beløp, eller merket «Oslo dekker». Kostnader eldre enn 13 måneder sjekkes ikke. Bilag i innboksen gjør ikke lenger at et kurs står under «Trenger deg».
- **Kurssiden:** øverst dato, kostnader i alt, klart til faktura (blågrønn) og ikke lagt til (oransje). Så én seksjon per kunde «Klart til faktura – <kunde>» med kostnadsradene, Sum og en fylt knapp «Lag fakturautkast». Så «Fakturautkast i Fiken – <kunde>» med «Åpne utkastet i Fiken» og «Slett utkastet …». Så «Ikke lagt til viderefakturering» der hver rad har to knapper: «Viderefakturer» (fylt) og «Oslo dekker» (ramme), samme som sveip. Så «Kan mangle», «Bilag som kan høre til kurset», «Ferdig – N kostnader» (foldet sammen, med status per kostnad) og «E-post om kurset».
- **Kostnadsrad:** farget kategori-firkant (hotell indigo, middag rosa, lunsj oransje, snacks brun, lokale blågrønn), kort tittel (kategorien, f.eks. «Middag») i fet skrift med beløpet til høyre, leverandør og dato under, status i farge, og Fikens tekst grått nederst («I Fiken: Filetto al vino rosso …»).
- **Knapper ser ut som knapper:** fylte eller med ramme. Alt annet er tekst.
- **Fakturautkast (ark):** Til (låst), Sum, «Tekst øverst på fakturaen» med blyant, linjene med sirkel (med/ikke med) og redigerbar tekst i appens farge, Fikens tekst grått under. «Lag utkast» øverst i søylen og som fylt knapp nederst, med bekreftelse. Etterpå: «Utkastet ligger i Fiken» med «Åpne utkastet i Fiken». **Appen lager bare utkast** – godkjenning og sending gjør Tor i Fiken (Tor 7.12.2026: «lag den som et utkast som jeg så kan gå og sjekke i Fiken»). «Send test til meg» og «Send til kunden» er tatt bort her.
- **Har og mangler på kursraden (1.12, Tor 11.12.2026, skisse A – erstatter seksjonen «Mangler kvittering» fra 1.06):** hver kursrad har merkelapper under linjene: grønne for det som er kommet inn («✓ Lunsj 2/2», «✓ Middag», «✓ Hotell 4», «✓ Snacks» – snacks bare når det er kjøpt), oransje for det som mangler («Middag mangler», «Lunsj 1/2», «Kvittering mangler: Rema Torggata 2 ›»), «✓ Alt er kommet inn» når ingenting mangler, og grå «Eldre enn Fiken-dataene» for kurs før juni 2025. Kvitteringsmerkelappen åpner butikksiden (KvitteringButikkView) med alle kjøpene i butikken og «Be om alle N kvitteringene på e-post»: én e-post med butikk og adresse, ukedag, dato og nøyaktig beløp, BankAxept/Visa og kortnumrene (fra regnskap_kort når banken ikke har dem). REMA-butikker får <butikk>@rema.no. «Be om kvitteringen» på kurssiden åpner samme side. Ingen egen seksjon øverst og ingen bunntekst under «Til faktura».
- **Året og utkast vs. ferdig (1.14, Tor 11.12.2026, kompromisset):** «ekstremt vanskelig å se at det er 2025». Oversikten har én seksjon per år med stort årstall og merkelapp («i år» grønn, «i fjor»/«N år siden» oransje); datoen på kursraden er oransje for tidligere år; raden skiller «N klar til faktura» (appens farge) og «N i utkast, ikke sendt» (blå, klokke-ikon når bare utkast venter). Kurssiden: undertittel «Onsdag 26. november 2025 · over ett år siden» (oransje for tidligere år, ingen egen banner – spar høyden). Utkast står bare i seksjonen «Ikke sendt ennå – utkast i Fiken til <kunde>» (blå klokke), aldri med grønn hake. Fakturert/betalt/dekket selv samles i én foldet rad «Ferdig – N kostnader» nederst (grønn hake inni). Gamle kurs har knappen «For gammelt – foreningen tar N kr selv» i utkastet og i «Klart til faktura»: tar linjene ut av viderefaktureringen og merker «Oslo dekker» (huskes i regnskap_kurs_oslo).
- «Oslo dekker» viser angre-boblen. Regel (Tor 7.12.2026): forbundet søkes om alle kostnader ved kurs, også hotell for deltakere og arrangører; bare medlemmer fra andre foreninger faktureres sin forening. «Oslo dekker» er bare for unntak.
- **0.23.1 (Tor 7.12.2026: «forstod ikke at jeg så på et kurs og at det var delt opp i flere deler»):** kursnavnet som stor tittel, linje under nøkkeltallene som sier hvor mange kunder kostnadene er delt på, seksjonene heter «Faktura 1 av 2 – <kunde>» når det er flere, og seksjonsoverskriftene er større (headline) og i farge.

## «Legg til alle klare» (0.5.1, Tor 5.12.2026)
- Hver rad viser banklinjen øverst (dato, tekst, beløp) og kjøpet i Fiken den kobles mot under (leverandør, dato, beløp, beskrivelse), med grønne/oransje merker for hva som stemmer.
- Alle klare er avkrysset til Tor tar dem ut – også linjer som blir klare mens arket er åpent. Overskriften sier «N av M blir lagt til»; mens forslag hentes, står det øverst.
- Sirkelen tar en linje ut/inn; trykk på resten av raden åpner hele forslaget med bilag.

## Superføring som økter (0.6, Tor 5.12.2026: «Ja bygg som dette», med Gjørelistes fokus på dopamin)
Bakgrunn: forsiden med alle 104 linjene var en passiv dump som ikke inviterte til å komme i gang.
- **Forsiden:** poengtoppen (unntak fra «ingen hero-bokser», som Gjøreliste-toppen): poeng i dag (stort tall), «N igjen», stripe mot dagsmålet (10 linjer, eller færre om det er færre igjen; grønn og «alt nå er bonus» når det er nådd), brikker på én linje som ruller sideveis: «À jour til <måned>», dager på rad, ført i dag, rekord.
- Under: **økter**, eldste linjer først: «Ferdige forslag» (+5 p/linje), «Kontingent <dato>», «Bilag funnet» (+10), «Trenger deg» (+20). Hver rad: antall, tidsanslag og poeng. «Alle linjer» (den gamle lista med søk, sveip og «Legg til alle klare») ligger bak egen rad.
- **«Start»** nederst i søylen (uthevet, der tommelen hviler) åpner den letteste økta.
- **Én linje om gangen:** tittel «3 av 17». Klare linjer viser banklinja over kjøpet, med **Godkjenn** øverst (bekreft-plassen, ingen ekstra dialog – trykket er godkjenningen) og **Hopp over** nederst. Andre linjer bruker Banklinje-siden (Registrer med bekreftelse som før) og går videre av seg selv. «+N» spretter opp, haptikk ved hver førte linje.
- **Ferdig-skjermen:** poeng i økta, linjer ført, hvor à jour regnskapet nå er, rekke, konfetti, og «Fortsett med» neste økt.
- **Poeng** i samme system som Gjøreliste (tabellen `wins`, `src` `regnskap`/`regnskap-bonus`, RPC `regnskap_poeng`): teller i det store tallet i Gjøreliste. Bonus: dagsmål +25, økt med minst 5 førte +25, måned ført +50 (melding «Mai 2026 er ført!»).

## Tonet ned og ryddet søylen (0.6.1, Tor 5.12.2026)
- Tor: «mer fokus på regnskap og å fullføre linjer, ikke poeng på den måten». Regnskap viser ikke lenger poeng: toppen viser **linjer igjen** (stort tall), **ført i dag**, stripe mot dagsmålet (10 linjer) og «À jour til <måned> · N igjen i <måned>». Ingen rekke- eller rekordbrikker. Øktene viser antall og tid, ikke poeng. «+N» erstattet av «✓ Ført». Ferdig-skjermen viser linjer ført og hvor à jour regnskapet er; konfetti bare når en hel måned er ført i økta.
- Poengene lagres fortsatt i bakgrunnen (`wins`), så de teller i Gjøreliste – de vises bare ikke her.
- **Ingen «…»-menyer i økta og på banklinja.** «Ignorer linjen» er en vanlig rad nederst i innholdet. Søylen i økta: Tilbake, Godkjenn (øverst), Hopp over (nederst).
- **Fanelinja skjules mens en økt pågår** (fokus, som en treningsøkt), så søylen bare har knappene for linja. Tilbake/sveip fra kanten tar deg ut.
- «Se hele forslaget med bilag» er borte fra økta (den viste ikke noe nytt). «Vis bilaget» vises bare når Fiken har sendt med en fil.
- Fremdriften i økta står i undertittelen («Ferdige forslag · 3 ført»), ikke som en egen stripe-rad.

## Designskissen (0.7, Tor 5.12.2026: «Ser ut som bra design kjør på»)
Skissen: lerretet «Regnskap – designskisse» (claude.ai/artifact/3Rn7xGa4kHtyF8e1ifyDYp). Prinsipper: måneden er enheten, bilaget er beviset, én beslutning per skjerm, appen leter og Tor velger, rolig milepæl i stedet for poeng.
- **Forsiden:** toppen viser neste måned å bli ferdig med («Mai 2026 · 17 av 40 ført», stripe) og året som tolv felt (grønt = ført, tint = nå, grått = ikke ført). «40» er antallet linjer måneden hadde da appen først så den (lagres på telefonen). Under: «I mai – letteste først» med farget prikk, forklaring og antall: Klare til godkjenning (grønn), Kontingent <dato> (lilla), Bilag funnet (blå), Mangler bilag (oransje). Bare linjer i den måneden. «Alle linjer» med en linje om innbetalinger og senere måneder. «Fortsett med <måned>» nederst i søylen.
- **Klar linje i økta:** beløpet stort i midten, mottaker, dato og konto. «Bilaget» viser en miniatyr av kjøpets bilag (laget på telefonen, trykk åpner det). Bilaget hentes fra `fiken.kjop` med RPC `regnskap_kjop_for_linje` (samme beløp, betalingsdato, leverandør) og lastes ned med Fiken-innloggingen. Så «Føres mot», beskrivelse, «Konto» og grønne merker, og «Ført slik N ganger før». Godkjenn øverst i søylen, Hopp over nederst.
- **Mangler bilag / Bilag funnet:** bilagene som kanskje passer vises som kort med miniatyr i en rad som ruller sideveis (valgt har tint-ramme). Trykk velger. Søk og e-post ligger under «Andre bilag» som før.
- **Måned ført:** når den siste linja i en måned føres: rolig skjerm med hake, «Mai 2026 er ført», «à jour til og med mai», «Kontroll mot banksaldo» og «Neste: Juni 2026 · N linjer · M klare» med Fortsett. Konfetti bare her.
- **Kontroll mot banksaldo (0.7.1):** saldoen i Fiken ved slutten av måneden (Fikens API, edge `saldo`) + linjer som ikke er ført ennå = det som skal stå i banken. Tor skriver saldoen fra nettbanken i feltet (huskes på telefonen), og appen viser «Stemmer med banken» eller avviket. På Måned ført-skjermen og som rad «Kontroll mot banksaldo» under «Alle linjer» (alle ferdige måneder i året).
- **Be om kvittering (0.7.1):** rad under «Fant ikke bilaget». Åpner e-postvinduet fra systemet med ferdig tekst (mottakerens e-post fra Fiken-kontaktene hvis den finnes). Ingenting sendes før Tor trykker Send. Uten Mail: teksten med Del.
- **Indre skjerm:** i en økt står linjene til venstre og linja til høyre, delt ved bretten. Trykk i lista hopper dit.

## Oversikt som gjør noe (0.8, Tor 5.12.2026: «Hva er poenget med å liste opp de kundene her, jeg kan jo ikke gjøre noe med det?»)
Skissen: rad 2 på lerretet «Regnskap – designskisse» (hele appen: behov, løsning, hensikt; Oversikt; ubetalt faktura; påminnelse). Regel: **ingen rad uten handling** – hver rad sier neste steg (grønn = kanskje løst allerede, oransje = trenger deg, grå = venter), og trykk eller sveip gjør noe.
- Fanen heter fortsatt Oversikt. Seksjonene: **Penger vi venter på** (forfalte fakturaer, sum over forfall i overskriften; «Ikke forfalt ennå» samlet i én rad), **Regninger vi skal betale** (registrert, ikke betalt), **Bankkontoene**.
- Beløpet er det som faktisk gjenstår (Fikens `outstandingBalance`), ikke fakturabeløpet.
- Ubetalt faktura: sveip til høyre = Påminnelse; trykk = siden «Faktura N»: stort restbeløp, «Kanskje betalt allerede» (innbetaling i Superføring med samme beløp – og KID/navn/Fikens forslag – trykk åpner banklinja), fakturaen (gjelder, datoer, KID, når den er sendt, Vis fakturaen), kunden (e-post, hvordan de har betalt før), «Send påminnelse …» og «Krediter fakturaen …» (rød, med bekreftelse). «Send påminnelse» står også øverst i søylen.
- Påminnelse: ark med Til, ferdig skrevet melding, «Send test til meg» (Fikens forhåndsvisning – regnes ikke som sendt). «Send» øverst (bekreft-plassen) og bekreftelse. Sendes som e-post fra Fiken med PDF-en.
- Registrert kjøp: viser utbetalingen i Superføring som kan være betalingen («Kanskje betalt»), trykk åpner banklinja.
- **Betal en registrert regning (1.24, Tor 11.12.2026: «hvor er knappen for å betale den»):** KjopDetaljView har «Legg til utbetaling i Fiken» som rad nederst og som kort-ikon på bekreft-plassen i søylen. Begge åpner `FikenBetalingsside` for kjøpet i et ark (samme side som etter Bokfør og i Brev). Regningsraden hentes/lages først (`regnskap_regning_for_kjop`), så siden kan merke den sendt til banken.
- Bankkonto: trykk bytter til Superføring med den kontoen valgt.

## Funnet i e-post og meldinger (0.9, Tor 5.12.2026: «Når det mangler bilag så søk på kasserereposten … Og sjekk meldingsappene», også private chatter med dem det gjelder)
- På banklinja, når bilaget mangler: egen seksjon **«Funnet i e-post og meldinger»** rett under Bilag (ikke gjemt under «Andre bilag»). Rader med ikon (binders = vedlegg, konvolutt = kvitteringen står i e-posten, snakkeboble = melding), avsender, dato, chat/emne og grønt «Samme beløp». Trykk viser bilaget (Hurtigvisning) eller e-posten. Under hvert funn: «Hent til Fiken-innboksen» (e-post uten vedlegg: «Lagre e-posten som bilag», PDF laget på telefonen). Etterpå velges bilaget på linja av seg selv.
- Den gamle e-postlista under «Andre bilag» er erstattet av seksjonen.
- E-post: hele kasserer-postkassen søkes (Gmail-søk, også PDF-innhold), ikke bare kopien fra november.
- Meldinger: den daglige gjennomgangen leter i foreningschattene og i samtaler med den linja gjelder, og noterer funnet (aldri rett i Fiken). Raden viser hvem, hvilken chat og dato; knappen er «Velg bildet fra Bilder» (Tor lagrer bildet fra chatten først).

## Forsiden er handlinger for hele året (0.10, Tor 5.12.2026: «Hvorfor er ikke forsiden noen store knapper … som gjør det lettere for meg å faktisk starte å gjøre noe?» – «arbeid med året»)
Bakgrunn: 0.7-forsiden var en statusrapport låst til eldste måned. I mars fantes bare «Mangler bilag», så «letteste først» pekte på det tyngste, mens klare linjer i senere måneder var skjult.
- **Øverst: store handlingsknapper** i to kolonner, som smartlistene i Påminnelser (farget symbol, stort antall, tittel, én linje om hvordan). Gjelder **hele året**, eldste linjer først. Knapper med 0 vises ikke. Rekkefølge: **Godkjenn klare linjer** (grønn), **Før med bilag** (blå, også kontingent), **Innbetalinger** (blågrønn), **Finn manglende bilag** (oransje). Trykk starter økta (én linje om gangen, som før).
- **Kontingent er en del av «Før med bilag»** (Tor: «er jo bare Før kjøp fra innboksen, bortsett fra at vedlegget kan være likt for flere linjer»): økta tar kontingentutbetalingene først (én side per utbetalingsdag, samme ark som bilag for alle klubbene, Hopp over nederst), så de andre linjene. Finnes ikke noe ark laget innen tre uker fra utbetalingen, velges ikke noe ark: siden sier «Fant ikke arket for denne utbetalingen» og spør om det er glemt å laste opp (dra ned for å oppdatere, eller velg ark selv).
- **Under: året** (ikke én måned): «2026 · N linjer igjen», tolv felt med antall igjen i hver måned (grønt = ført, grått = noe igjen), «À jour til og med <måned>».
- **«Før året kan lukkes»:** Kontroll mot banksaldo, Fakturer kurs og viderefakturering (samme side som i Salg), Alle linjer.
- **«Start»** nederst i søylen åpner den letteste handlingen (erstatter «Fortsett med <måned>»).
- Ingen egen kontingent-rad på forsiden lenger. Ferdig-skjermen («Fortsett med») og «Måned ført» foreslår neste handling for hele året.

## Utlegg og utbetalinger (0.12, Tor 5.12.2026: «Lag så en egen side i appen for alle disse manglende utbetalingene så jeg kan se det på en mer oversiktlig måte»)
- Inngang: egen seksjon i Oversikt (mellom «Regninger vi skal betale» og «Bankkontoene») med én rad «Utlegg og utbetalinger»: oransje «N ikke betalt · M betalt to ganger?» og summen, ellers grønn «Alle N er betalt». Ingen ny fane.
- Kravene (utlegg og videresendte fakturaer folk har bedt foreningen betale) ligger i `public.regnskap_utlegg`. Siden henter alle banklinjer i år fra driftskontoen og kortkontoen (også ferdig førte) og sjekker selv: samme mottaker (navn eller kontonummer) og samme beløp, eller flere krav betalt samlet. Uten Fiken-innlogging vises gjennomgangen fra databasen, med en linje om det øverst.
- Utlegg som betales fra en konto utenfor Fiken (`annen_konto`, Tor 5.12.: to klubber i en annen bank) står grått i egen seksjon **Betales fra en annen konto**, ikke som ikke betalt.
- Seksjonene: **Ikke betalt · sum** (person, hva, når det ble bedt om; sveip til høyre = «Betalt» med angre-boble), **Betalt to ganger?** (to utbetalinger av nesten samme beløp til samme mottaker innen 60 dager), **Betalt i år** (én rad per person, trykk = alle utleggene).
- Kravsiden: beløpet stort, status i farge, Gjelder/Bedt om av/Betales til/Bedt om/Kontonummer (hold inne = kopier), utbetalingen(e) som banklinjer (trykk åpner linja), «Åpne e-posten», «Kopier kontonummeret» og «Marker som betalt».

## Tydelig hva ✓ gjør (0.14, Tor 5.12.2026)
- Alle sider med ✓ (Registrer) har en rad øverst i innholdet som sier hva ✓ gjør, eller hva som mangler når den er grå. ✓ blir aldri grå uten forklaring.
- Alle banklinjer må ha bilag, også innbetalinger.
- Bilag foreslås bare som kort når appen kan si hvorfor (samme beløp, dato nær banklinja, samme navn) – grunnen står på kortet. Resten ligger under «Andre bilag».
- Kontingent: «Føres nå» viser per klubb banklinje, konto, bilag og betalt fra (Fikens ord); «Ført fra før» for seg.

## Presist føringsskjema (0.15, Tor 5.12.2026: «UTROLIG vanskelig å skjønne … et regnskapsprogram må ha et mer nøyaktig og presist design»)
Bakgrunn: en kontingentinnbetaling fra forbundet ble foreslått som «SAFETEC rapport» på 7798 (kostnad), og det var ikke lett å se at det var feil – beskrivelsen hadde ingen etikett, og alle felt så like ut.
- **Banklinja øverst er fakta:** «Penger inn» (grønn) / «Penger ut» (rød) med pil, beløpet stort i samme farge, bankkontoen, så «Skrevet i nettbanken» (bankteksten uten «OPPGAVE»/«OVERFØRT») og «Fiken kjenner igjen mottakeren/avsenderen» – hver med liten etikett, aldri et navn uten forklaring. Nevner de to hvert sitt navn, sier en oransje linje det og at bilaget avgjør (Tor 6.12.2026: «Til Butikk AS» og «OPPGAVE Til: Ola Nordmann» var forvirrende). Footer: «Fra nettbanken – kan ikke endres.»
- **Overskriften sier hva som føres:** «Inntekt – føres som salg» (grønn) eller «Kjøp – føres som kostnad» (oransje).
- **Endrebart vs. fast:** felt du kan endre har verdien i appens farge (blågrønn) og pil; Beskrivelse har etikett med blyant. Felt fra banklinja (Dato, Mva, Beløp, Betalt til/fra) er grå med lås. Mangler en verdi, står «Velg» i oransje.
- **Kontoen med kontoklasse:** kontonummeret som farget merke (inntekt grønn, kostnad oransje, balanse grå, finans lilla), navnet og klassen under, og «✦ <hvorfor appen foreslo den>» bare når kontoen er appens forslag.
- **Advarsel i rødt** når kontoklassen ikke passer retningen (penger inn på kostnadskonto, penger ut på inntektskonto). Innbetaling på annet enn inntekts-/finanskonto stopper ✓ («✓ er grå til … en inntektskonto»).
- **«Slik føres det i Fiken»:** posteringen som debet/kredit-tabell (bankkonto og valgt konto) før ✓, med én linje om hva som skjer.
- Byggeklossene ligger i `Foringsdesign.swift` og skal brukes på andre føringssider også (økta, kontingent, bokfør kjøp).

## Bilag på banklinja (0.15.1, Tor 5.12.2026)
- **Trykk på et bilagskort viser bilaget** (ark med Lukk og Velg / Fjern valget øverst). Hold inne: Velg / Fjern valget / Vis bilaget.
- **Valgt bilag kan fjernes:** rad «Fjern valgt bilag» (rød) rett under det valgte bilaget, og sveip på raden. («Uten bilag» inne i «Andre bilag» er borte.)
- **Beløp og retning styrer forslagene:** et bilag med kjent beløp som er et annet enn banklinja, eller en leverandørfaktura på en innbetaling, blir aldri kort eller valgt av seg selv – heller ikke når Fiken foreslår det. I «Andre bilag» står de nederst med oransje «Annet beløp: X». Rekkefølge: samme beløp, samme navn, dato nær, resten.
- **«Påbegynt i Fiken»:** finnes et utkast i Fiken med samme beløp (et feilet forsøk flytter bilaget inn i utkastet), vises det over Bilag med kontomerke, tekst og bilaget, og «Legg bilaget tilbake og slett utkastet» (med spørsmål) – bilaget velges da på linja. Edge-funksjonen `regnskap-utkast` (kilde `regnskap-ios/supabase/utkast/index.ts`).

## Føringsmønsteret i resten av appen (0.16, Tor 5.12.2026: «gjør resten av appen mer likt dette der det gir mening»)
- **Økta, klar linje:** banklinja øverst som på Banklinje-siden. Under: «Kobles til registrert kjøp/salg» (blå, lenke-symbol) med faste grå felt (registrert kjøp, beskrivelse), konto med kontomerke, kontrollene som grønne/oransje rader, og footer om hva Godkjenn gjør (ingenting nytt føres).
- **Kontingent:** «Føres nå» har overskriften «Kjøp – føres som kostnad»; hver klubb viser beløpet i rødt (penger ut), kontoen som kontomerke + navn, og faste felt grå med lås. Ny seksjon «Slik føres det i Fiken» med én debetlinje per klubb og banken i kredit.
- **Bokfør kjøp:** «Hva er kjøpt» har type-overskrift, Beskrivelse med etikett, kontofelt med kontoklasse og advarsel, beløpet i appens farge. «Slik føres det i Fiken» vises når kjøpet er uten mva (med mva fordeler Fiken på inngående mva, så tabellen ville ikke stemt).

## Bevis for bilagene (0.17, Tor 5.12.2026: «gjør det tydelig hvorfor du tror disse vedleggene er korrekte og gjør det lett for meg å verifisere»)
- Appen leser hvert bilag i Fiken-innboksen på telefonen (PDFKit / Apples tekstgjenkjenning, gratis), én gang per bilag (huskes i telefonens mellomlager), og finner beløp, datoer og ord.
- Hver rad under «Andre bilag» viser bevisene: **beløpet** (grønt «1 799,04 står i bilaget», oransje «står ikke i bilaget – største beløp er X»), **datoen** nærmest banklinja (antall dager før/etter), og **ord fra banklinja** (mottaker/melding) som står i filnavnet eller bilaget. Under hvert bevis står linja fra bilaget i grått som sitat, så Tor kan se det uten å åpne filen.
- «Andre bilag» er delt: bilag med grunn øverst (best først), «Annet beløp i bilaget (N)» og «Uten tegn på at de passer (N)» foldet sammen. Mens appen leser: «Leser bilagene på telefonen … 12 av 71».
- Trykk på en rad åpner bilaget med bevisene øverst (sjekk mot det du ser) og Velg øverst til høyre. Sveip til høyre = Velg med en gang. Hold inne = Velg / Vis. (Før valgte trykk bilaget direkte.)
- Det valgte bilaget og kortene øverst bruker de samme bevisene.

## Kontekst ved bilagene (0.20, Tor 6.12.2026: «alltid vis kontekst om du kan og du tror det er nødvendig»)
- Et bilag i Fiken-innboksen har bare et filnavn (f.eks. LIVINGSTEAM.pdf). Appen finner e-posten bilaget kom med i kasserer-postkassen (Edge-funksjonen `regnskap-kilde`, søk på filnavnet) og viser **først i bevisene** en linje med konvolutt: «E-post fra Kari Nordmann 16.9: Utlegg El18», med de første linjene i e-posten i grått under («Utlegg Lokomotiv, Ola Nordmann»).
- Er bilaget videresendt av Tor, vises den opprinnelige avsenderen og teksten. Står avsenderens navn også på banklinja, er linja grønn («– samme navn som banklinja») og teller som bevis.
- Bilagskortene øverst viser det samme kort med konvolutt («Nordmann: Utlegg Lokomotiv, Ola Nordmann»).
- Bare de ti mest lovende bilagene (og det valgte) slås opp, og svaret huskes på telefonen, så det ikke koster mer enn nødvendig.
- Regel for videre arbeid: der appen kan finne konteksten (e-post, chat, kalender, protokoll), skal den vises ved forslaget, så Tor slipper å spørre hvorfor.

## Flere bilag på samme linje (0.21.2, Tor 7.12.2026: «Jeg må kunne velge opp til flere bilag»)
- Første bilag velges med **Velg**. Er ett valgt, sier forhåndsvisningen **Velg også** (legges ved i tillegg), med en liten «Velg bare dette» over bilaget for å bytte ut. Sveip til høyre i «Andre bilag» og hold inne på kort gjør det samme.
- Alle valgte bilag har ramme på kortet og står som rader under kortene (det første med bevisene, resten «Legges også ved»). «Fjern valget» på et valgt bilag tar bare det ut; «Fjern alle N valgte bilag» tømmer.

## Kontoforslaget lærer av titlene (0.21.3, Tor 7.12.2026: «skal ikke den være smart og lære av mine titler og kontoer?»)
- Før husket appen bare den siste kontoen per mottaker/ord, så forslaget ble «samme som forrige kjøp». Nå teller den hvor ofte hver mottaker, hvert org.nr. og hvert ord i titlene har gått til hver konto – i hele kjøpshistorikken i Fiken og i det Tor velger i appen (valg i appen teller dobbelt).
- Alle sporene stemmer sammen. En mottaker som føres på mange ulike kontoer (utlegg) veier lite; da avgjør ordene i tittelen.
- Skriver Tor om Beskrivelse, foreslås kontoen på nytt ut fra tittelen (etter en liten pause). En konto Tor selv har valgt, røres aldri.
- Linja under kontoen sier hvorfor, med tall: «‹lønnskurs› har gått til 6864 alle 16 gangene».

## Søknad om utgiftsdekning (0.25, Tor 7.12.2026)
Tor: «Dette er å regne som en søknad om utgiftsdekning med alle disse linjene og hvert sitt vedlegg … ett Kjøp, 1 sak til jernbanekonferanse-gruppa, 1 utbetaling» og «i Brev skal det bare stå at det skal sendes til Fiken. Mens i Regnskap som mottar den må den da forstå det som ett kjøp».
- Brev sender reiseregning/utlegg med kvitteringer til Fiken som før og merker e-posten i `regnskap_soknad`. I **Innboks** står den øverst under «Søknader om utgiftsdekning» som én rad (person, antall vedlegg, emne). Filene fra den e-posten (i Fiken-innboksen og under «Fra e-post») skjules fra de vanlige listene og telles ikke på merket.
- **Søknadssiden** (`Soknad.swift`): «Til» (navn, kontonummer, om leverandøren finnes i Fiken), «Konto» (meny; 6863 Jernbanekonferansen foreslås for konferansen – Fikens prosjektmodul er ikke på, så «gruppa» = kontoen), «Linjer» med én linje per utgift og kvitteringen som hører til (beskrivelse og beløp rettes ved å trykke; trykk på kvitteringen viser den), Sum, «Sjekk» (oransje: linje uten kvittering, sum som ikke stemmer med skjemaet, manglende kontonummer) og «Vedlegg».
- **Registrer** øverst i søylen (bekreft-plassen) med bekreftelse → edge `regnskap-soknad`: leverandør med kontonummer (lages om den mangler) → ETT ubetalt kjøp med alle linjene og alle vedleggene (nummerert: 1 søknaden, så kvitteringene) → de løse kopiene i Fiken-innboksen fjernes. Betales som én utbetaling i Fiken.
- **Beløpet i hvert vedlegg** (0.51, Tor 9.12.2026: «For hver av de linjene her må du si meg hva du tror beløpet er og oppsummere til slutt», valgte skissen). `BelopIBilag.swift`.
  - Vedlegg-lista: skjemaet først, så kvitteringene. Hver rad: hva den gjelder (linjas tekst, «Skjemaet»), filnavnet lite under, beløpet appen fant til høyre og «Sjekket»/«Ikke sjekket». Er beløpet ulikt linja: oransje, «Linja sier X» og knappen «Bruk X på linja». Overskriften teller «N av M sjekket».
  - Ny seksjon **Sum** nederst (erstatter Sum-raden under Linjer): kvitteringene til sammen, linjene, skjemaet sier, og forskjellen med vedlegget den trolig kommer fra (oransje) eller grønt «stemmer».
  - Trykk på et vedlegg (i lista eller på linja) åpner **samme** visning: sidene som bilder i en vanlig zoom-flate, grønn ramme rundt beløpet appen tror er totalen, og haken (med beløpet) og «Endre» festet rett under rammen – de følger med når Tor zoomer og flytter. Hake = sjekket, og neste usjekkede vedlegg åpnes; når alle er sjekket lukkes visningen. «Neste vedlegg» (›) i søylen.
  - **Endre**: alle beløp appen fant får stiplet ramme – trykk på et, eller dra den grønne rammen dit summen står. Beløpsfeltet står der haken sto (ikke en egen linje nederst – designsjekken). Avbryt/Ferdig i søylen. Ferdig retter også linja. Filer som ikke kan tegnes (regneark): Hurtigvisning og et lite vindu der beløpet skrives.
  - Lest på telefonen med Apples tekstgjenkjenning (gratis). Gjetningen: ord som «Totalt/Sum/Å betale» og teksten ved beløp Tor har valgt før teller mest, så samme beløp som linja, så det største. Lesingen huskes (Caches/belop-i-bilag-v1), det Tor har sjekket huskes per søknad på telefonen.

## Salg uten kundeliste (0.25.1, Tor 7.12.2026: «Hvorfor har denne siden i det hele tatt en lang liste med kunder?»)
- Regelen «ingen rad uten handling» gjelder også Salg. Kundelista på forsiden er fjernet.
- Forsiden: Kurs og viderefakturering, **Ikke betalt** (samme rader som i Oversikt: status/neste steg, sveip til høyre = Påminnelse, trykk = siden «Faktura N» med kanskje betalt, påminnelse og kreditering), søk i fakturaer og fakturalinjer.
- Fakturahistorikken bor nå under **«Ny faktura»** (nederst i søylen): siden «Ny faktura» med «Ny kunde eller tom faktura» øverst og «Tidligere kunder» (siste fakturadato og hva siste faktura gjaldt), søk på kunde eller fakturatekst. Trykk på kunde = kundesiden som før («Pleier å fakturere», fakturaene, «Lik denne»).

## Send faktura (0.27, Tor 7.12.2026)
- Fakturaer sendes fra appen som i Fiken: EHF eller e-post, med kvitteringene fra kjøpene som er viderefakturert lagt ved som dokumentasjon. Standard er slik kunden fikk forrige faktura (NLF: EHF).
- Sending kan ikke angres og bekreftes alltid. «Bare opprett» finnes for utkast, så Tor kan sende test til seg selv først.
- **Forbilde (Tor 7.12.2026):** «Send faktura»-arket «treffer godt på skjæringspunktet mellom mobilvennlig og Fiken/regnskapsprogram». Bruk det som mal for nye ark: grupperte seksjoner med fakta øverst, én seksjon per linje med kilden (kjøp, leverandør, dato) som grå tekst, brytere for valg, sammenhengen («forrige faktura …») i bunnteksten, én farget hovedknapp nederst med det som faktisk skjer i teksten.

## Én føringsside (0.29, Tor 7.12.2026: «Aldri ha dobbelt opp av samme side … Men ja kjør alt dette»)
- Banklinjesiden (`BanklinjeView`) er føringssiden. Innboks og kurssiden åpner den når kjøpet er betalt (bankkonto, forvalgt bilag og kurstekst sendes med).
- `BokforView` er bare inngangen fra et bilag: valget «Betalt – banklinje» (appen finner linja) eller «Ikke betalt ennå» (regning med forfall, samme felt og design som banklinjesiden). Lag aldri en ny føringsside.
- **«Hvordan betales den?» (0.37, Tor 7.12.2026, skisse A+B slått sammen):** to valgrader i stedet for en segmentbryter. «Betalt – kobles til banklinje» sier alltid hva appen fant: grønn hake og linja under når den finnes, oransje «Fant ingen åpen utbetaling på X kr i <kontoer>, <periode>» når ikke. «Betales fra nettbanken» viser forfall og, når den er valgt, tre nummererte steg (bokføres med forfall → legg til utbetaling i Fiken og godkjenn med SMS → banklinja kobles i Superføring). Brev viser bare nettbank-valget, med samme steg.
- **Etter Bokfør av ubetalt regning (0.38, Tor 7.12.2026: «samme i Regnskap som i Brev»):** Fikens side for kjøpet åpnes i et ark (`FikenBetalingsside`, flyttet til `felles/Regnskap/` – samme side som i Brev), så Tor legger den til utbetaling og godkjenner med SMS-koden. Tittelen sier «Lagt til utbetaling» når appen ser at den ble sendt til banken. Ferdig lukker arket og føringssiden.

## Føringssiden er felles med Brev (0.30, Tor 7.12.2026)
- `BokforView` og logikken den bruker ligger nå i `felles/Regnskap/` og brukes også av «Betal i Fiken» i Brev. Endres den, endres den i begge.
- «Fortsett i Regnskap» fra Brev åpner regnskap://bokfor?d=… → samme føringsside med bilaget fra Fiken-innboksen og det Tor fylte ut i Brev (`FraBrev.swift`).


## Klare bilag – den store grønne knappen (0.31, Tor 7.12.2026: skisse A, «Bygg A»)
Bakgrunn: «Det mangler kanskje den viktigste knappen: å faktisk føre inn nye kjøp og salg med vedlegg fra innboksen … så det ser så lett og friksjonsløst ut at jeg vil bare stupe i det.» Skissen viste tre varianter i chatten; Tor valgte A.
- **Øverst i Superføring, over handlingsknappene:** et grønt kort (unntak fra «ingen egne kort», som poengtoppen) med antallet stort, «bilag er klare», «Alt er fylt ut. Du bare sveiper. Ca. N min.» og en hvit knapp **«Start føringen»**. Vises bare når minst ett bilag er klart. Mens appen leter: én rad «Leter etter bilag som er klare til å føres … X av Y».
- **Klart** = bilaget i Fiken-innboksen er lest på telefonen, beløpet står i det, nøyaktig én åpen utbetaling på en av bankkontoene (også kortkontoen) har samme beløp 3 dager før til 10 dager etter kjøpsdatoen, ingen andre bilag peker på samme linje, og appen vet kontoen: et kurs i Nettside Kalender (6864, «<kurs> <dag.mnd> <kategori>», viderefakturering til forbundet) eller en konto fra leverandøren / det Tor har ført før. Linjer som alt står under «Godkjenn klare linjer» eller «Før med bilag» telles ikke to ganger.
- **Økta** er den samme banklinjesiden som ellers (aldri samme side to ganger), én om gangen, «3 av 14», med bilaget valgt og kontoen, teksten og grunnen fylt inn («Listekurs 6.10: datert kursdagen, lunsj»). **Registrer i økta spør ikke en gang til** – trykket er godkjenningen, som Godkjenn på klare linjer. Hopp over nederst. Ferdig-skjermen er den vanlige.
- **«Start»** nederst i søylen starter klare bilag først når det finnes noen.
- Tor så skissen av det som var bygget i etterkant (7.12.2026 kl. 16) og godkjente alt, også Registrer uten ekstra spørsmål i denne økta: «Behold det som det er».
- **Kurs fra kvitteringer:** kurssiden og klare bilag bruker nå teksten telefonen leste i bilaget (dato i kvitteringen, også «Oct 7, 2026» og «07/10/2026», og lunsjsteder som Joe & The Juice og kebab/grill), ikke bare filnavnet. En dato alene gjør ikke et bilag til kurskostnad når det ikke er mat, hotell, snacks eller lokale.

## Tastaturet oppe (Tor 7.12.2026)
- Søylen har da plass til Tilbake og én knapp. Den knappen skal være Registrer/Godkjenn – aldri «…». «Hopp over» og andre ekstra knapper skjules mens tastaturet er oppe (`TastaturVakt.felles.oppe`). Tilbake skjules aldri.
- Alt Tor skriver og velger på en føring autolagres (`Autolagring`), så Tilbake aldri mister endringer.

## Godkjenn utbetalinger (0.40, Tor 7.12.2026: «ja til skissen»)
- Stort indigo kort øverst i Superføring (over det grønne «bilag er klare»-kortet), **bare når** Fiken har betalinger som venter på godkjenning: antall, første mottaker/beløp/forfall, sum når det er flere, og hvit knapp «Godkjenn i Fiken».
- Knappen åpner den samme interne Fiken-siden som etter Bokfør (`FikenBetalingsside`), men på Fikens fellesside **Annet → Utbetalingsoversikt** (`utbetalingsoversikt/`), der flere godkjennes samtidig med SMS-koden. Ingen egen side.
- Dataene: `data/…/utbetaling/utbetalingerTilGodkjenning` (Fikens nettside-kall). Lastes ved oppstart, dra-for-å-oppdatere, når appen kommer fram igjen og når Fiken-siden lukkes.

## Superføring som i Fiken (0.41, Tor 7.12.2026: «Ingen av forslagene dine ser ut som Superføring i Fiken … lag den som en ny side»)
- **Ny fane først: «Superføring»** med symbolet `bolt.shield.fill` (Tor ba om noe som ligner Supermann-logoen; vi bruker et eget symbol, ikke logoen). Appen åpner her. Den gamle forsiden (kort, fliser, året, «Før året kan lukkes») ligger urørt i fanen **«Start»**.
- Bygget likt Fikens Superføring (sett i Fiken 7.12.2026): én liste med ikke-førte banklinjer, **eldste dag først, én seksjon per dag** («23. mars 2026»). Raden: symbol (overføring/kort/Vipps), «Antatt»-merke når Fiken har gjenkjent mottakeren, mottaker i fet skrift, bankteksten under, beløpet til høyre (inn grønt), pil ned/opp.
- **Trykk folder ut forslaget i raden**, som i Fiken: lilla «Forslag»-merke + hva Fiken foreslår (Registrert kjøp fra X / Nytt kjøp med bilag / Nytt kjøp – fant ikke kvittering / Ny innbetaling), en linje forklaring, og knappene **«Alternativer»** (meny: Åpne linja – alle valg, Ignorer linja) og hovedknappen (**Legg til**, Registrer nytt kjøp, Registrer innbetaling, Se over).
- «Legg til» fører med en gang (samme som før). Alle andre hovedknapper åpner **banklinje-siden appen har fra før** – ingen ny føringsside.
- Sveip til høyre på en klar linje = Legg til; sveip til venstre = Ignorer. Bankkonto og «Vis ignorerte linjer» i menyen øverst til høyre.

## Kurssiden som sjekkliste (0.42, Tor 7.12.2026: «Ser bra ut bygg den også»)
- Når et kurs åpnes, er alt skannet. Øverst: **«Alt er klart og trygt å sende»** med stor grønn hake og grønn knapp «Lag faktura til <kunde>» – bare når ingenting mangler.
- Seksjonen **«N av M klare»** (oransje) / «Utgiftene» (grønn): hver utgift som er klar har en **grønn hake** (status, leverandør, dato, beløp). Under ligger **oransje kort** for det som mangler, hvert med hva, hvorfor og knappen som løser det:
  - Ført, men ikke lagt til viderefakturering → Viderefakturer / Oslo dekker (som før).
  - Bilag funnet, ikke ført → «Lunsj er ikke ført» + **«Se kjøpet – alt er fylt ut»** (den vanlige kjøpssiden med bilaget valgt, konto 6864 og viderefakturering til forbundet). Sveip = Hører ikke til.
  - Utbetaling rundt kurset uten kvittering → «12.10 listekurs: 250 kr til Rema» / «Trolig snacks. Ingen kvittering er lastet opp.» + «Åpne banklinja».
  - Lunsj/middag/hotell som pleier å komme, men ikke finnes noe sted → kort uten knapp.
- Når Tor kommer tilbake fra kjøpet eller banklinja, hentes kurset på nytt, så haken blir grønn.
- Erstatter seksjonene «Oversikt», «Ikke lagt til viderefakturering», «Kan mangle», «Bilag som kan høre til kurset» og «Ferdig – N kostnader». Fakturautkast og e-post om kurset står som før.

## «Trolig denne» på kurssiden (0.89, Tor 11.12.2026, skisse v2 – «Ja»)
- Under en oransje rad som «Middag er ikke kommet inn» står blågrønne kort «Trolig denne · <grunn>» med sted · dato og beløp. Matchingen går på sted og dag, ikke beløp (Tor: Olivia 2 856,54 samme kveld i stedet for Peppes ca. 2 000 hører trolig sammen).
- Kilder: banklinjer som ikke er ført (kortkjøpsdatoen i bankteksten), og førte kjøp som ikke er kurskostnader (rpc `regnskap_kurs_kandidater`). Kjøp som teksten sier gjelder noe annet (møte, streik, årsfest …) tas ikke med (Tor: «19.11 var internt møte»).
- Hvert kort viser fire statuser: I Fiken (uregistrert banklinje / ført), Vedlegg, Viderefakturering (ikke merket / merket / i utkast) og Fakturert (nei / faktura N · betalt eller ikke betalt).
- Knappen gjør bare det som gjenstår: «Før som middag og merk til NLF» (samme banklinjeside som før), «Knytt til kurset og merk til NLF» eller «Knytt kjøpet til kurset» (huskes på telefonen, `kursKnyttet-v1`). Sveip: «Ikke denne linja» med angre-boble.

## Lagt til feil kurs eller annet utkast (0.91, Tor 11.12.2026, skisse – «Ja»)
- En kostnad på kurssiden som er merket, ligger i fakturautkast eller er fakturert for et annet kurs, mister den grønne haken: oransje rad med «I fakturautkast for Lønnskurs 11.11» og grunnen (teksten i viderefaktureringen, eller at de andre linjene i utkastet hører til det kurset).
- Knapper: «Flytt til dette kurset» (tas ut av det andre utkastet og legges inn igjen til samme kunde, knyttes hit) og «Hører til <kurs>» (flyttes dit, angre-boble). Fakturert på et annet kurs: bare varsel.
- Samme sjekk i «Trolig denne»-kortene: Viderefakturering blir oransje med kurset, og knappen blir «Flytt til dette kurset».

## Forsidens fliser (Tor 8.12.2026, skisse A – «Ja bygg den»)
- Flisene i Superføring er brede rader, én per handling: symbol i sirkel, tittel, én kort undertekst, antall og pil (›) som viser at det er en knapp. Ingen «neste linje»-forhåndsvisning (Tor: «ser ikke nytten av å vise meg at det er Rema 1000 et sted i den stacken»).
- **«Alt er klart – bare sveip»:** «Godkjenn klare linjer» (grønn, «Bare koble · ca. N min») og «Før med bilag» (blå, «Bilag funnet · ca. N min») er fylt med fargen og har farget kant.
- **«Må letes opp»:** «Mangler bilag» er én grå flis for både inn og ut (Tor: «samme oppgaven, bare på pluss og minussiden»), med «↓ N inn · ↑ M ut». Den gamle «Innbetalinger»-flisa er slått sammen med den. Appen har allerede lett – flisa sier ikke at den søker.
- Vipps-innbetalinger med Vipps-bilag ligger i «Før med bilag».
- **Søknader om utgiftsdekning** (0.46, Tor 8.12.2026: «for usynlig, må ligge som en flis på forsiden»): indigo, fylt flis i «Alt er klart» når det finnes søknader. Trykk åpner den eldste søknaden (samme SoknadView som i Innboks). Alle flisene bruker samme ramme (`FlisRamme`).
- **Fakturautkast** (0.86, Tor 10.12.2026: «for usynlig. Du må lage en flis for de på forsiden»): blågrønn fylt flis nederst i «Alt er klart» når det finnes fakturautkast i Fiken. Trykk åpner det første utkastet i samme side som i Salg (`FakturaEditor`, ark). Utkastene står fortsatt også i Salg.
- **Fest på ført kjøp** (0.49, Tor 8.12.2026, skissen): grønn fylt flis øverst i «Alt er klart» når innboksbilag bare skal festes på et kjøp som alt er ført (`regnskap_innboks_forklaring.fest_kjop_id`). Åpner `FestVedleggView`: én rad per kjøp (flere filer til samme kjøp = én rad), alle huket av fra start, sirkelen huker av/på, trykk på teksten viser bilaget med kjøpet over. «Fest N» i søylen fester og fjerner fra Fiken-innboksen.
  - 0.81 (Tor 10.12.2026: «Trodde du skulle bruke smart logikk»): bilag havner på flisen av seg selv – `regnskap_innboks_auto_fest()` (cron hver time :33) fester når bilagsnavnet nevner et ført kjøp (beskrivelse/leverandør) registrert omtrent samtidig, og bare ett passer. Flisen tar også førte posteringer som ikke er kjøp (innbetalinger, frie føringer): `regnskap_innboks_forklaring.fest_bilag_id` = journalEntryId, raden sier «Festes på føringen …», edge `vedlegg_kjop` med `bilag_id`.
- **Innboks:** bilag i Fiken-innboksen har en grå forklaring (vises i sin helhet fra 0.48, ingen «…») på hvorfor de ligger der, fra `regnskap_innboks_forklaring` (0.46). Uten forklaring vises gjettet som før.

## Banklinjesiden i tre steg (0.44, Tor 8.12.2026: «veldig veldig langt og rotete» – valgte skisse B)
- Under banklinja står tre steg: **1 Bilag**, **2 Føring** (med «Inntekt/Kjøp – føres som …» som overskrift) og **3 Internt bilag** (bare Vipps og tilbakebetaling). Hvert steg er én rad: grønt merke med hake når det er klart, oransje tall og oransje oppsummering når noe mangler, pil som viser at det kan foldes ut.
- Steg som er klare når appen har fylt ut, er sammenfoldet; steg som mangler noe, er åpne. Etter det bestemmer Tor (valget låses, så et steg ikke klapper sammen mens han velger flere bilag).
- Alt innhold er det samme som før, bare inne i stegene: kort, valgt bilag, Andre bilag, Funnet i e-post og meldinger og Vedtak i Bilag; Kunde, Beskrivelse, Konto, advarsel, Viderefakturer og Kalender i Føring; Vipps-overføringen og tilbakebetalingen i Internt bilag.
- **Endret fra 0.15 (Tor sa ja):** de grå låste feltene Dato, Mva, Beløp og Betalt til/fra er fjernet – de står i banklinja øverst, og mva står i bunnteksten til «Slik føres det i Fiken». Den lange forklaringen under Bilag og under føringen er tatt bort.
- Grå ✓ forklares fortsatt øverst (0.14). Når alt er klart, står «Alle steg er klare. ✓ fører …» under stegene.
- «Lagre som utkast» og «Ignorer linjen» ligger under én rad «Utkast og ignorer» nederst. Linjer som bare kobles (Legg til) har Ignorer som egen rad som før.
- **0.45 (Tor 8.12.2026: «Ja gjør det … la meg heller kunne klikke for å få frem kontekst og gjør det lett å skjønne»):** alle stegradene står i ETT kort rett under banklinja. Et åpent steg vises som egne seksjoner under kortet («1 Bilag», «Inntekt/Kjøp – føres som …», «3 Internt bilag»). Den oransje «✓ er grå»-boksen øverst er borte – forklaringen står i bunnteksten under stegkortet, og det oransje steget sier hva som mangler med vanlige ord («Inntekt – velg konto: hva er pengene?»). Kontekst (kalenderen, vedtak i protokollen) ligger bak en rad med antall som Tor trykker på (`KontekstKnapp`). «Funnet i e-post og meldinger» vises fortsatt med en gang når bilaget mangler – det er der bilaget hentes.

## Annen viderefakturering (0.52, Tor 9.12.2026)
- Linjer per kunde, Sum og «Lag faktura». Skal en linje bare ikke være med på én faktura: ta bort haken i Lag faktura-arket.
- Sveip til venstre = «Fjern» → valgboks uten tittel/tekst (0.54): «Fjern kjøpet fra denne fakturaen» (lagres på telefonen, seksjonen «Venter til neste faktura» med «Ta med på fakturaen igjen») og «Fjern kjøpet fra all viderefakturering» (rød, tas ut i Fiken, Angre-boble).
- Trykk på en linje (0.53) = kjøpet bak den (VfKjopView): beskrivelse, stort beløp, betalt når/fra, konto, leverandør, faktureres til, bilag (forhåndsvisning) og «Åpne kjøpet i Fiken».
- **Kilden til bilaget (1.30, Tor 12.12.2026: «Jeg må se kilde. Altså hvor og når kom den til meg»):** under bilaget på føringssiden (vedleggsraden øverst), på kurskortene, på kortene for bilag uten betaling og i Innboks står én eller to grå linjer: hvordan og når det kom til Fiken («Kom på e-post til Fiken fra X 11.12.2026 kl. 10:15 – «emne»», «Lastet opp på Fiken-nettsiden 9.10.2026 kl. 15:44 av deg», «Lastet opp med Fiken-appen …», «Lagt inn av Regnskap eller Claude …»), og den opprinnelige e-posten med samme fil i postkassene («Opprinnelig: e-post fra Arrangementskomiteen til Kasserer 15.10.2026 kl. 13:02 – «…»»), eller «Fant ikke e-posten den kom med – kan ha kommet i en melding eller fra en annen e-post» for opplastinger fra nettsiden. Året står alltid. Data: appen henter fiken.no innkommende-bilag/dokumenter/paginering og lagrer i regnskap_innboks_kilde; regnskap_data.innboks[].kilde_info.
- **Bilag uten betaling (1.29, Tor 12.12.2026, skissen – «Ja»):** kurssiden sier aldri «alt er fylt ut» om et bilag uten betaling. Tre tilfeller: (1) serverens kobling har en banklinje → «Ligger klar i Superføring – åpne banklinja» (samme BanklinjeView som flisen); (2) `uten_betaling` fra serveren → tittel «<Kategori> – betalt med privat kort?» / «– ikke betalt ennå», under: dato · bilag beløp · betalt av <person>, og knappene «Før som utlegg til <fornavn> – N kr» (BokforView, ubetalt kjøp med personen som leverandør → Regninger å betale), «<fornavn> har fått pengene – finn betalingen» (samme BokforView som leter etter betalingen) og «Hører ikke til <kurs>et»; regninger får «Registrer regningen – betales fra nettbanken»; (3) ellers «Se kjøpet og finn betalingen». Superføring har flisen «Bilag uten betaling» (oransje, ikke fylt) øverst i «Må letes opp», som åpner bilagene ett kort om gangen med de samme knappene (UtenBetaling.swift) og «Hopp til neste bilag» i søylen.
- **Bytt konto og ta ut av kurs/viderefakturering (1.28, Tor 12.12.2026, skissen – «Ja»):** på kjøpssiden er Konto-raden en lenke til kontovelgeren (når kjøpet har én linje). Ny konto føres som internt bilag (edge `omfor`, debet ny / kredit gammel, kjøpsdatoen) etter at Angre-boblen er borte; telefonen husker flyttingen (`konto-flyttet-v1`) og viser «Flyttet fra NNNN med internt bilag». Fra kurssiden har siden også seksjonen «Viderefakturering»: «Hører ikke til <kurs>et» (kostnaden står ikke på noe kurs, `knyttet` = ingen) og «Ikke viderefakturer – foreningen dekker N kr selv» (ut av utkastet og viderefaktureringen + Oslo dekker). Begge med Angre i boblen. Fakturerte linjer får ikke «Ikke viderefakturer».

## Svar uten vedlegg i Fiken-innboksen (0.56, Tor 9.12.2026)
- Svarer Tor i en tråd som alt er sendt til Fiken, med bilagsadressen på kopi, lager Fiken en PDF av e-posten. Databasen kjenner dem igjen (`fiken.er_svarstoy`) og gir raden forklaringen «Ditt eget svar uten vedlegg …». Appen sletter ingenting selv: Tor ser over og sveiper «Slett fra Fiken» (angre-boble, slettingen i Fiken skjer først når boblen er borte).

## Vipps fra nettsiden (0.66, Tor 10.12.2026 – skissen, «la meg trykke på linjene»)
- Grønn fylt flis «Vipps fra nettsiden» i «Alt er klart» når det finnes Vipps-utbetalinger med Vipps-bilag (oppgjøret fra CSV-en). Disse linjene står ikke på andre fliser.
- Åpner `VippsSamleView`: én seksjon per arrangement, alle huket av fra start, sirkelen huker av/på, trykk på raden åpner den vanlige banklinjesiden. «Før N» i søylen.
- På banklinjesiden kan arrangementnavnet rettes rett i feltet (lagres i `regnskap_vipps_del` når tastaturet lukkes eller siden forlates).
- Føring: hver linje som Vipps-salg (3908), så ett internt bilag per arrangement 3908 → 6861 med arrangementnavnet i teksten (søkbart i Fiken), Vipps-bilaget lagt ved én gang. Gebyr på nettsalget på 7770.

## Les alle bilag først, grupper én gang, husk resultatet (0.67, Tor 10.12.2026 – FAST REGEL)
Tor: «Bruk lengre tid og mer logikk og se gjennom alle bilagene først og så grupper de korrekt med en gang. Cache resultatet, ikke søk det opp linje for linje når du skal behandle de. Gjør dette for alle vedlegg og bilag alltid.»
- Når appen skal koble mange banklinjer til bilag/vedlegg: finn alt i ÉN omgang for hele lista (ett kall/én gjennomgang), grupper der, og lagre svaret (minne + Caches). Samle-flisen og banklinjesiden skal lese det samme lageret – aldri slå opp på nytt per linje, så de aldri kan vise ulikt.
- Vipps: `VippsSamleModell.delt` henter oppgjøret for alle Vipps-linjer med rpc `regnskap_vipps_for_linjer` og lagrer det i `Caches/vipps-oppgjor-v1.json`. Banklinjesiden bruker `oppgjor(for:)`.
- Oppgjøret/bilaget er fasit for teksten: en lært tekst fra en tidligere føring hos samme avsender (f.eks. «Vipps-salg NLF Sommerfest 6.6.2026») skal aldri overstyre arrangementet bilaget sier.

## Kortholder (0.69, Tor 10.12.2026)
- Føring-steget har feltet «Kortholder – kort *NNNN» når bankteksten har et kortnummer. Skrives rett i feltet og lagres av seg selv.
- Historikk i `regnskap_kort`: bytter Tor navn på en kortholder senere, gjelder det fra den dagen. Retter han innen 30 dager etter at navnet ble satt, gjelder det bakover (rpc `regnskap_kort_sett`).
- Oppsummeringen viser «Betalt fra <bankkonto> med kort *NNNN (kortholder på kjøpsdatoen)».

## Bilag fra e-posten – én gjennomgang for alle linjene (0.70, Tor 10.12.2026, valgte skissen)
Tor: e-postsøket «finner bare gammelt shit», foreslo en CargoNet-regning som alt lå til forfall, og sa aldri at noe faktisk stemte.
- Edge `regnskap-epostindeks` leser hver e-post med vedlegg ÉN gang og lagrer beløp + fil-hash i `regnskap_epost_lest`/`regnskap_epost_vedlegg`. Hvilke e-poster: Gmail-søket i config-raden `regnskap-epostsok` (kvittering/faktura/receipt … med PDF eller bilde, ikke reklame, fra 75 dager før eldste ikke-førte linje – ca. 390 e-poster 10.12.2026; hele postkassen var 9 600). Kjøres i timeskjøringen (cron `fiken-hent`, Tor 10.12.2026: «gjør det på timeskjøringen») og når appen henter data (`EpostForslag.oppdater`). Bruker ingen Claude-kvote. Bildevedleggene leser appen selv (Vision, gratis).
- `regnskap_bilag_finn()` samkjører alle linjene i SQL: bare eksakt beløp, e-post 60 dager før til 20 dager etter linja, ikke vedlegg som ligger på et kjøp eller i innboksen i Fiken (samme fil), ikke e-post sendt til Fiken, ikke beløp der et kjøp alt er registrert. Én e-post per linje. Kjøres også når banklinjene lagres (trigger). **Fra 12.12.2026 er dette en del av `regnskap_koble()`**: forslagene ligger i `regnskap_kobling` (kilde `gmail`), `regnskap_bilag_finn()` kjører bare hele jobben, og tabellen `regnskap_bilag_forslag` er borte. Nytt: bare banklinjer som faktisk er åpne, og e-post fra private postkasser eller til kortkjøp i valuta foreslås bare når avsenderen står i bankteksten.
- Banklinja: finnes et forslag, legges vedlegget i Fiken-innboksen og velges av seg selv, med raden «Fra e-posten: avsender · dato» og «X kr står i vedlegget · ikke brukt i Fiken» i grønt, og «Ikke dette bilaget» (huskes i `regnskap_bilag_avvist`). Bilag-steget sier «Fra e-posten – stemmer med linja».
- «Funnet i e-post og meldinger» viser bare treff med samme beløp. Det trege søket i hele postkassen per linje og «Fra samme person – annet beløp» er tatt bort.

## Fakturautkast i Salg (0.71, Tor 10.12.2026: «jeg ønsker å endre antall i Regnskap også» – skissen godkjent)
- Ny seksjon **«Fakturautkast · N»** i Salg, rett under «Kurs og viderefakturering»: kunde, antall linjer og fakturatekst, sum til høyre.
- Trykk åpner **samme side som Ny faktura** (`FakturaEditor`, ingen ny side), med tittelen «Fakturautkast». Antall, pris, tekst, kunde og datoer endres rett i feltene og **lagres i Fiken av seg selv** (undertittel «lagret i Fiken» / «lagrer» / «endret»). Ingen Lagre-knapp.
- «Lag faktura» øverst gjør utkastet om til faktura etter bekreftelse, som før. Send etterpå som før.
- Sveip til venstre = «Slett utkastet», med angre-boble; slettingen i Fiken skjer først når boblen er borte.
- Ark (som Ny faktura), ikke push – siden har egen navigasjon.
- 0.72 (Tor valgte skissen): nedtelling øverst på Start/Superføring (`EpostNedtelling`) – «Leter etter glemte bilag i e-posten», «N av M e-poster lest · K bilder venter», prosent og fremdriftslinje, og teksten «Fremgangen lagres. Lukker du appen, fortsetter den neste gang du åpner den, og hver time i bakgrunnen.» Vises bare mens noe gjenstår. Tall fra rpc `regnskap_epost_status`.
## Fanene byttet om, og Regnskap-lista kompakt (0.73, Tor 10.12.2026, valgte skisse B)
- Fanene: **Superføring** (den gamle forsiden med kort og fliser, `bolt.shield.fill`, appen åpner her), **Regnskap** (Fiken-lista med ikke-førte banklinjer, `building.columns`, med antall), Innboks, Salg, Oversikt. Erstatter rekkefølgen fra 0.41.
- Regnskap-lista: én linje per banklinje, eldste først, i én seksjon: dato (dd.MM) til venstre, **butikken/leverandøren** i fet skrift, « · fornavn» i grått for utlegg (Til: person) eller kortholder som ikke er Tor, beløpet til høyre (inn grønt). Ingen symbol, ingen «Antatt»-merke, ingen banktekst («OPPGAVE …»), ingen pil ned. Trykk folder fortsatt ut Fikens forslag.
- **Alle kontoer** (0.74, Tor 10.12.2026, valgte skisse A): øverste valg i kontomenyen, «Alle kontoer (N)». Én blandet liste, eldste først, kontoen i grått bak navnet (« · Drift», « · Kort»). Valget huskes. Ignorerte linjer vises bare for kontoen som sist var valgt.
- Butikken: fra kortteksten for kortkjøp («POWER Storo», «Kiwi 364 Byport»), ellers Fikens motpart.
- 0.78 (Tor valgte skissen 10.12.2026): raden «Les selv» under nedtellingen i Superføring (oransje firkant, antall til høyre) – bare når telefonen har gitt opp filer (5 forsøk). Lista: filnavn, avsender · dato, sveip = «Ikke et bilag» med angre-boble. Fila åpnes med Hurtigvisning, med et lite ark nederst: «Beløp på bilaget», «Lagre beløpet og let etter banklinja» (fylt) og «Ikke et bilag – fjern fra lista» (ramme). Nedtellingen teller bildene med og når aldri 100 % mens noe gjenstår.

- **Én kobling for hele appen** (0.83, Tor 10.12.2026: «hvorfor svikter logikken om igjen»): `regnskap_koble()` på serveren (cron :33 og :48, og hver gang telefonen sender tekst den har lest via `regnskap_tlf_tekst`) kobler alle bilag (Fiken-innboksen og kasserer-e-posten) mot banklinjer som ikke er ført (begge veier, også returer) og mot førte posteringer (`fiken.posteringer`). Svaret står i `regnskap_kobling`; Fest-flisen, «Fra e-post» og de grønne klare bilagene leser herfra. Krever entydig treff; uten dato i bilaget må navnet på banklinja stå i bilaget. Returer føres på samme kostnadskonto som kjøpet (krediteres). Ingen KI. **Én serverjobb, én resultattabell (12.12.2026):** reglene står i `regnskap-ios/supabase/sql/koble.sql` (`regnskap_koble_beregn()` regner, `regnskap_koble()` skriver). Navnetreff mot kjøp (før `regnskap_innboks_auto_fest`) og e-postforslagene (før `regnskap_bilag_finn`) er slått inn. Banklinjer som er ført etter at appen sist hentet (`regnskap_banklinjer_status.fort_id`) regnes som ført: bilaget kobles til føringen, ikke til linja. Førte kjøp finnes også på KID eller fakturanummer, og en betaling uten bilag og uten navnetreff kobles bare innen 3 dager. Datoer med månedsnavn leses når bilaget ikke har dato med tall. Kontoforslagene (KI) får bare åpne linjer. `KlareBilag` på telefonen regner bare selv når serveren ikke har noe svar for bilaget: har serveren en banklinje som ikke lenger er åpen, eller et kjøp bilaget skal festes på, foreslår ikke telefonen en annen linje (1.39). Appen lagrer kronebeløpet (Fikens `linjeBelop`) for kortkjøp i valuta; `regnskap_banklinjer_status` har både `belop_nok` og `belop_valuta`.

## Fakturautkast i Salg, gruppert (0.92, Tor 11.12.2026, skisse A)
- Utkast laget fra viderefaktureringen (kurs og annen viderefakturering) står bare i «Kurs og viderefakturering», ikke i Salg.
- Resten grupperes etter fakturateksten: overskrift = første del av teksten («Profilprodukter · 9 utkast»), hele teksten under i grått. Utkast uten tekst: «Andre fakturautkast», sist.
- Én rad per kunde med kort navn («Lokomotivpersonalets Forening Hamar» → «Hamar», forbundet → «Forbundet»), «N linjer» under, beløp til høyre. Hvit/grå tekst (`Color(.label)`/`.secondaryLabel`) – knappen farget før all tekst blågrønn.
- «Viderefakturering uten kurs» på kurssiden: trykk på en linje åpner kjøpet (VfKjopView, samme side som i Annen viderefakturering). Beskrivelsen brytes i stedet for å kuttes med «…».
- **1.01 (Tor 11.12.2026: «Laget ikke jeg et utkast med disse?»):** «Viderefakturering uten kurs» viser bare linjer som ikke ligger i et utkast (summen også). Linjer i et fakturautkast står i egen seksjon per utkast, «Fakturautkast · <fakturatekst>» med sum, linjene (åpner kjøpet) og «Åpne utkastet i Fiken».
- **1.02 Vedlegg (Tor 11.12.2026: «Bygg så jeg kan klikke et sted for å åpne. Gjelder alle steder i appen det er et vedlegg»):** Kvitteringene i Send faktura / fakturautkastet åpnes ved trykk på navnet (FilVisning med `fikenUrl`, edge `regnskap-faktura/fil`); bryteren til høyre velger om den legges ved. Stygge maskinnavn vises som «Bilag fra <leverandør> · <dato>» (`VedleggNavn.lesbart`), eller navnet KI-sjekken har laget (tabell `regnskap_vedlegg_navn`, nøkler `fiken-kjop:<id>:<filnavn>`, `innboks:<document_id>`, `epost:<id>`; innboksnavnet kommer via `regnskap_data`).
- **1.02 Ingen ellipser (Tor 11.12.2026: «aldri vis elipser»):** alle `lineLimit(1–3)` som kuttet tekst er fjernet i Regnskap og felles/Regnskap (unntatt tallceller med `minimumScaleFactor`). Lang tekst brytes. «… apr..» (dobbelt punktum i bankliste-søket) rettet.

## Forsiden 1.07 – alt er fliser (Tor 11.12.2026, skisse A – «Lag A»)
Erstatter «den store grønne knappen» (0.31). Tor: toppen «spiser absolutt all vertikal høyde og ser shit ut».
- **Undertittel:** «Alle kontoer · N ikke ført». Forsiden viser alltid alle bankkontoene (kontomenyen velger bare for lister som gjelder én konto).
- **E-postsøket** er én tynn rad: konvolutt, «Leser e-post · X av Y» / «E-post lest · N bilder igjen», tynn stripe og prosent. Ingen forklaringstekst under. «Les selv» står som før.
- **«Bilag er klare»** er en vanlig grønn flis (FlisRamme, `play.fill`) øverst i «Alt er klart – bare sveip»: «Alt fylt ut · ca. N min». Trykk starter økta som før. «Start» i søylen er uendret.
- **«Regninger å betale»** (indigo, ny flis): kjøp ført i Fiken uten betaling (`a_betale`), «Neste forfall dd.mm». Trykk åpner regningen med først forfall i samme side som «Regninger vi skal betale» i Oversikt (KjopDetaljView).
- Rekkefølge i «Alt er klart»: Bilag er klare, Fest på ført kjøp, Vipps fra nettsiden, Godkjenn klare linjer, Før med bilag, Søknader, Fakturautkast, Regninger å betale. «Må letes opp» under.

## Banklinjesiden på én skjerm (1.10, Tor 11.12.2026: «kortene tar for stor plass … må scrolle 2-3 sider» – valgte skissen)
- **Erstatter stegkortet fra 0.44/0.45.** Ingen «1 Bilag / 2 Føring / 3 Internt bilag»-rader å folde ut: seksjonene Bilag, «Kjøp – føres som kostnad»/«Inntekt – føres som salg», Internt bilag (bare Vipps/tilbakebetaling) og «Slik føres det i Fiken» står alltid åpne.
- **Banklinja er én rad** (`BanklinjeKompakt`): pil, «d.m · hvem · bankkonto», beløpet i farge og en lås. Trykk viser teksten fra nettbanken og hvem Fiken kjenner igjen. Er Fiken og nettbanken uenige om navnet, står en oransje linje under. Ingen overskrift eller bunntekst.
- **Valgt bilag er én rad:** symbol for kilden, logisk navn (`Bilagsnavn.tittel`), grønn hake med beløpet når det stemmer (oransje «Annet beløp» når ikke) og «Bytt». Trykk på navnet åpner bilaget. «Bytt» viser forslagene, e-posten, «Andre bilag» og søket som før; velges et annet bilag, går raden tilbake til én linje.
- **Føringen:** etikett til venstre, verdien i appens farge til høyre (Beskrivelse uten blyant, Konto med kontomerke og navn). Hvorfor appen foreslo kontoen ligger bak ✦-knappen (`HvorforKnapp`, popover) – ikke som tekst. Kortholder vises bare når bilaget mangler. Mangler noe, sier bunnteksten «✓ er grå: mangler …» i oransje.
- **Slik føres det i Fiken · uten mva:** to rader, «Debet»/«Kredit», kontomerke (+ bankkontoens navn) og beløp. Føringskontoens navn står ikke en gang til.
- «Lagre som utkast» og «Ignorer linjen» er to små knapper nederst uten bakgrunn.

## Forsiden i Superføring: fast toppseksjon (1.11, Tor 11.12.2026, skisse B)
- Øverst står alltid én seksjon med to tynne rader (`EpostNedtelling(kb:)`): «E-post 25/100 · bilag 31/31» med fremdriftslinje, og KI-raden (`KISjekkRad`): «KI-sjekk for N min siden» + «Kjør nå».
- Radene forsvinner aldri – de viser «E-post lest · bilag sjekket» når alt er ferdig, så skjermen ikke hopper. Den gamle «Leter etter bilag …»-raden er fjernet.
- E-posttelleren viser bare denne økta: det som er lest siden appen ble åpnet av det som var igjen da (Tor: «det som er søkt gjennom er ikke relevant»).
- KI-sjekkens kontoforslag (`regnskap_ki_konto`, edge `regnskap-kikonto`) brukes før det appen har lært, på banklinjesiden og i klare bilag. Et sikkert kurs i kalenderen vinner likevel.
- **Internt møte skal navngis (Tor 11.12.2026):** sier appen eller KI-sjekken at et kjøp gjelder servering på et internt møte, skal det alltid stå hvilket møte og hvilken dato («Servering styremøte 3.12.2026», hvorfor: «Styremøte 3.12.2026 samme dag»). KI-sjekken (edge `regnskap-kikonto`) får foreningens møter fra `mote_moter` (organ «… Osloforeningen»). Møtet kan være fra dagen før til 2 dager etter kjøpet (mat kjøpes ofte dagen før). Finnes det ikke et slikt møte, skal den ikke påstå internt møte, og forslaget er usikkert.
- **Kursvinduet (Tor 11.12.2026, `Kurs.iKursvinduet`):** en ikke-ført banklinje regnes som kurskostnad etter kategori. Kortkjøp (dato i kortteksten): snacks fra dagen før kurset til siste kursdag, lunsj og middag til dagen etter siste kursdag, hotell/annet to dager før til tre dager etter. Faktura/overføring uten kortdato («noen sender faktura på slutten av måneden»): lunsj, middag og hotell inntil 35 dager etter kurset, snacks bare til tre dager etter. Rema 9.5 (kort, Holmenkollstafetten) hørte ikke til listekurset 5.–6.5.
- **KI-sjekken ser Nettside Kalender (Tor 11.12.2026):** appen sender hele kalenderen (15 måneder) til `regnskap_nettside_hendelser` høyst hver 6. time; edge `regnskap-kikonto` v5 bruker den til å knytte mat på kort samme dag som et arrangement til 6861 med arrangementets navn.
- **«Hører ikke til listekurset» (Tor 11.12.2026: «Sveiping bare gjør noe rart»):** forslag på kurssiden (banklinjer uten kvittering, bilag og «Trolig denne») har en synlig grå knapp «Hører ikke til <kurstype>et» med angre-boble – ikke sveip. Valget huskes per kurs (`avvist`, nøkkel kurs|l-<linje>).

## Oppfølging og Salg med merker (1.25, Tor 11.12.2026)
- Fanen **Oversikt heter nå Oppfølging** (samme side, samme ikon). Merket teller forfalte fakturaer som må purres: forfalt, ingen påminnelse sendt og ingen innbetaling som kan passe (de oransje radene).
- **Salg** har merke for fakturering og viderefaktureringer som må gjøres: kurs klare til faktura (også i utkast), annen viderefakturering (én per kunde, utkast hver for seg), andre fakturautkast og opprettede fakturaer som ikke er sendt.
- **Salg har bare fokus på å lage nye fakturaer:** seksjonen «Ikke betalt» er fjernet derfra – den var en kopi av Oppfølging.
- **Ingen undermeny for kurs og viderefakturering:** kursene (per år), viderefaktureringen og fakturautkastene står i egne kort rett på Salg, sammen med «Opprettet, ikke sendt». Seksjonene er de samme som på Kurs-siden fra Superføring (`KursSeksjoner`). Ny faktura er fortsatt +-knappen i søylen. Tor: «ikke helt fornøyd» med skissen – bygget så vi kan flikke.

## Kvitteringsboble, én banklinjeliste og kursfaktura uten ekstra spørsmål (1.33, 12.12.2026 – Tor: «kjør på, kan angres»)
- **Kvittering = boble nederst, aldri OK-boks.** `store.melding` vises av `KvitteringBoble` (RegnskapApp.swift): grønn hake + teksten, samme plass og glass som angre-boblen, borte etter ca. 6 s (9 s for lange tekster). «+N poeng» står fortsatt i teksten. Feil er ikke kvitteringer: de går til `store.feil` («Noe gikk galt», knappen «Lukk»). Sett aldri en feil i `store.melding`.
- **«Alle linjer» er samme liste som fanen Regnskap** (`Banklinjeliste` i FikenSuperforing.swift). Den gamle `AlleLinjerView` med egne seksjoner er fjernet. Fra forsiden viser den alltid alle kontoene (uten kontovalg). Søk («Tekst eller beløp») og «Legg til alle klare (N)» fulgte med inn i den felles lista – også i fanen.
- **Utfoldet rad har synlig «Ignorer»** (til venstre for «Alternativer»; bare symbolet når raden er trang). Ignorer gir angre-boble, også fra sveip og meny.
- **Fullt sveip fører ikke i Fiken lenger.** Sveip til høyre viser «Legg til»/«Betaling», og trykket fører (føring kan ikke angres i appen).
- **Kursfaktura:** «Lag faktura» i arket lager utkastet uten å spørre og går rett til Send faktura; knappen heter «Lag faktura» både øverst og nederst. Den ene bekreftelsen står før sendingen. Etterpå boble, ikke boks. Linjevalg og tekster settes fortsatt i arket før Send (ikke slått sammen til ett ark ennå).

## Lesbar EHF (1.35, 12.12.2026 – funksjonsgjennomgangen, Tor: «kjør på, kan angres»)
- **Alle bilagsfiler vises av `BilagFilVisning`** (EHFVisning.swift): Fiken-bilag, e-postvedlegg, kvitteringer fra meldinger og «Les selv». Lag aldri en egen visning av en bilagsfil.
- Er fila en EHF-faktura eller -kreditnota (UBL-XML), vises en gruppert liste i stedet for rå XML: Fra (navn og org.nr.), Fakturanr., Dato, Forfall, KID, linjene med tekst og beløp uten mva, så Uten mva, Mva og «Sum å betale» (annen valuta enn kroner står etter beløpet). Bare felt som finnes i fila, vises. Lange navn og linjetekster brytes, aldri «…».
- Nederst: raden **«Vis rå fil»**, som åpner fila i Hurtigvisning som før. Alt annet enn EHF (PDF, bilder, annen XML) vises i Hurtigvisning som før.
- Visningen leser bare. Den endrer ingenting i føring, kobling eller sending til Fiken.

## Synlige knapper i Innboks, «Del» og «Nytt bilag» (1.36, 12.12.2026 – funksjonsgjennomgangen runde 3)
- **Skisse 1 valgt av Tor 12.12.2026** (med «Mer» som tre prikker, ikke ordet): bilag i Fiken-innboksen har prikker helt til høyre på raden (`ellipsis`, 44 pt, «Flere valg») med «Endre navn» og «Slett fra Fiken-innboksen». Vedlegg fra e-post har to små knapper under teksten: «Til Fiken» (fylt) og «Ikke bilag» (ramme). Knappene kaller de samme funksjonene som sveip og langt trykk, som er beholdt, og angre-boblen er som før. Bunnteksten som forklarte sveip er fjernet. Fakturautkast i Salg har de samme prikkene med «Slett utkastet».
- **Skisse 6 valgt av Tor 12.12.2026:** (a) `BilagFilVisning` og `BelopVisning` har «Del» i søylen (`ShareLink` med fila som alt ligger på telefonen). (b) Innboks har «Nytt bilag» nederst i søylen (uthevet, kamera) med menyen «Ta bilde», «Velg fra Bilder», «Velg fil» (`NyttBilagKnapp` i NyttBilag.swift). Fila lastes opp til Fiken-innboksen med `last_opp` som «Kvittering d.M.yyyy», og så åpnes den vanlige kjøpssiden (`BokforView`). Feil vises som feilmelding. Knappen fører ingenting selv.
- Mangler: `FilVisning` i `felles/Regnskap` (bilag uten lest beløp på kjøpssiden, Fest vedlegg, vedlegg i Send faktura) har ikke «Del» ennå – den deles med Brev.

## Aritma-innlogging på Fiken-siden (12.12.2026, felles med Brev)
- **Skissen valgt av Tor 12.12.2026, uten Face ID:** Fiken-siden (`FikenBetalingsside`, felles/Regnskap) har en nøkkel i søylen («Aritma-innlogging»). Den åpner arket «Aritma-innlogging» med Brukernavn og Passord (Avbryt / Lagre, «Slett innloggingen» når den finnes). Dras arket ned, lagres det som er skrevet; Avbryt lagrer ikke.
- Innloggingen ligger i nøkkelringen på denne enheten (`kSecAttrAccessibleWhenUnlockedThisDeviceOnly`, ikke iCloud), ikke delt mellom Regnskap og Brev – lagres én gang i hver app. Ingen Face ID (Tor: telefonen er låst uansett, og SMS-koden kommer til samme telefon).
- Når Aritma (vinduet Fiken åpner) har tomme felt for brukernavn eller passord, fyller appen dem inn og trykker Fortsett. Skriptet sender bare hvilket felt som mangler; passordet sendes bare inn i rammer på Aritmas adresse. SMS-feltet merkes som engangskode, så iPhone kan foreslå koden fra Meldinger.
- Status står i undertittelen: «Trykk nøkkelen for å lagre Aritma-innloggingen», «Fyller inn Aritma-innloggingen», «Skriv koden fra SMS-en», og «Aritma godtok ikke passordet – trykk nøkkelen» (da fylles ingenting mer inn før innloggingen er endret).

## Kurssiden: kort sjekk og forslagslista (1.38, Tor 12.12.2026, skissene v1–v4 – «Lag den og bruk rød»)
- **Øverst bare merker:** grønne merker per kategori som er kommet inn («✓ Snacks», «✓ Lunsj 2 av 2», «· fakturert» når alt er fakturert; trykk = kjøpet med vedlegget, meny når det er flere), oransje «Lunsj 1 av 2 · Finn ›» for det som mangler, og rødt «Avvist N ›». De store radene med grønne haker, den oransje «Lunsj: 1 av 2 kursdager»-boksen, «Trolig denne»-kortene og den grå regelteksten («Forbundet dekker …») er tatt bort. Kort som krever handling (ikke lagt til, bilag ikke ført, banklinje uten kvittering, annet kurs, venter på kvittering) står som før.
- **«Ferdig – N kostnader» er fjernet** (Tor: «Det som står der er ikke Ferdig, det er vekk og borte»). Fakturert vises i merkene; det foreningen betaler selv står i forslagslista under «Avvist av deg».
- **Forslagslista** (`KursForslag.swift`, ark): alle kurskostnader, førte kjøp og uførte banklinjer fra 6 dager før til 7 dager etter kurset. Hver rad: kalenderbrikk (dagen stort, «kjøpt»/«faktura»/«belastet» under, kategoriens farge øverst), tittel = leverandøren eller Fiken-teksten (aldri «Kontantkjøp»), grå linje med kilde og betalt/forfall, og grunnene hver på sin linje i sin farge: dato (oransje), sum (rosa), type (lilla), annet kurs med navn og dato (blå). Ingen fargeforklaring. «Trolig denne» = ingen grunner; «Passer nok ikke» sortert etter færrest grunner.
- Trykk på teksten = kjøpet med vedlegget (VfKjopView) eller banklinja – samme sider som ellers. Knapper: «Bruk» (knytter kjøpet til kurset og merker til forbundet; banklinje åpnes for føring) og «Ikke aktuell» (raden går til Avvist, Angre i boblen; gjelder bare dette kurset).
- **«Avvist av deg for dette kurset» er RØD** – bevisst unntak fra «rødt stresser»: Tor 12.12.2026: «når det er jeg som velger at dette er noe jeg ikke vil se … så kan det være rødt for da ser jeg ikke på det igjen». «Endre» åpner en valgboks med hele handlingen («Bruk på kurset og fakturer forbundet», «Hører ikke til noe kurs», «Vis som forslag igjen»).
