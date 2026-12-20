# Design – Budsjett

> Les først `design/IOS-DESIGNREGLER.md` (felles for alle iOS-appene) og designreglene i `CLAUDE.md`. Denne fila har beslutninger bare for denne appen. Endre ikke noe som står her uten at Tor har bedt om det. Før endringer i `design/ENDRINGSLOGG.md`.

**Farge:** systemets blå, grønn for «klar til fordeling».

## Vedtatt (Tor 30.11.2026: «Nydelig»)
- Regnearket med fire kolonner beholdes (viser flest kategorier på den lave skjermen).
- Måneden som tittel med meny (`toolbarTitleMenu`); ingen piler i en egen linje.
- «Klar til fordeling» som grønn linje under tittelen, ikke helgrønt felt.
- Kolonnetitlene er første rad i lista, ikke egen `safeAreaInset`-linje.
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

## FORSLAG: Planlagte og gjentakende transaksjoner (grenen forslag/budsjett-planlagte, 20.12.2026 – ikke vedtatt)
Kode uten skisse etter Tors ønske 20.12.2026; Tor velger om det slås sammen.
- Innstillinger → «Planlagte transaksjoner  N» under Regler for kategorier. Lista sortert etter neste dato, med beløp, kategori og «5. jan · Hver måned».
- «Ny planlagt» nederst i søylen. Arket: samme felt som en vanlig transaksjon pluss «Neste gang» og «Gjentas» (én gang, hver uke, annenhver uke, hver måned, hvert kvartal, hvert år). Ny: Avbryt/Legg til. Eksisterende autolagres. Slett gir angreboble.
- Lista ligger på serveren (budsjett.planlagte). Når iPhone eller Mac åpnes, fører serveren det som har forfalt (med lås, aldri dobbelt) og flytter neste dato frem.
- Mac: Innstillinger (⌘,) → fanen «Planlagte»: tabell (Neste, Mottaker, Kategori, Gjentas, Beløp) og en linje nederst for ny planlagt, ⌫ sletter.
- Ved sammenslåing: kjør budsjett-ios/supabase/2026-12-20-planlagte.sql og legg ut budsjett-funksjonen på nytt.
