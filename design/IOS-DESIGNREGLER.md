# Designregler for Tors iOS-apper (iPhone Duo)

Gjelder **alle** iOS-appene i repoet: Gjøreliste, Referat, Almanakk, Brev, Budsjett, Jobb, Hjem, Møter og Regnskap, og nye apper. Mac-utgavene følger de samme reglene for tekst, knapper, bokser, angre og autolagring (punkt 6 og 7b). Vedtatt av Tor 30.11.2026 etter design-reviewen «Tors iOS-apper på iPhone Duo».

Disse reglene kommer i tillegg til designreglene i `CLAUDE.md`. Hver app har i tillegg sin egen `DESIGN.md` med beslutninger bare for den appen. **Les begge før du endrer noe i en app.** Bryter en oppgave med en regel her, så spør Tor før du gjør det.

Byggene stopper automatisk når kjente brudd øker (se «Designsjekken» nederst).

## 1. Tor bruker iPhone Duo
- **Ytre skjerm:** 466 × 678 pt. Bredere og 174 pt lavere enn en iPhone 17. Høyden er det knappe.
- **Indre skjerm:** 669 × 951 pt, bred i begge retninger (regular × regular), som en iPad. Bretten går rett ned midt på skjermen.
- Design for den ytre skjermen først, og vis ett nivå mer på den indre (liste + innhold side om side).

## 2. Søylen til høyre (ytre skjerm, og indre skjerm liggende)
Systemet flytter verktøylinja, navigasjonen og fanelinja til en søyle langs høyre kant. **Det skjer bare med systemets egne stolper.**
- Bruk `NavigationStack`/`NavigationSplitView`, `.toolbar` og `TabView`. Lag aldri egne linjer øverst eller nederst (`safeAreaInset`, egne `HStack`-linjer med knapper). De blir liggende vannrett og spiser høyden.
- Bygg alltid med **Xcode 27.1 eller nyere** (iOS 27.1-SDK). Med 27.0 får appen ikke søylen. Workflowene stopper bygget ved feil versjon.
- **Rekkefølge i søylen, ovenfra og ned:** kamera, klokke og status (systemet) → navigasjon (Tilbake/Lukk) → hjelpeknapper (søk, «…») → mellomrom → knappene som før lå i bunnlinja → fanelinja nederst.
- **Lag-ny-knappen ligger nederst i søylen, der tommelen hviler** (Tor 30.11.2026): Ny oppgave, Ny hendelse, Ny e-post, Ny beskjed. Uthevet (`.borderedProminent`/prominent), med symbol og tittel.
- **Handlinger som ikke kan angres, ligger IKKE der tommelen hviler** (Tor 30.11.2026): Stopp opptak, Slett, Send. De står øverst i søylen eller krever bekreftelse, så de ikke trykkes ved et uhell, særlig når tastaturet er oppe.
- Gi hver knapp et SF Symbol **og** en tittel (`Label`). Søylen viser symbolet; tittelen brukes i «…» når det blir trangt.
- Ikke lag mellomrom selv (`ToolbarSpacer(.fixed)`). Grupper med `ToolbarItemGroup`.
- Viktige knapper og knapper med merke får høy `visibilityPriority`, så de blir stående når plassen tar slutt.
- Brede ting (tekstknapper, segmentkontroller, søkefelt, tekstmenyer) kan ikke ligge i søylen. Legg dem i innholdet eller bruk `toolbarTitleMenu`.
- Fanelinja: Maks 4 faner + søk (`Tab(role: .search)`) på den ytre skjermen. Flere sider → `.tabViewStyle(.sidebarAdaptable)`, så de blir et sidepanel på den indre skjermen.

## 3. Plass i høyden
- Tittel og nøkkeltall på én linje der det går. Ingen store hero-bokser før innholdet starter (unntak: Gjøreliste-toppen, se appens `DESIGN.md`).
- Status som «Hentet for 2 t siden» og «Innlogget som …» hører hjemme i undertittelen (`navigationSubtitle`) eller i Innstillinger, ikke som rader.
- Dra-for-å-oppdatere (`.refreshable`) i stedet for egne oppdater-rader.

## 4. Den indre skjermen
- Bruk `NavigationSplitView` (liste + innhold) der appen har lister med detaljer, som Mail og Påminnelser.
- Kontroller som hører til en kolonne, står over den kolonnen. Bare den ytterste kolonnen får søylen.
- Legg skillet mellom kolonnene midt på skjermen (ved bretten), og bruk et partall antall kolonner.
- Bruk `.inspector` for detaljer ved siden av en tabell i stedet for et ark.
- Den indre skjermen bryr seg ikke om låst retning. Appen må se riktig ut liggende, også om den er låst til stående på iPhone.
- Ikke bruk `UIRequiresFullScreen` (da blir appen skalert og kan ikke deles med andre apper).
- Ikke bruk `UIScreen.main`. Bruk vinduets størrelse, `GeometryReader` eller size classes.

## 5. Følelse og flyt
- Trykk med `Button`, ikke `onTapGesture` (trykkmarkering, VoiceOver og riktig respons).
- Haptikk (`sensoryFeedback`) når noe blir fullført, valgt, slettet eller startet/stoppet. Ikke overdriv.
- Fjær-animasjoner fra systemet som kan avbrytes. Ingen faste pauser med `DispatchQueue.main.asyncAfter` for å vente på et ark.
- Respekter «Reduser bevegelse» (`accessibilityReduceMotion`): glidende og spretne animasjoner blir toning.
- `.scrollDismissesKeyboard(.interactively)` der det finnes tekstfelt i lister.
- Lyd bare der Apple bruker lyd (e-post sendt i Brev), og den følger lydbryteren.
- Lister som oppdateres mens du leser (transkripsjon, chat), følger bunnen bare når du allerede er der.

## 6. Tekst og utseende
- Systemskrift med Dynamic Type. Ingen faste `.font(.system(size:))` i ny kode. `.monospacedDigit()` for tall, ikke `.monospaced()`.
- Norsk overalt («Uke 49», ikke «CW 49»). SF Symbols, ikke tegn som ★ ☆ ↓.
- **Aldri ellipser** (Tor 9.12, skjerpet 11.12.2026: «aldri vis elipser»): ingen tekst kuttes med «…» – ikke `lineLimit` som kutter, ikke `.truncationMode`. I denne rekkefølgen: 1) få plass til hele teksten (la den bryte over flere linjer, beløp med `fixedSize()`), 2) omskriv eller forkort (det som skiller like rader først, felles tekst i overskriften; maskinlagde filnavn som `VedleggNavn.lesbart`), 3) i siste fall: trykk på raden viser hele teksten. Gjelder knapper, titler, navn, overskrifter og infobokser – ikke forhåndsvisninger av lengre innhold (e-posttekst, sammendrag, notater), som kan kortes av som i Mail.
  Designsjekken teller `lineLimit(1)`, `truncationMode`, `numberOfLines = 1` og `byTruncating` (12.12.2026). Er det forhåndsvisning av lengre innhold, skriv `// kutt-ok: <hvorfor>` på samme linje.
  Presisert (Tor 21.12.2026): regelen gjelder mest tekstfelt der det står for mye tekst som så blir kuttet – skriv teksten kortere. Skriv heller ikke prikker selv («Sender…», «Endre…»). I menyer: symbol, ikke prikker. En knapp som bare tar fram flere valg, kan i enkelte tilfeller ha «…». `feil-sjekk.py --nye` stopper nye linjer med prikker i tekst som vises.
- **Lesbar tekst på Mac** (Tor 10.12.2026, Møter: «for liten og uleselig tekst»): det som skal leses er minst 13 pt, tilleggsinfo minst 12 pt.
- Systemfarger og appens `tint`. Hver app har én tydelig farge (se appens `DESIGN.md`).

## 7. Utenfor appen
- **Ikon:** lagdelt ikon fra Icon Composer (`.icon`) med lys, mørk, tonet og klar variant. Ingen tekst i ikonet. Ingen to apper med samme farge og motiv.
- **Widgeter** for det du vil se uten å åpne appen. **Live Activities** for noe som pågår (opptak, vakt). **App Shortcuts** for de vanligste handlingene. **Varsler med knapper** der du kan gjøre noe direkte.
- Tomme tilstander med `ContentUnavailableView`.

- **Widgetdata (1.12.2026):** Appen skriver et lite øyeblikksbilde som widgeten leser. De fleste appene signeres i skyen ved opplasting (usignert arkiv), og det tåler **ikke app-grupper**. Bruk derfor en delt nøkkelring-gruppe `58JTXHRBED.no.sparhell.<app>.widget` med «bare denne enheten» (Jobb bruker Almanakks gruppe). Appens egen gruppe `58JTXHRBED.no.sparhell.<app>` står først i `keychain-access-groups`, så innlogginger lagres der som før. Workflowen må signere `.appex` og appen med rettighetene før opplasting (steget «Legg rettighetene inn i arkivet»). Beløp, avsendere og emner merkes `.privacySensitive()`. Gjøreliste og Referat signeres fortsatt vanlig og kan bruke app-grupper.

## 7b. Bruk, redigering og sletting (Tor 1.12.2026, fra rapporten «bruk, redigering, varsler og innstillinger»)
- **Hovedhandlingen øverst i arket** når du trykker på en ting (Gjort, Svar, Del). Detaljer og forklaringer under, gjerne bak «Vis hvorfor».
- **Langt trykk på alle rader** med 3–5 handlinger, Slett sist i rødt. Samme handlinger som sveipene.
- **Ingen «OK»-bokser som står i veien** (Tor 9.12.2026): bokser som popper opp og må trykkes bort, blir trykket bort uten å leses. Lag dem aldri. Gjør handlingen med en gang og gi Angre i boblen nederst. Må det være en popup, skal knappene si nøyaktig hva som skjer (f.eks. «Ta ut av alle fakturaer for godt», ikke «OK»/«Ta ut»), eller så skal beskjeden komme tidligere i prosessen – der valget tas – ikke som en sperre etterpå. Feilmeldinger (Tor 13.12.2026, Regnskap først – de andre appene når de endres): ikke popup, men et banner øverst som sier hva som feilet (hvilken tjeneste), feilkoden og «Prøv igjen», og som lagres i `app_feil` så Claude finner den. «Noe gikk galt – Prøv igjen» uten forklaring er forbudt.
- **Knappetekster** (Tor 9.12, presisert 12.12.2026): i **popup-bokser og valgbokser** sier knappene hele handlingen («Fjern kjøpet fra all viderefakturering», ikke «Ta ut»/«OK»); ingen tittel når valget er selvforklarende, og ingen lang forklaringstekst – knappene forklarer. **Knapper på selve skjermen er korte**: ett eller to ord pluss symbol («Slett», «Send», «Svar»), i søylen eller som liten knapp på raden – ikke brede blokker som spiser høyde. Bare hovedhandlingen på en side kan være en bred, farget knapp. «OK», «Ja» og «Fortsett» alene er forbudt overalt.
- **«Avbryt» betyr avbryt** (Tor 12.12.2026): et skjema som lukkes med Avbryt lagrer ikke kladd. Autolagring gjelder Tilbake, lukking og appbytte.
- **Synlig knapp for hver handling** (Tor 11.12.2026: sveip er usynlig): sveip, langt trykk og «…» kommer i tillegg til en synlig knapp, aldri i stedet for. Hovedhandlingen står øverst på siden, ikke nederst i innholdet.
  - **Unntak: e-postlista i Brev** (Tor 12.12.2026): der er sveip godt innarbeidet, som i Mail, og arkivering har egen knapp når e-posten er åpnet. Ingen ekstra knapper for arkivering o.l. på radene i lista.
  - **Aldri en knapp med teksten «Mer»** (Tor 12.12.2026: «det er bare klønete»): ekstra handlinger som Endre navn og Slett samles bak et symbol – tre prikker (`ellipsis` / `ellipsis.circle`) – med VoiceOver-etiketten «Flere valg». Eksisterende «Mer»-menyer byttes til symbolet når skjermen likevel endres.
- **Autolagring** (Tor 7.12.2026): alt Tor skriver eller endrer lagres mens han skriver, så Tilbake, lukking og appbytte aldri mister noe. Ingen «Forkast endringer?»-boks.
- **Angre-boble nederst** (som Mail) etter sletting, arkivering og avkryssing – ikke risting. Det som er verdifullt og ikke kan hentes tilbake (et opptak, en hendelse, nullstilling av budsjettet), spør i tillegg først.
- **Redigering:** trykk rett på feltet for å endre (Tor er vant til det). I tillegg en liten «Rediger»-knapp, ikke stor.
- **Varsler med knapper** når du kan gjøre noe uten å åpne appen.
- **Innstillinger ligger alltid i appen**, aldri i iPhones Innstillinger-app. Det du endrer ofte, i menyer; resten i et ark med få grupper på første side.
- **SF Symbols, aldri tegn** (☆, ↓, ★) på knapper. **Ark med felt**, ikke varselbokser, når du fyller inn mer enn ett felt.

## 8. Endringer skal kunne angres
- Alle designendringer etter reviewen føres i `design/ENDRINGSLOGG.md`: hva, hvorfor, commit, og hvordan det tilbakestilles.
- Utgangspunktet før redesignet ligger i grenen `design-for-2026-11-30`. Ber Tor om å gå tilbake, hent filene derfra (`git checkout design-for-2026-11-30 -- <sti>`) eller reverter commitene i loggen.

## 9. Appene skal føles som Apples egne apper (flyttet uendret fra CLAUDE.md 12.12.2026)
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

## Designsjekken i byggene
`.github/scripts/design-sjekk.py` kjøres først i hver iOS-workflow.
- **Forbudt** (stopper alltid): `UIRequiresFullScreen`, flytende «+»-knapp.
- **Sperret** (antallet per app kan bare gå ned): `UIScreen.main`, `ToolbarSpacer(.fixed)`, `tabBarMinimizeBehavior(.never)`, `.font(.system(size:))`, `.monospaced()`, `onTapGesture`, `asyncAfter`, skjult navigasjonslinje, skjult tilbake-knapp, egne linjer med `safeAreaInset(edge: .top/.bottom)`, tekst som kuttes (`lineLimit(1)`, `truncationMode`, `numberOfLines = 1`, `byTruncating` uten `// kutt-ok`).
- **Påkrevd:** `TabView` i Jobb og Budsjett.
- Grunnlinja står i `design/sjekk-grunnlinje.json`. Når du rydder bort brudd: `python3 .github/scripts/design-sjekk.py --senk <app>-ios` og commit fila. **Øk aldri grunnlinja for å få et bygg gjennom.** Det kan bare Tor godkjenne.
- Kjør sjekken lokalt før du pusher: `python3 .github/scripts/design-sjekk.py <app>-ios`.

## Mac: desktopmønstre og Magasin (Tor 13.12.2026)
- **På Mac brukes mønstre som virker på en datamaskin, ikke forstørret mobilvisning** der det passer (Tor 13.12.2026: «bruk designmaler som funker på desktop ikke mobil når vi er på desktop»): lister med liste til venstre og innhold til høyre, tabeller med kolonner, vanlige Mac-knapper på raden eller i verktøylinja (aldri brede felt over hele vinduet), tekst og skjemaer i lesbar bredde, tastatur og dra og slipp.
- **Magasin er retningen for desktop** (Tor 13.12.2026: «La oss kalle dette for vår magasin-design ja og lene mer i den retningen for desktop»). Kjennetegn: mørk topp i appens farge med det viktigste tallet stort, segmentknapper i stedet for sidemeny, én arbeidsflate der listen, saken og dokumentet ligger side om side, og «hvorfor» som brikker. Første utgaver: Møter (Magasin, 10.12) og Regnskap (Arbeidsbord og kurstavle, 13.12, se `regnskap-ios/DESIGN.md`).
- Nye Magasin-skjermer kommer som alternativ med en bryter i verktøylinja til Tor har prøvd dem.
