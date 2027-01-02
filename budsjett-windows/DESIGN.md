# Design: Budsjett for Windows

## GJELDER NÅ (26.12.2026)

Tor godkjente skissen 26.12.2026. Appen skal kunne det samme som på Mac, se ut som Brev for Windows i Magasin, og **fryses
etter lansering**: ikke endre noe her uten at Tor ber om det.

**Vinduet**
- Mørkeblå topp (#042C53), mørk flate under, Brevs blå på hovedknappene uansett Windows-aksent. Georgia i titler og grupper.
- Ingen venstremeny. Tittelen er menyen til alle sidene og kontoene, med tellere, nettoformue og pengealder.
- Det som åpnes, fyller vinduet, med «← navnet på siden under» øverst til venstre. Esc og musas tilbakeknapp gjør det samme.
  Lista står på samme sted når han kommer tilbake. Sist valgte side huskes.
- Knappene i toppen: tannhjul, Hent, «Se etter ny versjon», Til gjennomgang N, + Ny transaksjon, mikrofon. I et smalt vindu brytes de til ny linje.

**Budsjett**
- Linje to: måned med ‹ ›, og til høyre Framover og Fordel automatisk. Linje tre: beløpet stort og grønt, «Klar til fordeling»
  og «Lønna har kommet · pengealder 31 dager». Raden åpner inntektene.
- «N uten kategori», «Til gode for felles» og «Felles skylder Buffer» er knapper, og vises bare når de gjelder.
- Tabellen fyller bredden. Kolonnetitlene står fast. Tallene står rett under hverandre, også inni feltene og de fargede
  merkene. Beløp brytes aldri.
- Fordelt skrives rett i tabellen: Enter, Tab eller pil ned lagrer og går til neste, Esc angrer det som er skrevet, «+500»
  legger til. Kan beløpet ikke leses, står det gamle, og banneret sier hvorfor.
- Hele raden åpner kategorien. Høyreklikk gir hurtigvalgene. Tynn strek under navnet viser hvor langt målet er nådd.

**Kategorien**
- Fyller vinduet (på Mac står den til høyre). «Fordel 1 000 kr» er det som **mangler**, og legges til i Fordelt. Pila har andre beløp.
- Flytt penger og Mål åpnes som felt på siden, ikke som bokser.
- Beløpene står ytterst. Knappen for å flytte et kjøp står rett innenfor.

**Farger på tall og feil:** aldri rødt. Oransje når noe er brukt for mye eller må gjøres, gult når målet ikke er nådd, grønt når
det er nok, grått for null.

**Ord:** aldri «…», ingen tekst kuttes. Teksten skal aldri antyde at appen flytter ekte penger.

**Tallene på PC-en (2.1.2027, «Slipp inn Windows» fra iPhone)**
- Låst: blå topp med «Budsjett», lås-ikon, «Venter på iPhone», stor tosifret kode, «Åpne Budsjett på iPhone» og «Bruk reservekoden». Ingen tall bak.
- Koden kommer av seg selv når vinduet er framme. Utløpt (2 min), avvist eller låst mens appen er åpen: «Vis ny kode».
- Godkjenningen huskes kryptert for Windows-brukeren til budsjettet låses på PC-en. Ingen Windows Hello, PIN eller QR.
- Første gang: «Adresse til PC-en» og «Koble til».
- Innstillinger har «Sikkerhet»: adresse, «Hentet», «Lås etter», «Lås nå».
- «Hentet i dag kl. 14:10» i toppen, oransje over 6 timer, aldri rødt.
- Ingen tall på disken.

**Ny versjon (2.1.2027):** legges inn stille ved neste åpning, før vinduet vises. «Se etter ny versjon» står også i toppen på låst- og innloggingsskjermen.

**Skjemaer:** «Avbryt» forkaster. Tilbake og Esc på et nytt skjema beholder det som kladd til neste gang. Endringer lagres når siden lukkes.

**Stemme:** gjøres med en gang, med «Hørte «…» · Angre» i bobla nederst. Passer flere kategorier, vises de som knapper, og
ingenting er gjort før han velger. Forstås det ikke, står det at ingenting er endret.

**Grafene i Plan:** tegnes i appen, uten nett. Akse med runde tall, verdier ved peking og med piltastene, og «Vis tallene» under.
Farger (prøvd for fargeblinde mot den mørke flaten): #3987E5, #D95926, #199E70, #9085E9, #C98500. Øvrige er grå. Inntekt er
grønn og utgift lilla. Én person eller kategori beholder fargen når en annen skjules.

## Historikk

- 26.12.2026: Første utgave, etter Tors godkjente skisse.
- 26.12.2026: Forklaring på beløpene i Framover, og boks med månedene når en kategori har egne beløp (se `budsjett-ios/DESIGN.md`).

## Koden ved innlogging (tofaktor, Tor 29.12.2026, godkjent)
Etter riktig e-post og passord, når kontoen har kode-app: «Skriv koden», «Fra Proton Authenticator», ett felt og «Tilbake», i det samme skjemaet. Sender av seg selv ved siste siffer. Feil kode: «Feil kode. Prøv igjen.» under feltet, og feltet tømmes. Tallene og endringene som venter røres ikke før koden er godtatt. Oppførselen er felles: `Kodefelt` i `windows-felles/Felles.App`. QR-koden settes opp i Gjøreliste på iPhone eller Mac.

- 30.12.2026 (Tor): «Se etter ny versjon» står på knapperaden i toppen, sammen med de andre knappene, aldri i Innstillinger. Lys ramme og tekst; fylt lys med mørk tekst når en ny versjon er klar, så den aldri går i ett med toppen.

## 2.1.2027: tallene på PC-en

Først prøvd: passkey med QR-kode (skisse B). Det går ikke på Visning (Windows 10, webauthn 2), så QR-koden er fjernet.
Tor valgte deretter «Slipp inn Windows» fra iPhone («9: Ja»), og at godkjenningen huskes så lenge budsjettet er åpent
(«La den løpe ut etter en time. Skissen er også bra»).

## Les inn faktura (Tor 2.1.2027)
Knappen «Les inn faktura» øverst i Til gjennomgang når tallene ligger på PC-en. Et vindu med det samme innholdet som på iPhone.

## Tryllestaven uten KI (Tor 2.1.2027)
- «Dekk forbruk og fyll resten» er ren regning. KI bare bak den egne knappen «Spør Lokal KI» ved «Fordel automatisk», og bare når tallene ligger på PC-en.
