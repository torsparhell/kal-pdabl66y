# Design – Jobb

> Les først `design/IOS-DESIGNREGLER.md` (felles for alle iOS-appene) og designreglene i `CLAUDE.md`. Denne fila har beslutninger bare for denne appen. Endre ikke noe som står her uten at Tor har bedt om det. Før endringer i `design/ENDRINGSLOGG.md`.

**Farge:** oransje.

## Vedtatt (Tor 30.11.2026)
- **Fanene skal være systemets `TabView` med `.sidebarAdaptable`.** Søylen til høyre på Duo kommer fra systemet. Lag aldri egen fanelinje eller meny. Designsjekken stopper bygget hvis `TabView` forsvinner.
- Ytre skjerm: «I dag», TOPAS, FIDO, Lok + søk. De andre sidene i meny/sidepanel.
- Indre skjerm: alle sidene i sidepanelet.
- «I dag» viser neste dagsverk, avvik og hvem som er på jobb.
- **Forsiden er Dagsverk** (Tor 1.12.2026): den dekker det han trenger, men skal være ryddig. Den er tegnet i `Scripts/topas-skall.js`. Stil: systemfarger, oppgavene i én gruppert liste med tynne skillelinjer (som Påminnelser), pågående oppgave med farget kant til venstre, skjema i lista med oransje markering når det haster, runde knapper. Ikke gå tilbake til separate kort per rad eller stiplede rammer.

## Widgeter og live-aktivitet (Tor 7.12.2026, valgt fra skisser A, B, D og E)
- «Neste tog» står uendret. Nye ved siden av: **Oppmøte** (liten, låseskjerm, linje), **Brief før jobb** (middels) og **live-aktivitet** under vakta.
- Før vakta: oppmøtet stort, sted · dv, og første gjøremål (med lok og plass når brief har funnet dem). Under vakta: det som pågår og det neste.
- Trykk åpner Dagsverk på riktig dag (`jobb://dagsverk?dato=`).
- Live-aktiviteten går fra 1 t før oppmøte til økta er slutt, kan slås av i Innstillinger. Uten server oppdateres den bare når Jobb er åpen; framdriftslinja går av seg selv.
- Sirkulærer er ikke med i Brief: appen vet ikke hvor mange som er ulest.
- Apple Watch: Smart Stack-widget (Oppmøte) i egen klokke-app som får data fra telefonen.
