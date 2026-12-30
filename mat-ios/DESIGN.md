# Design – Mat (Tors matlogg, iPhone)

> Les først `design/IOS-DESIGNREGLER.md`. Denne fila har beslutninger bare for denne appen. Elisabeths Mat (`mat-android/`) er en egen app med hennes design.

## GJELDER NÅ
- **Innlogging (29.12.2026, godkjent skisse):** «Bruk passkey» øverst, «Eller med passord og kode» under, så e-post og passord. Har kontoen tofaktor: «Skriv koden». Delene er felles (`felles/Sources/Felles/Innloggingsdeler.swift`).
- **Bestilt og godkjent av Tor 22.12.2026** («Bygg skissene og gjør klar for publish»): kalorier og makroer, mål for næring (protein, fiber, sukker og andre), norske varer og strekkoder, aldri amerikanske verdier.
- **Farger** (`Tema.swift`): safrangul `#FFD23F` = det Tor gjør og har spist, lilla `#B5A8FF` = Claude gjetter. Mørk bakgrunn `#0B0B0D`. Aldri rødt.
- **I dag** (skjerm 1): kalorier stort på én linje, fem næringer med strek (streken fylles bare når næringen har et mål), fire likestilte valg (Bilde, Skriv, Skann, Som før), «Pleier du å spise», dagens måltider. Tannhjul øverst i søylen, + nederst (åpner Skriv).
- **Vis det som er spist, aldri det som gjenstår**, og aldri noe negativt når et tall går over målet.
- **Lagret med en gang:** måltidet ligger i lista før Claude har svart. Uten nett venter det og tolkes senere. Angre i boblen.
- **Bilde** (skjerm 2): åpner måltidet med − og + på hver vare og ett spørsmål om det som ikke synes (smør, saus, ost), fordi bildeanslag blir for lave.
- **Skann** (skjerm 3): leses på telefonen. Ukjent vare: bilde av næringstabellen, og så husker appen den.
- **Mål** (skjerm 4): − og +, brikker for næringene uten mål. Startet med protein, fiber og sukker.
- **Uka** (første skisse, skjerm 4): sju dager, treningsdager fra Løft i gult, protein på treningsdager, vekta fra Helse.
- **Samme måltidsside** (`MaltidSide`) for nytt, gjettet og gammelt.

## Avvik fra skissen
- Uka har i tillegg en liste over dagene, så en glemt middag kan legges inn og rettes. En dag har samme tall, valg og liste som I dag.
- Et måltid har også «Legg til», «Slett», tittel og klokkeslett. En vare kan åpnes for mengde i gram, all næring og kilden.
- Skissen viste ikke målet for kalorier. Er det satt, står det i grått til høyre for tallet.
