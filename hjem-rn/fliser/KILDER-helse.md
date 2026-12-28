# Helseflisene: kilde, tillatelser og personvern

Fliser: `helse`, `helse-skritt`, `helse-sovn`, `helse-hvilepuls`, `helse-vekt`, `helse-aktivitet`, `helse-form` (`register-helse.ts`).
De bruker rammen og knappene i `nye-felles.tsx` (gruppa «nye»). Den må være flettet inn først, ellers kompilerer ikke flisene.

## Det viktigste: tallene blir på iPaden
- Broen leser Apple Helse, legger tallene i kilden `helse` i minnet, og ingen andre steder: ikke Supabase, iCloud, `lager.sett`, `hjem_innstillinger`, delt App Group, fil, Haiku, den smarte flisa, logger, krasjrapporter eller feilmeldinger. Logg bare «helse: feil 6», aldri verdier.
- Apple forbyr å lagre personlige helseopplysninger i iCloud (App Review 5.1.3 ii).
- Skjermbilder og speiling: tar appen bilder av veggen (forhåndsvisning på telefonen, feilrapport), må fliser med `type` som starter på `helse` byttes med den skjulte utgaven.
- Vektmålet er også en helseopplysning. Det går gjennom `helse.maal` og lagres bare lokalt, fordi valgene til flisene synkroniseres. Dagsmålet for skritt og rekkefølgen i Helse ligger i vanlige valg; det er innstillinger, ikke målinger.
- Slås Helse av, eller byttes profilen: tøm kilden.

## Hvem og når
- `kunTor` og `kunNaer` er satt. Med `kunNaer` er «Når veggen er låst» = `skjul` som standard i menyen.
- Flisene sjekker det også selv (`medHelse`): bare profilen Tor, aldri med Besøk (heller ikke om «Vis alltid» er valgt), og låst bare hvis han selv har valgt «Vis alltid». Er flisa skjult, brukes ikke kilden, så broen kan slutte å lese når ingen ønsker `helse`.
- «Legg til» må ikke vise flisene for Elisabeth eller Besøk. Elisabeths helse er ikke med.

## Broen må ha
`useKilde('helse')` gir typen `Helse` i `helse-regn.ts`:
| Felt | Innhold |
|---|---|
| `tilstand` | `av` (aldri spurt), `paa`, `finnesIkke` (`isHealthDataAvailable()` er `false`) |
| `dag` | per nøkkel: `{ 'ÅÅÅÅ-MM-DD': tall }`. `skritt`, `distanse` (km), `energi` (kcal), `trening` (min), `hvilepuls`, `hrv` (ms), `kondisjon`, `applePoeng` |
| `vekt` | `[tid, kilo][]`, alle målingene, eldste først |
| `sovn` | `{ fra, til, fase, kilde }[]`, `fase` er `dyp`, `kjerne`, `rem`, `ukjent` eller `vaaken`. `kilde` er bundle-ID-en. Hopp over `inBed`. Ikke slå sammen eller summer: det gjør `netter()` |
| `ringer` | per dag `{ energi, energiMaal, trening, treningMaal, staa, staaMaal }` |
| `vektMaal` | fra lokalt lager |

Status `laast` når iPaden er låst, `henter` første gang, `feil` ellers. Dager uten måling utelates; aldri 0 for «ikke målt».

| Handling | Hva |
|---|---|
| `helse.slaaPaa` | viser Apples tillatelsesark, setter `tilstand: 'paa'` lokalt og leser. Kalles av knappen «Slå på Helse» |
| `helse.maal` | `{ vekt: number \| null }`, lagres i `UserDefaults` på iPaden |

**Når det spørres:** bare når han legger til den første helseflisa på denne iPaden (menyen kan kalle `helse.slaaPaa` da), eller trykker «Slå på Helse» på flisa. Aldri fordi flisa tegnes: den tegnes også i forhåndsvisningen i «Legg til». Kommer flisa fra telefonen, venter iPaden på knappen.

### Typer etter navn
`HELSETYPER` i `helse-regn.ts` er lista broen skal lese, med Apples navn, enhet og antall dager. Send den fra React og slå opp med `HKObjectType.quantityType(forIdentifier: .init(rawValue: hk))` og `categoryType(forIdentifier:)`. Får broen ikke en type, hopper den over den. Da kan en ny måling tas i bruk over nett. Tre ting å passe på:
- `HKUnit(from:)` kaster et Objective-C-unntak på ugyldig tekst, og feil enhet krasjer. Tillat bare enhetene i lista, og sjekk `is(compatibleWith:)`.
- En ny type krever at han sier ja på nytt. Spør først etter et trykk.
- `HKActivitySummaryTypeIdentifier` er ikke en vanlig type: bruk `HKObjectType.activitySummaryType()` og `HKActivitySummaryQueryDescriptor`.

| Måling | Type | Spørring |
|---|---|---|
| Skritt, distanse, aktiv energi, treningsminutter | `stepCount`, `distanceWalkingRunning`, `activeEnergyBurned`, `appleExerciseTime` | `HKStatisticsCollectionQueryDescriptor`, sum per dag. Ikke legg sammen prøvene selv: telefon og klokke måler det samme |
| Hvilepuls, pulsvariasjon | `restingHeartRate`, `heartRateVariabilitySDNN` | snitt per dag |
| Kondisjon | `vo2Max` | siste per dag |
| Vekt | `bodyMass` | alle prøvene |
| Søvn | `sleepAnalysis` | alle prøvene, 45 dager |
| Aktivitet | aktivitetssammendrag | per dag |

Oppdatering: `HKObserverQuery` mens veggen er framme, ellers når appen kommer fram og høyst hvert kvarter (som Løft). Bakgrunnslevering trengs ikke.

## Oppsett i appen
- **Krav:** iPadOS 17 eller nyere har eget Helse-lager. Eldre iPad og Mac: `isHealthDataAvailable()` er `false`. Hjem krever iOS 26, så iPaden er ny nok.
- **Hjem.entitlements:** `com.apple.developer.healthkit` = `true`. `com.apple.developer.healthkit.access` gjelder bare ekstra følsomme typer (journaler) og trengs ikke. Løft har den som tom liste.
- **Bundle-ID:** slå på HEALTHKIT for `no.sparhell.hjem`, som i `loft-ios.yml` og `mat-ios.yml`. Ikke for widgeten. **Krever ny versjon av appen**, ikke bare kode over nett.
- **UIRequiredDeviceCapabilities:** ta bort `healthkit` hvis Xcode legger den til, siden appen virker uten.
- **Info.plist:** `NSHealthShareUsageDescription` = «Skritt, søvn, puls, vekt og aktivitet vises på veggen din når du legger til en helseflis. Tallene leses på denne enheten og sendes ikke videre.» Mangler den, krasjer appen når den spør. Be om bare lesing (`toShare: []`). `NSHealthUpdateUsageDescription` trengs ikke så lenge appen ikke skriver, men Apples opplastingskontroll er ikke prøvd uten.
- **App Store Connect:** Apple krever personvernerklæring for apper med HealthKit, og at bruken nevnes i beskrivelsen. Hvor strengt det er for interne testere, er ikke kontrollert.

## Det appen ikke kan vite
- **Et nei ser ut som tomt.** Appen får ikke vite om lesing er avslått. Flisene sier derfor «Ingen … å vise ennå» og viser veien i stor visning, aldri «du sa nei».
- **Begrenset historikk.** Han kan gi tilgang til bare den siste tida. Det kan leses med `getEarliestAuthorizedSampleDate`. Flisene tåler korte rekker: «vanlig for deg» trenger 7 dager, søvnpoeng 5 tidligere netter, vektendring 2 uker.
- **Låst iPad.** Lageret er kryptert når iPaden er låst: `errorDatabaseInaccessible`. Apple oppgir at tilgangen forsvinner 10 minutter etter låsing. En veggskjerm som aldri låser seg, merker ikke dette. Etter omstart må koden tastes før tallene kommer. Veggens egen lås (Nær/Besøk) er noe annet.

## Synkronisering til iPaden
Klokke → iPhone → iCloud → iPad, med samme Apple-konto. På iPaden: Innstillinger, navnet, iCloud, Se alle, Helse, slå på synkroniseringen. Tilgang endres i Helse-appen, profilbildet, Apper. Er det av, viser flisa dette. Tallene skal ikke sendes via serveren. Hvor lang tid det tar før dagens skritt er på iPaden, er ikke målt, og Apple lover ikke noe tidspunkt.

## Søvnpoeng
- **Apples eget tall kan ikke leses.** Kontrollert 28.12.2026: ingen type for det i Apples lister over `HKQuantityTypeIdentifier` og `HKCategoryTypeIdentifier` (som ellers har de nyeste, som `heartRateVariabilityRMSSD`). Apples utviklerstøtte sa i 2025 at det ikke finnes noen kobling (forum 799857 og 800403). Typelista i selve Xcode-SDK-en er ikke åpnet.
- **Åpner Apple det:** legg typen i `HELSETYPER` med nøkkelen `applePoeng`. Flisene bruker da Apples tall og skriver «Fra Apple Helse». Fram til da leses ingenting på gjett.
- **Regnet her** (`sovnpoeng`): varighet 50, leggetid 30 (mot de 13 siste nettene), avbrudd 20. Det er Apples offentlige deling (support.apple.com/108906 og brukerhåndboka for Apple Watch).
- **Kurvene inni delene er ikke offentlige.** De bygger på tall fra the5krunner.com (6.10.2025), omtrentlige og ikke bekreftet av Apple: full varighet fra 7 t 50 min, én time kortere −5, to timer −13; leggetid −1 per 5 min etter de første 15, 0 ved 150 min; våken inntil 11 min er gratis, så −1 per 4 min. Trekket for lite dyp søvn og REM er utelatt, siden grensene ikke er kjent. Under fem timer er kurven min egen forlengelse. Tallet kan derfor avvike fra Helse.
- **«Ta hensyn til vakter»** (av som standard): leggetiden måles bare mot netter der han sovnet innen tre timer fra samme klokkeslett. Færre enn tre slike gir full pott. Bruker bare søvnen, ikke vaktlista, siden den bare går framover.
- Ordene Apple har for nivåene («lavt», «svært lavt») brukes ikke.

## Vekttrend
Egen utjevning, ikke MacroFactors: tidsvektet eksponentiell med 21 dagers treghet i to runder, der den andre fjerner etterslepet ved jevn endring. Prøvd med oppdiktede tall: ett hopp på 2 kg flytter trenden 0,2 kg; jevn nedgang på 0,5 kg i uka gir 0,03 kg etterslep; måling hver tredje dag gir det samme; 34 dager uten måling gir under 0,6 kg avvik. Etter mer enn to uker uten måling brukes midten av de første målingene etterpå, så én tilfeldig måling ikke drar linja. Etter et varig trinn på 2 kg går trenden 0,3 kg for langt før den legger seg. Endring per uke er trenden nå mot fire uker siden.

## Valg som er tatt
- «Vanlig for deg»: midten av de siste 28 dagene, pluss minus vanlig svingning, minst 2 slag, 5 ms og 30 minutter.
- Søvn hører til dagen han våkner. Over 90 minutter våken gir en ny søvn; den lengste er natta, resten vises som tillegg. «Formen i dag» legger dem sammen.
- Aktivitet er tegnet som glass og striper. Apple ber om at Bevegelse, Trening og Stå aldri vises i andre ringer enn deres egne (Human Interface Guidelines, HealthKit). `energi` antas i kcal; bruker han minutter i bevegelsesringen, må broen og flisa få `appleMoveTime`.

## Apples kilder
developer.apple.com/documentation/healthkit: `about-the-healthkit-framework`, `setting-up-healthkit`, `authorizing-access-to-health-data`, `protecting-user-privacy`, `reading-data-from-healthkit`, `hkcategoryvaluesleepanalysis`, `hkerror/code/errordatabaseinaccessible`. support.apple.com: 108779, 108906, «Protecting access to user's health data». App Review Guidelines 2.5.1 og 5.1.3.
