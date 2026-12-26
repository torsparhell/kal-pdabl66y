# Bildekopi – egen kopi av iCloud-bildene

Tor 23.12.2026: 25 000 bilder i iCloud, «en ekte backup som ikke blir påvirket av sletting eller korrupsjon».

iCloud for Windows er synkronisering, ikke kopi: slettes et bilde på telefonen, forsvinner det fra PC-en også. Bildekopi leser
iCloud-mappa og legger hver fil i `N:\Bildekopi\bilder\<år>\<måned>`, etter datoen bildet ble tatt, med originalt navn og tid.

- **Sletter og overskriver aldri** i kopien, og rører aldri iCloud. Endres et bilde, ligger den gamle og den nye ved siden av hverandre
  (`IMG_1234.HEIC` og `IMG_1234 (2).HEIC`). Slettes det i iCloud, blir kopien liggende. Samme innhold lagres én gang.
- **Fyller ikke C:.** iCloud laster ned til C:, så filene tas én om gangen: les, kopier, kontroller, og be iCloud fjerne innholdet
  fra C: igjen («Free up space»). Det du selv har på PC-en fra før, blir stående. Under 12 GB ledig på C: venter den.
- **Kontroll:** SHA-256 av hver fil. Kopien leses tilbake fra selve disken før den får navnet sitt, og alle filene kontrolleres på nytt
  i løpet av omtrent en måned. En skadet kopi legges i `skadet\`, og bildet hentes på nytt hvis det finnes i iCloud.
- **Skadede bilder i iCloud:** har fila feil innhold eller er kuttet, kopieres den likevel, men STATUS.txt sier fra, så du kan redde bildet
  fra telefonen. En skadet utgave erstatter aldri en god. Sjekken er enkel (signatur og slutt), ikke full åpning av bildet.
- **Massesperre:** er uvanlig mye endret, borte eller uleselig på én gang, stopper den uten å røre kopien.

## På PC-en Visning – det Tor gjør én gang
1. Åpne **Microsoft Store**, søk etter **iCloud**, og trykk **Install** (Apple Inc.). Er den der fra før: trykk **Update** hvis den kan oppdateres.
2. Åpne **iCloud**, og logg inn med Apple-kontoen. Godkjenn på telefonen.
3. Trykk på pilen til høyre for **iCloud Photos** (Bilder). Slå på **iCloud Photos**.
4. I samme vindu: slå på **Download High-Efficiency format photos and videos** og **Download HDR videos**. **Viktig:** ellers kan
   iCloud gi omgjorte JPEG-er i stedet for originalene. Er valget grått og på, er det riktig. Trykk **Done**.
5. Åpne **File Explorer** og trykk **iCloud Photos** til venstre. Vent til bildene vises der. Ikke velg «Always keep on this device»; da fylles C:.
6. Trykk Start, skriv **PowerShell** og åpne **Windows PowerShell** (vanlig, ikke «Run as administrator»). Høyreklikk for å lime inn linja, og trykk Enter:
   ```
   irm https://raw.githubusercontent.com/torsparhell/kal-pdabl66y/main/bildekopi/windows/installer.ps1 | iex
   ```
7. Windows spør «Do you want to allow this app to make changes to your device?». Trykk **Yes**.
8. Når det står **Ferdig** i grønt, kan vinduet lukkes. Står det at den venter på iCloud: gjør punkt 2–5, og lim inn linja igjen.

Den går av seg selv når Tor er logget på Windows: ti minutter etter pålogging og hver fjerde time, uten vindu og med lav prioritet. Den
fortsetter der den slapp. Første runde kan ta et døgn eller mer; iCloud bestemmer farten.

**Hvordan går det?** Åpne `N:\Bildekopi\STATUS.txt`. Sammenlign tallet med det som står nederst i Bilder på iPhone: iCloud fyller mappa
litt etter litt, og programmet kan bare kopiere det iCloud viser.

**Oppdatere, fortsette etter stopp eller avinstallere:** kjør den samme linja og velg 1, 2 eller 3. Kopien slettes aldri av skriptet.

## Hente bilder tilbake
Åpne `N:\Bildekopi\bilder\<år>\<måned>` og kopier bildet dit du vil ha det. Skal det inn i iCloud igjen: åpne iCloud.com → Bilder og last det
opp. `liste\liste.csv` (Excel) viser alle filene, hva de het i iCloud og om de er slettet der. Alt virker uten programmet.

## Hvis det står STOPPET
Mange bilder er endret, borte eller uleselige på én gang. Kopien er ikke rørt. **Har du selv slettet eller endret mange bilder**
(over 1000 og en firedel slettet, eller over 200 og 5 % endret): kjør linja og velg 2. **Hvis ikke:** det kan være skadevare. Slå av PC-en, og si fra til Claude.

## Det den IKKE beskytter mot
- **Brann, tyveri og diskfeil:** ryker N:, og bildet også er slettet i iCloud, er det borte.
- **Skadevare (ransomware) på PC-en:** filene er skrivebeskyttet, men skadevare som kjører som Tor, kan slå det av og ødelegge også kopien.
  Massesperren hindrer at ødelagte filer *erstatter* gode, men ikke at noe angriper N: direkte.
- **Live Photos: videodelen blir trolig ikke med**, bare bildet. [Apple skriver](https://support.apple.com/118445) at Windows får én fil per Live Photo.
- **Redigerte bilder** kommer trolig ut slik de ser ut nå. Originalen før redigeringen er da bare med hvis den var kopiert før du redigerte.
- **Album, ansikter, favoritter, bildetekster og delte album** er ikke med. Bilder i delt bildebibliotek er med; de ligger i samme mappe.

Apple sier ikke rett ut at Windows får originalen bit for bit, bare at
[åpning laster ned «the full versions»](https://support.apple.com/118445). Sjekk ett bilde etter første runde: endelsen skal være `.HEIC` for
bilder tatt med telefonen i «High Efficiency», og størrelsen omtrent som på telefonen.

**Hvorfor ikke MacBooken:** med «Optimaliser lagring» har den bare små utgaver av det meste, og måtte også lastet ned alt.
**Hvorfor ikke icloudpd** (åpent program som henter rett fra Apple): det tar også videodelen av Live Photos, men trenger Apple-innloggingen,
søker ny vedlikeholder, og sluttet å virke 11.12.2026 til en rettelse kom. Det kan brukes senere: sett `kilde` i `oppsett.json` til mappa dets.

## Senere
1. **Sperre mot skadevare:** egen konto eier kopien, og Tors bruker kan bare lese den. Mappene og lista er laget for det; ingenting må kopieres på nytt.
2. **Kopi nummer to** utenfor PC-en (ordentlig 3-2-1): en maskin som selv henter fra kopien, eller skylagring med låste versjoner.
3. Full åpning av hvert bilde som kontroll, og videodelen av Live Photos.

## Vakta
Etter hver kjøring meldes antall og en kode til databasen (`bildekopi_meld`), aldri filnavn. Fire dager uten hel kopi, eller STOPPET, kommer i
feilregisteret (`feiljakt_funn`, nøkkel `bildekopi` og `bildekopi-sperre`), og fra 25.12.2026 også kopier som er tapt for godt (`bildekopi-tapt`), aldri på telefonen. Sist: `select verdi from feiljakt_status where id = 'bildekopi'`.
Ny PC eller mistet nøkkel: `select public.bildekopi_apne()`. Avinstallert for godt: `select cron.unschedule('bildekopi-vakt')`.

## For Claude
- Ingen kode skal slette, flytte eller skrive i iCloud-mappa: sletting der går videre til alle enhetene. `kilde.py` er den eneste som åpner noe der,
  og testene stopper hvis noen legger til slikt. Frigjøring er bare merket UNPINNED (`attrib +U`), og iCloud gjør resten.
- Tester: `cd bildekopi && PYTHONPATH=. python -m unittest discover -s tester -t .` Workflowen `bildekopi.yml` kjører dem på Windows og Linux,
  prøver hele installasjonen, og bruker en falsk skytjeneste med ekte plassholdere (`tester/skyprove.py`, Cloud Files API).
- **Ikke prøvd:** ekte iCloud for Windows, og PC-en Visning. Usikkert til da: hvor raskt iCloud frigjør plass, og om tidsstemplene står stille.
- Ny versjon: øk `VERSJON`, kjør `python bildekopi/bygg_pakke.py ut.zip`, skriv ny adresse og kontrollsum i `windows/installer.ps1`, og push.
  Workflowen legger ut pakken fra main når testene er grønne.
- **1.0.2 (26.12.2026):** er lista borte (eller tom ved siden av en reserve med bilder), brukes reserven. Er både lista og reserven ødelagt, lages en ny av filene i stedet for at programmet stopper. Lar reserven seg ikke skrive, står det i loggen, og vakta får koden `disk`.
- **1.0.1 (25.12.2026):** en fil som er kuttet til noen få byte, eller som ikke lar seg kopiere, stopper ikke de andre.
- Logg: `logg\logg.txt` (antall og feiltyper, aldri filnavn).
