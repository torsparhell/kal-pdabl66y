# Nye apper til Elisabeth

Hun bestiller fra chatten i en av appene sine, og velger navnet selv, også det i Google Play. Koden ligger i dette repoet, som de andre appene hennes.
Bestillingen er **av** til bryteren skrus på (nederst).

**Ikonet velger hun i chatten (Tor 23.12.2026).** Sammen med spørsmålet om navn får hun alltid nøyaktig tre tegnede forslag, i farger og ensfarget. Hun trykker på ett eller
skriver tallet, og kan be om tre nye, få ett justert, eller si «velg du». Tema, farger og skjermer blir hun aldri spurt om.
- Claude leverer enkel SVG (`_felles/ikonvalg.ts`), som leses strengt og gjøres om til former, farger og tall (`_felles/ikon.ts`). Bare det lagres og vises.
- Forslagene ligger i `elisabeth_ikoner`, som bare hun kan lese. Det valgte ikonet følger bestillingen, og `ikon.py` lager Android-filene av det. `kontroll.py` stopper et annet ikon.
- Bytter hun ikon mens appen bygges, eller etter at hun har fått den, blir byttet et eget ønske som neste kjøring tar.
- Feiler tegningen to ganger, kan hun bestille likevel. Da tegner byggejobben ikonet.
- Hver runde med tre forslag er ett Claude-kall, høyst tre. Kvoten er `ki_grense` «elisabeth-ikon».

## Når en app er bestilt (Claude i Tors Chrome)
Tor har fått varselet «En ny app til Elisabeth må opprettes» eller «Navnet på en av Elisabeths apper skal byttes». Han trenger bare å godta det Google Play krever.
**Spør ham ikke om hva appen er, og fortell det ikke.** Les aldri `elisabeth_onsker` eller chattene hennes: du trenger bare nøkkelen og navnet.

1. **Hvilken:** `select * from elisabeth_nye_apper_venter();` gir nøkkelen (`e1`), pakkenavnet, navnet hun valgte, og om appen skal opprettes eller bytte navn.
2. **Skallet:** `python3 trening/ny-app/lag.py e1`. Push det på grenen `e1-test/start`, og vent til testene er grønne. Flett så til `main` (uten `[skip ci]`).
   Da bygges `E1.aab` (release `e1-android`). Det lastes ikke opp av seg selv ennå.
3. **Google Play Console** (kontoen TorSparhell): Opprett app → navnet hun valgte, norsk, app, gratis. Erklæringene og vilkårene godtar Tor selv.
   Intern testing → ny versjon → last opp `E1.aab` → rull ut. Legg til den samme testerlista som de andre appene hennes har.
   Gi tjenestekontoen som laster opp de andre appene, tilgang til denne. Kopier lenken testerne bruker (`https://play.google.com/apps/internaltest/…`).
4. **Automatisk opplasting på:** repo-variabelen `PLAY_E1` = `ja` (Settings → Secrets and variables → Actions → Variables). Uten den stopper leveringen.
5. **Slipp ønsket løs:** `select elisabeth_ny_app_klar('e1', '<lenken>', '<navnet du skrev i Google Play>');`. Vakta starter byggejobben, som lager appen
   hun ba om. Når den er ute, får hun lenken i chatten der hun bestilte den. Send henne ingenting selv.

**Bytt navn:** Google Play Console → appen → Butikkoppføring → appnavn → lagre og send inn. Så `select elisabeth_app_navn_byttet('e1', '<navnet>');`.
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
Lenken til den ferdige appen kommer i chatten hun bestilte fra, så den appen må kunne åpne lenker. Koden ligger klar og følger med neste gang appen bygges
(Vaner: grenen `vaner-feilretting`). Når en app er ute med den, føres versjonen inn. Til da tilbys ikke nye apper i akkurat den appen.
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
