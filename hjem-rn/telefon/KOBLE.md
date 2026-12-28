# Fliser fra telefonen, og «Elisabeths fliser»
Prøvd i nettleser mot en etterlignet bro, med alle gruppenes fliser fra `flis/meny`. Ikke prøvd på iPhone eller iPad.

## 1. Koble inn
1. Flett `flis/meny` og denne grenen, og legg på `meny/koble-veggen.patch` hvis den ikke er lagt på.
2. `cd hjem-rn && python3 telefon/koble.py && npx tsc --noEmit && bash telefon/prove/kjor.sh`. Skriptet stopper uten å skrive noe hvis en linje har flyttet seg. Slett det etterpå.
3. Skriptet endrer: `data.ts` og `bevegelse.tsx` (egne kilder og stillstand i forhåndsvisninger), `meny/vegg.ts` (tilgang, og at skjulte fliser blir i raden), `meny/LeggTil.tsx` (favorittene), `meny/laast.tsx`, `meny/Endre.tsx`, `meny/deler.tsx`, `meny/Innstillinger.tsx`, `smart/Smart.tsx` og `App.tsx` (`side`).
4. Raden `tillatt.<profil>` og `settTillatte` fra menyene utgår. `erTillatt` leser nå «Elisabeths fliser».

Nye fliser trenger ingenting. Støtter en flis ikke alle fire størrelsene, kan den si fra med `storrelser: [[1, 2], [2, 2]]`.

## 2. Broen må ha (Swift)
**Siden.** `RNSidevisning(side: "fliser")` finnes. I tillegg:
- Skjul navigasjonslinja (`.toolbar(.hidden, for: .navigationBar)`): React Native tegner tittelen og knappene, også Tilbake. La siden fylle hele skjermen.
- `kant` i `tilstand`, og på nytt når den endres: `{ topp, bunn, venstre, hoyre, soyle?: { b, topp } }` i punkter. `soyle` bare når systemet har søylen til høyre: `b` er bredden, `topp` er hvor langt ned kamera og klokke går. Uten `kant` gjettes det, og da kan Tilbake havne under klokka.
- `{ type: 'lukkSide' }`: lukk siden. `{ type: 'dybde', n }`: systemets tilbakesveip skal bare virke når `n` er 0.

**`ferske`** (ny, og i `kan`): `{ type: 'ferske', nr, rader: [id] }` → `svar: { [id]: v | null }`, lest fra serveren nå. Bare rader som begynner på `hjem.prove.rn.vegg.`. Usendte endringer sendes først. Uten nett: svar med `feil`, aldri med lagrede rader. Send også `rad` for det som er nytt. Uten `ferske` brukes radene appen alt har.

**Kvitteringen må vente på flisa.** I dag svarer `kvitter` på `sendt.<vegg>` alene, og radene kan komme i en annen rekkefølge. Da ville det stått «Ligger på iPaden» for tidlig.
- Telefonen skriver `hjem.rn.valg.sendt.<vegg>` = `{ id, tid, av, venter: { [rad]: [flisId] }, borte?: { [rad]: [flisId] } }`.
- Svar først når alle id-ene i `venter` står i radene, og ingen i `borte`. Prøv på nytt hver gang en `vegg.`-rad kommer inn, ikke bare når `sendt` kommer.
- Svaret er som nå: `hjem.rn.valg.mottatt.<vegg>` = `{ id, tid, … }`.

**Fletting av veggen.** `hjem.prove.rn.vegg.…` skrives i dag hele, og siste skriving vinner. Telefonen henter veggen rett før den skriver, så vinduet er under et sekund, men helt tett blir det bare hvis `sendInnhold` og `flettListe` også brukes på disse listene (punkt for punkt på `id`).

**«Elisabeths fliser».** Ny rad i `InnstillingerView`, bare når profilen er Tor og enheten er en telefon: åpner `RNSidevisning(side: "tilgang")`. Den ligger også i React Native-innstillingene på den indre skjermen.

## 3. Sperren for Elisabeths profil
Raden er `hjem.rn.valg.elisabeth` = `{ apper, enkelt, fliser: { [type]: bool }, paa: [kilde], av: [kilde] }`. `apper` og `enkelt` er det Tor har valgt. `fliser`, `paa` og `av` regnes ut på telefonen hans, og på nytt når det kommer nye fliser. Formen er den `RNBro.kanBruke` og `kanHa` alt leser.
- **Sperren må ligge i Swift.** Det React Native gjør, er bare å la være å vise. Alt som henter eller gjør noe, må spørre `kanBruke`: kilder, `utfor`, `les`, `rest`, `funksjon`, widgeter og Smart-reglene.
- **En kilde i ingen av listene** skal nektes hvis den er Tors. En kilde følger appen som eier den: med Jobb av får «Ut døra» ingen vakter, selv om flisa er på.
- **Bare Tors telefon skal kunne skrive raden.** I dag holder det at profilen er Tor. Sjekk også at enheten er en telefon.
- **Bytter hun profil til Tor på veggen,** gjelder ikke sperren. Slik er det i dag også.
- **Mangler raden** (før telefonen hans har åpnet siden første gang), gjelder standarden i Swift. Den må ha med `loft`, `okter`, `frikjop`, `bilag`, `avvik`, `seogse`, `printer`, `romstasjon` og `stovsugerkart` i tillegg til dem som står der.
- **«Lag din egen»:** funksjonen `hjem-flis` bør få `paa` med, så den ikke foreslår noe hun ikke har.
- Hennes egne apper står verken på siden eller i raden.

## 4. Full vegg og favoritter (Tor 28.12.2026 kl. 13.17)
- **Full vegg:** han trykker på flisa som skal byttes ut. Den fjernes først når han sender, og Angre legger den tilbake på samme sted. Ingen forslag, og bunker nevnes aldri. `kladd.bytt["<vegg>.<oppsett>"]` er id-ene.
- **Favoritter:** rader `fav.<Tor|Elisabeth>.<id>` = `{ id, type, b, h, tid, valg }`, én rad for hver, så to skjermer kan lagre samtidig. Vises for profilen som er framme. `valg` er en kopi.
- **«Legg til» på iPaden:** `koble.py` setter inn `<Favorittrad b={200} velg={leggFavoritt} />` øverst i `Flisliste`. Raden tegner og fjerner selv. Menyagenten kan flytte den, men skal ikke lage en egen. `leggFavoritt` flytter aldri andre fliser. Er veggen full, sier den bare det: å bytte ut en flis på selve iPaden må lages i menyen.
- **Husker valgene:** `telefon/husket.ts`, rader `husket.<profil>.<type>`. Skrives når en flis byttes ut (telefonen, og `byttUt` på iPaden), og brukes og slettes neste gang samme type legges til. Gjelder ikke egne fliser, bunker og Smart: de ligger i «Tatt bort før».

## 5. Rader
`hjem.prove.rn.kladd.<id>` én kladd · `innhold.<id>` valgene, den samme raden som flisa bruker etterpå · `husk.telefon` siden, filteret og rullingen på denne telefonen.

## 6. Til `hjem-ios/DESIGN.md` når dette tas i bruk
- Telefonen: Velg → Tilpass → Plasser og send. Send ligger nederst i søylen etter skissen Tor godkjente 28.12.2026, med Angre etterpå.
- «Ligger på iPaden» bare etter svar fra iPaden. Aldri flytt en annen flis uten at han trykker.
- Er det fullt: han velger selv hva som byttes ut, eller lagrer flisa som favoritt. Favoritter står øverst i «Velg» og «Legg til».
- Post og penger på en låst telefon: oppdiktet innhold merket «Eksempel».
