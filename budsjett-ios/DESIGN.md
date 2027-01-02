# Design – Budsjett

> Les først `design/IOS-DESIGNREGLER.md` (felles for alle iOS-appene) og designreglene i `CLAUDE.md`. Denne fila har beslutninger bare for denne appen. Endre ikke noe som står her uten at Tor har bedt om det. Før endringer i `design/ENDRINGSLOGG.md`.

**Farge:** systemets blå, grønn for «klar til fordeling».

## GJELDER NÅ (sammendrag – les dette først)
Skrevet 20.12.2026 ut fra seksjonene under (ikke fra koden). Sier sammendraget og en seksjon forskjellige ting, gjelder den NYESTE seksjonen og koden – rett da sammendraget. Ny beslutning: ny seksjon nederst OG oppdater punktet her. Navnet i parentes er seksjonen med detaljene.
Dekker til og med: Nettoformue sier fra når en konto er skjult (13.12.2026) og faste regler (22.12.2026) og like utgaver (22.12.2026) og angrepila i «Framover» (25.12.2026) og rettinger etter skjermbilderunden (25.12.2026) og graf, stor skrift og navnelengde (25.12.2026)
- **Innlogging (29.12.2026):** passkey, eller passord og kode. Se nederst.
- **PC-en (1.1.2027):** uten adresse i Innstillinger som før. «Slipp inn Windows» (2.1, bare iPhone). Se nederst.
- **Farge:** systemets blå, grønn for «Klar til fordeling».
- **Budsjett-fanen:** regnearket med fire kolonner (flest kategorier på den lave skjermen); kolonnetitlene står fast øverst når lista rulles (24.12.2026), med faste kolonnebredder (sju siffer og minus). Måneden som tittel med meny (`toolbarTitleMenu`), ingen piler i egen linje. «Klar til fordeling» som grønn linje under tittelen, ikke helgrønt felt. (Vedtatt)
- **Søylen og fanene:** Fordel automatisk uthevet i søylen, innboksen med systemets `.badge()`. Trykk på tryllestaven: forbruk og mål, så opp til snittet; uten KI. KI bare bak «Spør Lokal KI». Langt trykk: faste valg; angreboble. (Smart fordeling 2.1.2027) Fanelinja Budsjett, Kontoer, Plan er systemets `TabView`. (Vedtatt)
- **Kategorisiden:** posteringene er siden. Over lista bare tall og den delte Fordel-knappen (beløpet = ett trykk, pila = snitt, skriv beløp, flytt, nullstill). Forslag som brikke på raden; trykk på raden velger kategori. Mål og undergrupper bak «…». (Kategori- og inntektssiden 23.12.2026)
- **Inntekter:** linja «Klar til fordeling» viser om lønna har kommet og åpner inntektssiden (banksaldoer, faste, ikke tatt med, andre). Pengealder står der. (Kategori- og inntektssiden 23.12.2026)
- **Framtidige måneder:** forventede tall i grått (mål, sparemål, snitt), trykk på et tall for å endre, «Vanlig budsjett» slår på den ekte fordelingen. Trykk på raden ruller ned historikken under den: Inntekt = 20 siste lønninger, bare lønn (26.12.2026), kategori = forbruk per måned i snittperioden (24.12.2026), med måneden vi er i øverst som «hittil»; den teller i snittet når den trekker det opp (26.12.2026). «Framover» viser ett år med til overs og til rådighet. Anslagene tar aldri av pengene som kan fordeles nå. (Framtidige måneder 23.12.2026)
- **Forklaring og egne beløp i «Framover» (26.12.2026):** en åpen rad har «Derfor 2 250 kr» og hvorfor øverst. Endres en kategori med egne beløp måned for måned, spør et ark (rutenett med månedene) om det gjelder bare måneden eller også de neste; andre kategorier spør aldri. Støtte til en kategori samler seg der og er ikke «til overs». Gjeld som betales tilbake, er en egen linje under Inntekt til den er borte. Likt på Mac og Windows.
- **Angrepila i «Framover» (25.12.2026):** i måneden beløpet ble satt; er den passert, i den første måneden framover. Videreført beløp på et sparemål stopper når målet er nådd.
- **Indre skjerm:** kategorien åpnes i `.inspector` til høyre, ikke som ark. (Vedtatt)
- **Skjulte kontoer:** «Skjul» virker med en gang med angreboble («Sparekonto skjult  Angre», 6 s). Innstillinger → «Skjulte kontoer  N ›» under Kategorier åpner lista med «Vis igjen»; Mac har knappen «Skjulte kontoer  N» i Kontoer-fanen. (Skjulte kontoer)
- **Nettoformue:** grå fotnote «Uten N skjulte kontoer» under Nettoformue bare når noe er skjult; trykk åpner den samme `SkjulteKontoerView`. Mac har samme linje og fotnote øverst over kontoene i sidemenyen. (Nettoformue sier fra når en konto er skjult; Like utgaver 22.12.2026)
- **Autolagring og ord (22.12.2026):** eksisterende mål og transaksjoner lagres av seg selv på iPhone og Mac («Ferdig», ikke Avbryt/Lagre). Nye forkastes bare med «Avbryt». Det heter «Endre navn». Hake på raden godkjenner på kontosiden.
- **«Bruk alltid for» / «Husk valget»:** av fra start på iPhone og Mac. Uten fast regel foreslås kategorien fra sist. Mac forklarer på og av når pekeren holdes over. (Faste regler bare når Tor slår dem på, 22.12.2026)

- **Til gode for felles (25.12.2026):** én linje på forsiden under «Framover» (navn og beløp) og eget kort i Plan over «Gjeld». Begge åpner den vanlige kategorisiden. Mac har det samme.
- **Felles skylder Buffer (25.12.2026):** egen linje under «Tor skylder» på forsiden (Mac: knapp i samme rad). Åpner den vanlige kategorisiden for Buffer, med «Betal tilbake …» og «Betal del».
- **Over tid i Plan (25.12.2026):** utgiftene vises som én samlet linje; bryteren «Samlet | Fem største» viser de fem største og «Øvrige», med forklaringen under grafen. Likt på Mac.
- **Stor skrift på forsiden (25.12.2026):** tallkolonnene står ved siden av navnet; tabellen vokser ikke over `xLarge`. Nye og omdøpte kategorier har høyst 24 tegn (`maksKategorinavn`).
- **Dra for å hente (25.12.2026):** hjulet slipper med en gang; bankene hentes samtidig i bakgrunnen.
- **Venter på faktura (25.12.2026):** Elisabeths kortregning føres midlertidig på antatte kategorier og godkjennes av seg selv. Eget rolig kort nederst i Til gjennomgang; trykk viser fordelingen. Mac har samme del i Til gjennomgang. «Les inn faktura»: nederst (2.1.2027).
- **Hurtigfordeling (25.12.2026):** tryllestaven og hurtigvalgene for hele måneden øker bare, de tar aldri bort penger. «Nullstill» er unntaket.
- **Oppdelt kjøp (25.12.2026):** under en kategori vises delen som hører dit, med «av 2 345» i grått under. En del uten kategori kan ikke lagres; finnes en slik, står kjøpet i «Trenger kategori» og åpnes i skjemaet.
- **Lange navn (25.12.2026):** er navnet på en kategori eller konto for langt til tittelen, står «Kategori» eller «Konto» som tittel og hele navnet øverst på siden. Datoer som ikke er i år, har årstall.
- **Alle transaksjoner:** rad under Nettoformue på iPhone; samme side som for én konto, uten kontofilter. Mac har den i sidemenyen. (Like utgaver 22.12.2026)
- **Type og «I budsjettet»** på en konto som finnes: i kontoens «…»-meny på iPhone, i Innstillinger → Kontoer på Mac. (Like utgaver 22.12.2026)
- **Banktilgang som går ut** (sju dager før): varseltrekant på innboksen på iPhone, fast oransje linje med «Forny» nederst i sidemenyen på Mac. (Like utgaver 22.12.2026)

# Historikk – beslutningene slik de ble tatt, eldst først

## Vedtatt (Tor 30.11.2026: «Nydelig»)
- Regnearket med fire kolonner beholdes (viser flest kategorier på den lave skjermen).
- Måneden som tittel med meny (`toolbarTitleMenu`); ingen piler i en egen linje.
- «Klar til fordeling» som grønn linje under tittelen, ikke helgrønt felt.
- Kolonnetitlene ligger i lista (overskrift for delen med gruppene), ikke egen `safeAreaInset`-linje (endret 24.12.2026: de står fast).
- Fordel automatisk uthevet i søylen; innboksen med systemets `.badge()`.
- Fanelinja (Budsjett, Kontoer, Plan) er systemets `TabView`.
- Indre skjerm: kategorien i `.inspector` til høyre i stedet for ark.

## Skjulte kontoer (Tor 12.12.2026, designvalg punkt 20 og 21)
- «Skjul» på en konto skjuler den med en gang og gir angre-boble nederst: «Sparekonto skjult  Angre» (6 s).
- Innstillinger → raden «Skjulte kontoer  N ›» rett under Kategorier åpner en liste med «Vis igjen» per konto. Mac: knappen «Skjulte kontoer  N» i Kontoer-fanen.
- Kontoer: under «Nettoformue» står en grå fotnote «Uten 1 skjult konto» / «Uten N skjulte kontoer» når noe er skjult; trykk åpner den samme lista «Skjulte kontoer». Ingen fotnote når ingenting er skjult (13.12.2026, se nederst).

## Nettoformue sier fra når en konto er skjult (Tor 13.12.2026, Ja i Skisser til valg, 2026-12-07-gj-b14-07)
- Seksjons-footer under raden «Nettoformue» i Kontoer: grå tekst «Uten 1 skjult konto» / «Uten N skjulte kontoer». Vises bare når det finnes skjulte (lukkede) kontoer.
- Trykk åpner den eksisterende `SkjulteKontoerView` (samme side som Innstillinger → Skjulte kontoer), ikke en ny side.
- Mac viser ingen nettoformue-sum (bare grafen i Plan), så der er det ingen linje å sette fotnoten under; knappen «Skjulte kontoer  N» i Kontoer-fanen finnes fra før.

## Planlagte og gjentakende transaksjoner (Tor sa ja 20.12.2026)
- Innstillinger → «Planlagte transaksjoner  N» under Regler for kategorier. Lista sortert etter neste dato, med beløp, kategori og «5. jan · Hver måned».
- «Ny planlagt» nederst i søylen. Arket: samme felt som en vanlig transaksjon pluss «Neste gang» og «Gjentas» (én gang, hver uke, annenhver uke, hver måned, hvert kvartal, hvert år). Ny: Avbryt/Legg til. Eksisterende autolagres. Slett gir angreboble.
- Lista ligger på serveren (budsjett.planlagte). Når iPhone eller Mac åpnes, fører serveren det som har forfalt (med lås, aldri dobbelt) og flytter neste dato frem.
- Mac: Innstillinger (⌘,) → fanen «Planlagte»: tabell (Neste, Mottaker, Kategori, Gjentas, Beløp) og en linje nederst for ny planlagt, ⌫ sletter.
- Ved sammenslåing: kjør budsjett-ios/supabase/2026-12-20-planlagte.sql og legg ut budsjett-funksjonen på nytt.
## Rapporter (Tor sa ja 20.12.2026)
- Plan: ny seksjon «Rapporter» rett under grafen «Over tid», med to rader: «Inntekt mot utgift» og «Alder på pengene  N dager».
- Inntekt mot utgift: grønne (inntekt) og blå (utgift) søyler side om side per måned i 18 måneder, «Til overs i snitt per måned», og lista «Måned for måned» med det som ble til overs (oransje når minus, aldri rødt).
- Alder på pengene: stort tall «N dager nå», linjegraf per måned og en stiplet linje ved 30 dager.
- Mac: knappene «Inntekt mot utgift» og «Alder på pengene» i verktøylinja i Plan åpner de samme sidene som ark. Samme fil (Rapporter.swift) på begge.
- Forbruk per kategori over tid fantes fra før («Over tid» → Utgifter) og er ikke endret.
- Ved sammenslåing: legg ut budsjett-funksjonen på nytt (ny handling pengealder_historikk). Ingen databaseendring.
## Faste regler bare når Tor slår dem på (Tor 22.12.2026)
- «Bruk alltid for «…»» på en transaksjon og «Husk valget» i gjennomgangen er av fra start på iPhone og Mac (før: på på iPhone, av på Mac). Tor: «kjør din anbefaling … av som default men med en god beskrivelse på hover på macOS».
- Grunnen: ett uvanlig kjøp skal ikke bli en fast regel uten at han merker det. Budsjett foreslår uansett kategorien han brukte sist hos samme mottaker.
- Mac: hover på bryteren sier hva På og Av gjør.

## Like utgaver (22.12.2026)
Bygget etter den faste regelen om at alle utgaver av en app skal ha de samme funksjonene (Tor 2.12.2026, `CLAUDE.md`). Ingen ny skjerm, og ikke noe Tor har godkjent særskilt: hver ting fantes alt i den andre utgaven.
- **Mac:** Nettoformue med fotnoten om skjulte kontoer over kontoene i sidemenyen. Trykk på en gjeld i Plan åpner nedbetalingsplanen i et ark (`Nedbetaling.swift`, delt). Inspektøren for Diverse har «Undergrupper i Diverse», som åpner lista i et ark (`Undergrupper.swift`, delt). Banktilgang som går ut innen sju dager, står nederst i sidemenyen med «Forny».
- **iPhone:** kontoens «…»-meny har Type og «I budsjettet». Hver del av en delt transaksjon har et notatfelt ved siden av beløpet. «Alle transaksjoner» under Nettoformue åpner kontosiden uten kontofilter.

## Smart fordeling (Tor 23.12.2026)
Trykk på tryllestaven fyller alle mål og dekker det faktiske forbruket i måneden. Forslaget lages av Claude på forhånd
etter hver bankhenting. Modellen ligger i `budsjett.innstillinger` («fordel_modell») og endres uten ny app.
De faste valgene ligger på langt trykk. Likt på iPhone og Mac.

## Tryllestaven uten KI, egen KI-knapp (Tor 2.1.2027, erstatter det over)
- Tryllestaven (`fordel_smart`) er ren regning: forbruk det ikke står penger til fra før, så målene, så kategorier uten mål
  opp til snittet siste 12 md (penger som står fra før, teller med). Rekker ikke pengene til snittene, får alle like stor andel.
  Øker bare.
- KI ligger bare bak den egne knappen «Spør Lokal KI» (`fordel_ki`): iPhone rad under «Klar til fordeling», Mac i
  verktøylinja, Windows ved «Fordel automatisk». Angreboblen sier «er fordelt av Lokal KI».

## Kategori- og inntektssiden (Tor 23.12.2026)
Skisser vist i chatten og godkjent med «Bygg alt og push». Kategorisiden viser posteringene tett, med flytting til andre
kategorier (lærer forslagene). Egen inntektsside med hva appen tror står i banken. Delt Fordel-knapp. Likt på iPhone og Mac
(Mac: nedtrekksmeny på mappeikonet, mål og flytting i «Mål og flytting»).

## Lokalt først (Tor 23.12)

Alt som kan gå lokalt i Budsjett, skal gå lokalt: lister og sider viser det lagrede med en gang og henter ferske tall
etterpå, og en fordeling endrer tallene før serveren har svart. «Fordel»-knappen på en kategori regnes på enheten: den
fyller opp til faktisk forbruk (i denne måneden og framover også målet) og spør aldri Claude. Bare tryllestaven for hele
måneden, bankhenting og anslagene framover regnes på serveren.

## Framtidige måneder (Tor 23.12.2026)
Bestilt i samtale: se forventet inntekt og utgift framover, og hvor mye det er til ferie, uten at pengene i dag bindes.
Bygget uten at Tor så skissen på nytt (han svarte «Ja» på å bygge uten). Reglene for anslaget ligger i
budsjett.innstillinger 'prognose'; egne endringer i budsjett.prognose. Likt på iPhone og Mac.

## Historikk under radene i framtidige måneder (Tor 24.12.2026)
Bestilt i samtale («slide down»): trykk på Inntekt eller en kategori viser grunnlaget rett under raden, så han kan føre et riktigere beløp. Trykk igjen lukker. Beløpet endres som før. Likt på iPhone og Mac.

## Videreføring, poster, historikk og fast overskrift (Tor 24.12.2026)
- Et beløp satt i en framtidig måned gjelder alle senere måneder («videreført») til et nytt settes. Angrepilen står bare i måneden der det ble satt (er den passert: i den første måneden framover, 25.12.2026).
- «Ferie» i Framover er sparingen framover; raden viser hva hver tur i Ferie-gruppen har kostet, også skjulte.
- Nederst i en framtidig måned: «Legg til eller skjul poster» (samme kategoriskjerm som i Innstillinger). Skjul og Vis har angre-boble. Ingenting skjules automatisk.
- Kategoriarket viser denne måneden som før, og under den tidligere måneder, delt per måned.
- Budsjettforsiden: kolonnetitlene står fast; gruppelinjene ruller med. Kolonnebreddene er faste (`Kolonne`).

## Angrepila i «Framover» når måneden er passert (feiljakt 25.12.2026)
Et beløp satt for januar gjaldt videre etter 1. januar, men pila tilbake til forslaget forsvant med måneden. Nå står den i den første måneden framover, og forslaget gjelder derfra (rad uten beløp i `budsjett.prognose`). Et videreført beløp på et sparemål stopper når målet er nådd, ellers sto det «spart 60 000 av 20 000». Setter Tor et beløp i selve måneden, gjelder det uansett. Likt på iPhone og Mac.

## Rettinger etter skjermbilderunden (25.12.2026)
Feilrettinger uten nye valg: hele beløp og navn, «Flytt» øverst i «Flytt penger», «Prøv igjen» i stedet for evig hjul, tekst på tomme sider, og delbeløpet på oppdelte kjøp. Mac: langtidsmål åpnes med ett klikk, som gjelden. Ikke endret, venter på Tor: standardvalget i «Over tid» (hver kategori for seg) og regnearket på forsiden med stor skrift.

## Venter på faktura og hurtigfordeling (25.12.2026)
Tor godkjente tegnet skisse («bygg skissen»). Og: «Den knappen bør vel aldri kunne redusere poster, bare evt øke de?»

## Til gode og henting i bakgrunnen (Tor 25.12.2026)
Skisse av Plan godkjent; Tor ville også ha linja på forsiden. Dra-ned skal ikke holde hjulet mens bankene svarer.

## Felles skylder Buffer (Tor 25.12.2026)
- Tor: en linje på topp med hva felles skylder bufferkontoen, med mulighet for å fordele hele eller deler dit.
- Innstillingen `skylder_buffer` (beløp, fra-måned, fast sparing). Bare det som fordeles utover den faste sparingen regnes som tilbakebetalt.

## Graf, stor skrift og navnelengde (Tor 25.12.2026)
- «1 A+B med toggles»: både én samlet linje og de fem største med resten samlet, med bryter mellom dem. Samlet er standard.
- «2b – da får vi heller ha kortere navn og makslengde»: tallkolonnene blir ved siden av navnet med mindre skrift, og kategorinavn har makslengde.

## Hvorfor beløpet er som det er, og egne beløp per måned (Tor 26.12.2026)
- Tor: «Jeg kommer til å glemme ut alt vi har gjort» og «Ja lag skissene du viste». Grunnen ligger i `budsjett.prognose.grunn`; «Satt av deg» med dato når han selv har endret. Når måneden er kommet, står «Anslag» og grunnen på kategorisiden.
- Valget: «Endre bare juli til 2 600» (hovedknapp), «Sett 2 600 fra juli og framover», «Behold 2 250». Angreboble etterpå. Forlates siden mens han skriver, gjelder endringen bare måneden.

## Innlogging med passkey og kode (Tor 29.12.2026, godkjent skisse)
- «Bruk passkey» øverst, «Eller med passord og kode» under, så e-post og passord. Har kontoen tofaktor: «Skriv koden». Delene er felles (`felles/Sources/Felles/Innloggingsdeler.swift`). Avvist innlogging (401/403) beholder køen.

## Budsjettet på PC-en: låse opp (Tor 1.1.2027, skisse A)
- Tor: «Og lag skisse A», «Nei velg 1 time, justerbart i innstillinger», «Ja begge er greie».
- Passkeyarket kommer av seg selv når appen kommer fram og PC-en er låst. Tallene fra sist vises med en gang under. Avbrutt: knappen «Lås opp og hent» øverst (Mac: nederst i sidemenyen). Ingen egen «Uten nett»-del i denne modusen.
- Ikke kontakt med PC-en: det vanlige feilbanneret med kode og «Prøv igjen».
- Første gang vises reservekoden i et ark som bare lukkes med «Jeg har lagret den».
- Innstillinger → Sikkerhet: «Adresse til PC-en», «Lås etter» (15 og 30 minutter, 1, 2 og 4 timer; 1 time fra start) og «Lås nå».
- Appen går først over til PC-en når den svarer at tallene er flyttet og kontrollert. Ingen historikk skal tapes.
- «Bruk reservekoden» (Tor 1.1.2027, «ja»): lenke under «Lås opp og hent» (låst side, Mac-sidemenyen og Innstillinger). Ark med ett kodefelt, «Lim inn», «Lås opp» og «Avbryt». Etterpå kobles passkeyen til på nytt.
- Flyttingen: raden «Flytt tallene til PC-en» i Sikkerhet, bare når det er låst opp og reservekoden er lagret. Svaret står under: «Tallene er flyttet. Antall og summer stemmer.» eller «Stemmer ikke. Skyen brukes som før.» Skyen slettes ikke.
- Reservekoden vises ved hver opplåsing til «Jeg har lagret den» er trykket.
- (Tor «ja» 1.1.2027 21:47) Er PC-adressen satt, går iPhone og Mac aldri til skyen uten at PC-en selv har svart at den ikke har tallene. Uten kontakt er appen frakoblet (sist hentede tall, endringer i kø).
- Fra PC-en gir Lokal KI forslagene: tryllestaven, flytteforslag og kategori for nye butikker («Forslag fra Lokal KI», må bekreftes). Nettsøk på butikknavn er ikke bygget.

## Slipp inn Windows (Tor 2.1.2027, «9: Ja»; bare iPhone, ikke Mac)
- Kortet kommer når appen åpnes, kommer i forgrunnen og rett etter opplåsing, og mens appen står åpen.
- «Slipp inn Windows» ber alltid om Face ID på nytt. Avvis er en tekstlenke. Aldri rødt, ingen «…».
- Koden skrives ikke inn noe sted, den er til å sammenligne med Windows-skjermen.
- Forespørselen gjelder i to minutter. Er den utløpt, forsvinner kortet.

## Les inn faktura (Tor 2.1.2027, «ikke vis skisse bare sett i gang og bygg»)
- Knappen står øverst i Til gjennomgang (iPhone og Windows) og i verktøylinja (Mac). Med gjetninger som venter heter den «Bekreft N gjetninger» på iPhone og Mac.
- Arket «Kortfaktura»: Velg PDF, hva som ble fordelt, at gammel gjetning er erstattet, nye gjetninger med kategorivalg og «Stemmer», betaling som ventes, og hvordan neste regning gjettes.
- PDF-en går bare til PC-programmet. Lokal KI får bare butikknavnet, og bare når ingen kategori finnes fra før.
