# Regler for Claude i dette repoet

Svar alltid på norsk. Eieren er Tor Sparhell. GitHub-kontoen er hans private `torsparhell` (het tidligere `kasserer-oslo-forening`; byttet navn 29.11.2026). Nettsidene ligger på `torsparhell.github.io/kal-pdabl66y/`.

**Før du lager, endrer eller pusher noe i en app: les også app-reglene i databasen** – `select tekst from config where id='chat-apper'` (Supabase-prosjektet `oqdjxiokzjepznvhbvkn`). De er skilt ut fra chat-reglene 12.12.2026.

**Start slik (Tor 18.12.2026):** kjør `python3 .github/scripts/start.py <app>` og les det den skriver. Den sier hva du skal lese for akkurat denne oppgaven og skriver ut «GJELDER NÅ» for appen, klippet ordrett fra designfilene. Synes endringen ikke på skjermen (ren retting i logikk, synk, database eller bygg), trenger du ikke `design/IOS-DESIGNREGLER.md`, `design/TORS-SMAK.md` eller resten av appens designfiler. Er du usikker: les dem. Det chatter leser ved oppstart har tegngrenser (`design/start-tak.json`, `config_tak` i databasen) – går en over, flytt tekst ordrett og legg igjen en peker; kutt aldri Tors regler og øk ikke taket uten hans ja.

Flere Claude-chatter jobber i dette repoet samtidig, gjerne én per app. Jobb bare i mappene til appen du har fått i oppgave. Endre ikke fellesting (se under) uten at Tor har bedt om det.

## Hva som ligger her
| App | iOS-mappe | Nettside (GitHub Pages) | Workflow | Bundle-ID |
|---|---|---|---|---|
| Gjøreliste | `gjoreliste-ios/` | `gjoreliste/` | `gjoreliste-ios.yml` | `no.sparhell.gjoreliste` (+ `.widgets`) |
| Jobb | `jobb-ios/` | – | `jobb-ios.yml` | `no.sparhell.jobb` |
| Almanakk (kalender) | `almanakk-ios/` | – | `almanakk-ios.yml` | `no.sparhell.almanakk` |
| Brev (e-post) | `brev-ios/` | `brev/` | `brev-ios.yml` | `no.sparhell.brev` |
| Budsjett | `budsjett-ios/` | – | `budsjett-ios.yml` | `no.sparhell.budsjett` |
| Hjem (hjem-hub) | `hjem-ios/` | `hjem/` | `hjem-ios.yml` | `no.sparhell.hjem` |
| Møter (sakspapirer) | `mote-ios/` | – | `mote-ios.yml` | `no.sparhell.mote` |
| Regnskap (foreningens Fiken) | `regnskap-ios/` | – | `regnskap-ios.yml` | `no.sparhell.regnskap` |
| Løft (Tors treningsapp med coach, fra 15.12.2026 – ikke Elisabeths `loft-android/`) | `loft-ios/` | – | `loft-ios.yml` | `no.sparhell.loft` |
| Ro (Safari-utvidelse for roligere lesing, fra 15.12.2026 – egen app, ikke Chrome-utvidelsen) | `ro-ios/` | – | `ro-ios.yml` | `no.sparhell.ro` (+ `.utvidelse`) |
| Handle (delt dagligvareliste, fra 21.12.2026; lista i `felles/Handle/`; Mac i `handle-mac/`, workflow `handle-mac.yml`; Android i `handle-android/`, APK-release `handle-android`) | `handle-ios/` | – | `handle-ios.yml` | `no.sparhell.handle` |
| Spill (fra 22.12.2026; **eier spillene i `felles/Pausespill/`**, Gjøreliste henter dem derfra; Mac i `spill-mac/`, workflow `spill-mac.yml`) | `spill-ios/` | – | `spill-ios.yml` | `no.sparhell.spill` |
| Mat (Tors matlogg; Elisabeths er `mat-android/`, Edge `mat` felles) | `mat-ios/` | – | `mat-ios.yml` | `no.sparhell.mat` |
| Lokal KI (chat mot Tors PC, fra 26.12.2026; Mac i `ny1-mac/`) | `ny1-ios/` | – | `ny1-ios.yml` | `no.sparhell.ny1` (+ `.widgets`, `.del`) |
| Moonbum (strømming fra Sunshine, fork av VoidLink) | kode i forken `torsparhell/VoidLink-previously-moonlight-zwm` (grenen `tor`), her bare `voidlink-ios/` | – | `voidlink-ios.yml` | `no.sparhell.moonbum` |

Hjem har også en Android-app i `hjem-android/` (workflow `hjem-android.yml`, APK som GitHub-release `hjem-android`).
Regnskap har også en Mac-app i `regnskap-mac/` (workflow `regnskap-mac.yml`, samme bundle-ID, fra 12.12.2026). Den deler **alle skjermene** med iPhone-appen (`regnskap-ios/Regnskap/` og `felles/Regnskap/`) – bruk broene i `regnskap-ios/Regnskap/Plattform.swift` (`.soyleTopp`, `.soyleBunn`, `tittelInline()`, `tastatur()`, `PlattformBilde`), ikke `.topBarTrailing`, `.bottomBar`, `keyboardType` eller `UIImage` direkte, ellers stopper Mac-bygget. Se `regnskap-mac/README.md`.
Brev har også en Windows-app i `brev-windows/` (C#, ingen felles kode med Apple): les `brev-windows/README.md` og `DESIGN.md` først. **Windows bygges i batcher (Tor 13.12.2026):** før endringer i Brev iPhone/Mac i tabellen `brev_windows_venter`, ikke bygg dem i Windows samtidig.
**FROSSET (Tor 26.12.2026):** Gjøremål, Budsjett og Almanakk for Windows og `windows-felles/` endres bare når Tor uttrykkelig ber om det. Les README der: unntak.
Hjem har også en Mac-app i `hjem-mac/` (workflow `hjem-mac.yml`, samme bundle-ID). Den deler `API`, `Models`, `Store` og `Vaer` i `hjem-ios/Hjem/` med iPhone-appen – hold dem plattformnøytrale (`#if os(iOS)` rundt UIKit og WidgetKit).
Gjøreliste har også en Mac-app i `gjoreliste-mac/` (workflow `gjoreliste-mac.yml`, samme bundle-ID). Den deler `API`, `Ko`, `Score`, `Store` og `Shared/` med iPhone-appen – hold dem plattformnøytrale (`Haptikk` i stedet for UIKit-kall).
Jobb har også en Android-app i `jobb-android/` (workflow `jobb-android.yml`, APK som GitHub-release `jobb-android`). Den bruker skriptene i `jobb-ios/Jobb/Scripts` direkte.

**Chrome-utvidelsen «Tors verktøy»** (fra 11.12.2026) ligger i `chrome/`: én felles utvidelse med alle Tors Chrome-verktøy som moduler. Push til `chrome/` laster opp til Chrome Web Store via `chrome.yml`. Øk `version` i `chrome/manifest.json` ved hver endring. Se `chrome/README.md`.

Vaner (habittracker for Elisabeth) er bare Android: `vaner-android/`. **Skal du endre Vaner: les `vaner-android/REGLER.md` først** (patchnotes, kvalitetssjekk, aldri fortelle om nye funksjoner før de er installert).

**Elisabeths data er hellige (Tor 30.11.2026):** Vis aldri Tor (eller andre) noe av Elisabeths data i Vaner: vaner, avkryssinger, chatmeldinger, skjermbilder eller e-post. Les ikke `vaner_data` eller tekst/bilde i `vaner_meldinger` for å vise det til Tor. Vil Tor se hvordan appen ser ut, bruk skjermbildene med oppdiktede data fra workflowen `vaner-skjermbilder.yml` (release `vaner-skjermbilder`, testen `vaner-android/app/src/test/.../Skjermbilder.kt`).

Turnusfilene (R27, .ics) er fjernet fra repoet 01.12.2026 (Tor). Legg aldri turnuser, vaktplaner eller andre jobbdata i repoet – det er offentlig.

**Alltid lik funksjon og design på tvers av plattformene (Tor 2.12.2026, gjelder alle appene):** Har en app flere utgaver (iPhone, Mac, nettside/artefakt, Android), skal de alltid ha de samme funksjonene og det samme designet, tilpasset plattformen (sidemeny og hurtigtaster på Mac, én ting om gangen på telefon). Bygger du noe i én utgave, bygger du det i de andre i samme omgang, eller sier tydelig fra til Tor hva som mangler og hvorfor. Mangler du ser i en utgave, skal du rette uten å bli bedt om det.

**Gjøreliste: iPhone-appen og nettsiden skal alltid være like** i funksjoner og design (Tor 29.11.2026). Endrer du den ene, endrer du den andre i samme omgang.

**Møter: iPhone-appen, Mac-appen og artefakten «Møter» (claude.ai/artifact/EgYcfrGUB6pGZi5CY688ns) skal alltid være like i funksjoner og design** (Tor 2.12.2026): saksliste, program med tider, standpunkt, notater, dokumenter, opptak og referat under saken, «Claude følger med» osv. Artefakten skal se ut som appen (Apples grupperte lister, systemskrift, systemfarger, appens indigo). Endrer du én, endrer du de andre i samme omgang. Kilden til artefakten ligger i `mote-web/artefakt.html`. Publiser aldri artefakten mens Tor tar opp med den.

## Felles kode (`felles/`, fra 3.12.2026)
Kode som flere apper trenger (krasjrapporter, Google-innlogging, Yr – etter hvert kalender, Supabase, gjøremål og poeng) ligger i Swift-pakken `felles/`. **Les `felles/README.md` før du endrer noe der.** Endringer i `felles/` bygger alle appene som bruker den. Lag ikke nye kopier av kode som finnes i `felles/` – bruk pakken. Ser du kode som er kopiert mellom apper, foreslå å flytte den hit.

## Fellesting – ikke endre uten at Tor ber om det
- **Bundle-ID-er.** De er registrert hos Apple og koblet til appene i App Store Connect, og de kan ikke endres der. En ny ID betyr at Tor må lage appen på nytt.
- **`.github/workflows/`** for andre apper enn din egen.
- **Supabase-skjemaet** for tabeller du ikke eier, og `config`-radene `instruks`, `fakta`, `arshjul` og `tody-token-sha256`.
- **`DEVELOPMENT_TEAM = 58JTXHRBED`** og `CODE_SIGN_STYLE = Automatic`.

## Ikke endre etablert design uten å spørre (Tor 30.11.2026, gjelder alle prosjektene)
Endre aldri etablert design, meny, navigasjon eller oppsett som Tor ikke har bedt om å få endret. Gjør bare det Tor ber om. Ser du et problem som gjør at noe etablert bør endres, så si fra og spør Tor først, før du endrer det.

## Aldri samme side eller funksjon to ganger (Tor 7.12.2026, gjelder alle appene)
Lag aldri samme funksjon eller side to ganger i en app – særlig ikke med ulikt design. Gjør to knapper det samme (for eksempel «bokfør kjøp» fra Innboks, kurssiden og en banklinje), skal begge åpne **den samme siden**, med de samme feltene og det samme designet. Før du lager en ny side: søk i appen etter en som gjør det samme, og bruk den (utvid den heller med det som mangler). Finner du to sider som gjør det samme, si fra til Tor og slå dem sammen (skisse først når det endrer en etablert side).

## Designregler for iPhone Duo – SKAL følges (Tor 30.11.2026)
Tor bruker **iPhone Duo**. Før du endrer noe som synes på skjermen i en iOS-app, les (se «Start slik» øverst):
1. `design/IOS-DESIGNREGLER.md` – felles regler for alle iOS-appene (søylen til høyre, den lave ytre skjermen, den indre skjermen, følelse og flyt, ikoner og widgeter).
2. `<app>-ios/DESIGN.md` – beslutninger Tor har tatt for akkurat den appen (for eksempel hvor knappene skal stå). Regnskap og Brev: `DESIGN.md` har reglene for hele appen og en innholdsliste; les så bare `DESIGN-<del>.md` for skjermen du endrer. Regnskap, Brev, Møter og (fra 18.12.2026) Gjøreliste, Almanakk og Jobb har **«GJELDER NÅ» øverst** i hver designfil (12.12.2026): les det først – historikken under er bare bakgrunn. Tar Tor en ny beslutning: ny seksjon nederst OG rett punktet i «GJELDER NÅ» i samme push, ellers blir sammendraget feil.
3. `design/TORS-SMAK.md` – de ti tingene Tor faktisk klager på når en skjerm er ferdig, forbildet for hver app, og testen før du sier «ferdig» (7.12.2026). Ny skjerm eller redesign: vis en skisse i chatten og la Tor velge før du skriver kode.

Viktigst: bruk systemets `NavigationStack`/`TabView`/`.toolbar` så knappene havner i søylen til høyre, lag aldri egne linjer øverst eller nederst, lag-ny-knappen nederst i søylen, og stopp/slett aldri der tommelen hviler.

**Gjelder bare når du lager eller endrer apper** (ikke vanlige chatter om andre ting):
- **Også når Tor ber om redesign**, skal du holde deg til designreglene og appens `DESIGN.md`. Redesign betyr å forbedre innenfor det etablerte designspråket, ikke å lage et nytt.
- **Vil du bryte en regel**, må du spørre Tor først og forklare hvorfor det bryter med det etablerte designet, men likevel er bedre. Får du ja, oppdaterer du reglene (og `DESIGN.md`) i samme omgang, så neste chat følger det nye.
- **Ny app:** lag `<app>-ios/DESIGN.md` med en gang, med Tors valg for appen, og følg `design/IOS-DESIGNREGLER.md` fra start.

**Designsjekken** (`.github/scripts/design-sjekk.py`) kjøres først i hvert iOS-bygg (og i Brev Mac og Windows: `brev-mac`, `brev-windows`, bare ellipser) og stopper bygget hvis kjente brudd øker. Kjør den lokalt før du pusher: `python3 .github/scripts/design-sjekk.py <app>-ios`. Øk aldri grunnlinja (`design/sjekk-grunnlinje.json`) for å få et bygg gjennom.

**Alle designendringer føres i `design/ENDRINGSLOGG.md`**, så Tor kan gå tilbake. Utgangspunktet før redesignet ligger i grenen `design-for-2026-11-30`.

## Appene skal føles som Apples egne apper
Oppførselen, ikke bare utseendet: systemets egne komponenter (`NavigationStack`, `List`, `swipeActions`, `sheet`, `.searchable`, `.refreshable`), systemskrift og systemfarger, ingen hjemmelagde etterligninger, angre-boble i stedet for risting, alle innstillinger i appen. Brev er UIKit – fortsett i UIKit der. **Hele regelen står i `design/IOS-DESIGNREGLER.md` punkt 9 – les den før du lager eller endrer en skjerm.** Skriv ikke om skjermer som ikke er en del av oppgaven.

## Innlogging skal synes, særlig på Mac (Tor 2.12.2026, gjelder all utvikling)
Trenger en app en innlogging for å virke fullt ut (for eksempel gjøreliste-kontoen for regler, filtre, synk eller gjøremål), skal det vises tydelig i hovedvinduet, aldri bare gjemt i Innstillinger. Ved oppstart: be om innlogging med en gang hvis den mangler, og forklar kort hva som ikke virker uten. Så lenge den mangler: en fast, synlig linje med «Logg inn …» (på Mac nederst i sidemenyen). Appen virker ellers som før.

## Bygg og TestFlight
Alle regler om bygg, TestFlight, Xcode-versjon, maskinvalg, MacBooken som byggemaskin og signering står i **`BYGG.md`** (les den når et bygg feiler eller du lager ny app/workflow).

**Før hver push av appkode – to kommandoer, ikke hukommelse (12.12.2026):**
```
python3 .github/scripts/design-sjekk.py <app>-ios
python3 .github/scripts/feil-sjekk.py --nye <app> --bestilt "<det Tor skrev, ordrett>" [--skisse "<det Tor valgte>"]
```
**Push med ett skript (Tor 25.12.2026):** commit, så `python3 .github/scripts/send.py <app> … --bestilt "<Tors ord>" --punkter "…"`: de to over + prøvebygg, pusher bare når alt er grønt.
**Synes endringen i en iPhone-app:** se den først (`skjermbilder.py start <app>-ios`, se toppen av `skjermbilder-ios.yml`; Code: simulatoren på Macen).
**Er Tor i møte** (kalenderen, `mote_moter`): `[ikke-mac]` i commit-meldingen.

Den siste **stopper** (exit 1) når bestillingen mangler eller er et spørsmål (et spørsmål fra Tor er aldri en bestilling – svar og spør), og når endringen har en ny skjerm eller ny flyt uten at Tor har valgt en tegnet skisse (aldri ASCII). Den skriver også ut hvilke apper som bygger, målt byggetid og når påminnelsen skal settes. Følg det den skriver.
Den stopper også når parentesene i en fil du har endret ikke går opp (koden kompileres ikke her), og varsler om det åpenbare som mangler (se «Det åpenbare» i `design/TORS-SMAK.md`). «Kan jeg få …?» og «Kan du …?» er bestillinger.
**Si bare det du har sett (12.12.2026):** ikke «pushet», «virker» eller «er fakturert» uten å ha sjekket `git log origin/main`, koden eller raden i denne chatten. Ellers: «ikke sjekket».
**Prøvebygg før push (Tor 18.12.2026):** `send.py` kjører `prove.py` for deg; vent på svaret (1–3 min, lov å vente her). Rødt: rett og kjør igjen. Grønt: push til main. Se `BYGG.md` «Prøvebygg før push».
**Apples dagstak (22.12.2026):** «Venter på Apple/samling» er ikke en feil; køen sender selv. Se `BYGG.md` «Opplastinger til Apple».
**Etter push: avslutt svaret.** Aldri `sleep`, løkke eller gjentatte statussjekker – heller ikke når bygget blir avbrutt av en annen chats push. Sett ÉN `send_later` som kjører `python3 .github/scripts/bygg-status.py <app>`; den sier om bygget er ferdig, hva som feilet, og linja `Byggemaskin: …` som du viser Tor. **Si aldri hvor det bygges uten den linja.**
**Én sjekk per chat (Tor 15.12.2026):** din ene `send_later` følger det nyeste bygget, også når en annen chat har pushet oppå deg – ingen ekstra «stille sjekker», ingen påminnelser i andre chatter. Grønt og ikke din push: si ingenting. Feilet i dine filer: rett, push og si fra. Se `BYGG.md` «Én sjekk per chat».

## Feiljakt (Tor 4.12.2026)
**Kodegjennomgang** (når Tor ber om gjennomgang av koden, sikkerhet, design eller funksjoner): les `GJENNOMGANG.md` først. Den leser bare det som er nytt siden sist.

Typene av feil Tor har møtt (hakking, treg lukking, ting som mangler eller vises feil, knapper som forsvinner) og mønstrene som gir dem står i **`FEILJAKT.md`**. Kjør `python3 .github/scripts/feil-sjekk.py --nye <app>` før du pusher, og rett nye treff eller forklar dem. Vakta i databasen (`feiljakt_vakt`, hver natt) og en planlagt oppgave (onsdag og søndag) går gjennom det som er nytt.

## Supabase
Alle appene bruker prosjektet `gjoreliste` (`oqdjxiokzjepznvhbvkn`). Bruk koblingen **«Supabase uten masing»** og spør ikke Tor før du endrer databasen – angre/backup er sikkerhetsnettet. Nye tabeller: RLS med `owner_all`. Ny databasefunksjon appen kaller: `grant execute … to authenticated` (lukket ellers). Bare *publishable*-nøkkelen i appene. Edge-funksjoner: kilden i repoet er fasit, og en push legger dem ut. **Skal du endre tabeller, funksjoner eller Edge-funksjoner: les `supabase/README.md` først** (tabeller, angre og backup, endringslogg, utlegging, det automatikken stopper).

## Sikkerhet – repoet er offentlig
- Ingen API-nøkler, passord, tokens, private nøkler eller personopplysninger i koden eller i commit-meldinger. Hemmeligheter ligger i GitHub Secrets, Supabase eller i appens nøkkelring.
- Nøkler Tor selv skriver inn i en app (for eksempel Gemini), lagres i nøkkelringen på telefonen, ikke i repoet.

## Commits
- Én app per commit når det går. Start meldingen med appens navn, for eksempel «Referat iOS: …».
- Hent siste versjon (`git pull --rebase`) rett før du pusher, siden andre chatter pusher til `main` samtidig.
- Oppdater appens `README.md` når noe Tor må vite endrer seg.
