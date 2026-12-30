# Design – Regnskap

> Les først `design/IOS-DESIGNREGLER.md` (felles for alle iOS-appene) og designreglene i `CLAUDE.md`. Denne fila har beslutninger bare for denne appen. Endre ikke noe som står her uten at Tor har bedt om det. Før endringer i `design/ENDRINGSLOGG.md`.

**Farge:** blågrønn (petrol), egen farge blant appene. Ikonet er et kassebok-ark uten tekst.

## Slik leser du designet (delt opp 12.12.2026)
Denne fila har det som gjelder HELE appen. Beslutningene for hver skjerm ligger i egne filer – les bare den du skal endre, og før nye beslutninger i samme fil (ny seksjon nederst):
- **`DESIGN-forside.md`** – Forsiden og Superføring (15 000 tegn): Bank · Superføring som økter · Tonet ned og ryddet søylen · Forsiden er handlinger for hele året · Klare bilag · Godkjenn utbetalinger · Superføring som i Fiken · Forsidens fliser · Forsiden 1.07 · Forsiden i Superføring: fast toppseksjon
- **`DESIGN-banklinje.md`** – Banklinjesiden, føring og bilag (15 000 tegn): Funnet i e-post og meldinger · Tydelig hva ✓ gjør · Presist føringsskjema · Bilag på banklinja · Bevis for bilagene · Kontekst ved bilagene · Flere bilag på samme linje · Kontoforslaget lærer av titlene · Banklinjesiden i tre steg · Kortholder · Bilag fra e-posten · Banklinjesiden på én skjerm · Kvitteringsboble, én banklinjeliste og kursfaktura uten ekstra spørsmål
- **`DESIGN-kurs-salg.md`** – Kurs, viderefakturering, Salg, Oppfølging og Kontingent (23 000 tegn): Kontingent · Kurs · «Legg til alle klare» · Oversikt som gjør noe · Salg uten kundeliste · Send faktura · Kurssiden som sjekkliste · «Trolig denne» på kurssiden · Lagt til feil kurs eller annet utkast · Annen viderefakturering · Vipps fra nettsiden · Fakturautkast i Salg · Fakturautkast i Salg, gruppert · Oppfølging og Salg med merker · Kurssiden: kort sjekk og forslagslista
- **`DESIGN-innboks.md`** – Innboks, utlegg og søknader (7 000 tegn): Utlegg og utbetalinger · Søknad om utgiftsdekning · Svar uten vedlegg i Fiken-innboksen · Lesbar EHF · Synlige knapper i Innboks, «Del» og «Nytt bilag»
Nyere seksjoner går foran eldre når de sier noe annet om samme skjerm.

## GJELDER NÅ for hele appen (sammendrag – les dette først)
Skrevet 12.12.2026 ut fra seksjonene under og et søk i koden. Sier sammendraget og en seksjon forskjellige ting, gjelder den NYESTE seksjonen og koden – rett da sammendraget. Ny beslutning: ny seksjon nederst OG oppdater punktet her.
- **Innlogging (29.12.2026, godkjent skisse):** «Bruk passkey» øverst, «Eller med passord og kode» under, så e-post og passord. Har kontoen tofaktor: «Skriv koden». Delene er felles (`felles/Sources/Felles/Innloggingsdeler.swift`).
- **Fanene** (0.73, 1.25): Superføring (appen åpner her), Regnskap (Fiken-lista), Innboks, Salg, Oppfølging. Farge blågrønn.
- **Magasin på Mac** (13.12.2026, testes til ca. 20.12): alternativt design, byttes med knappen «Magasin»/«Klassisk» i verktøylinja (⇧⌘M). Under toppen en rad med brikker (Vipps, Bilag uten betaling, Fest på ført kjøp, Kontroll mot banksaldo, Klare bilag, Godkjenn utbetalinger, Kvittering ettersendes) med tall når noe venter – de åpner samme visning som flisene (skisse 5B, 21.12.2026). Tannhjulet på alle delene og ⌘, for Innstillinger. Se seksjonen «Magasin» nederst.
- **Superføring-økt på Mac** (17.12.2026, skisse A): sidemenyen skjules mens økta er åpen (knappen i verktøylinja viser den), linjene i en smal kolonne med dato · navn · beløp på én linje, føringen og bilaget får resten.
- **Mac-utgaven** (12.12.2026, se seksjonen nederst): de samme skjermene i et Mac-vindu, sidemeny i stedet for fanelinje, og bilaget åpent ved siden av føringen. Skjermene deles – bruk broene i `Plattform.swift`, ikke `.bottomBar`/`.topBarTrailing`/`keyboardType`/`UIImage` direkte.
- **Ingenting går inn i regnskapet uten at Tor trykker** (4.12). Det som fører, sender eller ikke kan angres, ligger øverst i søylen (bekreft-plassen), ikke der tommelen hviler. Bekreftelse der det står i skjermens egen seksjon: Send faktura bekreftes alltid; Registrer og Godkjenn i en økt og «Lag faktura» i kursarket spør IKKE en gang til – trykket er godkjenningen. Ellers: gjør handlingen og gi Angre i boblen, aldri en OK-boks.
- **Én føringsside** (0.29): `BanklinjeView` er føringssiden. `BokforView` (i `felles/Regnskap`, delt med Brev) er bare inngangen fra et bilag: «Betalt – kobles til banklinje» eller «Betales fra nettbanken» som to valgrader. Etter Bokfør av ubetalt regning åpnes `FikenBetalingsside` i et ark. Lag aldri en ny føringsside.
- **«Registrer likevel»** (2.47, Tor 22.12.2026): knapp i feilbanneret på føringssiden når dobbeltsjekken stopper en registrering bare fordi nummeret er likt (avdrag, abonnement). Banneret sier hvilket kjøp det ligner på, trykket er godkjenningen. Aldri ved samme fil eller samme leverandør, beløp og dato, og aldri for betaling. Samme side i Brev.
- **Samme byggeklosser på alle føringssider** (0.15, 0.16): type-overskrift («Kjøp – føres som kostnad»), kontomerke med kontoklasse, advarsel når kontoklassen ikke passer, «Slik føres det i Fiken».
- **Én kobling for hele appen** (0.83, 12.12): `regnskap_koble()` på serveren → `regnskap_kobling`. Fliser, «Fra e-post» og klare bilag leser derfra. Serverens svar vinner over telefonens egen regning. Ingen KI i koblingen.
- **Les alle bilag først, grupper én gang, husk resultatet** (0.67, FAST REGEL): aldri oppslag per linje; samleflis og banklinjeside leser samme lager. Bilaget er fasit for teksten.
- **Regnskap-lista** (0.73/0.74): én linje per banklinje, eldste først, dato · butikk/leverandør i fet · beløp. «Alle kontoer» øverst i kontomenyen. Samme liste som «Alle linjer» fra forsiden.
- **«Les selv»** (0.78): rad i Superføring bare når telefonen har gitt opp filer.
- **Tastaturet oppe** (7.12): søylen har Tilbake og Registrer/Godkjenn – aldri «…». Alt Tor skriver autolagres.
- **Aritma-innlogging** (12.12): nøkkel i søylen på Fiken-siden, lagret i nøkkelringen per app, uten Face ID.
- **Nøyaktig og presist, ikke lekent.** Ingen poeng. Logiske navn på bilag (`Bilagsnavn`), aldri e-postemner eller maskinnavn. Aldri ellipser. Kvittering er boble, feil er et banner øverst med hva som feilet, feilkode og «Prøv igjen» (13.12.2026), lagret i app_feil.

**Erstattet – les ikke som gjeldende:** fanene Oversikt/Innboks/Bank/Salg i 0.1 og rekkefølgen i 0.3 og 0.41 (→ 0.73, 1.25) · gjøremål i appen (fjernet 0.3) · Superføring sortert i «Klare / Bilag funnet / Trenger deg» som seksjoner i 0.3 (→ fliser, se `DESIGN-forside.md`) · forsiden i Designskissen 0.7 med «måneden er enheten» og «I mai – letteste først» (→ handlinger for hele året 0.10 → fliser); Måned ført-skjermen, Kontroll mot banksaldo og «Be om kvittering» fra 0.7 gjelder · bilagskort med miniatyr i en rad som ruller sideveis (0.7) (→ valgt bilag som én rad 1.10) · «Bokfør, Lag faktura og Send krever alltid bekreftelse» som generell regel (→ punktet over) · segmentbryteren på «Hvordan betales den?» (→ to valgrader 0.37).

# Historikk – beslutningene slik de ble tatt, eldst først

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

## Endret av Tor 4.12.2026 kl. 23:29 (0.3) – fokus: Superføring og regnskapet à jour
- Fanene: **Superføring** (først, med antall linjer), **Innboks**, **Salg**, **Oversikt**. Gjøremål er fjernet fra appen (Tor: «Fjern dem helt»).
- Superføring er sortert etter hvor lite jobb linjen er: «Klare – bare legg til» (samme beløp og dato som et registrert kjøp), «Bilag funnet», «Trenger deg», «Ignorert». Sveip til høyre på en klar linje = Legg til. «Legg til alle klare (N)» nederst (uthevet), med liste der hver linje kan tas bort, og bekreftelse.
- Linjen: Fikens forslag øverst med «Legg til i …», ellers ferdig utfylt kjøp med beste bilag valgt («Andre bilag» kan foldes ut). Feltene heter som i Fiken: Dato, Beskrivelse, Konto, Mva, Beløp, Betalt fra, Viderefakturer. «Registrer» øverst (bekreft-plassen), «Lagre som utkast» som rad.
- Konto foreslås fra det appen har lært (org.nr., mottaker, ord) og leverandørhistorikken, med en linje som sier hvorfor. Retter Tor kontoen, lærer appen det.
- «Registrert, ikke betalt» i Oversikt kan åpnes (linjer, bilag, KID).

## Designskissen (0.7, Tor 5.12.2026: «Ser ut som bra design kjør på»)
Skissen: lerretet «Regnskap – designskisse» (claude.ai/artifact/3Rn7xGa4kHtyF8e1ifyDYp). Prinsipper: måneden er enheten, bilaget er beviset, én beslutning per skjerm, appen leter og Tor velger, rolig milepæl i stedet for poeng.
- **Forsiden:** toppen viser neste måned å bli ferdig med («Mai 2026 · 17 av 40 ført», stripe) og året som tolv felt (grønt = ført, tint = nå, grått = ikke ført). «40» er antallet linjer måneden hadde da appen først så den (lagres på telefonen). Under: «I mai – letteste først» med farget prikk, forklaring og antall: Klare til godkjenning (grønn), Kontingent <dato> (lilla), Bilag funnet (blå), Mangler bilag (oransje). Bare linjer i den måneden. «Alle linjer» med en linje om innbetalinger og senere måneder. «Fortsett med <måned>» nederst i søylen.
- **Klar linje i økta:** beløpet stort i midten, mottaker, dato og konto. «Bilaget» viser en miniatyr av kjøpets bilag (laget på telefonen, trykk åpner det). Bilaget hentes fra `fiken.kjop` med RPC `regnskap_kjop_for_linje` (samme beløp, betalingsdato, leverandør) og lastes ned med Fiken-innloggingen. Så «Føres mot», beskrivelse, «Konto» og grønne merker, og «Ført slik N ganger før». Godkjenn øverst i søylen, Hopp over nederst.
- **Mangler bilag / Bilag funnet:** bilagene som kanskje passer vises som kort med miniatyr i en rad som ruller sideveis (valgt har tint-ramme). Trykk velger. Søk og e-post ligger under «Andre bilag» som før.
- **Måned ført:** når den siste linja i en måned føres: rolig skjerm med hake, «Mai 2026 er ført», «à jour til og med mai», «Kontroll mot banksaldo» og «Neste: Juni 2026 · N linjer · M klare» med Fortsett. Konfetti bare her.
- **Kontroll mot banksaldo (0.7.1):** saldoen i Fiken ved slutten av måneden (Fikens API, edge `saldo`) + linjer som ikke er ført ennå = det som skal stå i banken. Tor skriver saldoen fra nettbanken i feltet (huskes på telefonen), og appen viser «Stemmer med banken» eller avviket. På Måned ført-skjermen og som rad «Kontroll mot banksaldo» under «Alle linjer» (alle ferdige måneder i året).
- **Be om kvittering (0.7.1):** rad under «Fant ikke bilaget». Åpner e-postvinduet fra systemet med ferdig tekst (mottakerens e-post fra Fiken-kontaktene hvis den finnes). Ingenting sendes før Tor trykker Send. Uten Mail: teksten med Del.
- **Indre skjerm:** i en økt står linjene til venstre og linja til høyre, delt ved bretten. Trykk i lista hopper dit.

## Føringsmønsteret i resten av appen (0.16, Tor 5.12.2026: «gjør resten av appen mer likt dette der det gir mening»)
- **Økta, klar linje:** banklinja øverst som på Banklinje-siden. Under: «Kobles til registrert kjøp/salg» (blå, lenke-symbol) med faste grå felt (registrert kjøp, beskrivelse), konto med kontomerke, kontrollene som grønne/oransje rader, og footer om hva Godkjenn gjør (ingenting nytt føres).
- **Kontingent:** «Føres nå» har overskriften «Kjøp – føres som kostnad»; hver klubb viser beløpet i rødt (penger ut), kontoen som kontomerke + navn, og faste felt grå med lås. Ny seksjon «Slik føres det i Fiken» med én debetlinje per klubb og banken i kredit.
- **Bokfør kjøp:** «Hva er kjøpt» har type-overskrift, Beskrivelse med etikett, kontofelt med kontoklasse og advarsel, beløpet i appens farge. «Slik føres det i Fiken» vises når kjøpet er uten mva (med mva fordeler Fiken på inngående mva, så tabellen ville ikke stemt).

## Én føringsside (0.29, Tor 7.12.2026: «Aldri ha dobbelt opp av samme side … Men ja kjør alt dette»)
- Banklinjesiden (`BanklinjeView`) er føringssiden. Innboks og kurssiden åpner den når kjøpet er betalt (bankkonto, forvalgt bilag og kurstekst sendes med).
- `BokforView` er bare inngangen fra et bilag: valget «Betalt – banklinje» (appen finner linja) eller «Ikke betalt ennå» (regning med forfall, samme felt og design som banklinjesiden). Lag aldri en ny føringsside.
- **«Hvordan betales den?» (0.37, Tor 7.12.2026, skisse A+B slått sammen):** to valgrader i stedet for en segmentbryter. «Betalt – kobles til banklinje» sier alltid hva appen fant: grønn hake og linja under når den finnes, oransje «Fant ingen åpen utbetaling på X kr i <kontoer>, <periode>» når ikke. «Betales fra nettbanken» viser forfall og, når den er valgt, tre nummererte steg (bokføres med forfall → legg til utbetaling i Fiken og godkjenn med SMS → banklinja kobles i Superføring). Brev viser bare nettbank-valget, med samme steg.
- **Etter Bokfør av ubetalt regning (0.38, Tor 7.12.2026: «samme i Regnskap som i Brev»):** Fikens side for kjøpet åpnes i et ark (`FikenBetalingsside`, flyttet til `felles/Regnskap/` – samme side som i Brev), så Tor legger den til utbetaling og godkjenner med SMS-koden. Tittelen sier «Lagt til utbetaling» når appen ser at den ble sendt til banken. Ferdig lukker arket og føringssiden.

## Føringssiden er felles med Brev (0.30, Tor 7.12.2026)
- `BokforView` og logikken den bruker ligger nå i `felles/Regnskap/` og brukes også av «Betal i Fiken» i Brev. Endres den, endres den i begge.
- «Fortsett i Regnskap» fra Brev åpner regnskap://bokfor?d=… → samme føringsside med bilaget fra Fiken-innboksen og det Tor fylte ut i Brev (`FraBrev.swift`).


## Tastaturet oppe (Tor 7.12.2026)
- Søylen har da plass til Tilbake og én knapp. Den knappen skal være Registrer/Godkjenn – aldri «…». «Hopp over» og andre ekstra knapper skjules mens tastaturet er oppe (`TastaturVakt.felles.oppe`). Tilbake skjules aldri.
- Alt Tor skriver og velger på en føring autolagres (`Autolagring`), så Tilbake aldri mister endringer.

## Les alle bilag først, grupper én gang, husk resultatet (0.67, Tor 10.12.2026 – FAST REGEL)
Tor: «Bruk lengre tid og mer logikk og se gjennom alle bilagene først og så grupper de korrekt med en gang. Cache resultatet, ikke søk det opp linje for linje når du skal behandle de. Gjør dette for alle vedlegg og bilag alltid.»
- Når appen skal koble mange banklinjer til bilag/vedlegg: finn alt i ÉN omgang for hele lista (ett kall/én gjennomgang), grupper der, og lagre svaret (minne + Caches). Samle-flisen og banklinjesiden skal lese det samme lageret – aldri slå opp på nytt per linje, så de aldri kan vise ulikt.
- Vipps: `VippsSamleModell.delt` henter oppgjøret for alle Vipps-linjer med rpc `regnskap_vipps_for_linjer` og lagrer det i `Caches/vipps-oppgjor-v1.json`. Banklinjesiden bruker `oppgjor(for:)`.
- Oppgjøret/bilaget er fasit for teksten: en lært tekst fra en tidligere føring hos samme avsender (f.eks. «Vipps-salg NLF Sommerfest 6.6.2026») skal aldri overstyre arrangementet bilaget sier.

## Fanene byttet om, og Regnskap-lista kompakt (0.73, Tor 10.12.2026, valgte skisse B)
- Fanene: **Superføring** (den gamle forsiden med kort og fliser, `bolt.shield.fill`, appen åpner her), **Regnskap** (Fiken-lista med ikke-førte banklinjer, `building.columns`, med antall), Innboks, Salg, Oversikt. Erstatter rekkefølgen fra 0.41.
- Regnskap-lista: én linje per banklinje, eldste først, i én seksjon: dato (dd.MM) til venstre, **butikken/leverandøren** i fet skrift, « · fornavn» i grått for utlegg (Til: person) eller kortholder som ikke er Tor, beløpet til høyre (inn grønt). Ingen symbol, ingen «Antatt»-merke, ingen banktekst («OPPGAVE …»), ingen pil ned. Trykk folder fortsatt ut Fikens forslag.
- **Alle kontoer** (0.74, Tor 10.12.2026, valgte skisse A): øverste valg i kontomenyen, «Alle kontoer (N)». Én blandet liste, eldste først, kontoen i grått bak navnet (« · Drift», « · Kort»). Valget huskes. Ignorerte linjer vises bare for kontoen som sist var valgt.
- Butikken: fra kortteksten for kortkjøp («POWER Storo», «Kiwi 364 Byport»), ellers Fikens motpart.
- 0.78 (Tor valgte skissen 10.12.2026): raden «Les selv» under nedtellingen i Superføring (oransje firkant, antall til høyre) – bare når telefonen har gitt opp filer (5 forsøk). Lista: filnavn, avsender · dato, sveip = «Ikke et bilag» med angre-boble. Fila åpnes med Hurtigvisning, med et lite ark nederst: «Beløp på bilaget», «Lagre beløpet og let etter banklinja» (fylt) og «Ikke et bilag – fjern fra lista» (ramme). Nedtellingen teller bildene med og når aldri 100 % mens noe gjenstår.

- **Én kobling for hele appen** (0.83, Tor 10.12.2026: «hvorfor svikter logikken om igjen»): `regnskap_koble()` på serveren (cron :33 og :48, og hver gang telefonen sender tekst den har lest via `regnskap_tlf_tekst`) kobler alle bilag (Fiken-innboksen og kasserer-e-posten) mot banklinjer som ikke er ført (begge veier, også returer) og mot førte posteringer (`fiken.posteringer`). Svaret står i `regnskap_kobling`; Fest-flisen, «Fra e-post» og de grønne klare bilagene leser herfra. Krever entydig treff; uten dato i bilaget må navnet på banklinja stå i bilaget. Returer føres på samme kostnadskonto som kjøpet (krediteres). Ingen KI. **Én serverjobb, én resultattabell (12.12.2026):** reglene står i `regnskap-ios/supabase/sql/koble.sql` (`regnskap_koble_beregn()` regner, `regnskap_koble()` skriver). Navnetreff mot kjøp (før `regnskap_innboks_auto_fest`) og e-postforslagene (før `regnskap_bilag_finn`) er slått inn. Banklinjer som er ført etter at appen sist hentet (`regnskap_banklinjer_status.fort_id`) regnes som ført: bilaget kobles til føringen, ikke til linja. Førte kjøp finnes også på KID eller fakturanummer, og en betaling uten bilag og uten navnetreff kobles bare innen 3 dager. Datoer med månedsnavn leses når bilaget ikke har dato med tall. Kontoforslagene (KI) får bare åpne linjer. `KlareBilag` på telefonen regner bare selv når serveren ikke har noe svar for bilaget: har serveren en banklinje som ikke lenger er åpen, eller et kjøp bilaget skal festes på, foreslår ikke telefonen en annen linje (1.39). Appen lagrer kronebeløpet (Fikens `linjeBelop`) for kortkjøp i valuta; `regnskap_banklinjer_status` har både `belop_nok` og `belop_valuta`.

## Aritma-innlogging på Fiken-siden (12.12.2026, felles med Brev)
- **Skissen valgt av Tor 12.12.2026, uten Face ID:** Fiken-siden (`FikenBetalingsside`, felles/Regnskap) har en nøkkel i søylen («Aritma-innlogging»). Den åpner arket «Aritma-innlogging» med Brukernavn og Passord (Avbryt / Lagre, «Slett innloggingen» når den finnes). Dras arket ned, lagres det som er skrevet; Avbryt lagrer ikke.
- Innloggingen ligger i nøkkelringen på denne enheten (`kSecAttrAccessibleWhenUnlockedThisDeviceOnly`, ikke iCloud), ikke delt mellom Regnskap og Brev – lagres én gang i hver app. Ingen Face ID (Tor: telefonen er låst uansett, og SMS-koden kommer til samme telefon).
- Når Aritma (vinduet Fiken åpner) har tomme felt for brukernavn eller passord, fyller appen dem inn og trykker Fortsett. Skriptet sender bare hvilket felt som mangler; passordet sendes bare inn i rammer på Aritmas adresse. SMS-feltet merkes som engangskode, så iPhone kan foreslå koden fra Meldinger.
- Status står i undertittelen: «Trykk nøkkelen for å lagre Aritma-innloggingen», «Fyller inn Aritma-innloggingen», «Skriv koden fra SMS-en», og «Aritma godtok ikke passordet – trykk nøkkelen» (da fylles ingenting mer inn før innloggingen er endret).

## Regnskap for Mac (12.12.2026, Tor: «Bygg en god versjon av Regnskap for macos»)
- **Skissen godkjent av Tor 12.12.2026** («Jeg skjønte ikke helt skissen men ja la oss starte», og en liten del først for å se kvotebruken).
- Samme app og samme skjermer som på iPhone (`regnskap-mac/` har bare Macens eget, se `regnskap-mac/README.md`).
- **Sidemeny** med de fem delene og de samme merkene som fanene. Innloggingene (Fiken, Google) står fast nederst i sidemenyen: grå linje når de er på plass, knapp og én setning om hva som mangler når de ikke er det.
- **Bilaget står åpent ved siden av føringen** på banklinjesiden (`MacBilagRute`), også i øktene. Flere bilag på linja: meny øverst i ruta («1 av 3: navn»). Raden med det valgte bilaget og «Bytt» er som før.
- **Delen Regnskap:** banklinjene blir stående til venstre, og linja åpnes til høyre (`MacRegnskap`). Samme liste og samme føringsside som ellers.
- **Hurtigtaster:** ⌘1–5 for delene, ⌘R Oppdater fra Fiken, ⌘↩ Registrer/Godkjenn, ⌘→ Hopp over. Knappene i verktøylinja har tekst, ikke bare symbol.
- **Det som er annerledes enn iPhone:** «Nytt bilag» har ikke kamera, men fil kan slippes i Innboks. «Be om kvittering» har «Åpne i Mail». «Start» og de andre knappene fra bunnen av søylen står som hovedhandling i verktøylinja.
- **Første del (12.12.2026):** sidemenyen, Superføring, Regnskap-lista og føringen.
- **Andre del (12.12.2026, Tor: «ta ett trinn til»):** flisene på forsiden i to kolonner, arkene med fast størrelse (560 × 640 eller større), og liten tekst 12 pt. Ikke gjort: Innboks/Salg/Oppfølging tilpasset Mac.

## Magasin – alternativt design på Mac (13.12.2026)
- **Tor 13.12.2026** (etter to skisser, den rolige og den radikale): «Wow dette er mye mer spennende. La oss kalle dette for vår magasin-design … lene mer i den retningen for desktop. Vi kan ha det som et alternativt design i starten, så ha en knapp oppe på topp-baren for å bytte … så tester vi det en ukes tid.»
- **Bryteren:** «Magasin» / «Klassisk» øverst i verktøylinja i begge designene, og i Vis-menyen (⇧⌘M). Valget huskes på Macen. Klassisk er standard til Tor har bestemt seg.
- **Toppen:** mørk petrol stripe med segmentknappene Arbeidsbord · Innboks · Salg · Oppfølging (med merker), innloggingene, året stort med linjer igjen og «à jour til og med», og månedsstripa. Ingen sidemeny.
- **Arbeidsbord** (erstatter Superføring og Regnskap i Magasin): strømmen av banklinjer til venstre, gruppert per måned, med filterbrikkene Alle · Klare · Bilag funnet · Mangler i stedet for fliser. Linja til høyre: konto og dato, navnet og beløpet stort, en brikke som sier hvorfor appen tror det den tror, og den vanlige føringssiden med bilaget ved siden av. Er linja ført, går bordet videre til neste. Piltastene flytter i strømmen.
- **Salg:** «Kurstavle» (hvert kurs som ikke er ferdig fakturert er en kolonne, kostnadene er brikker, feil kurs og ikke lagt til i oransje, det som mangler stiplet; klikk åpner kurssiden) og «Hele Salg» (den vanlige Salg-siden) som segmentvalg i verktøylinja.
- **Innboks og Oppfølging** er de vanlige skjermene under den mørke toppen.
- **Brikker under toppen** (Tor 21.12.2026, skisse 5B: «brikker under toppen med tall når noe venter + tannhjul»): det som før bare fantes som fliser i Superføring – Vipps fra nettsiden, Bilag uten betaling, Fest på ført kjøp, Kontroll mot banksaldo, Klare bilag (økta), Godkjenn utbetalinger og Kvittering ettersendes – er små kapsler (symbol + navn, systemknapper) rett under den mørke toppen, med tallet fra flisen når noe venter. Trykk åpner den samme visningen som flisen (Godkjenn som ark, de andre i stedet for delen, med Tilbake). Trykk på en del i toppen eller samme brikke igjen lukker. Ingen venstremeny.
- **Innstillinger:** tannhjulet (`InnstillingerKnapp`) i verktøylinja på Arbeidsbord og Kurstavle som på de andre skjermene, og Regnskap → Innstillinger (⌘,) åpner samme side.
- **Ikke med ennå, men i skissen:** dra og slipp (bilag på linjer, kostnader mellom kurs), J/K som snarvei (piltastene brukes i stedet, J/K ville slått inn når Tor skriver i et felt), KI-sjekken i toppen.
- **Bevisste brudd på designreglene, godkjent med valget:** den mørke toppen er ikke systemets standardutseende, og forsiden med fliser finnes ikke i Magasin. Samme unntak som Magasin i Møter.


## Feil vises som banner øverst (Tor 13.12.2026)
Tor om «Noe gikk galt – Det tok for lang tid å få svar»: «helt dust … sier meg absolutt nada … Den bør være et banner på toppen … ingen feilkode eller forklaring og ingenting å gjøre med den». Nå: `FeilBanner` øverst i vinduet (oransje varseltrekant, ikke rødt) med hva som feilet («Databasen (regnskap_data) svarte ikke i tide (feilkode -1001)»), «Prøv igjen» og lukk. Ingen popup. Hver feil lagres i `app_feil` (app regnskap), så Claude finner den.

## KI-sjekken på Forsiden (13.12.2026, iOS 1.53)
- KI-sjekk-raden i toppseksjonen av Superføring viser når hele KI-sjekken sist kjørte og hva den fant («…: Ingenting nytt»). Den kjører bare på det som er nytt siden sist (`regnskap_ki_sjekk_start`), og kontoforslag lages bare for nye banklinjer.

## Superføring-økt på Mac (17.12.2026, Tor valgte skisse A)
Tor: «fire vertikale menyer og alt for dårlig plass». Sidemenyen skjules mens en økt er åpen (`MacOkt` i Okt.swift, `columnVisibility` i MacHoved), lista over linjene er 230 pt bred med én linje per banklinje (dato, navn, beløp), og føringen og bilaget deler resten. iPhone er uendret. Minste vindusbredde er 1140 (rettet fra 1060 20.12.2026: sidemeny 260 + banklinjer 260 + føring og bilag 610 + skillelinjer), så sidemenyen aldri klemmes og kuttes.

## Designgjennomgang 20.12.2026
- Beløp på bilag skrives alltid i den samme popupen «Beløpet på bilaget» (`SkrivBilagsbelop` i `BilagPopuper.swift`), og navn endres alltid i «Endre navn på bilaget» (`EndreBilagsnavn`). Lag aldri en ny variant – bruk disse. Knappene sier hele handlingen («Lagre det nye navnet», «Bruk beløpet på bilaget»).
- «Be om kvittering» uten «…».
## Innstillinger bak tannhjul (Tor sa ja 20.12.2026)
- Tannhjul (gearshape) øverst i søylen på alle fem fanene, også på Mac. Samme side fra alle: «Innstillinger».
- Siden: «Hent fra Fiken nå»; «Fiken på nett» (Innlogget + «Logg ut av Fiken», eller «Logg inn i Fiken») og «Aritma-innlogging  Lagret/Ikke lagret»; nederst «Logg ut». Trykk på Logg ut viser valget i lista («Logg ut av Regnskap og slett det som er lagret på enheten» / «Bli innlogget») i stedet for popup.
- ⋯-menyen på Oppfølging (Hent fra Fiken nå, Logg ut) er borte. «Logg ut av Fiken» i Bankkonto-menyen og Aritma-nøkkelen på Fiken-siden står fortsatt der de var.

## «Registrer likevel» (2.47, Tor 22.12.2026)
Et avdrag eller abonnement har ofte samme avtale- eller kundenummer i fakturanummerfeltet hver gang, og dobbeltsjekken stoppet det. Nå har banneret knappen «Registrer likevel» ved siden av «Prøv igjen». Appen sender id-en til kjøpet banneret viste (`likevel_kjop`), og serveren godtar bare akkurat det kjøpet: er det kommet et nyere med samme nummer, stopper den på nytt. Det nyeste kjøpet vises, så ett trykk holder også når det er mange avdrag fra før. Dobbeltsjekken før betaling (`betaling_sjekk`) er uendret og har ingen slik knapp.
