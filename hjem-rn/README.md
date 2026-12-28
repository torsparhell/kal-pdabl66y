# Prøveveggen til Hjemme i React Native (Tor 28.12.2026)
Vises på den indre skjermen: Innstillinger → «Veggskjerm» → «Indre skjerm» → «React Native (prøve)» (`hjem-ios/Hjem/ReactVegg.swift`).

- `skript/bygg.sh` lager biblioteket før hvert bygg av hjem-ios.
- **Motor:** det som ikke kan endres over nett (`package-lock.json`, `app.json`, `skript/`). Endres noe av dette, trengs en ny versjon av appen.
- **Kode over nett:** en push til `hjem-rn/` pakker `App.tsx` og resten (`publiser/pakk.sh`, workflowen `hjem-rn-kode.yml`) og legger fila i releasen `hjem-rn-kode`. Sha og motor står i sammendraget.
- **Bytte koden i appen:** sett raden `hjem.prove.rn` i `hjem_innstillinger` til `{"v": {"kode": "<adressen til fila>", "sha": "<sha>", "motor": "<motor>"}}`. Appen bytter uten omstart. Starter koden ikke to ganger på rad, går den tilbake til den som fulgte med.
