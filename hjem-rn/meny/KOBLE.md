# Slik tas menyene og flisene i bruk
Alle gruppene er flettet i `flis/meny`: kjente1, kjente2, nye, egne, hus, elisabeth, smart og helse. Endringene i gruppenes egne filer ligger i grenen. Prøvd i nettleseren med oppdiktede data, og `tsc` er grønn. Ikke prøvd på en ekte iPad.

## 1. Ta i bruk
`git merge flis/meny`. Alt er lagt på: `App.tsx` og `bro.ts` er endret, `ark.tsx` er borte, og `telefon/koble.py` er kjørt. Ingen lapper gjenstår i React Native. Swift-delen står i punkt 4 og i `telefon/KOBLE.md` punkt 2 og 3.

Prøver: `hjem-rn/egne/prove/kjor.sh`, `hjem-rn/smart/prove/kjor.sh`, `hjem-rn/telefon/prove/kjor.sh`.

**Halve data:** alt fra broen går gjennom `fliser/vask.ts` i `settKilde`. Ny kilde: legg formen der, så viser ingen flis «undefined» eller «NaN».

**Full vegg:** `leggTil` flytter eller krymper aldri andre fliser. Er det ikke plass, settes `fullB`, og `meny/bytt.tsx` lar ham peke på flisa som skal byttes ut, eller lagre den nye som favoritt. `fang` er sann så lenge, så også fliser Swift tegner kan pekes på.

**Ny gruppe:** én `import * as x from './register-x'` i `fliser/register.ts`, og `x` i listene der. Navnet på eksporten spiller ingen rolle. `STARTVALG` fra en registerfil skrives bare på nye fliser. `populær` jevnes ut mellom gruppene.

**Resten av koblingen:** serverkallene, databasen og bryterne til Smartflisa står i `smart/KOBLE.md`, egne fliser i `egne/KOBLE.md`, og kildene og handlingene i `fliser/KILDER-*.md`.

## 2. Hva som er endret i App.tsx og bro.ts
**`bro.ts`:** `lagreRad` og `slettRad` (til `kobleLager`), feltene `aapen`, `besok`, `enhet`, og to nye meldinger fra Swift: `spol` og `innstillinger`.

**`App.tsx`:**
- `import './fliser/register'` melder inn alle flisene. `tegnesHer(type)` avgjør om React Native eller Swift tegner en flis. Vei tilbake uten nytt bygg: raden `hjem.prove.rn.valg.swift` = `{"v": ["kalender"]}` gir Swift-flisa tilbake.
- `fliser`, `lagreFliser`, `leggTil` og `taBort` kommer fra `meny/vegg`, ikke `bro`: der ligger historikken, moduser og profilene «Oss» og «Gjest». Regnestykkene for rutenettet kommer fra `meny/plass`.
- `useVeggvakt(na, t.enhet !== 'iphone')`: regler, sluttider, Besøk og feiringer. **Bare iPaden kjører dem**, ellers går lyset to ganger når telefonen speiler.
- `Bakgrunn` ligger bakerst, med hull der Swift tegner fliser (de ligger under React Native).
- Rundt hver flis: `Trykkflate` → `Voks` → `RNFlis` + `Glod`. `RNFlis` ordner tema, valg, låst vegg, spoling og feil.
- `DraLag`, `draAktiv` og `kobleVegg` fra `dra/`, som i `egne/KOBLE.md`. Bryterne lagres i raden `valg.dra`, og `DraInnstillinger` står i Innstillinger. Alle er av.
- `Stripe` («hvorfor ser jeg dette», «Gå tilbake», «Slå av denne regelen», «+1 time») vises **bare i Rediger og når en flis er stor**. Forsiden er ren.

## 3. For den som lager fliser
- **Tid:** `useTid(ms)` fra `meny/tid` (eller `useNa`, som er det samme) → `{ naa, framtid }`. Aldri `Date.now()` i det som vises. Veggen stopper alle trykk mens `framtid` er sann. Fliser uten framtidige data dempes: `kanSpoles` ser på `kilder`. Nytt kildenavn med framtid i: legg det i `FRAM` i `tid.ts`. Timere får alltid den ekte klokka.
- **Låst vegg:** `useSynlighet(valg, kunNaer)` fra `meny/laast` → `'alt' | 'litt' | 'skjult'`. `RNFlis` tegner `Skjult` og `Litt` (bare antall) selv. Vil flisa tegne «litt» selv: `egetLitt('brev')` én gang i fila.
- **Felles valg i `valg`:** `navn ikon farge skrift visTittel naarLaast naarBesok hvem trykk hold fast storTid storVisning sier sierFra sierTil lik tom tomFlis istedet visFra visTil visDager visSlutt visHendelse forrige`. Bruk ikke disse navnene til noe annet.
- **Tema:** `valg.farge` er temaets farge når han ikke har valgt selv. Les den, så følger flisa temaet.
- **Bytter flisa innhold selv** (Smartflis): `Hvorfor` fra `meny/Veggdeler`, bare når `stor`.
- **Lister:** `Rulleliste` fra `fliser/rulleliste.tsx`, eller `useRull` fra `meny/rull`. Aldri «+3 til». Bryteren er raden `lister.rull` (av), og hver liste kan følge Innstillinger, være på eller være av.
- **Elisabeths private fliser:** `bareProfil: 'Elisabeth'`. De vises aldri i Tors meny, ferdige vegger eller Smartflisa, og tegnes ikke når hans profil er framme.
- **Hus:** `husTom` og `husMulige` fra `hus-krok.ts`. En tom flis skjuler seg bare når Tor har valgt det.
- **Helse:** bare Tor, av i Smartflisa, og tallene blir på iPaden. Verken forhåndsvisningen eller «Legg til» ber om tilgang: det gjør bare knappen «Slå på Helse» på flisa. Swift-delen står i `fliser/KILDER-helse.md`.
- «Legg til» tegner radene etter hvert som han ruller, og selve flisa bare i «Se først».
- Utseender: et `ett`-valg med id `utseende`, `stil`, `form` eller `visning` vises som levende bilder bak blyanten.

## 4. Broen
Kilder og handlinger: `fliser/KILDER-meny.md`. I tillegg:
1. `settKilde('skjerm', …)` fra `tilstand`: `naer` = `aapen`. Mangler `aapen`, regnes `naer` som åpen.
2. **Tannhjulet** på React Native-veggen sender `{"type":"innstillinger"}` i stedet for å åpne Swift-siden. Fram til kilden `innstillinger` finnes, har arket «Åpne appens innstillinger», som åpner den gamle.
3. **Ny knapp i toppmenyen, «Spol fram»** (`clock.arrow.circlepath`): sender `{"type":"spol"}`. Til da: hold på bakgrunnen.
4. Flisa Smart og andre som skal vise penger eller post mens veggen er låst: Swift må lese `naarLaast` i raden selv (se `egne/KOBLE.md`).
5. `fang` er også sann når oversikten eller «Spol fram» er framme.
6. To fingre når ikke React Native over en flis Swift tegner.
7. `RNBro.flett` slår sammen `innhold.<id>` felt for felt. Radene `vis.*`, `regler`, `stemninger` og `leggtil` skrives hele: sist vinner.

## 5. Rader (`hjem.prove.rn.…`)
`stil.<vegg>.<profil>` tema og bakgrunn · `vis.<vegg>` det midlertidige, med `til` og det som lå under · `stemninger` moduser · `lagret.<id>` · `hist.<vegg>.<profil>.<oppsett>` to uker · `regler` · `vv.<vegg>` og `vv.felles` valg for veggen · `lyd.<vegg>` · `leggtil` rekkefølge og kategorier · `minstd.<type>` · `tattbort` · `gjestenavn` · `besok.start` · `sist.stor` · `valg.dra` · `valg.swift` · `lister.rull` · `fav.<profil>.<id>` · `husket.<profil>.<type>` · `hjem.rn.valg.elisabeth`. Smartflisas rader står i `smart/KOBLE.md`.

## 6. Til `hjem-ios/DESIGN.md` når dette tas i bruk
- Ett trykk i «Legg til» = flisa er på veggen. Er veggen full, peker han på flisa som skal byttes ut, eller lagrer den nye som favoritt. Andre fliser flyttes eller krympes aldri.
- Alt som endrer veggen av seg selv, er av til Tor slår det på. Forklaringen står bare i Rediger og i den store flisa.
- Bak blyanten: utseendene som bilder og høyst fem valg, resten under «Flere valg».
- Midlertidige ting legges oppå veggen (`vis.<vegg>`), og rører aldri det han har satt opp.

## 7. Fra telefonen
Delene som ikke er bundet til iPaden: `katalog`, `Flisliste` (`velg`, `paa`, `uten`), `SeFlisa`, `Flisvalg` (valgene uten arket), `Forhaandsvisning` (`rute` er målet på veggen den skal til), `finnPlass`, `fliserPaa(vegg)`, `visPaa` og `kopierTil`. `Miniatyr` tegner en vegg i hvilken som helst bredde.

**Hva en profil kan bygge med:** raden `hjem.rn.valg.elisabeth`, som Tor setter fra telefonen («Elisabeths fliser»). `erTillatt` leser den. Hjem og andre av Tors apper er av til han slår dem på, og helse kan aldri slås på for henne. Sperren må også ligge i Swift, se `telefon/KOBLE.md` punkt 3.
