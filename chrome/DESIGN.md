# Tors verktøy – design

Laget 12.12.2026. Les «GJELDER NÅ» før du endrer noe i `chrome/`. Historikk og begrunnelser står under.

## GJELDER NÅ

### 1. Hva utvidelsen er
Én Chrome-utvidelse med alle Tors egne nettleserverktøy. **Formålet er ett: et roligere internett** – fjerne mas og
gjøre nettsider behageligere (Tor 12.12.2026). Det er også formålet vi oppgir til Chrome Web Store, som krever ett formål. Den skal vokse til mange flere verktøy
(Tor 12.12.2026: «vi har bare såvidt startet»), så alt bygges som moduler som kan legges til uten å røre resten.

### 2. Skjermene (skisse 2, valgt av Tor 12.12.2026)
- **Menyen på T-knappen** (`meny/`): bare det som gjelder nettstedet du står på, pluss «Innstillinger».
  Aldri globale brytere her. Rader som bare gjelder ett nettsted (YouTube) vises bare der.
- **Innstillinger** (`innstillinger/`, egen fane): kategorier til venstre, rader til høyre. Alt globalt bor her.
- **I selve nettsiden**: et verktøy som hører til et bestemt sted på en side, har knappen sin der
  (Jevn lyd i YouTube-spilleren, avsender ved Lagre i Calendar). Samme innstilling skal aldri ha to
  ulike utseender – menyen og siden skriver til samme nøkkel.

Regler for alle skjermene (Tors faste ønsker, se også `design/TORS-SMAK.md`):
- Følger systemets lys/mørk. Moderne og rolig: systemskrift, én blåfarge, tynne linjer, ingen rødt.
- Alt lagres i det du trykker. Ingen Lagre-knapp, ingen bekreftelsesbokser. Fjerning angres i boblen nederst.
- Ingen tekst kuttes med «…». Lange navn brytes over flere linjer.
- Korte knapper (ett–to ord). Aldri bare «OK», «Ja», «Fortsett» eller «Mer».
- Ingen døde rader: et verktøy vises først når det virker. Hver rad kan gjøres noe med.
- Brytere for av/på, valgknapper for to–fire alternativer. Hjelpetekst i én grå linje, bare når den trengs.
- «Mørk modus» følger systemet. Valget per nettsted er for å LÅSE ett nettsted til mørk eller lys.

### 3. Slik er koden bygget
| Sted | Hva |
|---|---|
| `kjerne/innstillinger.js` | Standardverdier og lesing/skriving. Nøkler heter `tv.<modul>.<navn>` i `chrome.storage.sync`. |
| `kjerne/moduler.js` | **Registeret.** Innstillingssiden og menyen tegnes ut fra denne lista. |
| `kjerne/skjema.js`, `kjerne/stil.css`, `kjerne/sideboble.js` | Bryter, valgknapper, angre-boble, feilbanner (README) og felles utseende. |
| `moduler/` | Ett verktøy per fil (innholdsskript). |
| `bakgrunn.js` | Det innholdsskript ikke får lov til (henting fra andre domener; senere kapsler og regler). |
| `vendor/` | Kode fra andre, uendret eller endret av et `oppdater.py` som ligger ved siden av. Lisens i samme mappe. |

**Nytt verktøy:** (1) modul i `moduler/`, (2) standardverdier i `kjerne/innstillinger.js`, (3) oppføring i
`kjerne/moduler.js`, (4) innholdsskript i `manifest.json`, (5) rad i tabellen under og i `README.md`,
(6) tillatelser og tekster i `BUTIKK.md` og `chrome-side/personvern.html`. Ingen egen skjerm per verktøy.

Gamle nøkler (`lydPaa`, `lydStyrke`, møterom) beholdes som de er, så ingenting nullstilles hos Tor.

### 4. Verktøyene
| Verktøy | Status | Bygget på | Lisens |
|---|---|---|---|
| Avsender og møterom (Calendar) | inne | egen kode | – |
| Jevn lyd (YouTube) | inne | egen kode | – |
| Svart ny fane | 0.4.0 | egen kode | – |
| Mørk modus på nettsider og Google Docs | 0.4.0, alle rettelsene fra 0.5.0 | Dark Reader 4.9.135 (API-fila) + rettelsene for ca. 3000 nettsteder | MIT |
| Klikk bort kapselspørsmål | 0.5.0 | DuckDuckGo autoconsent 18.23.0 (`vendor/autoconsent/`) | MPL-2.0 |
| Hopp over sponsorer (YouTube) | 0.5.0 | egen kode, leser SponsorBlocks liste (sender aldri inn) | data CC BY-NC-SA 4.0 |
| Skjul nyhetsbrev-bokser og annet mas | 0.6.0 | uBlock Origins filterlister (`vendor/ublock/`), bare skjulereglene, egen liten motor (`moduler/mas.js`) | GPL-3.0 |
| Skjul mas om å logge inn: Googles «Fortsett som …»-boble (One Tap) stoppes overalt utenom google.com, Reddits innloggingsbokser skjules på teksten | 0.7.2 | egen kode (`moduler/innlogging-side.js` i sidens verden gjør `google.accounts.id.prompt` tom; `moduler/innlogging.js` skjuler boksene, også i skyggetrær). Logg inn-knappene virker. Nye nettsteder: legg teksten i `TEKSTER` | – |
| Over 18 + Fjern blir stående (23.12) | 0.7.36 | README | – |
| Feillogg: egne feil til app_feil i Supabase (app tors-verktoy, plattform chrome), høyst én gang i timen per feil og 40 i døgnet | 0.7.3 | egen kode (`kjerne/feillogg.js` i alle innholdsskript og sider, skriving i `bakgrunn.js`). Nye moduler: bruk `TV_FEIL(sted, feil)` eller `console.error('[Tors verktøy] …')` | – |
| Egne rettelser for mørk modus (`kjerne/egne-rettelser.json`, legges oppå Dark Readers). Første: Checkin, der rosa bakgrunn ble mørkerød – nå nøytral mørk | 0.7.4 | egen kode i `bakgrunn.js` (`rettelserFor`) | – |
| Fjern noe på siden: klikk velger, «Større» tar med det rundt, «Fjern», Angre-boble. Huskes per nettsted (`tv.fjern.sider`); «Vis igjen» i T-menyen, liste under Mas | 0.7.6, .37 | som Ro (`plukk.js`), for mus: stiplet ramme før klikket, ↑ Enter Esc (`moduler/fjern.js`) | – |
| Spør før nye faner: lenker med target=_blank og window.open stoppes; en liten linje øverst i siden spør «Ny fane: nettsted · Åpne · Åpne her · Alltid åpne · ✕» (forsvinner etter 20 s / Esc; Tor 20.12.2026: ikke stor popup). «Alltid åpne» (0.7.27, Tor 21.12.2026) åpner fanen og lar nettstedet du står på, med alle subdomener, åpne nye faner uten å spørre (samme nøkkel som Tillat i T-menyen). Ctrl-/Shift-/midtklikk går gjennom. «Nye faner her: Spør/Tillat» i T-menyen (`tv.faner.sider`), hovedbryter under Mas (`tv.faner.spor`) | 0.7.6 | egen kode (`moduler/faner.js`, `moduler/faner-side.js` i sidens verden, `nyFane` i `bakgrunn.js`) | – |
| Finere spoling i lange videoer (3 t+, alle `<video>`, YouTube viktigst): tre merkelapper «Del 1 · 0:00–1:05» over tidslinja med markører; klikk bretter ut en egen tidslinje for delen i et mørkt felt med blå kant (tre ganger finere), Esc eller samme del lukker. Spillerens egen tidslinje er urørt. Laget ligger i spillerens beholder (fullskjerm) i en lukket shadow root. Bryter `tv.scrubbing.paa` under YouTube (også i T-menyen der) | 0.7.7 | egen kode (`moduler/scrubbing.js`), skisse A | – |
| Reddit (gamle Reddit): det du har sett blir borte (lokalt register + Reddits Hide), reposts tas bort, Top/Best i forsiden, uten flair og sidefelt. Mer i README | 0.7.8 | egen kode (`moduler/reddit*.js`) | – |
| Blokker sporing, «Godta kapsler herfra» | venter (Tor 12.12: etter det andre) | Chromes `privacy` + `contentSettings`, ev. uBOL `easyprivacy` | – / GPL-3.0 |
| Slett kapsler når nettstedet lukkes | venter | egen kode med `browsingData` (ideen fra Cookie AutoDelete) | – |
| Fjern oversatte søketreff | trinn 3 | egen kode: Reddit `?tl=`, `translate.goog`, treff i Google etter lenkeadresse | – |
| YouTube-rydding: lang lydstyrkelinje, popout, uten Spill på TV/Autoavspilling, anbefalte, Shorts, Custom feed-raden; abonnementer lukket | 0.6.8 | egen kode (`moduler/youtube-rydding.*`, `moduler/youtube-volum-side.js`) | – |
| Lang lydstyrkelinje på Nebula (samme bryter som YouTube) + hjulet | 0.7.0 | egen kode (`moduler/nebula-volum.*`): Nebulas egen linje er en vanlig range-input, så boksen gjøres bare bredere | – |
| Lydstyrke etter hørselen + småfikser (YouTube, Nettsider), se Historikk 21.12; roligere YouTube-forside: 29.12 | 0.7.31–42 | egen kode | – |
| Musebevegelser som i gamle Opera (+ rocker) | 0.6.9 | gjenkjenningen fra smartUp Gestures (`zimocode/smartup`, js/event.js), resten egen kode (`moduler/musebevegelser.js`) | Apache-2.0 |
| Tekstretter (YouTube-teksting) | 0.6.0 | Tors egen Tekstretter 1.0.7, lagt i `tekstretter/` nesten uendret | – |

### 5. Mørk modus – slik virker den
- `mork-for.js` kjører før alt annet og legger et mørkt teppe over siden når systemet er mørkt, så den ikke blinker hvitt.
- `mork.js` måler om siden er mørk av seg selv når den er lest. Er den det, får den være i fred. Ellers slås Dark Reader på.
- Valg per nettsted (`tv.mork.sider`) overstyrer: «alltid» = mørk uansett, «aldri» = aldri rørt.
- Google Docs skriver teksten på et lerret. Der snus lerretet (Dark Readers rettelse). Bilder i dokumentet blir da også snudd.
- Dark Readers rettelser for ca. 3000 nettsteder ligger i `vendor/darkreader/rettelser.json`. `mork.js` spør
  `bakgrunn.js` om rettelsene for siden før mørk modus slås på.
- Ny Dark Reader-versjon og ferske rettelser: `python3 chrome/vendor/darkreader/oppdater.py <versjon>`.

### 5b. Mas
- **Kapselspørsmål:** `vendor/autoconsent/innhold.js` finner spørsmålet, `bakgrunn.js` sender reglene som gjelder siden
  og svarer «avvis». «La popups være her» i menyen (`tv.mas.unntak`) skrur det av for ett nettsted.
  Ny versjon: `python3 chrome/vendor/autoconsent/oppdater.py <versjon>`.
- **Nyhetsbrev-bokser og annet mas:** `moduler/mas.js` spør `bakgrunn.js`, som svarer med CSS som skjuler elementene
  (generelle regler + reglene for nettstedet). Samme unntak som over. Ferske lister: `python3 chrome/vendor/ublock/oppdater.py`.
- **Tekstretter:** `tekstretter/` er Tors Tekstretter 1.0.7. Endret: bruker `TV_SEND` (Dark Reader bytter ut
  `chrome.runtime.sendMessage`), spør bare hovedrammen fra vinduet, tilbake-knapp, ingen ekstra tillatelsesspørsmål.
  Innstillingene ligger i `chrome.storage.local` (ikke `tv.`-nøkler) som før. `bakgrunn.js` er derfor en modul.
- **Sponsorer:** `moduler/sponsor.js` spør SponsorBlock med de fire første tegnene av en hash av video-ID-en (så tjeneren
  ikke vet hvilken video), hopper forbi innslaget og viser en boble med «Angre» i spilleren. Bare kategorien sponsor.
  Har SponsorBlock ingen tider (helt nye videoer), brukes YouTube Premiums «Hopp fremover» (Tor 14.12.2026):
  `moduler/hopp-frem-side.js` (sidens egen verden) leser hoppene fra YouTubes data (`timelyActions`) og sender dem
  til `sponsor.js`. Aldri hopp de første 5 sekundene. Boblen sier «Hoppet frem» i stedet for «Hoppet over sponsor».
  Idé og dataform fra «Auto Jump Ahead for YouTube» (jiahongc, uten lisens – derfor egen kode, ikke kopiert).
  0.6.7 (Tor 15.12.2026: «jump ahead automatisk funket ikke»): leser også den nyere formen (SMART_SKIP-enheter med
  markører i `frameworkUpdates`) og svar som kommer med XMLHttpRequest. Reserve: `sponsor.js` trykker på YouTubes egen
  «Hopp fremover»-knapp når den dukker opp, og viser boblen bare hvis tiden faktisk hoppet. Funn logges i konsollen
  som «[Tors verktøy] Hopp fremover».

- **0.6.8 (Tor 15.12.2026):** SponsorBlock og «Hopp fremover» brukes nå SAMMEN. Feilen var at YouTubes hopp ble
  kastet hver gang SponsorBlock hadde noe for videoen (sett i Tors Chrome: dataene ble lest riktig, men ikke brukt).
  Et YouTube-hopp som starter inne i et SponsorBlock-innslag, hoppes ikke.

### 5c. YouTube-rydding (Tor 15.12.2026)
- `youtube-rydding.js` setter klasser på `<html>` ut fra bryterne (`tv.yt.*`), `youtube-rydding.css` skjuler ut fra dem.
- **Lang lydstyrkelinje:** YouTubes egen linje har bredden skrevet fast i koden (håndtaket går til 40 px uansett bredde),
  så den kan ikke strekkes med CSS. Den skjules og erstattes av en egen glider (156 px, tre ganger 52) i
  `youtube-volum-side.js` (sidens verden), som bruker spillerens `setVolume`/`unMute`, så YouTube husker lydstyrken.
- **Abonnementer:** lukket som standard; en pil til høyre for «Subscriptions» åpner dem. Trykk på selve ordet går
  til abonnementsfeeden som før. Huskes ikke mellom omlastinger (standard er lukket).
- **Popout:** knapp før fullskjerm-knappen, åpner videoen i bilde-i-bilde (Chromes eget svevende vindu).
- **Jevn lyd hang** (løst 15.12): se Historikk.

### 5d. Musebevegelser (Tor 15.12.2026)
- Tor ville ha Operas gamle bevegelser. Opera (Presto) og Vivaldis brukerflate er lukket kode. smartUp er åpen
  (Apache-2.0, arkivert 2024, Manifest V2), og Tor sa «start med dens gjenkjennelser så prøver vi». Bare
  retningsgjenkjenningen er tatt (L/R/U/D når musa har flyttet seg 10 px), med én endring: en ny retning må vare
  30 px før den teller, så skjelving ikke gir feil bevegelse. Plan B: Gesturefy (GPL-3.0, Firefox).
- Bevegelsene (høyre knapp): L tilbake, R fram, UD last på nytt, DR lukk fanen, D ny fane / lenken i ny fane
  (i bakgrunnen), UL åpne lukket fane igjen (bakgrunn.js husker de 25 siste adressene selv – ikke `sessions`, fordi en ny tillatelse slår av utvidelsen hos Tor til han godtar den; fanens historikk følger ikke med), DU dupliser, U til toppen. Rocker: hold høyre + venstreklikk
  = tilbake, hold venstre + høyreklikk = fram. Spor i én blåfarge og navnet på handlingen nederst mens du drar.
- Høyreklikk uten bevegelse gir vanlig meny. På Windows kommer menyen etter at knappen slippes, så den stoppes etter
  en bevegelse. På Mac/Linux kommer den når knappen trykkes ned – der kan menyen dukke opp (ikke løst ennå).

### 6. Åpne valg (Tor bestemmer)
- **Sponsorhopping:** avgjort 12.12.2026 – les SponsorBlocks liste. (Ingen løsning uten fellesskapet er dokumentert like god.)
- **uBlock:** avgjort 12.12.2026 – Tor vil ha den med. Inne fra 0.6.0, og utvidelsen er derfor GPL-3.0 (`chrome/LICENSE`).
  uBlock Origin Lites ferdigpakkede regler er låst til uBlocks egen kode, så vi bruker kildelistene deres og bare
  skjulereglene (ca. 9900). IKKE med: nettverksregler, skriptregler og uBlocks spesialvelgere – en boks kan altså
  bli skjult uten at siden slipper rullingen. Blir det et problem: neste steg er uBlocks nettverksregler via `declarativeNetRequest`.
- **Tekstretter i menyen:** Tekstretters eget vindu (Tors etablerte design) åpnes fra «Rett teksting» i menyen på YouTube
  og fra Innstillinger → YouTube. Skal det tegnes om til radene i skisse 2, trengs en ny skisse først.
- **Navn:** Tor foreslo «Annoyances-be-gone» / «Cleaner internet». Formålet er endret; navnet er fortsatt «Tors verktøy» til han bestemmer.
- **Googles regel om «ett formål».** Web Store forbyr utvidelser som samler urelatert funksjonalitet, også når
  de er private. Blir en versjon avvist for dette, er plan B to utvidelser: «Tors verktøy» og «Tors personvern».

### 6b. Utviklerkopi (Tor 14.12.2026)
Google bruker en til to dager på hver gjennomgang. Derfor har Tor en upakket utviklerkopi i
`C:\Users\Tor\Claude-prosjekter\tors-verktoy-utvikling` på Windows-PC-en, på kontoen han tester med (butikkversjonen
slått av der). Etter HVER push til `chrome/`: følg stegene øverst i `utviklerkopi.py`. Utviklerkopien ser selv
etter `utvikling.txt` hvert minutt og laster seg inn på nytt når den er ny, men ikke mens en fane spiller lyd.
Raden «Last inn ny versjon» i menyen (bare i utviklerkopien) gjør det med en gang.

### 7. Stoppunkter
1. **0.4.0** – svart ny fane, mørk modus, meny og innstillinger.
2. **0.5.0** – alle Dark Reader-rettelsene, kapselspørsmål, sponsorhopping.
3. **0.6.0** – uBlock-listene mot nyhetsbrev-bokser og annet mas (+ GPL-lisens), Tekstretter. Tor tester. *(her nå)*
3b. Oversatte søketreff.
4. Sporing og kapsler («Godta kapsler herfra», sletting ved lukking). Krever `privacy`, `contentSettings`,
   `browsingData` og ev. `declarativeNetRequest`.
Ved hvert stopp: hva virker, hva brukte det av kvote, hva er neste.

## Historikk
- 12.12.2026: Første skisse hadde alle bryterne i menyen. Tor: for mange, og personvern kom først langt nede –
  «det må være en settingsmeny for jeg skal ha langt, langt flere greier inn her». Skisse 2 valgt («Ja skissen er bra»).
- 12.12.2026: Tor ba om å bygge på andre utvidelser i stedet for å starte fra bar bakke. Tre undersøkelser gjort;
  valgene står i tabellen i punkt 4.
- 12.12.2026: Dark Readers API-fil la et innebygd skript i siden, som Chrome stopper i MV3. Løst med
  `vendor/darkreader/proxy.js` i sidens egen verden (`oppdater.py` lager den).
- 0.4.0 avviker fra skisse 2 på ett punkt: radene «Godta kapsler herfra» og «La popups være her» og kategoriene
  Personvern, Mas, Søk og Kalender vises ikke før verktøyene bak dem virker (regelen om ingen døde rader).
- 12.12.2026 (0.5.0): Tor spurte hvorfor Dark Readers rettelser ikke var med – nå er alle med. Han valgte uBlock Origin
  Lite, DuckDuckGo autoconsent og SponsorBlocks liste, ett formål («fikse internett»), og at kapsler og sporing venter.
  Raden «La popups være her» er nå i menyen, kategorien Mas på innstillingssiden.
- 12.12.2026 (0.6.0): «kjør ublock nå og tekstretter». Tor vil ikke laste opp zip selv – opplasting skal gå av seg selv
  som for iPhone-appene. Det krever nøklene i GitHub Secrets (se README «Oppsett»).
- 21.12.2026 (0.7.30): Fiken-advarsel (`moduler/fiken.js`): oransje bånd i store bokstaver, ramme og «⚠ IKKE OSLO» i fanetittelen hele tiden når Fiken er åpen på en annen bedrift enn Oslo (Tor: «99.99 % alltid Oslos regnskap»). Bryter `tv.fiken.oslo` under Mas. Detaljer i README.
- 15.12.2026 (5c) **Jevn lyd hang:** to samtidige tilkoblinger av samme video ga feil → feilboble → MutationObserver → ny tilkobling
  i evig løkke. Nå én tilkobling per video, mislykkede prøves ikke igjen, og observeren sjekker høyst én gang per bilde.
- 21.12.2026 (0.7.31) **Lydstyrke etter hørselen:** YouTubes linje er lineær i amplitude (50 % = −6 dB), så den ble
  først stille helt nederst. `youtube-kurve-side.js` (sidens verden, document_start) bytter ut `video.volume`:
  lyden ut blir linje^(5/3) (50 % ≈ −10 dB), mens YouTube leser sin egen verdi som før. Bryter i lydpanelet under
  Mindre bass og på innstillingssiden, nøkkel `tv.yt.kurve` (klassen `tv-yt-kurve`), på som standard.
- 21.12.2026 (0.7.32) **Småfikser («kjente irritasjoner», Tor: «gold mine»):** YouTube i `youtube-smaafiks-side.js`
  (sidens verden; klassene tv-yt-original/-kvalitet/-fart fra youtube-rydding.js): originalt lydspor (sporet med
  «original» i navnet) og originale titler (oEmbed, høyst fire hentinger om gangen), høyeste kvalitet, fart per kanal
  (localStorage på youtube.com). Kategorien **Nettsider** (`smaafiks.js`, alle sider og rammer): ekte datoer
  (`time[datetime]`, GitHubs relative-time, Reddits faceplate-timeago – YouTube-lister har ikke datoen, så de står
  som før), Tilbake til samme sted (sessionStorage per adresse, høyst 8 s, stopper når du rører siden), videoer uten
  autoplay (ikke på videotjenester/samtaler, ikke loop/kamera; brukeraktivering slipper gjennom), rene lenker
  (adressen vaskes med replaceState, lenker ved klikk/høyreklikk/dra, kopiert URL-tekst), liming (siden får prøve
  først; ble den stoppet og feltet er uendret, limes teksten inn) + høyreklikk/merking på gammelmåten
  (`smaafiks-side.js`), «Vil du ha varsler?» avvist (`varsler-side.js`, bare uten brukeraktivering), tekst i felt
  (chrome.storage.local, 20–20 000 tegn, ikke passord/kort/koder, slettes ved send/tomt felt/7 dager, boble
  «Hent teksten»; ikke Google Docs). Alle på som standard. Ingen nye tillatelser.
- 25.12.2026 (0.7.41) **Over 18 (Tor valgte 6A):** trykker bare når boksen ikke spør om noe annet enn alder/inngang.
  Heller la være enn å trykke på noe som sletter, publiserer eller melder av. **Tekst i felt:** det som er reddet fra før,
  slettes ikke av noen få nye tegn.
- 29.12.2026 (0.7.42) **Roligere forside på YouTube (Tor):** videoer fra kanaler han ikke abonnerer på, vises ikke under
  50 000 visninger (`tv.yt.minVisninger`). Fra abonnementene ser han alt. En knapp på miniatyren skjuler en video i 30 dager
  (`tv.yt.dempDager`) uten at YouTube får vite det, med Angre-boble. Resten hopper opp. Bare forsiden: søk, kanalsider og
  abonnementsfeeden er urørt. I tvil vises videoen. Knappen står til venstre for lyd- og CC-knappene som YouTubes
  forhåndsvisning har i hjørnet. Kode: `moduler/youtube-demp.*`, `moduler/youtube-abo-side.js` (abonnementene leses fra
  /feed/channels og sidemenyen, høyst én gang i timen).
- 29.12.2026 (0.7.43) **Angre etter hopp gjelder hele blokken** (Tor: «jeg må angre minst tre ganger alltid»). Før fredet Angre
  bare ett innslag, og neste bit av samme blokk ble hoppet over med en gang. Nå fredes tidsrommet, og innslag som starter
  inne i det eller høyst 3 s etter, fredes også. Hopp rett etter hverandre slås sammen: én boble, og Angre går til starten.
  Skjulte «Hopp fremover»-knapper trykkes ikke.
- 29.12.2026 (0.7.44) **Punktet Tor velger på tidslinja vinner over hoppingen:** klikker eller drar han til et punkt inne i et innslag
  (YouTubes tidslinje eller vår finere), spilles innslaget. Bare der han slipper teller. Piltaster hoppes som før.
