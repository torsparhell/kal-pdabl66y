# Kilder og handlinger for gruppa «egne»
Navnene følger de andre gruppene der de finnes. Har en annen gruppe valgt et annet navn på det samme, pek begge til samme kode.

## Kilder
| Navn | Form | Hvor |
|---|---|---|
| `epost:<konto>:<id>` | `Post & { tekst?: string }`, eller `klar` uten data når e-posten er slettet | Gmail `messages/<id>?format=full` for kontoen, som `VeggBrev`. `tekst` er ren tekst uten HTML, og går aldri til databasen. Bare når veggen er åpen, eller når flisa har `naarLaast: 'alltid'` |
| `post` | som i `data.ts` | `VeggBrev`. `konto` skal være id-en til kontoen, ikke e-postadressen, for den lagres i flisa |
| `skjerm` | som i `data.ts` | `naer` = `aapen` i tilstanden |

En egen flis bruker ellers det han velger: `vakter`, `kalender`, `gjoremal`, `handleliste`, `huskeliste`, `vaer`, `beskjeder`, `hus`, `musikk`, `moter`, `penger`, `post` og `bilder`.
- `gjoremal` må også ha det som er gjort i dag (`gjort`), ellers blir «poeng i dag» 0.
- `hus`: `attr.batteri` eller `attr.battery_level` for batteri. Lys på er `tilstand: 'on'`.

## Handlinger
Alle som lager noe, gir `angre`.
| Navn | Data | Hva |
|---|---|---|
| `gjoremal.ny` | `{ tekst, frist?, epost?: { id, konto } }` | `gjoremal_ny(jsonb)`, aldri rett i `tasks`. E-posten kobles til gjøremålet |
| `handleliste.ny`, `huskeliste.ny` | `{ tekst }` | `leggPaaListe` i `RNBro` |
| `musikk.spillpause`, `musikk.neste` | `{}` | Spotify på skjermen, ellers høyttaleren |
| `musikk.spill` | `{ id }` | Bare fra draging |
| `app.aapne` | `{ app }` | `aapneApp` i `RNBro` |
| `brev.aapne` | `{ id, konto }` | `brev://epost?mid=<Message-ID>`, som i `VeggBrev` |
| `skjerm.laasOpp` | `{}` | `laasOpp` i `RNBro`: bare fingeren åpner |

Ingen nye pakker.
