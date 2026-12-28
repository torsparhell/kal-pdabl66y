# Kilder og handlinger for gruppa «kjente1»

Flisene: klokke, vaer, gjoremal, husarbeid, kalender, prikkalender, jobb, brev, sparemal, formue, budsjett.
Alle tåler at en kilde mangler. Da står det på flisa hva den viser og hva som må kobles til. Ingen tall diktes opp.

## Kilder i avtalen (data.ts), med det flisene trenger av dem
| Kilde | Krav |
|---|---|
| `vakter` | Sortert er ikke nødvendig. Ta med sju dager tilbake (til «dag 3 av 5») og så langt fram som finnes. `oppgaver[].tekst` = tittel, `sted` = strekning, `tid` = start. Fra JobbDeling (iCloud-nøkkelringen), ellers jobbkalenderen. `slag` må regnes ut fra starttiden. |
| `kalender` | Fra en uke tilbake til minst fem uker fram, bare Tors egne kalendere. `kalender` må inneholde «jobb» for jobbkalenderen. Heldags: `slutt` er midnatt etter siste dag. VeggKalender. |
| `gjoremal` | I Gjørelistas egen rekkefølge (fontenen først når den er forfalt). Ta med det som er gjort i dag (`gjort`, `av`). `husarbeid: true` for Tody og hjemmeoppgaver. |
| `vaer` | Hjemme først. `symbol` er METs koder (`lightrain`, `partlycloudy_night`). Minst 48 timer og sju dager. `dager[].dato` = yyyy-MM-dd. |
| `post` | Uleste i innboksen. Valgfrie felt i tillegg: `vedlegg: boolean`, `venterSvar: boolean` (til «To ting trenger deg»). |
| `penger` | `slag: 'sparemal'`: `naa` = saldo, `mal` = målet. Valgfritt `dato` (yyyy-MM-dd) eller `perManed`. `slag: 'budsjett'`: `naa` = det som er igjen, `mal` = det som er satt av (tilgjengelig − aktivitet). |
| `skjerm` | `naer` og `besok` styrer om post og penger vises. Mangler kilden, regnes veggen som låst. |

## Nye kilder
| Kilde | Form | Hvor den trolig hentes |
|---|---|---|
| `poeng` | `{ idag, gjort, maal?, nadd?, hjemmePoeng?, hjemmeGjort?, hjemmeMaal?, personer?: { navn, idag, uka, siste? }[], lagmaal?, premie? }` | Gjørelistas Store: todayStats(), malStatus(), hjemmeStatus(). Uten den regnes poengene av `gjoremal`, og ringen med dagens mål vises ikke. Personer, felles mål og premie finnes ikke i dag. |
| `kjeder` | `{ id, navn, symbol, venter?, steg: { id, navn, symbol, gjort? }[] }[]` | Chains i Store.swift (oppvask, klær, søppel, fontene) |
| `dagsverk` | `{ [yyyy-MM-dd]: html }` | JobbDeling.skjermer. Uten den tegnes dagsverket av `vakter[].oppgaver`. |
| `kalendere` | `{ id, navn, farge?, felles? }[]` | VeggKalender.lager.calendars. `felles` må merkes et sted; uten det er «Bare felles avtaler» tom. |
| `nedbor90` | `{ tid, mm }[]`, hvert femte minutt i 90 minutter | MET Nowcast 2.0. Uten den vises de neste tolv timene. |
| `formuehistorikk` | `{ maned: 'yyyy-MM-01', sum }[]`, 24 måneder | budsjett-funksjonen «historikk» |
| `postantall` | `{ antall }` | VeggBrev.antall. Kan sendes når veggen er låst. |
| `pengeframdrift` | som `penger`, men `naa: 0`, uten `mal`, og med `andel` (0–1) | Kan sendes når veggen er låst. Aldri beløp. |
| `formueretning` | som `formuehistorikk`, men `sum` skalert til 0–1 | Kan sendes når veggen er låst. |

Bare til valgene bak blyanten (`{ id, navn }[]`): `vaersteder` (id = `sted`), `prosjekter`, `rom`, `avsendere` (id = navnet), `postkontoer` (id = `konto`), `sparemaal`, `budsjettposter`.

## Handlinger
| Handling | Data | Angre |
|---|---|---|
| `gjoremal.kryss` | `{ id }` | ja |
| `gjoremal.steg` | `{ id }` (steget i en kjede) | ja |
| `gjoremal.ny` | `{ tekst }` | ja |
| `kalender.aapne` | `{ id }`: hendelseskortet fra Almanakk | – |
| `post.aapne` | `{ id }`: e-posten i Brev | – |
| `skjerm.laasOpp` | Touch ID, som `Naerhet.medFinger()` | – |
| `kilde.hent` | `{ navn }`: «Prøv igjen» | – |

## Når veggen er låst (`valg.naarLaast`)
Gjelder brev, sparemal, formue og budsjett. Uten valg: `skjul` (grå streker, som i dag). `litt`: antall uleste, eller framdrift uten beløp. `alltid`: alt.
Broen må da sende `post`, `penger` og `formuehistorikk` også når veggen er låst, men bare når flisa står på `alltid`. Status `laast` gir det skjulte utseendet, eller «litt» når kildene over finnes.

## Fra veggen til flisa
- `husarbeidPaaVeggen: true` til `gjoremal` når Husarbeid-flisa er på veggen. Da vises ikke husarbeidet i Gjøreliste.
- Valgene fra Swift gjelder fortsatt: `skjulte`, `bareHus`, `antall`, `sluttid`, `stil`, `visning`, `maneder`, `poster`, `utseende`.
- `navn`, `farge` og `skrift` leses av ramma på alle flisene her.

## Pakker
Ingen nye trengs. Skia eller reanimated ville gitt jevnere snø og regn i «Levende himmel».
