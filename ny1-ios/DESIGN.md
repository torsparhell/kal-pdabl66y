# Design – Lokal KI (iPhone og Mac)

> Les først `design/IOS-DESIGNREGLER.md` og designreglene i `CLAUDE.md`. Denne fila har beslutninger bare for denne appen.

## GJELDER NÅ
- **Farge:** grønn, `#0F6E56` (lys) og `#1D9E75` (mørk). Oransje for det som ikke virker. Aldri rødt.
- **Start:** «Lokal KI» med antall svar i dag til høyre, linja om modellen, tre likestilte ferdige jobber, «Vis 3 andre» og «Lag egen», og skrivefeltet nederst.
- **Søylen på start:** søk, tidligere samtaler, modeller. Nederst uthevet: «Snakk sammen».
- **Samtale:** svaret i full bredde, spørsmålet i grønn boble til høyre. Under svaret: «Prøv <modell>», «Les opp», «Kopier», «Ny gren». Stopp øverst i søylen mens den svarer. To svar står side om side på den indre skjermen og på Mac.
- **Uten modell:** én modell foreslås med én knapp. Teksten venter og sendes av seg selv.
- **Venting er en grønn ring** som fylles, aldri en grå spinner. Lite glimt og et kort dunk når svaret er klart.
- **Modeller:** skjermkortlinja øverst, så modellene med forklaringen om plass, så siste hendelse. Knappen sier hvem som må ut («Bytt med Gemma»). Tvangslukking av programmer finnes ikke her.
- **Kontakt:** linja øverst sier hva som er galt: uten nett, Tailscale av eller PC-en svarer ikke. «Vekk PC-en» vises bare i det siste tilfellet.
- **Innstillinger** bak tannhjulet på siden Modeller.
- **Mac:** samme sider, ingen venstremeny. Modellene i et felt til høyre som kan skjules.
- **Skrivefeltet** ligger nederst med systemets `safeAreaBar`, som i Meldinger. Det er innholdet på siden, ikke en egen knapperad.

## Historikk
- 26.12.2026: Første versjon (0.1.0) etter skisse v2, med Tors tillegg om vekking.
