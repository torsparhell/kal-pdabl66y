# Løft (Tors) – designbeslutninger

## GJELDER NÅ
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
- **Usikker** og **Opptatt** er synlige knapper på hver øvelse (Tor sliter med angst på senteret).
- **Økt ferdig:** oransje resultatkort (kg, hva det tilsvarer, rekorder, sett, hvile) som kan deles som bilde,
  styrkescore, coachens fortelling, følelse, «Del med venner». «Tilbake til økta» i stedet for Avbryt.
- **Deling:** bare sammendrag (trening_delte_okter), og bare til folk som den som deler selv har godtatt. Elisabeths
  data kommer aldri hit uten at hun selv slår på deling i sin app.

- **Klokka** (skisse v2 skjerm 3): øvelse, «sett N av M · kg», stort oransje tall for reps (telt eller planlagt),
  puls i mint, hvile som nedtelling i mint, «Sett ferdig» med dobbeltknip. Neste øvelse i verktøylinja.

## Historikk
- 15.12.2026: Apple Watch (0.2.0), Tor: «lag aw nå».
- 15.12.2026: Første versjon (0.1.0) etter skisse v2 («bygg»). Skisse v1 (isblå, rolig) ble forkastet: «kjedelig».
