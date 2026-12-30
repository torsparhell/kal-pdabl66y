# Tekster til Chrome Web Store (første opplasting)

**Navn:** Tors verktøy
**Synlighet:** Privat (bare Tor), eller Unoteret
**Kategori:** Verktøy / Produktivitet
**Språk:** Norsk

**Kort beskrivelse (manifest):** Tors egne verktøy i Chrome. Google Calendar: viser hvem invitasjonen sendes fra og booker møterommet riktig.

**Lang beskrivelse:**
Private verktøy for Tor.

Google Calendar:
• Ved Lagre står det hvem invitasjonen sendes fra. Grønt betyr din egen adresse. Oransje betyr at møtet ligger i en annen kalender, for eksempel Møterom, og at invitasjonen da sendes fra kalenderens tekniske adresse. Knappen ved siden av retter det.
• Knappen «Book Møterom» legger rommet inn som gjest, så møtet ligger i din egen kalender og rommet blir booket.

YouTube:
• Knappen «Jevn lyd» i spilleren jevner ut lyden for natta: lav tale løftes, smell dempes, og en glidebryter styrer hvor kraftig det skal være.

**Personvern-fanen:**
- Formål (single purpose): Tors egne små forbedringer av nettsider han bruker: riktig avsender og møterom i Google Calendar, og jevn lyd på YouTube.
- Tillatelse `storage`: husker navnet og adressen til møterommene, og om «Jevn lyd» er på og hvor kraftig.
- Vertstillatelse calendar.google.com: viser avsender og Book-knappen i Googles redigeringsvindu.
- Vertstillatelse www.youtube.com: legger knappen «Jevn lyd» i spilleren og behandler lyden lokalt i nettleseren.
- Ekstern kode: nei.
- Data som samles inn: ingen. Kryss av for de tre erklæringene (selges ikke, brukes ikke til annet, ikke kredittvurdering).
- Personvernerklæring: https://torsparhell.github.io/kal-pdabl66y/chrome-side/personvern.html

**Bilder:** ikon 128 × 128 ligger i `ikoner/ikon128.png`. Butikken krever også minst ett skjermbilde (1280 × 800) – ta et av Google Calendar med utvidelsen i bruk.

## Fra 0.4.0 (12.12.2026) – nye tillatelser som må begrunnes i Personvern-fanen
- Formål (single purpose): Tors egne forbedringer av nettsider han bruker: mørk modus, svart ny fane, jevn lyd på YouTube og riktig avsender i Google Calendar.
- Vertstillatelse alle nettsteder (`<all_urls>`): mørk modus må kunne fargelegge enhver nettside, og hente sidens stilark for å regne ut mørke farger. Ingenting leses ut eller sendes videre.
- `activeTab`: menyen på verktøylinja viser hvilket nettsted du står på, så valget «mørk/lys her» kan lagres for det.
- `storage`: husker valgene (mørk modus, nettsteder med eget valg, svart ny fane, jevn lyd, møterom).
- Ny fane-siden erstattes med en tom, svart side.
- Ekstern kode: nei. Dark Reader (MIT) ligger i pakken.

## Fra 0.5.0 (12.12.2026) – bruk disse i stedet for 0.4.0-tekstene
- Formål (single purpose): Et roligere internett: fjerner mas og gjør nettsider behageligere (mørk modus, nei til kapselspørsmål, hopper over sponsorinnslag og jevner lyden på YouTube, svart ny fane).
- Vertstillatelse alle nettsteder (`<all_urls>`): mørk modus og bortklikking av kapselspørsmål må virke på enhver nettside. Mørk modus henter sidens stilark for å regne ut mørke farger. Ingenting leses ut eller sendes videre.
- `scripting`: noen kapselspørsmål kan bare avvises ved å kalle nettstedets egen samtykkefunksjon i siden. Bare faste, innebygde funksjoner kjøres.
- `activeTab`: menyen viser hvilket nettsted du står på, så valgene «mørk/lys her» og «la popups være her» kan lagres for det.
- `storage`: husker valgene.
- Ny fane-siden erstattes med en tom, svart side.
- Ekstern kode: nei. Dark Reader (MIT) og DuckDuckGo autoconsent (MPL-2.0) ligger i pakken.
- Data: når du ser en YouTube-video med «Hopp over sponsorer» på, sendes de fire første tegnene av en hash av video-ID-en til sponsor.ajay.app for å hente tidene. Ellers sendes ingenting.
- Lang beskrivelse, tillegg: «Klikker bort kapselspørsmål og svarer nei. Hopper over sponsorinnslag på YouTube (tider fra SponsorBlock, sponsor.ajay.app, CC BY-NC-SA 4.0).»

## Fra 0.6.0 (12.12.2026) – tillegg til 0.5.0-tekstene
- `offscreen`: Tekstretter kan bruke Chromes innebygde språkmodell til å rette teksting. Den kjøres i et skjult dokument i utvidelsen.
- Vertstillatelse alle nettsteder brukes også til å skjule nyhetsbrev-bokser og lignende på nettsider, og til å nå brukerens egen lokale KI (appen Lokal KI) på samme PC eller brukerens egen PC over Tailscale.
- Data: Tekstretter sender videoens tittel, kanal, beskrivelse og tekstlinjer til KI-en brukeren selv har valgt: lokal KI på egen maskin, Chromes innebygde KI, eller Claude (api.anthropic.com) med brukerens egen API-nøkkel.
- Lang beskrivelse, tillegg: «Skjuler nyhetsbrev-bokser og annet mas (filterlister fra uBlock Origin, GPL-3.0). Retter feilhørte ord i YouTubes automatiske teksting.»

## Fra 0.6.4 (14.12.2026)
- `alarms`: FJERNET fra butikkens manifest 15.12.2026 (0.6.9) – `utviklerkopi.py` legger den til bare i utviklerkopien. Den stoppet publiseringen av 0.6.4–0.6.8 («does not meet the requirements»), siden den manglet begrunnelse. Tidligere tekst: bare i utviklerkopien (lastet inn upakket) – sjekker hvert minutt om det ligger en ny versjon i mappa. Gjør ingenting i butikkversjonen.

## Fra 0.7.3 (17.12.2026) – feillogg
- Data: utvidelsens egne feilmeldinger (fil og linje, feiltekst, versjon, nettleser og vertsnavnet til siden – ikke hele adressen) sendes til oqdjxiokzjepznvhbvkn.supabase.co (tabellen app_feil). Ingen ny tillatelse. Spør butikken om datatyper: «Nettlesingsaktivitet» (vertsnavnet).

## Fra 0.7.8 (19.12.2026) – Reddit
- Ingen ny tillatelse. Registeret over innlegg brukeren har sett (innleggs-ID, lenke og et 64-bits fingeravtrykk av miniatyrbildet) lagres bare lokalt i nettleseren (IndexedDB) og sendes ingen steder. «Skjul» sendes til reddit.com selv, med brukerens egen innlogging der.
- Lang beskrivelse, tillegg: «På gamle Reddit: det du har sett og reposts av det blir borte, Top og Best blandes inn i forsiden, uten flair og sidefelt.»

## Fra 0.7.15 (19.12.2026) – Reddit-registeret i Supabase
- Data: med en privat nøkkel (bare brukerens egen) sendes ID, tittel, subreddit, normalisert lenke og fingeravtrykk av miniatyren for innlegg brukeren har sett til brukerens egen Supabase (oqdjxiokzjepznvhbvkn.supabase.co, Edge-funksjonen reddit-sett). Uten nøkkel blir alt lokalt. Ingen ny tillatelse. Datatype: «Nettlesingsaktivitet».

## Fra 0.7.42 (29.12.2026) – roligere forside på YouTube
- Ingen ny tillatelse. Kanalene brukeren abonnerer på og videoene brukeren har skjult en stund, lagres bare lokalt i nettleseren og sendes ingen steder.
