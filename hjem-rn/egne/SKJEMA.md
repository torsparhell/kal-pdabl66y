# Egen flis: skjemaet, versjon 1
Fasiten er `skjema/skjema.ts` (kontroll, `KATALOG`, `SYMBOLER`, `FARGENAVN`, `WIDGET`). En flis er data, aldri kode. Leses av veggen (React Native), Edge-funksjonen `hjem-flis` og widgetene (Swift).

**Versjon:** `v` er 1. Leseren viser bare versjoner den kjenner; ellers «Oppdater appen for å se flisa». Nye klosser eller felter = ny versjon, for ukjente navn avvises med vilje.

**Lagring** (i valgene til flisa, typen `egen`):
| Felt | Innhold |
|---|---|
| `beskrivelse` | skjemaet under |
| `logg` | gangene til tellerne: `[{id, t: teller, n: antall, tid: ms, av?}]`, høyst 300, eldst først |
| `for` | summen av gangene som er for gamle til loggen: `{teller: tall}` |
| `kryss` | avkryssing: `{punkt: tidspunkt i ms}`, 0 = ikke krysset |
| `naarLaast` | `skjul`, `litt` (bare navn og symbol) eller `alltid`. Mangler det: `skjul` når en kilde i `KATALOG` har `naer`, ellers vises alt |

## Beskrivelsen
```
{ v: 1, navn, symbol, farge, tellere: [{id, navn}], liten: [kloss 1–4], stor: [kloss 1–8], regler: [0–5], vis: [0–3] }
```
`symbol` og `farge` er norske navn; oversett med `SYMBOLER` (SF-symbol) og `FARGENAVN` (hex).

| Kloss | Felter | I en widget |
|---|---|---|
| `tall` | `verdi`, `enhet?`, `under?` | Vises |
| `tekst` | `tekst?`, `verdi?`, `str?` (liten, vanlig, stor) | Vises: teksten, mellomrom, så verdien |
| `symbol` | `symbol` | Vises |
| `ring` | `verdi`, `mal`, `enhet?` | Vises |
| `framdrift` | `verdi`, `mal`, `enhet?` | Vises som stolpe |
| `liste` | `kilde`, `hvor?`, `under?` (felt), `maks?` | Vises: så mange hele rader som får plass, aldri «og N til» |
| `knapp` | `tekst`, `symbol?`, `handling` | De to første. `tell` skjer i widgeten, de andre åpner Hjemme |
| `avkryssing` | `punkter: [{id, tekst}]`, `nullstill` (aldri, dag, uke) | Framdrift: «2 av 3» |
| `graf` | `teller`, `per`, `antall?` eller `kilde`, `felt`, `hvor?`, `antall?` | Tall. Teller: antallet i perioden vi er i. Kilde: den første verdien |
| `historikk` | `teller` | Tekst: «Sist I går», eller «Ikke gjort ennå» |
| `bilde` | `hvilket` (dagens, siste) | Hoppes over |

Det første tallet (`tall`, `ring` eller `framdrift`) skal ha samme `verdi` og `enhet` i `liten` og `stor` (`ulikeTall`), så flisa viser det samme i alle størrelser.

**Widgeten bruker `liten`.** Liten widget: den første klossen som ikke er en knapp, pluss høyst én knapp. Middels: resten av `liten` og to knapper. Stor: fyll på fra `stor` med det som ikke alt vises. Er alt hoppet over: symbolet og navnet. Menylinja: symbolet og verdien i den første `tall`, `ring` eller `framdrift`, ellers bare symbolet.

## Verdi
- `{slag: fast, tall}`
- `{slag: teller, teller, hva: antall, periode?}`: summen av `n` siden periodens start (`idag`, `uke` fra mandag, `maaned`, `aar`, `alt` = standard, og bare `alt` tar med `for`).
- `{slag: teller, teller, hva: dagerSiden}`: hele kalenderdager siden siste gang. Ingen ganger: «Ikke gjort ennå».
- `{slag: dato, dato: ÅÅÅÅ-MM-DD, hva: til | siden}`: hele kalenderdager. Dager får enheten av seg selv («3 dager siden», «1 dag igjen», «I dag»).
- `{slag: kilde, kilde, hva: antall | sum | snitt | minst | storst | forste, felt?, hvor?}`.

Alt regnes i telefonens tidssone, og dager avrundes (dagen klokka stilles er ikke 24 timer). Fasiten er `regn.ts`; `prove/eksempler.json` har beskrivelser med riktige svar, så Swift-utgaven kan prøves mot de samme.

`hvor` er 1–3 siler, alle må stemme: `{felt, er, verdi?}`. Tekst: `lik`, `ikke`, `inneholder` (store og små bokstaver er like). Tall: `lik`, `ikke`, `over`, `under`. Ja/nei: `lik`, `ikke`. Tid: `idag`, `imorgen`, `denneuka`, `fremover`, uten `verdi`.

Radene i `vakter` og `kalender` er bare det som ikke er over, og sorteres som `moter` på start.

## Handling
`{gjor: tell, teller, antall}` · `{gjor: gjoremal | vare | huske, tekst}` · `{gjor: aapne, app}` · `{gjor: musikk, hva: spillpause | neste}`. Ingen andre finnes: aldri dører, låser, meldinger, penger eller nettadresser.

## Regler og når den vises
`regler`: `{naar: [vilkår 1–3], farge?, symbol?, tekst?}`; `tekst` står i stedet for navnet, og den siste regelen som stemmer, vinner. `vis`: alle må stemme, ellers er flisa borte. En widget kan ikke bli borte: vis symbolet og navnet dempet.
Vilkår: `{verdi, er: over | under | minst | hoyst | lik, tall}`, `{klokka: {fra, til}}` (kan gå over midnatt, `til` er ikke med) eller `{dager: [1–7]}` (1 er mandag).

## Når noe mangler
Kilden er ikke koblet til, låst eller feilet: si det på klossens plass («Koble til Kalender», «Vises når veggen er åpen»), aldri 0. Ugyldig beskrivelse: «Flisa kunne ikke leses».
