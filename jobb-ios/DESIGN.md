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
- Live-aktiviteten på klokka (Tor 7.12.2026, skisse A): egen visning i stedet for Dynamic Islands ikon + nedtelling. Samme oppsett hele dagen, innholdet følger oppgaven: tittel og klokkeslett øverst, lok/vogner/sted under, «om 25:17» eller «Pågår · ferdig 14:10» nederst. Neste oppgave regnes ut fra klokka, ikke bare fra da Jobb sist var åpen.

- **Mens Tor kjører et tog** (Tor 7.12.2026, valgt fra skisse): klokka viser bare én linje, «5732 – Jessheim +5» – tognummer og siste stasjon til venstre, avviket stort til høyre (rødt når forsinket, grønt for 0 og minus). Står toget på en stasjon: avgangstiden grå rett etter stasjonen, avviket er det toget hadde ved ankomst. Ingen strekning, lok eller ankomst/avgang-linjer – de er uleselige på klokka. Lange stasjonsnavn krymper teksten litt. Starter av seg selv for «Kjør»-oppgaver (`Kjoring.swift`), TOPAS hvert minutt, posisjon i bakgrunnen holder appen våken.

## Tog og Dagsverk (Tor 7.12.2026)
- **Koder på et sted** (f.eks. Alnabru → Utstyrscontainer gruppe 5) vises som én kompakt rad per kode i oppgavelista: nøkkel-ikon, sted og navn på koden, koden stort til høyre, trykk = endre. Ingen grå boks med svarte fliser.
- **«Varsle før toget kommer hit …»** (Tor 7.12.2026, uten alarmer – Tor vil ikke ha alarmer i Jobb): valg 20/30/45/60 min. Varselet legges inn i iOS på forhånd og flyttes etter TOPAS' beregning, aldri senere enn tidligste tid sett. Følger i opptil 18 t (natta før på utestasjon). Avgang og «før toget kommer» kan stå på samtidig, også på flere stasjoner; live-aktiviteten viser den stasjonen toget kommer til først. Varsel også når toget er på stasjonen, og ett varsel hvis TOPAS ikke svarer på 15 min.
- **«Varsle når toget går herfra»:** trykk på en stasjon toget ikke har gått fra ennå → systemets valgark. Mens det står på, vises 🔔 på raden. Bare telefonen (posisjon i bakgrunnen holder appen våken, TOPAS sjekkes hvert minutt), ingen server. Mens det står på, viser live-aktiviteten toget (Tor 7.12.2026, valgt fra skisse): «Følger 5732 · til <neste stasjon>», status (Står på / Gått fra / Ved), tid, avvik og en linje fra togets første stasjon til neste stoppestasjon etter den valgte. Varsel når toget går; går tilbake til dagsverket når toget er ved neste stasjon, eller etter 3 timer.
- «Nye togdata lagt inn» vises bare der Tor tar over på togets første stasjon.
- **Lokparkering mens han kjører** (Tor 7.12.2026): under en «Kjør»-oppgave leses lokparkering hvert 2. minutt, og det kommer et varsel hver gang sporet eller planen for loket endrer seg. At han selv parkerer det (planlagt → står der) gir ikke varsel. Ingen knapp – det går av seg selv sammen med klokkevisningen.
- Er toget framme i TOPAS, sier forklaringen under lista at det ikke er noe varsel å slå på; ellers «trykk på en stasjon for varsel».
