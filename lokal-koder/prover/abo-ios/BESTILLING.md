# Bestilling: abonnementene mine
En iPhone-app i SwiftUI som viser hva Tor betaler for fast. All tekst er på norsk. Lyst og mørkt tema, uten rødt.

## Regler (Regler.swift)
1. `nesteTrekk`: første trekk på eller etter i dag. Det første trekket er startdagen, og så går det `hverMaaned` måneder mellom hvert. Har måneden ikke startdagen, trekkes det den siste dagen i måneden, men neste gang gjelder startdagen igjen. Er abonnementet stoppet, trekkes ingenting på stoppdatoen eller senere, og svaret er nil når det ikke er flere trekk.
2. `minAndel`: prisen delt på `delesMed`. Går den ikke opp i hele øre, rundes min andel opp.
3. `iMaaned`: alle trekk i måneden med min andel, sortert på dato og så navn i norsk alfabetisk rekkefølge (æ, ø, å sist).
4. `perAar`: min andel × 12 / `hverMaaned`, avrundet til nærmeste øre. Halve øre rundes opp.
5. `beloep`: «99 kr» når det er hele kroner, ellers «99,50 kr». Vanlig mellomrom mellom tusener: «1 234,50 kr».

## Lagring (Lagring.swift)
6. `skriv` og `les` gjør lista om til tekst og tilbake uten at noe går tapt, også når navnet har semikolon, linjeskift eller anførselstegn.
7. `les` skal også lese den gamle utgaven av appen: én linje per abonnement, `id;navn;pris i kroner;startdato`, for eksempel `a1;Strøm;1299,50;2026-01-31`. Gamle abonnementer trekkes hver måned og deles ikke. Linjer som ikke kan leses, hoppes over, og appen krasjer aldri.

## Skjermer (Forside i Forside.swift)
8. Øverst står summen for denne måneden, som «Denne måneden: 1 398,50 kr». Under står en rad per abonnement som ikke er stoppet, med navn, min andel og «Trekkes 31. januar», det første først.
9. Uten abonnementer står det «Ingen abonnementer ennå» og hva man kan gjøre.
10. Knappen «Nytt abonnement» åpner et skjema med feltene «Navn» og «Pris» og knappen «Lagre abonnementet». Prisen kan skrives med komma. Startdagen er i dag.
11. Hver rad har en synlig knapp med tilgjengelighetsnavnet «Stopp <navn>». Den stopper abonnementet fra i dag, og viser knappen «Angre» i en boble nederst.
12. Hver endring sendes til `lagre` med en gang, som tekst fra `skriv`.

## Eksempler
- Regel 1: Start 31. januar 2027, hver måned. Fra 1. februar er neste trekk 28. februar, og fra 1. mars er det 31. mars.
- Regel 1: Start 15. januar 2027, hver 3. måned, stoppet 15. juli 2027. Fra 16. april er svaret nil, for trekket 15. juli blir ikke gjort.
- Regel 2: 100,00 kr delt på 3 er 33,34 kr for meg.
- Regel 4: Min andel er 33,34 kr og det trekkes hver 5. måned: 80,02 kr i året.
