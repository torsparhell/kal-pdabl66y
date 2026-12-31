# Nye apper til Elisabeth

**REGEL 1 – lenken først (Tor 31.12.2026):** lenken til skallet sendes i chatten hennes i samme øyeblikk som bestillingen, **før noe bygges**. Google bruker opptil en time
på å slippe henne inn første gang, og det er hele grunnen til at skallene finnes. Det skjer i koden, aldri av en chat som husker det. Det gjelder også når et tomt venneapp-skall brukes.
**REGEL 2 – hennes navn med en gang (Tor 31.12.2026):** skallet får navnet hun valgte i samme slengen, i Google Play og på telefonen, uten et menneske eller en chat. Aldri «Ny app» eller «Appen min»
hos henne. Lenken venter ikke på navnet.
**REGEL 3 – to varsler på telefonen (Tor 31.12.2026):** (1) når skallet er klart, med lenken i chatten: «Lenken til <navn> er klar». (2) når innholdet er ute og kan hentes, enten hun har åpnet skallet eller ikke,
og enten innholdet kom fra byggejobben eller fra en chat. Aldri bare «Claude har svart». Teksten står i feltet `varsel` på meldingen (`SvarSjekk.kt`).
**Sender en chat innholdet selv** (`<app>-android.yml` med «send»), sier den fra med ett kall: `select elisabeth_innhold_klart('e5');`. Vakta ser at Google har en utgave med innhold, og da først får hun meldingen,
ønskene lukkes og appen er levert. Send henne aldri meldingen selv.

Hun bestiller fra chatten i en av appene sine, og velger navnet selv, også det i Google Play. Koden ligger i dette repoet, som de andre appene hennes.
Bestillingen er **på** fra 25.12.2026, i Vaner 0.9.19, Løft 0.1.8, 75 Hard 0.1.11, Symptomer 0.1.4, Mat 0.1.1 og nyere (bryteren: nederst).

**Ikonet velger hun i chatten (Tor 23.12.2026).** Sammen med spørsmålet om navn får hun alltid nøyaktig tre tegnede forslag, i farger og ensfarget. Hun trykker på ett eller
skriver tallet, og kan be om tre nye, få ett justert, eller si «velg du». Tema, farger og skjermer blir hun aldri spurt om.
- Claude leverer enkel SVG (`_felles/ikonvalg.ts`), som leses strengt og gjøres om til former, farger og tall (`_felles/ikon.ts`). Bare det lagres og vises.
- Forslagene ligger i `elisabeth_ikoner`, som bare hun kan lese. Det valgte ikonet følger bestillingen, og `ikon.py` lager Android-filene av det. `kontroll.py` stopper et annet ikon.
- Bytter hun ikon mens appen bygges, eller etter at hun har fått den, blir byttet et eget ønske som neste kjøring tar.
- Feiler tegningen to ganger, kan hun bestille likevel. Da tegner byggejobben ikonet.
- Hver runde med tre forslag er ett Claude-kall, høyst tre. Kvoten er `ki_grense` «elisabeth-ikon».

## Lageret av tomme skall (databasen eier det, Tor 31.12.2026)
Et **skall** er en tom app som alt ligger i Google Play. Hun får lenken med en gang, appen viser «Appen din lages nå», og hun får varsel når innholdet er ute.
**Bare databasen vet hvilke skall som finnes og hvem som har dem.** Skriv aldri slikt her: `select elisabeth_skall_status();` (ledige, underveis, hvor mange nye som trengs).

| Hva | Hvor |
|---|---|
| Lageret | `elisabeth_reserver`. Et skall er **ledig** bare når koden er på main, den tomme appen ligger i intern testing, testerlista er huket av og lenken er lagt inn. Tabellen nekter ellers |
| Bestillingen tar et skall | `elisabeth_ny_app`. Er lageret tomt, venter bestillingen og får det første som blir ledig (`elisabeth_skall_fordel`) |
| Lenken i chatten | `sendLenker` i `_felles/agent.ts`, rett etter bestillingen. Er den ikke kommet fram, sender vakta den (`elisabeth_apper.lenke_sendt`) |
| Navnet hennes | `skall-navn.yml` (`sett_navn.py`, `play_navn.py`), startet rett etter lenken. `play_navn.py` kjøres også når innholdet sendes |
| Skjermen, statusen og varselet | `Start.kt` og `SvarSjekk.kt` i `elisabeth-felles/`, bare når `AppInfo.tomApp` er satt |
| Hvor langt den er kommet | `elisabeth_apper.steg`, satt av `trening/agent/steg.sh`. Appen spør `elisabeth_app_status` |
| At skallet er byttet ut | `kontroll.py` |

**Vakta** (hvert 10. minutt) har to deler. `elisabeth_vakt_kjor` i databasen ser alle bestillinger, også uten lenke. Edge-funksjonen `elisabeth-vakt` ser på GitHub, sender den tomme appen til intern testing,
sender lenker som mangler, setter navn som mangler, og starter bygg som har stoppet. Det den ikke klarer, blir en sak i `elisabeth_vakt_saker` og en rad i `app_feil` (app `elisabeth-apper`), som Claude leser hver morgen.
Saken lukkes av seg selv når det er i orden. **Tor får aldri varsler om dette.**

### Lag et skall (Claude i Tors Chrome)
Når `select elisabeth_skall_status();` sier `lag_nye` over 0, eller et skall står under `gjor_ferdig`. Gjør det halvferdige ferdig først. Appen er tom og sier ingenting om hva hun vil ha.
1. **Finn en tom app i Google Play.** Ta over et ledig venneapp-skall først, også når en bestilling venter. Prosjektet `tyqpzkyvofvjehxpqbqe`, én setning, så venneappene aldri bygger over det:
   `update app set reserve = false, aktiv = false where id = (select id from app where reserve and aktiv and plattform = 'android' and lenke is not null and not prove order by id limit 1 for update skip locked) returning id, lenke;`
   Pakka er `no.sparhell.<id>`. Er det ingen ledige der heller: opprett en ny app (under).
2. **Nøkkelen:** `select * from elisabeth_skall_nytt('no.sparhell.app08');`, eller `select * from elisabeth_skall_nytt();` for en helt ny app. Svaret er for eksempel `e5`. Nøkkelen er tatt med en gang.
3. **Koden:** `python3 trening/ny-app/lag.py e5 no.sparhell.app08` (uten pakkenavn for en helt ny app). Push på grenen `e5-test/start`, vent til testene er grønne, og flett til `main` (uten `[skip ci]`).
4. **Den tomme appen til intern testing** sender vakta selv, innen ti minutter, når pakka er en venneapp. For en ny app går den etter punkt 5. Kom den ikke dit etter tre forsøk, blir det en sak.
   Sier Google nei til aller første pakke: Test and release → Testing → Internal testing → Create new release → last opp `E5.aab` fra releasen `e5-android` → Next → Save and publish.
5. **Testerlista** (kan bare gjøres i nettleseren): Google Play Console → appen → Internal testing → **Testers** → huk av `Elisabeth` → Save changes → **Copy link**. Så:
   `select elisabeth_skall_testere('e5', '<lenken>', '<navnet i Google Play nå>');`
   Den svarer hva som mangler. Blir skallet ledig, og noen venter, får hun lenken med en gang. Send henne ingenting selv.

**Opprette en ny app** (bare når ingen er ledige): Play Console (kontoen TorSparhell) → **Create app** → App name `Ny app`, Package name `no.sparhell.<nøkkel>` (kan aldri endres), Norwegian, App, Free. Erklæringene huker Claude
av selv. Tor har godtatt dem (25.12.2026). Er vilkårene nye eller endret, spør først. Så Users and permissions → tjenestekontoen → App permissions → Add app → samme tilgang som på de andre, **med «Manage store presence»**, ellers kan
ikke navnet byttes → Apply → Save changes.

Gjelder alle nye Android-apper i Google Play, også Tors egne: ta over et ledig venneapp-skall før du oppretter en ny (Tor 29.12.2026). Skallene som er holdt av til Elisabeth, tas bare av bestillingene hennes.

**Bytt navn** for hånd (bare når det står en sak om det): Google Play Console → appen → Butikkoppføring → appnavn → lagre og send inn. Så `select elisabeth_app_navn_byttet('e5', '<navnet>');`.

### Helhetstest med prøvekonto (Elisabeth ser ingenting)
Prøvekontoen har sin egen chat, sine egne apper og sin egen innlogging. Alt kjøres som SQL i `oqdjxiokzjepznvhbvkn`. Den bruker et ekte ledig skall, og bygget tar plass i den samme køen som hennes: kjør den når ingenting av hennes venter.
1. `select elisabeth_prove_start();` og `select elisabeth_prove_innlogg();` (billetten varer en time, kjør den siste igjen når den er gått ut)
2. `select elisabeth_prove_si('Jeg vil ha en ny app …');` går gjennom det ekte live-svaret. Les med `select elisabeth_prove_les();` etter et halvt minutt. Svar på navn og ikon på samme måte.
3. Følg `elisabeth_prove_les()`: lenken skal ligge i chatten i det samme svaret, `apper[].lenke_sendt` før bygget er ferdig, `navn_i_play` lik navnet innen ti minutter, og til slutt `levert` og meldingen om at appen er klar.
4. Rydd alltid: `select elisabeth_prove_rydd();`. Skallet må så tømmes: `python3 trening/ny-app/lag.py e5 --paa-nytt`, og push. Sett så navnet i Google Play tilbake
   (det som står i `navn_i_play` i `elisabeth_reserver`): `gh workflow run skall-navn.yml -f app=e5 -f navn="<navnet>"`. Den sender også den tomme appen. Det blir ledig igjen når vakta har sett den tomme appen i Google Play.

### Prøvene
`trening/tester/edge_test.ts` (lenken først, navnet, skall, vakta, ingen varsler), `trening/tester/db/kjor.sh` (lageret), `ny_app_test.py`, `play_navn_test.py`. De går av seg selv når noe her endres (`elisabeth-prover.yml`), og `edge-utlegg.yml` legger ikke ut noe når den første er rød.

## Legge ut (i denne rekkefølgen, etter `trening/BYGGSPERRE.md`)
1. Kjør `supabase/migrasjoner/2026-12-23-elisabeth-nye-apper.sql` i `oqdjxiokzjepznvhbvkn`. Får den ikke låsen på 3 sekunder, er ingenting endret: kjør den igjen.
2. Flett grenen `elisabeth-nye-apper` til `main`, og push med `[skip ci]` i den siste commit-meldingen.
3. Actions → «Edge-funksjoner → Supabase» → Run workflow, med `trening-agent,vaner-agent,trening-claude,vaner-claude,elisabeth-vakt` i feltet «funksjoner».
4. Alt er som før for henne, siden bryteren er av: chatten får den samme ledeteksten (i Vaner er Mat nå med i lista over appene hennes), og byggejobben leser ikke `regler.md`. Se at chatten svarer, og at neste byggejobb går som vanlig.

## Legge ut ikonvalget (etter punktene over)
Lenkene og ikonene i chatten må være ute hos henne før bryteren skrus på, så rekkefølgen er trygg uansett når den kjøres.
1. Kjør først `supabase/migrasjoner/2026-12-23-elisabeth-apper-logg.sql` i `oqdjxiokzjepznvhbvkn`. Den retter «nye apper», som alt er lagt ut: uten den havner navnet
   på en ny app i endringsloggen. Kjør så `2026-12-23-elisabeth-ikonvalg.sql`. Ingen av dem rører tabeller appene bruker. Får de ikke låsen på 3 sekunder: kjør igjen.
   Kjør `supabase/sikkerhet/prover.sql` etterpå.
2. Flett grenen `elisabeth-ikonvalg` til `main`, og push med `[skip ci]` i den siste commit-meldingen.
3. Grenen `elisabeth-ikonvalg-vaner` ligger oppå `vaner-feilretting`: push den dit (`git push origin origin/elisabeth-ikonvalg-vaner:refs/heads/vaner-feilretting`). Den bygges ikke før hun ber om noe.
4. Actions → «Edge-funksjoner → Supabase» → Run workflow, med `trening-agent,vaner-agent,trening-claude,vaner-claude` i feltet «funksjoner».
5. Bryteren er fortsatt av, og chatten får den samme ledeteksten som før. Se at den svarer.

## Skru på
`2026-12-23-elisabeth-apper-logg.sql` skal være kjørt først, også om ikonvalget ikke er lagt ut.
Gjort 25.12.2026. Lenken til den ferdige appen kommer i chatten hun bestilte fra, så den appen må kunne åpne lenker. Versjonen som kan det, føres inn per app.
Appen må også kunne vise ikonforslagene (`ikon_fra`). Begge må være satt:

    update vaner_oppsett set verdi = jsonb_set(verdi::jsonb, '{lenke_fra,loft}', '"<versjonen>"')::text where nokkel = 'nye_apper';
    update vaner_oppsett set verdi = jsonb_set(verdi::jsonb, '{ikon_fra,loft}', '"<versjonen>"')::text where nokkel = 'nye_apper';
    update vaner_oppsett set verdi = jsonb_set(verdi::jsonb, '{paa}', 'true')::text where nokkel = 'nye_apper';

`true` byttes med `false` for å skru av. Apper som alt er bestilt, går som før.

## Angre bare ikonvalget (funksjonene først)
1. Skru av bryteren. Er et ikon valgt til en app som er bestilt, **stopp her**: `select count(*) from elisabeth_ikoner where app is not null;` skal være 0.
2. `git revert <commiten>` på `main` med `[skip ci]`, og legg ut de fire funksjonene for hånd. Vaner: `git revert` på `vaner-feilretting` hvis den ikke er bygget ennå.
   Chatten i appene tåler at tabellen er borte: den spør bare etter ikoner under svar som har dem.
3. Først da: `angre-ikonvalg.sql`.

## Angre (funksjonene først)
Er ikonvalget lagt ut, angres det først (over).
Vil du bare stoppe bestillingen, holder det å skru av bryteren.

0. **Kan det angres?** `select count(*) from elisabeth_apper;` Er svaret ikke 0, **stopp her**: hun har bestilt en app, og bestillingen ville gått tapt.
   Skru av bryteren i stedet. Er svaret 0: skru av bryteren først, og kjør spørringen én gang til, så ingen bestilling kommer inn mens du holder på.
1. `git revert <commiten>` på `main`, med `[skip ci]` i meldingen. Alt er én vanlig commit.
2. Legg ut de samme fem funksjonene for hånd, som i punkt 3 under «Legge ut».
3. Først da: `angre.sql`. Den nekter også hvis en app er bestilt.

Skal nødbremsen (`trening/BYGGSPERRE.md`) også bort, angres nye apper først, alle punktene her, og bremsen etterpå.
