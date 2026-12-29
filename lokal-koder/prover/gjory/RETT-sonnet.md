# Oppgaven: rett feilene i en app som finnes
En kontrollør har lest appen og funnet feilene under. Rett alle, én om gangen, de første først. For hver regel: skriv en test med eksemplet, og rett så koden. Egne tester som bekrefter feilen, skal rettes, men behold navnet på dem. Ikke endre noe annet. Bestillingen appen er laget etter, står nederst.

# Funn (lest kode, ikke bygget eller kjørt)

Filer: `src/main/java/no/sparhell/prove/`.

1. **Krav 2 – `Regler.kt`, `ferieforskjoyv`.** Forfallet skyves bare når selve forfallsdagen er feriedag. Feriedager mellom sistGjort og forfall telles ikke.
   Eksempel: sist 4.3.2026, intervall 7, ferie 6.–7.3. Riktig: 13.3 (koden: 11.3).
   Gjør: gå gjennom de unike, sorterte feriedagene etter sistGjort, og for hver `d <= f`: `f = f.plusDays(1)`. Er oppgaven aldri gjort, tas bare dager fra og med i dag med (ikke gamle ferier).
   Testen `regel2OverlapTellerEnGang` er feil: riktig svar er 14.3, ikke 13.3.

2. **Krav 3 – `Regler.kt`, `sesong`.** En forfalt oppgave blir stående forfalt utenfor sesong når forfallsmåneden er med, fordi funksjonen returnerer for tidlig.
   Eksempel: måneder 5–9, sist 20.9.2026, intervall 10, i dag 29.12.2026. Riktig: 1.5.2027 (koden: 30.9.2026, «90 dager over»).
   Gjør: sjekk `f < iDag && iDag.monthValue !in maaneder` før `maaneder.contains(f.monthValue)`.

3. **Krav 11 – `Lager.kt`, `angre`.** Finnes det andre Gjort, også bare eldre, settes sistGjort og tur fra dem i stedet for til verdiene fra før.
   Eksempel: sist 1.3, en gammel Gjort 20.2, ny `gjort` 10.3, så angre. Riktig: 1.3 og samme tur som før (koden: 20.2).
   Angres dessuten den eldste av to først, kommer den angrede datoen tilbake: sist 1.3, A 2.3, B 9.3, angre A, angre B. Riktig: 1.3 (koden: 2.3).
   Gjør: finnes ingen Gjort laget etter den som angres, gjenopprett `foer` (sistGjort og tur). Ellers sistGjort = nyeste av de gjenværende og `foer`-datoen. Når en eldre angres, skal neste Gjort arve dens `foer`. Mangler `foer`, ikke sett sistGjort til null når det finnes andre Gjort.

4. **Krav 10 – `Lager.kt`, `gjort`/`synk`.** En frakoblet telefon kan flytte sistGjort bakover.
   Eksempel: B krysser av 8.3 uten nett, A krysser av 9.3 og synker, så synker B. Riktig: 9.3 (koden: 8.3).
   Gjør: ved sending av en endring som kommer fra `gjort` (ikke fra `angre`), hent først, og utelat sistGjort og tur hvis tjeneren har en nyere dato. `Modell.kt` er låst.

5. **Krav 8 (henger) – `Lager.kt`, `synk`.** `@Synchronized` holder låsen under `send` og `hent`. Med tregt nett venter `gjort`, `endreOppgave` osv. på hovedtråden, og appen fryser.
   Gjør: hold låsen bare rundt kø og `_innhold`, ikke rundt nettkallene. Hindre med egen lås at to `synk` går samtidig, og legg usendte endringer oppå det hentede.

6. **Krav 8 – `MainActivity.onCreate`.** `Lager` og tjeneren lages på nytt ved rotasjon eller bytte av tema, så alle endringer og køen forsvinner.
   Gjør: lag dem én gang utenfor aktiviteten (for eksempel i et `object`).

7. **Krav 15 – `MainActivity.onCreate`.** `LocalDate.now()` leses bare når skjermen lages. Står appen åpen i bakgrunnen over midnatt, krysses det av på gårsdagen.
   Gjør: hold dagens dato som state og oppdater den i `onResume` og ved midnatt.

8. **Krav 16 – `App`, `OppgaveDetaljer`.** Oppgavesiden tegnes oppå listen uten bakgrunn. Tekst og knapper ligger oppå hverandre, og trykk går gjennom.
   Gjør: pakk den i `Surface(Modifier.fillMaxSize())`.

9. **Krav 13 – `App`, `NavigationBar`.** Fanene nullstiller ikke `aapenOppgaveId`, så oppgavesiden blir liggende og fanene virker døde.
   Gjør: sett `aapenOppgaveId = null` i alle tre `onClick`.

10. **Krav 15 – `App`, `paamyld`.** Snackbar med handling blir stående for alltid, og neste melding (med sin «Angre») venter bak den.
    Gjør: `snackbar.currentSnackbarData?.dismiss()` før ny, og `duration = SnackbarDuration.Long`.

11. **Krav 15 – `AgjoereSkjerm`.** `OppgaveRad` får `filterPerson ?: meg`. Med filteret «Bjørn» på Annas telefon føres avkryssingen på Bjørn.
    Gjør: send `meg`.

12. **Krav 14 – `Malar`.** Måleren regnes av intervallet, ikke av forfallet, og er feil ved sesong og ferie.
    Eksempel: sist 20.9, forfall 1.5.2027, i dag 29.12. Riktig: ca. 55 % igjen (koden: tom).
    Gjør: andel igjen = dager fra i dag til forfall / dager fra sistGjort til forfall, begrenset til 0–1. Aldri gjort: tom hvis forfall er i dag, ellers full.

13. **Krav 16 – `OppgaveDetaljer`, `sistTekst`.** Viser «Aldri gjort» når oppgaven har sistGjort, men ingen Gjort (for eksempel «Klippe plenen» i eksempeldataene).
    Gjør: vis da «Sist gjort <sistGjort>» uten navn.

14. **Krav 16 – `OppgaveDetaljer`, «Hvem».** Fire knapper i en `Row` får etter beregning ikke plass på en 360 dp bred telefon, så «Bjørn» klemmes sammen.
    Gjør: bruk `FlowRow`.

15. **Design – `NavigationBar`.** Ikonene er plassholdertekst («Rom», «AA», «GF»).
    Gjør: bruk ordentlige ikoner.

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
