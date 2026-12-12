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
