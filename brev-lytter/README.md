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
