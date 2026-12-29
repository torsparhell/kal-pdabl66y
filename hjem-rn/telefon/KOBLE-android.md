# «Fliser til iPaden» på Android (28.12.2026)
Siden er den samme koden som på iPhone (`telefon/`, `meny/`, `fliser/`). Android har egen inngang (`App.android.tsx`), egen bro i Kotlin (`hjem-android/app/src/main/java/no/sparhell/hjem/rn/`) og eget bibliotek (`android-bygg/`). Ingenting av dette endrer iPhone eller iPad.

## 1. Raden `hjem.prove.rn` (kode over nett)
Ny nøkkel `android` inne i `v`. Det iPhone og iPad leser (`kode`, `sha`, `motor`, `bro`, `utgaver`), står som før.
```json
{"v": {
  "utgaver": [ { "…iPhone og iPad, uendret…": "" } ],
  "android": { "utgaver": [
    { "plattform": "android", "kode": "https://…", "sha": "<sha256 av fila>", "motor": "a…", "bro": 1, "tilBro": 1 }
  ] }
}}
```
- **Kan ikke blandes:** iPhone leser aldri `android`. Android leser bare `android`, bare med `plattform: "android"`, bare når motoren begynner med `a` (iPhones er 12 sifre uten), og bare en fil som begynner med linja `hjem-rn-android 1`. Hver av de fire er nok alene, og alle er prøvd.
- **Ta vare på `android` når iPhone-oppføringen byttes,** og omvendt: les raden, endre din del, skriv hele.
- **Ny kode gjelder fra neste gang appen starter,** ikke med en gang som på iPhone. React Native lages aldri på nytt i samme prosess: det hang og krasjet i emulatoren. Trekkes koden tilbake, gjelder det også fra neste start.
- Kaster ny kode en feil før siden er tegnet, starter appen på nytt av seg selv. Skjer det to ganger, tas koden ut og brukes aldri igjen, og den som fulgte med appen, tar over.
- Mangler `android`, eller slettes raden: koden som fulgte med appen.
- **Eget `bro`-tall.** Android begynner på 1 (`RNKode.BRO`). Det følger ikke tallet på iPhone.
- iPhone trenger minst én egen oppføring i raden. Ellers logger den «Raden lot seg ikke lese», og beholder det den har.

**Fila** lages med `bash android-bygg/publiser.sh <mappe>`, som også skriver oppføringen. Den er tekst (ferdig oversatt kode i base64, ca. 5,7 MB), så den kan ligge i `hjem_rn_filer` og hentes med `hjem_rn_kode(sha)` som i dag. Ingen endring i databasen trengs. Sha er av hele teksten, akkurat slik den svares.
- Et bilde eller en skrift som er ny siden bygget av appen, kommer ikke med over nett. `publiser.sh` skriver lista over dem i `<sha>.ressurser.txt`; er den endret, trengs nytt bygg.
- Ny pakke med innebygd kode, eller endring i `package-lock.json`, `app.json` eller `android-bygg/` (`bygg.sh`, `klargjor.py`, `HjemRN.kt`): ny motor og nytt bygg.

## 2. Broen
Samme meldinger og svar som `RNBro` på iPhone. `kan`: `abonner oppdater rest ferske kant veggfletting kvittering telefonside hennes kode`.
- **Rader:** alt siden skriver, ligger på telefonen med en gang og sendes når den er på nett, også etter at appen har vært lukket (når forsiden åpnes). Samme fletting og samme prøver som `Fletting.swift`. Bytting av en flis er én skriving av én rad. En rad serveren sier nei til, stopper ikke de andre.
- **En vegg uten React Native-rad ennå:** siden får flisene fra den vanlige veggen på akkurat den iPaden, eller standarden. Ellers ville den første sendingen tatt bort resten. *På iPhone brukes flisene fra veggen som vises, også for de andre veggene (`oppsettene` i `kladd.ts` → `les().start`). Se på det før en vegg nummer to tas i bruk.*
- **Utføres aldri herfra:** trykk i en forhåndsvisning (`utfor`) og skriving i tabeller (`rest` er bare GET).

## 3. Sperrene ligger i Kotlin (`Sperre.kt`)
Alle Android-telefonene bruker samme innlogging, så profilen er et valg i Innstillinger. Derfor:
- **Aldri, for noen:** `elisabeth.*`, treningen, maten og vanene hennes, `helse.*`, e-post og penger. Raden `hjem.tillatt` kan ikke åpne dem. Post og penger vises som «Eksempel».
- **På Elisabeths profil:** `hjem.rn.valg.elisabeth` (`paa`, `av`) og de samme standardene som i Swift. Endres den mens siden er framme, gjelder det med en gang.
- **Raden `hjem.rn.valg.elisabeth` kan ikke skrives fra Android.** «Elisabeths fliser» styres fra iPhonen til Tor.
- «Vis alltid» når veggen er låst, kan ikke slås på herfra, bare skjules.

## 4. Kilder som virker i forhåndsvisningen
Vær, handleliste, huskeliste, beskjeder, huset og Gjøry, og kildene i `hjem.tillatt` som ikke har `vern`. Kalender, vakter, gjøremål, musikk og møter finnes ikke i Android-appen og vises som «Eksempel» (`eksempelAndroid.ts`). Telefonens egen kalender gis aldri til siden.

## 5. Før utgivelse (hovedchatten)
1. `git apply hjem-android/prove/utgivelse.patch`: legger React Native-delen inn i `hjem-android.yml` og `provebygg.yml`. Uten den stopper bygget på main.
2. Første bygg på main tar ca. 15 min lenger. Biblioteket lages på GitHub (Androids NDK), og hentes ferdig etterpå. Skal det lages på Windows-PC-en, må Tor selv godta vilkårene for NDK der.
3. Slett prøvegrenene `hjem-android-prove/rn`, `hjem-android-prove/rn1` og `hjem-android-prove-emulator`. Herfra ble slettingen avvist (403).
4. **Bare 64-biters telefoner og skjermer** (`arm64-v8a`). Utgaven før kunne legges på alt. En eldre e-ink-skjerm kan si at appen ikke kan installeres. Appen blir ca. 72 MB (før 8 MB).
5. Prøv på en ekte telefon først (punkt 6). Farten er bare målt i en emulator uten skjermkort, og den sier lite.
6. Elisabeth skal ikke ha lenke eller beskjed.

**Utgivelsen skjer av seg selv:** en push til main som rører `hjem-android/`, bygger, signerer og bytter ut `Hjem.apk` på den faste lenken. Ingen telefon oppdateres av seg selv; noen må hente fila og åpne den. Da legges den over appen som er der (samme navn og nøkkel), og innlogging og innstillinger blir stående. Tilbake til den gamle utgaven: avinstaller først, så logg inn på nytt.

## 6. Prøven på en ekte telefon
Prøven er mot den ekte veggen. Ingenting her styrer bilen, dører eller huset.
1. Installer over den gamle appen: fortsatt innlogget, og lister, beskjeder, vær og kalender som før.
2. Åpne «Fliser til iPaden» første gang, og etter at appen er lukket helt. Hvor lenge til siden står? Rull fort i lista.
3. Søk, velg «Notat», skriv en tekst: tastaturet skal ikke dekke feltet, verken på siden eller i «Alle valgene».
4. Send en liten flis til iPaden. «Ligger på iPaden» skal komme, flisa skal synes der, og resten av veggen stå som før. Trykk «Angre».
5. Flymodus: send en flis, lukk appen, slå på nettet og åpne bare forsiden. Flisa skal komme på iPaden innen et minutt.
6. Tilbakebevegelsen fra hver side, snu telefonen, mørkt utseende, stor skrift, og å la appen ligge i bakgrunnen over natta.
7. Bytt til Elisabeth i Innstillinger: huset og jobben til Tor skal ikke vises. Bytt tilbake.
8. Se etterpå i `krasjrapporter` og `app_feil` (app «hjem», plattform «android»).

## 7. Gjennomgangen 29.12.2026
- **De to krasjene 28.12 (kjøring 52325684828):** begge på tråden til React Native, mens siden sto åpen. Årsaken er **ikke funnet**: prøven tømte krasjloggen før starten på den var lest. 132 ferske starter med søk og «Tilpass» på tre emulatorer ga ingen krasj (52416705426). Koden er endret siden, men ingen endring er bevist å være rettingen.
- Prøven beholder nå krasjloggen og stopper på krasj i innebygd kode og frys. Før kunne den bli grønn likevel. Appen melder dem selv til `krasjrapporter` ved neste start (`Stoppspor.kt`, Android 12 og nyere for krasj, 11 for frys): tråd og funksjoner, ikke minnet.
- Rettet: siden kunne ligge dobbelt etter to raske trykk, evig venting når en feil kom mens appen lå i bakgrunnen, usendte endringer som forsvant ved utlogging, og et uventet svar fra serveren som ble lest som en tom vegg.
- `prove/apent.py` stopper bygget når en ny pakke åpner noe for andre apper på telefonen.
