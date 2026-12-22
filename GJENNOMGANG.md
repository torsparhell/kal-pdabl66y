# Kodegjennomgang – bare det som er nytt

Laget 7.12.2026 (Tor: «neste gang jeg ønsker en kodegjennomgang, skal den ikke bruke tid og kvote på det som alt er
gjennomgått»). **Les denne før du starter en gjennomgang av koden**, uansett om Tor sier «kodegjennomgang»,
«gjennomgang av appene», «se over koden», «sjekk sikkerhet/design/funksjoner i appene» eller lignende.

## Hva som er gjort før
- **6.–7.12.2026: full gjennomgang** av hele repoet (4,7 MB, 404 filer) med fire briller: feil, sikkerhet, design og
  funksjoner. Kostet ca. 5,7 mill. tokens og traff 5-timersgrensen. 398 funn i `feiljakt_funn` (kilde `gjennomgang`).
  De 10 høye og 67 middels om datatap, dobbeltsending og sikkerhet er kontrollert mot koden og de fleste rettet.
- **Feiljakten** (planlagt, onsdag og søndag) leser alt nytt med feil-brillene. Se FEILJAKT.md.

## Brudd på reglene som gjennomgangen skal se etter
- **7.12.2026, Regnskap 0.31 (commit 8ed4beb/d856756): skisseregelen brutt.** Tor valgte skisse A (bare det grønne
  kortet på forsiden). Chatten bygde i tillegg ting som aldri var med i skissen, uten å vise dem først: økta etter
  «Start føringen» (banklinjesiden med «1 av 14» og «Hopp over»), at Registrer i den økta hopper over
  bekreftelsesspørsmålet (`OktKobling.direkte`), at «Start» i søylen tar klare bilag først, og lete-raden «Leter etter
  bilag … X av Y». Regelen (CLAUDE.md, TORS-SMAK.md): ny skjerm eller endret oppførsel skal vises som skisse og velges
  av Tor før koden skrives – også det som følger etter knappen han valgte. Sjekk i gjennomgangen at nye skjermer og
  endret oppførsel har et skissevalg fra Tor i `<app>-ios/DESIGN.md`. (Tor godkjente det bygde i etterkant: «Behold det som det er».)

- **18.12.2026, Gjøreliste «Si noe om denne»: KI-venting laget kjedelig.** Første skisse viste en liten grå spinner
  («Claude ser på det») mens Claude jobber. Tor: «ikke bare ha en liten kjip grå drit som spinner … gjør det GØY å
  bruke appen! KI er GØY.» Sjekk i gjennomgangen: venting på KI, ferdige resultater og avsluttede oppgaver skal ha
  belønning og følelse (grønn, låst rad, spinnende ring der sirkelen er, liten animasjon når det er klart, åpnes som
  en «lootbox light») – uten slotmaskin, konfetti overalt eller lyder. Grå spinnere og tørre statuslinjer er et funn.

Hele kodebasen skal **ikke** leses på nytt. Det gjøres bare når Tor sier det uttrykkelig («les hele kodebasen på
nytt»), og da sier du først hva det koster (over 5 mill. tokens).

## På API-kreditten (fra 21.12.2026)
En gjennomgang kan kjøres uten abonnementskvote: `python3 .github/scripts/gjennomgang-biter.py` viser bitene (én app-familie per bit, høyst ca. 150k tokens). Start én bit: `gh api -X POST repos/torsparhell/kal-pdabl66y/actions/workflows/planlagt-claude.yml/dispatches -f ref=main -f 'inputs[jobb]=gjennomgang' -f 'inputs[bit]=<bit>'`. Flere biter kan gå samtidig. Sonnet leser og fører funn i `feiljakt_funn` (kilde `gjennomgang-kreditt`, status `sett`); den retter ikke. Kostnad og sluttmelding: `kreditt_kjoring` der `jobb = 'gjennomgang:<bit>'`.

## Fremgangsmåte
### 0a. Sikkerhet først: kjør prøvene, ikke les en gammel rapport (Tor 22.12.2026)
Gjelder **hver** gjennomgang som har med sikkerhet å gjøre, også «se over alt». Tar ca. fem minutter.
1. Les sikkerhetskartet: `select tekst from ctx where id='sikkerhetskart'` – **øverst står «AVKLART MED TOR»: det tas aldri
   opp igjen, og nye avklaringer føres der i samme svar** (Tor 22.12.2026). Resten er hva som er åpent, hva som er lukket og hvordan det prøves, og
   alle veier inn og ut. (Detaljer om åpne hull står bare der, aldri i dette offentlige repoet.)
2. Kjør prøvene. Det som er rødt, er et funn, uansett hva en tidligere rapport sier:
   - `supabase/sikkerhet/prover.sql` – hele fila i `execute_sql`. Rettigheter, åpne funksjoner, falske krasjrapporter og feilmeldinger,
     kjøringenes tilganger. Alt rulles tilbake.
   - `deno test --no-check -A --node-modules-dir=none --no-lock supabase/sikkerhet/` – e-post med instruks, RSS, SQL-sperren, Word og Excel, workflows.
   - `python3 supabase/sikkerhet/avhengigheter.py` – kjente feil i pakkene til Edge-funksjonene.
   - Siste kjøring av `backup-prove.yml` – om nattkopien faktisk lar seg hente tilbake.
3. **Følg hver vei helt fram:** hvem kan skrive her uten innlogging → hvem kopierer det videre → hvilken kjøring leser det → hva kan den gjøre
   og sende ut? Hullene 22.12 lå i leddene mellom delene, ikke i én fil.
4. Finner du et nytt hull: skriv prøven først (den skal bli rød), rett, se at den blir grønn, og oppdater kartet i ctx i samme omgang.
   Er hullet ikke tettet, skal prøven bare stå i kartet, ikke i repoet.

### 0. Les notatene til deg (Tor 7.12.2026)
Les `ctx`-raden `notater-review` (`select tekst from ctx where id='notater-review'`). Der legger Tor og andre chatter
igjen ting de har funnet ut at oppsettet eller instruksene svikter på. Ta stilling til hvert åpne punkt i gjennomgangen,
og flytt det du har håndtert til «Håndtert» med dato.

### 0b. Slå på samling av opplastinger (Tor 22.12.2026)
`python3 .github/scripts/opplasting.py samling på`, før noen agent starter. Da får hver utgave høyst én opplasting i timen.
Agentene leverer koden på main med `[skip ci]` etter grønt prøvebygg og starter aldri opplastinger; det står i oppdraget de
får. Hovedchatten sender hver utgave én gang til slutt (`gh workflow run <utgave>.yml --ref main`). Bryteren slår seg av
etter et døgn; varer gjennomgangen lenger, slå den på igjen.

### 1. Les statusen først (billig)
Supabase-prosjektet `oqdjxiokzjepznvhbvkn`, koblingen «Supabase uten masing»:
```sql
select id, verdi from feiljakt_status where id in ('gjennomgang','kode');
select app, status, alvor, count(*) from feiljakt_funn where status in ('sett','ukontrollert') group by 1,2,3 order by 1,2,3;
```
`gjennomgang.sha` er commiten forrige kodegjennomgang var ferdig med. `kode.sha` er hvor langt feiljakten har lest.

### 2. Mål omfanget før du leser noe
```
git clone --depth 300 https://github.com/torsparhell/kal-pdabl66y   (eller git fetch --depth=300 origin main)
python3 .github/scripts/gjennomgang-omfang.py <gjennomgang.sha> --skriv
```
Skriptet viser endrede filer og linjer per app og anslår tokens, og skriver én diff per app til `/tmp/gjennomgang/`.
- Si til Tor i én linje hva som er nytt og omtrent hva det koster, **før** du starter, hvis summen er over ca. 300 000 tokens.
- Ber Tor om én app eller én brille («bare sikkerhet», «bare Brev»), les bare det.

### 3. Les diffen, ikke filene
- Les `/tmp/gjennomgang/<app>.diff` (endringene med 10 linjer rundt). Åpne hele fila bare når en endring ikke kan
  vurderes uten.
- **Feil-brillene:** commits feiljakten alt har lest (`gjennomgang.sha..kode.sha`) trenger ikke leses for feil på nytt.
  Les dem bare for sikkerhet, design og funksjoner.
- **Under ca. 4000 endrede linjer: les selv, uten underagenter.** Over: én underagent per app, høyst tre om gangen
  (20 samtidige traff 5-timersgrensen 7.12). Underagentene leser og rapporterer; du kontrollerer og retter.
- **Risikobitene leses med den sterkeste modellen fra start (12.12.2026):** penger og føring, sending, kø/synk og
  Edge-funksjoner. Sonnet-underagenter fant det som står på én linje, men overså kappløp og følgefeil på tvers av
  filer; etterkontrollen fant 10+ høye funn til. Bruk Sonnet bare på rene visningsbiter. La alltid en frisk
  gjennomlesing kontrollere dine egne rettinger før push (fant 4 følgefeil 12.12).
- Gamle, ukontrollerte funn: finnes det rader i `feiljakt_funn` med status `ukontrollert` for en fil som er i diffen,
  kontroller dem i samme slengen (`select nokkel, tekst from feiljakt_funn where status='ukontrollert' and notat like '%<filnavn>%'`).
  Slik tømmes den gamle haugen etter hvert, uten egen kjøring.

### 4. De fire brillene
1. **Feil:** mønstrene og sjekklista i FEILJAKT.md (kø uten nett, dobbelttrykk, tidsavbrudd, stille `try?`, sletting uten angre).
2. **Sikkerhet:** begynn med 0a. Så i diffen: nøkler og personopplysninger i koden (repoet er offentlig), tabeller uten RLS, Edge-funksjoner uten
   tilgangssjekk, lenker og filer fra e-post, workflows som kan kjøre fremmed kode.
3. **Design:** bare endrede skjermer. Hold dem mot `design/IOS-DESIGNREGLER.md`, `design/TORS-SMAK.md` og appens
   `DESIGN.md`. Se på skjermbildene fra bygget hvis appen har dem. Meld brudd på reglene, ikke egen smak.
4. **Funksjoner:** er det nye bygget i alle utgavene (iPhone, Mac, nett, Android)? Mangler angre, tom tilstand,
   feilmelding eller innstilling som de andre appene har?

### 4b. Grenser hos tjenestene vi bruker (fast punkt, Tor 22.12.2026: «har du aldri tatt hensyn til dette taket i våre
kodegjennomganger»)
Sjekk hver gang, og før det som nærmer seg som funn – også når ingen kode er feil:
- **Apple:** `python3 .github/scripts/opplasting.py status`. Hvor nær 150 kom vi siden sist, og holdt samlingen?
- **Databasen:** `select pg_size_pretty(pg_database_size(current_database()))` mot grensen i Supabase-abonnementet, og hvilke tabeller som vokser.
- **GitHub:** står bygg lenge i kø (`gh run list --status queued`), og brukes API-grensen opp av skript som spør ofte?
- **Kvote og kreditt:** hva gjennomgangen og de faste kjøringene koster (`select public.kreditt_helse(7)`), mot det som er igjen.
Ny tjeneste med et tak: legg den til her, og bygg vernet før taket er nådd.

### 5. Hvert funn kontrolleres med en gang
Ikke lag en ny haug med «ukontrollert». Før et funn føres: les koden én gang til og bekreft det. Sjekk at det ikke
finnes fra før (`select nokkel, status from feiljakt_funn where notat like '%<filnavn>%'`). Før det så med status
`sett` (bekreftet) eller `rettet` (med commit). Lave funn (kosmetikk, kommentarer) føres bare når de er rettet i samme omgang.
Rett det som er lite og trygt (reglene i FEILJAKT.md), én app per commit.

### 6. Avslutt
Når alt er sendt: `python3 .github/scripts/opplasting.py samling av`.
```sql
update feiljakt_status set verdi = jsonb_build_object('sha','<HEAD du leste til>','dato','<dato>','merknad','<apper, linjer, tokens brukt>'), oppdatert = now() where id = 'gjennomgang';
```
- Rapport til Tor: én linje per funn, per app – hva han ville merket, rettet (versjon) eller hva som trengs.
- Én datert linje i ctx `p-effektivitet-logg` med hva kjøringen kostet (linjer lest, omtrent tokens), så neste anslag blir bedre.

## Små forbedringer bygges, ikke legges til godkjenning (Tor 12.12.2026)
Finner gjennomgangen en liten mangel som følger reglene hans (menyvalg, hurtigtast, rad eller knapp som de andre
utgavene har, noe fra «Det åpenbare» i `design/TORS-SMAK.md`): bygg det og si kort hva som er nytt. Skisse bare for
ny skjerm eller ny flyt. «Jeg har vel bedt om at du skal gjøre det bedre så lenge det ikke bryter med mine regler.»

## Tall til anslag
| Dato | Hva | Lest | Kostnad |
|---|---|---|---|
| 6.–7.12.2026 | Hele repoet, 38 biter, Sonnet-underagenter | 4,7 MB | ca. 5,7 mill. tokens |
| 7.12.2026 | Kontroll av 77 funn mot koden, Fable, uten underagenter | utdrag | én lang chat |
| 7.12.2026 | Diffen siden gjennomgangen (34 timer, 53 commits) | 5 135 nye linjer | anslått ca. 200 000 tokens å lese |
| 21.12.2026 | Test på API-kreditten: biten «almanakk» (`gjennomgang-biter.py`), Sonnet, jobben `gjennomgang` i planlagt-claude.yml | 38 filer, ca. 103k tokens | 1,10 USD, 3,5 min, 55 turer, 18 funn (5 middels). Hele kodebasen (33 biter) anslått 35–45 USD |
