# Feiljakt – finne feil før Tor gjør det

**Før du ber Tor om noe eller melder et sikkerhetsfunn:** les «AVKLART MED TOR» øverst i `ctx` id `sikkerhetskart`. Det som står der, tas aldri opp igjen (Tor 22.12.2026).

Laget 4.12.2026 (Tor: «sett opp en rutinemessig gjennomgang for å lete etter bugs og fikse dem før jeg oppdager dem selv»).
Gjelder alle appene. Les denne før du leter etter feil, og når du bygger noe nytt – mønstrene under er de som har gitt Tor feil før.

## Feilene Tor har meldt (28.11–4.12.2026), sortert etter type
Kilde: historikken i ctx (`p-*-logg`). Hver type har et kodemønster som `feil-sjekk.py` leter etter.

| Type | Det Tor merket | Eksempler | Mønster i koden |
|---|---|---|---|
| **Hakker / henger** | «umulig å scrolle», «tastaturet hang», «henger» | Gjøreliste 4.12 (score regnet i sorteringen, ~7000 datoformatere), Brev 3.12 (hele søkeindeksen filtrert på hovedtråden for hvert tegn) | Tungt arbeid i `body`, i sortering eller per tastetrykk; `DateFormatter()` laget på nytt |
| **Treg lukking** | «Lagre tok for lang tid», «avkryssing tok 1–2 s», «varseltrykk tok 30 s» | Almanakk 2.12, Gjøreliste 3.12, Brev 3.12 | `await` nettkall før `dismiss()`; full oppdatering der én ting holdt |
| **Laster for lite / mangler** | Fakturaer som aldri dukket opp, lok som ikke ble funnet, tom liste ved start | Brev 2.12 (skjult innboks skjulte e-post som bare lå der – KRITISK), Jobb 29.11 (gammel lokparkering-side) | Filter som skjuler for mye; gammel hurtigbuffer; Supabase-kall uten sider (stopper stille ved 1000 rader) |
| **Laster for mye / unødig** | Spinner som flytter kalenderen, alt hentes på nytt | Almanakk 2.12 (sirkelen ved månedsnavnet), nettsiden (lastet ~250 kB historikk hver gang) | Henter hele tabeller/tekster som ikke vises; laster på nytt ved hver `onAppear` |
| **Knapp borte** | Send gjemt i «…», verktøylinja forsvant, søkefelt ikke synlig | Brev 4.12 (tastatur + Live Activity), Almanakk 29.11 (søk i samme navigasjon), Brev 29.11 | For mange knapper i verktøylinja; egen `NavigationStack` inne i en annen; knapp byttet ut med hjul |
| **Vises som ikke skal** | Outlook-historikk i e-posten, tomt felt under e-posten, forslag med feil dato | Brev 4.12 (to ganger) | Høyde målt feil; skjul-regler som ikke dekker alle avsendere |
| **Hopper / feil rad** | Lista hoppet ved arkivering, Kopi-feltet flyttet seg og appen krasjet | Brev 4.12, Brev 1.12 | `id: \.offset`, ustabil `id`, felt som flyttes når forslag dukker opp |
| **Husker feil** | Gammel e-post åpen etter flere timer, gammel e-post vist før den nye fra varsel | Brev 4.12 (to ganger) | Gjenoppretting uten tidsgrense; to samtidige navigasjoner |
| **Samtidighet** | Gamle e-poster fra 2012 i innboksen, «No body structure» | Brev 2.12 | To operasjoner på samme IMAP-tilkobling; to chatter som pusher samtidig |
| **Rå feiltekst** | «NSURLError -1005» med dump | Brev 4.12 | `error.localizedDescription`/HTTP-tekst rett til Tor – oversett til norsk, ett forsøk til ved nettfeil |
| **Endring forsvinner** (gjennomgangen 7.12) | Avkryssing, notat eller hendelse borte etter et kort avbrudd | Gjøreliste, Hjem, Almanakk, Møter | Køen fjerner endringen ved alle feil; lokal lagring kalles ikke etter endring |
| **Sendt to ganger** (gjennomgangen 7.12) | Samme e-post eller bilag to ganger | Brev (Send, «Send til Fiken», «Send senere»), Regnskap | Ingen sperre mens kallet pågår; nytt forsøk etter tidsavbrudd |
| **Dato/tid** | «I dag» var søndag, heldag kunne ikke bli klokkeslett, nattevakt som prikker | Jobb 28.11, Almanakk 30.11 og 1.12 | Tidssone, heldagsdatoer, hendelser over midnatt |

## Verktøyet: `.github/scripts/feil-sjekk.py`
```
python3 .github/scripts/feil-sjekk.py            # alle treff, gruppert etter type
python3 .github/scripts/feil-sjekk.py --nye      # bare det som er nytt siden grunnlinja (design/feil-grunnlinje.json)
python3 .github/scripts/feil-sjekk.py brev-ios   # én mappe
python3 .github/scripts/feil-sjekk.py --lagre    # senk grunnlinja etter opprydding (kan bare synke, 21.12.2026 – nye treff legges ikke inn uten Tors ja)
```
Sjekken stopper ingen bygg. Hvert treff er en **kandidat** som må vurderes – mange er ufarlige (f.eks. formatter i en funksjon som kjøres én gang).
Grunnlinja 4.12.2026: 284 treff, de fleste gamle formatere og faste pauser.

## Slik er feiljakten bygget opp (Tor 4.12.2026: «ikke sjekk gammel kode om og om igjen»)
Tre lag. De to første er gratis; Claude-kvoten brukes bare der det trengs vurdering, og bare på det som er nytt.

1. **Når koden skrives (gratis – chatten har alt oppe):** app-chatten kjører `feil-sjekk.py --nye <app>` og går gjennom sin egen diff mot sjekklista under før push. Billigste sted å fange en feil.
2. **Vakta i databasen (gratis, hver natt 05:33):** `feiljakt_vakt()` (pg_cron `feiljakt-vakt`) finner det ingen ser i koden og skriver det i tabellen `feiljakt_funn`:
   tabeller som nærmer seg 1000-radersgrensen, databasen som vokser mot 500 MB (gratisplanen blir skrivebeskyttet da – størrelsen logges per dag i `feiljakt_storrelse`),
   databasejobber som feiler eller har stoppet, nye krasj/heng-rapporter, banksynk som feiler. Den rydder også loggen over databasejobber (vokste ~5000 rader i døgnet).
3. **Claude-gjennomgang (planlagt oppgave «Feiljakt i appene», onsdag og søndag kveld):** starter med en billig sjekk og avslutter med en gang hvis ingenting er nytt.
   Ellers leser den **bare det som er endret siden sist** – `git diff <siste gjennomgåtte commit>..HEAD` (lagret i `feiljakt_status` id `kode`) og Edge-funksjoner med ny versjon (id `edge`) –
   pluss nye rader i `feiljakt_funn` og hva Tor har klaget på. Kostnaden følger mengden ny kode, ikke størrelsen på hele kodebasen.

### Feilregisteret (Tor 4.12.2026)
Alle feil som blir funnet – av vakta, feiljakten, app-chattene eller Tor – får én rad i Supabase-tabellen `feiljakt_funn`
(app, kategori, alvor, hva som var galt, hva som ble gjort + commit). Det er oversikten over alt som er funnet og tettet,
og grunnlaget for bedre skript og filtre senere: går en kategori igjen, lag et nytt mønster i `feil-sjekk.py`.
**App-chatter:** når du retter en feil Tor har meldt, legg den i registeret også (kilde `tor`).
Gammel kode (før 4.12.2026) leses ikke av de faste kjøringene. Den er delt i fem omtrent like store grupper (~700 kB kode hver) i `feiljakt_status` id `gammel`:
1) brev-ios · 2) jobb-ios, jobb-android, felles · 3) brev-mac, gjoreliste-ios/-mac, gjoreliste · 4) mote-ios/-mac/-web, budsjett-ios/-mac, regnskap-ios · 5) supabase/functions, almanakk-ios/-mac, hjem-ios/-mac, hjem, hjem-android.
Tor starter den planlagte oppgaven «Feiljakt – gammel kode (neste gruppe)» selv når han har kvote til overs (eller skriver «kjør feiljakt gammel kode» i en chat). Vakta legger en påminnelse i gjørelista hver lørdag til alle fem er ferdige.
Hver kjøring avslutter med en rapport (én linje per feil) i chatten «Feiljakt i appene» og et push-varsel når noe er funnet.

**Krasj og diskskriving:** når et `krasj-…`-funn settes til rettet, sett også versjonen rettingen er i, i `feiljakt_status` id `krasj-rettet-i` (`{"brev-ios": "0.242"}`). Ellers åpner vakta funnet igjen på rapporter fra eldre versjoner (22.12.2026).

### Hva gjennomgangen ser etter
- Mønstrene i tabellen over (`feil-sjekk.py --siden <commit>`).
- I selve diffen, også det skriptet ikke kan se: logikkfeil, feil i kø/synk uten nett, data som kan gå tapt, dobbeltsending, tidssone/dato, ting som ikke er bygget i alle utgavene (iPhone/Mac/nett), sikkerhet (nøkler i koden, tabeller uten RLS, Edge-funksjoner uten tilgangssjekk), og om en feil Tor har meldt finnes i andre apper også.
- Om en retting faktisk holdt: klager Tor på det samme igjen, er det en tilbakefallsfeil – merk den høyt.

### Regler for gjennomgangen
- Rett bare ekte feil som er små og trygge, én app per commit, øk versjonen, `git pull --rebase` rett før push, følg BYGG.md. Aldri design, menyer, navigasjon eller oppsett (CLAUDE.md). Ikke rør Vaner eller Elisabeths data – foreslå heller.
- Det som trenger Tor eller er stort: én liten oppgave i gjørelista (id `feil-…`, prosjekt `oppsett`), høyst 3 i uka. Sett funnet til `sett` i `feiljakt_funn` med notat.
- Store differ: les etter risiko (nett, lagring/kø, sletting, synk, lister, innlogging), høyst ca. 4000 linjer; noter resten i ctx `p-feiljakt` til neste gang.
- Avslutt med å lagre ny `kode`-commit og `edge`-versjoner i `feiljakt_status`, og én datert linje i `p-feiljakt-logg`.

### Sjekkliste før push (alle app-chatter)
- [ ] Lukkes ark/kort før nettkallet er ferdig? Har nettkallene tidsgrense?
- [ ] Hentes lister fra Supabase med filter eller side for side?
- [ ] Gjøres noe tungt (formatering, sortering, filtrering) per rad eller per tastetrykk på hovedtråden?
- [ ] Har lister stabile ID-er (ikke `\.offset`)?
- [ ] Vises knappene fortsatt med tastatur oppe, i smalt vindu og på den indre skjermen?
- [ ] Er endringen gjort i alle utgavene av appen?
- [ ] **Kø uten nett:** fjernes en endring fra køen bare når den er lagret, eller når feilen skyldes selve raden (4xx)? Ved 408/429/5xx og utløpt innlogging skal den bli liggende (gjennomgangen 7.12.2026: Gjøreliste, Hjem og Almanakk mistet endringer).
- [ ] **Dobbelttrykk:** kan Send, Lagre, Lag eller «Send til Fiken» trykkes igjen mens første forsøk pågår? Sett en sperre (flagg eller ID-sett) før nettkallet, og slå av knappen mens det pågår (Brev, Hjem, Møter, Gjøreliste 7.12.2026).
- [ ] **Tidsavbrudd på skrivekall:** kan serveren ha utført kallet selv om appen fikk tidsavbrudd (Fiken, «Send senere», Budsjett)? Prøv ikke på nytt blindt – sjekk først, eller gi kallet en unik nøkkel serveren husker.
- [ ] **Stille feil:** står det `try?` foran noe som lagrer, laster opp, sletter eller sender? Da må Tor få en kort norsk melding når det feiler.
- [ ] **Sletting og utlogging:** kan noe slettes med ett sveip uten angre-boble, eller forsvinner usendte endringer ved «Logg ut»? Angre-boble, eller bekreftelse som sier hva som går tapt.
- [ ] **Offentlig repo:** ingen ekte navn, beløp, e-postadresser eller nøkler i kode, kommentarer eller commit-meldinger. Bruk «Ola Nordmann» og «1 234,56» i eksempler.

## Når du bygger noe nytt (alle app-chatter)
- Kjør `python3 .github/scripts/feil-sjekk.py --nye <app> --bestilt "feil: <hva>"` før push (planlagte oppgaver: `--bestilt "planlagt: <oppgave>"`; uten `--bestilt` stopper den, se CLAUDE.md). Nye treff: rett dem eller forklar i commit-meldingen hvorfor de er greie.
- Lukk ark først, gjør nettarbeidet i bakgrunnen. Nettkall har tidsgrense (15–20 s).
- Lister fra Supabase: filter eller side for side. Aldri anta at du får alle radene.
- Har appen flere utgaver, rett feilen i alle (CLAUDE.md).


## Label i knapp med ramme → høy pille uten tekst (Tor 15.12 og 18.12.2026, fem ganger)
`Button { } label: { Label("Purr", systemImage: …) }` med `.buttonStyle(.bordered)` kan SwiftUI vise som bare symbol i en høy, smal pille når raden er trang (lister, kort, ark). `fixedSize`, `minHeight` og `ViewThatFits` rundt Label hjelper ikke. **Bruk `KnappEtikett`** (Gjøreliste `SpillViews.swift`: egen `Text` + `Image`, `fixedSize`, fast høyde). `feil-sjekk.py --nye` stopper pushen (exit 1) når en ny eller endret linje har mønsteret (`label-knapp`, fra 21.12.2026; før det var det bare et varsel). Gamle steder stopper ikke. Unntak: `// sjekk-ok: <grunn>` på linja.

## ForEach rett i ForEach inne i ViewThatFits krasjer appen (Hjemme 0.8.0, 28.12.2026)
«Som bare krasjer»: iPaden stoppet hver gang veggen åpnet med minst to hendelser i den lave kalenderflisa. For hvert antall rader prøvde flisa to avstander i en indre `ForEach([8.0, 3.0], id: \.self)`, så id-ene gikk igjen for hvert antall, og `ViewThatFits` stopper appen med «child view IDs must be unique». I andre beholdere er det bare et varsel. **Lag én liste med alle forsøkene, med egne id-er, og én `ForEach`** (se `Forsøk` i `VeggKalender.swift`). En beholder imellom (`VStack { ForEach … }`) er greit.
`feil-sjekk.py --nye` stopper pushen når mønsteret finnes i appen eller i `felles/` (`nostet-foreach`, prøv regelen med `--selvtest`). Prøven i `BYGG.md` punkt 8 fant ikke feilen med tom kalender: **prøv alltid med fylte data også.**

## Appen frøs ved start: to tråder målte tekst for første gang samtidig (Hjemme 0.8.0–0.8.2, 28.12.2026)
Appen startet, men svarte aldri, uten krasjrapport. Hovedtråden (SwiftUI) og React Natives tråd satte opp hver sin tekstklasse i systemet samtidig og ventet på hverandre for alltid. Det skjedde i 9 av 30 starter i simulatoren med fliser fra Swift i React Native-veggen. **Rettet** ved at appen måler litt tekst før React Native startes (`varmOppTekst` i `ReactVegg.swift`); fjern den aldri. Prøven i `BYGG.md` punkt 8 starter appen åtte ganger etter hverandre og skriver ut hvor alle trådene står hvis den henger. **Henger en prøve én gang, er det en feil å finne, ikke «treg Mac».**
