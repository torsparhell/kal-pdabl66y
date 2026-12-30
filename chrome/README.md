# Tors verktøy (Chrome-utvidelse)

Én felles Chrome-utvidelse for Tors egne verktøy (Tor 11.12.2026: «én stor fellesutvidelse på Web Store»).
Hvert verktøy er en modul i `moduler/` og kobles inn i `manifest.json`. Felles ikon i `ikoner/`.

**Les `DESIGN.md` før du endrer noe:** skjermene (menyen på T-knappen og Innstillinger), hvordan et nytt verktøy
legges til, hva som er lånt fra andre utvidelser, og stoppunktene. Test før push: last `chrome/` inn i Chrome for
Testing med Playwright (`--load-extension`) – mørk modus, menyen og innstillingssiden ble testet slik 12.12.2026.

| Modul | Side | Hva |
|---|---|---|
| `avsender-moterom` | calendar.google.com | Viser ved Lagre hvem invitasjonen sendes fra, og «Book Møterom» over gjestelista (skisse B, 11.12.2026). |
| `lydutjevning` | youtube.com | Knapp «Jevn lyd» i spilleren ved siden av lydstyrken (skisse B, 11.12.2026): på/av og styrke 0–100 %. Løfter lav lyd, demper smell, fast tak. **Null forsinkelse** – ingen framsyn (Tor er svært følsom for lydforsinkelse). Lydbehandlingen ligger i `lydutjevning-prosessor.js` (AudioWorklet). |
| `mork` (+ `mork-for`, `mork-rettelser`) | alle nettsider | Mørk modus med Dark Reader (MIT, `vendor/darkreader/`). Følger systemet, lar sider som alt er mørke være, og kan låses per nettsted i menyen. Dark Readers rettelser for ca. 3000 nettsteder (også Google Docs) er med. |
| autoconsent (`vendor/autoconsent/`) | alle nettsider | Klikker bort kapselspørsmål og svarer nei (DuckDuckGo autoconsent, MPL-2.0). Unntak per nettsted i menyen. |
| `mas` (+ `vendor/ublock/`) | alle nettsider | Skjuler nyhetsbrev-bokser, varselspørsmål og annet mas med uBlock Origins filterlister (GPL-3.0). Bare skjulereglene. |
| `tekstretter/` | youtube.com | Tekstretter 1.0.7: retter feilhørte ord i automatisk teksting med appen Lokal KI på PC-en, Chromes innebygde KI eller Claude. Eget vindu fra menyen. |
| `sponsor` | youtube.com | Hopper over sponsorinnslag. Leser SponsorBlocks liste (CC BY-NC-SA 4.0, sponsor.ajay.app), sender aldri inn noe. Boble med «Angre». |
| `youtube-demp` (+ `youtube-abo-side`) | youtube.com, forsiden | Tor 29.12.2026: skjuler videoer under 50 000 visninger fra kanaler du ikke abonnerer på, og har en knapp på miniatyren som skjuler en video i 30 dager (id og dato i `chrome.storage.local` `tv.yt.dempet`). Resten hopper opp. Knappen står til venstre for YouTubes egne lyd- og CC-knapper. |
| `fjern` | alle nettsider | «Fjern noe på siden» fra T-menyen: klikk velger, «Større» tar med det rundt, «Fjern» (som Ro). Linja blir stående etter «Fjern» til «Ferdig» (23.12.2026). Huskes per nettsted, «Vis igjen» i menyen. |
| `alder` | alle nettsider | Svarer ja på «Er du over 18?» (23.12.2026). Bare når boksen faktisk spør om alder – tallet 18 alene (klokkeslett, dato, beløp, antall) teller ikke (25.12). Trykker ikke når boksen spør om noe annet enn alder/inngang, eller nevner sletting, publisering, avmelding o.l. (25.12). Ikke fødselsdato eller ID. |
| `faner` (+ `faner-side`) | alle nettsider | Spør før nye faner: menyen på T-ikonet åpner seg og spør før en lenke eller nettside får åpne ny fane. Tillat per nettsted i menyen, eller «Alltid åpne» i linja (gjelder nettstedet med alle subdomener). |
| `scrubbing` | alle nettsider | Finere spoling i videoer på 3 timer eller mer (skisse A, 18.12.2026): tre merkelapper «Del 1 · 0:00–1:05» over tidslinja; klikk bretter ut en egen tidslinje for delen (tre ganger finere). Esc lukker. Bryter under YouTube i Innstillinger. |
| `reddit` + `reddit-sett` | old.reddit.com, www.reddit.com (gammelt utseende) | Det du har sett i X sekunder blir borte neste gang lista lastes, også med Reddits Hide (appen følger med). Reposts av det du har sett (samme miniatyr-fingeravtrykk, dHash, eller samme lenke) tas bort. Top (i dag) og Best blandes inn i Hot på forsiden. Uten flair og sidefelt (settes med en gang fra et hurtiglager i sidens localStorage). En tynn blå nedtelling ved brukernavnet øverst til høyre viser tiden til det som er på skjermen regnes som sett (det som har lengst igjen; scroller du forbi på kortere tid, telles det ikke). Fra 0.7.10: Wikipedias infoboks skjult; mørkere bilder (tekst på hvitt snus, lyse foto dempes, klikk viser originalen); bilder og video høyst halv skjermhøyde; aldri lyd uten at Tor slår den på, lang lydstyrkelinje under video; video og tekstinnlegg utvides av seg selv; tekstinnlegg høyst 35 % av skjermen med «Vis alt»; artikkellenker får beskrivelse og hovedpunkter (Chromes innebygde Summarizer i Tekstretters offscreen-dokument); 1 eller 2 kolonner (skisse B, valg oppe til høyre). Registeret ligger lokalt i IndexedDB `tv-reddit` (bakgrunnsdelen `reddit-sett.js`). |
| `nyfane/` | ny fane | Helt svart ny fane. Bryter i Innstillinger. |

## Ny versjon
1. Endre koden i `chrome/` og **øk `version` i `manifest.json`** (Web Store avviser samme versjon to ganger).
2. Push. Workflowen `chrome.yml` pakker, laster opp og sender til Googles gjennomgang. Chrome oppdaterer selv når
   versjonen er godkjent (som regel innen noen timer, kan ta et par dager).
3. Si fra til Tor at den er sendt til gjennomgang, og at den kommer av seg selv.

## Oppsett (én gang, gjort av Tor)
- Utviklerkonto i Chrome Web Store (engangsavgift 5 USD).
- Første opplasting for hånd i Developer Dashboard, med tekstene i `BUTIKK.md` og synlighet Privat.
- GitHub Secrets: `CWS_CLIENT_ID`, `CWS_CLIENT_SECRET`, `CWS_REFRESH_TOKEN` (OAuth-klient i Google Cloud med
  Chrome Web Store API påslått, scope `https://www.googleapis.com/auth/chromewebstore`), `CWS_PUBLISHER_ID` og
  `CWS_EXTENSION_ID` (fra Developer Dashboard). Mangler de, lager workflowen bare zip-fila.

## Avsender og møterom – første gang
Utvidelsen må vite adressen til Møterom-kalenderen. Trykk «Finn møterommet» i et møte (eller åpne Innstillinger →
Møterom selv). Utvidelsen leser adressen fra innstillingssiden og husker den. Kalendere med «rom» i navnet lagres.

Ikke med ennå: «Ledig 17–19» (krever Google-innlogging i utvidelsen). Google endrer siden sin uten varsel; finner
utvidelsen ikke plassene sine, legger den merket og knappen øverst til høyre, og feil står i en boble nederst.

Personvernerklæringen ligger i `chrome-side/personvern.html` (GitHub Pages).

Lisens: GPL-3.0 (`LICENSE`), fordi filterlistene fra uBlock Origin er GPL-3.0. Dark Reader er MIT og autoconsent MPL-2.0 (lisensene ligger i `vendor/`).

## Felles boble, feilbanner og hjelpetekster (0.7.28, kodegjennomgang 21.12.2026)
- **Inne i nettsider** (innholdsskript): `kjerne/sideboble.js` gir `TV_BOBLE(tekst, { knapp: 'Angre', vedKnapp, tid })` – liten boble nederst som i Mail, glir inn og ut; `spiller: true, i: #movie_player` legger den i videospilleren (sponsorboblen). `TV_FEILBANNER({ tjeneste, kode, provIgjen })` – banner øverst, oransje kant, «Prøv igjen» og ✕, står til det lukkes. `TV_FEILKODE(e)` gir en kort kode (QUOTA_BYTES_PER_ITEM, «HTTP 500») – hele feilen sendes til app_feil med `TV_FEIL`. Lag aldri egne bobler eller toast.
- **Menyen og innstillingssiden**: `TVS.boble` og `TVS.feil` i `kjerne/skjema.js`. `TVS.skriv` og `TV.sett` sier fra når Chrome-synken ikke lagret (8 KB per nøkkel, 120 skrivinger i minuttet) – før gikk det tapt uten et ord.
- **Lange hjelpetekster** i `kjerne/moduler.js` skrives som liste: `hjelp: ['linje', 'linje']` (ikke grå tekstvegg).
- **Spør før nye faner**: `window.open` med width/height/popup i tredje argument (innlogging, Vipps, 3D Secure) slippes gjennom, fordi vinduet trenger koblingen tilbake til siden som åpnet det.
- **Musebevegelsen «åpne lukket fane igjen»** husker adressene i `chrome.storage.session` (bakgrunnsskriptet sovner etter 30 s).

## Fiken: advarsel når det ikke er Oslo (0.7.30, Tor 21.12.2026)
`moduler/fiken.js` på fiken.no: står adressen på en annen bedrift enn `lokomotivpersonalets-forening-oslo`, vises et oransje bånd med store bokstaver øverst, en ramme rundt vinduet og «⚠ IKKE OSLO» foran fanetittelen, hele tiden mens du er der. Ingen klikk sperres. Bryter: Innstillinger → Mas → «Varsle når Fiken ikke er Oslo». Bedriften leses fra `/foretak/<navn>` i adressen; ikke testet på ekte Fiken (adresseformen er hentet fra Fikens data-kall).

## Fire rettinger fra feilregisteret (0.7.34, 21.12.2026)
- **Tekst i felt**: sendes skjemaet, merkes teksten som sendt og beholdes i 30 minutter (før: slettet i det du sendte). Nøkkelen har med spørredelen av adressen, så to tråder på samme side ikke blander tekst.
- **Hemmelige nøkler leses bare i bakgrunnsskriptet**: ingen innholdsskript leser hele `chrome.storage.local` eller Claude-nøkkelen. Tekstretter på YouTube spør bakgrunnen om nøkkelen finnes (`harClaudeNokkel`). Rydding av gammel tekst i felt og Tekstretters rettinger gjøres av `ryddLokalt` i `bakgrunn.js`, høyst én gang i timen. Nye innholdsskript: hent bare navngitte nøkler, aldri `get(null)`.
- **Fart per kanal**: en kanal uten lagret fart starter på 1× (arvet før farten fra forrige kanal).
- **Originale titler**: oEmbed hentes bare for videoer som synes, og titlene huskes per video-id (de 400 siste, i YouTubes localStorage).

**Prøver (22.12.2026):** `node --test chrome-tester/*.mjs` (uten nettleser og nett). Kjør dem før push. De ligger utenfor `chrome/`, så de ikke pakkes med til butikken.
