# Nye apper: tillegg til oppgave.md og kontroll.md (23.12.2026)

**REGEL 1 – lenken først (Tor 31.12.2026):** lenken til skallet sendes i chatten hennes i samme øyeblikk som bestillingen, **før noe bygges**. Google bruker opptil en time
på å slippe henne inn første gang, og det er hele grunnen til at skallene finnes. Det skjer i koden, aldri av en chat som husker det. Det gjelder også når et tomt venneapp-skall brukes.
**REGEL 2 – hennes navn med en gang (Tor 31.12.2026):** skallet får navnet hun valgte i samme slengen, i Google Play og på telefonen, uten et menneske eller en chat. Aldri «Ny app» eller «Appen min»
hos henne. Lenken venter ikke på navnet.
**REGEL 3 – to varsler på telefonen (Tor 31.12.2026):** (1) når skallet er klart, med lenken i chatten: «Lenken til <navn> er klar». (2) når innholdet er ute og kan hentes, enten hun har åpnet skallet eller ikke,
og enten innholdet kom fra byggejobben eller fra en chat. Aldri bare «Claude har svart». Teksten står i feltet `varsel` på meldingen (`SvarSjekk.kt`).
**Sender en chat innholdet selv** (`<app>-android.yml` med «send»), sier den fra med ett kall: `select elisabeth_innhold_klart('e5');`. Vakta ser at Google har en utgave med innhold, og da først får hun meldingen,
ønskene lukkes og appen er levert. Send henne aldri meldingen selv.
De to første gjøres av bestillingen selv (`sendLenker` i `_felles/agent.ts`, `skall-navn.yml`). Byggejobben skal derfor aldri holde igjen lenken eller sende den på nytt.
Prøvene «LENKEN FØRST …», «VARSEL NÅR INNHOLDET ER KLART …» og «navn: …» i `trening/tester/edge_test.ts` blir røde hvis dette brytes, og da legges ingenting ut.

Leses bare når byggejobben sier det i prompten. Det gjør den når bestilling av nye apper er skrudd på, eller når hun alt har bestilt en (`start` svarer `nye_apper`).
Ellers gjelder `oppgave.md` og `kontroll.md` alene.

## For byggeren
- **Helt ny app:** ber hun om en app hun ikke har fra før, bygger du den aldri inn i en annen. Kjør for hver av dem
  - Løft, 75 Hard, Symptomer, Mat og apper hun har bestilt: `trening/agent/trening.sh ny_app '{"app":"<appen hun skrev i>","user_id":"…","id":"<meldingen>","navn":"<navnet hun valgte, ellers et kort forslag>","oppgave":"<hva den skal kunne>"}'`
  - Vaner: `vaner-android/agent/vaner.sh ny_app '{"user_id":"…","id":"<meldingen>","navn":"…","oppgave":"…"}'`
- Svarer den med `sporr`, er ingenting bestilt: svar henne med den teksten, ordrett. Svarer den med `av`: lag ikke appen, og svar henne kort og ærlig at det ikke kan gjøres
  fra denne chatten. Ikke si eller antyd at det kommer senere. Er appen alt bestilt, svarer den med det.
- Bygg resten av meldingen som vanlig. Var det bare en ny app, og meldingen mangler `oppgave`: svar henne kort at den blir laget. Svarte
  kommandoen `lenke_sendt`, har hun alt fått en melding om lenken: ikke nevn den. Ellers: si at hun får en lenke her når den kan installeres. Lov ikke noe tidspunkt.
- **App hun har bestilt (`app` er `e1`, `e2` …):** mappa er `<app>-android/`, pakka `no.sparhell.<app>`, og den bruker `elisabeth-felles/`. Den regnes med blant mappene
  du kan endre i punkt 2 i `oppgave.md`, med de samme grensene. Endrer du `elisabeth-felles/`, kjører du funksjonstestene for apper hun har bestilt også.
  Første gang finnes bare skallet: les appens `README.md`, og lag appen hun ba om. Hun kan alt ha skallet på telefonen, der det står «Appen din lages nå».
  **Bytt det helt ut:** ta bort `Startskjerm()`, `AppInfo.tomApp = true` og de to `TomApp`-linjene i `MainActivity.kt`, og testen `tom_app_i_skallet`. De andre `tom_app_`-testene
  prøver fellesmodulen og blir stående. `kontroll.py` stopper utgaven om skallet er igjen. Øk `versionName` til 0.2.0, så oppdateringen kommer fram. Den er et vanlig ønske med krav og tester. Sett navnet hennes i `app_navn`
  (står i `oppgave`).
- **Ikonet har hun valgt.** Gjør dette først, hver gang du endrer en app hun har bestilt: `trening/agent/trening.sh ikon '{"app":"e1"}' | python3 trening/ny-app/ikon.py e1`. Det lager fargeikonet,
  silhuetten og varselikonet av nettopp den tegningen. Endre aldri de filene for hånd, og lag ikke noe annet ikon. Svarer den at det ikke er noen ny tegning,
  rører du ikke ikonet. Er det den første utgaven (ikonet er en stjerne), tegner du et selv, i `ikon_forgrunn.xml`, `ikon_monokrom.xml` (ensfarget silhuett, telefonen hennes viser den) og `values/ikon.xml`. Aldri kjente figurer eller logoer.
- **Tema og utseende bestemmer du, og hun skal ikke spørres.** Appen har de samme temaene som de andre appene (`Tema` i `elisabeth-felles/`, høyst 10), og har hun slått
  på «Samme tema i alle appene», følger appen det av seg selv når den kjører (`FellesTema`). Du trenger ikke vite hva hun har valgt, og skal ikke prøve å finne det ut. Sett
  `AppInfo.standardTema` i `MainActivity.kt` til det som passer best for dem som ikke har et felles tema: temaet `ikon.py` foreslår, om det kler innholdet. La ikonet
  prege appen ellers også: gjenta motivet i tomtilstanden eller toppen, og hold formspråket likt. Bygg skjermene slik de andre appene hennes er bygget (se Mat og Symptomer),
  og ta hensyn til `huskeliste`. Bruk alltid fargene fra temaet (`LocalPalett`), aldri faste farger på skjermene.
- Navnet på appen og hva den kan, er synlig i koden. Det hun har skrevet eller registrert, skal aldri dit: skriv tekster, tester, patchnotes og commit generelt.

## For kontrolløren
- Ber hun om en **helt ny app** hun ikke har fra før, er den bestilt for seg og bygges ikke her: status `ikke_app`.
- Er `app` selv den bestilte appen (`e1`, `e2` …), er mappa `<app>-android/` (med `elisabeth-felles/`), og alt hun ba om i den, er krav som ellers.
- I første utgave skal «Appen din lages nå» (`Startskjerm`, `tomApp`) og testen `tom_app_i_skallet` være borte. Det er riktig, ikke en svekket test. Står skjermen igjen, er appen ikke laget.
- Ikonet sjekkes av `kontroll.py` mot tegningen hun valgte. Ber hun bare om et nytt ikon, er kravet `bygget` når ikonfilene er endret: før opp dem i `filer`, og la `test` stå tom. Tema og utseende hun ikke har nevnt, er ikke krav.
