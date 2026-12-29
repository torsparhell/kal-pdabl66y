# Hjem for Mac

Mac-utgaven av hjem-huben (Tor 2.12.2026). Samme app i App Store Connect som iPhone/iPad («bumhjem», bundle-ID `no.sparhell.hjem`), bygget av `.github/workflows/hjem-mac.yml`.

Den deler data- og synkkoden med iPhone-appen: `hjem-ios/Hjem/API.swift`, `Models.swift`, `Store.swift`, `Vaer.swift` og `Krasjrapport.swift`. Hold dem plattformnøytrale (`#if os(iOS)` rundt UIKit/WidgetKit). Skjermene er egne Mac-skjermer i `HjemMac/`.

## Innhold
- **Sidepanel som i Påminnelser:** Oversikt · Handleliste · Huskeliste · Beskjeder · Gjøremål · Kalender · Sparing · Julegaver · Huset. Tall i sidepanelet for det som venter.
- **Oversikt:** klokke, været med regnvarsel, husk i dag, siste beskjed, kalender i dag og i morgen, handleliste med rask innlegging, gjøremål, sparing med graf og mål, og huset (lys, støvsuger, bilen).
- **Lister:** avkrysning, frist (i dag, i morgen eller dato), høyreklikk, sveip med to fingre, ⌫ sletter, angre-boble nederst (og ⌥⌘Z).
- **Beskjeder:** les alle, tegn med mus eller styreflate (samme strekformat som iPhone, Android og nettsiden).
- **Gjøremål:** hjem-oppgaver med frist i dag og festede oppgaver fra gjørelista; «Fest oppgaver» velger hvilke. Avkrysning krysser av i gjørelista.
- **Kalender:** neste sju dager fra kalenderne på Mac-en (velg hvilke under Innstillinger → Kalendere).
- **Sparing:** bare sparekontoene (`hjem_sparing`), graf siste år, sparemål med «i rute» (lagret i `hjem_innstillinger.sparemal`, som nettsiden også leser).
- **Julegaver:** Elisabeths ark, avkrysning begge veier.
- **Huset:** lys, «Alle av», støvsuger, forvarming av bilen (signert når Macen er meldt inn, bare varme), musikk (spill, neste, volum) og lydbok-scriptet.
- **Menylinjen:** hus-ikonet viser vær, husk i dag, handleliste med rask innlegging og siste beskjed. Appen synker videre derfra når vinduet er lukket.
- **Wi-Fi-vakt (20.12.2026):** sier fra med et macOS-varsel når Mac-en er på 2,4 eller 5 GHz og et 6 GHz-nett er tilgjengelig med sterkt signal (én gang per økt). Gul rad øverst i menylinjevinduet med «Bytt», grå linje når Mac-en er på 6 GHz. «Bytt» og varselet åpner Wi-Fi-innstillingene – en sandkasse-app får ikke bytte nett selv. På 6 GHz skannes det aldri (skanning gir et kort hikk, dårlig for strømming); ellers hvert 2. minutt. Trenger posisjonstilgang for å se nettnavn. Bryter i Innstillinger → Generelt. Bare Mac – iPhone kan ikke lese Wi-Fi-bånd.
- **Start ved innlogging:** bryter i Innstillinger → Generelt (SMAppService), så vakta og varslene alltid går.
- **Varsler:** vanlige macOS-varsler om nye beskjeder til deg og ting andre legger på listene (appen henter hvert 20. sekund).
- **Uten nett:** samme kø og lager som iPhone-appen.

Hurtigtaster: ⇧⌘N ny beskjed, ⌘1–9 seksjonene, ⌘R oppdater, ⌥⌘Z angre sletting, ⌘, innstillinger.

Innlogging: be om den ved oppstart; mangler den, står «Logg inn …» nederst i sidepanelet.
