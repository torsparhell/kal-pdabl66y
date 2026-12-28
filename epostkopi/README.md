# E-postkopi – lokal kopi av e-postene og meldingene, med søk

Tor 22.12.2026: kontorserveren lagrer ikke de private e-postene, så de skal finnes hjemme også. Gjelder
torsparhell-Gmail og tor-adressen på sparhell.no.
Tor 23.12.2026: **foreningens konto er også med** (`kasserer`, fra 1.3.0), fordi det er der han søker oftest. Det erstatter den
første avgrensningen «ikke foreningens konto». Fra 1.7.0 (Tor 28.12.2026) også den gamle `batblib`, der tidligere tor@sparhell-e-post ligger: fire kontoer, `gmail`, `sparhell`, `kasserer` og `batblib`.

Fra 1.4.0 er også **meldingene i Beeper** med (Tor 23.12.2026), se «Meldingene fra Beeper» under.

- **Bare lesing.** Gmail: Google gir programmet bare lesetilgang (`gmail.readonly`), så Google selv nekter endringer.
  sparhell.no: mappene åpnes med EXAMINE og leses med BODY.PEEK, og en lås i `imap.py` stopper alt annet enn lesing.
- **Alt er med:** alle mapper, søppelpost og papirkurv, med vedlegg. Ett eksemplar per e-post i hver konto, uansett hvor mange
  mapper eller etiketter den ligger i. Slettes noe i postkassen, blir det liggende i kopien.
- **Åpent format:** én `.eml`-fil per e-post (`data/<konto>/<år>/<måned>/`), som åpnes i alle e-postprogrammer. `oversikt.csv`
  i hver kontomappe er lista til Excel.
- **Reserve av oversikten:** `kopi.sqlite` kopieres til `kopi-forrige.sqlite` etter hver kjøring. Blir den ødelagt, lages den på nytt av reserven og filene.
- **Kontrolleres hver gang:** antallet mot serveren, at alle filene finnes, og innholdet i de 3000 som er lengst siden sist.
  Skadde filer hentes på nytt.

## Foreningens konto inn i en kopi som finnes fra før (1.3.0) – det Tor gjør én gang
1. Trykk Start, skriv **PowerShell** og åpne **Windows PowerShell** (vanlig, ikke «Run as administrator»).
2. Lim inn linja, og trykk Enter:
   ```
   irm https://raw.githubusercontent.com/torsparhell/kal-pdabl66y/main/epostkopi/windows/installer.ps1 | iex
   ```
3. «E-postkopien er installert fra før. Hva vil du gjøre?»: skriv **1** og trykk Enter.
4. Windows spør «Do you want to allow this app to make changes to your device?»: trykk **Yes**.
5. Nettleseren åpner Google. Velg **kasserer**-kontoen (ikke torsparhell). Resten er som punkt 4 under: **Advanced** → **Go to …
   (unsafe)** → **Continue** → **Open**. De to andre kontoene spørres det ikke etter.
6. Når det står **Ferdig** i grønt, kan vinduet lukkes. Hentingen går i bakgrunnen.

QR-koden skal ikke skannes på nytt; er søket slått på, starter det igjen av seg selv. Går noe galt i punkt 5, spør vinduet om å prøve igjen
(**p**) eller hoppe over (**h**). Hoppes den over, går de andre kontoene som før, og den samme linja med 1 spør på nytt.
Sier Google at tilgangen er sperret av administratoren (`admin_policy_enforced`), er det kontrollen av apper i foreningens Google
Workspace; Brev bruker den samme klienten der fra før, så det er ikke ventet.

## På PC-en Visning – første installasjon
1. Trykk Start, skriv **PowerShell** og åpne **Windows PowerShell** (vanlig, ikke «Run as administrator»).
2. Lim inn linja, og trykk Enter:
   ```
   irm https://raw.githubusercontent.com/torsparhell/kal-pdabl66y/main/epostkopi/windows/installer.ps1 | iex
   ```
3. Windows spør «Do you want to allow this app to make changes to your device?» (User Account Control). Trykk **Yes**.
4. Nettleseren åpner Google. Velg **torsparhell**-kontoen. Kommer siden **Google hasn't verified this app** («Google har ikke
   bekreftet denne appen»): trykk **Advanced** («Avansert»), så **Go to … (unsafe)** («Gå til … (utrygt)»). Det er Tors egen app.
   Siden etterpå skal bare nevne å **se** e-post («View your email messages and settings»). Trykk **Continue** («Fortsett»).
   Nettleseren spør så om den får åpne et program (Python eller E-postkopi): trykk **Open** («Åpne»). Nettleserfanen kan bli
   stående; det er innloggingen i PowerShell som teller.
5. Tilbake i PowerShell: skriv passordet til sparhell.no-adressen, det samme som i Brev. Det vises ikke mens du skriver. Lim
   inn med høyreklikk. Trykk Enter. Så åpner nettleseren Google én gang til: velg da **kasserer**-kontoen.
6. Når det står **Ferdig** i grønt, kan vinduet lukkes. Første henting går i bakgrunnen og tar noen timer.

Etterpå går den av seg selv kl. 05:20, og et kvarter etter pålogging. Var PC-en av, tas det igjen. Det kommer aldri noe
vindu, og spill går foran (lav prioritet, høyst 40 Mbit/s – `maksMbit` i `oppsett.json`).
Den går bare når Tor er logget på Windows (låst skjerm er greit), fordi innloggingene er kryptert til brukeren hans.

**Logge inn på nytt eller avinstallere:** kjør den samme linja og velg 2 (spør etter alle kontoene) eller 3. Kopien slettes aldri av
skriptet.

**Ta bort en konto:** fjern den fra `kontoer` i `oppsett.json`. En oppdatering legger den ikke til igjen (`malkontoer` husker hva som
er lagt til). Det som alt er hentet, blir liggende og kan søkes i til mappa `data/<konto>` er slettet og Claude har ryddet oversikten.

### Egen Google-klient (bare hvis Google sier nei i punkt 4, eller på Linux)
Innloggingen bruker klienten Apple-appene har. Den har ingen hemmelighet, og ingenting måtte legges ut. Google lover ikke at
den virker fra en PC, og den virker ikke på Linux. Da trengs en egen, én gang:
1. Åpne `https://console.cloud.google.com/auth/clients?project=brev-516113` og logg inn med torsparhell-kontoen.
2. Trykk **Create client**. Application type: **Desktop app**. Name: `E-postkopi`. Trykk **Create**.
3. Trykk **Download JSON** i boksen som kommer (Google viser hemmeligheten bare nå). Ikke del fila med noen, heller ikke Claude.
4. I PowerShell, med det riktige filnavnet:
   `& F:\E-postkopi\program\python\python.exe -m epostkopi --oppsett F:\E-postkopi\oppsett.json google-klient "$HOME\Downloads\<filnavn>.json"`
   (Linux: `sudo epostkopi google-klient <fil>`.) Slett fila etterpå, kjør installasjonslinja og velg 2.

## Meldingene fra Beeper (1.4.0)
Tor 23.12.2026: «lage dette for alle meldinger du finner i beeper også? Så jeg kan hurtigsøke alle meldinger ever?» Kopien og
søketjenesten er ferdig. **Søket har ikke fått en plass i noen app ennå**; Tor velger det etter en skisse.

### Det Tor gjør
1. Pass på at **Beeper er åpen** på PC-en Visning.
2. Trykk Start, skriv **PowerShell** og åpne **Windows PowerShell** (vanlig, ikke «Run as administrator»).
3. Lim inn linja, og trykk Enter:
   ```
   irm https://raw.githubusercontent.com/torsparhell/kal-pdabl66y/main/epostkopi/windows/installer.ps1 | iex
   ```
4. «E-postkopien er installert fra før. Hva vil du gjøre?»: skriv **1** og trykk Enter.
5. Windows spør «Do you want to allow this app to make changes to your device?»: trykk **Yes**.
6. Når det står **Ferdig** i grønt, og linja «Meldingene i Beeper hentes også», kan vinduet lukkes.

Ingen ny nøkkel: programmet leser den Beeper-lytteren alt har (`%USERPROFILE%\beeper-lytter\token.dpapi`, kryptert av Windows) der den
ligger, og kopierer den ikke. Finnes den ikke, sier skriptet det, og resten går som før. Så hentes det nye hvert kvarter, når Tor er
logget på og Beeper er åpen. Hvor langt den er kommet:
`& F:\E-postkopi\program\python\python.exe -m epostkopi --oppsett F:\E-postkopi\oppsett.json meldinger-status`

### Hvor langt tilbake
Kopien får det Beeper har, og blar hver samtale bakover til Beeper sier at det ikke er mer. Hvor langt det er, bestemmer nettverket
([Beepers side om historikk](https://help.beeper.com/chat-networks/history-import), lest 23.12.2026):

| Nettverk | Det Beeper får |
|---|---|
| Signal | Alt som ble overført da Signal ble koblet til. Ble «Transfer message history» ikke valgt da: ingenting fra før |
| WhatsApp | Ofte rundt ett år, noen ganger tre. Aldri alt i en lang historikk. Kan hente eldre når mobilen er på |
| Facebook Messenger | Rundt 10 meldinger per samtale fra start, mer når man blar. Ende-til-ende-krypterte samtaler kan ikke hentes inn |
| iMessage | Alt, men bare fra en Mac (under) |

Beepers API-dokumentasjon sier at [lesing er lokal](https://developers.beeper.com/desktop-api), mens hjelpesiden sier at blaing i appen kan
hente eldre meldinger. Om blaing gjennom API-et også gjør det, står ikke noe sted. Tallene fra Visning vil vise det.

For hver samtale huskes det om Beeper sa at det ikke var mer (`bunn`), eller sa at det fantes mer uten å gi det (`stoppet`). `bunn` betyr altså
«alt Beeper har», ikke «alt som er skrevet»; se på den eldste datoen. Samtalene leses helt gjennom på nytt etter 3, 10 og så hver 30. dag.

**Koble aldri et nettverk fra og til igjen for å få mer.** Det gir ikke mer, og kan slette det Beeper har.

**Mer enn dette** finnes bare i nettverkenes egne eksporter: Metas «Export your information» (JSON) for Messenger, og «Export chat» for én og én
samtale i WhatsApp (tekstfil). Slike filer kan leses inn i den samme kopien, men **det er ikke bygget**.

### Det som med vilje ikke er med
- **Samtaler der meldingene er satt til å forsvinne.** Slås det på senere, beholdes det som var der fra før, og alt etter siste gang det sikkert
  var av, fjernes. Krever Beeper 4.2.808 eller nyere; en eldre utgave sier ikke fra, og da hentes ingenting.
- **Meldinger avsenderen har slettet for alle.** Teksten fjernes fra databasen, søket og filene. De siste tre dagene sees over hvert døgn i
  samtaler med ny aktivitet, eldre ved neste gjennomlesing (opptil 30 dager).
- Bare det Beeper selv sier er slettet, fjernes. Finnes en melding ikke lenger i Beeper uten at den er merket som slettet, har Beeper mistet historikk: da beholdes
  den (fra 1.5.0; før ble høyst 10 om gangen fjernet).
- Reaksjoner, og selve bildene, videoene og filene. Filnavn, avskrift av talemeldinger og titler på lenker er med.

**Lar seg ikke oppdage:** «vis én gang»-meldinger (bare «Bilde» og eventuelt filnavnet kommer med), at en samtale *har vært* satt til å forsvinne
før kopien så den første gang, og sletting mens PC-en eller Beeper er av, før neste gjennomlesing. Beeper har bare innstillingen for hele samtalen,
ikke for hver melding.

### Bare lesing
`beeper.py` kan bare sende GET, og bare til samtale- og meldingslistene. Å merke som lest er et eget kall (POST) i API-et. For
sikkerhets skyld sammenlignes antall uleste før og etter i de første samtalene: blir to av dem lest av kopien, stopper den for godt og sier fra
(kode `lest`; `meldinger-fortsett` starter den igjen). Beeper advarer bare mot å *sende* mye. Likevel går det rolig: et halvt sekund mellom sidene for
Signal, iMessage og Beeper, rundt fire sekunder for de andre, og høyst 3000 sider i døgnet der (`meldinger` i `oppsett.json`).

### Filene
`data/meldinger/meldinger.sqlite` (alt, med søkeindeks), de samme meldingene som tekst i `data/meldinger/<kilde>/<samtale>/<år>.jsonl`, og `oversikt.csv` til Excel med
navnet på hver samtale, eldste dato og hvor langt den går. **Ikke kryptert**, som e-posten (under «Hvem kan lese kopien»): meldinger fra andre
gjør BitLocker enda mer verdt. Innholdet går aldri til databasen, GitHub eller en språkmodell i skyen. En lokal modell på samme PC
kan søke i meldingene og e-posten gjennom søketjenesten (Tor 26.12.2026). (Beeper-lytteren er noe annet: den legger nye
meldinger i databasen, for gjøremålene.)

### Søket
Samme tjeneste, adresse og nøkkel som e-posten, egne adresser. `/sok` og `/helse` er som før, så Brev merker ingenting.
```
GET  /meldinger/helse      samtaler, meldinger, bunn, stoppet, venter, forsvinner, sist, kilder {navn: sist}, nettverk [{nettverk, samtaler, meldinger, eldste}]
POST /meldinger/sok        {"q": …} og valgfritt maks (50, høyst 200), for (= neste), nettverk ("Signal,WhatsApp"), samtale (id), ikke, etter, foer (sekunder), har (1 = vedlegg/lenke)
  → treff [{id, meldingId, dato, fra, fraMeg, redigert, utdrag, iVedlegg, vedlegg [{type, navn, tekst?, adresse?}], samtale {id, navn, nettverk, gruppe, kilde, chatId, tilstand}}],
    samtaler [samtaler som heter det, med antall, eldste, nyeste; høyst 10, bare første side], neste, ms, ufullstendig
POST /meldinger/samtale    {"samtale": id} og én av: rundt (id på et treff), for, etterMelding. maks. → samtale, meldinger (eldste først, hel tekst), eldre, nyere (sant/usant)
```
Alle ordene må finnes i meldingen, avsenderen eller navnet på samtalen, og minst ett i selve meldingen. `fra:kari`, `fra:meg`, `i:turgruppa`, `vedlegg:` og «"nøyaktig"»
virker. Målt 2–17 ms med 300 000 oppdiktede meldinger i skyen (0,14 s når det siles på et nettverk uten treff). **Åpne i Beeper:** dokumentasjonen har ingen lenke dit, bare et kall som åpner Beeper på PC-en;
`chatId` og `meldingId` er med til den dagen det finnes. Derfor `/meldinger/samtale`, så samtalen kan leses rundt treffet i appen.

### iMessage fra MacBooken (steg to, kan slås på uten ny kode, ikke prøvd)
Beeper på Mac-en deles i Tailscale, bare med Tors egne enheter, og PC-en leser den når Mac-en er på. Ikke bruk «Remote Access» i Beeper: den åpner for hele nettet.
1. Mac: Beeper → **Settings** → **Developers**: slå på Desktop API, og lag en nøkkel **uten** «Allow sensitive actions». iMessage må være koblet til i Beeper der.
2. Mac, i Terminal: `/Applications/Tailscale.app/Contents/MacOS/Tailscale serve --bg --https=8443 http://127.0.0.1:23373`. Den skriver adressen.
3. PC: `& F:\E-postkopi\program\python\python.exe -m epostkopi --oppsett F:\E-postkopi\oppsett.json legg-til-mac https://<adressen>:8443`, og lim inn nøkkelen der.

Bare iMessage hentes derfra. Er Mac-en av, er det ikke en feil. Er den ikke lest på 14 dager, eller sier den nei til nøkkelen, kommer det i feilregisteret (`meldingskopi-mac`). Avviser Beeper adressen (ikke kjent), må Mac-en i stedet kjøre programmet selv.

## Vakta
Meldingene har egen rad (`feiljakt_status` id `meldingskopi`, funnet heter det samme): bare en kode og antall. Uten en vellykket runde på 3 dager sier den fra.

Vakta sier også fra når filer i kopien er tapt for godt (`epostkopi-tapt`) og når søkeindeksen ikke lar seg oppdatere (`epostkopi-sok`). Tas en konto ut av `oppsett.json`, slutter vakta å vente på den.
Programmet melder konto, antall og en kode til databasen etter hver kjøring (`epostkopi_meld`), aldri noe fra e-postene. Har
en konto ikke fått en hel kopi på 3 dager, kommer det i feilregisteret (`feiljakt_funn`, nøkkel `epostkopi-<konto>`), aldri på
telefonen. En konto som er lagt til, men ikke logget inn, får tre dager på seg fra den første kjøringen. Sist: `select verdi from feiljakt_status where id = 'epostkopi'`. Lokalt: `logg/logg.txt`.
Avinstallert for godt: `select cron.unschedule('epostkopi-vakt')`.

## Hvem kan lese kopien
Mappa har bare Tor og Windows selv på tilgangslista og arver ingenting fra disken. Det gjelder også gjennom delingene
(Arbeidsdisk, D, Envemme, Tor): brukeren hakopi og andre får nei. En annen administrator på PC-en kan likevel ta seg inn, og
det kan den som tar med seg disken.

**Hva er kryptert?** Innloggingene (`nokler`) er kryptert av Windows for brukeren til Tor. Selve e-postene, vedleggene, `kopi.sqlite`,
`indeks.sqlite` og `oversikt.csv` er **ikke** kryptert, og fra 1.3.0 gjelder det også foreningens e-post, med opplysninger om
medlemmer og økonomi. Den ligger altså i klartekst på disken F:, vernet bare av tilgangslista over. Den som får tak i disken, kan lese alt. På
veien er alt kryptert: Google → PC-en, og PC-en → Brev gjennom Tailscale. Ingenting av innholdet ligger i databasen, i loggen eller her i repoet.

**Bør innholdet krypteres?** Ja, og mer nå som foreningens e-post er med, men hele disken med BitLocker, ikke filene hver for seg. Da er en stjålet disk verdiløs, og
Tor merker ingenting i bruk: disken låses opp av seg selv når Windows starter. Det koster at gjenopprettingsnøkkelen må ligge i
Proton Pass (uten den er alt på disken tapt hvis Windows må installeres på nytt), krever Windows Pro, og at C: også krypteres.
Egen kryptering av kopien ville gitt et passord ved hver omstart, og filene kunne ikke åpnes uten programmet. Ikke slått på.

## Flytte til en annen maskin (Raspberry Pi, annen Linux)
Alt er samme kode på Windows og Linux, x64 og arm64. Bare `windows/`, `linux/` og `hemmelig.py` er ulike per system. Alle
stier, adresser, porter og kontoer står i `oppsett.json`.

1. Kopier mappa `data` til `/var/lib/epostkopi/data` på den nye maskinen. Ikke kopier `nokler`; de virker bare på den gamle.
2. `sudo bash linux/installer.sh` (Debian 12, Raspberry Pi OS eller Ubuntu 24.04 og nyere), og logg inn slik skriptet viser.
   Google trenger egen klient der (over). Annen plassering: `sudo EPOSTKOPI_MAPPE=/mnt/disk/epostkopi bash linux/installer.sh`.
3. Be Claude kjøre `select public.epostkopi_apne()`, så vakta tar imot den nye maskinen: `sudo epostkopi koble-vakt`.
4. Avinstaller på den gamle.

På Linux ligger både innloggingene og e-postene i filer bare tjenesten kan lese, men ingen av dem er kryptert på disken.

**Minnebruk (målt på Linux x64, 22.12.2026):** henting av 11 500 e-poster 60 MB, indeksering 90–110 MB, søketjenesten rundt
30 MB. Et stort PDF-vedlegg kan ta mer i en egen prosess, som stoppes på 1,2 GB eller 30 sekunder. En Pi 4 med 4 GB holder.

**Som Home Assistant-app (ikke bygget):** et tillegg med Python-bildet til Home Assistant, pakken fra `bygg_pakke.py`,
`oppsett.json` i `/data`, kopien i `/share/epostkopi` på en USB-disk (ikke minnekortet), og en løkke som kjører `hent` én gang i
døgnet. `linux/installer.sh` viser alt som trengs; bare systemd-delen byttes ut. Hold `/data` med innloggingene ute av kopier
som ikke er kryptert.

## Søket i Brev (av til Tor skanner koden, 22.12.2026)
Søker i emne, avsender, mottaker, tekst, vedleggsnavn og innhold i PDF, Word, Excel, PowerPoint og LibreOffice.
Skannede PDF-er uten tekst og gamle `.doc` blir bare funnet på navnet. Samme bokstavregel som `Søketekst.normaliser` i Brev: æ, ø og å
er egne bokstaver. `tester/tegn.json` prøver begge.

```
GET /helse                          {"ok":true,"utgave":2,"antall":… i indeksen,"skal":… i kopien,"sist":…}
POST /sok {"q":…,"maks":50}         {"treff":[…],"neste":"…","ms":12,"ufullstendig":false}    neste side: "for":<neste>
POST /les {"nr":…}                  hele e-posten (fra 1.6.0): som et treff, og til, tekst og vedlegg [{navn, tekst}]. {"messageId":…} virker også. 404 når den ikke finnes
GET /sok?q=…&maks=50                det samme. Brev bruker GET til /helse har sagt utgave 2
felt: vedlegg (0 = ikke inne i vedleggene; filnavn søkes alltid), ikke (det som ikke skal finnes), etter og foer (sekunder), har (1 = har vedlegg),
      kontoer (e-postadresser med komma mellom: bare disse; fra 1.3.0. Kjenner ikke kopien alle, søkes det i alt)
Authorization: Bearer <nøkkel>      vises med kommandoen  tjeneste-nokkel
treff: nr (til /les, fra 1.6.0), messageId (uten < >, null hvis e-posten mangler den), konto, dato (sekunder, UTC), fra, emne, utdrag, iVedlegg (filnavnet når ordet bare
       står inne i det, ellers null), vedlegg [navn],
       steder [{konto, mapper, iPostkassen}]
```
- Samme e-post i flere kontoer er ett treff, med ett sted per konto. Brev slår sammen med egne treff på `messageId`.
- `iPostkassen: false` betyr slettet eller flyttet i postkassen; Brev avgjør om de skal vises.
- Flere `fra:` (eller `til:`) betyr en av dem. Går tiden (3 s) ut, kommer det som er funnet, med `ufullstendig: true`.
- **Treffene i Brev venter aldri på tjenesten:** søk lokalt og på serveren som før, spør denne samtidig, og gi opp etter 5 sekunder.
  Kan den ikke nås, ikke spør igjen på et minutt, og si «uten e-postkopien» ved antallet når «Søk i vedlegg» er på. Adressen og nøkkelen ligger i iCloud-nøkkelringen (iPhone og Mac), aldri i
  appen, så tjenesten kan flyttes uten ny versjon. Adressen kan bare komme fra den skannede koden, og må være https på `*.ts.net`.

**Fart:** målt 8–36 ms med 100 000 oppdiktede e-poster (nyeste først, 50 treff) i skyen, ikke på Visning. Hjemme blir det
trolig under 0,1 sekund totalt, ute rundt 0,1–0,3 sekund på mobilnett (anslag, ikke målt).

### Tilgang når Tor er ute
| Vei | Sikkerhet | Pris | Det Tor må gjøre |
|---|---|---|---|
| **Tailscale** (anbefalt) | Ingen åpen port. Bare enhetene hans når den, og `tailscale serve` gir kryptert adresse uten at tjenesten åpnes for hjemmenettet | [0 kr for privat bruk](https://tailscale.com/pricing?plan=personal) | Lage konto, installere på PC-en, iPhone og Mac |
| WireGuard på ruteren | God, men ruteren må ha en åpen UDP-port mot internett | 0 kr hvis ruteren kan det; [bare noen Deco-modeller har WireGuard](https://community.tp-link.com/en/home/kb/detail/412734) | Finne modellen, sette opp i Deco-appen, slå VPN på og av på telefonen |
| Bare hjemmenettet | Best | 0 kr | Ingenting, men søket virker ikke ute, og tjenesten må åpnes for alle på hjemmenettet |

[Tailscale Serve](https://tailscale.com/docs/features/tailscale-serve) når bare enhetene i Tors eget nett. Flyttes tjenesten til
en Pi, installeres Tailscale der, og Tor skanner den nye koden.

Tor valgte Tailscale 22.12.2026.

### Slå på – det Tor gjør én gang
Tailscale må være installert og logget inn på PC-en, iPhone og Mac, med samme konto.
1. På PC-en: trykk Start, skriv **PowerShell** og åpne **Windows PowerShell** (ikke «Run as administrator»).
2. Lim inn linja, og trykk Enter. Windows spør om lov (User Account Control): trykk **Yes**.
   ```
   $env:EPOSTKOPI_VALG="sok"; irm https://raw.githubusercontent.com/torsparhell/kal-pdabl66y/main/epostkopi/windows/installer.ps1 | iex
   ```
3. Bare første gang, hvis vinduet ber om det: siden **DNS** i Tailscale åpnes. Under **MagicDNS** trykk **Enable MagicDNS** hvis
   den ikke er på. Under **HTTPS Certificates** trykk **Enable HTTPS** og bekreft. PowerShell går videre av seg selv.
   Navnet på PC-en og nettet i Tailscale blir da synlig i en offentlig liste over sertifikater. Ingenting annet.
4. QR-koden vises i vinduet. I Brev på iPhone: **Innstillinger** → **Søk i e-postkopien** → **Skann kode**.
5. Står det **Koblet til Visning** i Brev, trykk Enter i PowerShell. Koden forsvinner. Mac-en får det samme gjennom iCloud.

Koden igjen (ny telefon): den samme linja. Skriptet er `tailnett.py` og sier i klartekst hva som er neste trinn når noe mangler.

**Etter 180 dager** ber Tailscale om ny innlogging på hver enhet, og søket i kopien stopper til det er gjort. For PC-en kan det slås
av: `https://login.tailscale.com/admin/machines` → de tre prikkene ved PC-en → **Disable Key Expiry**.

### Slik er det stengt
- Tjenesten lytter bare på 127.0.0.1. `tailscale serve --bg` gir https-adressen, og overlever omstart. Aldri `tailscale funnel`: er
  adressen åpnet mot internett, stopper skriptet. Andre ting maskinen deler, røres ikke (da brukes port 8443 eller 10000).
- Skriptet slår på HTTPS på DNS-siden, ikke på samtykkesiden `tailscale serve` selv viser, fordi Funnel er slått på der fra start.
- Nøkkelen vises bare som QR-kode, rett på skjermen (`CONOUT$`), så den ikke havner i utdata eller logg. Den prøves bare mot
  maskinen selv; adressen prøves uten nøkkel.
- Brev følger aldri en videresending, og har ingen lenke eller URL-skjema som kan sette adressen.

### Når PC-en er av, sover eller Tor ikke er logget på Windows
Søket virker som før, uten treff fra kopien. Er «Søk i vedlegg» på, står det «uten e-postkopien»
ved antallet; trykk der for å prøve igjen. Ellers spør Brev høyst én gang i minuttet, og ingen treff venter på svaret.
Tailscale må være på (**Connected**) på telefonen og Mac-en når de skal søke i kopien.

### Linux
`sudo bash linux/installer.sh sok`, logg inn, og `sudo epostkopi koble-brev`. Skann den nye koden; den gamle adressen byttes.

## Hvorfor eget, tynt program
- **mbsync/isync, OfflineIMAP:** solide, men uten egen Windows-utgave, og lagrer Gmail én gang per etikett.
- **[Got Your Back](https://github.com/GAM-team/got-your-back):** bra for Gmail, men tar ikke sparhell.no. Da måtte det vært to programmer.
- **imapsync:** flytter mellom to e-postservere, ikke til filer.
- **MailKit (.NET, som Brev Windows):** godt, men IMAP hos Google finnes bare med full tilgang. Lesetilgang finnes bare i Googles API.

Derfor velprøvde deler: IMAPClient (IMAP), Googles eget API, SQLite FTS5 (søk), pypdf og segno (QR-koden), med festet versjon og kontrollsum i
`krav.txt` og `krav-krypto.txt`. Python til Windows hentes fra python.org med festet kontrollsum. Pakken bygges av `epostkopi.yml` på GitHub.

## For Claude
- **1.6.0 (26.12.2026):** `POST /les` gir hele teksten i én e-post, og treffene har `nr`. Bare lesing, samme nøkkel. Til Lokal KI på samme PC. Brev er uendret,
  og indeksen bygges ikke på nytt.
- **1.5.3 (26.12.2026):** meldingene har fått reserve (`meldinger-forrige.sqlite`, én gang i døgnet og straks når noe er fjernet). Er databasen med meldingene borte eller ødelagt, lages den av reserven og tekstfilene, og en tekstfil skrives aldri på nytt med færre meldinger. En e-postfil som bare er holdt av et annet program, regnes ikke som skadet, og en hel fil som er lagt til side som `.skadet`, settes tilbake. «status» og «indeks» lager ikke lenger en tom oversikt, og en tom oversikt ved siden av en reserve med e-poster byttes med reserven. Lar reserven seg ikke skrive, får vakta koden `disk`.
- **1.5.2 (25.12.2026):** søkedelen av indeksen kontrolleres for skader én gang i døgnet, og bygges på nytt når noe er galt. Før merket bare søket det.
- **1.5.1 (25.12.2026):** pausene i en Beeper huskes hver for seg (`pauser/`), så en MacBook som er av hver natt ikke gir mer å lese for hver dag. Mangler
  `kopi.sqlite` helt, lages den av reserven som når den er ødelagt. Rar HTML kan ikke lenger henge byggingen av søket, og den lagrer 200 e-poster om gangen igjen.
- **1.5.1 (25.12.2026):** pausene i Beeper vokser ikke, en oversikt som er borte lages av reserven, og rar HTML kan ikke henge søket.
- **1.5.0 (25.12.2026):** oversikten har en reserve (`kopi-forrige.sqlite`) og lages på nytt av den og filene når den er ødelagt; alt som stopper `hent`, logges og
  meldes. Søket (`UTGAVE` 3, bygges på nytt ved første kjøring) tar med HTML-delen når den sier mer enn den rene teksten, og krypterte PDF-er uten passord
  (`kun-windows/` i pakken). Meldingene: samme ID med et annet tidspunkt er en annen melding (`gammel:` foran den gamle ID-en), bare det Beeper sier er slettet fjernes,
  og hver samtale husker selv hvor langt den er lest (`lest_til`). `macfeil` til vakta. Installasjonen pakker ut ved siden av og bytter til slutt.
- **1.4.1 (25.12.2026):** én samtale med feil stopper ikke de andre: den hoppes over og prøves igjen etter 1 time, 6 timer og så hvert døgn (`feil` på samtalen,
  `utsatt` til vakta). Tre på rad regnes som Beeper selv. Halve emojier byttes ut (`felles.rens`). I søkeindeksen legges en e-post som ikke går inn, inn uten
  innhold, en ødelagt indeks bygges på nytt, og vakta får `sokfeil`.
- **1.4.0 (23.12.2026):** meldingene (`beeper.py` henter, `meldinger.py` lagrer og søker). `lag-oppsett` legger `meldinger` til i en `oppsett.json` som finnes
  fra før; `"meldinger": {}` slår det av. Les aldri meldingene til Tor for å feilsøke: bruk `meldinger-status`, loggen og vakta. Prøvene bruker `tester/falskbeeper.py`.
- **1.3.0 (23.12.2026):** foreningens konto. Nye kontoer i `mal.json` legges til i en `oppsett.json` som finnes fra før
  (`felles.ta_med_nye_kontoer`, kjøres av `lag-oppsett`), og skriptene ber bare om innlogging for dem. `"nyeKontoer": false` slår det av;
  prøveoppsettene **skal** ha det, ellers får de ekte kontoer. Tatt i bruk først når Tor har kjørt linja på Visning.
- Kommer Visning fra 1.1.0, bygges indeksen på nytt (`UTGAVE` 2 kom i 1.2.0). Til den er i gang, svarer søket 503. Det skjer etter
  at de gamle kontoene er sjekket og før den nye hentes, så søket ikke står stille mens foreningens e-post hentes.
- Tester: `cd epostkopi && PYTHONPATH=. python -m unittest discover -s tester -t .` Hele prøven på Windows og Linux arm64:
  `gh workflow run epostkopi.yml`.
- Ny versjon: øk `VERSJON` i `epostkopi/__init__.py`, kjør `gh workflow run epostkopi.yml -f legg_ut=true`, og skriv ny adresse og
  kontrollsum (står i kjøringen) i begge installasjonsskriptene.
- Google-klienten (`googleKlient` i `oppsett.json`) er den fra `felles/Sources/Felles/GoogleAuth.swift`. Be aldri Tor fjerne tilgangen
  på Googles side: det logger ut Brev og Almanakk også.
