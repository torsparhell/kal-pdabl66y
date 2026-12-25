# Vaner – Android

Habittracker for Elisabeth, i stedet for Fabulous. Native Android-app (Kotlin + Jetpack Compose, Material 3).
Skissene ligger i Claude Design: «Vaner – habittracker for Elisabeth (Android-skisse)».

- Pakkenavn: `no.sparhell.vaner` (kan ikke endres etter at appen er laget i Play Console)
- Workflow: `.github/workflows/vaner-android.yml` bygger en signert AAB-fil og legger den ut som releasen `vaner-android`:
  https://github.com/torsparhell/kal-pdabl66y/releases/download/vaner-android/Vaner.aab
- Distribusjon: Google Play Console → Intern testing (Elisabeth som tester). Ikke offentlig i Play-butikken.
- Automatisk opplasting: når hemmeligheten `PLAY_SERVICE_ACCOUNT_JSON` finnes, sender workflowen hvert bygg rett til Intern testing
  (som TestFlight). Den er JSON-nøkkelen til en tjenestekonto i Google Cloud med Google Play Android Developer API slått på,
  invitert i Play Console → Brukere og tillatelser med «Gi ut apper til testspor» for Vaner.
  Første versjon må lastes opp for hånd i Play Console. Uten hemmeligheten lages bare releasen.
  Hemmeligheten ble lagt inn og tjenestekontoen invitert i Play Console 30.11.2026.
- Signering: opplastingsnøkkelen i hemmelighetene `ANDROID_KEYSTORE_B64` og `ANDROID_KEYSTORE_PASSWORD` (samme som Hjem, alias `hjem`).
  Google Play signerer selve appen (Play App Signing).
- Versjonskoden settes fra `github.run_number`, så hver bygging kan lastes opp som en ny versjon. Endre `versionName` ved en ny versjon.
- `targetSdk` 36: Google Play krever Android 16 (API 36) for nye apper fra 31.08.2026.

## Funksjoner (0.1)
- **I dag:** vanene gruppert i morgen, dag og kveld, ukestripe med ringer, fremdrift. Trykk på ukedagen for å krysse av bakover i tid.
  Hold inne en vane for å hoppe over eller nullstille.
- **Vane:** rekke, beste rekke, andel denne måneden, månedskalender (trykk = gjort, hold = hoppet over), «hvorfor».
- **Ny / rediger vane:** ikon og farge, hver dag / bestemte dager / X ganger i uka, tid på dagen, kryss av eller tell opp (f.eks. 8 glass, eller uten mål for bare å spore hvor ofte, med statistikk over antall per dag, totalt og snitt), påminnelse.
- **Statistikk:** uke, måned og år, og per vane.
- **Rutiner (0.5):** en rutine har navn, klokkeslett og en samling vaner (f.eks. «Morgenrutine kl. 07:00»). Lages og endres øverst
  i Vaner-fanen. En vane kan bare være med i én rutine. På I dag vises rutinene først (sortert etter tid) med vanene samlet under seg;
  resten vises i morgen, dag og kveld som før. Én påminnelse per rutine, bare hvis noe i den ikke er gjort. Lagres i kontoen (`rutiner` i JSON-en).
- **Varighet (0.6.8):** hver vane kan ha et valgfritt antall minutter (`minutter` i JSON-en, 0 = ikke oppgitt). Rutinen summerer minuttene
  til vanene i seg og viser summen («45 min», «1 t 15 min») i rutinekortet på I dag, i Vaner-fanen og i rediger rutine.
- **Gjenstående tid (0.7.3):** på I dag viser rutineoverskriften tid igjen («Morgenrutine · 07:00 · 32 min igjen») i stedet for total tid: summen for vaner som ikke er gjort eller hoppet over (teller-vaner uten mål teller ikke). Alt gjort/hoppet over gir «Ferdig». Uten varighet på noen vane vises ingen tid. Vaner-fanen og rediger rutine viser fortsatt total tid.
- **Rapport og rekkemerker (0.7.4):** Statistikk har kortet «Rapport for uka/måneden/året» (følger Uke/Måned/År): dager med full pott, dager gjort per vane, lengste rekke per vane og en liste over forsømte vaner (gjort på under halvparten). Vaner med rekke over 5 får 🔥 og over 14 ⭐ bak navnet, på I dag og i Vaner-fanen.
- **Rutiner 0.7.0:** i rediger rutine står vanene i rutinen øverst med piler opp/ned for rekkefølgen (gjelder også på I dag) og ✕ for å ta
  dem ut; de andre vanene står under og legges til med et trykk. I rediger vane finnes «Ta ut av rutinen». På I dag foldes et rutinekort
  sammen/ut med et trykk på overskriften (pil til høyre, «x av y» og tid står igjen). Foldede rutiner huskes i SharedPreferences (`folded_rutiner`).
- **Fargetema (0.7.2):** Innstillinger → Fargetema: Grønn (standard, følger lys/mørk i telefonen), Mørk lilla, Stjernehimmel, Kawaii, Halloween og Creepy-cute (skog, stjerner, fullmåne og chibi-flaggermus; alltid mørke; Creepy-cute har skog, fullmåne og små flaggermus tegnet bak innholdet (0.9.3), de andre har små motiver over bakgrunnen; ikke ekte Sanrio-figurer). Valget lagres på telefonen (`innstillinger`/`tema`, kode i `Tema.kt`).
- **Oppgaver og Min dag (0.8.0):** to nye faner. «Oppgaver» er en to-do-liste (tittel, estimert tid, viktighet lav/vanlig/høy, frist, planlagt dag), lagret i kontoen som `oppgaver` i JSON-en og flettet mellom telefoner som vaner. Ny/rediger oppgave er en egen side (`Side.OppgaveSide`). Avkryssing spør «Hvor lang tid tok den?» (estimatet ferdig utfylt, steg på 5 min, «Hopp over»), faktisk tid lagres, og en ny tittel som ligner avkryssede (`titteLikhet`, felles ord ≥ 50 %) får knappen «Forslag: x min» med snittet av faktisk tid. «Min dag» viser valgt dag i blokkene Morgen (til 09), Formiddag (09–12), Ettermiddag (12–16), Kveld (16–20) og Natt (20–; **0.9.5**) med dagens vaner og oppgaver planlagt den dagen, og tidssum per blokk (vanens minutter, oppgavens estimat). Standardblokk: rutinens klokkeslett, ellers vanens tid på dagen (Dag/Når som helst = Formiddag); oppgaver starter i Formiddag. «⋮» flytter et element til en annen blokk for den ene dagen (`plassering` i JSON-en: «dato:v:id» / «dato:o:id»). **0.8.2:** «Min dag» er første fane og startskjermen (tilbake fra en annen fane går dit); rekkefølge: Min dag, I dag, Oppgaver, Vaner, Statistikk, Innstillinger. **0.8.1:** ferdige (og hoppet over) vaner minimeres til en dempet linje nederst i blokken; rutiner vises som en gruppe (navn, «x av y», gjenstående tid) og «⋮» flytter hele rutinen (`«dato:r:id»` i `plassering`; vaner i en rutine følger rutinen); vaner uten rutine bruker påminnelsens klokkeslett, ellers tiden på dagen; hver blokk kan foldes sammen ved trykk på overskriften (huskes i `Innstillinger.foldedeBlokker`). Dra-og-slipp er ikke bygget; menyen er den tydelige måten å flytte på. **0.9.4:** avkryssede oppgaver ligger i en egen seksjon «Ferdige» (klikkbar overskrift med pil og antall) i både Oppgaver og Min dag. Den er sammenfoldet som standard, og valget huskes (`Innstillinger.ferdigeApne`). **Underoppgaver (0.9.7):** en oppgave kan ha underoppgaver (`delsteg` i JSON-en: id, tittel, gjort) som legges til og fjernes i Ny/rediger oppgave og krysses av rett i raden (Oppgaver og Min dag); raden viser «x av y underoppgaver». Per oppgave velger hun `delPoeng` (hver 2., 3. eller 5.): 1 poeng per underoppgave, utbetalt for hver N gjort og resten når oppgaven krysses av (**0.9.16**; før 1 per gruppe), nye oppgaver starter på hver 3., nøkler `s:<oppgave>:<nr>` og `s:<oppgave>:rest` i `poeng` (`PoengRegler.etterDelsteg`), trukket tilbake hvis avkryssing fjernes. **0.9.8:** en pil på fremdriftslinja folder underoppgavene sammen/ut (egen knapp; valget huskes per oppgave, hver for seg i Oppgaver og Min dag: `Innstillinger.foldedeDelsteg`), og Min dag skjuler avkryssede underoppgaver. **Tilfeldig oppgave (0.9.20):** knappen «Tilfeldig» ved siden av «Ny oppgave» i Oppgaver trekker en åpen oppgave (`trekkTilfeldigOppgave`, aldri samme som sist når det finnes flere); dialogen viser tittel og estimert tid med «Velg en annen», «Åpne» og lukk, og en beskjed når det ikke finnes åpne oppgaver. Oversikt estimert mot faktisk tid er ikke laget ennå.
- **Mål (0.9.9):** `Maal.kt`. Hun lager så mange mål hun vil (`maal` i JSON-en: id, navn, opprettet) og velger maks 3 per dag til å ligge øverst i Min dag (`maalDag`: «dato:målId» → bit 1 = valgt, bit 2 = gjort; flettet per nøkkel mellom telefoner). Øverst i Min dag: fem bokser (3 mål + Vann + Kaffe). Mål-boks: trykk krysser av. Vann/Kaffe er teller-vaner med «vann»/«kaffe» i navnet (lages ved første trykk om de ikke finnes); trykk +1, langt trykk −1. Målene som ikke er valgt står under «Andre mål» nederst i I dag og Min dag. Vaner-fanen har seksjonen «Mål» (0.9.10: lage, velge dagens tre, «Endre og slett ›»). «Mine mål ›» i Min dag og den knappen åpner `Side.MaalSide`, som velger dagens tre, lager, endrer navn og sletter. Første åpning hver dag (og hun har mål): dialogen «Hvilke mål har du i dag?» (`Innstillinger.maalSpurtDato`). Statistikk har kortet «Mål» (dager gjort, dager valgt, rekke, totalt). **husarb 20m (0.9.18):** sjette boks i raden (raden kan sveipes sidelengs): hvert trykk gir 1 poeng (daglige og langtids), telleren er per dag, langt trykk −1. Hvert trykk er en post «h:<dato>:<nr>» i `poeng`; ikke vane, ikke mål, ikke i statistikken.
- **Belønning (0.9.0):** poeng for alt hun gjør (kode: `Poeng.kt`, `Belonninger.kt`; data i `poeng`, `belonninger` og `brukt` i JSON-en, flettet mellom telefoner). Å gjøre en vane på dagen gir 1 uansett klokkeslett (ingen tidlig-bonus for vaner fra 0.9.13), milepæl i rekka (7/14/30/60/100/365 dager = +2/3/5/8/10/25), «endelig igjen» (ikke gjort på over en uke) +3, hele rutinen +2. Oppgaver gir alltid minst 1 (også etter fristen, fra 0.9.14), +1 tidlig, +3 når den er over en uke forsinket. Teller-vaner uten mål og avkryssing av tidligere dager gir ingenting. Fjernes haken, trekkes poengene tilbake. Hver gang gir like mye i daglige poeng (tjent i dag minus brukt i dag, nullstilles av seg selv) og langtidspoeng (alt tjent minus brukt). Poengkort øverst i Min dag og I dag åpner siden Belønninger (`Side.Belonninger`): saldo, egne belønninger med navn, pris og type, «Bruk» (trekker prisen), «Angre» på brukt, og oversikt over hva som er tjent. Belønningene står i to sammenfoldbare seksjoner (Daglige poeng, Langtidspoeng) og kan sorteres alfabetisk eller etter pris; folding og sortering huskes (0.9.6). Poenggjeld (0.9.17): langtidspoeng kan brukes på forhånd; saldoen kan bli negativ men aldri under −100 (`MAKS_GJELD`, `Data.kanBruke`), kjøp over grensen avvises med melding, nye poeng nedbetaler gjelden, og negativ saldo vises med minus på poengkortet og Belønninger. Daglige poeng er uendret.
- **Påminnelser:** kommer bare hvis vanen ikke er gjort, med knappen «Gjort» (eller «+1») rett i varselet.

## Konto
- Første gang lager hun en konto med e-post og passord (minst 8 tegn). Uten innlogging vises ingen vaner.
- Kontoen lages av Edge-funksjonen `vaner-konto` (kode i `supabase/vaner-konto/`), som bekrefter e-posten automatisk
  (Supabase sender ingen e-post). Høyst 10 Vaner-kontoer (`vaner_kontoer`).
- **Glemt passord: bestilles via Claude.** Claude setter et midlertidig passord og `user_metadata.bytt_passord = true`:
  `update auth.users set encrypted_password = crypt('<midlertidig>', gen_salt('bf')), raw_user_meta_data = coalesce(raw_user_meta_data,'{}') || '{"bytt_passord": true}' where email = '<e-post>';`
  Når hun logger inn med det, må hun velge nytt passord før hun kommer videre.
- Innstillinger viser «Logget inn som …», og har Bytt passord og Logg ut.
- Vanene lagres i `vaner_data` (én rad per bruker, hele JSON-en) med radtilgang låst til `auth.uid()`.
  **Unntak fra `owner_all`:** heller ikke Tors innlogging kan lese den.
- **Brannmur mot Tors data:** Vaner-kontoer er ikke `is_owner()`, så alle Tors tabeller er stengt for dem.
  `budsjett.snitt12` er tatt fra `authenticated` (30.11.2026). Edge-funksjonene `hjem` og `budsjett` sjekker eier selv.
- Telefonen har en kopi (`vaner-<bruker-id>.json`), så appen virker uten nett. Endringer sendes opp 1,5 s etter siste trykk.
  Ved oppstart hentes kontoens versjon hvis den er nyere. Ulagrede endringer på telefonen vinner.
- Ved utlogging slettes vanene fra telefonen (de ligger i kontoen). Androids sikkerhetskopi er slått av.

## Ny versjon og hva som er nytt (fra 0.6)
- Ved oppstart spør appen Google Play (In-App Updates API) om en nyere versjon er klar. Da får Claude-knappen en rød prikk,
  og et trykk viser boblen «Din nye versjon av Vaner er klar!» med Last ned (åpner Play Butikk), Åpne chatten og Lukk
  (lukk = ingen prikk for den versjonen).
- Første åpning etter en oppdatering viser boblen «Ny versjon installert» under Claude-knappen. Den kan lukkes med X eller sveipes bort.
  Trykk åpner «Hva er nytt» med «Ikke vis dette igjen». I Innstillinger kan boblen slås av og på, og alle endringer vises under «Hva er nytt i Vaner».
- Teksten ligger i `app/src/main/assets/patchnotes.json`. **Hver ny versjon skal ha en oppføring der** (byggejobben gjør det, se `agent/oppgave.md`).

## Claude i appen
- Knappen **«Claude»** øverst på hovedskjermene (og ikonet i verktøylinja på vane- og redigeringsskjermen) tar skjermbilde av
  der hun er og åpner en chat som ligner Claude-appen: hennes meldinger i bobler til høyre, Claudes svar til venstre, skrivefelt nederst
  med skjermbildet som vedlegg (kan fjernes). Ikonet er et generisk «gnist»-ikon (AutoAwesome), ikke Anthropics logo.
- Meldingene ligger i `vaner_meldinger` (rolle `bruker`/`claude`, tekst, skjermbilde som base64-JPEG, skjermnavn, appversjon,
  `status` `ny`/`behandlet` på hennes meldinger, `lest` på Claudes svar). Appen kan bare skrive `rolle = 'bruker'`.
- **Live-svar (fra 0.4):** Rett etter at en melding er sendt, kaller appen Edge-funksjonen `vaner-claude` (kode i `supabase/vaner-claude/`),
  som spør Claude (Anthropic API, modell `claude-sonnet-5-5`) og lagrer svaret i chatten med en gang. Nøkkelen ligger i Supabase-hemmeligheten
  `ANTHROPIC_API_KEY` (Tor), aldri i appen. Høyst 80 svar per døgn. 
  Svarer Claude at noe skal bygges, står meldingen igjen som `ny` med en kort beskrivelse i `oppgave`; ellers settes den til `behandlet`.
- **Byggejobben (fra 30.11.2026):** Svarer live-Claude at noe skal bygges (eller live-svaret feiler), starter `vaner-claude`
  workflowen `.github/workflows/vaner-claude.yml` (Supabase-hemmeligheten `GITHUB_DISPATCH_TOKEN`: fint-gradert GitHub-token med bare
  «Actions: Read and write» på dette repoet). Den kjører Claude Code i GitHub Actions på Tors abonnement (GitHub-hemmeligheten
  `CLAUDE_CODE_OAUTH_TOKEN`, laget med `claude setup-token`, varer ett år) med oppgaven i `agent/oppgave.md`.
  Claude bygger endringen, starter «Vaner Android → AAB» med `agent/bygg.sh` og skriver i chatten når den er klar.
  Er ingenting ventende, stopper jobben etter noen sekunder uten å starte Claude. Den gamle timevise planlagte oppgaven er erstattet.
  - Jobben har ingen Supabase-nøkkel. Den logger inn i Edge-funksjonen `vaner-agent` (kode i `supabase/vaner-agent/`, verify_jwt = false)
    med GitHubs OIDC-token (sjekker repo-id, `main` og workflowen) og får en engangsnøkkel for 3 timer. Den gir bare tilgang til
    Vaner-chatten, `vaner_data` for Vaner-kontoer, en linje i ctx `p-vaner`, godkjenningsoppgaver i gjørelista og beskrivelsen av appen.
  - «Det appen har nå» i live-svaret ligger i `vaner_oppsett` (nøkkel `det_appen_har`) og oppdateres av byggejobben.
  - Feiler jobben, eller endrer den noe utenfor `vaner-android/`, legges en oppgave «Godkjenn for Vaner: …» i gjørelista.
  - Endringer i `agent/` og `supabase/` starter ikke Android-bygget.
  **Elisabeth er administrator for Vaner:** alt hun ber om i Vaner gjøres uten at Tor godkjenner det,
  men hun får aldri tilgang til Tors data eller andre apper.
- Appen sjekker hvert kvarter (WorkManager) og gir varselet «Claude har svart». Prikk på knappen når det finnes uleste svar.


## Synk og sikkerhet (0.6.1)
- **Bare Elisabeth kan sende ønsker til Claude** (Tor 30.11.2026). Bruker-id-ene står i `vaner_oppsett` → `onske_brukere`.
  Radtilgangen på `vaner_meldinger` og Edge-funksjonen `vaner-agent` slipper bare dem gjennom. Andre Vaner-kontoer kan bruke appen, men ikke chatten.
- **Lagring uten nett:** Endringer lagres alltid på telefonen først. WorkManager (`SkySynk`) sender dem til kontoen så snart det er nett, også når appen er lukket.
- **To telefoner:** Har den andre telefonen lagret noe siden sist, slås endringene sammen per vane, per rutine og per dag mot sist felles versjon
  (`vaner-<id>.grunnlag.json`). Endrer begge telefonene det samme, vinner telefonen som lagrer sist. Ingenting vises for Elisabeth.

## Invitasjonskode, tidsstempler og sikker byggejobb (0.6.2, 01.12.2026)
- **Ny konto krever invitasjonskoden fra Tor.** Hashen ligger i `vaner_oppsett.invitasjonskode_sha256`. Ny kode: Claude lager en og legger inn hashen. Testkontoene er slettet.
- **To telefoner:** hver vane, rutine og dag har et tidsstempel (`tider` i JSON-en). Har begge telefonene endret det samme, vinner den nyeste endringen.
- **Byggejobben («Vaner → Claude») er delt i to:** Claude jobber uten skrivetilgang og leverer en patch. Neste jobb (uten Claude) pusher bare hvis patchen holder seg innenfor `vaner-android/` (ikke `agent/` eller `supabase/`), bygger og sender svaret til Elisabeth når bygget er grønt. Elisabeth kan fortsatt be om hva som helst i Vaner.
