# Design – Hjem

> Les først `design/IOS-DESIGNREGLER.md` (felles for alle iOS-appene) og designreglene i `CLAUDE.md`. Denne fila har beslutninger bare for denne appen. Endre ikke noe som står her uten at Tor har bedt om det. Før endringer i `design/ENDRINGSLOGG.md`.

**Farge:** systemets blå.

## Vedtatt (Tor 30.11.2026)
- **Hjem er iPad-først.** Den henger på veggen og skal gi oversikt med et blikk, på avstand. iPhone og Duo er sekundært.
- Det viktigste på veggen: **været**, **hva vi må huske i dag** og **kalenderen**. Deretter beskjeder og handleliste.
- Store, rolige fliser som leses fra noen meter unna. Ingen små knapper man må lete etter.
- På Duo: to kolonner med skillet ved bretten; «Ny beskjed» uthevet nederst i søylen.

## Veggvisning følger innstillingen (Tor 12.12.2026, valg A)
- Veggvisningen (store fliser) vises **bare når «Visning: Veggskjerm»** er valgt i Innstillinger – ikke etter skjermbredden. Ellers vanlig liste, også på innsiden av iPhone Duo og på en iPad som står på «Vanlig».
- På iPad er standarden «Veggskjerm» så lenge ingenting er valgt, så veggskjermen ikke bytter visning av seg selv.
- Android gjør det samme: klokka på brede skjermer vises bare med Veggskjerm/E-ink. Nettsiden og Mac-appen hadde ikke breddestyrt veggvisning.

## «Ny beskjed» kan rulles (Tor 12.12.2026, designvalg punkt 19)
- Arket «Ny beskjed» kan rulles: «Til», «Tekst», så rull ned til tegneflata – også på den lave ytre skjermen med tastaturet ute. Gjelder iPhone og Android; nettsiden kunne rulles fra før.

## FORSLAG: Sparing, Julegaver, Huset og Gjøremål også på iPhone (grenen forslag/hjem-iphone-paritet, 20.12.2026 – ikke vedtatt)
Kode uten skisse etter Tors ønske 20.12.2026; Tor velger om det slås sammen.
- Vanlig visning (ikke veggskjerm): ny seksjon nederst i lista med fire rader: Gjøremål (antall), Sparing, Julegaver og Huset. Hver åpner den samme siden som på Mac – koden er delt (hjem-ios/Hjem/Seksjoner.swift og HjemData.swift, flyttet fra hjem-mac).
- Veggvisningen er ikke endret. iPad på veggen får de nye sidene bare i vanlig visning.
- Kjent svakhet arvet fra Mac: sparemål endres med dobbelttrykk/langt trykk, ingen synlig Endre-knapp (står i designgjennomgangen).
