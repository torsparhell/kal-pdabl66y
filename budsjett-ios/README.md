# Budsjett – Tors budsjettapp for iPhone

En egen app som virker som You Need A Budget (YNAB), men henter transaksjonene rett fra norske banker via Enable Banking (PSD2, bare lesing). Bygges av GitHub Actions (`budsjett-ios.yml`) og sendes til TestFlight når noe i denne mappa endres på `main`.

## Slik virker den
- **Budsjett:** «Klar til fordeling» øverst. Fordel pengene ut på kategoriene til det står 0 kr. Mål per kategori (fast beløp i måneden, spar opp innen en dato, hold en saldo). Sveip for å fylle et mål eller dekke overforbruk. Tilgjengelig beløp ruller over til neste måned.
- **Kredittkort som i YNAB:** kortkjøp fra en kategori med dekning flytter pengene til kortets betalingskategori. Kjøp uten dekning blir oransje (ny gjeld). Kontant-overforbruk trekkes fra «Klar til fordeling» neste måned.
- **Kontoer:** saldo, avstemming mot banken, søk, sveip for å godkjenne. «Til gjennomgang» samler nye transaksjoner som trenger kategori.
- **Automatisk kategori:** regler (slå på «Bruk alltid for …») og ellers samme kategori som sist for samme mottaker. Overføringer mellom egne kontoer kobles automatisk.
- **Plan:** snitt per måned, gjeld med nedbetalingsplan og graf, langtidsmål.
- **Forslag fra Claude:** alle transaksjoner fra banken får en foreslått kategori, alternativer og en undergruppe (f.eks. «Mat ute og kafé»). De ligger under «Til gjennomgang», gruppert, så hele grupper kan godtas med ett trykk. Reglene ligger i `budsjett.forslagsregler` og brukes av `budsjett.foresla()`.
- **Diverse med undergrupper:** Kategoriene følger Tors oppsett (Faste kostnader, Variable kostnader, Sparemål). Det som ikke passer, havner i Diverse med en undergruppe. Under Diverse → «Undergrupper» kan en undergruppe gjøres til egen kategori (`budsjett.skill_ut`).
- **Fersk start:** budsjettet regnes fra `budsjett.innstillinger` → `budsjett_start` (1.11.2026). Eldre historikk brukes bare til snitt og plan.
- **Pengealder** (YNABs regel 4).

## Smart fordeling (23.12.2026)
- Tryllestaven (`fordel_smart`) regner uten KI (2.1.2027). Knappen «Spør Lokal KI» → `fordel_ki`: KI gir et beløp for hver kategori; lagres i `budsjett.fordel_forslag` og gjenbrukes til forbruk, mål, kategorier eller ledetekst endres.
- **Endre hva KI-knappen gjør:** `budsjett.innstillinger` → `fordel_modell` (`ledetekst`, `modell`, `gulv`). `gulv: true` sikrer at ingen kategori ender under null og at målene fylles, uansett hva Claude svarer. Sett den til false hvis modellen skal kunne fordele mindre enn det.
- Lages når knappen trykkes. Bare forslaget, uten henting: `select backup.nettkall_send('budsjett-synk','','{"bare_forslag":true}', 120000)`.

## Data og sikkerhet
- Alt ligger i Supabase-prosjektet `gjoreliste`, i det **private skjemaet `budsjett`**. Det er ikke åpent for PostgREST eller anon-nøkkelen.
- Appen snakker bare med Edge-funksjonen `budsjett` (kildekoden ligger i `supabase/index.ts`). Funksjonen sjekker Tors vanlige Supabase-innlogging mot lista `eiere` i `budsjett.innstillinger`.
- Enable Banking-nøklene ligger som Edge-hemmeligheter (`EB_APP_ID`, `EB_PRIVATE_KEY`), aldri i repoet.
- Synk: pg_cron-jobben `budsjett-banksynk` kaller funksjonen kl. 05:50, 13:50 og 19:50 (norsk vintertid) med en nøkkel fra Vault (`budsjett_app_token`).
- Beregningen ligger i databasen: `budsjett.oversikt(måned)`, `budsjett.beregn(måned)`, `budsjett.klar_til_fordeling(måned)`, `budsjett.pengealder()`, `budsjett.autokategoriser()`, `budsjett.foresla()`, `budsjett.skill_ut()`. Claude kan bruke dem direkte med SQL.

## Budsjettet på PC-en (1.1.2027, ikke tatt i bruk)
`Budsjett/PCBudsjett.swift` (delt med Mac). Uten adresse i Innstillinger → Sikkerhet brukes skyen som før. Med adresse (en `ts.net`-maskin) lages nøkkelen på PC-en fra passkeyen (PRF), og reservekoden vises én gang. Budsjettkallene går til PC-en først når den svarer `klar`, altså etter at tallene er flyttet. Låst PC virker som uten nett. Venter Windows-appen, viser iPhone et kort øverst i Budsjett («Slipp inn Windows», ny Face ID, eller «Avvis»). Det krever PC-programmet med `/paring/`.

Flyttingen (Innstillinger → Sikkerhet → «Flytt tallene til PC-en»): appen henter alt i skjema `budsjett` med din innlogging (handlingen `eksport`) og sender det til PC-en, som sammenligner rad for rad og svarer bare stemmer eller stemmer ikke. Skyen slettes ikke. Passkeyen borte: «Bruk reservekoden». Er adressen satt, går appen aldri til skyen uten at PC-en har svart at den ikke har tallene (`viaPC`).

**Bankhenting fra PC-en:** Tor lager app hos Enable Banking på PC-en, med `https://<PC-adressen>/callback` som redirect URL, og lar nøkkelfila (`<app-id>.pem`) ligge i Nedlastinger. Programmet tar den inn i det krypterte hvelvet når du låser opp. Fila slettes først når hvelvet er lest tilbake og kontrollert, og Sikkerhet sier at det er gjort. Bankene kobles så til på nytt. Ny app gir nye referanser: kontoer kjennes igjen på kontonummer, og kjøp i overlappende periode telles per dato, beløp og tekst så ingenting dobles. En konto som ikke kan kjennes igjen, lages skjult. En konto Tor har satt som håndført og skjult, men som har kontonummer, hentes av PC-programmet til et eget skjema og vises og telles ingen steder. **Lokal KI:** regnekodens Claude-kall besvares i inkognito på PC-en og går aldri ut. Nye butikker får forslag etter henting (bare butikknavn og kategorinavn). Nettsøk finnes ikke ennå: det krever en egen funksjon i Lokal KI.

## Bank
Tor registrerer en app hos Enable Banking (produksjon, «Activate by linking accounts») med redirect-URL
`https://oqdjxiokzjepznvhbvkn.supabase.co/functions/v1/budsjett/callback`. Banker kobles fra appen (Kontoer → + → Koble til bank) med BankID. Samtykket må fornyes omtrent hvert halvår (Innstillinger → sveip på banken → Forny).

Bundle-ID: `no.sparhell.budsjett`. URL-skjema: `budsjett://`.

## Uten nett og samtykkevarsel (0.2)
- Alt appen leser (oversikt, kategorier, transaksjoner, plan, historikk, regler, undergrupper) lagres på telefonen og vises uten nett. I tillegg hentes de siste 12 månedene (oversikt og alle transaksjoner) i bakgrunnen, høyst hver 6. time. Uten nett filtreres de lagrede transaksjonene på samme måte som i funksjonen.
- Lageret ligger i Application Support (`budsjett-mellomlager/`), utenfor iCloud-sikkerhetskopien, med filbeskyttelse «complete unless open». Det slettes når du logger ut.
- Raden «Uten nett – tallene er fra …» vises øverst i budsjettet når tallene kommer fra telefonen.
- **Samtykket hos Enable Banking:** appen varsler 14 og 3 dager før det går ut, og samme dag kl. 10, med beskjed om å fornye (Innstillinger → sveip på banken → Forny).
- Tilgang: eierlista i `budsjett.innstillinger` har bare kontoen som finnes (30.11.2026), og skjemaet `budsjett` er stengt for API-et.

## Endringer uten nett regnes ut lokalt (0.3)
- Fordeling, flytting, kategorisering og godkjenning uten nett legges i en kø (`budsjett-ko.json`) og regnes ut med en gang på telefonen: kategoriens fordelt/tilgjengelig, «Klar til fordeling», ukategorisert og ikke godkjent, og transaksjonslistene.
- Når nettet er tilbake, sendes køen i rekkefølge, og tallene hentes på nytt fra databasen, som regner nøyaktig (for eksempel kredittkort og pengealder, som ikke regnes lokalt).
- Ny transaksjon, sletting og autofordeling uten nett legges også i køen, men tallene oppdateres først når nettet er tilbake.

## Rettet 22.12.2026 (feiljakt 2026-12-22-fe-budsjett-1 til -5)
- **Planlagte på bankkontoer føres ikke dobbelt:** raden en plan fører, er merket (`transaksjoner.planlagt_id`). Leverer banken samme betaling (samme konto og beløp, høyst 5 dager unna), tar bankens rad over kategori, notat, flagg og deling, og plassholderen slettes. Ligger bankens rad der alt når planen forfaller, føres ingen ny rad.
- **«Forny»/ny tilkobling åpner ikke skjulte kontoer:** en konto som finnes fra før, beholder «skjult». Bare helt nye kontoer fra banken kommer inn synlige.
- **Skjult betyr utenfor:** en skjult konto hentes ikke fra banken, teller ikke i budsjettet (posteringer, startsaldo, «Klar til fordeling», historikk) og vises ikke i «Til gjennomgang». «Vis igjen» tar den inn igjen.
- **«Ferdig» kaster ikke endringer** i en transaksjon med ugyldig beløp eller deling; rente «5.125» er 5,125 %.
- **Mac lagrer ved ⌘Q (ff-budsjett-1):** avsluttes appen med et åpent skjema eller mens angre-boblen står (slettet transaksjon, godkjenning, slettet planlagt), legges endringen rett i køen på disk (`budsjett-ko.json`) og sendes ved neste start. Slettet sparemål, regel eller bankkobling mens boblen står, sendes fortsatt ikke ved ⌘Q.

## Rettet 22.12.2026 (ytelse, feiljakt 2026-12-22-yt-budsjett-1 til -6) – iOS 0.4.5 / Mac 1.0.11
- **Åpner med tallene fra sist:** appen viser det som sist ble hentet med en gang (også ved bytte av måned), og henter ferske tall i bakgrunnen. Kommer appen fram igjen under 30 sekunder etter forrige henting, hentes det ikke på nytt.
- **`budsjett.oversikt()` regner én gang:** `beregn()` kjøres én gang per kall og uten midlertidige tabeller. Tallene er de samme (hele svaret sammenlignet for 22 måneder).
- **Banken har tidsgrense:** hvert kall til Enable Banking gir opp etter 20 sekunder. Henger én bank, føres feilen på den, og de andre hentes.
- **Mac:** «Alle måneder» sorterer bare når noe endres og henter lista én gang etter en endring; «Legg til» lukker arket straks; Type og «I budsjettet» svarer med en gang; ny kategori/gruppe lages ikke to ganger etter tidsavbrudd; ⌘Q mens angre-boblen står dekker også slettet sparemål, regel og bankkobling.
