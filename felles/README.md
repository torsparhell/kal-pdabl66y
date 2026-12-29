# Felles – kode som deles av Tors apper

Startet 3.12.2026 (Tor: «Start arbeidet med å lage det felles»). Appene er fortsatt egne apper med egne navn,
ikoner og bundle-ID-er. Bare koden under panseret deles.

Lokal Swift-pakke (`Package.swift`, produktet `Felles`). Appene kobler den til i Xcode-prosjektet som
`XCLocalSwiftPackageReference` med `relativePath = ../felles`, og har `"felles/**"` i workflowens `paths`,
så en endring her bygger alle appene som bruker pakken.

## Hva som ligger her
| Fil | Innhold | Brukes av |
|---|---|---|
| `Krasjrapport.swift` | Krasjrapporter til Supabase (MetricKit). Fra 22.12.2026 også måletallene én gang i døgnet (oppstartstid, hengetid, rullehakk, avslutninger i bakgrunnen) med `data.type = "metrikk"` – bare tall, beholdes 30 dager. **Jobb bruker den ikke** (Tor 22.12.2026: Jobb sender ingenting til Tors server), og policyen i databasen avviser alt fra Jobb | Alle iOS- og Mac-appene unntatt Jobb |
| `GoogleAuth.swift` | «Logg inn med Google» (OAuth + PKCE), fornying av tilgangsnøkler | Almanakk og Brev (iOS/Mac) |
| `Yr.swift` | `DayWeather` og henting av værvarsel fra Yr | Almanakk og Brev (iOS/Mac) |
| `Komprimering.swift` | Krymper bilder på enheten før opplasting (høyst 1600 px, JPEG 75 %, Tor 14.12.2026). Ikke for Fiken-bilag. Plan: ctx dok-komprimering | Møter (opplasting, Politikk), Gjøreliste (vedlegg), Mat |
| `Feillogg.swift` | Feil Tor får se lagres i `app_feil` (kø på enheten uten nett, samme feil høyst én gang i minuttet). Appnavnet tas fra bundle-ID-en. Flyttet hit fra Brev 17.12.2026 | Brev, Almanakk (via `KalenderFeil`), Regnskap (via `RegnskapAPI.loggFeil`), Møter (`Feiltekst.norsk`), Gjøreliste (`norskFeil`), Mat |
| `Feiring.swift` | Grønn helskjerm når noen trykker på en knapp hjemme (`.feiring()`, `Feiring.shared.vis(rad:)`), og `FeiringLive` (sanntid for apper uten egen) | Gjøreliste, Hjem (iPhone og Mac) |
| `Lagringsko.swift` | `VentendeOp` (en endring som venter på nett: sett inn, oppdater eller slett én rad), `Lagringsko.leggTil` (slår sammen ventende endringer av samme rad) og `Lagringsko.midlertidig(httpKode:)`. Hver app lagrer køen i sin egen fil og har sin egen sendeløkke. **Feltnavnene er filformatet på enhetene – endre dem ikke.** `Lagringsko.reddKo(fra:nokkel:app:)` leser køen for seg når resten av appens hurtigbuffer-fil ikke lar seg lese, og fører det i feilloggen (22.12.2026). Fra 21.12.2026 | Hjem (`VentendeEndring`), Gjøreliste, Handle (`felles/Handle/HandleLager.swift`) |
| `Frist.swift` | `Frist.vent(sekunder:)`: vent på en jobb, men aldri lenger enn fristen (jobben går videre i bakgrunnen). Bruk denne, ikke `withTaskGroup`, som alltid venter på alle. Fra 25.12.2026 | Gjøreliste og Handle («Ring meg») |
| `Autolagring.swift` | `UtsattLagring` (lagre litt etter siste tastetrykk, alt som venter kan lagres straks) og `.lagreVedBortgang { }` (lagre når skjermen forsvinner, appen legges bort eller Mac-appen avsluttes). Regnskaps `Autolagring` (kladdelageret) ligger i `felles/Regnskap`. Fra 21.12.2026 | Møter, Budsjett, Mat |
| `Tailnett.swift` | Regelen for adresser til Tors egne tjenester over Tailscale (bare https på `*.ts.net`, ingen videresending), og `SynketNokkelring`: en liten verdi som følger med mellom iPhone og Mac. Fra 26.12.2026 | Brev (e-postkopien), Lokal KI |
| `KodeSkanner.swift` | Systemets kodeskanner for QR-koden fra PC-en (iPhone). Flyttet hit fra Brev 26.12.2026 | Brev, Lokal KI |
| `Supabase.swift` | Prosjektadresse og nøkkel, innlogging med Gjøreliste-kontoen (`Supabase.loggInn`/`forny`, `SupabaseOkt`), og `LagretInnlogging` (nøkkelring + fornying). Fra 29.12.2026 også tofaktor (`startInnlogging` → `HalvInnlogging` → `bekreft`), passkey-kallene og `SupabaseOkt.sperre` (økta er husket, men må logges inn eller bekreftes med kode). Holdes fri for Feillogg (Jobb) og SwiftUI (klokka i Gjøreliste) | Alle appene |
| `Innloggingsdeler.swift` | Skjermdelene for innlogging, like i alle appene (29.12.2026): `PasskeyDel`, `KodeDel` og `TofaktorSide` (oppsettet, bare i Gjøreliste). Lag aldri en egen kopi | Alle appene med innlogging |

## Kalenderen (`felles/Kalender/`, fra 3.12.2026)
`CalendarModels.swift`, `GoogleCalendarAPI.swift` og `CalendarStore.swift` (henting fra Google, hurtigbuffer,
kø uten nett, søk, varsler) er felles for Almanakk og Brev. De er **ikke** en del av Swift-pakken: mappen er lagt
inn som synkronisert mappe (`../felles/Kalender`) i Xcode-prosjektene til Almanakk og Brev (iOS og Mac), så
koden kompileres rett inn i appen og kan bruke appens egne `AccountStore` og `SettingsStore`.
- Hver app har `Services/KalenderApp.swift` med navn, feiltekst og kroker (Almanakk: widgetene).
- Brevs egne ting (egne kalendere, kalenderforslag fra e-post, invitasjoner) ligger i
  `brev-ios/Brev/Services/CalendarStore+Brev.swift` som utvidelse.
- **Skjermene på iPhone er også felles** (`felles/KalenderSkjermer/`, Tor 3.12.2026: «Som Almanakk + e-post»):
  måned, dagspanel og tidslinje, søk, hendelseskort, redigering, kalendersett. Bare i iOS-prosjektene (Almanakk, Brev).
  Brev legger invitasjoner/forslag oppå (`proposal`/`focus` på `CalendarMonthView`, `Forslag.swift`) og gir kontakter fra
  e-posten og fjerner forslag ved lagring via `.environment(\.kalenderTillegg, …)` i `BrevApp`.
  Designsjekken kjøres bare på appmappene – sjekk også `felles/KalenderSkjermer` når du endrer der.
- **Mac-skjermene er også felles** (`felles/KalenderSkjermerMac/`, 3.12.2026): MacMonthView, MacTimeGrid, MacEventDetail
  (med MacDayAgenda og søk), MacEventEditor (med hurtigvinduet), MacVedlegg og MacKalenderUI (Visning, MacUI, MacFlytt).
  Bare i Mac-prosjektene. Almanakk har sitt hovedvindu (`MainView`, sidemeny, møteforslag) og Brev sitt kalendervindu
  (`brev-mac/BrevMac/MacKalenderVindu.swift`) rundt de samme skjermene.
- `SlettValg.swift` (22.12.2026): valgboksen for Slett (serie / møte med andre, avlysning, Skjul). Hendelseskortet og langt trykk-menyen på iPhone og Almanakk på Mac bruker den – lag aldri en egen kopi av knappene.
- `GoogleDrive.swift`, `Hurtigtolk.swift`, `KalenderTillegg.swift` og `Dupliser.swift` ligger i `felles/Kalender` (alle fire mål).
- `Endringsforslag.swift` (7.12.2026): forslag om å oppdatere en hendelse med nye detaljer fra en e-post – utregning (gratis, på enheten), PATCH uten påminnelser, lagring i Supabase-tabellen `kalender_endringsforslag` og kortet som vises i Brevs leser og i hendelseskortet (iPhone og Mac). Appene gir innloggingen via `KalenderApp.supabaseTilgang()`.
  NB: Brev ber ikke om Google Disk-tilgang, så opplasting av vedlegg virker bare i Almanakk.
- `OpprinneligEpost.swift` (10.12.2026): finner e-posten bak en hendelse i Gmail (emnet uten «VS:» osv.) og viser den i hendelseskortet med «Åpne i Brev» (brev://epost?mid=…). Almanakk har `gmail.readonly` for dette; Brev har allerede full e-posttilgang.
- **Digitale møter** (`Digitalt.swift`, Tor 7.12.2026): møter med videolenke (Teams, Meet, Zoom, Webex) eller «Teams»/«digitalt» i sted får « (digitalt)» bak tittelen hos Google (Tor 7.12.2026: «Møte faglig utvalg (digitalt)»), så Elisabeth ser det i kalenderne hun synker. Ved lagring (`GoogleCalendarAPI.fields`), og i bakgrunnen etter henting for kommende hendelser i kalendere Tor eier (`GCalendar.eier`, ikke delte), uten e-post til deltakerne. Hver hendelse prøves én gang. Merket fjernes aldri automatisk.
- **Husk alarm** (`AlarmMerker`/`AlarmKnapp`, Tor 7.12.2026, skisse B): kommende digitale møter får et oransje «Husk alarm»-merke i dagslista (iPhone, Almanakk og Brev). Trykk åpner Klokke på Alarmer (`clock-alarm://`, uoffisiell – faller tilbake til `clock://`) og merket blir grønt «Satt» (lagres lokalt per hendelse og starttid; flyttes møtet, kommer det tilbake). iOS lar ikke apper lese Klokke-alarmene. Ikke på Mac (ingen alarm-app der).
- **Historisk logg** (`KalenderLogg.swift`, Tor 11.12.2026): alt Almanakk og Brev lager, endrer og sletter logges i Supabase (`kalender_logg`, kilde = appens navn) via `kalender_logg_egen`. Ved hver henting sendes det Google svarte (med `showDeleted`, så slettede kommer som «cancelled») til `kalender_logg_synk`, som finner nytt, endret og slettet fra andre steder (kilde «utenfor appene» – Google sier ikke hvem). `kalender_kjente` er loggens siste kjente bilde (ikke en fersk kalenderkopi: trenger du kalenderen nå, les `innsamling.hendelser`, som hentes hvert kvarter, 14 dager bak og 120 frem), `kalender_dekket` månedene som har et første bilde (første henting av en måned logges ikke som «ny»). Claude logger egne endringer med kilde «claude». Alt er stille – feil vises aldri. Et uendret bilde sendes ikke på nytt (22.12.2026): sjekksum per kalender og måned lagres på enheten (`kalender-logg-summer.json`), med ett sikkerhetskall i døgnet.
- **Hurtigbufferen** (`Maanedslager.swift`, 7.12.2026) er én fil per måned i `kalender-maaneder/` i appens egen mappe. Før første skjerm leses bare måneden før, denne og de to neste (`KalenderApp.startMaaneder()`; i Brev ingenting), resten av et halvt år bak og halvannet fram leses i bakgrunnen rett etter (22.12.2026); andre måneder leses når du ruller dit, vises med en gang og oppdateres fra Google i bakgrunnen. Bare måneder med et helt bilde (`kjenteMaaneder`) skrives, og bare de som er endret.
- Endringer i `felles/Kalender/` bygger bare Almanakk og Brev. Endrer du kalenderlogikken i én av dem,
  gjelder det begge – sjekk at Brev fortsatt virker.

## Regnskap (`felles/Regnskap/`, fra 7.12.2026)
Regnskaps føringsside og det den trenger: `BokforView` (med `KontaktVelger`, `KontoVelger`, `NyKontakt`), `RegnskapStore`
(`Store`, læringen), `RegnskapAPI` (`API` – Supabase og edge-funksjonen `regnskap`), `RegnskapTolker` (`Tolker` – leser
PDF/bilder på telefonen og foreslår leverandør, konto, beløp, forfall, KID), `RegnskapModeller`, `RegnskapHjelpere`,
`Foringsdesign` og `FikenWeb` (Fikens nettside-kall med innloggingen i nettvisningen). Synkronisert mappe som Kalender,
kompilert inn i **Regnskap**, **Brev iOS** og **Brev Mac** (Tor 7.12.2026: «Bygg A så den delen av Regnskap blir felles» – «Betal i Fiken» i Brev).
- Det som bare finnes i Regnskap (banklinjer/Superføring, kurs, søknader) står bak `#if REGNSKAP`, som er satt i Regnskap-målets
  byggeinnstillinger. Brev får alltid «ubetalt regning med forfall».
- `API.innlogging` er en variabel: Brev setter den til gjøreliste-innloggingen i `BrevApp.init`.
- iPhone/Mac-forskjeller går gjennom `RegnskapPlattform.swift` (`tittelInline`, `tastatur`, `sokAlltid`, `PlattformBilde`, og fra 13.12.2026 `.soyleTopp`/`.soyleBunn`).
- `EHFVisning.swift` (flyttet fra Regnskap 13.12.2026): `EHFLeser` og `BilagFilVisning` – all visning av en bilagsfil (EHF som lesbar faktura, ellers Hurtigvisning, «Del» i søylen). `FilVisning` henter fila og viser den med `BilagFilVisning`, i Regnskap og Brev.
- Endrer du føringssiden, gjelder det begge appene. Sjekk at både Regnskap og Brev bygger.

## E-post (`felles/Epost/`, fra 15.12.2026)
`Epostsender.swift`: sending med SMTP (Google XOAUTH2 eller passord), `Tidsgrense` og `EpostFeil`. Flyttet ut av Brevs
`MailService` (Tor 15.12.2026: «flytt Brevs sending over til felleskode») så Regnskap kan sende «Kvittering ettersendes»
fra kasserer-kontoen. Synkronisert mappe (som `felles/Regnskap`), kompilert inn i **Brev iOS**, **Brev Mac**, **Regnskap iOS**
og **Regnskap Mac** – alle fire har SwiftMail (samme revisjon) som pakke. Ikke i Swift-pakken, så de andre appene slipper
SwiftMail. Brev bruker den i `MailService` (send, sendRaw, test) og gir `MailError.tidsavbrudd` som feil ved tidsavbrudd.
Endrer du her: sjekk at både Brev og Regnskap bygger.

Almanakk og Brev setter sitt eget oppsett ved oppstart i `Services/FellesOppsett.swift`
(Google-tilganger, teksten når innloggingen går ut, og hvor refresh token ligger i nøkkelringen).
Den filen har `@_exported import Felles`, så resten av appen ser typene uten egen `import`.
De andre appene har bare `import Felles` i `<App>App.swift`, der `Krasjrapport.start(app:)` kalles.

## Ring (`felles/Ring/`, fra 23.12.2026)
«Ring meg»: `Ringer` (CallKit-anrop, norsk stemme på telefonen, svaret), `Lytter` («gjort»/«ikke nå») og `Stedsvakt`
(ringer rundt steder, kartsøk). Synkronisert mappe, kompilert inn i **Gjøreliste iOS** og **Handle iOS**. Appen bestemmer
når det skal ringes og hva som sies. Trenger `voip` i `UIBackgroundModes` og tekstene for posisjon, mikrofon og tale i Info.plist.

## Pausespill (`felles/Pausespill/`, fra 21.12.2026) – eies av appen Spill
**Spill (`spill-ios/`, `spill-mac/`) eier denne mappa** (Tor 22.12.2026: «Lag en egen spill app som er dedikert kun til spillene som er den
som «eier» felleskoden som de andre henter spill fra»). Nye spill og endringer hører til Spill – les `spill-ios/DESIGN.md` først. Andre apper
henter spillene herfra og endrer dem ikke for seg selv.
Spillene: Ordet (norsk ordgjetting), Sudoku, Bokstavbrikker, 2048 og Minesveiper. Synkronisert mappe (som `felles/Kalender`), kompilert
inn i **Spill iOS/Mac** og **Gjøreliste iOS/Mac**, så en endring bygger alle fire. Spill viser `SpillForside`; andre apper viser
`PausespillView(farge: …)`, som har sin egen NavigationStack. Radene og spillene er de samme.
Alt lagres i appens egne innstillinger (`PausespillLager.swift`, nøklene `pausespill.*`), så hver app har sin fremgang. Felles fremgang er laget,
men ikke slått på (`spill-ios/DESIGN.md`). Ingen nett og ingen KI. Ordlistene (`Ordlister.swift`) er laget av wordfreq (CC BY-SA 4.0).
Vil en annen app ha spillene: legg mappa inn som synkronisert mappe, `"felles/Pausespill/**"` i workflowens `paths`, og kall
`PausespillLager.start()` når appen starter.

## Handle (`felles/Handle/`, fra 21.12.2026)
Den delte dagligvarelista (Tor 21.12.2026, skisse 3A): `HandleLager` (data, kø uten nett med `Lagringsko`, hurtigbuffer i `handle-lager.json`),
`HandleListeView` (hovedlista), `HandleNyVare`, `HandleHandletView`, `HandleInnstillinger`, og `HandleGjoremalRad`/`HandleArk` (raden og arket
i Gjøreliste og Hjem). Synkronisert mappe (som `felles/Kalender`), kompilert inn i **Handle**, **Gjøreliste iOS/Mac** og **Hjem iOS/Mac**.
Appen rundt setter `HandleOppsett.tilgang` (sin egen innlogging) ved oppstart. Dataene er `hjem_liste` med `liste = 'handle'` og
databasefunksjonen `handle_varer`. Nettsidene (`gjoreliste/`, `hjem/`) bruker `felles/HandleWeb/handle.js` (samme logikk i JavaScript, én fil for begge; tjenestearbeiderne mellomlagrer den). Android (`handle-android/`, `hjem-android/`) bruker `felles/HandleAndroid/` (Kotlin: `HandleLager.kt`, `HandleSkjermer.kt`) som ekstra kildemappe i `app/build.gradle.kts`. Alt heter `Handle…`, så navnene ikke kolliderer med appenes `Store`/`API`. Lag aldri en egen handleliste i en app.

## Plan (rekkefølge)
1. ✅ Pilot i Almanakk: Krasjrapport, Google-innlogging, Yr.
2. ✅ Brev bruker de samme filene, og Krasjrapport er felles i alle appene (3.12.2026).
3. ✅ Kalenderlogikken (`felles/Kalender/`) felles for Almanakk og Brev (3.12.2026). Neste: vurdere skjermene.
4. ✅ Innlogging i Supabase felles (3.12.2026). Hver app beholder sin egen oppføring i nøkkelringen, så ingen ble logget ut.
   Senere: logge inn én gang for alle appene (krever delt nøkkelring-gruppe i alle appene), felles REST-kall og lagringskø.
5. Gjøremål og poeng (Gjøreliste, Brev, Møter, Almanakk teller likt).

## Regler
- Bare én chat endrer `felles/` om gangen. Før hver endring: si fra i
  ctx `p-felles` (Supabase) hva du gjør, og før en datert linje i `p-felles-logg` etterpå.
- Alt som er `public` her, er en avtale med alle appene. Endre ikke navn eller oppførsel uten å rette alle brukerne
  i samme commit.
- Bare plattformnøytral kode og logikk. Skjermer (SwiftUI-visninger) blir i appene, der appene skal være unike.
- iOS-spesifikk kode bak `#if os(iOS)`, Mac-spesifikk bak `#if os(macOS)`.
- Pakkens `platforms` må være det laveste minstekravet blant appene (Referat bygges for iOS 17). Nyere API-er bak `if #available`.
- Samle endringer i `felles/` i få push.
- **Hvem bygger når (Tor 3.12.2026, strammet inn 15.12.2026):** ingen app har lenger `"felles/**"`. Almanakk har `Package.swift`, `Sources/Felles/**`, `Kalender/**` og `KalenderSkjermer/**` (Mac: `KalenderSkjermerMac/**`); Brev det samme pluss `Epost/**` og `Regnskap/**`; Regnskap `Regnskap/**` og `Epost/**`. De andre har bare
  `felles/Package.swift` og filene de faktisk bruker: Jobb bare `KnappEtikett.swift` (ingen krasjrapporter fra Jobb, Tor 22.12.2026); Gjøreliste, Møter, Hjem,
  Budsjett og Referat `Krasjrapport.swift` og `Supabase.swift`. **Tar en app i bruk en ny fil fra `felles/`, legg
  filen inn i appens workflow i samme commit.** Endringer i andre filer bygges da bare i Almanakk og Brev – de fanger
  kompileringsfeil i pakken.
- Ingen hemmeligheter (repoet er offentlig). Den offentlige publishable-nøkkelen er greit.
- **Møterom** (`Moterom.swift`, Tor 11.12.2026, skisse B): knappen «Book Møterom» i skjemaet når Kasserer er valgt (iPhone og Mac, Almanakk og Brev). Rommet legges inn som gjest, så kasserer-adressen blir avsender. Ledig/opptatt hentes med `GoogleCalendarAPI.opptatt` (Googles freeBusy) via kasserer-kontoen.

**Ordlyden i «Ring meg»** ligger i config-raden `ring_tekster` (Tor 24.12.2026). Endre der, ikke i koden; nye nøkler legges også i `Ring/Ringtekster.swift` som reserve.
