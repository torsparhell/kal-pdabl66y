# Design – Brev

> Les først `design/IOS-DESIGNREGLER.md` (felles for alle iOS-appene) og designreglene i `CLAUDE.md`. Denne fila har beslutninger bare for denne appen. Endre ikke noe som står her uten at Tor har bedt om det. Før endringer i `design/ENDRINGSLOGG.md`.

**Farge:** blå, mørk Spark-grå bakgrunn (Tors valg – beholdes).

## Slik leser du designet (delt opp 12.12.2026)
Denne fila har det som gjelder HELE appen. Beslutningene for hver del ligger i egne filer – les bare den du skal endre, og før nye beslutninger i samme fil (ny seksjon nederst):
- **`DESIGN-skrive.md`** – Skrivevinduet, utkast og sending: skrivevinduet · Send alltid synlig · endre navn og signaturvarsel · utkast fra Claude · lim inn bilde i utkast, inni teksten · lim inn bilde i utkast · skann og ta bilde i skrivevinduet
- **`DESIGN-lese.md`** – Åpen e-post og samtale: vedlegg, lenker, svar: gjøremålet øverst · vedlegg skal synes · EHF videre som PDF · bilder i vedlegg sveipes ned · reaksjoner og viktig · kalendersvar, flaggfarger, lesekvittering · avmelding, autosvar, falsk avsender · Google-lenker åpnes som riktig konto · Google-dokumenter vises som PDF i Brev · nye detaljer om en hendelse som alt står i kalenderen · Ryddet historikk og «Vis original» · nye svar i åpen samtale · vedlegg i samtalen og arkiverte e-poster · Eldre navn på adresser som går på omgang
- **`DESIGN-liste.md`** – Innboks, søk, mapper, regler og velgemodus: søk · ☰ viser mapper, konto i undermeny · «Ikke spam» i Søppelpost · regelpakker (de gamle Gmail-filtrene) · Mac: «Flytt til mappe» og «Til innboks» · iPhone: velg flere e-poster
- **`DESIGN-fiken.md`** – Fiken og regnskap i Brev: utlegg med kvitteringer sendes bare til Fiken · «Betal i Fiken» · Aritma-innlogging på Fiken-siden (12.12.2026, felles med Brev)

## GJELDER NÅ for hele appen (sammendrag – les dette først)
Skrevet 12.12.2026 ut fra seksjonene under og et søk i koden. Sier sammendraget og en seksjon forskjellige ting, gjelder den NYESTE seksjonen og koden – rett da sammendraget. Ny beslutning: ny seksjon nederst OG oppdater punktet her.
- **Innlogging (29.12.2026, godkjent skisse):** «Bruk passkey» øverst, «Eller med passord og kode» under, så e-post og passord. Har kontoen tofaktor: «Skriv koden». Delene er felles (`felles/Sources/Felles/Innloggingsdeler.swift`).
- **Brev er UIKit på iPhone, med Mac-app.** Forbilde: Spark (og Mail for systemoppførsel). Blå, mørk Spark-grå bakgrunn. Det som bygges på iPhone, bygges på Mac i samme omgang.
- **Søylen i innboksen:** Ny e-post nederst der tommelen hviler; kalenderknapp og den blå KI-knappen «Utkast fra Claude» øverst (KI-knappen bare når det finnes utkast, med antallet; åpner mappen «Fra Claude», se `DESIGN-skrive.md` 15.12). Innboks-menyen er tittelen («Innboks ⌄»). Innstillinger ligger i ☰/postkasselista, ikke i verktøylinja.
- **Leseren:** Arkiver / «Til innboks» øverst i søylen under tilbake-pila, kalenderknapp øverst; nederst Svar, Videresend, Slett og tre prikker – på den ytre skjermen ligger valgene rett i verktøylinja, så systemet samler det som ikke får plass i én flat «…» – aldri «…» inni «…» (21.12). Trykk på et bilde i e-posten åpner bildevisningen (zoom, del/lagre) (21.12). Åpnet fra Søppelpost: «Ikke spam» (grønn) i stedet for Arkiver (21.12). «Flytt til» har Innboks øverst (21.12, også Mac; Mac-leseren har også «Ikke spam»). Slett gir angre-boblen og tar hele samtalen, som Arkiver, sveip og Mac (22.12). Arkiver/slett/flytt går rett tilbake til lista, raden glir rolig ut (ca. 0,4 s), serveren tar jobben etterpå.
- **Mac har to design** (13.12): Klassisk (tre kolonner, standard) og Magasin (uten venstremeny, mørkeblå topp, serif, rader delt etter dato, innbokslista til venstre og e-posten til høyre under én blå topp, 23.12). Bryter i verktøylinja / ⇧⌘M. Detaljer i `DESIGN-liste.md`.
- **Sveip i e-postlista er nok** (Tor 12.12): ingen ekstra knapper for arkivering på radene. Ellers i appen skal handlinger ha synlig knapp.
- **Angre-boble** etter arkiver, slett, flytt, «Ikke spam», sletting av regler og filtre – også på Mac. På Mac angrer ⌘Z (Rediger → Angre) det samme som boblen, men tekst først når markøren står i et tekstfelt; teksten i boblen brytes, kuttes aldri (13.12). Sletting av en konto spør først, med knappen «Slett kontoen fra Brev».
- **Regler og filtre:** eksisterende lagres av seg selv ved Tilbake; «Lagre» bare for nye, grå med forklaring når noe mangler. Mac-arket har Avbryt/Lagre (Avbryt betyr avbryt). Ny regel som arkiverer: tilbake til innboksen med en gang. Regelforslag fra Claude foreslår å utvide en regel du har. Claude får e-posten bare når du ber om det: første rad i «Lag regel» er knappen «Spør Claude om et mønster» (13.12, iPhone og Mac).
- **Kalenderen** er felles med Almanakk (`felles/KalenderSkjermer`, Mac: `felles/KalenderSkjermerMac`) – endres der. Invitasjoner som i Spark: datoflis, uka under kortet, forslaget i oransje med stiplet kant.
- **Varsler** har bare «Arkiver». Lyd når e-posten faktisk er sendt. Indre skjerm: liste og e-post side om side.
- **Sending** (12.12): arket «Sending» bak klokkeknappen – påminn hvis ingen svarer, viktig, lesekvittering, send senere, send og arkiver. Detaljer i `DESIGN-skrive.md`.
- **Utboks:** «Send nå» på en planlagt e-post spør først («Send nå i stedet for <tid>»), se `DESIGN-skrive.md` (13.12). Menyen ved Google-dokumentet heter «Flere valg» (13.12).
- **Designvalg fra feiljakten** (12.12): «Send alle nå» øverst i Utboks, større trykkflate i kalenderforslaget, «Møter» som egen knapp i Google-dokumentet, «− Fjern» på avsendere i regelgrupper, nytt navn bare på kortet med adressen, delt tekst blir med i utkast med bilder. Detaljer i del-filene.

- **Feil og bekreftelser** (designgjennomgang 20.12): feil vises i feilbanneret øverst (`Models/BrevFeilbanner.swift`: tjeneste, feilkode, «Prøv igjen», ×), ikke popup. Sletting i Utboks: med en gang, angreboble. Skrivevinduet (iPhone og Mac, Tor 20.12): Lukk (×) lagrer kladden uten å spørre, boblen sier «Kladd lagret» med «Forkast»; søppelbøtta forkaster, boblen sier «Kladd forkastet» med «Angre». «Avbryt» med Slett/Lagre kladd er borte. Konto-pause har synlig knapp på raden i Innstillinger. Fra 25.12: banneret og angreboblene vises også over en åpen e-post (ytre skjerm) og i skrivevinduet; «Prøv igjen» bare når det finnes noe å prøve.

**Erstattet:** Slett bare bak «…» i leseren (→ synlig 12.12) · arket «Send senere» (→ «Sending» 12.12) · popupen «Det gikk ikke» og «Slette e-posten?» i Utboks (→ banner/angreboble 20.12) · «Vil du lagre kladden?» på Mac og «Avbryt»-valgene på iPhone (→ lagres alltid, «Kladd lagret · Forkast» 20.12) · «Søkefeltet blir i topplinja» som eneste regel (→ se søk i `DESIGN-liste.md`: egen linje mens du skriver) · «Svar alle» i «…» (→ meny på Svar).

# Historikk – beslutningene slik de ble tatt

## Vedtatt (Tor 30.11.2026)
- **Ny e-post nederst i søylen**, der tommelen hviler.
- Innboks-menyen som tittel med `toolbarTitleMenu`, ikke egen tekstmeny i verktøylinja.
- **Søkefeltet blir i topplinja** (Tor 1.12.2026: «Jeg trenger ikke at søkefeltet tar opp en egen linje hele tiden når jeg har så lite vertikal plass»). Det skal ikke flyttes inn i innholdet.
  - Innstilling «Søk» (Tor 1.12.2026, kveld): i topplinjen (standard), som knapp øverst i søylen, eller begge. Mens du skriver, skjules «Innboks ⌄» og søkefeltet får hele linjen.
- Innstillinger flyttes ut av verktøylinja (inn i postkasselista).
- Søkefeltets bredde skal ikke regnes ut fra `UIScreen.main`.
- Sveipet (DirectSwipe) beholdes, men skal ha VoiceOver-handlinger og respektere «Reduser bevegelse».
- Lyd når e-posten faktisk er sendt (følger lydbryteren).
- Indre skjerm: liste og e-post side om side, som Mail.

## Vedtatt (Tor 30.11.2026, kveld)
- Skrivevinduet: toppen (Til/Kopi/Fra/Emne) foldes sammen til én linje mens du skriver i teksten.
- Ved Send (øverst i søylen): «Legg ved» og «Minimer». Minimerte utkast vises som én knapp (`doc.text`) øverst i søylen i innboksen (16.12, se `DESIGN-skrive.md`).
- Lesevisningen nederst i søylen: Svar, **Videresend**, **Slett**, «…» (Arkiver / «Til innboks» står øverst i søylen). Slett ble synlig 12.12.2026 (Tor: kjør på, kan angres) – før lå den bare bak «…». Slett gir angre-boblen. Svar-ikonet i kortet er samme knapp som Svar nederst (meny «Svar alle / Svar …» når flere fikk e-posten); «Svar alle» er derfor tatt ut av «…».
- Arkiver/slett/flytt: tilbake til lista med en gang, serveren tar jobben etterpå.

## Vedtatt (Tor 1.12.2026, natt)
- Sveip-bort skal være rolig og tilfredsstillende, ikke «poppe» ut: raden bruker ca. 0,4 s ut, så lukker lista seg.
- Arkiver/slett/flytt fra leseren: tilbake til lista, og raden glir synlig ut der (fargen bak som ved sveip).
- Varsler har bare «Arkiver» (ikke hurtigsvar).
- Invitasjoner: uka fra kalenderen vises under invitasjonskortet, i samme stil som kalenderen. Invitasjonen vises i oransje med stiplet kant.
- Kalenderknapp øverst i søylen i leseren. Med invitasjon åpner den måneden med møtet og viser forslaget i oransje.

## Vedtatt (Tor 1.12.2026, morgen)
- Arkiver står øverst i søylen i leseren, som første knapp under tilbake-pila.
- Kalenderen i Brev følger Almanakk (bånd for flerdagshendelser med navnet én gang). **Fra 3.12.2026 er skjermene felles** (`felles/KalenderSkjermer`, Tor: «Som Almanakk + e-post»): endringer i kalenderskjermene gjøres der og gjelder begge appene. Invitasjoner og forslag fra e-post er Brevs tillegg (`brev-ios/Brev/Views/Kalenderforslag.swift`). Brev Mac bruker Almanakk Macs skjermer (`felles/KalenderSkjermerMac`) i kalendervinduet (`MacKalenderVindu`) fra 3.12.2026.
- Invitasjoner som Spark: datoflis, tid, sted, arrangør, deltakere, beskrivelse og «Åpne tilhørende melding». Året vises når møtet ikke er i år.
- Uka under invitasjonen: måned og år tydelig, ingen ukenummer, knapp for å vise uka før og etter.
- Ny regel som arkiverer: tilbake til innboksen med en gang, treffene skjules mens de arkiveres. Feiler noe, kommer e-posten tilbake etter et minutt med rødt emne og forklaring.
- Regelforslag fra Claude ser på reglene du har og foreslår å utvide en av dem når e-posten er samme slags (Tor 1.12.2026).

## Redesign 12.12.2026 (Tor: «kjør på, kan angres»)
- **Arket «Sending»** (før «Send senere», klokkeknappen i skrivevinduet): øverst bryteren «Påminn meg hvis ingen svarer» (på = «Om 3 dager», med valgene Om 1 dag / Om 3 dager / Om 1 uke som knapperad under), så «Merk som viktig» og «Be om lesekvittering», så «Send senere» med tidene og «Velg tidspunkt …», nederst «Send og arkiver». Valgt påminnelse står som en linje over teksten i skrivevinduet («Påminner fre. 14.12 hvis ingen svarer»); trykk på linja åpner arket. Mac: menyen heter «Sending» og har samme rekkefølge; hjelpeteksten på knappen sier hva som er valgt.
- **Regler og Filtre:** «Endre»-knapp (systemets) i søylen for rekkefølge og sletting. Sletting (sveip, Endre, langt trykk «Slett regelen»/«Slett filteret») gir angre-boblen. En regel eller et filter du har fra før, lagres av seg selv ved Tilbake og appbytte – «Lagre» finnes bare for nye. «Flytt til mappe» uten mappe eller «Videresend til» uten adresse kan ikke lagres: «Lagre» er grå, og det som mangler står under handlingene (`MailRule.mangler`). Mac: minus og «Slett regelen» gir angre-boblen; arket har fortsatt Avbryt/Lagre (Avbryt betyr avbryt).
- **Kontoer:** sletting spør først, med knappen «Slett kontoen fra Brev» (iPhone: Endre/sveip i Innstillinger; Mac: minus).
- **Mac:** angre-boblen nederst i lista vises nå også etter Arkiver og Slett («Arkivert · Angre», ⌘Z), ikke bare «Ikke spam».

## Ja i Skisser til valg (Tor 13.12.2026, «ok fiks fra dokument»)
- **«Send nå» på en planlagt e-post spør først** (gj-b11-08): detaljer i `DESIGN-skrive.md`.
- **Claude får e-posten bare når du ber om et forslag** (gj-b11-10): «Lag regel» (iPhone `RuleBuilderView`, Mac `MacRuleBuilderView`) kaller ikke lenger brev-regelforslag når skjemaet åpnes. Første rad er knappen «Spør Claude om et mønster» (`sparkles`, blå tekst). Først ved trykk står «Claude undersøker e-posten …» og så forslaget som før.
- **⌘Z angrer arkiver og slett, og boblen kutter ikke teksten** (gj-27, Mac): Rediger → Angre (⌘Z) angrer sendingen som venter, ellers tekst når markøren står i et tekstfelt med noe å angre, ellers det boblen viser («Arkivert/Slettet/Ikke spam · Angre»). `MacUndoSendBar` har ikke lenger `lineLimit(1)`, så teksten brytes. Menyen ved Google-dokumentet heter «Flere valg» i stedet for «Mer» (felles `Models/GoogleDokument.swift`, også iPhone).

## Kode (Tor 15.12.2026) – innboksen delt i lag
- Innboksens `innhold` var én modifikatorkjede på ca. 320 linjer, og kompilatoren ga opp («unable to type-check … in reasonable time»). Den er nå delt i `innholdKjerne` → `innholdMedSoyle` (verktøylinja i `vanligSoyle`/`velgSoyle`, `@ToolbarContentBuilder`) → `innholdMedOppgaver` (.task/.onChange) → `innholdMedArk` (ark) → `innhold` (bobler og varsler). Utseendet er uendret.
- Ny sperre i `.github/scripts/for_push.py`: en SwiftUI-bit (`var x: some View/ToolbarContent`) over 150 linjer som er ny eller har vokst, stopper pushen. Legg nye knapper/ark i riktig lag, ikke i en ny lang kjede.

## Vedtatt 21.12.2026 – Ikke spam i leseren, Innboks i Flytt til, ingen «…» inni «…»
- Tor: «Brev mangler knapp for Ikke Spam. Den har også en … meny inni en annen … meny her» og «hvordan flytter jeg til Innboks?».
- Leseren åpnet fra Søppelpost: øverste knapp under tilbake-pila er «Ikke spam» (samme handling som den grønne knappen på raden, angre i boblen). Mac-leseren: grønn «Ikke spam»-knapp.
- Ytre skjerm: søylen rommer ikke Svar, Videresend, Slett og «…», så systemet la Slett og vår «…» i sin egen «…». Der legges nå valgene (Slett, Fest, farge, lest, Utsett, gjøremål, skriv ut, flytt) rett i verktøylinja, så systemet viser ÉN flat «…». Indre skjerm: som før.
- Trykk på et bilde i e-posten (ikke bilder i lenker, ikke små ikoner) åpner bildevisningen (Quick Look: zoom, sveip ned for å lukke, Del → Arkiver bilde).
- «Flytt til» (iPhone og Mac) har Innboks øverst. Fra arkivet/Alle e-poster tas e-posten ut av arkivet (som «Til innboks»).

## Vedtatt (Tor 22.12.2026) – Slett tar hele samtalen
- «Slett» i en åpen e-post på iPhone sletter hele samtalen, akkurat som «Arkiver» («det skal fungere likt som Arkiver ja»), med én angre-boble («Slettet (3)»). Gjelder e-postene i samme mappe som den du åpnet, som på Mac: egne svar i Sendt blir liggende. Knappen ser ut og står som før.
