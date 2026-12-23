# Brev-lytter

Holder en åpen forbindelse (IMAP IDLE) til hver innboks som har «Ekte push» på i Brev. I det øyeblikket
en e-post kommer, vekker den Edge-funksjonen `brev-push`, som kjører reglene og sender varselet.
Cron-jobben hvert minutt går videre som reserve, så ingenting stopper hvis lytteren er nede.

## Home Assistant
1. Innstillinger → Tillegg → Tilleggsbutikk → ⋮ → Arkiver → legg til `https://github.com/torsparhell/kal-pdabl66y`.
2. Installer «Brev-lytter», lim inn nøkkelen i Konfigurasjon → `nokkel`, og start den. Slå på «Start ved oppstart» og «Vaktbikkje».
3. Loggen skal vise «… lytter» for hver konto.

Nøkkelen ligger i Supabase Vault som `brev_lytter` (be Claude hente den). Den er ikke den samme som cron-nøkkelen.

## Hjemmeserver / Windows (Docker)
```
docker build -t brev-lytter brev-lytter
docker run -d --restart unless-stopped -e BREV_LYTTER_NOKKEL=<nøkkel> --name brev-lytter brev-lytter
```
Eller uten Docker: `BREV_LYTTER_NOKKEL=<nøkkel> node brev-lytter/lytter.mjs` (Node 18 eller nyere).

Kjør bare én lytter om gangen. To lyttere gir ikke doble varsler (brev-push kjører én om gangen), men dobbelt så mange innlogginger.

## Varsel når lytteren er nede (0.2.0)
Lytteren sender livstegn hvert 5. minutt (`brev_lytter_puls`). Edge-funksjonen `brev-vakt` (cron hvert 5. minutt)
sender deg ett varsel hvis livstegnet uteblir i 15 minutter, eller hvis en innboks har vært uten forbindelse i over
5 minutter – med grunnen – og ett varsel når alt virker igjen. E-post kommer uansett via brev-push hvert minutt.

## 0.3.0: Sendt-mappene og reserve på Visning (17.12.2026)
Lytteren følger nå også Sendt-mappa i hver konto (10 forbindelser for 5 kontoer). Sendt e-post vekker innsamleren
(`brev_lytter_sendt`), så live-løpet krysser av gjøremål med en gang.

**Reserve:** samme program på PC-en Visning med `BREV_LYTTER_RESERVE=1`. Den står stille så lenge Home Assistant-lytteren
gir livstegn (`brev_lytter_status`), og tar over når den har vært stille i over 12 minutter. Mens reserven er i bruk,
sier brev-vakt fra at Home Assistant-lytteren er stille.

## 0.4.0: arkivert et annet sted forsvinner med en gang (17.12.2026)
Når en e-post forsvinner fra en innboks (arkivert eller slettet i Gmail på nett, på Mac-en eller av en regel), sender
IMAP-serveren EXPUNGE mens lytteren venter. Lytteren kaller `brev_lytter_borte`, og `brev-push` sender et stille varsel
(`innboksEndret`) til iPhone og Mac, som henter innboksen på nytt. Stille varsler kan Apple utsette eller slå sammen
når det kommer mange; da tas endringen neste gang Brev åpnes, som før.

## 0.5.0: knappetrykk i Home Assistant (19.12.2026)
Lytteren følger også knappetrykk i Home Assistant (alle `event.*`-entiteter, som Hue Tap Dial) og sender hvert trykk
med en gang til `hjem_knapp` i Supabase. Hvilken knapp og trykktype som gjør hva, står i `hjem_innstillinger`
`knapp-kart` (f.eks. Kjøkken Hvit 1–4 = oppvask-kjeden i Gjøreliste). Ukjente knapper ignoreres. Hvert trykk teller;
feiltrykk angres i appen. Krever `homeassistant_api: true` (gir lytteren SUPERVISOR_TOKEN).

## 0.6.0: knapper som styrer ting i Home Assistant (20.12.2026)
En verdi i `knapp-kart` kan nå være `{"navn": "...", "ha": [{"domain","service","target","data"}]}`. Da kjører lytteren
tjenestene selv i Home Assistant med en gang (f.eks. Tap Dial «Gang Svart» = Teslaen: klima, bagasjerom, frunk, lås, ladekabel).

## 0.6.2: veksle (20.12.2026)
En HA-handling kan være `{"veksle": {"entity_id", "hvis": [tilstander], "da": [tjenester], "ellers": [tjenester]}}`.
Lytteren leser tilstanden i HA først: står den i `hvis`, kjøres `da`, ellers `ellers` (også når tilstanden er ukjent).

## 0.7.0: bare ekte trykk, og en fast liste over hva knapper får gjøre (22.12.2026)
To sikkerhetsfunn fra gjennomgangene 22.12.2026 (fe-lytter-1 og sik-hjem-1):

**Bare ekte trykk teller.** Før regnet lytteren enhver endring av en knapp som et trykk – også når knappen bare kom
tilbake etter å ha vært utilgjengelig (Hue-broen mistet kontakten, eller Home Assistant startet på nytt). Da kunne
bilen bli låst opp uten at noen trykket. Nå (`vurderTrykk`):
- en endring fra eller til «utilgjengelig»/«ukjent» er aldri et trykk
- en knapp som dukker opp uten forrige tilstand (omstart) er aldri et trykk; det første lytteren ser etter en ny
  forbindelse er bare utgangspunktet
- tidspunktet må være nytt, og ikke eldre enn 15 sekunder
- svarer Supabase mer enn 30 sekunder etter trykket, kjøres ingenting i Home Assistant (trykk en gang til)

**Fast liste (`TILLATT` i `lytter.mjs`).** Raden `knapp-kart` i databasen velger blant det som står i lista, men kan
aldri gi noe nytt. Klima, avising, ratt- og setevarme, lukke bagasjerommet og låse bilen er lov fra alle knapper.
Det som åpner bilen (lås opp, bagasjerom, frunk, ladekabel) er bare lov fra knappen og trykket det sto på 22.12.2026
(Tap Dial «Gang Svart»). Alt annet logges som «STOPPET» og hoppes over.

**Skal en knapp gjøre noe nytt i Home Assistant** (ny entitet, ny tjeneste, eller Tesla-knappene flyttes til en annen
bryter): legg det i `TILLATT`, øk versjonen i `config.yaml`, og oppdater tillegget. Husarbeid-knapper (tekstverdier i
`knapp-kart`) berøres ikke – de kan fortsatt legges til bare i databasen.

Selvtest uten nett (oppdiktede hendelser): `node brev-lytter/lytter.test.mjs`

## 0.7.2: Tesla-knappen er flyttet (22.12.2026)
Det som åpner bilen (bagasjerom, frunk, lås opp, slipp ladekabelen) er nå bare lov fra den hvite «Teslaknapp»
(`event.teslaknapp`), ikke lenger fra den svarte «Gang Svart». Nytt: hold inne knapp 4 for å blinke med lysene.

## 0.7.1: kontoene hentes raskt igjen etter en feil (22.12.2026)
Feilet den første hentingen av kontoene ved oppstart (nettet var ikke oppe ennå etter omstart eller strømbrudd), ventet
lytteren en halvtime før neste forsøk, og lyttet ikke på noen innboks imens. Nå prøver den igjen etter 30 s, 1 min,
2 min og så videre (dobling opp til en halvtime), og går tilbake til halvtimesrytmen når kontoene er hentet.

## 0.8.0: ladekabelen holdes løs i 5 minutter (Tor 22.12.2026)
Teslaen låser kabelen igjen etter 20–30 sekunder. Etter kort trykk på knapp 4 sender lytteren derfor «slipp ladekabelen»
på nytt ca. hvert 25. sekund i 5 minutter. Før hver ny sending henter den fersk status fra bilen
(`binary_sensor.blodstrupmoen_charge_cable`), og stopper når kabelen er ute. Et nytt trykk gir 5 nye minutter.
Tidene står i `KABEL` i `lytter.mjs`. Starter lytteren på nytt underveis, stopper runden – trykk en gang til.

## 0.9.0: svartidene lagres (Tor 23.12.2026)
Når lytteren har sendt en HA-handling (bilen), lagres tiden fra knappetrykket til Home Assistant svarte, og om det gikk
bra, i tabellen `knapp_svar` (via `hjem_knapp_svar`, beholdes i 30 dager). For ladekabelen lagres også når den ble meldt
ute (handling `ladekabel`, sjekkes ca. hvert 25. sekund). Les: `select * from knapp_svar order by id desc limit 20;`
