# Banklinjer fra Fiken – døgnjobb på PC-en Visning (vei B)

Tor 19.12.2026: banklinjene skal hentes automatisk én gang i døgnet, så serveren ser nye linjer uten at Tor åpner
Regnskap. To veier prøves en uke og evalueres **26.12.2026**:

- **A** – bakgrunnsoppdatering i Regnskap-appen (`regnskap-ios/Regnskap/BanklinjeHenter.swift`, kilde `app-bakgrunn`;
  når Tor åpner appen selv: `app-forgrunn`).
- **B** – denne døgnjobben på Windows-PC-en «visning» (kilde `visning-pc`).

Fikens offisielle API har ikke banklinjene, så jobben bruker Fikens egne nettside-kall (ctx `dok-fiken-web`):
`POST bank/bkbf/samleNyeKontoutskriftlinjer?bankkonto=ID` på hver aktive konto, så alle sidene av
`GET bank/bkbf/linjer?…inkluderBehandlet=false…`, og lagrer linjene med `regnskap_banklinjer_lagre` (samme som appen).
Kallene gjøres inne i Fikens egen side i en **egen Edge-profil** (`%USERPROFILE%\regnskap-banklinjer\edge-profil`),
styrt av `playwright-core`. Den deler ikke innlogging med appen eller med Tors vanlige Edge.

## Logg
Hvert forsøk gir én rad i `regnskap_hent_logg` – også når det feiler (`innlogget = false`, `feil` = teksten).
Raden skrives før hentingen, så et forsøk som stoppes underveis står igjen uten `ferdig` (= avbrutt).
**Tom logg betyr «kjørte ikke»** (PC-en av, oppgaven ikke installert).

```sql
select * from regnskap_hent_status;                                  -- én linje per kilde per døgn
select * from regnskap_hent_logg order by startet desc limit 20;     -- hvert forsøk
```
På PC-en: `%USERPROFILE%\regnskap-banklinjer\logg.txt`.

## Det Tor må gjøre første gang (uten dette gir B bare `innlogget = false` hele uka)
1. Be Claude om en engangskode (Claude lager den med `select innsamling.lag_engangskode();`).
2. På PC-en Visning: åpne PowerShell og kjør
   ```
   irm https://raw.githubusercontent.com/torsparhell/kal-pdabl66y/main/visning/banklinjer/installer.ps1 | iex
   ```
   og lim inn koden. Skriptet installerer det som trengs og lager den planlagte oppgaven «Banklinjer fra Fiken»
   (hver dag kl. 12:30 – endret fra 04:30 den 26.12.2026, se «Klokkeslettet» under; vekker PC-en fra hvile, og kjører når PC-en er på igjen hvis den var av).
3. Et Edge-vindu åpner seg på Fikens innloggingsside. **Logg inn med din vanlige Fiken-bruker og kryss av for
   «Husk meg».** Godkjenn eventuell kode på telefonen. Vinduet lukkes av seg selv når du er inne.
4. Skriptet prøvekjører med en gang. Raden i `regnskap_hent_logg` skal da ha `innlogget = true`.

**Logget ut senere?** (loggen viser `innlogget = false`): dobbeltklikk «Logg inn i Fiken (banklinjer)» på
skrivebordet til PC-en og gjør punkt 3 igjen.

## Klokkeslettet (Tor 26.12.2026)
Jobben gikk først kl. 04:30. Evalueringen av prøveuka 19.–26.12 viste at Fiken ikke har de nye linjene
så tidlig: de 36 nye linjene i uka kom da Tor åpnet appen 22.12 kl. 10:53 UTC (11:53 norsk tid), mens både
døgnjobben kl. 04:30 og appens bakgrunnshenting kl. 05–08 hadde funnet 0 samme morgen. JBF leverer altså
en gang på formiddagen, og klokkeslettet er flyttet til **12:30**.

Er jobben alt installert, holder det å endre klokkeslettet på den (ingen engangskode, ingen ny innlogging).
I PowerShell på PC-en Visning:
```
Set-ScheduledTask -TaskName "Banklinjer fra Fiken" -Trigger (New-ScheduledTaskTrigger -Daily -At "12:30")
```
Innstillingene (vekk PC-en, kjør når den er på igjen) ligger i oppgavens Settings og røres ikke av dette.
Sjekk etterpå med `select * from regnskap_hent_status where kilde = 'visning-pc' order by dag desc;` –
`forste` skal vise 11:30 (UTC, altså 12:30 norsk tid).

PC-en må stå på (eller i hvile) med Tor pålogget Windows – oppgaven kjører i hans Windows-økt, som lytterne.

## Filer
- `hent.mjs` – jobben (`node hent.mjs`) og første innlogging (`node hent.mjs --logg-inn`).
- `installer.ps1` – oppsettet over. Nøkkelen (`regnskap_henter` i Vault) kommer via `visning_oppsett` og ligger bare i
  `start.cmd` på PC-en, aldri i repoet.
- Databasen: `supabase/migrasjoner/2026-12-19-banklinjer-hentelogg.sql` og `2026-12-19-banklinjer-henter.sql`.

Klokkeslettet er gjettet (JBF leverer én gang i døgnet, ukjent når). Endres i `$klokka` i installer.ps1, eller i
Oppgaveplanlegging på PC-en. Velges det bort 26.12: slett oppgaven «Banklinjer fra Fiken» og mappen.
