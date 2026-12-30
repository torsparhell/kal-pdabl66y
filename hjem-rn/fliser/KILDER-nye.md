# Kilder og handlinger til de nye flisene (gruppe «nye»)

Tider er millisekunder (`number`), datoer er `ÅÅÅÅ-MM-DD`. En kilde som ikke finnes, skal ha status `mangler`. Da viser flisa pent hva den blir. Alt som gjør noe, svarer med `Kvittering`; har den ikke egen `angre`, viser flisa bare teksten.
Ingen ekte navn, steder, koordinater, beløp eller nøkler i repoet.

## 1. Eget lager – det viktigste å lage først
Uten dette virker ikke fliser han fører selv.
- `useKilde('lager.<navn>')` gir objektet som ligger lagret. Finnes ingen rad: `mangler` (betyr tomt og klart til bruk). Mens den hentes: `henter`. Da skriver flisa ingenting.
- `utfor('lager.sett', { navn, verdi, grunn })` lagrer hele objektet. `grunn` er det endringen bygger på: slå sammen punkt for punkt med det en annen skjerm har skrevet imens, slik `RNBro.flett` gjør. Sett kilden til den nye verdien før svaret.
- Forslag: rader `hjem.prove.rn.lager.<navn>` i `hjem_innstillinger`, felles for alle veggene og profilene. Den veien går allerede begge veier og virker uten nett.

| Lager | Innhold |
|---|---|
| `sover` | `{ fra, til, hvem }`. **Den som spiller lyd eller leser opp, skal sjekke dette:** `til > nå` betyr stille på alle veggene |
| `vaktdogn` | `{ flytt: { [vakt-id]: minutter } }` |
| `oss` | `{ ledig: { [dato]: 'begge'/'Tor'/'Elisabeth' }, avsatt: [{ id, iso, tekst }], ideer: [], sist }`, delt av «Oss to» og «Date Night-forslag» |
| `monster` | `{ hendelser: [{ id, slag, tid, av }] }` (ryddes etter 60 dager) |
| `middag` | `{ dager: { [dato]: { rett, hvem } }, retter: [] }` |
| `platting`, `ferien`, `gjester`, `utdora`, `hentes`, `frikjop`, `folk`, `ukaslag`, `printer`, `moteforberedt`, `nyheter` | se typen øverst i hver flisfil. `folk` og `gjester` har navn han skriver selv: aldri i repoet eller i logger |

## 2. Kilder fra `data.ts` som brukes slik de er
`vakter`, `kalender`, `vaer`, `gjoremal`, `moter`, `penger`, `skjerm`, `hus`.
- `vakter`: `JobbDeling` i iCloud-nøkkelringen (`felles/Sources/Felles/JobbDeling.swift`), høyst ti vakter fram. `oppgaver[].sted` må fylles ut fra `strekning` («A–B»: stedet han drar fra), ellers virker ikke prikken på strekningen. `slag` må regnes ut fra klokkeslettene. Ligger bare i Tors nøkkelring, ikke i Supabase.
- `gjoremal`: `tasks` i Supabase (`gjort_av`, `done_at`). «Husarbeid sammen» trenger også det som er **gjort denne uka**, med `gjort`, `av` og `poeng`, ikke bare det som er åpent.
- `moter`: `mote_moter` og `mote_saker` (`rekkefolge`, `nr`, `tittel`). Tidene per sak ligger i `tidsplan`.
- `kalender`: Date Night og Oss to regner alt med klokkeslett som opptatt.

## 3. Nye kilder
| Navn | Form | Hvor det trolig finnes |
|---|---|---|
| `posisjoner` | `{ id, navn, slag, lat?, lon?, sted?, tid, fart?, hjemme?, ventetHjem?, maal?, ankomst?, ikon?, farge?, batteri? }[]`. `slag` er fri tekst: `tog`, `telefon`, `bil`, `airtag` … | Home Assistant: `person`/`device_tracker` (telefon), Tesla Fleet (bilen: posisjon, rute, ankomst). Når bilen navigerer: `maal` og `ankomst` fra bilens egen rute, og `ventetHjem` hvis målet er hjem. AirTags har ingen åpen kobling fra Apple; ikke kontrollert om noe finnes i HA. Edge-funksjonen `hjem` sender ikke `device_tracker` i dag |
| `hjemsted` | `{ lat, lon }` | `zone.home` i Home Assistant |
| `jobbsted` | `{ lat, lon, minutter? }` | en egen sone i Home Assistant. `minutter`: reisetid fra en ruteplanlegger, hvis den finnes. Uten den regnes reisetid og rekkevidde ut fra luftlinja, og uten `jobbsted` brukes 60 min og 80 km. Aldri adressen i repoet |
| `loft` | typen `Loft` i `loft-regn.ts` | se punkt 9 |
| `loft.ovelser` | `{ id: navn, navn }[]` | navnene fra `loft.ovelser`, til valget «Øvelse» i Styrke |
| `hus` med `slag: 'bil'` | `attr`: `batteri`, `rekkevidde` (km), `lader`, `effekt` (kW), `kmPerTime`, `full` (tid), `inne`, `ute`, `varm`, `ankomst`, `laast`, `bagasjerom`/`frunk`/`ladeport` (`'åpen'`/`'lukket'`), `svarer`, `sist` (tid). `kan`: `varme`, `laas`, `laasOpp`, `bagasjerom`, `frunk`, `ladeport` | Home Assistant, Tesla Fleet. Feltene er spredt på mange entiteter og må samles til én enhet |
| `biler` | `{ id, navn }[]` | til valget «Vis først» |
| `bil.styring` | `{ tilstand: 'godkjent' / 'ingen' / 'avvist' }` | Er skjermen meldt inn hos bilen? Alt annet enn `godkjent` gir linja «Kobles til bilen når du trykker». Knappene vises likevel: første trykk melder skjermen inn. Mangler kilden, vises knappene |
| `printer` | `{ navn, tilstand: 'skriver'/'pause'/'ferdig'/'ledig', prosent, ferdig (tid), lag, lagAv, dyse, plate, filament: [{ spor, navn, farge: '#RRGGBB', igjen?, iBruk? }], bilde? }` | Bambu Lab i Home Assistant. Bare lesing. `bilde` utelates når kameraet ikke svarer; da tegnes lagene |
| `avvik` | `{ id, bane, strekning?, tekst, slag: 'sakte'/'stans'/'forsinket'/'buss'/'arbeid'/'annet', fra?, til?, oppdatert? }[]` | Forslag: Enturs åpne trafikkmeldinger. **Ikke kontrollert.** Hentes på serveren |
| `elisabethLedig` | `{ fra, til }[]` | **Bare hvis hun selv slår på deling.** Aldri titler. Uten den trykker hun på dagene i «Oss to» i sin egen profil |
| `okter` | `{ id, navn, start, slutt?, slag?: 'styrke'/'lop'/'tur'/'annet', km?, sett? }[]` | `loft_tor_okter` (Supabase). Åtte uker tilbake. Aldri Elisabeths tall |
| `bilag` | `{ id, navn, fra?, hvorfor?, belop?, dato }[]` | Regnskap, `regnskap_*`-tabellene (`regnskap_banklinjer_status`, `regnskap_mangler`, `regnskap_regninger`). Hvilke som «venter på deg» bør være samme regel som forsiden i Regnskap. `navn` er bilagets logiske navn, aldri filnavn eller e-postemne |
| `frikjop` | `{ dato, slag: 'fri'/'sokt'/'org' }[]` | TPO i Jobb (`TPO.frikjopOK`), kode 930 = fri, 370 = org. `JobbDeling` har det ikke ennå: trenger et felt til. «Søkt» fra jobbkalenderen |
| `avfall` | `{ id, slag, dato }[]` | kommunens tømmekalender, ikke undersøkt. Han kan føre selv |
| `pakker` | `{ id, navn, sted?, frist? }[]` | utsendte hentemeldinger i e-posten (innsamleren). Aldri hentekoden. Han kan føre selv |
| `bilder.monster` | `Bilde[]` | et album han velger |
| `vaer.ferie` | `Vaersted` | Yr for stedet i `lager.ferien.sted` |
| `kamera` | status `klar` når det finnes et kamera | da vises «Nytt bilde» i Plattingen |
| `nyheter` | `{ id, tittel, ingress?, kilde, tid, lenke, bilde?, emne? }[]` | serveren henter RSS hvert 15.–30. minutt. Bare tittel, ingress og bilde fra RSS, aldri hele artikler. Fjern HTML, og slipp bare gjennom `https` |
| `nyhetskilder` | `{ id, navn }[]`, der `id` er lik `kilde` eller `emne` i sakene | lista på serveren, som kan endres uten bygg |

## 4. Handlinger
| Handling | Data | Merknad |
|---|---|---|
| `lager.sett` | se over | |
| `gjoremal.kryss` | `{ id, av }` | `av` er profilen, så poengene blir rettferdige |
| `handleliste.leggTil` | `{ tekster: string[] }` | hopp over det som står der fra før |
| `kalender.ny` | `{ tittel, start, slutt, heldag, varsler: [] }` | **aldri påminnelse**. Angre sletter hendelsen |
| `beskjeder.ny` | `{ til, fra, tekst }` | lapp på veggen (`hjem_beskjed`), bare når han trykker. Ikke SMS eller chat |
| `timer.start` | `{ navn, minutter }` | kjøkkentimeren |
| `app.aapne` | `{ app: 'moter'/'regnskap'/'loft', id? }` | `aapneApp` finnes i broen. `id`: rett til møtet eller bilaget |
| `bil.varme` | `{ id, paa }` | |
| `bil.laas`, `bil.laasOpp`, `bil.frunk` | `{ id }` | Ett vanlig trykk (Tor 28.12. kl. 13.43): ikke hold, og ingen godkjenning per trykk. Angre sender det motsatte. Frunken kan ikke lukkes herfra, og det står på flisa |
| `bil.bagasjerom` | `{ id, aapne }` | `aapne: false` lukker. Kan bilen ikke lukke selv, svar `ok: false` med `feil`, aldri `ok`. `kan` har `bagasjeromLukk`, `ladeportLukk` og `vinduerLukk` når bilen kan lukke. Må noe lukkes for hånd selv om Home Assistant sier noe annet: `bil.forHaand` i `hjem_server` |
| `bil.ladeport` | `{ id, aapne }` | |
| `hus.lysAv` | `{}` | alle lysene. Angre slår på dem som var på |
| `hus.stovsug` | `{ id }` | Angre sender den til dokken |
| `nyheter.kilde` | `{ adresse }` | egen RSS-adresse. Serveren må avvise alt som ikke er `https` og alle private adresser |
| `kamera.ta` | `{ lager, felt }` | tar bildet, lagrer det og legger `{ id, adresse, dato }` i lageret |

Serveren stopper i dag lås, luker og alt annet på bilen enn klima (`HA_TJENESTER` i `supabase/functions/hjem/index.ts`, og `RNBro.swift`). Det er med vilje, og må åpnes sammen med godkjenningen over, ikke før.

## 5. RSS-adresser (undersøkt 28.12.2026)
Arbeidsmiljøet slipper ikke ut til avisene, så ingen strøm er hentet direkte. Prøv hver adresse fra serveren først.
- Bekreftet av andre: `https://www.nrk.no/toppsaker.rss` (en RSS-katalog viste ferske saker samme dag).
- Oppgitt av utgiveren selv: `https://www.tu.no/?lab_viewport=rss` (Teknisk Ukeblad), og Stortingets liste på `https://stortinget.no/no/Stottemeny/RSS/` (samferdsel, arbeidsliv, aktuelt).
- **Ikke kontrollert:** NRKs lokale sider (mønsteret er trolig `https://www.nrk.no/<sted>/toppsaker.rss`), digi.no, kode24, FriFagbevegelse, Jernbanemagasinet, Railway Gazette, Bane NOR, regjeringen.no og forbundets egne sider.

## 6. Pakker som ville gjort flisene bedre
Flisene er laget for å være fine uten.
- Kart (`react-native-maps` eller `expo-maps`): ekte kart i «Hvor er tingene». I dag tegnes tingene rundt hjemmet med avstand og retning.
- `expo-camera` eller broens eget kamera: byggebilder i Plattingen.

## 7. Synlighet
`naarLaast` (`skjul`/`litt`/`alltid`) leses av `useAapent` i `nye-felles.tsx`. Standard: Bilag `skjul`; møter, posisjoner, bilen, Date Night, Oss to og Plattingen `litt`. Med «litt» vises aldri sted, saker, bilagsnavn, beløp eller bilens lås.

## 9. Løft (Tors app, aldri Elisabeths)
Brukes av Styrke, Neste økt, Musklene, Løftet i alt og kortene i `loft-kort.tsx`.
- **Råtallene:** `loft_tor_okter` (`id`, `start`, `slutt`, `navn`, `data`) og `loft_tor_profil` (`data.rutiner`). Hent som appen: `slutt=not.is.null`, nyeste først, høyst 300. `data` er hele økta: `ovelser[]` med `navn`, `muskler[]` (den første er hovedmuskelen), `mal` (`sett`, `reps`, `kg`) og `sett[]` med `kg`, `reps`, `ferdig`, `tid`, `rekord`, `type`. Bare `ferdig` teller.
- **Regnestykket:** kall `regnLoft(rader, profil, Date.now())` i `loft-regn.ts` og sett svaret som kilden `loft`. Den har appens egne regler (`e1rm`, `rekordReps`, styrkescore, restitusjon og forslag), så tallene blir like begge steder. Ikke skriv dem på nytt i SQL. Regn på nytt når en økt kommer, og ellers hver time (hvilen endrer seg).
- **Tomt ennå (28.12.2026):** `loft_tor_okter` har ingen rader. Da er kilden `klar` med tomme lister, og flisene sier at tallene kommer etter den første økta.
- **Åpne Løft:** `loft://` åpner bare forsiden. Appen har ingen lenke som starter en bestemt økt, så knappen heter «Åpne Løft», ikke «Start».
- **Til den smarte flisa:** `LOFTKORT` i `loft-kort.tsx`. Hvert kort har `passer(loft, na)` (poeng 0–100, `hvorfor` i vanlige ord, `nokkel` for «samme innhold som sist», `data`) og `Kort({ p, d, na })`, som tegner uten ramme. `loftTreff(loft, na)` gir alle som passer, best først. Haiku kan velge mellom treffene og skrive om `hvorfor`, men skal ikke lage egne tall eller råd.
- **Valgt av meg, ikke av appen:** «endring siste måned» er beste siste 30 dager mot beste i de 30 før; «stått stille» er fire ganger uten ny rekord; «mangler» er åtte dager siden sist; «rekord innen rekkevidde» er høyst to reps unna og minst 80 % uthvilt.

## 8. Bruke sporingen i andre fliser
`sporing.tsx`: `usePosisjoner`, `Sporrad`, `Sporliste`, `Strekning`, `SistSett`, `Rundt`, `Merke`. Ukjent `slag` får egen farge og kartmerke av seg selv.

## Flisene fra 29.12.2026
| Kilde | Form | Hvor den kommer fra |
|---|---|---|
| `reise` | `{ dag, gaa, fra, til, avganger, anbefalt? }` | Edge-funksjonen `hjem-ute` (`{hva: "tog"}`), hvert 2. minutt. Stasjoner, gangtid og hvilke avtaler som betyr tog: tabellen `hjem_server`, raden `reise` |
| `strompris` | `{ tid, ore }[]` | `hjem-ute` (`{hva: "strompris"}`), hver halvtime. Spotpris med moms |
| `bursdager`, `billetter`, `uka.gjort` | rader | `hjem.tillatt` i databasen. Ordene det letes etter i kalenderen, står der |
| Maskinene | `hus` | Miele i Home Assistant: `sensor.<maskin>_status` og `_remaining_time`. Begynnelsen på navnene står i `maalere` i `hjem_server`, raden `hus` |
Regnestykkene ligger i `nyregn.ts`, kortene i `smart/nye.ts`. Prøver: `smart/prove/kjor.sh` og `supabase/tester/hjem-ute/ute_test.ts`.
