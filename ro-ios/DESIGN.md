# Ro – designbeslutninger

## GJELDER NÅ
- **Hva Ro er** (Tor 15.12.2026): iPhone-app der hovedfokus er en **Safari-utvidelse** som letter weblesing.
  Appen er stedet for alle innstillinger; utvidelsen gjør jobben i Safari.
- **Egen app, ikke Tors verktøy** (Tor 15.12.2026): Chrome-utvidelsen i `chrome/` er for Windows-desktopen, der han
  gjør helt andre ting. **Ingen funksjonsparitet.** Ta aldri inn Chrome-funksjoner (Tekstretter, Jevn lyd,
  musebevegelser, avsender/møterom, YouTube-teksting) uten at Tor ber om det. Bibliotekene fra andre (Dark Reader,
  DuckDuckGo autoconsent, uBlock-listene) er kopiert hit i `Utvidelse/vendor/` og har egne innstillinger.
- **Funksjonene Tor har bedt om:** avvise kapselspørsmål, skjule nyhetsbrev-bokser og annet mas, innloggingsbokser og
  popups om innlogging, plagsom reklame og forstyrrende animasjoner, blokkere nettsteder, skjule Shorts/Reels, stoppe
  endeløs rulling, anti-prokrastinering (pusterom), og mørk modus som Dark Reader-erstatning. Flere småting kommer.
- **Skissen 15.12.2026** («Bygg som skissen»), fem skjermer:
  1. **Første start** – vises i Verktøy-fanen til appen har sett at utvidelsen er i bruk: stegene i Innstillinger,
     «Åpne Innstillinger» (prominent). Steg 4 «Åpne en nettside i Safari» er lagt til fordi appen bare kan se at
     utvidelsen er på når Safari har spurt den (iOS har ingen måte å spørre direkte).
  2. **Verktøy** – brytere: Les roligere (Mørk modus «Følger systemet», kapselspørsmål, nyhetsbrev og mas,
     innloggingsbokser, plagsom reklame og animasjoner) og Fokus (Shorts og Reels, endeløs rulling – av som standard).
  3. **Fokus** – blokkerte nettsteder med regel i grå linje; «+ Nytt nettsted» (Tor 25.12.2026, skisse 1B): på iPhone
     en stor, fylt knapp i appens farge nederst på selve siden, ikke i søylen (bevisst unntak fra designregelen om
     egne linjer, bare her; `safeAreaBar`, så siste rad kan rulles fri). På Mac står den i verktøylinja som før.
     Ny og eksisterende bruker samme side (`BlokkeringSkjerm`): Alltid / Tider (dager + fra–til), og bryteren
     **Pusterom** (vent 10 s, så åpent i 10 min). Tor 20.12.2026 (vedtatt fra forslag): det globale
     «Kan åpne likevel» og modusen Pusterom er slått sammen til denne ene bryteren per nettsted. Slett inne på siden og som sveip;
     angres i boblen.
  4. **Menyen i Safari** (puslebiten i adressefeltet) – bare det som gjelder nettstedet du står på: Mørk modus her
     (Følg/Mørk/Lys), Fjern noe på siden, Blokker nettstedet, Pause verktøyene her, Åpne appen.
  5. **Blokkert side** – «Du ville holde deg unna X», Tilbake (prominent), «Åpne likevel om 10 s» → «Åpne i 10 minutter».
- **Fjern noe på siden** (Tor 19.12.2026): linja øverst har Fjern (prominent), Mindre, Større, Avbryt. Større tar med
  det rundt; Mindre går ett steg tilbake mot det han trykket på. Etter Fjern og Blokker: Angre i boblen nederst.
- **Endeløs rulling** (skisse 6 A, Tor 21.12.2026): liten boble nederst «Du har rullet i 10 minutter» med «Last mer»
  og «Til toppen». Feil: oransje banner øverst med «Prøv igjen» (appen og Safari).
- **Faner (3):** Verktøy, Fokus, Nettsteder. Nettsteder viser det som er gjort per nettsted fra menyen
  (låst mørk/lys, fjernede ting, pause), og alt kan angres der («Vis igjen», «Nullstill»).
- **Indre skjerm** (skissen 17.12.2026, Tor: «Ja»): Safari viser mobilsider like store på den indre skjermen.
  Verktøy har gruppa «Indre skjerm» med raden «Visning» → siden `IndreSkjerm`: Som Safari / Zoom ut / PC-visning
  (standard PC-visning), «Størrelse når Ro zoomer ut» (75 %) og «Mindre overskrifter» (på). Per nettsted: raden
  «Indre skjerm her» i menyen i Safari (Følg appen / Som Safari / Zoom ut / PC-visning), vises og nullstilles under
  Nettsteder. Den ytre skjermen røres aldri.
- **Sider med egen mørk modus** (Tor 17.12.2026): Ro sin mørk modus overstyrer dem aldri når den følger systemet –
  siden følger telefonen selv. Kjennes igjen på `<meta name="darkreader-lock">`, `<meta name="lokmann-morkmodus">`
  eller `<meta name="color-scheme">` med «dark» (i tillegg til målingen av om siden allerede er mørk). Låser Tor
  nettstedet til Mørk/Lys i menyen, gjelder låsen; på Lokmann-sidene (oslo.lokmann.no, jernbanekonferansen.no) sendes
  ønsket til sidens egen mørk modus i stedet for Dark Reader. Ingen ny skjerm eller knapp.
- **Mac** (skissen 23.12.2026, Tor: «ja»; han bruker Safari på Mac): egen app i `ro-mac/`, samme bundle-ID, samme
  skjermer og utvidelse som iPhone. Faner øverst, brytere som på Mac. Første start: «Åpne Safari-innstillinger».
  Ingen «Indre skjerm» på Mac. Endrer du en skjerm eller utvidelsen, gjelder det begge.
- **Hopp over sponsorinnslag** (samme skisse, iPhone og Mac): bryter øverst under Fokus, på som standard, bare YouTube
  i Safari (`Utvidelse/moduler/sponsor.js`, SponsorBlocks liste). Boble «Hoppet over sponsor» med Angre.
  Under den (bare når den er på), avslått som standard: intro, avslutning, egenreklame, «lik og abonner».
- Alt lagres i det du trykker. Ingen bokser som må trykkes bort. Sletting angres i boblen nederst.
- **Farge:** rolig grønnblå (`AccentColor`, #2E8B7A / #4FC4AA i mørk). Ikonet: sol over tre rolige bølger.

## Teknikk (det som ikke synes)
- **Innstillingene deles via nøkkelringen**, gruppa `58JTXHRBED.no.sparhell.ro` (`Delt/RoInnstillinger.swift`).
  Ikke app-gruppe: den krever lokal signering i bygget (som Gjøreliste), nøkkelringgruppa er med i alle profiler.
- Utvidelsen spør appen gjennom `SafariWebExtensionHandler` (`hent` / `lagre`). Endringer flettes: begge
  sender med hva de sist visste (`grunnlag`/`roGrunnlag`), så en endring i Safari og en i appen begge blir med
  (`RoInnstillinger.flett`, 25.12.2026). Samme ting endret begge steder: den som lagrer sist, vinner.
  Utvidelsen har en kopi i `storage.local` (nøkkel `ro`) så sidene ikke må vente på appen.
- Nøklene i `RoInnstillinger` og `Utvidelse/felles.js` (`STANDARD`) må være like.
- `Utvidelse/` kopieres til roten av `RoUtvidelse.appex` av byggesteget «Kopier utvidelsen» (Safari vil ha
  `manifest.json` i roten).
- Safaris app-banner øverst («CNN … Vis») fjernes under «Plagsom reklame» ved å ta bort `<meta name="apple-itunes-app">` før siden er lastet (Tor 15.12.2026).
- Reklame stoppes med regelsettet `Utvidelse/regler/reklame.json` (reklamenettverk, bare tredjepart) og skjules med
  velgere i `moduler/rydd.js`. Pause for et nettsted slipper reklamen gjennom der.
- **Indre skjerm** gjøres av `moduler/indre.js`: skriver om viewport-taggen (PC = 1024 pt bredt, zoom = skjermbredde
  / zoom). Indre skjerm = smaleste skjermside ≥ 600 pt. Blir innholdet smalere enn 60 % med PC-bredde, regnes siden
  som bare mobil, og Ro zoomer ut i stedet. Overskrifter over 26 px tas ned. Ekte «Be om datamaskinversjon» (annen
  nettleser-ID) gjøres ikke – ikke prøvd om Safari tillater det fra en utvidelse.
- Dekker to blokkeringer samme nettsted (google.com og news.google.com), er ett pusterom nok for nettstedet han åpnet; google.com
  er fortsatt stengt. Er en av dem uten pusterom, stopper den. Regelen ligger i `RO.stopper` (`felles.js`), prøvene i
  `ro-tester/blokkering.test.mjs` (`node --test ro-tester/*.mjs`), 22.12.2026.
- **Virker bare i Safari** – ikke i YouTube-, Instagram- eller TikTok-appene, og ikke i nettlesere inne i andre apper.

## Historikk
- 25.12.2026: 0.1.18 – «Nytt nettsted» er flyttet fra søylen til en stor knapp nederst på Fokus-siden (iPhone). «+» ble stående øverst i søylen på Duo, og Tor valgte skisse 1B.
- 23.12.2026: 0.1.14 – Mac-app og hopp over sponsorinnslag (Tor: «kan Ro også funke i Safari på mac og ha sponsorblock», «ja» til skissen).
- 17.12.2026: 0.1.3 – Indre skjerm: PC-visning, zoom ut og mindre overskrifter når telefonen er brettet ut (Tor: «Ja» til skissen).
- 15.12.2026: 0.1.1 – app-reklamen øverst i Safari fjernes (Tor: «Kan den også fjerne reklame for appene til nettsidene på toppen?»).
- 15.12.2026: Første versjon (0.1.0) etter skissen, Tor: «Bygg som skissen», navn «Ro».
- 23.12.2026: 0.1.15 – fire valg under sponsorhoppet (Tor: «hvordan kan jeg skru på de optional tingene», «ja»).
