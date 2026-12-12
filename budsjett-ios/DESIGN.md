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
