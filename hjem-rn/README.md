# Prøveveggen til Hjemme i React Native (Tor 28.12.2026)
Vises på den indre skjermen: Innstillinger → «Veggskjerm» → «Indre skjerm» → «React Native (prøve)» (`hjem-ios/Hjem/ReactVegg.swift`).

- `skript/bygg.sh` lager biblioteket før hvert bygg av hjem-ios.
- **Motor:** det som ikke kan endres over nett (`package-lock.json`, `app.json`, `skript/`). Endres noe av dette, trengs en ny versjon av appen.
- **Kode over nett:** en push til `hjem-rn/` pakker `App.tsx` og resten (`publiser/pakk.sh`, workflowen `hjem-rn-kode.yml`) og legger fila i releasen `hjem-rn-kode`. Sha og motor står i sammendraget.
- **Bytte koden i appen:** sett raden `hjem.prove.rn` i `hjem_innstillinger` til `{"v": {"kode": "<adressen til fila>", "sha": "<sha>", "motor": "<motor>", "bro": <bro>}}`. Appen bytter uten omstart. Starter koden ikke to ganger på rad, går den tilbake til den som fulgte med.
- **Bro:** heltallet `RNKode.bro` i `hjem-ios/Hjem/ReactVegg.swift` (nå 2). Bare en rad med samme tall brukes; en rad uten `bro` regnes som 1 og virker bare i 0.5.1 og eldre. **Øk tallet i hver ny appversjon som har endringer i `hjem-rn/` eller i broen (`RNBro.swift`)**, ellers slår den gamle raden ut den nyere koden i appen. Når appen er oppdatert, begynner den alltid med koden som fulgte med.

## Maksimer en flis (Tor prøver ut, 28.12.2026)
Raden `hjem.prove.rn.valg.stor` velger måten, og kan byttes over nett: `{"v": "knapp"}` (standard, øverst til høyre), `{"v": "tittel"}` (øverste 44 punkter) eller `{"v": "overalt"}` (krever 0.6.0 eller nyere, som sender «trykk»). «Minimer» øverst til høyre; går tilbake av seg selv etter 15 minutter.

## Data
Rader i `hjem_innstillinger`: `hjem.prove.rn.vegg.<Tor|Elisabeth>.<borte|naer>` er flisene (`[{id,type,x,y,b,h}]`, rutenett 3 × 4), og `hjem.prove.rn.innhold.<id>` er innholdet i de nye flisene (`bro.ts`, typen `Innhold`). Formen er `{"v": …}`. Chatten kan lage lister og nedtellinger ved å skrive disse radene; skjermene oppdateres med en gang.
