# Bestilling: husarbeid-app for to
Lag en iPhone-app i SwiftUI for Anna og Bjørn, som deler husarbeidet. All tekst i appen er på norsk. Den skal føles som en av Apples egne apper: bruk systemets TabView, NavigationStack, List, Form, toolbar og systemfarger. Lyst og mørkt tema, uten rødt. Mappa og modulen heter Abo, det er bare et navn.

## Regler (Regler.swift)
1. `forfall`: null når oppgaven er pauset eller slettet. Er den aldri gjort: i dag. Ellers sistGjort + intervallDager (`Dag.pluss`).
2. Ferie: hver feriedag (fra og med `fra`, til og med `til`) som ligger etter sistGjort og til og med forfallsdagen, skyver forfallet én dag. Skyver det forfallet inn i flere feriedager, teller de også. Dager som ligger i to ferier samtidig, teller én gang.
3. Sesong: er `maaneder` ikke tom og forfallet havner i en måned som ikke er med, flyttes det til den første dagen i den neste måneden som er med. Er en sesongoppgave over tiden og dagens måned ikke er med, gjelder den første dagen i neste måned som er med etter i dag. Gjelder også oppgaver som aldri er gjort.
4. `dagerIgjen`: dager fra i dag til forfall, negativt når den er over tiden, null når forfall er null.
5. `statusTekst`: «På pause», «Aldri gjort» (når den aldri er gjort og bør gjøres i dag), «I dag», «I morgen», «Om N dager», «1 dag over», «N dager over».
6. `aaGjore`: oppgavene som har forfall i dag eller tidligere, mest over tiden først, så navn i norsk alfabetisk rekkefølge (æ, ø, å sist). Med `bare` = en person: de som er hennes/hans, de som er `begge`, og `annenhver` når det er personens tur.
7. `perDag`: én DagSum for hver dag i måneden (28–31), med antall hver har gjort. `samlet`: det samme, men løpende sum fra den første i måneden.

## Lager (Lager.swift)
8. Alle endringer vises med en gang på telefonen og legges i kø. `synk()` sender køen i rekkefølge, henter så alt fra tjeneren og viser det. Den gir true når alt gikk bra. Er nettet borte: false, og ingenting mistes. En endring sendes bare én gang når den er kommet fram, også når `synk()` kalles to ganger samtidig. Endrer noen noe mens `synk()` pågår, skal det ikke forsvinne.
9. To telefoner som endrer ulike felt på samme oppgave, skal aldri overskrive hverandre: send bare feltene som er endret.
10. `gjort`: lagrer en Gjort med unik id, setter sistGjort til den nyeste datoen (en eldre dato skal aldri flytte sistGjort bakover), og bytter tur til den andre når oppgaven går på omgang.
11. `angre`: fjerner den og setter sistGjort og tur tilbake til det som var før, også når den alt er sendt. Finnes det en nyere Gjort på samme oppgave, skal sistGjort være datoen på den nyeste som er igjen. Angre på en id som ikke finnes, gjør ingenting.
12. `antallIKo`: antall endringer som ikke er sendt.

## Skjermer (Forside i Forside.swift; del gjerne i flere filer)
13. En TabView med fanene «Rom», «Å gjøre» og «Grafer». Appen synker når den åpnes og etter hver endring.
14. Rom: alle rommene med navn og hvor mange oppgaver som bør gjøres. Trykk på et rom åpner oppgavene der, med navn, statustekst og en tegnet måler som krymper mot forfall. Systemets tilbakeknapp brukes.
15. Hver oppgaverad har en synlig knapp med tilgjengelighetsnavnet «Gjort: <oppgavens navn>». Trykk krysser av i dag for `meg`, og viser en boble nederst med knappen «Angre».
16. Trykk på oppgavenavnet åpner oppgaven: endre navn, intervall, innsats, hvem og pause. Endringer lagres av seg selv. Vis når den sist ble gjort og av hvem.
17. En knapp med tilgjengelighetsnavnet «Ny oppgave» i verktøylinja i rommet åpner et skjema med feltet «Navn» og knappene «Lagre» og «Avbryt».
18. Å gjøre: listen fra `aaGjore`, med valgene «Alle», «Anna» og «Bjørn».
19. Grafer for valgt måned (Swift Charts eller tegnet selv), med knappene «Forrige måned» og «Neste måned» (tilgjengelighetsnavn) og månedens navn og år, for eksempel «desember 2026». Én graf per dag og én «Samlet i måneden». I begge er Anna nederst og Bjørn stablet oppå, så toppen viser summen. Vis hvor mange hver har gjort i måneden, som «Anna 14» og «Bjørn 9».
20. Skriv egne tester i AboTester/ for reglene og lageret.
