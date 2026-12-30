# Nye apper til Elisabeth

Hun bestiller fra chatten i en av appene sine, og velger navnet selv, også det i Google Play. Koden ligger i dette repoet, som de andre appene hennes.
Bestillingen er **på** fra 25.12.2026, i Vaner 0.9.19, Løft 0.1.8, 75 Hard 0.1.11, Symptomer 0.1.4, Mat 0.1.1 og nyere (bryteren: nederst).

**Ikonet velger hun i chatten (Tor 23.12.2026).** Sammen med spørsmålet om navn får hun alltid nøyaktig tre tegnede forslag, i farger og ensfarget. Hun trykker på ett eller
skriver tallet, og kan be om tre nye, få ett justert, eller si «velg du». Tema, farger og skjermer blir hun aldri spurt om.
- Claude leverer enkel SVG (`_felles/ikonvalg.ts`), som leses strengt og gjøres om til former, farger og tall (`_felles/ikon.ts`). Bare det lagres og vises.
- Forslagene ligger i `elisabeth_ikoner`, som bare hun kan lese. Det valgte ikonet følger bestillingen, og `ikon.py` lager Android-filene av det. `kontroll.py` stopper et annet ikon.
- Bytter hun ikon mens appen bygges, eller etter at hun har fått den, blir byttet et eget ønske som neste kjøring tar.
- Feiler tegningen to ganger, kan hun bestille likevel. Da tegner byggejobben ikonet.
- Hver runde med tre forslag er ett Claude-kall, høyst tre. Kvoten er `ki_grense` «elisabeth-ikon».

## Reserven: en tom app ligger alltid klar (Tor 23.12.2026)
Bestiller hun, får hun lenken i chatten med en gang. Appen viser «Appen din lages nå» med Bestilt, Lages, Kontrolleres og Klar, og hun får varsel som åpner Google Play når
innholdet er ute. Da er navnet i Google Play og navnet og ikonet på telefonen hennes. Ligger det ingen klar, går alt som i neste kapittel.

| Hva | Hvor |
|---|---|
| Skjermen, statusen og varselet | `Start.kt` og `SvarSjekk.kt` i `elisabeth-felles/`, bare når `AppInfo.tomApp` er satt |
| Lenken i chatten | `sendLenker` i `_felles/agent.ts` |
| Hvor langt den er kommet | `elisabeth_apper.steg`, satt av `trening/agent/steg.sh` i byggejobben. Appen spør `elisabeth_app_status` |
| Navnet i Google Play | `play_navn.py`, rett før utgaven med innholdet sendes. Går det ikke, får Tor beskjed om å bytte det for hånd |
| At skallet er byttet ut | `kontroll.py` |

### Ta over en tom venneapp (Tor 28.12.2026) – prøv dette først
**Gjelder ALLE nye Android-apper i Google Play, også Tors egne (Tor 29.12.2026): ta alltid over et ledig skall. «Create app» bare når det ikke ligger noe ledig.** Tatt: `app04` (e2), `app01` (Hjemme, `hjem-android/`).
**Holdt av til Elisabeth (Tor 30.12.2026): `app06`** – bruk den FØRST til neste Elisabeth-app (`lag.py e3 no.sparhell.app06`). Hun er alt lagt til som tester; lenken står i `app.lenke` hos venneappene (hopp over søket og `reserve = false` i punkt 1). Ledige vennereserver: `app07`–`app09`.
Ligger det en ledig Android-reserve hos venneappene, brukes den, så slipper vi å opprette en ny app i Google Play. Samme signeringsnøkkel, og lenken virker alt.
1. I Supabase-prosjektet `venneapper`: finn en ledig (`select id, lenke from app where reserve and aktiv and plattform = 'android' and lenke is not null and not prove;`), og sett `reserve = false, aktiv = false` på den **først**, ellers bygger venneappene over den.
2. `python3 trening/ny-app/lag.py e2 no.sparhell.app04`. Pakkenavnet i Google Play står da i `applicationId`; alt annet heter etter nøkkelen.
3. Prøvegren, `main`, og første utgave med «send», som i punkt 2 og 5 under.
4. Google Play Console → appen → Internal testing → Testers: huk av lista `Elisabeth`. Så punkt 7 og 8 under, med lenken fra punkt 1.

### Lag en reserve (Claude i Tors Chrome)
Gjøres første gang, og hver gang Tor får varselet «Det ligger ingen tom app klar til Elisabeth». Appen er tom og sier ingenting om hva hun vil ha.
1. **Nøkkelen:** `select * from elisabeth_reserve_neste();` Svaret er for eksempel `e1`. Bruk den under.
2. **Skallet:** `python3 trening/ny-app/lag.py e1`. Push på grenen `e1-test/start`, vent til testene er grønne, og flett til `main`.
3. **Google Play Console** (kontoen TorSparhell) → **Create app**:
   - App name: et nøytralt navn, for eksempel `Ny app`. Det byttes av seg selv senere
   - Package name, hvis feltet er der: `no.sparhell.e1`. Kan aldri endres
   - Default language: Norwegian. App, ikke Game. Free
   - Erklæringene (Developer Program Policies, US export laws, Play App Signing): Claude huker av selv. Tor har godtatt dem (25.12.2026) og skal ikke
     spørres. Er vilkårene nye eller endret, spør først → **Create app**
4. **Users and permissions** → tjenestekontoen som laster opp de andre appene → App permissions → Add app → samme tilgang som på de andre. **«Manage store presence» må være med**,
   ellers kan ikke byggejobben bytte navnet. → Apply → Save changes.
5. **Første utgave:** Actions → «E1 Android → AAB» → Run workflow → huk av «Send til intern testing i Google Play». Fra en chat:
   `gh api -X POST repos/torsparhell/kal-pdabl66y/actions/workflows/e1-android.yml/dispatches -f ref=main -F 'inputs[send]=true'`
   Grønt betyr at Google selv har bekreftet at utgaven ligger der (`play_spor.py`). Sier Google nei til første pakke: Test and release → Testing → Internal testing → Create new release →
   last opp `E1.aab` fra releasen `e1-android` → Next → Save and publish. Byggejobben velger selv å sende når hun har bestilt noe (`trening/agent/bygg.sh`).
6. Internal testing → **Testers** → huk av den samme testerlista som de andre appene hennes har → Save changes → **Copy link**. Lenken vises først når utgaven er publisert, og kan bruke noen timer på å virke.
7. **Prøv lenken** med Tors egen konto, hvis den står på lista: siden skal åpne seg, og appen kunne lastes ned. Send ingenting til henne.
8. **Klar:** `select elisabeth_reserve_klar('e1', '<lenken>', 'Ny app');`

Har hun bestilt mens du holdt på, sier punkt 8 nei. Da er den appen hennes: bruk `elisabeth_ny_app_klar` (punkt 5 i neste kapittel) i stedet.
Butikkoppføring, bilder og skjemaene ellers trengs ikke for intern testing. Byttes navnet, kan Google bruke litt tid på å vise det.

### Legge ut reserven (ingenting er synlig for henne: bryteren er av)
1. Kjør `supabase/migrasjoner/2026-12-23-elisabeth-reserve.sql` i `oqdjxiokzjepznvhbvkn`. Får den ikke låsen på 3 sekunder: kjør igjen. Så `supabase/sikkerhet/prover.sql`.
2. Flett grenen `elisabeth-reserve` til `main`, og push med `[skip ci]` i den siste commit-meldingen.
3. Actions → «Edge-funksjoner → Supabase» → Run workflow, med `trening-agent,vaner-agent,trening-claude,vaner-claude` i feltet «funksjoner».
4. Lag reserven (over). Den kan ligge klar lenge før bryteren skrus på.

Angre: funksjonene først (`git revert` og utlegging), så `angre-reserve.sql`. Den nekter når en reserve finnes eller en app er bestilt. Dette angres før ikonvalget og nye apper.

## Når en app er bestilt uten at det lå en reserve (Claude i Tors Chrome)
Tor har fått varselet «En ny app til Elisabeth må opprettes» eller «Navnet på en av Elisabeths apper skal byttes». Claude gjør det, også avkryssingene i Google Play (se punkt 3 under «Lag en reserve»).
**Spør ham ikke om hva appen er, og fortell det ikke.** Les aldri `elisabeth_onsker` eller chattene hennes: du trenger bare nøkkelen og navnet.

1. **Hvilken:** `select * from elisabeth_nye_apper_venter();` gir nøkkelen (`e1`), pakkenavnet, navnet hun valgte, og om appen skal opprettes eller bytte navn.
2. **Skallet:** `python3 trening/ny-app/lag.py e1`. Push det på grenen `e1-test/start`, og vent til testene er grønne. Flett så til `main` (uten `[skip ci]`, ellers kan det ta noen minutter før GitHub kjenner workflowen).
   Da bygges `E1.aab` (release `e1-android`). Det lastes ikke opp av seg selv ennå.
3. **Google Play Console** (kontoen TorSparhell): Opprett app → navnet hun valgte, norsk, app, gratis. Erklæringene huker Claude av selv, som under «Lag en reserve».
   Intern testing → ny versjon → last opp `E1.aab` → rull ut. Legg til den samme testerlista som de andre appene hennes har.
   Gi tjenestekontoen som laster opp de andre appene, tilgang til denne. Kopier lenken testerne bruker (`https://play.google.com/apps/internaltest/…`).
4. **Send første utgave** slik det står i punkt 5 under «Lag en reserve», om den ikke er lastet opp for hånd.
5. **Slipp ønsket løs:** `select elisabeth_ny_app_klar('e1', '<lenken>', '<navnet du skrev i Google Play>');`. Vakta starter byggejobben, som lager appen
   hun ba om. Når den er ute, får hun lenken i chatten der hun bestilte den. Send henne ingenting selv.

**Bytt navn** (bare når byggejobben ikke fikk det til): Google Play Console → appen → Butikkoppføring → appnavn → lagre og send inn. Så `select elisabeth_app_navn_byttet('e1', '<navnet>');`.
Navnet i selve appen bytter byggejobben. Pakkenavnet kan aldri byttes.

Angre før punkt 5: slett `e1-android/` og workflowen. Bestillingen blir liggende.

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
