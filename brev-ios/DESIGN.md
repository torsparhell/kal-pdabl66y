# Design – Brev

> Les først `design/IOS-DESIGNREGLER.md` (felles for alle iOS-appene) og designreglene i `CLAUDE.md`. Denne fila har beslutninger bare for denne appen. Endre ikke noe som står her uten at Tor har bedt om det. Før endringer i `design/ENDRINGSLOGG.md`.

**Farge:** blå, mørk Spark-grå bakgrunn (Tors valg – beholdes).

## Slik leser du designet (delt opp 12.12.2026)
Denne fila har det som gjelder HELE appen. Beslutningene for hver del ligger i egne filer – les bare den du skal endre, og før nye beslutninger i samme fil (ny seksjon nederst):
- **`DESIGN-skrive.md`** – Skrivevinduet, utkast og sending: skrivevinduet · Send alltid synlig · endre navn og signaturvarsel · utkast fra Claude · lim inn bilde i utkast, inni teksten · lim inn bilde i utkast · skann og ta bilde i skrivevinduet
- **`DESIGN-lese.md`** – Åpen e-post og samtale: vedlegg, lenker, svar: gjøremålet øverst · vedlegg skal synes · EHF videre som PDF · bilder i vedlegg sveipes ned · reaksjoner og viktig · kalendersvar, flaggfarger, lesekvittering · avmelding, autosvar, falsk avsender · Google-lenker åpnes som riktig konto · Google-dokumenter vises som PDF i Brev · nye detaljer om en hendelse som alt står i kalenderen · Ryddet historikk og «Vis original» · nye svar i åpen samtale · vedlegg i samtalen og arkiverte e-poster · Eldre navn på adresser som går på omgang
- **`DESIGN-liste.md`** – Innboks, søk, mapper, regler og velgemodus: søk · ☰ viser mapper, konto i undermeny · «Ikke spam» i Søppelpost · regelpakker (de gamle Gmail-filtrene) · Mac: «Flytt til mappe» og «Til innboks» · iPhone: velg flere e-poster
- **`DESIGN-fiken.md`** – Fiken og regnskap i Brev: utlegg med kvitteringer sendes bare til Fiken · «Betal i Fiken» · Aritma-innlogging på Fiken-siden (12.12.2026, felles med Brev)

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
- Ved Send (øverst i søylen): «Legg ved» og «Minimer». Minimerte utkast vises som egne knapper øverst i søylen og åpnes med ett trykk.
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

