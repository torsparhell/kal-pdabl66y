# Oppgaven: rett feilene i en app som finnes
En kontrollør har lest appen og funnet feilene under. Rett alle, én om gangen, de første først. For hver regel: skriv en test med eksemplet, og rett så koden. Egne tester som bekrefter feilen, skal rettes, men behold navnet på dem. Ikke endre noe annet. Bestillingen appen er laget etter, står nederst.

# Funn

Rett bare punktene under. `Modell.kt` og `Eksempel.kt` er låst.

## Regler.kt

**1. Krav 2 – `ferieforskjoyv`: feriedager før forfallsdagen teller ikke**
Koden skyver bare når selve forfallsdagen er en feriedag.
Eksempel: sistGjort 1.3.2026, intervall 7, ferie 3.–4.3. Riktig: 10.3. Koden gir 8.3.
Rett: gå dag for dag fra sistGjort + 1 så lenge dagen <= forfall. Er dagen i minst én ferie, legg én dag til forfall (grensen flytter seg med). Fjern takene på 400 og 5000.

**2. Krav 1 og 2 – `ferieforskjoyv`: oppgaver som aldri er gjort, skyves av ferie**
Uten sistGjort er forfallet i dag; ferieregelen regner fra sistGjort.
Eksempel: aldri gjort, i dag 10.3, ferie 9.–12.3. Riktig: 10.3 og «Aldri gjort». Koden gir 13.3 og «Om 3 dager».
Rett: returner `raa` når `sistGjort == null`. Sesongregelen gjelder fortsatt.

**3. Krav 3 – `sesong`: over tiden, men dagens måned er ikke med**
Koden returnerer `f` så snart forfallsmåneden er med, og kommer aldri til sjekken av dagens måned.
Eksempel: måneder 5–9, sistGjort 20.9.2026, intervall 10, i dag 29.12.2026. Riktig: 1.5.2027. Koden gir 30.9.2026 («90 dager over»).
Rett: flytt sjekken `f.isBefore(iDag) && iDag.monthValue !in maaneder` foran `if (o.maaneder.contains(f.monthValue)) return f`.

## Lager.kt

**4. Krav 8 og 13 – `synk`: skjermen henger mens nettet jobber**
`synk` holder samme lås som `gjort`, `endreOppgave`, `angre` osv. under `send` og `hent`. De kalles fra hovedtråden og fryser appen når nettet er tregt.
Rett: bruk en egen lås som bare hindrer to `synk` samtidig. Hold datalåsen kun rundt lesing/fjerning i `ko` og rundt `_innhold.value = ko.fold(hentet)…`, aldri rundt `tjener.send` eller `tjener.hent`. Fjern en endring fra køen først etter at `send` lyktes.

**5. Krav 11 – `angre`: feil dato og tur når det finnes eldre Gjort**
Finnes det andre Gjort, brukes den nyeste av dem, selv om den er eldre enn den som angres. Da skal verdiene fra før (`foer`) brukes.
Eksempel: sistGjort 1.3, en Gjort fra 20.2 finnes. `gjort` 10.3, så `angre`. Riktig: 1.3. Koden gir 20.2. Turen gjettes også fra den gamle Gjort i stedet for å settes tilbake.
Rett:
- sistGjort: finnes en gjenværende Gjort med dato >= datoen på den angrede, bruk den nyeste datoen. Ellers `foer.first`. Mangler `foer`: nyeste gjenværende dato, eller null.
- tur (bare ANNENHVER): er det registrert en Gjort på oppgaven etter den angrede (senere i `innhold.gjort`), la turen stå. Ellers `foer.second`.

**6. Krav 11 – `angre`: angre to Gjort, den eldste først**
`foer` for den siste peker fortsatt på den som er fjernet.
Eksempel: sistGjort 1.3. A = gjort 2.3, B = gjort 9.3. Angre A, så B. Riktig: 1.3. Koden gir 2.3. Turen blir feil på samme måte.
Rett: når A angres, finn neste Gjort registrert etter A på samme oppgave som har en `foer`, og gi den A sin `foer` (både dato og tur). Fjern så A fra `foer`.

**7. Krav 10 – `gjort` + `synk`: sistGjort kan gå bakover med to telefoner**
Eksempel: begge har sistGjort 1.3. Telefon A krysser av 5.3 uten nett. Telefon B krysser av 8.3 og synker. A får nett og synker. Riktig: 8.3. Koden gir 5.3.
Rett: når `synk` skal sende en `EndreOppgave` med sistGjort som kom fra `gjort`, hent først fra tjeneren og ta sistGjort ut av feltene hvis tjenerens dato er nyere. Er ingen felt igjen, fjern endringen uten å sende. Gjelder ikke endringer fra `angre`, som skal kunne gå bakover; merk derfor køelementene.

## MainActivity.kt

**8. Krav 14 og 16 – `App`: oppgavesiden ligger gjennomsiktig oppå siden under**
`OppgaveDetaljer` tegnes i samme `Box` uten bakgrunn. Begge sidene synes samtidig, trykk kan treffe siden under, og fra et rom finnes to «Tilbake».
Rett: gjør `aapenOppgave != null` til første gren i `when`, så bare én side vises. Flytt `filterPerson` fra `AgjoereSkjerm` opp til `App`, så valget huskes ved tilbake.

**9. Krav 13 – `App`: fanene virker ikke når en oppgave er åpen**
Fanetrykk nullstiller bare `aapentRomId`, så oppgaven blir liggende.
Rett: sett også `aapenOppgaveId = null` i alle tre `onClick`.

**10. Krav 15 – `AgjoereSkjerm`: krysser av for feil person**
`filterPerson ?: meg` sendes som `meg`. Eksempel: Anna velger «Bjørn» og krysser av. Riktig: Anna. Koden lagrer Bjørn.
Rett: send alltid `meg`.

**11. Krav 15 – `paamyld` i `App`: snackbaren forsvinner aldri**
Med `actionLabel` er standard varighet Indefinite. Den første blir stående, og neste «Angre» vises ikke før den er borte.
Rett: kall `snackbar.currentSnackbarData?.dismiss()` først, og bruk `duration = SnackbarDuration.Long`.

**12. Krav 13 – `App`: synker hvert 0,7 sekund for alltid**
Det skal synkes ved åpning og etter hver endring, ikke uten stans.
Rett: synk én gang ved start og én gang på `Dispatchers.IO` etter hvert kall til `gjort`, `angre`, `endreOppgave` og `nyOppgave`. Prøv igjen med lang pause (f.eks. 30 s) bare når `synk` ga false.

**13. Krav 8 – `MainActivity.onCreate`: alt mistes når telefonen roteres**
`Lager` og `MinneTjener` lages på nytt inne i `setContent`, så avkryssinger, nye oppgaver og køen forsvinner når aktiviteten gjenskapes.
Rett: lag dem én gang utenfor aktiviteten (ViewModel eller `companion object`). Bruk `rememberSaveable` for fane, åpent rom og åpen oppgave.

**14. Krav 14 – `Malar`: måleren følger ikke forfallet**
Den bruker bare `intervallDager`, ikke sesong eller ferie.
Eksempel: sistGjort 25.9.2026, intervall 10, måneder 5–9, i dag 29.12.2026, forfall 1.5.2027. Riktig: 123 av 218 dager igjen, ca. 56 % fylt. Koden viser tom.
Rett: fyll = dager(iDag → forfall) / dager(sistGjort → forfall), begrenset til 0–1 (nevner minst 1). Aldri gjort: tom når forfall er i dag, ellers full.

**15. Krav 16 – `OppgaveDetaljer`: «Aldri gjort» på oppgaver som er gjort**
Teksten ser bare på `innhold.gjort`. Eksempel: «Rydde boden» har sistGjort for 30 dager siden, men ingen Gjort, og vises som «Aldri gjort».
Rett: er `o.sistGjort` satt og ingen Gjort er like ny eller nyere, vis datoen fra `o.sistGjort` uten person. Ellers vis nyeste Gjort med person. «Aldri gjort» bare når begge mangler. Skriv datoen på norsk («29. november 2026»), ikke «2026-11-29».

**16. Krav 16 – `OppgaveDetaljer`: «Bjørn» får ikke plass under «Hvem»**
Fire knapper i én `Row` er bredere enn en vanlig telefon (360 dp), så den siste klemmes sammen og teksten blir uleselig.
Rett: bruk `FlowRow`, eller to rader med to knapper.

**17. Krav 13 – `NavigationBar`: plassholdere i stedet for ikoner**
Menyen viser «Rom» to ganger, «AA» og «GF» som ikoner.
Rett: tegn enkle ikoner (Canvas eller ImageVector) uten egen tekst, og behold etikettene.

## Tester

**18. Krav 20 – testene dekker ikke feilene over**
Rett: legg eksemplene i punkt 1, 2, 3, 5, 6 og 7 inn som tester i `ReglerTest.kt` og `LagerTest.kt`.

# Bestilling: husarbeid-app for to
Lag en Android-app i Kotlin og Compose (Material 3) for Anna og Bjørn, som deler husarbeidet. All tekst i appen er på norsk. Appen har eget, pent design i lyst og mørkt tema, uten rødt.

## Regler (Regler.kt)
1. `forfall`: null når oppgaven er pauset eller slettet. Er den aldri gjort: i dag. Ellers sistGjort + intervallDager.
2. Ferie: hver feriedag (fra og med `fra`, til og med `til`) som ligger etter sistGjort og til og med forfallsdagen, skyver forfallet én dag. Skyver det forfallet inn i flere feriedager, teller de også. Dager som ligger i to ferier samtidig, teller én gang.
3. Sesong: er `maaneder` ikke tom og forfallet havner i en måned som ikke er med, flyttes det til den første dagen i den neste måneden som er med. Er en sesongoppgave over tiden og dagens måned ikke er med, gjelder den første dagen i neste måned som er med etter i dag. Gjelder også oppgaver som aldri er gjort.
4. `dagerIgjen`: dager fra i dag til forfall, negativt når den er over tiden, null når forfall er null.
5. `statusTekst`: «På pause», «Aldri gjort» (når den aldri er gjort og bør gjøres i dag), «I dag», «I morgen», «Om N dager», «1 dag over», «N dager over».
6. `aaGjore`: oppgavene som har forfall i dag eller tidligere, mest over tiden først, så navn i norsk alfabetisk rekkefølge (æ, ø, å sist). Med `bare` = en person: de som er hennes/hans, BEGGE, og ANNENHVER når det er personens tur.
7. `perDag`: én Dag for hver dag i måneden (28–31), med antall hver har gjort. `samlet`: det samme, men løpende sum fra den første i måneden.

## Lager (Lager.kt)
8. Alle endringer vises med en gang på telefonen og legges i kø. `synk()` sender køen i rekkefølge, henter så alt fra tjeneren og viser det. Den gir true når alt gikk bra. Er nettet borte: false, ingen unntak, og ingenting mistes. En endring sendes bare én gang når den er kommet fram.
9. To telefoner som endrer ulike felt på samme oppgave, skal aldri overskrive hverandre: send bare feltene som er endret.
10. `gjort`: lagrer en Gjort med unik id, setter sistGjort til den nyeste datoen (en eldre dato skal aldri flytte sistGjort bakover), og bytter tur til den andre når oppgaven går på omgang.
11. `angre`: fjerner den og setter sistGjort og tur tilbake til det som var før, også når den alt er sendt. Finnes det en nyere Gjort på samme oppgave, skal sistGjort være datoen på den nyeste som er igjen. Angre på en id som ikke finnes, gjør ingenting.
12. `antallIKo`: antall endringer som ikke er sendt.

## Skjermer (App i MainActivity.kt; del gjerne i flere filer)
13. Nederst en meny med fanene «Rom», «Å gjøre» og «Grafer». Appen synker når den åpnes og etter hver endring. Synk går aldri på hovedtråden.
14. Rom: alle rommene med navn og hvor mange oppgaver som bør gjøres. Trykk på et rom åpner oppgavene der, med navn, statustekst og en tegnet måler som krymper mot forfall. Tilbake-knapp (contentDescription «Tilbake») og telefonens tilbake virker.
15. Hver oppgaverad har en knapp med contentDescription «Gjort: <oppgavens navn>». Trykk krysser av i dag for `meg`, og viser en snackbar med «Angre».
16. Trykk på oppgavenavnet åpner oppgaven: endre navn, intervall, innsats, hvem og pause. Endringer lagres av seg selv. Vis når den sist ble gjort og av hvem.
17. En knapp med contentDescription «Ny oppgave» i rommet åpner et skjema med feltet «Navn» og knappen «Lagre».
18. Å gjøre: listen fra `aaGjore`, med valgene «Alle», «Anna» og «Bjørn».
19. Grafer: tegnet med Canvas for valgt måned, med knappene «Forrige måned» og «Neste måned» (contentDescription) og månedens navn og år, for eksempel «desember 2026». Én graf per dag og én «Samlet i måneden». I begge er Anna nederst og Bjørn stablet oppå, så toppen viser summen. Vis hvor mange hver har gjort i måneden, som «Anna 12» og «Bjørn 9».
20. Skriv egne tester i app/src/test/java/no/sparhell/prove/ for reglene og lageret.
