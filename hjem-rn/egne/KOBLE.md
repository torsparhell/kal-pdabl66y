# Det som må kobles til (egne fliser, draging og festet e-post)
Flisene står i `fliser/register-egne.ts` (`FLISER_EGNE`). Kilder og handlinger: `fliser/KILDER-egne.md`. Skjemaet: `SKJEMA.md`.

## App.tsx (menyagenten)
1. **`DraLag` fra `dra/dra`** rundt alt som tegnes i `Vegg`, alltid, også når draging er av (den viser boblen etter «Fest på veggen»).
   - `fliser`: `alle.map((f) => ({ id: f.id, type: f.type, ramme: ramme(f) }))`, `tomme`: `tomme(alle).map((p) => ({ plass: p, ramme: ramme({ id: '', type: '', ...p }) }))`.
   - `sperret`: sant når Rediger er på, en flis er maksimert eller et ark er åpent.
2. **`draAktiv()`**: gå ut først i både `hold()` og `trykket()` når den er sann. Ellers starter Rediger etter 0,6 sekunder midt i et drag. Er draging av, er den alltid usann.
3. **`kobleVegg` fra `dra/vegg`**, én gang: `leggTil(type, valg, plass?)` (bruk `iPlassen`/`medNy`, gi `id` og `angre` tilbake), `settValg(id, endring)` (med `angre`), `taBort(id)` og `boble(tekst, angre?)`. En stor tom plass: legg flisa i standardstørrelsen øverst til venstre i den. Uten kobling vises ikke «Fest på veggen» og «Ta bort».
4. **Bryterne:** kall `draValgFraRad(rader['hjem.prove.rn.valg.dra'])` når radene kommer og endres, og `kobleDraLagring((v) => lagre('valg.dra', v))` (`lagre` i `bro.ts` må eksporteres). Mangler raden, er alt av.
5. **Rulling:** en `ScrollView` med rader som kan dras, skal ha `scrollEnabled={!useDrar()}`.

## Innstillinger
`<DraInnstillinger />` fra `dra/innstillinger` har alle tre bryterne. Hører til på innstillingssiden for veggen, ikke bak blyanten.

## Flisene som kan gi noe
Pakk raden i `<Drabar ting={…} stil={…}>`. Er draging av, gir den bare innholdet videre, uten lyttere.
| Flis | Ting | Tas imot av |
|---|---|---|
| `brev` | `fraPost(p)` | `gjoremal`, tom plass |
| `kalender`, `prikkalender` | `fraHendelse(h)` | `gjoremal` (med frist), `nedtelling` |
| `bilder` | `fraBilde(b)` | `nedtelling` (bakgrunn, `valg.bilde`) |
| `middag` | `fraVare(v)` | `handle` |
| spillelista | `fraLaat(l)` | `spotify` |

Nye mottak: `taImot(flistype, slag, { tekst, ikon, gjor })` i `dra/ting`. Ingen flis tar imot `gjoremal` ennå.
**Store visninger:** `<TingKnapper ting={fraPost(p)} />` fra `dra/fest` gir «Lag gjøremål» og «Fest på veggen» i den store Brev-flisa. De virker uansett bryterne.

## «Legg til»
- Ett trykk på «Lag din egen» legger inn flisa; den spør selv når han åpner den.
- De ferdige kan også stå rett i lista: `MALER` fra `egne/maler`, lagt til som `type: 'egen'` med `valg: { beskrivelse: mal }`.

## Broen (byggeagenten)
- **`kobleKI` fra `egne/ki`**: `spor` sender `{ onske, naa? }` til Edge-funksjonen `hjem-flis` med innloggingen til appen, og gir hele JSON-svaret, også `{ feil }` når statusen ikke er 200. `RNBro` slipper i dag bare gjennom funksjonen `hjem`, så dette trenger en ny melding i Swift. `logg` går til `app_feil`. `lytt` (tale til tekst) er valgfri; uten den brukes mikrofonen på tastaturet. Uten `kobleKI` vises bare de ferdige flisene.
- **`skjerm`** må være koblet til: `naer` skal være `aapen` i tilstanden (post og penger er synlige), ikke hvilket oppsett som vises. Mangler kilden, regnes veggen som låst.
- **`naarLaast: 'alltid'`** på en festet e-post: Swift må gi ut innholdet også når veggen er låst, men bare for akkurat den e-posten, og bare når raden til flisa sier `alltid`. Sjekk raden i Swift, ikke stol på det koden ber om. Alt annet av post svarer `laast`.
- **Fletting:** `valg.logg` er en liste med `id`, og `valg.kryss` og `valg.for` er objekter. De må slås sammen punkt for punkt som innholdet i de andre flisene (`RNBro.flett`), ellers forsvinner trykk når to skjermer brukes samtidig.

## Edge-funksjonen `hjem-flis` (ikke lagt ut)
1. Ny linje i `supabase/edge-kart.json`: `{ "slug": "hjem-flis", "mappe": "supabase/functions/hjem-flis", "verify_jwt": true, "delt": ["hjem-rn/egne/skjema"] }`.
2. `edge-utlegg.yml` starter bare av `supabase/functions/**`. Legg til `hjem-rn/egne/skjema/**` under `paths`, ellers får funksjonen gammelt skjema når bare skjemaet endres.
3. Dagstak, kjøres før utlegging: `insert into public.ki_grense (funksjon, maks_time, maks_dogn, notat) values ('hjem-flis', 20, 40, 'Hjemme: forslag til egne fliser') on conflict (funksjon) do nothing;`. Uten raden gjelder fellesgrensa (60 i timen, 300 i døgnet).

## Prøver
`hjem-rn/egne/prove/kjor.sh` (trenger `npm ci` i `hjem-rn`). Endres malene eller regningen: `SKRIV=1` lager `eksempler.json` på nytt.
