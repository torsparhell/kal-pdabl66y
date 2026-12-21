# Design – Regnskap: Forsiden og Superføring

Flyttet uendret fra `DESIGN.md` 12.12.2026, i samme rekkefølge (eldst først). **Nyere seksjoner går foran eldre** når de sier noe annet om samme skjerm. Reglene for hele appen står i `DESIGN.md`.

## GJELDER NÅ (sammendrag skrevet 12.12.2026 – les dette først)
Skrevet ut fra seksjonene under og et søk i koden (`RegnskapApp.swift`, `Superforing.swift`, `FikenSuperforing.swift`, `Okt.swift`, `KlareBilag.swift`). Sier sammendraget og en seksjon forskjellige ting, gjelder den NYESTE seksjonen og koden – rett da sammendraget. Ny beslutning: ny seksjon nederst OG oppdater punktet her.
- **Fanene:** Superføring (`bolt.shield.fill`, appen åpner her), Regnskap (lista som i Fiken, `FikenSuperforingView`), Innboks, Salg, Oppfølging. (0.41, og «Fanene byttet om» 0.73 i `DESIGN.md`.)
- **Superføring-forsiden er fliser** (1.07 + 8.12): brede rader i `FlisRamme` med symbol i sirkel, tittel, én undertekst, antall og pil. Ingen store kort øverst, ingen to-kolonners knapper, ingen forhåndsvisning av neste linje.
- **Statuskortet øverst** (2.36, Tor 21.12.2026, skissen): én rad som aldri forsvinner, med én beskjed – «Alt sjekket» (grønn hake, «Grundig KI-sjekk HH:MM · hva den fant», ingen knapp), «N bilag til grundig KI-sjekk» med «Sjekk nå» (bare når noe venter; starter ellers av seg selv ca. 30 min etter), «Leser N nye bilag» (bare nye filer telles) eller «Grundig KI-sjekk går». Trykk på raden: «Grundig KI-sjekk»-siden med det som venter og hva sjekken så på og gjorde. E-post/bilag-telleren og «Kjør nå»/«Ukessjekk» er borte. «Les selv» som før. Undertittel «Alle kontoer · N ikke ført».
- **«Alt er klart – bare sveip»**, i denne rekkefølgen: Bilag er klare, Fest på ført kjøp, Vipps fra nettsiden, Godkjenn klare linjer, Før med bilag, Søknader, Fakturautkast, Regninger å betale. **«Må letes opp»** under: «Mangler bilag» er én grå flis for inn og ut, og **«Kvittering ettersendes»** (oransje, ikke fylt, 15.12.2026) for fakturerte linjer uten kvittering. Fliser med 0 vises ikke.
- **Godkjenn utbetalinger** (0.40): eget indigo kort bare når Fiken har betalinger som venter – åpner Fikens utbetalingsoversikt i den interne Fiken-siden. (Ikke sjekket om det nå er en flis; koden ligger i `GodkjennUtbetalinger.swift`.)
- **Under flisene:** året med tolv felt og «À jour til og med <måned>», og «Før året kan lukkes» (kontroll mot banksaldo, fakturer kurs, alle linjer). **«Start»** nederst i søylen starter klare bilag først, ellers den letteste handlingen.
- **Økta:** én linje om gangen («3 av 17»), Godkjenn/Registrer øverst i søylen uten ekstra spørsmål, Hopp over nederst, ingen «…»-meny, fanelinja skjult. Samme banklinjeside som ellers – aldri en egen føringsside.
- **Ingen poeng i Regnskap** (0.6.1): linjer igjen og ført i dag, «✓ Ført», konfetti bare når en hel måned er ført. Poengene lagres i bakgrunnen for Gjøreliste.
- **Regnskap-fanen** (0.41): eldste dag først, én seksjon per dag, trykk folder ut forslaget med «Alternativer» og hovedknapp. Sveip høyre = Legg til, venstre = Ignorer.
- **Regler som gjelder uansett utseende:** hva «klart» betyr (0.31), kontingent er en del av «Før med bilag» (0.10), internt møte skal navngis med møte og dato, kursvinduet per kategori, og «Hører ikke til …» er en synlig knapp, ikke sveip (alle 1.11).

**Erstattet – les ikke som gjeldende utseende:** poengtoppen og poeng per økt i 0.6 (→ 0.6.1) · de store handlingsknappene i to kolonner i 0.10 (→ flisene 8.12) · det store grønne kortet «Start føringen» i 0.31 (→ grønn flis 1.07) · raden «Leter etter bilag …» (→ fast toppseksjon 1.11) · «Innbetalinger» som egen flis (→ «Mangler bilag») · fanen «Start» med den gamle forsiden i 0.41 (→ 0.73).

# Historikk – beslutningene slik de ble tatt, eldst først

## Bank (0.2)
- Liste over linjer som ikke er ført, nyeste først; sveip til venstre = Ignorer (angre-boble). Ignorerte linjer nederst, dempet.
- Linje: beløp/dato/tekst, «Fikens forslag» (beste først, stjerne), «Bilag som kan passe» med eget søkefelt, «I e-posten, med samme beløp».
- «Legg til» og «Registrer» krever bekreftelse. «Registrer» ligger øverst (bekreft-plassen); «Lagre som utkast» er en vanlig rad.
- Fiken-innlogging spørres ved oppstart hvis den mangler, og står som første rad i Bank-fanen så lenge den mangler.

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

## Forsiden er handlinger for hele året (0.10, Tor 5.12.2026: «Hvorfor er ikke forsiden noen store knapper … som gjør det lettere for meg å faktisk starte å gjøre noe?» – «arbeid med året»)
Bakgrunn: 0.7-forsiden var en statusrapport låst til eldste måned. I mars fantes bare «Mangler bilag», så «letteste først» pekte på det tyngste, mens klare linjer i senere måneder var skjult.
- **Øverst: store handlingsknapper** i to kolonner, som smartlistene i Påminnelser (farget symbol, stort antall, tittel, én linje om hvordan). Gjelder **hele året**, eldste linjer først. Knapper med 0 vises ikke. Rekkefølge: **Godkjenn klare linjer** (grønn), **Før med bilag** (blå, også kontingent), **Innbetalinger** (blågrønn), **Finn manglende bilag** (oransje). Trykk starter økta (én linje om gangen, som før).
- **Kontingent er en del av «Før med bilag»** (Tor: «er jo bare Før kjøp fra innboksen, bortsett fra at vedlegget kan være likt for flere linjer»): økta tar kontingentutbetalingene først (én side per utbetalingsdag, samme ark som bilag for alle klubbene, Hopp over nederst), så de andre linjene. Finnes ikke noe ark laget innen tre uker fra utbetalingen, velges ikke noe ark: siden sier «Fant ikke arket for denne utbetalingen» og spør om det er glemt å laste opp (dra ned for å oppdatere, eller velg ark selv).
- **Under: året** (ikke én måned): «2026 · N linjer igjen», tolv felt med antall igjen i hver måned (grønt = ført, grått = noe igjen), «À jour til og med <måned>».
- **«Før året kan lukkes»:** Kontroll mot banksaldo, Fakturer kurs og viderefakturering (samme side som i Salg), Alle linjer.
- **«Start»** nederst i søylen åpner den letteste handlingen (erstatter «Fortsett med <måned>»).
- Ingen egen kontingent-rad på forsiden lenger. Ferdig-skjermen («Fortsett med») og «Måned ført» foreslår neste handling for hele året.

## Klare bilag – den store grønne knappen (0.31, Tor 7.12.2026: skisse A, «Bygg A»)
Bakgrunn: «Det mangler kanskje den viktigste knappen: å faktisk føre inn nye kjøp og salg med vedlegg fra innboksen … så det ser så lett og friksjonsløst ut at jeg vil bare stupe i det.» Skissen viste tre varianter i chatten; Tor valgte A.
- **Øverst i Superføring, over handlingsknappene:** et grønt kort (unntak fra «ingen egne kort», som poengtoppen) med antallet stort, «bilag er klare», «Alt er fylt ut. Du bare sveiper. Ca. N min.» og en hvit knapp **«Start føringen»**. Vises bare når minst ett bilag er klart. Mens appen leter: én rad «Leter etter bilag som er klare til å føres … X av Y».
- **Klart** = bilaget i Fiken-innboksen er lest på telefonen, beløpet står i det, nøyaktig én åpen utbetaling på en av bankkontoene (også kortkontoen) har samme beløp 3 dager før til 10 dager etter kjøpsdatoen, ingen andre bilag peker på samme linje, og appen vet kontoen: et kurs i Nettside Kalender (6864, «<kurs> <dag.mnd> <kategori>», viderefakturering til forbundet) eller en konto fra leverandøren / det Tor har ført før. Linjer som alt står under «Godkjenn klare linjer» eller «Før med bilag» telles ikke to ganger.
- **Økta** er den samme banklinjesiden som ellers (aldri samme side to ganger), én om gangen, «3 av 14», med bilaget valgt og kontoen, teksten og grunnen fylt inn («Listekurs 6.10: datert kursdagen, lunsj»). **Registrer i økta spør ikke en gang til** – trykket er godkjenningen, som Godkjenn på klare linjer. Hopp over nederst. Ferdig-skjermen er den vanlige.
- **«Start»** nederst i søylen starter klare bilag først når det finnes noen.
- Tor så skissen av det som var bygget i etterkant (7.12.2026 kl. 16) og godkjente alt, også Registrer uten ekstra spørsmål i denne økta: «Behold det som det er».
- **Kurs fra kvitteringer:** kurssiden og klare bilag bruker nå teksten telefonen leste i bilaget (dato i kvitteringen, også «Oct 7, 2026» og «07/10/2026», og lunsjsteder som Joe & The Juice og kebab/grill), ikke bare filnavnet. En dato alene gjør ikke et bilag til kurskostnad når det ikke er mat, hotell, snacks eller lokale.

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

## Forsiden 1.07 – alt er fliser (Tor 11.12.2026, skisse A – «Lag A»)
Erstatter «den store grønne knappen» (0.31). Tor: toppen «spiser absolutt all vertikal høyde og ser shit ut».
- **Undertittel:** «Alle kontoer · N ikke ført». Forsiden viser alltid alle bankkontoene (kontomenyen velger bare for lister som gjelder én konto).
- **E-postsøket** er én tynn rad: konvolutt, «Leser e-post · X av Y» / «E-post lest · N bilder igjen», tynn stripe og prosent. Ingen forklaringstekst under. «Les selv» står som før.
- **«Bilag er klare»** er en vanlig grønn flis (FlisRamme, `play.fill`) øverst i «Alt er klart – bare sveip»: «Alt fylt ut · ca. N min». Trykk starter økta som før. «Start» i søylen er uendret.
- **«Regninger å betale»** (indigo, ny flis): kjøp ført i Fiken uten betaling (`a_betale`), «Neste forfall dd.mm». Trykk åpner regningen med først forfall i samme side som «Regninger vi skal betale» i Oversikt (KjopDetaljView).
- Rekkefølge i «Alt er klart»: Bilag er klare, Fest på ført kjøp, Vipps fra nettsiden, Godkjenn klare linjer, Før med bilag, Søknader, Fakturautkast, Regninger å betale. «Må letes opp» under.

## Forsiden i Superføring: fast toppseksjon (1.11, Tor 11.12.2026, skisse B)
- Øverst står alltid én seksjon med to tynne rader (`EpostNedtelling(kb:)`): «E-post 25/100 · bilag 31/31» med fremdriftslinje, og KI-raden (`KISjekkRad`): «KI-sjekk for N min siden» + «Kjør nå».
- Radene forsvinner aldri – de viser «E-post lest · bilag sjekket» når alt er ferdig, så skjermen ikke hopper. Den gamle «Leter etter bilag …»-raden er fjernet.
- E-posttelleren viser bare denne økta: det som er lest siden appen ble åpnet av det som var igjen da (Tor: «det som er søkt gjennom er ikke relevant»).
- KI-sjekkens kontoforslag (`regnskap_ki_konto`, edge `regnskap-kikonto`) brukes før det appen har lært, på banklinjesiden og i klare bilag. Et sikkert kurs i kalenderen vinner likevel.
- **Internt møte skal navngis (Tor 11.12.2026):** sier appen eller KI-sjekken at et kjøp gjelder servering på et internt møte, skal det alltid stå hvilket møte og hvilken dato («Servering styremøte 3.12.2026», hvorfor: «Styremøte 3.12.2026 samme dag»). KI-sjekken (edge `regnskap-kikonto`) får foreningens møter fra `mote_moter` (organ «… Osloforeningen»). Møtet kan være fra dagen før til 2 dager etter kjøpet (mat kjøpes ofte dagen før). Finnes det ikke et slikt møte, skal den ikke påstå internt møte, og forslaget er usikkert.
- **Kursvinduet (Tor 11.12.2026, `Kurs.iKursvinduet`):** en ikke-ført banklinje regnes som kurskostnad etter kategori. Kortkjøp (dato i kortteksten): snacks fra dagen før kurset til siste kursdag, lunsj og middag til dagen etter siste kursdag, hotell/annet to dager før til tre dager etter. Faktura/overføring uten kortdato («noen sender faktura på slutten av måneden»): lunsj, middag og hotell inntil 35 dager etter kurset, snacks bare til tre dager etter. Rema 9.5 (kort, Holmenkollstafetten) hørte ikke til listekurset 5.–6.5.
- **KI-sjekken ser Nettside Kalender (Tor 11.12.2026):** appen sender hele kalenderen (15 måneder) til `regnskap_nettside_hendelser` høyst hver 6. time; edge `regnskap-kikonto` v5 bruker den til å knytte mat på kort samme dag som et arrangement til 6861 med arrangementets navn.
- **«Hører ikke til listekurset» (Tor 11.12.2026: «Sveiping bare gjør noe rart»):** forslag på kurssiden (banklinjer uten kvittering, bilag og «Trolig denne») har en synlig grå knapp «Hører ikke til <kurstype>et» med angre-boble – ikke sveip. Valget huskes per kurs (`avvist`, nøkkel kurs|l-<linje>).

## Kvittering ettersendes (15.12.2026, Tor valgte skisse A: «lag A og flytt Brevs sending over til felleskode»)
- **Send faktura:** en linje med «Mangler kvittering» får en grå linje under: «Sender du nå, kommer den under «Kvittering ettersendes» i Superføring.» Ingen ekstra knapp – saken lages av serveren når fakturaen er sendt (én per linje, `regnskap_kvittering_sak`).
- **Flisen** «Kvittering ettersendes · N» står under «Må letes opp», oransje (aldri rød), og åpner den eldste saken. Mangler Google-innloggingen e-posttilgang, sier underteksten «Logg inn med Google for å sende e-posten», og appen spør ved oppstart.
- **Saken** (`KvitteringSakView`): tittel leverandør · beløp, under «<linjetekst> · fakturert <kunde> som EHF <dato>». Steg 1 «Finn kvitteringen»: «Legg ved bilde eller PDF» (Ta bilde / Velg fra Bilder / Velg fil) festes til kjøpet i Fiken; ferdig = grønn «Kvitteringen er funnet og festet til kjøpet». Steg 2 «Send kvitteringen til forbundet»: «Se utkastet»; ferdig = grønn «Sendt til …».
- **Utkastet** (`KvitteringEpostView`): Fra kasserer-kontoen, Til fakturaadressen på Fiken-kontakten (kan rettes), Emne «Kvittering <hva> – faktura <nr>», kort tekst, kvitteringen som vedlegg med logisk navn (trykk viser den), Send øverst i søylen.
- **Automatisk:** får kjøpet et vedlegg i Fiken, eller sender kasserer-kontoen en e-post om kvitteringen med fakturanummeret, krysses steget av (hver time og når appen henter). Begge gjort = saken lukkes og flisen forsvinner.

## Statuskortet med grundig KI-sjekk (2.36, Tor 21.12.2026)
Tor: «jeg blir stresset av at om den står der så kan jeg ikke gjøre regnskapet om jeg ikke trykker på den først» og «gjør det tydelig at dette er en grundig KI-sjekk så jeg skjønner og har tillit til den». Valgte skissen med ett kort i tre tilstander (A Alt sjekket / B N bilag til grundig KI-sjekk + Sjekk nå / C Leser N nye bilag) og siden bak. Serveren: `regnskap_grundig_venter()` (live-saker uten sikker kobling etter siste grundige sjekk), `regnskap_grundig_start()` (cron hvert 10. min: når noe har ventet 30 min, høyst 4 per døgn; Tors trykk alltid), `regnskap_ki_status()` med feltene til kortet. Den grundige sjekken skriver `detaljer` (navn + utfall per sak) som siden viser.
