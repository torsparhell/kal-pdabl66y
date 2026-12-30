# Smartflisa: slik kobles den inn

## I React Native
1. `fliser/register.ts`: `import * as smart from './register-smart';` og `smart` i lista. Vil dere ha «Smart» klart som utseende: `REGISTER.map(medSmart)` fra `smart/utseende`. Det vises ikke før bryteren er på.
2. `meny/Endre.tsx`, i `Innhold` rett etter utseendene: `{f.type === 'smart' ? <SmartValg f={f} /> : null}` (`smart/SmartValg`).
3. `meny/Innstillinger.tsx`: en rad «Claude på veggen» som åpner `<KISide />` (`smart/KISide`).
4. Broen må være koblet til `meny/lager.ts` med `kobleLager` (se menyens kobling). Uten den blir alt husket bare til appen lukkes.

**Ny flis med kort:** `meldInn({ flis, navn, farge, ikon, kilder, kort: (data, situasjon) => Kort[] })` fra `smart/kort`. Har flisa kort med `passer` og `Kort`, som `fliser/loft-kort.tsx`, bruk `fraPasser`. Kortene sendes aldri til Claude uten feltet `send`. Post og penger skal ha `naer: true` og aldri `send`.

**Helse går aldri til noen modell.** `erHelse` i `smart/regi/regi.ts` stopper det på flisa, kilden og kort-id-en, både på iPaden og på serveren. Kall kildene noe med `helse` foran (`helse.vekt`, `helse.skritt`), så virker det også for nye fliser. Helse er av i Smartflisa til Tor slår det på bak blyanten, og da velger bare reglene. Ha aldri målte tall i kort-id-en: den lagres i `smart.laert`.

## Dette må broen ha, én gang for alle
| Hva | Hvordan |
|---|---|
| Kall til serveren | Én handling og én kilde som slår opp navnet i en liste i databasen og kaller det som står der, med Tors innlogging. Lista har navn, slag (`rpc` eller `edge`) og målet. Da trenger nye kall aldri nytt bygg. Svaret er hele JSON-en, også `{ feil }` når statusen ikke er 200. Bare det som står i lista kan kalles. |
| → kilden `ki.status` | `rpc` `hjem_ki_status`, uten felt. Hentes når siden åpnes, og etter `ki.tenk` |
| → handlingen `ki.tenk` | `edge` `hjem-regi` med `{}`. Lagringer som venter, må være sendt først. `ok` er sann ved 200, ellers `{ ok: false, feil }`. Tåler 100 sekunder |
| → `hjem-flis` | `edge` med `{ onske, naa? }`, se `egne/KOBLE.md` |
| Lagring | Radene `hjem.prove.rn.*` lest og skrevet av alle veggene: `ki`, `smart.laert`, `smart.kort`, `smart.regi`, `smart.brytere`. De må komme inn av seg selv når en annen skjerm eller serveren skriver dem |
| Bare denne skjermen | `husk` (finnes), nøkkelen `smart.<flis-id>` |
| Berøring | Kilden `skjerm` med `sistRort` (ms), oppdatert også når han trykker i en flis Swift tegner. Uten den ser Smartflisa bare trykk på seg selv |
| Kilder | `vakter`, `gjoremal`, `vaer`, `kalender`, `loft` (ferdig regnet med `regnLoft`), `musikk`, `handleliste`, `huskeliste`, `beskjeder`. Mangler én, er bare de kortene borte |

Klokkeslettene går i databasen (`minutt_tikk` → `hjem_regi_tikk`). Appen skal ikke ha noen egen timer. Reglene i `smart/regler.ts` er de samme som i Swift (`SmartRegler.swift`): endres den ene, må den andre endres.

## Utlegging, i denne rekkefølgen
1. `supabase/migrasjoner/2026-12-28-hjem-ki.sql`. Prøves lokalt med `bash supabase/tester/hjem-ki/kjor.sh`. Denne erstatter `ki_grense`-linja i `egne/KOBLE.md`.
2. `supabase/edge-kart.json`:
   - `{ "slug": "hjem-regi", "mappe": "supabase/functions/hjem-regi", "verify_jwt": false, "delt": ["supabase/functions/_hjemki", "hjem-rn/smart/regi"] }`
   - `{ "slug": "hjem-flis", "mappe": "supabase/functions/hjem-flis", "verify_jwt": true, "delt": ["supabase/functions/_hjemki", "hjem-rn/egne/skjema"] }`
3. `.github/workflows/edge-utlegg.yml`, under `paths`: `hjem-rn/smart/regi/**` og `hjem-rn/egne/skjema/**`.

## Brytere i databasen
- Raden `smart.brytere`: `{ "utseende": true }` viser «Smart» på de enkelte flisene. `{ "vegg": true }` viser «Foreslå oppsett for veggen». Begge er av.
- Ny modell: en rad i `hjem_ki_modell` og prisen i `ki_pris` (med `dato`). Tas en modell ut (`paa = false`), brukes Haiku.

## Ytelse
Bare en synlig Smartflis gjør noe: ett blikk i minuttet, og bare kildene til flisene som er med. Står den ikke på veggen, koster den ingenting.

## Levende tegninger (`smart/motiver/`, 29.12.2026)
- `scener.tsx`: tegningene, 320 × 96, bygget av bitene i `tegn.tsx`. `velg.ts`: vanlige ord → tegning, og lista over alvorlige ord som aldri får en. `Motiv.tsx`: bevegelsen. Alt skal se ferdig ut når det står stille.
- Navn, steder og andre private ord ligger bare i databasen, raden `hjem.prove.rn.smart.motivord` (`{ "v": { "ord": "motiv" } }`; tomt motiv = ingen tegning). Aldri i repoet, commit-meldinger eller prøver.
- Nytt motiv: tegn det, legg til ord, se på det med `motiver/prove/ark.sh`, prøv ordene med `motiver/prove/ord.sh`, kjør `smart/prove/kjor.sh`, og send med `send-rn.py`. En planlagt oppgave ser etter nye avtaler natt til mandag.

## Reglene som velger (29.12.2026)
- `svak: true`: kortet vises bare når det er høyst ett annet. `gjelder: [id]`: to kort om det samme står aldri samtidig. `lenke` på `vis` og på hver rad: et trykk åpner det. `vis.maal`: det grønne dagsmålkortet (`Dagsmaal.tsx`), med tallene fra kilden `poeng`.
- Vakt: under 48 timer. Fri lenger: `kalender:fri`, og «Ingen vakt før» når det er frikjøp i dagene. Søndag kveld: uka som kommer. Etter kl. 22: det første i morgen. Gjøremål dempes midt i en avtale, 45 minutter før noe, og når dagsmålet er nådd. Husarbeid etter kl. 22 er bare det som er raskt og stille. Været ved avtalen vises bare ved nedbør eller kulde.
- Kalenderen: `kalender_logg` får en ny rad når Almanakk, Brev eller Claude endrer noe. Triggeren `kalender_logg_signal` skriver tidspunktet i raden `hjem.prove.rn.kalender.endret`, som kommer i sanntid, og `koble.ts` henter kalenderen på nytt, og igjen etter fem sekunder. Endringer gjort utenfor Tors apper kommer fortsatt innen to minutter.
