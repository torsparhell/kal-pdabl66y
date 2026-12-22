# Design – Spill (iPhone og Mac)

> Les først `design/IOS-DESIGNREGLER.md` (felles for alle iOS-appene) og designreglene i `CLAUDE.md`. Denne fila har beslutninger bare for denne appen. Endre ikke noe som står her uten at Tor har bedt om det. Før endringer i `design/ENDRINGSLOGG.md`.

**Farge:** den mørke grønne spillene alltid har hatt (`AccentColor` 0,12/0,42/0,33). Den betyr også «riktig» i Ordet. **Ikonet** er 3 × 3 grønne brikker på kremfarget bunn med én gul brikke som er løftet og vridd litt. (Ikonet er valgt av Claude 22.12.2026 – Tor har ikke sagt noe om det.)

## GJELDER NÅ
- **Hva appen er (Tor 22.12.2026 kl. 15:29):** «Lag en egen spill app som er dedikert kun til spillene som er den som «eier» felleskoden som de andre henter spill fra».
- **Spill eier `felles/Pausespill/`.** Nye spill og alle endringer i spillene hører til Spill og bestilles her. Gjøreliste (og andre apper senere) viser det samme derfra. Lag aldri en kopi av et spill i en app. En endring i `felles/Pausespill/` bygger Spill og Gjøreliste, iPhone og Mac; sjekk at begge virker.
- **Forsiden er den samme som i Gjøreliste:** de samme fem radene og den samme teksten under. Tittelen er «Spill» her og «Pausespill» i Gjøreliste. En annen forside krever en skisse Tor har valgt.
- **Ordet har sitt eget tastatur.** Tor valgte det 22.12.2026 («Nei da bygg uten iPhone tastatur»), fordi tastene viser fargene på bokstavene som er prøvd. Bytt det ikke ut med iPhones tastatur.
- **Ytre skjerm:** forsiden, og et trykk åpner spillet. Tilbake står i søylen.
- **Indre skjerm og Mac:** lista til venstre og spillet til høyre, med de samme visningene (`SpillForside`). Skillet står ikke midt på den indre skjermen, som ellers er regelen: sju bokstavbrikker trenger mer enn halve bredden.
- **Appen åpner der han var:** i spillet han sist hadde oppe, eller i lista hvis han hadde gått tilbake dit. Spillet står som han forlot det.
- **Spill og Gjøreliste har hver sin fremgang** (påbegynte spill, rekker, rekorder), og iPhone og Mac hver sin. Det Tor har i Gjøreliste, ligger urørt der. Se «Felles fremgang».
- **Ingen innlogging, ingen server, ingen KI.** Det eneste som sendes, er krasjrapportene alle appene har (`Krasjrapport`).
- **Mac:** ⌘1–⌘5 i Vis-menyen åpner spillene. Vinduets størrelse og plass huskes.
- Fra før (21.12.2026): ingen rødfarge, ingen poengpress, ingen popup, alt lagres med en gang, «Reduser bevegelse» slår av animasjonene.

## Felles fremgang med Gjøreliste (laget 22.12.2026, ikke slått på)
- **Hvorfor den er av:** den trenger app-gruppen `group.no.sparhell.gjoreliste` i begge appene. Gjøreliste har den. For `no.sparhell.spill` må den kobles til for hånd på developer.apple.com; nøkkelen byggene bruker, fikk ikke lov (prøvd 22.12.2026: «Authentication failed»).
- **Slik slås den på**, når Tor har sagt ja og gruppen er koblet til (Identifiers → no.sparhell.spill → App Groups → group.no.sparhell.gjoreliste): 1) app-gruppen i rettighetene til Spill på iPhone og Mac, 2) lokal signering i `spill-ios.yml`, som i `gjoreliste-ios.yml`, 3) `PausespillLager.delt = true`, 4) begge appene i samme slengen.
- **Hva som skjer da:** hver app kopierer sitt over én gang; originalen slettes aldri. Et spill som er i gang i Gjøreliste, går foran, og de høyeste rekkene og rekordene beholdes. Er det spilt videre i den andre appen, hentes det i stedet for å bli skrevet over.

## Lagringen
- `PausespillLager.swift`. Nøklene (`pausespill.ordet`, `.sudoku`, `.brikker`, `.2048`, `.miner`) og feltnavnene er filformatet på enhetene: endre dem aldri, nye felt bare som valgfrie. Testene står i `tester/Tester/Gjoreliste/PausespillLagerTester.swift`.
- Nytt spill: ny `case` i `PausespillType`, og tilstanden skal følge `PausespillFremgang`.
