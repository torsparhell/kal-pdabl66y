# Kilder og handlinger til flisene i «kjente2»

Alt under er navn brukt med `useKilde('navn')` og `utfor('navn.handling', data)`. Kildene som står i `data.ts`, er ikke gjentatt, bare feltene som er lagt til. Mangler en kilde, sier flisa hva den skal vise. Handlinger svarer med `angre` når de kan; ellers angrer flisa selv ved å sende den gamle verdien.

## Valgene er lagringen
`valg`/`settValg` på `nedtelling`, `liste`, `notat`, `timer` og `gjestenett` er det samme innholdet som i dag ligger i `hjem.prove.rn.innhold.<id>` (feltene heter det samme: `navn`, `dato`, `rader`, `tekst`, `slutt`, `igjen`, `lengde`, `nett`, `passord`). Koble dem rett til `innhold`/`lagreInnhold`, så følger alt han har, med. Disse lagrer også innhold i `valg`, og må derfor ha en rad som er felles for skjermene:
- `timer.flere` (flere timere med navn), `liste.rader[].hvem`, `liste.nullstilt`
- `krittavle.streker` (høyst 500 streker, kan bli rundt 100 kB), `gjestebok.innlegg`, `gjestebok.besok`
- `sporsmaal.svar` (svaret fra begge, per dato), `toppliste.resultater`, `hvaskalvise.titler`
- `smarthus.scener` (egne stemninger), `smarthus.egneNavn`, `lysshow.lamperFor`/`spotify.lamperFor` (lampene slik de var før showet)

Fliser med de gamle feltene fra Swift (`kilde`, `album`, `sekunder`, `tilfeldig`, `poster`, `utseende`) leser dem med samme navn. **Obs:** «ett»-valg lagres som tekst, så `sekunder` blir `"60"` og ikke `60`. Flisene godtar begge. Skal Swift lese raden, må broen gjøre om til tall. `utseende` har nye verdier; Swift regner alt annet enn «tradisjonell» som livlig.

## Fliser som alt står på veggen
De ser ut som før til han velger noe annet. Feltet `fyll` er det samme som i kjente1: mangler det, er det «Som før». «Legg til» skriver `STARTVALG` (`{ fyll: 'mer' }`, eksportert fra `register-kjente2.ts`) på nye fliser. Et utseende som ikke fantes før, gir også full flis. Stor visning er alltid full.

Det Swift-flisene gjør i dag, som broen må ta med:
- `hus`: den samme lista som `MacData.lys` gir (lampene han har valgt, ellers alle som svarer), hentet på nytt hvert halve minutt. En lampe som ikke svarer, vises dempet.
- `musikk`: `melding` (det appen har å si, i stedet for artisten) og `venter` (Spill venter på Spotify). `spillelister`: `antall` låter.
- `bilder`: mangler tilgang til Bilder, send `feil` med teksten, ikke `laast`. Nye bilder fra telefonen hentes hvert femte minutt.

## Felter lagt til på kildene som finnes
| Kilde | Nytt felt | Hvor |
|---|---|---|
| `handleliste` | `av` (hvem som la til) | `laget_av` i `hjem_liste` |
| `huskeliste` | `gjentas?: string` («Hver uke») | finnes ikke i tabellen ennå, vises bare når det er der |
| `beskjeder` | `tegning?: {w,h,strokes:[{c,w,p}]}`, `festet?`, `hjerte?`, `lyd?` | `tegning` finnes i `hjem_beskjed`; `festet`, `hjerte` og talebeskjed trenger kolonner |
| `bilder` | `hvem?: string[]` («Monster», «Tor», «Elisabeth»), `hjerte?` | personer og dyr i Bilder på iPaden (Vision), regnes ut på enheten |
| `musikk` | `farger?: string[]` (2–4 hex, lyse) | fra omslaget, regnes ut i Swift (`CIAreaAverage`/k-means). Uten: omslaget ligger uskarpt bak |
| `hus` (`Enhet.kan`) | `styrke`, `farge`, `kelvin`, `rom`, `pause`, `finn`, `volum` | `supported_color_modes` og `supported_features` i Home Assistant |
| `hus` (`Enhet.attr`) | støvsuger `rom: string[]`; bil `battery_level` | bilens batteri er egen sensor i dag (`finnBil` i HjemData.swift) |

## Nye kilder
| Navn | Form | Trolig kilde |
|---|---|---|
| `handleliste.pleier` | `{tekst, ganger}[]` | `HandleLager.kjente` (`handle_varer`) |
| `bilder.<kilde>.<album>` | `Bilde[]` | samme som `bilder`, for fliser med eget album. `kilde`: `ipad`, `google`, `telefon`. Uten valg brukes bare `bilder` (favoritter) |
| `album`, `rom`, `lys`, `spillelister` | `{id, navn}[]` | til valgene bak blyanten |
| `lister` | `{rull: boolean}` | fra React Native selv, ikke broen: se `KOBLE-kjente2.md` |
| `profiler` | `{id, navn, ikon, bunn, tekst}[]` | finnes i `tilstand` |
| `hus.tidsplan` | `{id, navn, tid, dager, paa}[]` | tidsplaner i Home Assistant (`schedule`/`automation`). Delen skjules uten |
| `stovsugerkart` | adresse til et bilde | kartet fra støvsugeren (`camera`/`image` i Home Assistant) |
| `musikk.ko` | `(Laat & {id})[]` | Spotify `me/player/queue` |
| `musikk.hoyttalere` | `{id, navn, valgt, volum?}[]` | Spotify `me/player/devices`, eller høyttalerne i Home Assistant |
| `lyd` | `{niva: 0–1, band: number[] 0–1, slag?: boolean}` | mikrofonen, 10–20 ganger i sekundet, bare etter `lyd.mikrofon {paa:true}`. `laast`: ikke lov til mikrofonen. Broen må telle hvor mange fliser som har den på |
| `posisjon` | `{lat, lon}` | stedet i appen. Skal aldri i koden. Uten: Sør-Norge, og flisa sier det |
| `nordlys` | `{sjanse: 0–100, kp?, fra?, til?}` | NOAA OVATION eller Yr |
| `romstasjon` | `{start, slutt, fra?, til?, hoyde?}[]` | banedata fra CelesTrak, regnet ut på serveren |
| `dennedagen` | `Bilde[]` med dato | bilder med samme dag og måned (±3 dager) fra tidligere år. Uten: letes det i `bilder` |
| `seogse` | `{id, navn, slag?, minutter?, bilde?, fortsett?}[]` | ønskelista i Plex/Jellyfin og «fortsett å se». Egne titler virker uten |
| `lydbok` | `{id, tittel, forfatter?, omslag?, spiller, posisjon, lengde, kapitler?: {navn,start,lengde}[], hoyttalere?, hoyttaler?, sovetil?}` | lydbok-oppsettet i Home Assistant (`script.lydbok`) |
| `toppliste` | `{id, navn, spill, poeng, dato}[]` | resultater fra appen Spill. Bare `spill: "par"` vises nå |
| `gjestenett` | `{nett, passord?}` | innholdet i flisa Gjestenett, så Velkommen kan vise koden |
| `gjestebok.bilder` | `{id, adresse}[]` | selfier tatt i gjesteboka |

## Nye handlinger
| Handling | Data | Merk |
|---|---|---|
| `hent` | `{kilde}` | «Prøv igjen» |
| `lyd` | `{navn: ring, pling, ferdig}` | finnes i broen |
| `lyd.mikrofon` | `{paa}` | |
| `handleliste.kryss` / `.leggTil` / `.ny` | `{id}` / `{tekst}` / – | `.ny` åpner det samme arket «Ny vare» som i dag |
| `huskeliste.kryss` / `.ny` | `{id}` / – | `.ny` åpner `NyttAHuske` |
| `beskjed.hjerte` / `.fest` / `.sett` / `.fjern` / `.spill` / `.ny` | `{id, paa?}`; `.ny {bilde?}` | `.ny` åpner dagens side for ny beskjed. Ingenting sendes før han trykker der |
| `bilder.selfie` | `{kilde, album}` eller `{til: "gjestebok"}` | svarer med `id` |
| `bilder.velg` | `{kilde: "google"}` | åpner bildevelgeren til Google Foto |
| `bilder.hjerte`, `vegg.visBilde` | `{id, paa}`, `{id}` | |
| `hus.lys` | `{id, paa?, styrke? 0–100, farge? [r,g,b], kelvin?, overgang? s}` | |
| `hus.flereLys` | `{lys: [samme felter]}` | ett kall, også brukt til å sette tilbake |
| `hus.scene`, `hus.varme`, `hus.bil` | `{id}`, `{id, grader}`, `{id, paa}` | |
| `hus.stovsuger` | `{id, hva: start, hjem, pause, finn, rom, rom?}` | |
| `hus.musikk` | `{id, hva: spill, neste, forrige, volum, volum? 0–1}` | |
| `hus.tidsplan` | `{id, paa}` | |
| `musikk.spill` / `.pause` / `.neste` / `.forrige` / `.spilleliste` / `.hoppTil` / `.hoyttaler` / `.volum` / `.onske` / `.loggInn` / `.loggUt` | `{id}`, `{id, volum}`, `{tekst}` | `.onske` søker og legger i køen |
| `tv.spill` | `{id, navn}` | Plex eller TV-en i Home Assistant |
| `lydbok.spill` / `.pause` / `.spol` / `.sovetimer` | `{id, hoyttaler?}`, `{id, til}`, `{id, minutter}` eller `{id, kapittel: true}` | |
| `varsel.sett` | `{id, tid, tekst}` | lokalt varsel |
| `skjerm.profil`, `skjerm.aapneProfil` | `{id}` | finnes som `profil` og `aapneProfil` |

Dører, låser og porter brukes ikke av noen av flisene.

## Lysshow som festmodus
`Lysshow` i `lysshow-del.tsx` tar bare mål og valg, og kan stå alene over hele veggen: `<Lysshow b h stil farger vilt mikrofon spiller omslag />`. Den vet ikke noe om sluttid; det eier modusen. Når den tas bort, settes lampene tilbake til slik de var. Stopper appen midt i, brukes det som står i `lamperFor`, neste gang.

## Pakker som ville gjort det finere
Ingen flis trenger dem.
- **react-native-reanimated:** mikrofontallene kan gå rett til bildet uten en runde gjennom React. I dag starter hvert tall 25 små animasjoner. Reanimated gir jevnere bevegelse på eldre iPader og tåler 60 tall i sekundet.
- **@shopify/react-native-skia:** lysshowet tegnet som ett bilde på grafikkbrikken: ekte uskarphet og glød, tusenvis av gnister, nordlys som flyter, og farger som blandes som lys. Også jevnere krittstrek på tavla, og farger hentet ut av omslaget uten Swift.
- **expo-audio:** opptak og avspilling av talebeskjeder.
