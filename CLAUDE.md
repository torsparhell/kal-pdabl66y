# Regler for Claude i dette repoet

Svar alltid på norsk. Eieren er Tor Sparhell. GitHub-kontoen er hans private `torsparhell` (het tidligere `kasserer-oslo-forening`; byttet navn 29.11.2026). Nettsidene ligger på `torsparhell.github.io/kal-pdabl66y/`.

Flere Claude-chatter jobber i dette repoet samtidig, gjerne én per app. Jobb bare i mappene til appen du har fått i oppgave. Endre ikke fellesting (se under) uten at Tor har bedt om det.

## Hva som ligger her
| App | iOS-mappe | Nettside (GitHub Pages) | Workflow | Bundle-ID |
|---|---|---|---|---|
| Gjøreliste | `gjoreliste-ios/` | `gjoreliste/` | `gjoreliste-ios.yml` | `no.sparhell.gjoreliste` (+ `.widgets`) |
| Referat (tidl. Møtelogg) | `motelogg-ios/` | `referat/`, `motelogg/` | `referat-ios.yml` | `no.sparhell.motelogg` (+ `.widget`) |
| Jobb | `jobb-ios/` | – | `jobb-ios.yml` | `no.sparhell.jobb` |
| Almanakk (kalender) | `almanakk-ios/` | – | `almanakk-ios.yml` | `no.sparhell.almanakk` |
| Brev (e-post) | `brev-ios/` | `brev/` | `brev-ios.yml` | `no.sparhell.brev` |
| Budsjett | `budsjett-ios/` | – | `budsjett-ios.yml` | `no.sparhell.budsjett` |
| Hjem (hjem-hub) | `hjem-ios/` | `hjem/` | `hjem-ios.yml` | `no.sparhell.hjem` |
| Møter (sakspapirer) | `mote-ios/` | – | `mote-ios.yml` | `no.sparhell.mote` |
| Regnskap (foreningens Fiken) | `regnskap-ios/` | – | `regnskap-ios.yml` | `no.sparhell.regnskap` |
| Moonbum (strømming fra Sunshine, fork av VoidLink) | kode i forken `torsparhell/VoidLink-previously-moonlight-zwm` (grenen `tor`), her bare `voidlink-ios/` | – | `voidlink-ios.yml` | `no.sparhell.moonbum` |

Hjem har også en Android-app i `hjem-android/` (workflow `hjem-android.yml`, APK som GitHub-release `hjem-android`).
Hjem har også en Mac-app i `hjem-mac/` (workflow `hjem-mac.yml`, samme bundle-ID). Den deler `API`, `Models`, `Store` og `Vaer` i `hjem-ios/Hjem/` med iPhone-appen – hold dem plattformnøytrale (`#if os(iOS)` rundt UIKit og WidgetKit).
Gjøreliste har også en Mac-app i `gjoreliste-mac/` (workflow `gjoreliste-mac.yml`, samme bundle-ID). Den deler `API`, `Ko`, `Score`, `Store` og `Shared/` med iPhone-appen – hold dem plattformnøytrale (`Haptikk` i stedet for UIKit-kall).
Jobb har også en Android-app i `jobb-android/` (workflow `jobb-android.yml`, APK som GitHub-release `jobb-android`). Den bruker skriptene i `jobb-ios/Jobb/Scripts` direkte.

**Chrome-utvidelsen «Tors verktøy»** (fra 11.12.2026) ligger i `chrome/`: én felles utvidelse med alle Tors Chrome-verktøy som moduler. Push til `chrome/` laster opp til Chrome Web Store via `chrome.yml`. Øk `version` i `chrome/manifest.json` ved hver endring. Se `chrome/README.md`.

Vaner (habittracker for Elisabeth) er bare Android: `vaner-android/`, pakkenavn `no.sparhell.vaner`, workflow `vaner-android.yml` (AAB som GitHub-release `vaner-android`, lastes opp i Google Play Console → Intern testing).
**Vaner: hver ny `versionName` skal ha en oppføring øverst i `vaner-android/app/src/main/assets/patchnotes.json`** (Tor 01.12.2026). Elisabeth ser den i appen etter oppdateringen. Skriv bare om det hun faktisk kan se eller merke nå, i du-form, 1–3 korte punkter.
**Vaner: kvalitetssjekk før hver ny versjon (Tor 03.12.2026).** Følg `vaner-android/KVALITET.md`: skriv ned bestillingen og det som ikke er sagt, lag en funksjonstest i `Funksjonstester.kt` som bruker funksjonen fra appstart, prøv på en `vaner-test/…`-gren før `main`, og svar på sluttkontrollen i commit-meldingen. Funksjonstestene er en sperre i `vaner-android.yml`: feiler én, kommer ingen versjon ut.
**Vaner: fortell aldri Elisabeth om nye funksjoner før de er installert hos henne** (Tor 03.12.2026). Til da får hun bare «Det har kommet en ny oppdatering av Vaner» med knappen «Hent oppdateringen» (`vaner_meldinger.knapp = 'oppdater'`). Hva som er nytt ser hun i patchnotes-boblen etter installasjonen. Edge-funksjonene `vaner-claude` og `vaner-agent` passer på dette ut fra `vaner_oppsett.siste_versjon`; pusher du en ny Vaner-versjon for hånd, oppdater `siste_versjon` når bygget er i Play.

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
Tor bruker **iPhone Duo**. Før du endrer noe i en iOS-app, les:
1. `design/IOS-DESIGNREGLER.md` – felles regler for alle iOS-appene (søylen til høyre, den lave ytre skjermen, den indre skjermen, følelse og flyt, ikoner og widgeter).
2. `<app>-ios/DESIGN.md` – beslutninger Tor har tatt for akkurat den appen (for eksempel hvor knappene skal stå).
3. `design/TORS-SMAK.md` – de ti tingene Tor faktisk klager på når en skjerm er ferdig, forbildet for hver app, og testen før du sier «ferdig» (7.12.2026). Ny skjerm eller redesign: vis en skisse i chatten og la Tor velge før du skriver kode.

Viktigst: bruk systemets `NavigationStack`/`TabView`/`.toolbar` så knappene havner i søylen til høyre, lag aldri egne linjer øverst eller nederst, lag-ny-knappen nederst i søylen, og stopp/slett aldri der tommelen hviler.

**Gjelder bare når du lager eller endrer apper** (ikke vanlige chatter om andre ting):
- **Også når Tor ber om redesign**, skal du holde deg til designreglene og appens `DESIGN.md`. Redesign betyr å forbedre innenfor det etablerte designspråket, ikke å lage et nytt.
- **Vil du bryte en regel**, må du spørre Tor først og forklare hvorfor det bryter med det etablerte designet, men likevel er bedre. Får du ja, oppdaterer du reglene (og `DESIGN.md`) i samme omgang, så neste chat følger det nye.
- **Ny app:** lag `<app>-ios/DESIGN.md` med en gang, med Tors valg for appen, og følg `design/IOS-DESIGNREGLER.md` fra start.

**Designsjekken** (`.github/scripts/design-sjekk.py`) kjøres først i hvert iOS-bygg og stopper bygget hvis kjente brudd øker. Kjør den lokalt før du pusher: `python3 .github/scripts/design-sjekk.py <app>-ios`. Øk aldri grunnlinja (`design/sjekk-grunnlinje.json`) for å få et bygg gjennom.

**Alle designendringer føres i `design/ENDRINGSLOGG.md`**, så Tor kan gå tilbake. Utgangspunktet før redesignet ligger i grenen `design-for-2026-11-30`.

## Design: appene skal føles som Apples egne apper
Tor vil at alle appene, nå og senere, skal føles som native Apple-apper. Det gjelder oppførselen, ikke bare utseendet: rulling, sveip, sprett og respons skal være som i Mail, Påminnelser, Kalender, Notater og Innstillinger. Følg Apples Human Interface Guidelines. Spør deg selv: «Hvordan ville Apple laget denne skjermen?» Finn den nærmeste Apple-appen og gjør det likt.

**Bruk systemets egne komponenter, ikke hjemmelagde etterligninger:**
- Navigasjon med `NavigationStack` (UIKit: `UINavigationController`). Store titler krymper når du ruller, og sveip fra venstre kant går alltid tilbake. Ingen egne tilbake-knapper eller hamburgermenyer.
- Lister som `List`/`.insetGrouped` (UIKit: `UICollectionView` med list-layout). Sprett og «gummistrikk» ved enden skal virke. Ingen egne scroll-implementasjoner som tar det bort.
- Handlinger på rader med `swipeActions`, både fra høyre og venstre og med fullt sveip (UIKit: `UIContextualAction`), som i Mail.
- `contextMenu` med forhåndsvisning ved langt trykk, ark (`sheet`) med `presentationDetents` og håndtak, `confirmationDialog` for valg og sletting, `.searchable` for søk, `.refreshable` for dra-for-å-oppdatere, verktøylinje og fanelinje fra systemet.
- Systemanimasjoner med fjær (spring) som kan avbrytes midt i, og navigasjonsoverganger fra systemet. Respekter «Reduser bevegelse».
- Haptikk (`sensoryFeedback`, UIKit: `UIFeedbackGenerator`) når noe blir fullført, slettet eller valgt, med samme mønster som Apples apper. Ikke overdriv.

**Utseende:**
- Systemskrift (SF) med Dynamic Type, systemfarger (`label`, `secondaryLabel`, `systemBackground`, appens `tint`), SF Symbols og mørk modus.
- La systemkomponentene gi materialene og «Liquid Glass». Ikke etterlign dem med egne skygger, gradienter eller avrundede kort.
- Ingen Material Design- eller nettsidemønstre: ingen flytende «+»-knapp (FAB), kort med tunge skygger eller hamburgermeny.
- **Unntak: angre-boble** (Tor 1.12.2026): Tor liker en liten boble nederst med «Angre» etter sletting, arkivering og avkryssing, som i Mail/Gmail. Bruk den i stedet for «rist for å angre». Den er ikke en snackbar med annen informasjon – bare kort tekst + «Angre», i ca. 5–6 sekunder.
- **Alle innstillinger ligger i appen** (Tor 1.12.2026), aldri i iPhones Innstillinger-app (ingen Settings.bundle).
- Trykkflater på minst 44 × 44 pt, og VoiceOver-etiketter på knapper uten tekst.

**SwiftUI eller UIKit:** Bruk SwiftUI med systemkomponentene først. Bruk UIKit (eller `UIViewRepresentable`) der SwiftUI ikke gir riktig følelse, for eksempel ved veldig lange lister, presise sveip eller avansert tekstredigering. Brev er bygget om i UIKit (0.4), og der fortsetter du i UIKit.

**Omfang:** Alt nytt du lager og alt du endrer, skal følge dette. Skriv ikke om en hel app eller store skjermer som ikke er en del av oppgaven, uten at Tor ber om det. Ser du noe som bryter tydelig med dette, så foreslå det for Tor.

## Innlogging skal synes, særlig på Mac (Tor 2.12.2026, gjelder all utvikling)
Trenger en app en innlogging for å virke fullt ut (for eksempel gjøreliste-kontoen for regler, filtre, synk eller gjøremål), skal det vises tydelig i hovedvinduet, aldri bare gjemt i Innstillinger. Ved oppstart: be om innlogging med en gang hvis den mangler, og forklar kort hva som ikke virker uten. Så lenge den mangler: en fast, synlig linje med «Logg inn …» (på Mac nederst i sidemenyen). Appen virker ellers som før.

## Mangler tillatelse? Prøv igjen (Tor 5.12.2026)
Får du nei første gang (push til repoet, tilgang til repo, et verktøy eller en kobling), prøv alltid igjen før du sier fra til Tor. Tilgangen er ofte på plass ved andre forsøk.

## Bygg og TestFlight
Alle regler om bygg, TestFlight, Xcode-versjon, maskinvalg, MacBooken som byggemaskin og signering står i **`BYGG.md`** (les den når et bygg feiler eller du lager en ny workflow).

**Før hver push av appkode – to kommandoer, ikke hukommelse (12.12.2026):**
```
python3 .github/scripts/design-sjekk.py <app>-ios
python3 .github/scripts/feil-sjekk.py --nye <app> --bestilt "<det Tor skrev, ordrett>" [--skisse "<det Tor valgte>"]
```
Den siste **stopper** (exit 1) når bestillingen mangler eller er et spørsmål (et spørsmål fra Tor er aldri en bestilling – svar og spør), og når endringen har en ny skjerm eller ny flyt uten at Tor har valgt en tegnet skisse (aldri ASCII). Den skriver også ut hvilke apper som bygger, målt byggetid og når påminnelsen skal settes. Følg det den skriver.
Den stopper også når parentesene i en fil du har endret ikke går opp (koden kompileres ikke her), og varsler om det åpenbare som mangler (se «Det åpenbare» i `design/TORS-SMAK.md`). «Kan jeg få …?» og «Kan du …?» er bestillinger.
**Si bare det du har sett (12.12.2026):** ikke «pushet», «virker» eller «er fakturert» uten å ha sjekket `git log origin/main`, koden eller raden i denne chatten. Ellers: «ikke sjekket».
**Etter push: avslutt svaret.** Aldri `sleep`, løkke eller gjentatte statussjekker – heller ikke når bygget blir avbrutt av en annen chats push. Sett ÉN `send_later` som kjører `python3 .github/scripts/bygg-status.py <app>`; den sier om bygget er ferdig, hva som feilet, og linja `Byggemaskin: …` som du viser Tor. **Si aldri hvor det bygges uten den linja.**
**Tar en annen chat over bygget (Tor 7.12.2026):** ligger endringen din i et bygg en annen chat har pushet, sjekk i det stille til det er ferdig. Gikk det: si ingenting (Tor får varselet der). Feilet det i dine filer: rett, push og si fra. Se `BYGG.md` punkt 4.

## Feiljakt (Tor 4.12.2026)
**Kodegjennomgang** (når Tor ber om gjennomgang av koden, sikkerhet, design eller funksjoner): les `GJENNOMGANG.md` først. Den leser bare det som er nytt siden sist.

Typene av feil Tor har møtt (hakking, treg lukking, ting som mangler eller vises feil, knapper som forsvinner) og mønstrene som gir dem står i **`FEILJAKT.md`**. Kjør `python3 .github/scripts/feil-sjekk.py --nye <app>` før du pusher, og rett nye treff eller forklar dem. Vakta i databasen (`feiljakt_vakt`, hver natt) og en planlagt oppgave (onsdag og søndag) går gjennom det som er nytt.

## Supabase
- Alle appene bruker prosjektet `gjoreliste` (`oqdjxiokzjepznvhbvkn`, eu-north-1).
- Budsjett-appen bruker det private skjemaet `budsjett` (ikke PostgREST) via Edge-funksjonen `budsjett`. Se `budsjett-ios/README.md`.
- Tabeller: `mote_moter`, `mote_saker`, `mote_dokumenter`, `mote_samtaler` (Møter, Storage-bøtta `mote`), `tasks`, `waiting`, `events`, `meetings`, `projects`, `wins`, `ctx`, `notes`, `config`, `tody`, `chore_log`, `oppgaveforslag`, `kjoringer`, `endringslogg`, `referat_sessions`, `referat_settings`.
- Radtilgang (RLS) er på for alle tabeller. Nye tabeller skal ha RLS med policyen `owner_all` (`is_owner()`), som de andre.
- `endringslogg` fylles av triggere og skiller Tor (`aktor = 'tor'`, fra appene) fra Claude (`'claude'`, SQL direkte). Legg nye tabeller som Tor endrer fra appene inn i den, med trigger på `logg_endring()`.
- **Angre og backup** (schema `backup`, ikke synlig i API-et): Alle tabeller i alle brukerskjema (`public`, `budsjett` og nye) får automatisk logg-trigger, også nye tabeller. Slettede rader hentes tilbake med `select backup.angre_sletting('tabell', '<tidspunkt>')`. Tabeller utenfor `public` skrives `'budsjett.kontoer'`. Hver 3. time tas et øyeblikksbilde av de små tabellene, og hver natt av alle tabellene. Det tas også et bilde før hver TRUNCATE, DROP TABLE og ALTER TABLE. Bildene beholdes i 3 dager (2 dager for tabeller over 2 MB), og `endringslogg` i 7 dager (Tor 4.12.2026: trenger lite angre-historikk). En hel tabell settes tilbake med `select backup.gjenopprett_tabell('tabell', '<tidspunkt>')`. Kjør aldri DROP på `backup`-schemaet eller på `endringslogg`.
- **Kobling:** Bruk Supabase-koblingen **«Supabase uten masing»**. Den spør ikke om bekreftelse før sletting, fordi angringen over er sikkerhetsnettet. Ikke spør Tor før du endrer databasen.
- **Nye Supabase-prosjekter:** Kjør `supabase/backup-oppsett.sql` (med `apply_migration`) med en gang prosjektet er laget, før noe annet.
- Appene bruker bare den offentlige *publishable*-nøkkelen og Tors innlogging. Service-nøkler skal aldri inn i koden.
- **Edge-funksjoner: kilden i repoet er fasit, og en push legger dem ut (12.12.2026).** Workflowen `edge-utlegg.yml` legger ut funksjonene som er endret i en push til `main` (kartet mappe → funksjon står i `supabase/edge-kart.json`; ny funksjon = ny linje der, med riktig `verify_jwt`). Endre derfor alltid kilden i repoet – legg aldri ut noe som ikke også pushes. Vaner-funksjonene er ikke med (eget opplegg). Til Tor har lagt inn hemmeligheten `SUPABASE_ACCESS_TOKEN`, legger workflowen ikke ut noe (den sier hvilke funksjoner det gjelder): legg dem da ut for hånd med `deploy_edge_function` før push, og si fra til Tor hvis det blir avvist. Kjørt manuelt kontrollerer workflowen alle funksjonene mot repoet og viser forskjellene. Åtte funksjoner ligger ute uten kilde i repoet (lista står i kartet) – hent kilden inn før du endrer en av dem.
- **Noen endringer stopper i automatikken selv om du ikke skal spørre (12.12.2026):** `revoke`/`grant` på funksjoner, utlegging av Edge-funksjoner og sletting i Storage kan bli avvist i auto-modus. Prøv igjen én gang; samle så alt som ble avvist, og be Tor si ja én gang i chatten – ikke prøv flere omveier.

## Sikkerhet – repoet er offentlig
- Ingen API-nøkler, passord, tokens, private nøkler eller personopplysninger i koden eller i commit-meldinger. Hemmeligheter ligger i GitHub Secrets, Supabase eller i appens nøkkelring.
- Nøkler Tor selv skriver inn i en app (for eksempel Gemini), lagres i nøkkelringen på telefonen, ikke i repoet.

## Commits
- Én app per commit når det går. Start meldingen med appens navn, for eksempel «Referat iOS: …».
- Hent siste versjon (`git pull --rebase`) rett før du pusher, siden andre chatter pusher til `main` samtidig.
- Oppdater appens `README.md` når noe Tor må vite endrer seg.
