# Tors verktøy – design

Laget 12.12.2026. Les «GJELDER NÅ» før du endrer noe i `chrome/`. Historikk og begrunnelser står under.

## GJELDER NÅ

### 1. Hva utvidelsen er
Én Chrome-utvidelse med alle Tors egne nettleserverktøy. Den skal vokse til mange flere verktøy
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
| `kjerne/skjema.js`, `kjerne/stil.css` | Bryter, valgknapper, angre-boble og felles utseende. |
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
| Mørk modus på nettsider og Google Docs | 0.4.0 | Dark Reader 4.9.135 (API-fila) + Docs-rettelsene | MIT |
| Klikk bort kapselspørsmål | trinn 2 | DuckDuckGo autoconsent (`dist/addon-mv3`) | MPL-2.0 |
| Skjul nyhetsbrev-bokser og annet mas | trinn 2 | uBlock Origin Lite `annoyances-overlays` | GPL-3.0 (se 6) |
| Blokker sporing, «Godta kapsler herfra» | trinn 2 | Chromes `privacy` + `contentSettings`, ev. uBOL `easyprivacy` | – / GPL-3.0 |
| Slett kapsler når nettstedet lukkes | trinn 2 | egen kode med `browsingData` (ideen fra Cookie AutoDelete) | – |
| Fjern oversatte søketreff | trinn 3 | egen kode: Reddit `?tl=`, `translate.goog`, treff i Google etter lenkeadresse | – |
| Tekstretter (YouTube-teksting) | trinn 3 | Tors egen kode på Windows-PC-en | – |
| Hopp over sponsorer | trinn 3, må velges | se 6 | – |

### 5. Mørk modus – slik virker den
- `mork-for.js` kjører før alt annet og legger et mørkt teppe over siden når systemet er mørkt, så den ikke blinker hvitt.
- `mork.js` måler om siden er mørk av seg selv når den er lest. Er den det, får den være i fred. Ellers slås Dark Reader på.
- Valg per nettsted (`tv.mork.sider`) overstyrer: «alltid» = mørk uansett, «aldri» = aldri rørt.
- Google Docs skriver teksten på et lerret. Der snus lerretet (rettelsene i `mork-rettelser.js`, fra Dark Reader).
  Bilder i dokumentet blir da også snudd.
- Dark Readers store liste med rettelser for ca. 3000 nettsteder er IKKE med (bare Docs). Ser et nettsted rart
  ut: kopier blokka for nettstedet fra Dark Readers `dynamic-theme-fixes.config` inn i `mork-rettelser.js`.
- Ny Dark Reader-versjon: `python3 chrome/vendor/darkreader/oppdater.py <versjon>`.

### 6. Åpne valg (Tor bestemmer)
- **Sponsorhopping.** Ingen løsning uten fellesskapet er dokumentert like god som SponsorBlock. KI på tekstingen
  finner ofte AT det er en sponsor, men bommer på start og slutt. Forslag: les SponsorBlocks liste (bare lesing,
  sender aldri inn noe), ev. lokal KI som reserve. Dataene er CC BY-NC-SA 4.0. Venter på Tors valg.
- **GPL.** uBlock Origin Lites regelsett er GPL-3.0. Tar vi dem inn, må hele utvidelsen lisensieres GPL-3.0
  (repoet er alt offentlig, så det koster bare en LICENSE-fil). Alternativ: skrive egne, enklere regler.
- **Googles regel om «ett formål».** Web Store forbyr utvidelser som samler urelatert funksjonalitet, også når
  de er private. Blir en versjon avvist for dette, er plan B to utvidelser: «Tors verktøy» og «Tors personvern».

### 7. Stoppunkter
1. **0.4.0** – svart ny fane, mørk modus, meny og innstillinger. Tor tester. *(her nå)*
2. Kapselspørsmål, mas, sporing og sletting. Krever nye tillatelser (`scripting`, `privacy`, `contentSettings`,
   `browsingData`, `declarativeNetRequest`) – Chrome ber Tor godta dem på nytt, og Googles gjennomgang tar lengre tid.
3. Oversatte søketreff, Tekstretter, sponsorhopping.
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
