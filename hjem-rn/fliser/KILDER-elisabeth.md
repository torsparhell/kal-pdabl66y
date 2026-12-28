# Kilder og handlinger: Gjøry og Elisabeths egne fliser

Registeret er `register-elisabeth.ts`: `gjoryFlistyper` (begge) og `privateFlistyper` (bare Elisabeth). Alt ligger bare i «Legg til». Ingenting legges på veggen av seg selv, og ingenting varsler om Gjøry eller lenker til appen: hun skal oppdage den selv.

Datoer er `ÅÅÅÅ-MM-DD` i iPadens tidssone. Alle handlinger svarer med `Kvittering`, og kilden er oppdatert **før** svaret kommer. `feil` er bare en kode, aldri innhold.

# Del 1: Gjøry

## Kilden `gjory`
Radene slik de ligger i databasen, med samme navn på feltene (typene står i `gjory-regning.ts`). Veggen er logget inn som Tor, som er medlem.

`{ personer, rom, oppgaver, historikk, oppsett }` = `gjory_personer`, `gjory_rom`, `gjory_oppgaver`, `gjory_historikk`, raden i `gjory_oppsett`.
- Historikken: hent alt, 1000 rader om gangen. Må den kortes ned: siste 13 måneder **og** de sju siste per oppgave, ellers blir fristene feil.
- Ved feil: `status: 'feil'` og behold `data`. Da blir forrige innhold stående.
- `gjory.rom` og `gjory.oppgaver`: `{ id, navn }[]` til valgene bak blyanten. Flisene virker uten.

Fristen, måleren og turen regnes i `gjory-regning.ts`, som er skrevet av etter `Modell.kt` og `Handling.kt` i `e1-android`. Endres reglene i appen, må de endres der også.

## Slik lagrer appen en avkryssing i dag
1. **Historikk:** `POST gjory_historikk?on_conflict=id` med `{ id (uuid), oppgave_id, person, tid, innsats }`. `innsats` kopieres fra oppgaven.
2. **Oppgaven:** er dette nyeste gang, settes `forfall`, `forfall_satt` og `pause_siden` til null, og `tur` til neste i rekka når den går på omgang. `PATCH gjory_oppgaver?id=eq.…` med bare feltene som er endret; er ingen endret, sendes ingenting.
3. **Angre:** `DELETE gjory_historikk?id=eq.…`, og de fire feltene tilbake.
4. **Ta bort fra historikken:** slett raden. Var det siste gang og oppgaven går på omgang, er turen tilbake hos den som ble krysset av.

Flisa regner dette ut og sender ferdige rader, så broen bare lagrer:

| Handling | Data | Broen gjør |
|---|---|---|
| `gjory.gjort` | `{ gjort: {id, oppgave_id, person, tid, innsats}, oppgave: id, endre: {…} }` | punkt 1, så `PATCH` med `endre` når den ikke er tom |
| `gjory.taBort` | `{ gjort, oppgave, endre }` | `DELETE` på `gjort.id`, så `PATCH` med `endre` |
| `gjory.endre` | `{ oppgave, endre: { tur } }` | `PATCH` («Bytt tur») |
| `gjory.hent` | `{}` | hent på nytt («Prøv igjen») |

- Slipp bare gjennom `forfall`, `forfall_satt`, `pause_siden` og `tur` i `endre`, og bare disse to tabellene.
- Legg endringene i kø uten nett, i rekkefølge, som `Lager.kt`. Alle kan sendes to ganger uten å bli dobbelt.
- `person` er profilen på veggen (`skjerm.profil` mot `gjory_personer.navn`). Trykk på navnelappen bytter. Bruk aldri `gjory_medlemmer` til dette: den sier alltid Tor.
- **Aldri** skriv til `tasks` eller Tody herfra. Avkryssing i Gjøry havner bare i Gjøry.
- Tody speiles én vei **til** Gjøry fra PC-en (`gjory_speil`). Gjør noen det samme i Tody og på flisa, kan det stå to ganger i historikken. Ikke undersøkt nærmere.

# Del 2: Elisabeths egne fliser

## Regler broen må følge
Dataene er låst til hennes innlogging med RLS. Aldri omgå det, aldri service role, aldri en egen visning eller funksjon som gir Tor lesetilgang.

1. **Egen innlogging.** Swift har en egen økt for henne i nøkkelringen på akkurat den iPaden (`kSecAttrAccessibleWhenUnlockedThisDeviceOnly`, ikke iCloud), atskilt fra Tors. Hun skriver passordet selv i en Swift-side; det går aldri gjennom RN.
2. **Profilen alene er ikke bevis.** Alle kan trykke på «Elisabeth» øverst. Innholdet slippes bare når `profil` er Elisabeth, veggen er åpen **for henne** og Besøk er av. Fingeren på iPaden kan være Tors, så `fingerTil` i `Naerhet.swift` er ikke nok. Forslag: telefonen hennes i nærheten, eller en egen kode bare hun kan.
3. **Lukk helt.** Når noe av dette slutter å gjelde: sett alle `elisabeth.*` til `{ status: 'laast' }` uten `data` med en gang. `data.ts` holder ellers på det siste. Lås også etter noen minutter uten trykk.
4. **Aldri lagret hos Tor.** Ikke i `hjem_innstillinger`, `hjem.prove.rn.*`, `husk`, UserDefaults, widgeter eller filer. Bare i minnet. Uten nett lagres ikke endringer på iPaden: svar `ok: false`, så viser flisa «Prøv igjen».
5. **Aldri logget.** Ikke navn, tall eller innhold i `app_feil`, konsollen, krasj- og feilrapporter eller skjermbilder. Ta ikke skjermbilde av veggen mens flisene er åpne, og dekk dem til når appen går i bakgrunnen.
6. **Bare det som er på veggen.** Hent bare kilder `settOnsker` ber om.

Flisene lukker seg også selv: er `skjerm` ukjent, `naer` falsk, Besøk på eller profilen en annen, tegnes bare en tegning med «Elisabeth sin flis».

`naarLaast: 'skjul'` og `bareProfil: 'Elisabeth'` står på hver type (`PrivatFlis` i `e-felles.tsx`). De finnes ikke i `typer.ts`, så veggen og menyen må lese dem: vis typene i «Legg til» bare i hennes profil, og ta dem ikke med når oppsettet kopieres til Tor.

## Tilstander
| Status | Flisa viser |
|---|---|
| `mangler` | «Elisabeth logger inn» → `elisabeth.loggInn` |
| `laast` | tegningen og «Lås opp» → `elisabeth.laasOpp` |
| `henter`, `feil` | «Henter …», eller «Prøv igjen» → `elisabeth.hent { kilde }`. Finnes `data`, blir den stående |
| `klar` | innholdet |

## Deling: «Vis også når Tor er her»
Knapp i den store flisa, av som standard. `elisabeth.del { flis, kilde, paa }` lagres **på hennes konto eller i hennes nøkkelring**, og godtas bare når hennes profil er åpen. Den må ikke ligge i valgene til flisa, for dem kan Tor endre.
- `elisabeth.deling`: `{ [flis-id]: boolean }`. Mangler kilden, vises ikke knappen.
- `elisabeth.delt.<flis-id>`: samme form som kilden, bare for fliser hun har delt. Da kan flisa ses, men ikke trykkes på. Aldri ved Besøk.

## Kildene
Regnes ut i Swift fra kontoen hennes. Typene står øverst i hver flisfil. «i dag» følger klokka på iPaden.

| Kilde | Form | Hentes fra (kode, ikke innhold) |
|---|---|---|
| `elisabeth.vaner` | `VanerData` i `e-vaner.tsx` | `vaner_data.data`. `dagensVaner`, `andel`, `rekke`, `dagPoeng` og `langPoeng` i `Modell.kt` |
| `elisabeth.vann` | `VannData` i `e-vann.tsx` | `vannMl` i 75 Hard og vannvanen i Vaner, det største av dem, som `VanerVann.kt`. Målet: 75 Hard, ellers målet i vanen |
| `elisabeth.hard75` | `Hard75Data` i `e-hard75.tsx` | `trening_data` med `app = 'hard75'`. `status()` per dag, `dagNr`, `ferdig` |
| `elisabeth.loft` | `LoftData` i `e-loft.tsx` | `trening_data` med `app = 'loft'`. `okterDenneUka`, `ukerekke`, `tonnPerUke`, `nyeRekorder`, `grafPunkter`, `merker`, `nivaa`, `elefantTekst`. Høyst 12 økter |
| `elisabeth.mat` | `MatData` i `e-mat.tsx` | `trening_data` med `app = 'mat'`. `paDag`, `ofte`, og `vises()` for næringen: **aldri kalorier når `visKalorier` er av**, og aldri et mål hun ikke har satt |
| `elisabeth.dagen` | `{ vaner?, vann?, hard75?, loft?, mat? }` | de fem over. Utelat apper hun ikke bruker |
| `elisabeth.tema` | `{ tema, pynt? }` | `trening_data` med `app = 'felles'` når `paa` er sann. Uten den: Creepy-cute |

## Handlingene
Les alltid raden på nytt rett før lagring, endre bare det ene feltet, behold ukjente felt, og lagre bare hvis `oppdatert` er uendret (`PATCH …&oppdatert=eq.…`). Ellers les og prøv igjen, som `Sky.kt`. Telefonen hennes fletter etter tidsstemplene, så de må settes.

| Handling | Data | Lagres slik |
|---|---|---|
| `elisabeth.vaner.sett` | `{ id, dato, verdi }` | `logg[id][dato]` (0 = fjern nøkkelen) og `tider['l:<id>:<dato>']`. Poengene følger `PoengRegler.etterVane` med `tider['q:…']`. Er vanen vannvanen, gjelder også neste linje |
| `elisabeth.vann.endre` | `{ dato, endring }` i ml | `dager[dato].vannMl` i 75 Hard med `tider['d:<dato>']`, og vannvanen i Vaner etter `VanerVann.nyMengde`. Aldri under 0 |
| `elisabeth.hard75.sett` | `{ dato, kosthold }`, `{ ingenAlkohol }`, `{ sider }` eller `{ okt, gjort }` | feltet i `dager[dato]`, med `tider['d:<dato>']`. Bildet kan ikke krysses av her: det tas og ligger på telefonen |
| `elisabeth.mat.igjen` | `{ maaltid }` | nytt måltid med samme innhold, ny id, tid nå og nytt `endret`, som `Handling.igjen`. **Må gi egen `angre`** (merk som `slettet`, uten innhold) |
| `elisabeth.loggInn`, `elisabeth.laasOpp`, `elisabeth.hent`, `elisabeth.del` | se over | |

## `elisabeth.symptomer`: ingen flis ennå
Tor 28.12.2026: trenger ikke flis nå. Beskrevet så en flis kan lages over nett senere. Broen trenger ikke lage den før det er bestilt. Den er heller ikke med i «Dagen min».
- **Samme personvern som over.** I tillegg: ingen deling, og en liten flis viser aldri navn eller innhold.
- **Lese:** `trening_data` med `app = 'symptomer'`. Form: `{ dato, symptomer: { id, navn, type: 'FAST'/'EPISODE', vanlig }[], pagaar: { id, symptomId, start, styrke }[], logget: { id, symptomId, start, styrke, slutt? }[], braDag }`. Ta ikke med notater, sted, medisiner eller syklus.
- **Logge:** `elisabeth.symptomer.logg { symptomId, styrke }` (1–10), `.over { id }` og `.braDag { dato, bra }`, som `Handling.kt` i appen. Hver ting får nytt `endret`; en ny logging fjerner merket for bra dag. Alle må ha `angre`.

# Pakker
Ingen nye. Tegningene er egne, laget med `react-native-svg`.
