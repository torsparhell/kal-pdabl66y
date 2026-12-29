# Løft (Tors) – designbeslutninger

## GJELDER NÅ
- **Innlogging (29.12.2026, godkjent skisse):** «Bruk passkey» øverst, «Eller med passord og kode» under, så e-post og passord. Har kontoen tofaktor: «Skriv koden». Delene er felles (`felles/Sources/Felles/Innloggingsdeler.swift`).
- **Tors egen treningsapp** (iPhone). Ikke samme app som Elisabeths Løft (Android, `loft-android/`): hennes design er
  bare inspirasjon. De skal ikke være like. Forbilder: Hevy (logging), Strong (rask logging), Fitbod (kroppskart og
  utstyrsprofil), Any Distance (delbare resultatkort), Gentler Streak (snill tone), Liftin' (klokka).
- **Tre farger med hver sin betydning** (`Tema.swift`): oransje `#FF7A1A` = handling (Start, Sett ferdig, resultatkortet),
  mint `#34E0A1` = kroppen (uthvilt, hvile-ringen), lilla `#9B8CFF` = coachen. Mørk bakgrunn `#0A0A0D`. Aldri rødt.
- **Store tall** med `.largeTitle` rounded/heavy (ingen faste skriftstørrelser – designsjekken).
- **Unntak fra designreglene punkt 3 (godkjent av Tor 15.12.2026, «enig i heroboks»):** forsiden «I dag» har et stort
  felt øverst med «Kroppen er klar» og kroppskartet, som Gjøreliste-toppen. Gjelder bare forsiden.
- **Faner (4):** I dag (flamme), Fremgang, Senteret, Venner. Start ligger nederst i søylen (prominent) og som stor knapp.
- **Coachen lytter alltid under økta** (Tor 15.12.2026: «gjør alltid lyttende coach»): starter når økta starter, stopper
  når den er ferdig. Pillen øverst og knappen i søylen slår den av/på. Lytter ikke utenfor økta.
- **Økta er fokusmodus:** én øvelse om gangen, kg × reps i store tall med −/+, rekorden før settet, settstripe,
  hvilering. «Sett ferdig» nederst i søylen (der tommelen er). «Ferdig» og «Forkast» ligger øverst / bak prikkene.
- **Usikker** og **Opptatt** er synlige knapper på hver øvelse (for dagene senteret føles vanskelig).
- **Økt ferdig:** oransje resultatkort (kg, hva det tilsvarer, rekorder, sett, hvile) som kan deles som bilde,
  styrkescore, coachens fortelling, følelse, «Del med venner». «Tilbake til økta» i stedet for Avbryt.
- **Deling:** bare sammendrag (trening_delte_okter), og bare til folk som den som deler selv har godtatt. Elisabeths
  data kommer aldri hit uten at hun selv slår på deling i sin app.

- **Klokka** (skisse v2 skjerm 3): øvelse, «sett N av M · kg», stort oransje tall for reps (telt eller planlagt),
  puls i mint, hvile som nedtelling i mint, «Sett ferdig» med dobbeltknip. Neste øvelse i verktøylinja.

- **Låseskjermen** (skisse v2 skjerm 3): «Løft» i oransje, øvelse og sett, stort kg × reps eller hvile i mint, puls,
  knapper (+15 s, Coach, Klar / Coach, Sett ferdig) og Spotify-linje.
- **Supersett** (skisse 15.12.2026, Tor: «bare bygg det»): øvelsene i gruppa som knapper øverst i fokusmodus (A1, A2),
  «Supersett A · runde N av M», oransje strek ved gruppa i «Resten av økta». Lages bak prikkene eller av coachen.
- **Spotify** som kort under knappene i fokusmodus: sangen, ⏮ ⏯ ⏭, eller «Koble til Spotify».

- **Senteret**: «Program fra PT» (tekstfelt, lagres mens du skriver), «Legg til selv» ved kameraet og nederst i søylen.
  Ett apparat = én side (`UtstyrSide`) for både nytt og eksisterende; trykk rett på feltene.
- **I dag**: én grå linje «Fra Helse: …» under kroppskartet. **Dagsform**: radene «Apple sier» og «Programmet fra PT».

## Historikk
- 15.12.2026: Låseskjerm, Spotify og supersett (0.3.0), Tor: «bygg supersett(?), spotify, låseskjerm istedenfor».
- 15.12.2026: Apple Watch (0.2.0), Tor: «lag aw nå».
- 15.12.2026: Første versjon (0.1.0) etter skisse v2 («bygg»). Skisse v1 (isblå, rolig) ble forkastet: «kjedelig».
