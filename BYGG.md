# Bygg, TestFlight og byggemaskinen

Flyttet hit fra CLAUDE.md 3.12.2026 (Tor), så chatter som ikke bygger slipper å lese det. **Les denne fila når et bygg feiler eller du lager ny app/workflow.** Det som gjelder før hver push, står i `CLAUDE.md` (`send.py`).

**Prøveuke 2.–9.1.2027 (Tor): bare MacBooken.** Bryteren `BARE_MACBOOK = True` i `.github/scripts/maskinmodell.py` går foran alt om maskinvalg under: Apple-bygg, prøvebygg og skjermbilder går alltid på MacBooken og venter i kø når den er av. Ingen Mac-vakt. GitHub-Mac bare når Tor i et møte velger det. Snus med `False`. Se øverst i `BYGG-MACBOOK.md`.

## Bygg og TestFlight
- Hver app har en workflow som bygger og sender til TestFlight når noe i appens mappe endres på `main`. Den kan også kjøres manuelt (Actions → Run workflow).
- **Ett felles byggeoppsett (Tor 28.12.2026):** alt som er likt for Apple-appene, står i `.github/workflows/felles-apple.yml` (maskinvalg, Mac-vakt, Xcode, mellomlagring, kompilering, arkiv, opplasting, rydding). Appens egen fil (`<app>-ios.yml` / `<app>-mac.yml`) har bare navn, `paths`, `concurrency`, og under `with:` det som er eget: `prosjekt`, `scheme`, `plattform`, og ved behov `for_bygg` (prøver, Secrets.swift), `registrer` (bundle-ID-er), `etter_arkiv` (rettighetene inn i arkivet), `watchos`, `kompiler_forst`, `arkiv_to_forsok`, `arkiv_profiler`, `lokal_signering` (Gjøreliste iOS) og `sjekk_asc` (reservene). Feltene er forklart øverst i `felles-apple.yml`. **Rett det som gjelder alle, ÉN gang der – aldri i 28 filer.** En endring i `felles-apple.yml` starter ingen bygg av seg selv (ellers bygget alle appene): endre en kommentar i én apps fil i samme push (for eksempel reserven `ny1-ios.yml`), så bygger den og viser om oppsettet virker. Hos GitHub heter jobbene nå «bygg / velg-maskin», «bygg / mac-vakt» og «bygg / testflight» (`bygg-status.py` tåler begge). I de egne skriptene (`for_bygg`, `registrer`, `etter_arkiv`) virker ikke `${{ secrets.… }}`; nøklene de trenger, settes som miljø i det felles oppsettet. Voidlink og skjermbildene har egne oppsett.
- **Byggemaskin:** Det felles oppsettet starter med jobben `velg-maskin` (på `ubuntu-latest`), som kjører `.github/scripts/velg-maskin.py`: bygget går dit det blir ferdig først, MacBooken (se under) eller GitHub sin `xcode-27`. Regnestykket (`maskinmodell.py`, 22.12.2026) bruker målt tid per app og maskin, køen på Macen og den faktiske køen hos GitHub. Et prøvebygg kan deles mellom maskinene. Apple krever iOS 27 SDK fra april 2027, og `macos-26` har bare Xcode 26.6.
- **Xcode-versjon (Tor 2.12.2026):** Xcode 27.1 eller nyere, aldri beta. Steget «Velg Xcode» velger den nyeste ikke-beta Xcode på maskinen som er 27.1 eller høyere (via `DEVELOPER_DIR`, ikke `sudo xcode-select`, så det virker på Macen), skriver valgt Xcode- og SDK-versjon i loggen, og stopper bare hvis ingen slik finnes eller iOS SDK er under 27.1.
- Signering skjer automatisk med App Store Connect-nøkkelen. Hemmelighetene er felles: `APPLE_TEAM_ID`, `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_KEY_P8`.
- Byggnummeret settes fra `github.run_number`. Endre `MARKETING_VERSION` ved en ny versjon.
- Legg `ITSAppUsesNonExemptEncryption = NO` i Info.plist (appene bruker bare HTTPS).
- **Ny app til Tor: bruk reserven først** (Tor 23.12.2026). En tom app for iPhone og Mac ligger klar (`reserve.py status`). Bytt navn (`App.xcconfig`), `Delt/Start.swift`, ikon, farge og `DESIGN.md` etter `ny<N>-ios/README.md`, og navnet i App Store Connect. Mappe, workflow og bundle-ID beholdes. Rett etterpå: `python3 .github/scripts/reserve.py lag` lager neste. Finnes ingen ledig:
- **Ny app:** kopier en kort Apple-workflow (for eksempel `spill-ios.yml` og `spill-mac.yml`) og bytt navn, `paths`, `concurrency.group` og feltene under `with:` (`app`, `prosjekt`, `scheme` og appens egne skript). Selve byggeoppsettet kopieres aldri: det er `felles-apple.yml`. Første bygg registrerer bundle-ID-en, men opplastingen feiler med «Error Downloading App Information» til Tor har laget appen i App Store Connect med nøyaktig samme bundle-ID. Bekreft bundle-ID-en med Tor før han lager den.
- **Utviklersertifikater ryddes bare når bygget selv har laget dem** (aldri Distribution, aldri Tors egne). Hele regelen: `.github/scripts/SIGNERING.md` – les den når du lager en ny workflow eller noe med sertifikater feiler.
- **Tilgang for `GITHUB_TOKEN`** (gjennomgang 12.12.2026): alle workflows har `permissions:`. Apple-workflowene: `contents: read` øverst, `contents: read` + `actions: write` på byggejobben (byggemerkene) og på `mac-vakt` (starter bygget på nytt). Voidlink bygger fremmed kode og har bare `actions: read`. Release-workflowene (Android) har `contents: write`. Ny workflow: begynn med `contents: read` og legg bare til det jobben faktisk trenger.
- **Følge med på bygg uten token** (repoet er offentlig): `https://api.github.com/repos/torsparhell/kal-pdabl66y/actions/runs?per_page=10`, og `…/actions/jobs/<job-id>/logs` for logger.

## Bygg smartere, og ikke vent på bygget (Tor 1.12.2026, gjelder alle app-chatter)
1. **Mellomlagring:** Apple-workflowene bruker `actions/cache` for Swift-pakker (`~/Library/Caches/org.swift.swiftpm`) og DerivedData (med `SourcePackages`), med nøkkel ut fra appens mappe, `Package.resolved` og Xcode-versjonen. Bare på GitHub-maskiner; Macen beholder DerivedData lokalt. Mellomlagre aldri arkiv, profiler eller signerte filer (`ArchiveIntermediates` er utelatt).
2. **Bygg bare det som er endret:** `paths` dekker bare appens egne mapper, delte mapper den faktisk bruker, og sin egen workflow-fil. `"!**/*.md"` gjør at endringer bare i dokumentasjon ikke bygger, og `design/` er ikke med. Brev: endringer i de delte mappene (`brev-ios/Brev/Models`, `Services`, `Theme.swift`) bygger både iOS og Mac; ellers bygger `brev-ios/` bare iOS og `brev-mac/` bare Mac.
3. **Samtidig, og bare siste push:** iOS og Mac er egne workflows som kjører samtidig. `concurrency` med `cancel-in-progress: true` gjør at et nytt push avbryter et eldre bygg av samme app. Et avbrutt bygg er ikke en feil.
4. **Ikke vent på bygget:** Push og avslutt svaret, så chatten er ledig for Tor. Sett ÉN påminnelse til chatten selv med `send_later` som kjører `python3 .github/scripts/bygg-status.py <app> [<app> …]` (12.12.2026). Skriptet sjekker én gang og sier hva du gjør nå: ferdig, ikke ferdig (hvor mange minutter neste påminnelse skal settes til), avbrutt eller feilet (med feilutdraget). Feilet det: rett, push og sett ny påminnelse. Vent aldri med `sleep`-løkker eller gjentatte statussjekker – **heller ikke når bygget blir avbrutt (cancelled) fordi en annen chat pushet** (7.12.2026: en chat sto og sjekket i 30 min). Etter tre mislykkede forsøk på samme feil: stopp og si fra til Tor.
   - **Hvor lenge og når:** `feil-sjekk.py --nye <app>` skriver før push ut målt byggetid og hvor mange minutter påminnelsen skal settes til. Bruk det tallet.
   - **Tidspunkt for påminnelsen (Tor 3.12.2026):** bruk målt byggetid, ikke en fast tommelfingerregel. Slå opp siste vellykkede kjøring av samme workflow (`…/actions/workflows/<app>.yml/runs?status=success&per_page=1`, `updated_at` minus `run_started_at`) og sett påminnelsen til den tiden **pluss 1 minutt**. Bygger flere apper samtidig (endring i delt kode), legg til ca. 3 minutter. Finner du ingen tidligere kjøring: 8 minutter. (Måling 3.12.2026: vellykkede bygg tok 3–8 min, feil stoppet etter 1–4 min, men faste 12-minutters påminnelser kom i snitt 5–6 min for sent og fant feil opptil 13 min for sent.)
   - **En annen chat har pushet oppå deg:** din ene sjekk følger det nyeste bygget (se «Én sjekk per chat» under). Ingen ekstra «stille sjekker».
   - **Ikke ferdig ved sjekken:** sett neste påminnelse til gjenstående forventet tid, **minst 8 min** (`bygg-status.py` regner det ut). Andre gang ikke ferdig: om 15 min. Tredje gang: én kort linje til Tor, og stopp.
   - **Ingen ekstra tidlig sjekk** for delt kode (fjernet 15.12.2026) – hver sjekk vekker en chat og gir Tor en blå prikk.
   - **Les bare feilutdraget, ikke hele loggen** (Tor 3.12.2026 – sparer kvote): Når et bygg feiler, lager steget «Feilsammendrag» (`.github/scripts/feilsammendrag.py`) én annotasjon per feil med fil og linje. Les dem først: `https://api.github.com/repos/torsparhell/kal-pdabl66y/check-runs/<job-id>/annotations` (job-id fra `…/actions/runs/<run-id>/jobs`, der `steps[].conclusion` også viser hvilket steg som feilet). Hent hele loggen (`…/actions/jobs/<job-id>/logs`) bare når annotasjonene ikke forklarer feilen, og les da bare relevante linjer (f.eks. `grep -n "error"` eller halen), aldri hele loggen inn i chatten.
   - Nye workflows skal ha samme steg: `tee "$RUNNER_TEMP/build.log"` på kompileringen og `Feilsammendrag` med `if: failure()` før «Lagre logger ved feil».
   - Nye ønsker mens et bygg går: begynn med en gang, og ta med flere ønsker i samme push når de kommer tett.
   - Påminnelser sjekker alltid **siste** bygg for appen (det gjør `bygg-status.py`). Er det ikke ferdig, sett én ny. Sletting av gamle påminnelser (`delete_trigger`) blir ofte avvist – prøv én gang, og la den ellers stå: når den vekker chatten, kjører den bare `bygg-status.py`, ser at siste bygg er ferdig og svarer ingenting.
   - Si fra til Tor bare når en versjon er i TestFlight eller noe trenger ham, kort, med versjonsnummer.

## Opplastinger til Apple (Tor 22.12.2026)
Apple stopper **hele kontoen** i et døgn ved ca. 150 opplastinger siste 24 timer (7.12, 12.12, 22.12). Alle Apple-byggene spør derfor `.github/scripts/opplasting.py` rett før opplastingen. Tallene: `python3 .github/scripts/opplasting.py status` (vises også før push).
- **Vanlig dag:** hver push laster opp med en gang. «Feilregister» samler som før.
- **Samling** (kodegjennomgang, eller av seg selv over 80): høyst én opplasting per utgave per time, nyeste kode vinner. Bryter: `opplasting.py samling på` / `samling av` (av seg selv etter et døgn). Agenter pusher med `[skip ci]` etter grønt prøvebygg og starter aldri opplastinger; hovedchatten sender samlet.
- **Over 110:** bare det Tor har bestilt (`[bestilt]` i commit-meldingen, også når det ikke er den siste commiten i pushen) eller som haster (`[haster]`), eller et bygg startet for hånd.
- **Apple sier stopp:** kjøringen blir grønn med «Venter på Apple». Ikke rett, push eller start på nytt. Køen (`opplasting-ko.yml`) bygger og prøver én utgave i timen, og sender resten når den går gjennom.
- Koden kompileres alltid. Feiler sperren, lastes det opp som før. Elisabeths apper er ikke med (Google). Endrer du reglene: `opplasting.py --selvtest`.

## Det som går av seg selv etter en push (25.12.2026)
- **Fant ikke GitHub noen maskin** («not acquired by Runner»), starter `bygg-igjen.yml` Tors Apple-bygg igjen (hver halve time, høyst to ganger). Ikke en feil i koden.
- **Chrome-utvidelsen:** har Google forrige versjon til gjennomgang, prøver `chrome.yml` igjen hver 4. time. Grønt bygg er ikke det samme som lastet opp: `bygg-status.py chrome` sier hva som skjedde.
- **Edge-funksjoner:** `edge-utlegg.yml` kjører `tester/edge` først (røde tester = ingenting lagt ut) og sammenligner med forrige vellykkede utlegging. «Kontroll» (Run workflow uten navn) blir rød når noe er ulikt.

## Prøvebygg før push (Tor 18.12.2026: «sett opp prøvebuilds for alt mac og iphone»; Android fra 25.12.2026)
`send.py` kjører prøvebygget for deg. Android kompileres (debug, uten nøkler) på GitHub.
Kodefeil i iPhone- og Mac-appene ble først funnet etter et helt bygg (10–20 min per runde). Nå kompileres endringen først:
1. Commit endringen som vanlig, og kjør **`python3 .github/scripts/prove.py`** i stedet for å pushe til `main`.
2. Skriptet pusher til grenen `prove/<commit>`. Workflowen `provebygg.yml` kompilerer bare appene endringen berører (samme `paths:` som appenes egne workflows, se `prove-plan.py`), **uten signering, pakking eller TestFlight**, på MacBooken eller GitHub (samme `velg-maskin.py`), og sletter grenen etterpå.
3. **Her er det lov å vente** – prøvebygget tar 1–3 minutter og er hele poenget. Skriptet venter selv (høyst 25 min; `--svar` leser svaret for samme commit uten nytt prøvebygg; avbrutt av kø er ikke rødt) og skriver ✓ eller ✗ med kompilatorfeilene (fil:linje).
4. **✗:** rett, commit, kjør `prove.py` igjen. Aldri push til main med rødt prøvebygg. **✓ eller «ingen app berørt»:** `git pull --rebase origin main`, push til main med `send.py`, som øker versjonen (Tor 27.12.2026: hvert bygg får nytt nummer; `--stor` ved noe stort nytt), og sett ÉN `send_later` som før (signering og opplasting kan fortsatt feile).
5. **Ikke ferdig innen tiden** (Macen opptatt) eller grenen kunne ikke pushes: push til main som før.
6. I møter (prøveuka fra 2.1.2027): prøvebygget kompilerer ikke; `send.py` stopper og ber deg spørre Tor, og svaret gis med `--mote macbook|vent|github`. `[ikke-mac]` virker ikke nå (`BYGG-MACBOOK.md` øverst). Har Tor sagt at alt skal bygges på MacBooken: `[bare-mac]`, så flyttes ingenting til GitHub (30.12.2026). `send.py` tar merket med i versjonscommiten.
7. **Tester (Tor 22.12.2026):** prøvebygget kjører også testene av regnereglene i det du har endret (`tester/`; Edge på Linux). Rødt: rett koden, aldri testen, med mindre Tor har endret regelen. Retter du en regnefeil, legg til en test som er rød uten rettingen.
8. **Hjemme (28.12.2026):** etter pushen av `hjem-ios` starter `send.py` prøven `hjem-ipad.py`, som går ved siden av (rundt 30 min) og ikke holder versjonen igjen («Send først, prøv ved siden av»). Den kjører den ekte appen i **Release** på iPad- og iPhone Duo-simulator: alle flisene Swift tegner i alle mål med 0, 1, 2 og 24 oppdiktede rader, begge veggene, låst og åpen, liggende og stående, åpen i fem minutter. Les svaret med `hjem-ipad.py --svar`; ved krasj står hele stakken med navn i jobbloggen. Ny flistype eller datakilde: legg oppdiktede data for den i `.github/veggprove/Start.swift`. 0.8.0 krasjet på iPaden fordi bare iPhone og tomme data var prøvd.
9. Moonbum (`voidlink-ios`) og Brev for Windows prøvebygges ikke her (Moonbums kode ligger i forken; Windows har sitt eget bygg).

## Send først, prøv ved siden av (Tor 28.12.2026)
Tor vil ha nye versjoner kjapt og heller teste selv enn å vente på prøver. **Grensen er 5 minutter:** tar prøvene etter prøvebygget lenger enn det (simulator, gjennomgang, lange kjøringer), send versjonen med en gang prøvebygget er grønt, og la prøvene gå videre.
1. **Si det før han installerer:** «Prøvene går fortsatt, den kan krasje», hva som ikke er prøvd, og hvilken versjon han går tilbake til i TestFlight.
2. **Følg opp i samme chat:** grønt: én linje. Rødt: si straks hva han ikke skal bruke, rett, og send ny versjon.
3. **Vent likevel på prøvene når feilen ikke kan angres ved å gå tilbake til forrige versjon:** data kan slettes eller overskrives (også synk og nytt lagringsformat), noe sendes eller betales, sikkerhet og innlogging, bil/lås/hus, eller Edge/database som den gamle appen også bruker. Si da hvorfor det venter.
4. Gjelder Tors egne apper, ikke Elisabeths eller andres. Prøvebygget og sjekkene i `send.py` hoppes aldri over.

## Én sjekk per chat, ingen dørklokke (Tor 15.12.2026)
Bakgrunn: 15.12.2026 gikk det 28 byggesjekker på én time for to–tre push (hver chat sjekket selv, ofte hvert 2.–3. minutt). Dørklokke-ordningen samme dag virket ikke: å lage, slå av eller ringe på påminnelser i andre chatter krever godkjenning fra Tor, og han er sjelden i chatten da. Derfor brukes bare det som alltid går uten spørsmål: **én vanlig `send_later` i chatten som pushet.**
1. **Etter push:** ÉN `send_later` med `bygg-status.py <app>`, satt til tallet `feil-sjekk.py` gir. Ingen påminnelser i andre chatter, ingen 24-timers påminnelser, aldri `update_trigger`, `fire_trigger` eller `delete_trigger` på byggesjekker.
2. **Når den går av:** `bygg-status.py` ser på det siste bygget av appen – det har alltid med commiten din, også når en annen chat har pushet oppå.
   - **Grønt:** var siste push din: si kort fra til Tor. Var den en annen chats: si ingenting.
   - **Ikke ferdig, eller avbrutt av en nyere push:** ÉN ny `send_later` (minst 8 min, skriptet regner ut tallet). Tredje gang uten svar: én kort linje til Tor, og stopp.
   - **Feilet i dine filer:** rett, push, ÉN ny `send_later`. **Feilet bare i andres filer:** si ingenting – den chatten har sin egen sjekk og retter sin kode selv.
3. Slik vekkes hver chat med kode i bygget som regel én gang, aldri hvert 2.–3. minutt, og koden rettes fortsatt av chatten som skrev den.

## Android bygges på Windows-PC-en først (Tor 28.12.2026)
GitHub er bare reserve. Les `.github/actions/android-pc/README.md` før du endrer bygget av en Android-app.

## Flere chatter i samme repo samtidig (Tor 3.12.2026)
Etter gjennomgang av byggene 3.12.2026: flytting til delt kode brakk Almanakk og Brev iOS mens andre chatter pushet.
1. **Endrer du delt kode** (`felles/` eller filer flere apper bruker): følg med på byggene til *alle* appene endringen berører, ikke bare din egen, og rett selv det som brekker.
2. **Feiler et bygg på grunn av en fil du ikke har endret** (sjekk `git log` for de siste commitene): ikke rett det selv. Chatten som endret fila har sin egen sjekk og retter det, så ikke to chatter retter det samme samtidig. Si fra til Tor hvis det ikke er rettet innen ca. 20 minutter.
3. **Store flyttinger til delt kode** gjøres helst når ingen andre chatter jobber med de samme appene. Sjekk `git log` først: har andre chatter pushet til appene de siste ca. 15 minuttene, si fra til Tor før du starter.
4. **Høyst to chatter på samme app om gangen**, så byggene rekker å bli ferdige (hvert push avbryter forrige bygg av appen). Ser du at flere jobber med appen, samle endringene i færre push.
5. **Versjonsnummeret** økes først etter `git pull --rebase`, rett før push, ut fra det som ligger på `main` da – aldri før.

## MacBooken som byggemaskin (fra 2.12.2026)
Reglene står i `BYGG-MACBOOK.md`. Les den når et bygg står i kø, går på feil maskin eller feiler på Macen, og før du endrer maskinvalg, signering eller byggetjenestene.
