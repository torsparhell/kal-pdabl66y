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

## FORSLAG: Rapporter (grenen forslag/budsjett-rapporter, 20.12.2026 – ikke vedtatt)
Kode uten skisse etter Tors ønske 20.12.2026; Tor velger om det slås sammen.
- Plan: ny seksjon «Rapporter» rett under grafen «Over tid», med to rader: «Inntekt mot utgift» og «Alder på pengene  N dager».
- Inntekt mot utgift: grønne (inntekt) og blå (utgift) søyler side om side per måned i 18 måneder, «Til overs i snitt per måned», og lista «Måned for måned» med det som ble til overs (oransje når minus, aldri rødt).
- Alder på pengene: stort tall «N dager nå», linjegraf per måned og en stiplet linje ved 30 dager.
- Mac: knappene «Inntekt mot utgift» og «Alder på pengene» i verktøylinja i Plan åpner de samme sidene som ark. Samme fil (Rapporter.swift) på begge.
- Forbruk per kategori over tid fantes fra før («Over tid» → Utgifter) og er ikke endret.
- Ved sammenslåing: legg ut budsjett-funksjonen på nytt (ny handling pengealder_historikk). Ingen databaseendring.
