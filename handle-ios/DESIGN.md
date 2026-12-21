# Design – Handle

> Les først `design/IOS-DESIGNREGLER.md` (felles for alle iOS-appene) og designreglene i `CLAUDE.md`. Denne fila har beslutninger bare for denne appen. Endre ikke noe som står her uten at Tor har bedt om det. Før endringer i `design/ENDRINGSLOGG.md`.

**Farge:** rolig eplegrønn (`AccentColor`, #3FA66B lys / #5FD08F mørk) – lysere enn Gjørelistes mørke skogsgrønne. Ikonet er en hvit handlevogn uten tekst. (Valgt av Claude 21.12.2026 – Tor har ikke sett den ennå.)

## GJELDER NÅ
- **Navn:** appen heter «Huskelista» i App Store Connect (Tor 22.12.2026: «den heter nå Huskelista hos apple» – Handle og Handlelisten var tatt). Under ikonet står det fortsatt «Handle» til Tor bestemmer noe annet. Bundle-ID-en `no.sparhell.handle` endres aldri.
- **Bygget 21.–22.12.2026 (1.1):** hovedlista, «Ny vare», «Handlet» (klokka) og Innstillinger (tannhjulet) i `felles/Handle/`. Avvik fra skissen: liten grå Slett-knapp på raden (som Hjem hadde) og en «Legg til»-knapp ved tekstfeltet. Nettsidene bruker `felles/HandleWeb/handle.js`, Android `handle-android/` + `felles/HandleAndroid/` (22.12.2026). Mac-app for Handle er ikke laget (lista finnes på Mac i Hjem og Gjøreliste).
- **Hva appen er:** delt dagligvareliste for Tor og Elisabeth. Dataene er `hjem_liste` med `liste = 'handle'` – samme liste som Hjem viser.
- **Felles kode (Tor 21.12.2026):** «Handleliste appen skal definitivt ha felles kodebase så det er mulig å se samme listen på samme måten i Hjem, og dataene må kunne vises i Gjøremål på en god måte». Lista og arket «Ny vare» ligger i `felles/Handle/` og brukes uendret av Handle, Hjem og Gjøreliste. Lag aldri en egen kopi i en av appene.
- **Skissen Tor valgte (3A, iPhone Duo ytre skjerm):**
  1. Hovedlista «Handle»: rader med sirkel + varenavn; hvem som la den inn i grått til høyre når det er den andre. Under: «Pleier å kjøpe» med 2–3 brikker (+ Brød, + Smør) fra det som er kjøpt før. Søylen: tannhjul, klokke (det som er handlet), uthevet + nederst. Trykk på sirkelen: raden klapper sammen, Angre i boblen nederst.
  2. Arket «Ny vare»: tekstfelt, forslag fra tidligere kjøp mens han skriver, linja «Lagt til: …», blir stående så flere kan legges inn, «Ferdig» lukker. Alt lagres idet det legges til.
  3. Gjøreliste (3A): ÉN rad i hovedlista med handlekurv, «Handle N ting», grå linje med varene («Melk, egg, kaffe og kattemat» – aldri ellipse), +poeng. Trykk åpner samme side som 1. Poeng når alt er krysset av. Raden er borte når lista er tom.
- **Elisabeth:** får Android; utseendet der bestemmer hun. Hun skal bare se `liste = 'handle'` – aldri resten av Hjem (bil og inngangsdør).
- **Ikke det samme** som notatet med kjøpslister og lenker (Tor 20.12.2026) – det blir som det er.

## Android (22.12.2026)
- `handle-android/` er samme app for Android: samme skjermer etter skisse 3A, tilpasset Android (verktøylinje øverst med «Handlet» og tannhjul, «Ny vare» som utvidet knapp nederst til høyre, tilbake-pil). Innlogging i hovedvinduet.
- Material You-farger. Utseendet på Android bestemmer Elisabeth.
- Hjem for Android viser den samme lista under «Handleliste» (samme rader, «Pleier å kjøpe», «Hele lista»).
