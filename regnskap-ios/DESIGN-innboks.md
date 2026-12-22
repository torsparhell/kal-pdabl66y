# Design – Regnskap: Innboks, utlegg og søknader

Flyttet uendret fra `DESIGN.md` 12.12.2026, i samme rekkefølge (eldst først). **Nyere seksjoner går foran eldre** når de sier noe annet om samme skjerm. Reglene for hele appen står i `DESIGN.md`.

## GJELDER NÅ (sammendrag – les dette først)
Skrevet 12.12.2026 ut fra seksjonene under og et søk i koden. Sier sammendraget og en seksjon forskjellige ting, gjelder den NYESTE seksjonen og koden – rett da sammendraget. Ny beslutning: ny seksjon nederst OG oppdater punktet her.
- **Innboks-radene har synlige knapper** (1.36): bilag i Fiken-innboksen har tre prikker til høyre («Flere valg»: Endre navn, Slett fra Fiken-innboksen). Vedlegg fra e-post har «Til Fiken» (fylt) og «Ikke bilag» (ramme). Sveip og langt trykk gjør det samme og er beholdt. Aldri en knapp med teksten «Mer».
- **«Nytt bilag»** nederst i søylen (kamera): Ta bilde, Velg fra Bilder, Velg filer (flere om gangen; Mac: slipp flere filer) → lastes opp til Fiken-innboksen → maskinsjekken med en gang, Haiku leser filene og live foreslår kobling innen et par minutter (alternativ e, 21.12.2026; ingen Opus-agent). Én fil åpner den vanlige kjøpssiden (`BokforView`); flere gir boblen «N bilag lastet opp · X koblet til banklinjer · Y utlegg · Z trenger deg». Knappen fører ingenting selv.
- **«Ikke lastet opp ennå»** (2.38, 22.12.2026): bilag fra «Nytt bilag» som ikke er bekreftet mottatt i Fiken, står øverst i Innboks med «Prøv igjen» og «Slett». Kopien ligger på enheten (`VentendeBilag` i `NyttBilag.swift`) til Fiken har svart OK. Seksjonen vises bare når noe venter.
- **Alle bilagsfiler vises av `BilagFilVisning`** (1.35, `felles/Regnskap/EHFVisning.swift` fra 1.71) – lag aldri en egen visning. EHF vises som lesbar fakturaside med «Vis rå fil» nederst, «Del» øverst i søylen. Filer som må hentes først (kjøpssiden `BokforView`, bilagsletingen, vedlegg i Send faktura, «Fest vedlegg», og «Betal i Fiken» i Brev) går via `FilVisning` (felles/Regnskap), som viser `BilagFilVisning` – samme visning i Regnskap og Brev, iPhone og Mac (1.71).
- **Felles bilagsrad** (1.55, 13.12.2026; skisse A 15.12.2026, iOS 2.6): kalenderbrikk, navn over hele bredden, linja «**beløp** · type · hvem» med ···-menyen til høyre på samme linje (ikke egen kolonne), status-merke – lik i alle lister. Beløpet fjernes fra navnet når det står der, «Beløp?» vises ikke når merket sier at beløpet mangler, «Arrangementskomiteen» = «Arrkom», «på e-post» kuttes. Forklaringen og kilden står i **bilagshodet** øverst på siden som åpnes (navn og dato rettes der). Se seksjonen nederst.
- **Søknad om utgiftsdekning** (0.25 + 0.51): øverst i Innboks som én rad per søknad; filene skjules fra de vanlige listene. Søknadssiden: Til, Konto, Linjer med kvittering, Vedlegg med beløpet appen fant og «Sjekket»/«Ikke sjekket», seksjonen Sum nederst (kvitteringene, linjene, skjemaet, forskjellen). Trykk på et vedlegg åpner zoom-visningen med grønn ramme rundt totalen, hake og «Endre». **Registrer** lager ETT ubetalt kjøp med alle linjene og vedleggene, betales som én utbetaling. Også som flis på forsiden.
- **Utlegg og utbetalinger** (0.12): egen side fra Oppfølging (het Oversikt): Ikke betalt · sum, Betalt to ganger?, Betalt i år, og «Betales fra en annen konto» i grått. Sveip til høyre = Betalt med angre-boble. (Ikke sjekket i koden om inngangen har fått synlig knapp etter regelen om at sveip ikke er nok.)
- **Egne svar uten vedlegg** (0.56): databasen kjenner dem igjen og forklarer raden. Appen sletter ingenting selv.

**Erstattet:** Sum-raden under Linjer i søknaden (→ seksjonen Sum, 0.51) · bunnteksten i Innboks som forklarte sveip (fjernet 1.36) · rå XML for EHF (→ fakturaside 1.35).

# Historikk – beslutningene slik de ble tatt, eldst først

## Utlegg og utbetalinger (0.12, Tor 5.12.2026: «Lag så en egen side i appen for alle disse manglende utbetalingene så jeg kan se det på en mer oversiktlig måte»)
- Inngang: egen seksjon i Oversikt (mellom «Regninger vi skal betale» og «Bankkontoene») med én rad «Utlegg og utbetalinger»: oransje «N ikke betalt · M betalt to ganger?» og summen, ellers grønn «Alle N er betalt». Ingen ny fane.
- Kravene (utlegg og videresendte fakturaer folk har bedt foreningen betale) ligger i `public.regnskap_utlegg`. Siden henter alle banklinjer i år fra driftskontoen og kortkontoen (også ferdig førte) og sjekker selv: samme mottaker (navn eller kontonummer) og samme beløp, eller flere krav betalt samlet. Uten Fiken-innlogging vises gjennomgangen fra databasen, med en linje om det øverst.
- Utlegg som betales fra en konto utenfor Fiken (`annen_konto`, Tor 5.12.: to klubber i en annen bank) står grått i egen seksjon **Betales fra en annen konto**, ikke som ikke betalt.
- Seksjonene: **Ikke betalt · sum** (person, hva, når det ble bedt om; sveip til høyre = «Betalt» med angre-boble), **Betalt to ganger?** (to utbetalinger av nesten samme beløp til samme mottaker innen 60 dager), **Betalt i år** (én rad per person, trykk = alle utleggene).
- Kravsiden: beløpet stort, status i farge, Gjelder/Bedt om av/Betales til/Bedt om/Kontonummer (hold inne = kopier), utbetalingen(e) som banklinjer (trykk åpner linja), «Åpne e-posten», «Kopier kontonummeret» og «Marker som betalt».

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

## Svar uten vedlegg i Fiken-innboksen (0.56, Tor 9.12.2026)
- Svarer Tor i en tråd som alt er sendt til Fiken, med bilagsadressen på kopi, lager Fiken en PDF av e-posten. Databasen kjenner dem igjen (`fiken.er_svarstoy`) og gir raden forklaringen «Ditt eget svar uten vedlegg …». Appen sletter ingenting selv: Tor ser over og sveiper «Slett fra Fiken» (angre-boble, slettingen i Fiken skjer først når boblen er borte).

## Lesbar EHF (1.35, 12.12.2026 – funksjonsgjennomgangen, Tor: «kjør på, kan angres»)
- **Alle bilagsfiler vises av `BilagFilVisning`** (EHFVisning.swift): Fiken-bilag, e-postvedlegg, kvitteringer fra meldinger og «Les selv». Lag aldri en egen visning av en bilagsfil.
- Er fila en EHF-faktura eller -kreditnota (UBL-XML), vises en gruppert liste i stedet for rå XML: Fra (navn og org.nr.), Fakturanr., Dato, Forfall, KID, linjene med tekst og beløp uten mva, så Uten mva, Mva og «Sum å betale» (annen valuta enn kroner står etter beløpet). Bare felt som finnes i fila, vises. Lange navn og linjetekster brytes, aldri «…».
- Nederst: raden **«Vis rå fil»**, som åpner fila i Hurtigvisning som før. Alt annet enn EHF (PDF, bilder, annen XML) vises i Hurtigvisning som før.
- Visningen leser bare. Den endrer ingenting i føring, kobling eller sending til Fiken.

## Synlige knapper i Innboks, «Del» og «Nytt bilag» (1.36, 12.12.2026 – funksjonsgjennomgangen runde 3)
- **Skisse 1 valgt av Tor 12.12.2026** (med «Mer» som tre prikker, ikke ordet): bilag i Fiken-innboksen har prikker helt til høyre på raden (`ellipsis`, 44 pt, «Flere valg») med «Endre navn» og «Slett fra Fiken-innboksen». Vedlegg fra e-post har to små knapper under teksten: «Til Fiken» (fylt) og «Ikke bilag» (ramme). Knappene kaller de samme funksjonene som sveip og langt trykk, som er beholdt, og angre-boblen er som før. Bunnteksten som forklarte sveip er fjernet. Fakturautkast i Salg har de samme prikkene med «Slett utkastet».
- **Skisse 6 valgt av Tor 12.12.2026:** (a) `BilagFilVisning` og `BelopVisning` har «Del» i søylen (`ShareLink` med fila som alt ligger på telefonen). (b) Innboks har «Nytt bilag» nederst i søylen (uthevet, kamera) med menyen «Ta bilde», «Velg fra Bilder», «Velg fil» (`NyttBilagKnapp` i NyttBilag.swift). Fila lastes opp til Fiken-innboksen med `last_opp` som «Kvittering d.M.yyyy», og så åpnes den vanlige kjøpssiden (`BokforView`). Feil vises som feilmelding. Knappen fører ingenting selv.
- Mangler: `FilVisning` i `felles/Regnskap` (bilag uten lest beløp på kjøpssiden, Fest vedlegg, vedlegg i Send faktura) har ikke «Del» ennå – den deles med Brev.

## «Del» og lesbar EHF overalt i Regnskap (1.45, Tor 12.12.2026 – designvalg punkt 22)
- Bilagsletingen (vedlegg fra e-post), vedlegg i Send faktura og «Fest vedlegg» viser nå fila med `BilagFilVisning` via `HentetBilagVisning` (EHFVisning.swift): EHF som lesbar fakturaside og «Del» i søylen, som resten av appen. Ingen ny side – samme visning.
- `FilVisning` i `felles/Regnskap` (kjøpssiden, delt med Brev) er ikke endret.

## Felles bilagsrad og bilagshode (1.55, Tor 13.12.2026, skisse godkjent)
- Alle lister med bilag bruker `BilagRad` (BilagVisning.swift): kalenderbrikk (dato som brukes mot banken: kjøpt/faktura/forfall) · logisk navn · type og hvem · status-merke · beløpet til høyre. Lag aldri en ny bilagsrad.
- Trykk åpner samme side som før; øverst `BilagHode`: navn (trykk = endre, lagres på serveren), datobrikkene (trykk = rett datoen, brukes av koblingen), forfall, kom inn, betalt, «Hva Claude fant», «Kom inn».
- Data: `regnskap_bilag_info()` (regnskap-ios/supabase/sql/bilag_info.sql). Tors navn og datoer vinner over appen og KI-sjekken.

## «Del» og lesbar EHF også på kjøpssiden og i Brev (1.71, Tor 13.12.2026 – skisse «Del-knapp og lesbar EHF-faktura også her», Ja i Skisser til valg)
- `FilVisning` i `felles/Regnskap` viser nå fila med `BilagFilVisning`: EHF/XML som lesbar faktura (Fra, Fakturanr., Dato, Forfall, KID, linjer, Uten mva, Mva, «Sum å betale», nederst «Vis rå fil») og `ShareLink` «Del» (`square.and.arrow.up`) øverst i søylen. Gjelder kjøpssiden når fila kommer fra Brev, og «Betal i Fiken» i Brev (iPhone og Mac).
- EHF-leseren og visningen (`EHFLeser`, `BilagFilVisning`, `EHFFakturaListe`) er flyttet fra `regnskap-ios/Regnskap/EHFVisning.swift` til `felles/Regnskap/EHFVisning.swift` – én kode for begge appene. `.soyleTopp`/`.soyleBunn` er flyttet til `felles/Regnskap/RegnskapPlattform.swift` av samme grunn.
- `HentetBilagVisning` er slått sammen med `FilVisning` (de gjorde det samme). Ingen ny side.
- Mac: «Del» står i verktøylinja (`.soyleTopp` = `.automatic`).


## Bilagsraden, skisse A (iOS 2.6 / Mac 1.1.57, Tor 15.12.2026: «Litt lite effektivt design her … sånn som den andre har summen to ganger … arrangementskomiteen forkortes til Arrkom … de tre prikkene kanskje flyttes»; valgte A)
- Navnet får hele bredden. Beløpet står fett først på linja under: «6 470,00 kr · Kvittering · Tor». Prikkene (Endre navn, Slett) står til høyre på den linja.
- Beløp i slutten av navnet som er likt radens beløp, vises ikke (`BilagRadTekst.utenBelop`). «Beløp?» bare når merket ikke alt sier «Finner ikke beløpet».
- Korte navn på hvem: «Arrkom», og «på e-post» kuttes (`BilagRadTekst.kortFra`).

## Nytt bilag med flere filer (Tor 21.12.2026, valg B)
Ønsket fra 17.12 («last opp kvitteringer direkte i Regnskap»): «Nytt bilag» fantes, men tok én fil. Nå: Velg filer og Velg fra Bilder tar flere (inntil 20 bilder), og på Mac kan flere filer slippes i Innboks. Etter opplastingen kaller appen `regnskap_nye_bilag_sjekk()`: maskinsjekken (`regnskap_koble`, gratis) med en gang, og KI-sjekken (planlagt jobb `ki-sjekk`, ca. 0,05–0,26 USD per kjøring) startes – høyst én gang per 10 min, og ikke når en alt går. Flere filer samme dag får navnet «Kvittering <dato> <n>» til KI-sjekken gir dem navn etter innholdet. Én fil: kjøpssiden som før. Flere: boblen med hva sjekken fant (skissen i chatten 21.12.2026), og bilagene står i Innboks med de vanlige merkene.

## «Nytt bilag» uten Opus (2.35, Tor 21.12.2026: «Ja fiks e for meg» / «ja»)
Opplastingen starter ikke lenger KI-sjekken (Opus-agent, ca. 0,26 USD per gang). `regnskap_nye_bilag_sjekk()` henter Fiken-innboksen og kjører maskinsjekken; Edge `innboks-skann` leser filene med Haiku (hvert 2. min, under 1 øre per fil) og starter `regnskap-live`, som foreslår koblingen. Boblen sier «Leser dem nå.» i stedet for «KI-sjekken leser dem nå.». Ellers som valg B over.

## «Ikke lastet opp ennå» (2.38, 22.12.2026 – gjennomgangen «en vanlig dag», Tors regel: det han lager skal aldri gå tapt)
Et bilde tatt med «Nytt bilag» fantes bare i minnet; feilet opplastingen (ingen dekning i butikken, appen lagt bort), var det borte. Nå skrives hver fil til appens mappe `ventende-bilag` før opplastingen og slettes først når Fiken har tatt imot den. Rader som ikke kom opp står øverst i Innboks: navnet, en oransje statuslinje («Venter på nett», «Usikkert om det kom fram til Fiken», eller grunnen Fiken ga) og knappene «Prøv igjen» og «Slett» (Angre i boblen; fila fjernes først når fristen er ute). Køen prøver av seg selv ved oppstart og når appen kommer fram. Er det uvisst om fila kom fram (tidsavbrudd), ser appen først i Fiken-innboksen og laster bare opp på nytt det som mangler. Fra 2.40 sammenlignes innholdet i fila, ikke bare navnet: to bilder tatt samme dag har samme navn. Gjelder også filer sluppet i Innboks på Mac. Ingenting føres – bare opplasting til Fiken-innboksen.
