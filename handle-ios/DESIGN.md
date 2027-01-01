# Design – Handle

> Les først `design/IOS-DESIGNREGLER.md` (felles for alle iOS-appene) og designreglene i `CLAUDE.md`. Denne fila har beslutninger bare for denne appen. Endre ikke noe som står her uten at Tor har bedt om det. Før endringer i `design/ENDRINGSLOGG.md`.

**Farge:** rolig eplegrønn (`AccentColor`, #3FA66B lys / #5FD08F mørk) – lysere enn Gjørelistes mørke skogsgrønne. Ikonet er en hvit handlevogn uten tekst. (Valgt av Claude 21.12.2026 – Tor har ikke sett den ennå.)

## GJELDER NÅ
- **Flytt og angre (1.1.2027, iPhone):** langt trykk på en vare gir «Flytt» (samme ark som før, også butikker uten varer). «Aldri» og «Ikke for oss» kan angres i boblen i seks sekunder.
- **iPhone, hovedlista og «Ny vare» (skisse godkjent 31.12.2026 kl. 14.47, gjelder foran punktene under; iPad og Mac er som før):** «Handle» øverst i lista, «Middager» ved siden av i butikken. En del per butikk med svart overskrift, ingen antall-igjen, ingen nedtelling, bare grønt som farge. Antall står etter navnet, den andre som forbokstav, lenker med kort navn uten domene. Avkryssede nederst i sin egen butikk i to timer. Forslag inne i butikken: stiplet ring = enig og kjøpt, sveip høyre «Senere», sveip venstre «Aldri»; tekst eller ikoner velges i Innstillinger. Ingen sveip for handlet; sveip venstre på egne varer = Slett. Dra og slipp mellom butikker huskes. «Ny vare»: send-tast, feltet «Butikk» (fritekst, «Claude bestemmer»), ingen «Lim inn», «Pleier å kjøpe» ligger her. Nye varer går rett til butikken (sortering «Straks»). `felles/Handle/HandleTelefon.swift`.
- **«Ny vare» (skisse godkjent 31.12.2026, bare Handle på iPhone og iPad):** under feltet én rad med «Lim inn», «Bilde», «Strekkode», «Pakker», «Kjøleskap». Ingenting starter før han trykker; tastaturet er oppe når arket åpnes. «Fant N varer» og «Dette har du alt» er avkryssingslister; fjerning fra kjøleskapet angres i boblen. `handle-ios/Handle/HandleSmartRad.swift`.
- **Pakker, forslag og middager (Tor 31.12.2026, bare iPhone og iPad):** øverst tre små middagsfliser (to kjente, én «ny»); i butikken slått sammen til linja «Middager». «Claude foreslår» under butikkene: høyst tre varer, «Legg til», «Senere», ✕ (aldri igjen) – ikke på lista før han godtar. Pakker (`HandlePakkerView`): «Legg til» legger alle varene på lista. Avkryssing spiller som i Hjemme før raden glir ned til «Handlet nå» («Reduser bevegelse»: med en gang). Vanlige radhøyder.
- **Lenker (Tor 30.12.2026):** en vare som er eller inneholder en adresse vises med kort navn (det han skrev, ellers sidetittelen, ellers navnet i adressen) og domenet i lenkefargen med symbol. Trykk på navnet eller domenet åpner; sirkelen krysser av. Adressen i databasen endres aldri. `felles/Handle/HandleLenke.swift`, Android `HandleLenke.kt` + `HandleLenkeVisning.kt`.
- **Innlogging (29.12.2026, godkjent skisse):** «Bruk passkey» øverst, «Eller med passord og kode» under, så e-post og passord. Har kontoen tofaktor: «Skriv koden». Delene er felles (`felles/Sources/Felles/Innloggingsdeler.swift`).
- **Navn:** appen heter «Huskelista» i App Store Connect (Tor 22.12.2026: «den heter nå Huskelista hos apple» – Handle og Handlelisten var tatt). Under ikonet står det fortsatt «Handle» til Tor bestemmer noe annet. Bundle-ID-en `no.sparhell.handle` endres aldri.
- **Bygget 21.–22.12.2026 (1.1):** hovedlista, «Ny vare», «Handlet» (klokka) og Innstillinger (tannhjulet) i `felles/Handle/`. Avvik fra skissen: liten grå Slett-knapp på raden (som Hjem hadde) og en «Legg til»-knapp ved tekstfeltet. Nettsidene bruker `felles/HandleWeb/handle.js`, Android `handle-android/` + `felles/HandleAndroid/` (22.12.2026). Mac-app: se «Mac (22.12.2026)» nederst.
- **Ring meg (Tor 23.12.2026):** iPhonen ringer ved butikken når lista ikke er tom (07–22, høyst hver fjerde time). Bryter øverst i Innstillinger, på fra start. Butikkene i config `handle_butikker`. Ringer ikke når han akkurat har dratt hjemmefra, bare på vei hjem, og leser de to første varene + antallet resten (Tor 30.12.2026). Ringer fra kontakten «Handlelista», som appen lager, så bilen viser navnet (Tor 30.12.2026).
- **Logget ut (25.12.2026):** er lista hentet før, blir den stående med raden «Du er logget ut» og «Logg inn» øverst (arket har «Avbryt»). Bare første gang fyller innloggingen vinduet.
- **Rulleposisjon (Tor 25.12.2026):** «Lista åpner nøyaktig der du slapp.» `felles/Handle/HandleRullested.swift` (iPhone og Mac) og `rullTil`/`rullInn` (Android).
- **Hva appen er:** delt dagligvareliste for Tor og Elisabeth. Dataene er `hjem_liste` med `liste = 'handle'` – samme liste som Hjem viser.
- **Felles kode (Tor 21.12.2026):** «Handleliste appen skal definitivt ha felles kodebase så det er mulig å se samme listen på samme måten i Hjem, og dataene må kunne vises i Gjøremål på en god måte». Lista og arket «Ny vare» ligger i `felles/Handle/` og brukes uendret av Handle, Hjem og Gjøreliste. Lag aldri en egen kopi i en av appene. Handle for Mac har feltet «Ny vare» fast i vinduet i stedet for arket (Tors valg av skisse 22.12.2026); raden, forslagene, «Handlet» og innstillingene er de felles.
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

## Mac (22.12.2026)
Tor valgte av skissen: «Lag A og B, at A kan utvides til full størrelse». Koden ligger i `handle-mac/`.
- **Ett vindu.** Smalt (A, Lappen, åpner slik første gang): feltet «Ny vare» øverst, lista, «Pleier å kjøpe» med tre brikker under, klokke og tannhjul i verktøylinja. Bredt (B, Kjøkkenbenken): grønn topp, lista til venstre, «Pleier å kjøpe» (seks) og «Handlet» stående til høyre, bare tannhjulet i verktøylinja.
- **Overgangen:** bredt fra 780 punkter, smalt igjen under 730. Høyre side glir rolig inn og ut. Feltet og lista er de samme visningene i begge oppsettene, så tekst, markør, valgt vare, rulleposisjon og angre-boble blir stående. Lag aldri to kopier av dem.
- Innholdet er høyst 1120 punkter bredt og står i midten. Vinduets størrelse og plass huskes av macOS.
- **Tastatur:** ⌘N ny vare, ↩ legg til, ↑↓ velg, ⌘↩ handlet, ⌘⌫ slett, ⌘Z angre, ⇧⌘H Handlet (bare smalt), ⌘R oppdater, ⌘, innstillinger. ⌘Z og ⌘⌫ gjelder teksten når han skriver.
- **Innlogging:** første gang fyller den vinduet. Går den ut senere, blir lista stående med «Du er logget ut» og «Logg inn» nederst.
- Angre-boblen blir stående sine seks sekunder også når han går til et annet program, og lista hentes hvert minutt så lenge vinduet synes.

## Ring meg: navnet på anropsskjermen (Tor 23.12.2026)
«Handle: Melk», eller «Handle: Melk og 2 til» når det står flere på lista.

## Ring meg: bare på vei hjem, og kort opplesing (Tor 30.12.2026)
- «Jeg ønsker jo å bli ringt når jeg passerer hjemme, men det er jo på vei hjem.» Ingen samtale mens han er hjemme eller de første 20 minuttene etter at han dro (`HandleRing.paaVeiUt`; 20 er Claudes valg). Hjemstedet er config `gjoreliste_hjem`.
- «Hvis det står mer enn si 2 ting, så bare si de 2 første, og så si og x andre.»

## Lenker i lista (30.12.2026)
Tor: «Lag smart støtte for lenker i Handle-appene så den istedenfor bare viser kort hva dette er og at linken funker». Skjermbildet: en Clas Ohlson-adresse over sju linjer.
- Raden: navnet på linje 1, domenet med «åpne»-symbol på linje 2, begge i systemets lenkefarge (Android: appens farge, understreket). Hele navnefeltet åpner adressen. Sirkelen og Slett er som før.
- Samme korte navn i «Ny vare», angre-boblen, «Handlet», «Pleier å kjøpe», Gjørelistes rad og anropet «Ring meg».
- Sidetittelen hentes av enheten (bare https, 8 sekunder, høyst 256 kB, huskes). Svarer ikke siden, brukes navnet i adressen. Aldri «…».

## Widget: handlelista på låst skjerm (31.12.2026)
- Widgeten «Handlelista»: låst skjerm (rektangel med varene, rund med antallet, linja over klokka), og liten, medium og stor (hjemskjermen, Smart-stabelen; den lille også i StandBy). Trykk åpner Handle. Ingen knapper i widgeten.
- Aldri kuttede navn: så mange hele varer som får plass, så «og N til».
- Data: appen skriver et bilde av lista i den delte nøkkelringen (`Delt/HandleWidgetBilde.swift`). Mens tilgangsnøkkelen gjelder (rundt en time etter at appen sist var i bruk), henter widgeten selv, omtrent hvert kvarter (iOS bestemmer). Etter det står lista fra sist, med klokkeslettet på medium og stor.
- Apple Watch: en iPhone-widget vises ikke på klokka. Det krever en egen klokkeapp (ikke laget).
