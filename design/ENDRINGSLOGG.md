# Endringslogg for redesignet (fra 30.11.2026)

Alt som endres etter design-reviewen, føres her, så Tor kan si «gå tilbake til hvordan det var».

**Utgangspunktet** ligger i grenen `design-for-2026-11-30` (commit `5529480`, 30.11.2026 kl. 22:35), slik alle appene var rett før redesignet startet.

## Slik går du tilbake
- **Én app helt tilbake:** `git checkout design-for-2026-11-30 -- <app>-ios/` (og `gjoreliste/` for Gjøreliste-nettsiden), commit og push. Appen bygges på nytt automatisk.
- **Én endring tilbake:** `git revert <commit>` for commiten i tabellen under.
- Ber Tor om å gå tilbake: gjør det, skriv det i tabellen («Tilbakestilt»), og senk eller hev ikke designsjekkens grunnlinje uten å si fra.

## Endringer
Nyeste øverst.

| Dato | App | Endring | Hvorfor | Commit | Status |
|---|---|---|---|---|---|
| 2.1.2027 | Budsjett Windows | Endringer fra iPhone, Mac og banken vises mens vinduet står åpent (PC-en spørres hvert halve minutt). Teller ikke som bruk, og venter mens han skriver | Tor: «Rett» (feil: Windows oppdaterer ikke tallene). Angres: `git revert` av «Budsjett Windows: tallene oppdateres mens vinduet står åpent» | se git | Venter på PC-programmet (server.mjs, tjeneste.mjs) |
| 2.1.2027 | Brev, Budsjett, Gjøreliste, Almanakk for Windows | En nedlastet versjon legges inn stille ved neste åpning, før vinduet vises. Budsjett: «Se etter ny versjon» står også på låst- og innloggingsskjermen | Tor: «installere så neste gang jeg åpner appen», «knappen er jo låst bak innloggingen». Angres: `git revert` av «Windows: ny versjon legges inn ved åpning» | se git | Ikke prøvd på Windows |
| 2.1.2027 | Budsjett iPhone + Windows | Windows viser en tosifret kode, iPhone får kortet «Visning vil inn» med «Slipp inn Windows» og «Avvis». Windows husker godkjenningen til budsjettet låses. QR-veien fjernet | Tor: «9: Ja», «La den løpe ut etter en time. Skissen er også bra». Angres: `git revert` av «Budsjett: slipp inn Windows fra iPhone» | se git | Venter på PC-programmet |
| 2.1.2027 | Budsjett Windows | Budsjettet hentes fra PC-en: låst-skjerm, «Bruk reservekoden», «Koble til PC-en», «Sikkerhet» i Innstillinger, «Hentet» i toppen | Tor: «Sett i gang og fiks Budsjett for Windows». Angres: `git revert` av «Budsjett Windows: tallene på PC-en» | se git | Ikke prøvd på Windows |
| 1.1.2027 | Budsjett iPhone/Mac | Innstillinger har «Sikkerhet» med adresse til PC-en, «Lås etter» og «Lås nå». Med PC-en i bruk: Touch ID kommer av seg selv, «Lås opp og hent», reservekode første gang. Uten adresse som før | Tor valgte skisse A («Og lag skisse A», «Ja begge er greie»). Angres: `git revert` av «Budsjett: lås opp budsjettet på PC-en» | se git | Venter på PC-en |
| 1.1.2027 | Lokal KI Mac | Bare usensurert modell på PC-en: send starter inkognito selv. «Inkognito» øverst i sidefeltet, og lista oppdateres | Tor meldte det som feil. Angres: `git revert` av «Lokal KI (ny1) Mac: rett til inkognito» | se git | Til utprøving |
| 1.1.2027 | Lokal KI iPhone/Mac | Kortet «Modellen vil lese» har «Denne chatten» og «Alltid» for hele domenet. Ny side Innstillinger › Nettsteder | Tor godkjente skissen. Angres: `git revert` av «Lokal KI (ny1): godkjenn hele domenet» | se git | Til utprøving |
| 1.1.2027 | Lokal KI iPhone/Mac | «Varsler» er en egen side med én bryter per hendelse og egne valg for inkognito. Fjernvarsler når appen er lukket | Tor valgte skisse A («lag A»), også for inkognito. Angres: `git revert` av «Lokal KI (ny1): varsler på iPhone og Mac» | se git | Til utprøving |
| 1.1.2027 | Lokal KI iPhone/Mac | Den oransje feil- og varsellinja står fast øverst på alle sider til han lukker den | Tor vil se varselet der han er. Angres: `git revert` av «Lokal KI (ny1): varsellinja på alle sider» | se git | Til utprøving |
| 1.1.2027 | Lokal KI iPhone/Mac | Alle modeller kan velges i inkognito, også bildemodell og modellen på MacBooken. Bilder fra inkognito bare i minnet, uten «Del» og «Lagre» | Tor ba om det. Angres: `git revert` av «Lokal KI (ny1): alle modeller i inkognito» | se git | Til utprøving |
| 1.1.2027 | Lokal KI iPhone/Mac | Kort i inkognito når en usensurert modell vil lese en nettside: hele adressen, «Les siden» / «Ikke les». Svært lang lagret tekst vises som tekstvedlegg | Tor godkjente skissen; Mac-appen åpnet ikke etter lang innliming. Angres: `git revert` av «Lokal KI (ny1): godkjenn nettadresse» | se git | Til utprøving |
| 1.1.2027 | Lokal KI iPhone | Bare usensurert modell klar: send lager en ny inkognito. Over skrivefeltet hvor det går, og «Last inn … i stedet» | Tor godkjente skissen. Angres: `git revert` av «Lokal KI (ny1): rett til inkognito» | se git | Til utprøving |
| 31.12.2026 | Handle (iPhone, iPad) | «Ny vare»: fem knapper under feltet (Lim inn, Bilde, Strekkode, Pakker, Kjøleskap), lister for å legge til og fjerne, angre av flere varer | Tor godkjente skissen 31.12 | `git log --grep "fem knapper"` | Ikke bygget |
| 30.12.2026 | Lokal KI iPhone/Mac | Bilder fra moss-image: «Bilde»-merket modell på Modeller, framdrift og bilde i samtalen med «Del», «Lagre», «Ny» | Tor: «Legg til moss-image til Lokal KI», skisse godkjent. Angres: `git revert` av «Lokal KI (ny1): bilder fra moss-image» | se git | Til utprøving |
| 30.12.2026 | Gjøremål, Budsjett og Almanakk Windows | «Se etter ny versjon» står på knapperaden i toppen, ikke i Innstillinger eller på egen linje. Lys ramme, og fylt lys når en ny versjon er klar. | Tor: «skal ligge på forsiden, ikke gjemt inni settings», «blå på blå», «lå ikke sammen med de andre knappene» | se git | Til utprøving |
| 30.12.2026 | Lokal KI iPhone/Mac | Ny knapp «Start på nytt» i Innstillinger | Tor: «jeg bør kunne restarte Lokal KI gjennom appen». Angres: `git revert` av «Lokal KI (ny1): start på nytt fra appen» | se git | Til utprøving |
| 30.12.2026 | Hjemme (veggen, over nett) | Åtte nye fliser og kort i Smartflisa: Neste tog, Bursdager, Billetter, Maskinene, Uka som gikk, Sesongen, Strømpris, Strømbruk «Akkurat nå» | Tor: «Ja lag alle de fem», «legger du de til i SmartFlis også» | «Hjem over nett: åtte nye fliser» |  |
| 29.12.2026 | Alle iPhone- og Mac-apper med innlogging | «Bruk passkey» øverst, «Eller med passord og kode» under, «Skriv koden» etter passordet når kontoen har tofaktor. | Tor: 2FA i alle appene, skisse A (kode + passkey) | grenen `tofaktor` | Bygges 30.12.2026 |
| 29.12.2026 | Gjøreliste iPhone og Mac | Ny side «Tofaktor» under Innstillinger → Kontoer: QR-kode for Proton Authenticator og «Legg til passkey». | Tor: 2FA i alle appene, skisse A (kode + passkey) | grenen `tofaktor` | Bygges 30.12.2026 |
| 29.12.2026 | Gjøreliste og Hjem (nettsidene) | «Bruk passkey» øverst, og «Skriv koden» etter passord eller e-postlenke. | Tor: 2FA i alle appene, skisse A (kode + passkey) | grenen `tofaktor` | Bygges 30.12.2026 |
| 29.12.2026 | Hjem og Handle Android; Brev, Gjøremål, Budsjett og Almanakk Windows | «Skriv koden» etter passordet når kontoen har tofaktor. | Tor: 2FA i alle appene, skisse A (kode + passkey) | grenen `tofaktor` | Bygges 30.12.2026 |
| 29.12.2026 | Budsjett, Møter, Hjem Mac | Avvist innlogging tømmer ikke lenger køen med usendte endringer. | Tor: 2FA i alle appene, skisse A (kode + passkey) | grenen `tofaktor` | Bygges 30.12.2026 |
| 29.12.2026 | Hjemme (veggen, over nett) | Smartflisa: klokere valg, trykk på en linje åpner den, grønt dagsmålkort i stedet for lista over gjort, eget kort for husarbeid, kalenderen live | Se git log «Smartflisa velger klokere»; tilbake med send-rn.py --tilbake |  |  |
| 29.12.2026 | Hjem (veggen på iPad og indre skjerm på iPhone) | Levende tegninger øverst i Smartflisa: 70 motiver for vær, jobb, avtaler og gjøremål, toget med ett skinnestykke per dag til vakt, nedtelling til fest og reise | Tor: «ja push den ut nå. Men lag langt flere motiver enn dette» | «Hjem over nett: levende tegninger» | Lagt ut over nett; av med «Levende tegninger» bak blyanten |
| 29.12.2026 | Hjem (veggen på iPad og indre skjerm på iPhone) | Bilder beskjæres rundt hodene i hver flisform. Nytt valg på Bilder: «Når ikke alle får plass» (Fyll flisa eller Hele bildet) | Tor: «bedre croppet til det formatet de har», «la oss lage begge og så teste» | se git log 29.12 «Hjem: bildene» | Tor valgte «Fyll flisa» som standard kl. 17.36. Bilder som ikke egner seg for størrelsen, hoppes over der |
| 29.12.2026 | Hjem (veggen på iPad og indre skjerm på iPhone) | «Legg til» har appene som ikoner og flisene som bilder (skisse A). Smartflisa er én samlet flis med én del per app (4A). Smartflis låst og åpen er to fliser med felles valgside. Fanene Populære og Min rekkefølge, miniatyren og «Se først» er borte | Tor: «ufattelig rotete», «ikke mulig å se hva som er hva» | se git log 29.12 «Hjem over nett: Legg til» | Lagt ut over nett; tilbake: `send-rn.py --tilbake` |
| 29.12.2026 | Hjem Android 0.4.0 | Ny rad på forsiden i «Vanlig»: «Fliser til iPaden», som åpner den samme siden som på iPhone. Resten av appen er som før | Samme funksjoner på alle plattformene (Tor 2.12.2026). Angre: ta bort `FliserTilIpaden()` i `Skjermer.kt` | `hjem-android` 0.4.0 | Gitt ut på lenken |
| 2026-12-28 | Hjemme iPad og iPhone (over nett) | Smartflisa viser flere kort under hverandre, og har «Fast størrelse» bak blyanten. Alle fliser kan være med. «Legg til» er delt etter app, med valget «Apper» først. Med tastaturet oppe vises bare søkefeltet og treffene, og veggen krympes ikke | Tor: «ja bygg C med knappen», «veldig få fliser den kunne bruke», «ikke lå i noen mapper», «ubrukelig med tastatur oppe» | `python3 .github/scripts/send-rn.py --tilbake` | Over nett |
| 2026-12-28 | Hjemme iPhone (nytt bygg) | Låsen er en vanlig bryter uten finger, og står som han velger | Tor: «Jeg orker ikke måtte bruke tommelen» | raden `hjem.tillatt`, `laas.iphone` = `{"finger": true, "husk": false}` | Nytt bygg |
| 2026-12-28 | Hjemme iPhone og iPad 0.8.0 | Toppmenyen kan ordnes i Rediger og er uten klokke, ett trykk legger til en flis, Angre på flytting og stil, Smartflis, valg per flis for låst vegg og tittel, egne fliser som widget, side for tilganger, bilen med ett trykk, innlogging for Elisabeths egne fliser, «Nylig gjort», Apple Helse | Tor 28.12.2026 («Og ja skissene er gode bygg», «Ja gode skisser»). Menyen angres uten bygg: ta bort `Topp` i `hjem-rn/App.tsx`, så tegner appen sin egen. Resten: `git revert` av commitene «Hjem: …» i 0.8.0 | se git | Til utprøving |
| 2026-12-28 | Hjemme Mac | Egne fliser i menylinja | Tor 28.12.2026. Angres: `git revert` av «Hjem Mac: egne fliser i menylinja» | se git | Til utprøving |
| 2026-12-28 | Hjemme iPhone og iPad | Store profilknapper med tegninger, forklaring ved Besøk når den er av, Spotify-flis, Huskeliste som egen flis, pluss på tomme plasser og størrelsesvalg i React Native-veggen | Tor 28.12.2026 kl. 09.03 og 09.10 («Skissene er gode, bygg det»). Angres: `git revert` av commitene «Hjem: … [bestilt]» fra 28.12 | se git | Til utprøving |
| 2026-12-28 | Hjemme iPhone, iPad og Apple Watch | Klokkeappen og låst fullskjerm er tatt bort | Tor 28.12.2026 kl. 08.59 («bare dropp hele funksjonen») og 09.10 («Besøkmodus er bra nok»). Angres: `git revert` av «Hjem: klokkeåpning og låst fullskjerm ut» | se git | Ferdig |
| 2026-12-28 | Hjemme iPhone og iPad | Kalender, handleliste og beskjed viser aldri halve rader. Brev har tomtekst, «Prøv igjen» og åpner e-posten i Brev. «Kalendere på veggen» er ute av Innstillinger | Feilregisteret. Angres: som over | se git | Ferdig |
| 2026-12-28 | Hjemme iPhone og iPad | React Native-veggen: knapp for Livlig/Tradisjonell på flisene i Rediger | Tor 28.12.2026 kl. 08.55. Angres: `git revert` av commiten «Hjem: Livlig og Tradisjonell» | se git | Prøve |
| 2026-12-28 | Hjemme iPhone og iPad | React Native-veggen: en flis kan maksimeres over hele veggen, med «Minimer» og tilbake av seg selv etter 15 minutter. Knapp, tittel eller hele flisa prøves ut (raden hjem.prove.rn.valg.stor) | Tor 28.12.2026 kl. 09.10. Angres: slett raden hjem.prove.rn, og `git revert` av «Hjem: maksimer en flis» | se git | Prøve |
| 2026-12-28 | Hjemme iPhone og iPad | React Native-veggen: blyant på alle flisene (velg kalendere i Almanakk osv.), og fargede ikoner på appene i «Legg til» | Tor 28.12.2026 kl. 08.04 og 08.07. Angres: `git revert` av commiten «Hjem: innstillinger for flisene» | se git | Prøve |
| 2026-12-28 | Jobb iPhone | FIDO-kunngjøringer: knapper og bokser for å godkjenne skjules aldri av mobilvisningen, og ukvitterte får oransje ramme | Tor kunne ikke godkjenne kunngjøringer i FIDO. Angres: `git revert` av commiten «Jobb iOS: FIDO-kvittering» | se git | Til utprøving |
| 2026-12-28 | Hjemme iPhone og iPad | Nytt valg «React Native (prøve)» for den indre skjermen og for iPaden. Nye fliser: nedtelling med konfetti, egne lister, notat, kjøkkentimer og gjestenett, med dra, størrelse og «Legg til». Vanlig vegg er uendret | Tor: helt nye funksjoner skal kunne komme over nett | se git | Prøve |
| 2026-12-28 | Jobb iPhone | Tog: Sanntid/Trafikk fast øverst, søk som knapp. Søylen på alle nettsidene uten oppdater-knapp og ⋯-meny, Tilbake bare når den gjør noe. Mobilvisning i Innstillinger. Høyst sju sider i sidemenyen, av = bak de tre prikkene. TPO: dra ned i stedet for knapp, «Kalendere» som flytende pille. GTPS: «Velg lok» ved tittelen, «Vis alle» borte | Tor 28.12.2026, skisse av Tog-siden og ja til resten. Angres: `git revert` av commiten «Jobb iOS: færre knapper» | se git | Bygges |
| 2026-12-27 | Hjemme veggskjerm | Fargede fliser, klokkelinje i stedet for topp- og bunnlinje, nytt standardoppsett når nær | Tor 27.12.2026, godkjent skisse. Angres: `git revert` av commiten «Hjem: fargerik vegg» | se git | Til utprøving |
| 2026-12-27 | Hjemme iPad, iPhone og klokke | Klokkeapp med komplikasjon som åpner veggen; «Lås opp»/«Lås nå» øverst på veggen | Tor 27.12.2026, skisse A. Angres: `git revert` av commiten «Hjem: klokkeapp» | se git | Til utprøving |
| 2026-12-27 | Hjemme iPad | Profiler på veggen (Tor og Elisabeth) med egne fliser. Bytte med liten knapp, fast linje eller flis, valgt i Innstillinger | Tor 27.12.2026. Angres: `git revert` av commiten «Hjem iPad: profiler» | se git | Til utprøving |
| 2026-12-27 | Lokal KI iPhone/Mac | Start er tom (ferdige jobber, «Vis 3 andre» og «Lag egen» borte; Del-arket har dem fortsatt). Tilbake fra en samtale går til oversikten. Tastaturet legges ned ved trykk utenfor og ved sending, og nye svar holder seg over det | Tor 27.12.2026. Angres: `git revert` av commiten «Lokal KI (ny1): tom start …» | se git | Venter på skissesvar |
| 2026-12-26 | Brev Windows | Magasin: lista alltid til venstre og e-posten til høyre under én blå topp, tettere rader, ingen «← Innboks». Sol/måne-knapp for lys og mørk modus i alle vinduer. Knappen for ny versjon er et symbol i knapperaden øverst til høyre. PDF åpnes i eget vindu med sider, zoom, søk, kopiering, Skriv ut og Lagre – aldri i nettleseren (PDFium) | Tor 26.12.2026, skisse: «bygge det slik skissen viser». Angres: `git revert` av commiten «Brev Windows: lista til venstre …» | brev-windows | Bygges |
| 2026-12-26 | Brev Windows | Én rad per samtale med antallet ved tiden (også din egen videresending til deg selv). Arkiver, Slett og Flytt på en åpen e-post åpner ikke neste e-post («likt som Arkiver.»). Ingen lyd ved sending. All HTML-e-post snus i mørk modus, så svart skrift blir lys. | Feilregisteret 26.12.2026 (Tor: «Ja sett i gang med å fikse og bygge resten nå»). Angres: `git revert` av commitene «Brev Windows: …» 26.12 | brev-windows | Bygges |
| 2026-12-25 | Almanakk iPhone | «E-post» (fylt, konvolutt) ved siden av «Del lenke» og «Kopier» i Finn et tidspunkt: åpner et ferdig utkast til de inviterte, samme tekst som på Mac. Ingenting sendes automatisk | Tor 25.12.2026, skisse 2 («2 ok»). Angres: `git revert` av commiten «Almanakk iOS 0.13.89» | iOS 0.13.89 / Mac 0.11.81 | Bygges |
| 2026-12-25 | Brev iPhone | VIP og demp samtalen: valg i menyen ved langt trykk og i leserens valg, stjerne og overstreket bjelle i lista, postkassa «VIP» under Festet i ☰ og «Innboks ⌄», angre-boble | Tor valgte skisse 3A (som Mac). Angres: `git revert` av commiten | iOS 0.268 | Bygges |
| 2026-12-25 | Ro iPhone | Fokus: «+» er tatt ut av søylen. En stor, fylt knapp «Nytt nettsted» står nederst på selve siden og åpner samme ark som før. Teksten i tom liste følger knappen, og angreboblen ligger over den. Mac er uendret (verktøylinja), så utgavene er ulike her: feilen og søylen finnes bare på iPhone. Unntak fra regelen om egne linjer; bruker `safeAreaBar`, som designsjekken ikke teller | «+» ble stående øverst i søylen på Duo; Tor valgte skisse 1B. Angres: `git revert` av commiten «Ro iOS 0.1.18» | iOS 0.1.18 | Bygges |
| 2026-12-25 | Ro iPhone/Mac og Safari-menyen | Mac: valgte dager er fylte, og detaljsidene har grupperte kort. Angreboblen har avrundede hjørner i stedet for kapsel, og ved stor skrift står knappene under teksten (også boblene i Safari). Den blokkerte siden ruller knappene fri av boblen. Banner eller linje i Safari når endringen ikke er lagret i appen ennå | Funn fra etterkontrollen 25.12.2026. Skisse ikke vist (feilretting). Angres: `git revert` av commiten | 0.1.17 | Bygges |
| 2026-12-25 | Løft iPhone 0.4.17 | Rulleposisjonen i Fremgang og Senteret settes med en gang etter oppstart. Stor skrift: grafen ved styrkescoren ligger under tallet, rutinene viser alle øvelsene, og det er luft mellom øvelsesbildet og navnet. Hjelpeteksten i navnefeltet på nytt apparat er nå «Apparatnavn» | Funn fra etterkontrollen (Tor: «Ok la oss bare fikse alle»). Ingen ny skjerm. Angres: `git revert` av commiten «Løft iOS 0.4.17» | iOS 0.4.17 | Bygges |
| 2026-12-25 | Jobb iPhone og klokke | Oransje appfarge (var systemblå). Synlig tilbakepil øverst i søylen på sidene bak «Mer». Widgeter, live-aktivitet og klokke forkorter lange stedsnavn i stedet for prikker. Stor skrift: ATC-tallene brytes ikke, «Ta bilde»/«Velg bilde» stables, bokas navn i kildearket brytes | Feilregisteret 25.12.2026 (Tor: fiks alle; farge og pil valgte han kl. 09.20). Angres: `git revert` av commiten «Jobb 0.4.57» | iOS 0.4.57 | Bygges |
| 2026-12-25 | Budsjett iPhone/Mac | «Over tid»: samlet linje som standard, bryter «Samlet, Fem største», forklaring under grafen (før: «Vis hver kategori for seg»). Stor skrift: regnearket vokser ikke over xLarge. Kategorinavn høyst 24 tegn. Angrepila i «Framover» også når måneden har ekte fordeling. 50 øre rundes likt på alle skjermene. Innboksmerket tegnes på nytt når tallet endres | Feilregisteret 25.12.2026; Tor valgte graf (1 A+B) og stor skrift (2b) kl. 09.20. Angres: `git revert` av commiten «Budsjett iOS 0.4.27» | iOS 0.4.27 / Mac 1.0.33 | Bygges |
| 2026-12-25 | Felles kode: Handle, Spill/Pausespill, kalenderen i Almanakk og Brev | Handle: tettere rader på iPhone (52 i stedet for 74 høy), knappene i banneret under hverandre ved stor skrift, «Hvem bruker denne enheten» bare én gang, lange varenavn brytes på nettsiden. Spill på Mac: spillet skyves ikke ut av vinduet av en beskjed, og rutene og tastene i Ordet krymper når vinduet er lavt. Stor skrift: angre-boblen får egen plass under spillet, og beskjeden i Ordet flytter ikke brettet. Kalenderen: Ja/Kanskje/Nei og endringsforslag vises ikke på kollegaers møter; kalendervalget står på én linje; Mac: det tomme feltet ved datoraden er borte, været under datoen i smale kolonner, «Ny hendelse» på egen linje når den ikke får plass | Feilregisteret 25.12.2026 (Tor: «Ok la oss bare fikse alle»; tettere rader valgte han kl. 09.20, 4A). Ingen ny skjerm. Angres: `git revert` av commiten «Felles: feilregisteret 25.12» | se git | Bygges |
| 2026-12-25 | Gjøreliste iPhone, Mac og nettsiden | Lysere grønn tekst i mørk modus; tydelig tekst i grå knapper; stor skrift uten noe utenfor kanten (Venter, sortering, topp, Lagt bort); «Ny oppgave» brytes over flere linjer; vedlegg under hverandre; ringeknapp i den åpne oppgaven med navn og nummer på hver sin linje; rundet angre-boble i appens farge; «Velg dato»; sorteringen og Pausespill-arket har lukkeknapp; ny forklaring av dagsmålet | Funn fra skjermbilderunden 25.12.2026 (Tor: rett i løpet av natten). Ingen ny skjerm. Angres: `git revert` av commiten «Gjøreliste 1.6.34» | iOS 1.6.34 / Mac 1.2.27 | Bygges |
| 2026-12-25 | Ro iPhone/Mac og Safari-menyen | Feilbanneret skyver innholdet ned og har kryss. «+» nederst i søylen. Lange nettstednavn står som første rad (tittelen «Nettsted»). Dagene i to rader ved stor skrift, og siste dag kan ikke slås av; samme Fra og Til er hele døgnet. Svart tekst på «Åpne Innstillinger» i mørk modus, vanlig tekstfarge på Indre skjerm. I Safari-menyen legger valget seg under teksten når det ikke får plass, og Fjern-linja brytes. Adressen må ha punktum | Funn fra skjermbilderunden 25.12 (Tor: rett i løpet av natten). Ingen ny skjerm. Angres: `git revert` av commiten | Ro 0.1.16 (93d6ad7c) | Bygges |
| 2026-12-25 | Møter Mac | En lang møtetittel står hel øverst også på Mac (opptaket og den klassiske møtevisningen), som på iPhone | Rettet: tittelen var borte der etter forrige endring. Angres: `git revert` av commiten | Mac 0.4.61 | Bygges |
| 25.12.2026 | Løft iPhone | Rulleposisjonen huskes per fane; feilbanneret har norske setninger; «+12 på 14 dager»; egen hviletekst når coachen er av; YouTube-søket bare når øvelsen ikke har video; tekst som brøt midt i ord eller ble til prikker brytes eller stables nå (stor skrift), korte hjelpetekster i feltene | Kodegjennomgang og skjermbilder 25.12 (Tor: rett i løpet av natten). Ingen ny skjerm | Løft iOS 0.4.16 | Angre: git revert av commitene «Løft iOS 0.4.16» |
| 2026-12-25 | Regnskap iPhone/Mac | Fakturautkast (B): kolonnene følger det lengste tallet, og beskrivelsen står over tallene ved store beløp eller stor skrift. Blå brikker i Salg, brikken på Arbeidsbordet, beskrivelsen i søknader og arrangementnavnet brytes over flere linjer. Kurstavla på Mac kan rulles loddrett. Tomt Utlegg sier «Ingen utlegg registrert». Norsk dato i «Les selv», riktig entall («1 dag»), ingen prikker i «Føres som» | Funn fra skjermbildegjennomgangen 25.12 (Tor: rett i løpet av natten). Lest i kode, ikke sett på bilde. Ingen ny skjerm. Angres: `git revert` av commiten | Regnskap iOS 2.50 / Mac 1.1.104 | Bygges |
| 2026-12-25 | Møter iPhone/Mac og artefakten | Tekst som ble kuttet, brytes nå. En lang møtetittel står hel øverst i innholdet, og linja heter «Møte», «Opptak» eller «Spør». Knappen «Oppdater hovedpunktene nå» heter «Oppdater». Knapper går på to rader når de ikke får plass. Søppelbøtta på dokument er grå. Indigo tekst er lysere i mørk modus. Mac-opptakstripa viser bare saksnummeret | Funn fra skjermbilderunden 25.12 (Tor: rett i løpet av natten). Ingen ny skjerm. Angres: `git revert` av commiten | se git | Bygges |
| 25.12.2026 | Hjem (iPhone, Mac, nettside) | Rettinger fra feilregisteret: Huset under hverandre på smal skjerm, synlige skyer i lys modus, svart strek hvit i mørk modus, synlig tegneflate (hjelpeteksten under er borte), navn foran feltene på sparemål, tettere rader, farget «Logg inn», veggvisningen i én kolonne på telefon, «Prøv igjen»-knapp på feilsidene, «og N til», flerdagshendelser på alle dagene | Tor 25.12: rett i løpet av natten | Hjem 0.3.28 / Mac 1.0.27 | Angre: git revert av commiten «Hjem 0.3.28» |
| 2026-12-25 | Spill iPhone/Mac og Pausespill i Gjøreliste | Angre-boble etter «Nytt» (2048, Minesveiper) og «Bytt alle»; «Nytt» i Sudoku før brettet er løst; Ordet-tastaturet skjules når spillet er ferdig, beskjeden står der «Dagens ord» står; tastaturbrett og beskjeder har fast plass; stor skrift kan rulles; grå knapper er tydelige; lysere grønn tekst i mørk modus; større tekst på Mac; navn, engelske og stygge ord er aldri dagens ord | 24 funn fra skjermbilderunden 25.12.2026 (Tor: rett i løpet av natten). Ingen ny skjerm. Angres: `git revert` av commiten | se git | Bygges |
| 2026-12-25 | Almanakk iPhone/Mac og kalenderen i Brev | Skjermbildefunn: Ja/Kanskje/Nei er blå før du har svart; grå sky i værsymbolene i lys modus; ⚠-knappen for TPO i søylen med tall; «Vis alle» som symbol; uten overskriften «Kalender» i skjemaet; hele tittelen i innholdet i Dupliser og Finn et tidspunkt; dato og klokkeslett på hver sin linje; knapp «Slå på varsler»; ett «Dupliser» i høyreklikkmenyen på Mac; større tekst i panelet på Mac; notatet som lesbar tekst i skjemaet; synlig minusknapp på deltakere | Tor 25.12.2026 kl. 02:29 (rett i løpet av natten). Ingen ny skjerm. Angres: `git revert` av commitene | Almanakk iOS 0.13.86 / Mac 0.11.79 | Bygges |
| 2026-12-25 | Brev Windows | «Sender · Angre» i egen boble over den vanlige; ny regel er av fra start; linja «Henter vedlegget» i skrivevinduet; «Sendes til …» før «Sendt til …» på Fiken-kortet; teksten i en e-post vises før bildene er hentet | Funn fra kodegjennomgangen 25.12.2026 (Tor: rett i løpet av natten). Ingen ny skjerm. Angres: `git revert` av commitene | se git | Bygges |
| 2026-12-25 | Almanakk iPhone/Mac og kalenderen i Brev | «Flytt til i morgen» heter «Flytt til dagen etter» (det var det den gjorde), med angre-boble. Andres jobbkalendere: bare Åpne i menyen, og de kan ikke flyttes, redigeres eller slettes på Mac. En ufullstendig deltakeradresse gir oransje linje i skjemaet | Tor 25.12.2026 kl. 02:29 (rett feilregisteret i løpet av natten). Skisse ikke vist (feilretting). Angres: `git revert` av commiten | Almanakk iOS 0.13.85 / Mac 0.11.78, Brev iOS 0.261 / Mac 0.218 | Bygges |
| 2026-12-25 | Regnskap iPhone/Mac og «Betal i Fiken» i Brev | Kreditnota: oransje linje, og Bokfør er sperret til «Før den som en regning likevel». Brev: banner når PDF-en, «Å betale» eller viderefaktureringen ikke gikk | Tor 25.12.2026 kl. 02:29 (rett feilregisteret i løpet av natten). Skisse ikke vist (feilretting). Angres: `git revert` av commiten | Regnskap iOS 2.49 / Mac 1.1.103, Brev iOS 0.261 / Mac 0.218 | Bygges |
| 2026-12-25 | Brev iPhone | «Prøv igjen» i skrivevinduet når e-posten du videresender ikke ble hentet | Tor 25.12.2026 kl. 02:29 (rett feilregisteret i løpet av natten). Skisse ikke vist (feilretting). Angres: `git revert` av commiten | iOS 0.261 | Bygges |
| 2026-12-25 | Gjøreliste iPhone, Handle iPhone | Banner når telefonen ikke kan ringe deg fordi posisjonen ikke står på «Alltid» (høyst én gang i døgnet) | Tor 25.12.2026 kl. 02:29 (rett feilregisteret i løpet av natten). Skisse ikke vist (feilretting). Angres: `git revert` av commiten | Gjøreliste iOS 1.6.33 / Mac 1.2.26, Handle iOS 1.2.11 | Bygges |
| 2026-12-25 | Almanakk iPhone/Mac og kalenderen i Brev | «Sett» på det oransje kortet «Ny info i e-post fra …» kvitterer det ut uten å åpne det, med «Angre» i kortet | Tor 23.12: «jeg må kunne kvittere ut disse». Angres: `git revert` av commiten | se git | Bygges |
| 25.12.2026 | Handle (iPhone, Mac; lista også i Hjem og Gjøreliste) | Rettinger fra skjermbildegjennomgangen: lista blir stående med «Du er logget ut» og «Logg inn» øverst (iPhone); farget «Logg inn»-knapp; mørkere grønn på fylte knapper i Handle; lange navn bryter i brikker og angre-boble; hel skillelinje; «Prøv igjen» sender avvist endring på nytt; «Åpne Innstillinger» i posisjonsbanneret; større tekst på Mac; navnet under varen ved de største skriftstørrelsene | Tor 25.12: rett funnene i natt | se git | Angre: git revert av commiten «Handle 1.2.12» |
| 2026-12-24 | Gjøreliste (alle utgaver) | Plakaten: fridager og feriemodus skjuler gjøremålene bak en grønn plakat (app, widgeter, klokke, Mac, nettside). «Ring meg»-oppgaver synes på den | Tor 24.12.2026, skisse A. Angres: `git revert` av commiten | se git | Bygges |
| 2026-12-23 | Ny1 iPhone/Mac (tom reserve) | Ny, tom app som ligger klar til Tors neste app: én rolig startskjerm, midlertidig gråblått ikon. Skisse ikke vist | Tor 23.12.2026: «Kan vi ha en tom iphone app for meg også da kanskje». Angres: `git revert` av commiten | 0.1.0 | Venter på App Store Connect |
| 23.12.2026 | Ro | Mac-app for Safari (ro-mac/) og bryteren «Hopp over sponsorinnslag» (iPhone og Mac) | Tor: «ja» til skissen | 0.1.14 | Angre: git revert av commiten «Ro 0.1.14» |
| 23.12.2026 | Ro | Fire valg under «Hopp over sponsorinnslag»: intro, avslutning, egenreklame, «lik og abonner» (av som standard) | Tor: «ja» | 0.1.15 | Angre: git revert av commiten «Ro 0.1.15» |
| 2026-12-23 | Brev iPhone | E-poster vises i avsenderens skriftstørrelse (iOS forstørrer ikke lenger selv), og teksten står stille når siden åpnes | Tor 23.12.2026 kl. 15:21: «Tekst raser og fyker over alt før den lander». Angres: `git revert` av commiten | iOS 0.259 | Klar for opplasting |
| 2026-12-23 | Almanakk iPhone/Mac, Brev iPhone/Mac, Jobb | Rettet: lange navn skjøv dagrutene i måneden bredere (ujevne kolonner, tekst inn i nabodagen), og klokkeslettet på Mac ble «09…». Ingen designendring | Tor 23.12.2026: «Almanakk på MacOS er jo totalt busted». Angres: `git revert` av commiten | Almanakk iOS 0.13.83 / Mac 0.11.76, Brev iOS 0.258 / Mac 0.215 | Klar for opplasting |
| 2026-12-23 | Brev iPhone/Mac | Hele e-postsiden vises i ett, ferdig fra første bilde. Eldre e-poster funnet etterpå venter bak «↑ N eldre» | Tor 23.12.2026 kl. 13:21: «jeg kan se boblene forme og teksten flyte på plass». Angres: `git revert` av commiten | iOS 0.257 / Mac 0.214 | Klar for opplasting |
| 2026-12-23 | Brev iPhone/Mac | E-posten er ferdig ryddet og målt før den åpnes, så teksten ikke flytter seg. Bilder trykket inne i e-posten kan sveipes ned (iPhone) | Tor 23.12.2026 kl. 10:31: «jeg kan se at den blir bygget live … det går ikke». Angres: `git revert` av commiten | iOS 0.254–0.255 / Mac 0.211–0.212 | Klar for opplasting |
| 2026-12-23 | Brev iPhone/Mac | E-posten er ferdig ryddet og målt før den åpnes, så teksten ikke flytter seg. Bilder trykket inne i e-posten kan sveipes ned (iPhone) | Tor 23.12.2026 kl. 10:31: «jeg kan se at den blir bygget live … det går ikke». Angres: `git revert` av commiten | iOS 0.254 / Mac 0.211 | Klar for opplasting |
| 2026-12-23 | Almanakk iPhone/Mac og kalenderen i Brev iPhone/Mac | Vakter som begynner før 04:00 er nattebånd fra dagen før. Resten av søndagsvakta vises ikke på mandag, med valg for å vise den (avkortet eller hele teksten; skravert, lysere eller vanlig). Dobbeltturer slutter tidlig den siste dagen, med valg. Almanakk iPhone: «I dag» er en flytende knapp når dagen ikke synes, med valg om å ha den i søylen | Tor 23.12.2026 kl. 10:59–11:11. Angres: valgene i Innstillinger, eller `git revert` av commiten | Almanakk iOS 0.13.82 / Mac 0.11.75, Brev iOS 0.256 / Mac 0.213 | Klar for opplasting |
| 2026-12-23 | Kalenderen i Almanakk og Brev iPhone | Kveld og Natt står litt lenger til venstre enn i går, så også «Natt» får plass på søndager | Tor 23.12.2026. Angres: `git revert` av commiten | Almanakk iOS 0.13.82, Brev iOS 0.256 | Klar for opplasting |
| 2026-12-23 | Brev iPhone/Mac | Søket, resten av gjennomgangen: teksten rundt treffet eller «I vedlegg: filnavn» i forhåndsvisningslinja (V4), «uten Gmail ↻» ved antallet når noe ikke svarte (e-postkopien bare når «Søk i vedlegg» er på), antallet på egen linje når det er trangt, eldre treff hentes ved rulling, nylige søk viser navn, fjernes ett og ett med sveip og lagres ikke lenger halvskrevne, egne mapper med i «Alle mapper», `-ord`/`har:`/`før:`/`etter:`/`vedlegg:` | Tor 23.12.2026 («sett en opus agent til å fikse feilene»). Valgene V1 og V3–V7 er tatt av hovedchatten, skisse ikke vist. Angres: `git revert` av commiten. Bare utdraget: la `utdrag:` være nil i `InboxView.swift` og `MessageListView.swift` | iOS 0.252 / Mac 0.209 | Klar for opplasting |
| 2026-12-23 | Brev iPhone/Mac | Søket: feltet står fast over lista, forslagene blir stående når han ruller, binders for «Søk i vedlegg» (av), ingen sendte fra Innboks, «Til: …» på egne e-poster, kontaktene øverst og sortert etter kontakt, ingen svarte striper, ingen vill animasjon, tett bakgrunn bak «Innboks», og «Søker her og i arkivet» under tittelen mens det søkes. Leseren: mottaker og dato uten linjeskift, og samtalen blir stående på riktig e-post | Tor 22.–23.12.2026 kl. 23:56–00:08, skjermbilder. Skisse ikke vist (feilretting). Angres: `git revert` av commiten | iOS 0.250 / Mac 0.207 | Klar for opplasting |
| 2026-12-22 | Brev iPhone/Mac | Innstillinger: ny seksjon «Søk i e-postkopien» under «Søk», med «Skann kode» (iPhone), status, bryter og «Fjern». Treff inne i gamle vedlegg vises som vanlige rader | Tor 22.12.2026 kl. 23:08: «Tailscale installert på iOS og visning». Skisse ikke vist. Angres: «Fjern» i Innstillinger, eller `git revert` av commiten | iOS 0.249 / Mac 0.206 | Klar for opplasting |
| 2026-12-22 | Kalenderen i Almanakk og Brev iPhone | Måneden går under søylen helt ut til kanten, med bryteren «Måneden helt ut til kanten» i Innstillinger. Kveld og Natt står litt lenger til venstre, så «Kveld» får plass på søndager | Tor 22.12.2026, skissen «Forslag». Angres: bryteren, eller `git revert` av commiten | Almanakk iOS 0.13.81, Brev iOS 0.247 | Klar for opplasting |
| 2026-12-22 | Mat Android (ny app) | Ny matlogg i samme stil som Symptomer: I dag, Kalender, Mønstre og Innstillinger, tre ikoner og fem nye temaer i `elisabeth-felles`. Symptomer og 75 Hard ser like ut til hun velger noe annet | Tor 22.12.2026, skissene han godkjente. Angres: `git revert` av commiten | Mat Android 0.1.0 | Bygd, ikke i Play |
| 2026-12-22 | Mat iPhone (ny app) | I dag, Skriv, Bilde, Skann, Som før, Måltid, Mål og Uka etter skissene. Avvikene står i `mat-ios/DESIGN.md` | Tor 22.12.2026: «Bygg skissene og gjør klar for publish». Angres: `git revert` av commiten | 0.1.0 | Klar for opplasting |
| 2026-12-22 | Spill iPhone/Mac (ny app) og Gjøreliste iPhone/Mac | Ny app med bare spillene. Samme forside og spill som «Pausespill» i Gjøreliste; på den indre skjermen og Mac står lista til venstre og spillet til høyre. Appen åpner der han var. Hver app har sin egen fremgang. Ingenting er endret i utseendet i Gjøreliste, og Ordet beholder sitt eget tastatur | Tor 22.12.2026 kl. 15:29: «Lag en egen spill app som er dedikert kun til spillene som er den som «eier» felleskoden som de andre henter spill fra». Kl. 15:30: «Nei da bygg uten iPhone tastatur». Angres: `git revert` av commiten | Spill 1.0.0 | Ny |
| 2026-12-22 | Almanakk Mac | Hurtigvalget av kalender (Privat, Jobb, Kasserer, «Andre») står under tekstfeltet i «Ny hendelse» og i menylinja, som i skjemaet på iPhone | Tor 21.12.2026. Angres: `git revert` av commiten | 0.11.73 | Klar for opplasting |
| 2026-12-22 | Brev Mac | «Fortsett i Regnskap» i «Betal i Fiken», som på iPhone | Likhetsregelen (Tor 2.12.2026); designfila sa «ikke på Mac» fordi Mac-appen ikke fantes. Ikke bestilt særskilt. Angres: `git revert` av commiten | 0.204 | Klar for opplasting |
| 2026-12-22 | Brev og Regnskap iPhone/Mac (føringssiden) | Oransje linje når kontonummeret på fakturaen er et annet enn leverandøren har i Fiken, eller ugyldig | fe-regnskap-12 i feilregisteret. Angres: `git revert` av commiten | Regnskap iOS 2.48 / Mac 1.1.102, Brev iOS 0.246 / Mac 0.204 | Klar for opplasting |
| 2026-12-22 | Kalenderen i Almanakk og Brev iPhone/Mac | Ingen ny flate. Skjemaet husker det som er skrevet hvis appen lukkes, ingen prikker i tekst, notatet i vanlig farge, kort glir inn, «Fjern» på møterom ikke i rødt, knapper med symbol og tekst får aldri tom pille | Feilregisteret (gk-felles-1). Angres: `git revert` av commiten | Almanakk iOS 0.13.79 / Mac 0.11.73, Brev iOS 0.246 / Mac 0.204 | Klar for opplasting |
| 2026-12-22 | Hjem Android og nett | Radene glir til ny plass når noe krysses av, slettes eller legges til, i stedet for å hoppe. E-ink uten bevegelse | Feilregisteret gk-hjem-21: som på iPhone. Angre: `git revert` av commiten | Android 0.3.17 | Android må bygges |
| 2026-12-22 | Hjem Android og nett | Radene glir til ny plass når noe krysses av, slettes eller legges til, i stedet for å hoppe. Android: dra ned for å hente nytt. E-ink uten bevegelse | Feilregisteret gk-hjem-20 og -21: som i de andre utgavene. Angre: `git revert` av commiten | Android 0.3.16 | Android må bygges |
| 2026-12-22 | Ro (Safari) | Ingen ny flate. Dekker to blokkeringer samme nettsted, er det nok å vente én gang; er en av dem uten pusterom, vises den med en gang | Feilregisteret ko-ro-5: han måtte vente to ganger. Angre: `git revert` av commiten | 0.1.12 (utvidelsen 0.1.10) | Klar for opplasting |
| 2026-12-22 | Regnskap iPhone/Mac og Brev iPhone/Mac (føringssiden) | Knappen «Registrer likevel» i feilbanneret når dobbeltsjekken stopper en registrering bare fordi nummeret er likt. Aldri for betaling. Banklinjesiden ser lik ut, men regner mindre for hvert tegn | Avdrag og abonnement med samme nummer ble stoppet (slutt-fiken-9, avgjort 22.12.2026). Angres: `git revert` av commiten | Regnskap iOS 2.47 / Mac 1.1.101, Brev iOS 0.243 / Mac 0.201 | Klar for opplasting |
| 2026-12-22 | Jobb iPhone | Ingen ny flate. «Lok til stamme» fylles ut mens angrefristen går, så det bare er «Send» som står igjen når telefonen låses. Stengte faner lastes etter tur, den som vises først | fe-jobb-4 og yt-jobb-1 i feilregisteret. Angres: `git revert` av commiten | 0.4.50 | Klar for opplasting |
| 2026-12-22 | Møter iPhone/Mac | Ingen ny flate. Åpnes appen igjen etter at den er kastet ut av minnet, står møtet der han sto, ikke på toppen. Mac: Magasin | Tor 13.12.2026: aldri bytt hvor på siden jeg er. Feilregisteret yt-mote-3. Angre: `git revert` av commiten | 0.8.62 / 0.4.59 | Klar for opplasting |
| 2026-12-22 | Gjøreliste Mac | Ingen endring i utseendet. En rad eller «Klar til å trykke» som har fått for liten høyde av lista, blir målt på nytt, så den ikke kuttes i bunnen | Tor 21.12.2026: den grønne boksen var kuttet i bunnen på Mac | denne | Klar for opplasting |
| 2026-12-22 | Gjøreliste (iPhone, Mac, nett) og Hjem (iPhone, Mac) | Ingen ny flate. En henting som avbrytes, gir aldri feilbanner; en lagring som avbrytes, blir liggende i køen eller meldes. Mac: er sidemenyen for smal, står «poeng i dag» under tallet i stedet for å bli kuttet. Nett: linjeskiftene i notatet på «Klar til å trykke» vises | Tor 22.12.2026: avbrudd er ingen feil. Kontroll 22.12.2026 | denne | Klar for opplasting |
| 2026-12-22 | Budsjett iPhone/Mac, Møter iPhone/Mac, Løft iPhone (sluttkontroll) | Ingen ny flate. Budsjett Mac: konto, dato og beløp på et kjøp fra banken er låst, som på iPhone. Møter: er samme PDF markert på to enheter, legges markeringene herfra i «… (markert på Mac)» eller «… (markert på iPhone)» ved siden av, og banneret sier fra | Feil funnet i sluttkontrollen: beløp på delene kunne bli feil, og markeringer ble skrevet over | Budsjett iOS 0.4.14 / Mac 1.0.20, Møter iOS 0.8.61 / Mac 0.4.58, Løft iOS 0.4.14 | Bygget |
| 2026-12-22 | Regnskap iPhone/Mac (Banklinjesiden) | Ingen ny flate. En blå eller grønn linje åpner med bilaget, beskrivelsen og kontoen fra første bilde. «Funnet i e-post og meldinger» vises bare når bilaget mangler eller etter «Bytt». «Leter etter bilag» i stedet for «Ingen bilag valgt» til det er lett. Datoteksten har riktig retning. Avbrudd gir aldri banner | Linja sto som funnet, men siden lette på nytt | Regnskap iOS 2.46 / Mac 1.1.100 | Gjelder |
| 2026-12-22 | Møter iPhone/Mac/artefakt | Like utgaver. Mac: blyant på PDF-radene åpner PDF-en for markering (marker, understrek, skriv). Artefakten: «Ferdig forberedt», «Lag sammendrag på nytt», «Spør om møtet», «Merk som lest/ulest» og filter per organ. Alle: er en sak tatt opp i to opptak, vises referatet fra begge i stedet for bare det siste | Den faste likhetsregelen (Tor 2.12.2026), og referat som gikk tapt. Ikke bestilt særskilt. Angres: `git revert` av commiten | 0.8.60 / 0.4.57 | Ny (artefakten ikke publisert) |
| 2026-12-22 | Budsjett iPhone/Mac | Like utgaver. Mac: Nettoformue i sidemenyen, nedbetalingsplanen fra Gjeld i Plan, «Undergrupper i Diverse» i inspektøren, oransje linje med «Forny» når banktilgangen går ut. iPhone: Type og «I budsjettet» i kontoens «…»-meny, notat på hver del av en delt transaksjon, «Alle transaksjoner» under Nettoformue | Den faste likhetsregelen (Tor 2.12.2026); alt fantes i den andre utgaven. Ikke bestilt særskilt. Angres: `git revert` av commiten | 0.4.13 / 1.0.19 | Ny |
| 2026-12-22 | Gjøreliste (iPhone, Mac, nett, widgeter) og Brev | Ingen skjerm endret. Dagsmålet regnes nå ut fra det som trengs for å bli ajour, fordelt etter dagtype: høyere på kontordager, lavere på tog, helg og jul. Fast hele dagen. Gjelder fra 23.12 | Tor 22.12: «slå på nytt dagsmål». Angre: `"modell": "gammel"` i config `dagsmal-knotter` | Bare databasen | Gjelder |
| 2026-12-22 | Regnskap iPhone/Mac (og Fiken-siden i Brev) | Ingen ny flate. Banneret som alt finnes på føringssiden og Fiken-siden, sier fra når samme regning er registrert eller betalt fra før, og stopper den | Samme regning kunne registreres og betales to ganger | Regnskap iOS 2.45 / Mac 1.1.99 | Gjelder |
| 2026-12-22 | Regnskap iPhone/Mac | Ingen ny flate. Synlige feilrettinger: banneret «Fikk ikke lett etter banklinja …» når Fiken ikke svarer på føringssiden, og «Les selv»-lista viser feilen i stedet for «Telefonen har lest alt» | Feil ble skjult (kontroll 22.12, runde tre) | Regnskap iOS 2.42 / Mac 1.1.96 | Gjelder |
| 2026-12-22 | Brev iPhone/Mac, Almanakk iPhone/Mac (kontroll runde to) | Ingen skjerm endret. Synlig oppførsel: varsel for heldagshendelser sier «I morgen» eller dagen når varselet kommer før, ikke alltid «I dag»; kalendervarsler fra Brev følger varselet på hendelsen («Ingen» gir ingen); utsatt e-post er fortsatt utsatt etter Angre; «Send nå» og «Rediger» i Utboks sjekker serveren først | Feil funnet i kontrollen 22.12, ikke bestilt av Tor | commiten «Kontroll 22.12 runde to: Brev og Almanakk» | Inne |
| 2026-12-22 | Gjøreliste (iPhone, Mac, nett) | «Gjort» viser de siste 60 dagene, med «Vis eldre» under (samme knapp som «Vis 5 til»; «Vis færre» når alt er vist). Det uten dato står helt til slutt under «Uten dato». Søket finner fortsatt alt | Tor bestilte det 22.12.2026. Angre: `git revert` av commiten | 1.6.14 / 1.2.14 | Ny |
| 2026-12-22 | Regnskap iPhone/Mac (Superføring) | Flisen «Vipps fra nettsiden» blir stående når en overføring til Arrangementer venter, også når alle linjene er ført, med teksten «Overføringen til Arrangementer venter. Trykk og prøv igjen.» | Inntektene var ført, men uten flisen fantes det ingen vei til å prøve overføringen igjen (kontroll 22.12) | Regnskap iOS 2.41 / Mac 1.1.95 | Gjelder |
| 2026-12-22 | Regnskap iPhone/Mac (Kurs) | Tilbakestilt: «Feil kurs»-banneret på kursraden, den øverste seksjonen på kurssiden og radene der er røde igjen, som i skissen Tor godkjente 12.12.2026 | Kodegjennomgangen 21.12 gjorde dem oransje uten å spørre, og DESIGN-kurs-salg.md sier rødt med vilje | 2.40 / 1.1.94 | Tilbakestilt |
| 2026-12-22 | Hjem (iPhone, Mac, nett), Gjøreliste (iPhone, Mac) | Hjem: et gjøremål som krysses av får angre-boble nederst («… er krysset av · Angre», 6 sekunder) som beskjeder og listerader; avkryssingen sendes først når boblen er borte. Mac: «Oppdaterer …» vises bare når Tor selv trykker Oppdater. Gjøreliste: kilden på et gjøremål fra en e-post har «Åpne i Brev» (Gmail i nettleseren bare når Brev mangler); Fiken-telleren heter «Åpne Regnskap» og åpner Regnskap også på Mac. Nettsiden viser den lagrede lista med en gang ved åpning. | Gjennomgangene «en vanlig dag» og ytelse 22.12.2026 (fl-hjem-01, fl-gjoreliste-01/-02, yt-hjem-2, yt-gjoreliste-11). Angres: `git revert` commitene | (denne) | Ny |
| 2026-12-22 | Gjøreliste (iPhone, Mac, nett) | Rettinger fra gjennomgangene 22.12 som synes: angre-boblen etter sveip/dra/varselknapp sier «Lagt bort: noen dager.»; ukevisningen viser «+N» når en dag har flere enn tre hendelser, og trykk på dagen viser alt den dagen med hele teksten under uka; «Prøv igjen» i feilbanneret står bare når det finnes noe å prøve; «Gi til» bruker KnappEtikett. Nett: trykk på et valgt forslag i «Claude foreslår» angrer det, synlig ✕ for å forkaste, uka rundt datoen Claude foreslår, tegn og emoji tatt bort fra knappene (Behold, Godta, Ring, Fortell mer, Ferdig, Angre), stokke-knappen er et tegnet symbol. iPhone husker rulleposisjon, «Vis 5 til» og valgt liste. Poengtoppen og feiringen er ikke rørt. | Feil- og ytelsesgjennomgangene 22.12.2026 (Tor: gjennomganger retter). Angres: `git revert` commiten | (denne) | Ny |
| 2026-12-22 | Regnskap iPhone/Mac (Innboks) | Bilag fra «Nytt bilag» skrives til enheten før opplasting og slettes først når Fiken har tatt imot dem. Det som ikke kom opp (uten nett, tidsavbrudd, avvist) står øverst i Innboks under «Ikke lastet opp ennå (N)»: navn, oransje statuslinje («Venter på nett», «Usikkert om det kom fram til Fiken» eller Fikens grunn) og knappene «Prøv igjen» og «Slett» (Angre i boblen). Køen prøver selv ved oppstart og når appen kommer fram. Ingen ny skjerm; seksjonen vises bare når noe venter. | Gjennomgangen «en vanlig dag» 22.12 (fl-regnskap-01): et bilde tatt uten dekning fantes bare i minnet og var borte når opplastingen feilet. Tors regel: det han lager skal aldri kunne gå tapt. Angres med `git revert` av commiten. | (Regnskap iOS 2.38 / Mac 1.1.92) | Aktiv |
| 2026-12-21 | Alle (sjekker, ingen skjerm endret) | `feil-sjekk.py --nye` stopper pushen på nye linjer med knappe-pillen, kø-kasteren og tre prikker skrevet i tekst som vises; `felles/` har egen grunnlinje i designsjekken (59); feil-grunnlinja kan bare synke. Ellipse-regelen presisert i IOS-DESIGNREGLER punkt 6. | Tor 21.12.2026: «Ok hvis du anbefaler det» (rapporten feilregister-analyse). Angre: `git revert` av commiten | (denne) | Inne |
| 2026-12-21 | Regnskap Mac (Magasin) | Skisse 5B: en rad med små brikker rett under Magasin-toppen (Vipps fra nettsiden, Bilag uten betaling, Fest på ført kjøp, Kontroll mot banksaldo, Klare bilag, Godkjenn utbetalinger, Kvittering ettersendes) med tallet når noe venter; trykk åpner samme visning som flisen i Superføring. Tannhjulet på Arbeidsbord og Kurstavle, og Regnskap → Innstillinger (⌘,) åpner samme side. Faste skriftstørrelser i Magasin-toppen og MacSkrift byttet til tekststiler. | Tor valgte skisse 5B («brikker under toppen med tall når noe venter + tannhjul»), kodegjennomgangen 21.12 (gk-regnskap-3-07, 3-08, 3-19). Angres: `git revert` commiten | (denne) | Ny |
| 2026-12-21 | Møter iOS/Mac/artefakt | Kodegjennomgangen 21.12: feil vises som banner øverst (tjeneste, feilkode, Prøv igjen, lagret i app_feil) i stedet for rød tekst i opptak, møteliste, Spør, KI-ark, import, innlogging, nytt møte, saksliste og program; artefakten likt. KI-venting som spinnende ring i indigo + svaret spretter inn. Opptak: synlig søppelbøtte på «Andre opptak», Stopp i den røde stripa (Mac) med samme bekreftelse som opptaksskjermen, referatet oppdelt som på møtesiden, transkripsjonen følger bunnen når du står der. Dokumenter i saken har søppelbøtte. Logg ut spør bare når noe ikke er sendt (skissevalg 1 A). Appen husker fane og møte. Serifskriften følger tekststørrelsen på iPhone. Artefakten: tegnede ikoner i Politikk. | Tor 21.12.2026: «Rett funnene fra kodegjennomgangen 21.12 …» (ctx gk-retting-2026-12-21). Angres: `git revert` commiten | (denne) | Ny |
| 2026-12-21 | Gjøreliste (iPhone, Mac, nett) | Høyre rute/oppgavearket redesignet: knappene under tittelen, notatet lesbart, «Fra …»-linje, detaljer som korte rader; Prioritet som Dempet/Normal/Hevet (Viktig for meg / Kan vente slått sammen); «Legg bort til en dato» og Stryk bare i ⋯. Venter: korte rader, «Vis mer», «Ikke purr». Gi til lager utkast i Brev. Pausespill (felles/Pausespill). Mac: sidemenyen viser to prosjekter, Esc fjerner valget, kortene velges ikke sammen med raden over. | Tor 21.12.2026, skisser godkjent («Ellers er skissen god», «Ja bygg dette med skissene») | (fylles inn ved push) | Bygget |
| 20.12.2026 | Møter iOS/Mac | Magasin på iPhone (av som standard, valg i Innstillinger) og varsler (møtestart, nye sakspapirer) slått sammen fra forslagsgrenene. Nytt: widget «Neste møte» (iPhone), Snarveier og Spotlight (iPhone og Mac), markering i PDF/bilder i forhåndsvisningen (iPhone). | Tor: ja til grenene og bestilte widget, Snarveier/Spotlight og markering. Angres: `git revert` commitene | (denne) | Ny |
| 20.12.2026 | Møter iOS/Mac/artefakt | Synlig søppelbøtte på dokumentradene (møtet og Magasin, angre-boble som sveipet); programbrikker og Magasin-brikker brytes i stedet for å kuttes med ellipse; artefakten viser opplastingsfeil i et feilbanner øverst med Prøv igjen, lagret i app_feil. | Designgjennomgang 20.12.2026 pkt. 4, 7 og 8. Angres: `git revert` commiten | (denne) | Ny |
| 20.12.2026 | Hjem iOS/Mac | Ingen tekstkutt: angre-bobla bryter lange navn over flere linjer; lys- og mediarader i Huset (Mac) bryter i stedet for å kutte; «Endre …» heter «Endre». Grunnlinja for kutt i hjem-ios 5 → 0. | Designgjennomgangen 20.12.2026 (aldri ellipser). Angres: `git revert` commiten | (denne) | Ny |
| 20.12.2026 | Hjem iOS/Mac | Sparemål på Mac har synlige knapper for Endre (blyant) og Slett (søppelbøtte) i tillegg til dobbeltklikk og høyreklikk; sletting gir angre-boble. «Tøm» på tegneflata (iPhone og Mac) gir angre-boble. | Designgjennomgangen 20.12.2026. Angres: `git revert` commiten | (denne) | Ny |
| 20.12.2026 | Møter iOS/Mac | Feilpopupene «Fikk ikke lastet opp dokumentet» og «Kunne ikke åpne dokumentet» er et oransje feilbanner øverst (tjeneste, feilkode, Prøv igjen, ×, lagres i app_feil). «Legg til dokument» er én felles funksjon (Dokumentopplasting.swift) i møtet, saken og Magasin. iPhone: Innstillinger bak tannhjul i møtelista (samme side som ⌘, på Mac) med Logg ut og OpenAI-nøkkelen – Logg ut er ute av filtermenyen, nøkkel-popupen er borte. | Designgjennomgang 20.12.2026 (ctx designgj-moter pkt. 1–3, 9). Angres: `git revert` commiten | (denne) | Ny |
| 20.12.2026 | Brev Windows | Magasin på Windows, skisse godkjent av Tor 20.12.2026, bryter i Innstillinger: ingen venstremeny, mørkeblå topp med postkassen i serif som meny, lista over hele bredden, åpnet e-post fyller vinduet med «← Innboks». Standard; Klassisk (tre kolonner) velges i Innstillinger → Generelt → Design. | Tor: «lag magasin for brev på Windows med en settings toggle for å skru den av igjen». Angres: bryteren i Innstillinger, eller `git revert` commiten | (denne) | Ny |
| 20.12.2026 | Hjem iOS/Mac | Popupen «Noe gikk galt» med OK er byttet ut med et feilbanner øverst: tjeneste, feilkode, tekst, «Prøv igjen» og ×. Feilen lagres i `app_feil`. | Designgjennomgangen 20.12.2026 (regel 7b, Tor 13.12.2026). Angres: `git revert` commiten | (denne) | Ny |
| 20.12.2026 | Hjem Mac | Wi-Fi-vakt: rad øverst i menylinjevinduet (gul med «Bytt» når Mac-en ikke er på 6 GHz og 6 GHz er sterkt tilgjengelig, grå på 6 GHz), macOS-varsel med «Bytt nett», brytere «Varsle når Mac-en ikke er på 6 GHz» og «Start Hjem ved innlogging» i Innstillinger → Generelt. | Tor godkjente skissen («God ide … vent med å bygge til senere i kveld»). Angres: `git revert` commiten | (denne) | Ny |
| 18.12.2026 | Almanakk iOS 0.13.59 / Mac 0.11.57, Jobb iOS 0.4.32 | Vakter med endring i TPO får et kort med Før/Nå og Godta/Avvis (Godta gir TPO-tidene og navnet Tidlig/Kveld/Natt, eller sletter vakta ved fri/930). Avviste endringer samles i Jobb under «Avvist – til planavdelingen» med Kopier og Tøm. Slett-knapp i søylen på hendelseskortet; sletting fra dagslista går rett til månedsvisningen. | Tor godkjente skissen («Ja bygg») og ba om Slett i søylen og månedsvisning etter sletting. Angres: `git revert` commiten | (denne) | Inne |
| 17.12.2026 | Regnskap iOS/Mac | Kurs som er sendt, står under Ferdige kurs selv når nye kvitteringer kommer; de står grått som «Kom etter sending» inne på kurset (skisse B). Bilag fra banklinja og «Fest på ført kjøp» åpnes i samme visning med beløpsrammen som fra Innboks. | Tor valgte skisse B; «to funksjoner for å se bilag hvorav bare en har grønn boks». Angres: `git revert` commiten | (denne) | Inne |
| 17.12.2026 | Regnskap iOS 2.24 / Mac 1.1.75 | Ventehjulet (Venter i felles/Regnskap) sier hva appen gjør og hvor den henter fra («Henter vedlegget fra Fiken», «Gjør vedlegget om til bilder», «Leter etter beløpet på 2 sider»), og viser sekundene når et steg tar lenger enn det pleier. «Henter …» uten forklaring er borte. | Tor: «jeg må ha en tydeligere forklaring på hva jeg venter på». Angres: `git revert` commiten | (denne) | Inne |
| 15.12.2026 | Gjøreliste iOS 1.5.53 | Kjede-menyen (Søppel o.l.): kjedene står på linje øverst – den andre kjeden hoppet ned når den første fikk bonuslinja. | Tor: «designet blir litt buggy når jeg trykker på knapp nr2». Angres: `git revert` commiten | (denne) | Inne |
| 15.12.2026 | Gjøreliste iOS 1.5.52 / Mac 1.1.43 | Kjedene: flere trykk på samme steg legger seg i hver sin runde, og et nytt trykk på et annet steg fyller den eldste runden som mangler det. Hver full linje gir bonus (4/3/3/2 trykk = 2 bonuser). Kortet viser den eldste runden som ikke er fylt. | Tor ba om det. Angres: `git revert` commiten | (denne) | Inne |
| 15.12.2026 | Gjøreliste iOS 1.5.50 / Mac 1.1.41 | Stegene i kjedene (Oppvask o.l.): sperren på 1,5 s mellom trykk er fjernet – hvert trykk teller med en gang. | Tor: «la meg spamme knappen om jeg vil». Angres: `git revert` commiten | (denne) | Inne |
| 15.12.2026 | Gjøreliste iOS 1.5.49 / Mac | Gjort, Ikke nå/Hent tilbake, ⋯ og Hev/Demp: egen tekst + symbol (ikke Label) og fast høyde, så knappene ikke kan bli høye sirkler uten tekst. Samme utseende som før ellers. | Tor: «For fjerde gang ber jeg deg fikse denne designbuggen på knappene» – ViewThatFits i 1.5.48 var ikke nok. Angres: `git revert` commiten | (denne) | Inne |
| 15.12.2026 | Regnskap iOS 2.3 / Mac 1.1.54 | Sendingsvakt: banner med Prøv igjen når en faktura ikke ble sendt, er uvisst (appen lukket/krasjet) eller linjene ikke ble fakturert | Tor: «ordentlig feilmelding … og mulighet til å sende på nytt, også hvis appen da skulle lukkes eller krasje» | (denne) | Inne |
| 15.12.2026 | Regnskap iOS 2.2 / Mac 1.1.53 | Send faktura: sammendrag, avvik først, tette rader for linjer i orden; «Før du sender» med «Ingen middag» o.l.; alltid tilbake til oversikten etter sending | Tor: «hvis jeg må lete opp tredve linjer for å sjekke at alle står på 100% er det veldig tungvindt» / «krysse av på om det ikke er noen middag» – skisse godkjent | (denne) | Inne |
| 15.12.2026 | Regnskap iOS 2.1 / Mac 1.1.52 | Knappene Bruk, Ikke aktuell og Aldri kurs i «Legg til»-arket viser tekst og symbol i vanlig størrelse (ikke Label, låst størrelse) | Tor: «Skulle ikke du fikse denne designbuggen …?» – rettingen i 1.98 virket ikke, knappene var fortsatt høye piller med bare symbol | (denne) | Inne |
| 15.12.2026 | Gjøreliste iOS/Mac/nettside | «Siden sist»: oppgavene som ga poengene står som grønne, avkryssede rader øverst i lista og klapper sammen én og én. | Tor ville se nøyaktig hvilke oppgaver poengene kom fra (valgte skisse B). Angres: `git revert` commiten | (denne) | Ny |
| 15.12.2026 | Løft iOS 0.3.0 (samme versjon) | Tommel opp/ned til høyre for «Se video» i «Usikker»; trykk igjen angrer. | Tor ba om å vurdere videoene så Claude finner bedre. Angres: `git revert` commiten | (denne) | Ny |
| 15.12.2026 | Løft iOS 0.3.0 (samme versjon) | «Se video»-knapp under det store bildet i «Usikker» og et lite ▶︎ i øvelseslista på apparat-siden; åpner en kort YouTube-video med bare øvelsen. | Tor ba om videolenker til øvelsene, gjerne korte og rett på sak. Angres: `git revert` commiten | (denne) | Ny |
| 15.12.2026 | Løft iOS 0.3.0 (samme versjon) | Øvelsesbilder i Hevy-stil: øverst i fokusmodus (140 pt, trykk åpner «Usikker» med stort bilde), små bilder i «Resten av økta» og på apparat-siden. | Tor sendte ti bilder han laget i Gemini (Hevy-stil) etter skissene av illustrasjonsstiler. Angres: `git revert` commiten | (denne) | Ny |
| 15.12.2026 | Løft iOS 0.3.0 (samme versjon) | Senteret: «Legg til selv» og redigerbar apparat-side, «Program fra PT». I dag: linja «Fra Helse». Dagsform: «Apple sier» og «Programmet fra PT». | Tor 15.12.2026: legg inn apparater manuelt, bruk readiness og Helse, PT-program som alternativ, gjøremål med live synk. Angres: `git revert` commiten | (denne) | Ny |
| 15.12.2026 | Løft iOS 0.3.0 | Låseskjerm og Dynamic Island under økta (skisse v2), Spotify-kort i fokusmodus, supersett (knapper A1/A2 øverst, strek i lista, valg bak prikkene). | Tor 15.12.2026: «bygg supersett(?), spotify, låseskjerm istedenfor» og «bare bygg det» til supersett-skissen. Angres: `git revert` commiten | (denne) | Ny |
| 15.12.2026 | Løft iOS 0.2.0 + ny Apple Watch-app | Klokka (skisse v2 skjerm 3): øvelse, sett og kg, reps telt av klokka, puls, hvile, «Sett ferdig» med dobbeltknip. iPhonen starter økta på klokka, og hvilen styres av pulsen når klokka er med. Ingen endring i iPhone-skjermene. | Tor 15.12.2026: «lag aw nå». Angres: `git revert` commiten | (denne) | Ny |
| 15.12.2026 | Løft iOS 0.1.0 (ny app) | Ny iPhone-app for Tor: I dag (kroppskart som stort felt øverst, rolige tider på senteret, Start), dagsform-ark, fokusmodus i økta med alltid lyttende coach, «Usikker»-ark, Økt ferdig med oransje resultatkort og styrkescore, Senteret med kamera, Venner med kudos, Fremgang. Mørk, oransje = handling, mint = kroppen, lilla = coachen. **Unntak fra designreglene punkt 3:** stort felt øverst på forsiden (kroppskartet), godkjent av Tor 15.12.2026 («enig i heroboks»). | Tor valgte tegnet skisse v2 og skrev «bygg» 15.12.2026 kl. 00:57. Angres: `git revert` commiten, eller slett `loft-ios/` | (denne) | Ny |
| 14.12.2026 | Møter iOS 0.8.38 / Mac 0.4.36 / artefakten | Ny fane «Politikk» (temaer, kilder, din linje, spørsmål, Brukt i møter), arket «Ny kilde», «Din politikk» i saken. Ingen etablerte skjermer endret, bortsett fra én ny seksjon i saken og én ny knapp i fanelinja/verktøylinja. | Tor 14.12.2026: vil forme sin politikk fra artikler han leser og bruke den i møtene; valgte den tegnede skissen («ja bygg Politikk»). | (denne) | Ny. Angres med `git revert`; tabellene `politikk_*` kan stå. |
| 13.12.2026 | Regnskap (Mac) | Arket «Beløpet i bilaget» og «Ny kontakt» på kjøpssiden har fast størrelse på Mac (var tomme). iPhone og Brev: ingen synlig endring. | Tor 13.12.2026: skjermbilde, «fiks og push» | `git revert` på commiten |
| 13.12.2026 | Jobb iOS 0.4.29 (Android 0.1.8 uendret i bruk) | GTPS: stripa øverst og «Mobilvisning»-pillen borte; «Velg lok» (systemets ark med søk) og «Vis alle» i søylen, bryteren «Mobilvisning» under «Flere valg». FIDO: «Drakt av/på»-pillen borte, bryteren «Mobilvisning i FIDO» under «Flere valg». Dagsverk: langt trykk på et tog gir Apples valgark i stedet for skallets egen meny. Vanlig TOPAS: «Skall»-pillen borte, «Kompakt visning» øverst i søylen, «Til start» går til skallet | Tor sa Ja i Skisser til valg 13.12.2026 (2026-12-07-gj-b25-09 og 2026-12-07-gj-b27-04): skriptenes egne knapper brøt med søylen og tok plass fra kartet. Angres: `git revert` commiten (skriptene og Swift-koden går tilbake sammen) | (denne) | Ny |
| 13.12.2026 | Regnskap iOS 1.71 / Mac 1.1.22, Brev iOS 0.183 / Mac 0.139 | Fila på kjøpssiden og i «Betal i Fiken» (`FilVisning`) viser EHF/XML som lesbar faktura (Fra, Fakturanr., Dato, Forfall, KID, linjer, Uten mva, Mva, «Sum å betale», «Vis rå fil») og har «Del» øverst i søylen – samme visning som bilag fra Fiken. EHF-leseren/visningen og `.soyleTopp`/`.soyleBunn` flyttet til felles/Regnskap; `HentetBilagVisning` slått sammen med `FilVisning` | Skisse «Del-knapp og lesbar EHF-faktura også her» (Ja i Skisser til valg 13.12.2026). Angres: `git revert` commiten | (denne) | Ny |
| 13.12.2026 | Møter iOS 0.8.35 (Mac 0.4.33 uendret utseende) | iPhone-møtesiden: «Mine notater» er den delte `MoteNotater` (hovedpunkter øverst, egne notater sammenfoldet under), og ny seksjon «Det som ble sagt» rett under sakslista (referatet av møtet + én utfoldbar rad per sak med referatpunkter og tidspunkt) | Skisse 2026-12-12-gj-38, Tor svarte Ja i «Skisser til valg» 13.12 («ok fiks fra dokument»). Angres: `git revert` commiten | (denne) | Aktiv |
| 13.12.2026 | Almanakk iOS | Almanakks egen nøkkelring-gruppe (`58JTXHRBED.no.sparhell.almanakk`) står først i `keychain-access-groups`, før den delte. Ingen synlig endring; gamle innlogginger finnes fortsatt | Tor sa Ja til «Innloggingen lagres i Almanakks egen nøkkelring» i Skisser til valg 13.12.2026 (2026-12-07-gj-b03-07), som designreglene punkt 7. Angres: `git revert` commiten (fjern linja i Almanakk.entitlements) | (denne) | Ny |
| 13.12.2026 | Budsjett iOS | Kontoer: grå fotnote under «Nettoformue» – «Uten 1 skjult konto» / «Uten N skjulte kontoer» – når noe er skjult; trykk åpner lista «Skjulte kontoer» (samme side som i Innstillinger). Mac uendret (viser ingen nettoformue-sum) | Tor sa Ja til skissen «Nettoformue sier fra når en konto er skjult» i Skisser til valg 13.12.2026 (2026-12-07-gj-b14-07). Angres: `git revert` commiten (footer og `visSkjulte` i KontoerView.swift) | (denne) | Ny |
| 13.12.2026 | Brev iOS 0.184 + Mac 0.140 | Tre skisser Tor sa Ja til i «Skisser til valg»: (1) Utboks: «Send nå» er ikke helt sveip, vises ikke på sendte, og spør først på en planlagt e-post («Send nå i stedet for <tid>» / Avbryt), iPhone og Mac; (2) «Lag regel»: Claude kalles ikke ved åpning, første rad er «Spør Claude om et mønster», iPhone og Mac; (3) Mac: ⌘Z (Rediger → Angre) angrer arkiver/slett/«Ikke spam» som boblen (tekst først i tekstfelt), boblens tekst brytes, «Mer» ved Google-dokumentet heter «Flere valg» | Tor 13.12.2026: «ok fiks fra dokument» (gj-b11-08, gj-b11-10, gj-27). Unngår å sende planlagt e-post ved et uhell, at e-posten sendes til Claude uten at du ber om det, og kuttet tekst. Angres: `git revert` commiten | (denne) | Ny |
| 13.12.2026 | Brev for Windows (steg 3) | Skriving bygget uten skisse (Tor: «bygg ferdig» mens han var borte): blå «Ny e-post» øverst i venstre kolonne; skrivevindu som eget vindu (Send blå først i knapperaden, Legg ved, fet/kursiv/lister/lenke, Forkast med søppelbøtte til høyre; Fra/Til/Kopi/Blindkopi med navnebobler og forslag; vedlegg som kort; sitatet foldet til «Vis sitert tekst» med «Fjern sitat»; gul linje «Send likevel / Legg ved» ved «vedlagt» uten vedlegg); kladder lagres av seg selv og står i Kladd; «Sender · Angre» i bobla (5/10/20/30 s i Generelt); Utboks i venstre kolonne bare når noe venter; Svar (blå, med pil for «Svar alle») og Videresend i leseren; samtalen som kort; Ctrl+K kommandosenter; dobbeltklikk åpner e-posten i eget vindu; signatur per konto (Innstillinger → Kontoer → Signatur); lista husker plassen og flytter seg aldri ved henting | Spark-punkt 2, 5 og 11 og steg 3 i planen. Hver del angres for seg: skrivevinduet `Views/Skrivevindu.*` + `Views/Adressefelt.cs`; kommandosenteret `Views/HovedSide.Kommandoer.cs` og `Kommandoflate` i `HovedSide.xaml`; samtalekort `ByggKort()` i `Views/Leser.xaml.cs`; eget vindu `Views/Lesevindu.cs`; plassen i lista `Views/HovedSide.Rulling.cs` og `ItemsStackPanel` i `HovedSide.xaml`. Alt samlet: `git revert` commiten | (denne) | Ny |
| 13.12.2026 | Brev for Windows | Brevs blå i stedet for Windows' aksentfarge (App.xaml); feilbanner øverst i vinduet i stedet for feilboksen; renset forhåndsvisning i lista; «Legg til konto» foreslår `mail.<domene>` | Tor så første beta 13.12: oransje aksent, «![logo](https://…)» i lista, feil server foreslått; regelen om feilbanner i stedet for bokser. Angres: `git revert` commiten | (denne) | Ny |
| 13.12.2026 | Regnskap (Mac 1.1) | Nytt alternativt design «Magasin» på Mac: mørk topp med året, segmentknapper, Arbeidsbord (strømmen av banklinjer + linja med bilaget) og kurstavle. Bryter i verktøylinja og ⇧⌘M; klassisk er standard. Ingen endring på iPhone. | Tor 13.12.2026: «La oss kalle dette for vår magasin-design … så tester vi det en ukes tid» | Slett `regnskap-mac/RegnskapMac/MacMagasin.swift` og bryteren i `MacHoved.swift`/`MacKommandoer.swift` |
| 13.12.2026 | Regnskap (Mac 1.0.3, iPhone 1.49) | Mac: vinduet starter mindre (1180 × 680, var større enn skjermen og skjøv innholdet under vindusknappene og tittelen), beløpssjekk-arket og «Ny kontakt» har størrelse, tallfeltene viser ikke plassholderen som etikett («Antall 1 200»), og overskriften heter «Alt er klart» uten «bare sveip». iPhone: ingen synlig endring. | Tor 13.12.2026: skjermbilder, «litt bugs» | `git revert` på commiten |
| 13.12.2026 | Brev Mac 0.132 | Nytt alternativt design «Magasin» å teste, med bryter i verktøylinja (⇧⌘M): ingen venstremeny (postkassene i «Innboks ⌄»), mørkeblå topp med dag, antall og poeng, emner og dato-skiller i serif, åpnet e-post fyller vinduet (⌘[ tilbake). Klassisk er standard og uendret | Tor valgte tegnet skisse v3 13.12 (rader etter dato, ikke fliser eller typegrupper). Angres: bytt tilbake med knappen, eller `git revert` commiten | (denne) | Ny |
| 12.12.2026 | Regnskap (Mac 1.0.2) | Mac: flisene på forsiden i to kolonner, arkene har fast størrelse (Fiken-innloggingen var tom), liten tekst er 12 pt. iPhone 1.48: ingen synlig endring. | Tor 12.12.2026: tomt innloggingsark (skjermbilde) og «ta ett trinn til» | `git revert` på commiten |
| 12.12.2026 | Regnskap (Mac 1.0, ny) | Mac-utgave av Regnskap: de samme skjermene i et Mac-vindu med sidemeny (fem deler med merker, innloggingene nederst), bilaget åpent ved siden av føringen, banklinjene stående til venstre i delen Regnskap, og hurtigtaster (⌘1–5, ⌘R, ⌘↩, ⌘→). iPhone: ingen synlig endring – skjermene bruker broer (`Plattform.swift`) i stedet for iPhone-navnene direkte. | Tor 12.12.2026: «Bygg en god versjon av Regnskap for macos», skisse godkjent | Slett `regnskap-mac/` og `.github/workflows/regnskap-mac.yml`; iPhone-endringene er nøytrale og kan stå |
| 12.12.2026 | Almanakk iOS 0.13.32 + Mac 0.11.32 (og Brevs kalender) | Søylen: «I dag» er kalendersymbolet (`calendar`) i stedet for teksten; Kalendere og «+» har høy prioritet og står alltid i søylen (hurtigknappene for sett går til «…» først). «Del» på en hendelse (kortet, langt trykk i måneden, Mac-panelet) sender en kalenderfil «Tittel.ics» (tittel, start, slutt, sted, notat) i stedet for tekst | Designvalg fra feiljakten 12.12: Tor krysset «Ja, gjør dette» på punkt 2 og 3. Angres: `git revert` commiten | (denne) | Aktiv |
| 12.12.2026 | Gjøreliste iOS 1.5.29, Mac 1.1.23 | «Viktig» (stjerna) på radene er grønn i stedet for oransje (Mac og iPhone). Mac: Gjøreliste i Del-menyen (nytt mål GjorelisteMacDel, no.sparhell.gjoreliste.del) med lite «Ny oppgave»-ark og grå lenkerad, samme kø som iPhone | Designvalg fra feiljakten 12.12: Tor krysset «Ja, gjør dette» på punkt 4 og 5 | (denne) | Ny |
| 12.12.2026 | Jobb iOS 0.4.24 | Fanen Dagsverk har systemets tall (`.badge`) og app-ikonet et merke med antallet sirkulærer og dagsverk som må kvitteres i TOPAS; forsvinner når alt er kvittert. Kvitteringsbanneret i Dagsverk står som før | Tor 12.12: «OK til … det du foreslår i Jobb» etter skissen. Angres: `git revert` commiten | (runde 3) | Aktiv |
| 12.12.2026 | Møter iOS 0.8.30, Mac 0.4.28, artefakten | Møtelista viser «organ · kl. HH:MM» også kl. 12; bare organet for heldagsmøter (nytt felt `mote_moter.heldag`). Bryteren «Hele dagen» i «Nytt møte»/«Endre møtet». Artefakten får «kl.» foran tiden | Tor 12.12 kl. 21.52: «OK til tidspunkter i Møter-appen» (feiljakt gj-b29-10). Angres: `git revert` commiten; kolonnen `heldag` kan stå | (runde 3) | Aktiv |
| 12.12.2026 | Regnskap 1.38 | Kurssiden: merker i stedet for store hakerader øverst, «Finn» åpner forslagslista (kalenderbrikker, fargede grunner, Bruk / Ikke aktuell, rød «Avvist av deg»), «Ferdig»-lista og regelteksten fjernet | Tor valgte skissene 12.12 («Lag den og bruk rød»). Angres: `git revert` commiten (KursForslag.swift, endringene i KursView) | (denne) | Aktiv |
| 12.12.2026 | Regnskap 1.37, Brev 0.168 | Nøkkel «Aritma-innlogging» på Fiken-siden + automatisk utfylling hos Aritma | Tor: Aritma ber om brukernavn, passord og SMS hver gang, og passordforslag virker ikke inne i appen | (denne) | Gjort |
| 12.12.2026 | Brev iOS 0.167 | Flytt fra flere kontoer viser «Finnes ikke i alle kontoene» i stedet for «Bare <konto>». Velges en mappe som mangler i en konto, kommer en valgboks: «Opprett mappa i <konto> og flytt alle N», «Flytt bare de M som har mappa», «Avbryt» | Tor 12.12: ba om boks med opprett/flytt-der-de-finnes/avbryt. Angres: `git revert` commiten. En opprettet mappe slettes ikke ved angre | (runde 3) | Aktiv |
| 12.12.2026 | Gjøreliste iOS 1.5.24 | Skisse 8: «Gjøreliste» i systemets Del-ark (nytt mål GjorelisteDel, no.sparhell.gjoreliste.del): lite ark med forhåndsutfylt tittel og grå lenkerad; lenken havner under «Hvor kommer dette fra». Oppgaven lages når appen åpnes neste gang. Bilder: bare filnavnet i notatet | Tor valgte skissen 12.12. Angres: `git revert` commiten (fjerner målet fra pbxproj, mappa GjorelisteDel/ og `hentDelte()`) | (runde 3) | Aktiv |
| 12.12.2026 | Brev iOS 0.166 | Rettelse til skisse 9: Flytt i velgemodus med e-post fra flere kontoer viser «Alle kontoene» øverst i mappelista og flytter alle valgte til mappa i sin egen konto med ett trykk; «Bare <konto>» under | Tor 12.12: «Flytt skal ta fra alle kontoene til sine respektive mottakerkontoer». Angres: `git revert` commiten | (runde 3) | Aktiv |
| 12.12.2026 | Jobb iOS 0.4.18 | Skisse 10: «Del» øverst i prikke-menyen når fanen viser en PDF eller et bilde (delingsark: skriv ut, lagre, AirDrop). Dagsverk-kopien sier «Lagret kopi fra … – uten nett» med «Prøv igjen» når hentingen feilet, oransje over ett døgn. «Mer» heter «Flere valg» | Tor valgte skissen 12.12. Angres: `git revert` commiten | (runde 3) | Aktiv |
| 12.12.2026 | Møter iOS 0.8.25 / Mac 0.4.23 / artefaktkilden | Skisse 7: «Endre møtet» i prikke-menyen (tittel, organ, tid, sted – lagres av seg selv), «Arkiver møtet» nederst i arket, og «Arkiverte møter» nederst i møtelista med «Hent tilbake» (ny kolonne `mote_moter.arkivert`). Skisse 4: Magasin på Mac har «Legg til dokument» og tre prikker i verktøylinja, og «Dokumenter» vises også tom. Skisse 12: søket er delt i Møter, Saker, Mine notater, Dokumenter og Opptak og referat (SQL-funksjonen `mote_sok_mer`); møtelista har søkefelt; ⌘F på Mac. «Mer» heter nå «Flere valg» | Tor valgte skissene 12.12 (arkiver i stedet for slett). Angres: `git revert` commiten; kolonnen og SQL-funksjonen kan stå | (runde 3) | Aktiv |
| 12.12.2026 | Almanakk iOS 0.13.29 / Mac 0.11.28 (kortet også i Brev iOS) | Skisse 3: iPhone-hendelseskortet har «Kart» på stedsraden, «Vedlegg» med bobler og trykkbare lenker under notatet. Skisse 11: .ics-filer kan åpnes i Almanakk og fyller ut skjemaet for ny hendelse (ingen deltakere, varsel Ingen). Skisse 13: «Finn et tidspunkt» øverst i Kalendere-arket på iPhone – spørreundersøkelse, ikke møteinnkalling. Holdene og møtet som lages fra en undersøkelse får ingen påminnelse (også på Mac) | Tor valgte skissene 12.12. Angres: `git revert` commiten; kortet ligger i `felles/KalenderSkjermer/EventDetailView.swift` | (runde 3) | Aktiv |
| 12.12.2026 | Gjøreliste iOS 1.5.23 / Mac 1.1.19 / nett | Skisse 5: en gjort eller strøket oppgave har en liten grå «Sett tilbake» til høyre for «Gjort»/«Strøket» (også i langt trykk/høyreklikk i «Gjort i dag» og søketreff); oppgaven blir åpen igjen med boblen «Tilbake i lista.». Gjentakende oppgaver har ikke knappen | Tor valgte skissen 12.12. Angres: `git revert` commiten | (runde 3) | Aktiv |
| 12.12.2026 | Brev iOS 0.165 / Mac 0.120 | Skisse 9 (iPhone): «Velg» øverst i Innboks-menyen, sirkler på radene, og Ferdig/Slett/Lest/Flytt/Arkiver i søylen med én angre-boble («3 arkivert»). Skisse 2 (Mac): høyreklikk → «Flytt til mappe» / «Til innboks», «Flytt»-knapp ved Utsett i leseren, «Til innboks» erstatter «Arkiver» for arkivert e-post | Tor valgte skissene 12.12. Angres: `git revert` commiten (InboxView.swift for skisse 9; MessageListView/ReaderView/BrevMacApp for skisse 2) | (runde 3) | Aktiv |
| 12.12.2026 | Regnskap iOS 1.36 | Skisse 1: Innboks har prikker på Fiken-bilag (Endre navn, Slett) og knappene «Til Fiken»/«Ikke bilag» på e-postvedlegg; fakturautkast i Salg har prikker med «Slett utkastet»; sveip-tekstene er borte. Skisse 6: «Del» øverst i søylen på bilagsvisningene og «Nytt bilag» nederst i søylen i Innboks (bilde/fil → Fiken-innboksen → kjøpssiden) | Tor valgte skissene 12.12 («Mer» som tre prikker). Angres: `git revert` commiten; eller reverter InnboksView/SalgView og slett NyttBilag.swift | (runde 3) | Aktiv |
| 12.12.2026 | Alle apper | Regel: aldri en knapp med teksten «Mer» – ekstra handlinger bak tre prikker med etiketten «Flere valg» (IOS-DESIGNREGLER.md) | Tor 12.12: «det er bare klønete» | – | Aktiv |
| 12.12.2026 | Regnskap iOS 1.35 | EHF-fakturaer og -kreditnotaer vises som en fakturaside (Fra, nr., dato, forfall, KID, linjer, mva, sum) i stedet for rå XML i alle bilagsvisningene; «Vis rå fil» nederst åpner den gamle visningen | Runde 2 av funksjonsgjennomgangen 12.12. Leseren er ikke prøvd mot en ekte EHF-fil. Angres: bytt `BilagFilVisning` tilbake til `Hurtigvisning` de fire stedene og slett `EHFVisning.swift` | (runde 2) | Aktiv |
| 12.12.2026 | Gjøreliste iOS 1.5.22 / Mac 1.1.18 / nett | Lenker i notatet står som grønne rader under notatfeltet (nett: klikkbare i teksten). Innboks-radene har «Åpne Brev»/«Åpne Fiken» til høyre. Mac har toppen «Dagens strekning» (Innstillinger → Lista → Toppen). Valgboks før Logg ut / Legg til konto når endringer ikke er sendt. Nett: møtesak-blokken (sakstype, «Mitt standpunkt») er fjernet | Runde 2 av funksjonsgjennomgangen 12.12; Tor sa ja til å fjerne blokken. Angres: `git revert` commiten; blokken ligger i `briefBlock` i commit 0e724d8 | (runde 2) | Aktiv |
| 12.12.2026 | Jobb iOS 0.4.17 | Er varsler slått av for Jobb, sier valgarket på en stasjon i Tog fra og har «Slå på varsler i Innstillinger» øverst; samme rad i Innstillinger under Live-aktivitet | Runde 2 av funksjonsgjennomgangen 12.12. Angres: `git revert` commiten | (runde 2) | Aktiv |
| 12.12.2026 | Brev iOS 0.164 / Mac 0.119 | iPhone: «Skann dokument» og «Ta bilde» i Legg ved-menyen og i boksen «Ingen vedlegg» (Tor valgte skisse 14). E-postlenker (mailto) åpner skrivevinduet. Mac: «Søk» (⌘F) øverst i menyen Postkasse | Runde 2 av funksjonsgjennomgangen 12.12; mailto er Apples krav for standard e-postapp. Angres: `git revert` commiten, eller fjern radene i `leggVedValg` (ComposeView) og `KameraVedlegg.swift` | (runde 2) | Aktiv |
| 12.12.2026 | Almanakk iOS 0.13.28 / Mac 0.11.27 | iPhone: raden «Logg inn for synk» øverst i Kalendere-arket når innloggingen mangler (krok `topp` i felles CalendarsSheet, Brev sender ingen). Mac: «Skriv ut …» (⌘P) for dag, uke og måned, og «Dupliser …» (⌘D) i Hendelse-menyen | Runde 2 av funksjonsgjennomgangen 12.12 (innlogging skal synes). Angres: `git revert` commiten | (runde 2) | Aktiv |
| 12.12.2026 | Møter iOS 0.8.24 / Mac 0.4.22 / artefaktkilden | «Del notatene mine» og «Skriv ut sakslista med notater» i møtets Mer-meny og i Arkiv på Mac (⌘P), liten deleknapp ved «Mine notater» i saken. Saker uten nummer får aldri et nummer i teksten | Runde 2 av funksjonsgjennomgangen 12.12. Angres: slett `DelNotater.swift` og menyvalgene, eller `git revert` | (runde 2) | Aktiv |
| 12.12.2026 | Møter iOS 0.8.23 / Mac 0.4.21 / artefaktkilden | «Mine notater» i møtet og saken har fet, kursiv og understrek (ny `NotatFelt.swift`): iPhone har Fet/Kursiv/Understrek og «Ferdig» over tastaturet, Mac har ⌘B/⌘I/⌘U og menyen «Format». Feltene vokser med teksten uten intern rulling, og lim inn gir ren tekst. Lagres som markdown i samme felt. Magasin på Mac tar imot filer som dras inn, og små sakskort viser hele tittelen | Bestilt av Tor 9.12, men lå aldri i koden (funksjonsgjennomgangen 12.12). Angres: `git revert` commiten, så er notatfeltene vanlige tekstfelt igjen | (funksjonsgjennomgang 12.12) | Aktiv |
| 12.12.2026 | Jobb iOS 0.4.16 | En fane som ikke fikk lastet (uten nett) viser «Fikk ikke åpnet <side>» med grunnen og «Prøv igjen» i stedet for blank side. Filer nettvinduet ikke kan vise, åpnes i systemets forhåndsvisning | Funksjonsgjennomgangen 12.12: trykk og faner uten svar. Angres: `git revert 8c72790` | 8c72790 | Aktiv |
| 12.12.2026 | Gjøreliste iOS 1.5.21 / Mac 1.1.17 / nett | En gjort eller strøket oppgave åpnet fra søk viser «Gjort»/«Strøket» i stedet for knappene (som på Mac). Mac-søket leter i alle oppgavene og har ⌘F («Søk i oppgavene» i menyen) | Funksjonsgjennomgangen 12.12: ⌘F sto i README, men fantes ikke; gjort oppgave kunne krysses av på nytt. Angres: `git revert 0e724d8` | 0e724d8 | Aktiv |
| 12.12.2026 | Brev Mac 0.118, Almanakk iOS 0.13.27 | Brev kan velges som e-postprogram for e-postlenker på Mac (ingenting endres før Tor velger det i Mail-innstillingene). Almanakk: trykk på dagsoverskriften eller tomrommet i widgeten går til i dag | Funksjonsgjennomgangen 12.12. Angres: `git revert d597ba6` / `b978585` | d597ba6, b978585 | Aktiv |
| 12.12.2026 | Gjøreliste iOS 1.5.20 / Mac 1.1.16 / nett | «Ikke nå» (grå) erstatter «I morgen» i oppgaven, sveip, langt trykk, sorteringsrunden, varselet, nettbrettarket og Mac-menyen. Appen velger selv den roligste dagen blant de neste 2–6 (`ikkeNaaDato()`), datoen vises ikke; boblen sier «Lagt bort.» + Angre. Listene «I morgen» og «Senere» er slått sammen til «Lagt bort» (rad nederst på ytre skjerm når noe er lagt bort), med «Hent tilbake». «Utsett til» heter «Legg bort til en dato» og har bare datovelgeren. Mac: ⇧⌘T borte, «Gjort i dag» er ⌘6 | Tor valgte skisse A 12.12 kl. 12:45: «én knapp Ikke nå, appen henter oppgaven tilbake selv»; liker ikke dag-båser. Angres: hent gjoreliste-ios/, gjoreliste-mac/ og gjoreliste/ fra commit b7cf231 | (denne) | Gjeldende |
| 12.12.2026 | Jobb iOS 0.4.15 | Sirkulærer og togsiden uten egen tittellinje på iPhone: tittelen står i navigasjonslinja («Tog» + nummer), «N publisert» står i filterraden. Android uendret | Rester etter ombyggingen 12.12 (dobbel tittel). Angres: fjern NATIV-grenene i renderSirk/renderTog i Scripts/topas-skall.js | (denne) | Gjeldende |
| 12.12.2026 | Brev iOS 0.162 / Mac 0.117 | «Endre» / «Ferdig» på norsk i Regler, Filtre og Innstillinger (erstatter systemets «Edit»); Mac: ⌘Z gjelder bare «Ikke spam»-boblen igjen, ikke arkiver/slett | Rester etter ombyggingen 12.12. Angres: sett `EditButton()` og `.keyboardShortcut("z")` tilbake | (denne) | Gjeldende |
| 12.12.2026 | Jobb iOS 0.4.14 (skriptet gjelder også Android) | «Sett» heter «Sett» igjen. (1) Tog-fanen: søkefelt «Tognummer» og lista «Dine tog i dag» når ingen tog er valgt. (2) Skjemaraden: «Send Ja» / «Send Nei», iPhone venter 5 s med boblen «Sender Ja om 5 s · Angre» (sender straks hvis appen forlates); Android sender straks som før. (3) Dagsverk: nummeret i navigasjonstittelen, forrige/neste dag i verktøylinja, skallets tittellinje og Oppdater-knapp borte (bare iPhone). TPO: søket er systemets søkefelt, «Logg inn i TPO og hent nå» bare når kopien er over 12 t eller økten er ute. «Prøv igjen» ved feil i skallet | Designgjennomgangen 12.12, skissene 1–3. Tor: «kjør på … så kan jeg heller angre siden». Angres: hent ContentView.swift, WebStore.swift, TPO.swift og Scripts/topas-skall.js fra commit 1080d75 | (denne) | Gjeldende |
| 12.12.2026 | Gjøreliste iOS 1.5.19 / Mac 1.1.15 / nett | Oppgavetitler kuttes aldri – de brytes over så mange linjer de trenger (erstatter «maks to linjer» fra 1.12). Aldri rødt: dagens dato i ukeoversikten er grønn og fet, frist «i dag» grønn og «snart» grå på nettsiden, «Reise» i ukeoversikten grå. Feil rettet: slipp på «Husarbeid»/«Senere i dag» godtas ikke lenger når det ikke gjør noe; nettsiden leser `kind` og `opts` for møtesaker | Tor 12.12: valgte skisse C for titler, «rødfarge er stressende». Angres: hent Views.swift, MacViews.swift og gjoreliste/index.html fra commit cc56345 | (denne) | Gjeldende |
| 12.12.2026 | Brev iOS 0.161 / Mac 0.116 | (1) Send senere-arket heter «Sending»: «Påminn meg hvis ingen svarer» øverst, så «Merk som viktig» og «Be om lesekvittering», så sendetidene; valgt påminnelse står som linje i skrivevinduet. Mac-menyen har samme rekkefølge. (2) Leseren: «Slett» synlig i nederste linje med angre-boble; Svar-ikonet i kortet er samme knapp som nederst; «Svar alle» og «Slett» tatt ut av «…». (3) Regler, filtre, kontoer: Endre-knapp for rekkefølge og sletting, angre-boble, autolagring ved Tilbake, «Lagre» grå når mappe/adresse mangler, konto spør med «Slett kontoen fra Brev». Mac: minus gir angre-boble; arkiver/slett i lista gir angre-boble | Designgjennomgangen 12.12, skissene 1–3. Tor: «kjør på … så kan jeg heller angre siden». Angres: hent ComposeView.swift / MacComposeView.swift (1), MessageDetailView.swift (2), RulesView.swift, RuleBuilderView.swift, SettingsView.swift, MacRules.swift, MacFilters.swift, MessageListView.swift (3) fra commit 843de38 | (denne) | Gjeldende |
| 12.12.2026 | Regnskap 1.33 | (1) Kvitteringer («Ført», «Sendt», «Lagret») er en boble nederst i 6 s i stedet for OK-boks; feil går til feilboksen «Noe gikk galt» med «Lukk». (2) «Alle linjer» på forsiden åpner samme liste som fanen Regnskap (`Banklinjeliste`; `AlleLinjerView` slettet), utfoldet rad har synlig «Ignorer» med angre, fullt sveip fører ikke lenger i Fiken; søk og «Legg til alle klare (N)» finnes nå også i fanen. (3) Kursfaktura: ingen bekreftelse på å lage utkast, «Lag faktura» heter det samme øverst og nederst og går rett til Send faktura (8 → 6 trykk; arket med linjevalg står fortsatt først) | Designgjennomgangen 12.12, skissene 1–3. Tor: «kjør på … så kan jeg heller angre siden». Angres: (1) sett tilbake `.alert(store.melding …)` i RegnskapApp.swift, (2) hent `AlleLinjerView` fra commit 8d4591c og `allowsFullSwipe: true`, (3) sett tilbake `confirmationDialog` i `KursUtkastView` | (denne) | Gjeldende |
| 12.12.2026 | Almanakk iOS 0.13.26 / Mac 0.11.25 (+ Brevs kalender) | (1) Hendelseskortet ved invitasjon: «Invitert av …» og Ja / Kanskje / Nei rett under tittel og tid, dagens andre hendelser alltid under kortet («Samme dag»). (2) iPhone: tidsraden åpner arket «Endre tid» med «30 min senere», «1 t senere», «Dagen etter» og «Lagre ny tid». (3) Kalendere og sett: trykk velger og lukker, «Endre» på raden, «Standardkalender» bare her, konto har «Fjern» som spør først, sletting av sett spør først, Mac sier «Mitt kalendersett» | Designgjennomgangen 12.12, skissene 1–3. Tor: «kjør på … så kan jeg heller angre siden». Går foran vedtakene 2.12 og 10.12 om hendelser over kortet. Angres: hent EventDetailView.swift, MacEventDetail.swift, Svar.swift, EventEditorView.swift, CalendarSettingsView.swift og SettingsView.swift fra commit 7d22cac | (denne) | Gjeldende |
| 12.12.2026 | Møter iOS 0.8.22 / Mac 0.4.20 | (1) Saken: hele tittelen øverst, så «Mitt standpunkt» som knapper (For/Mot/Endring/Usikker/Avstår) med «Hjelp meg ta stilling», «Mine notater», «Dokumenter til saken», resten som før. (2) Møtet: én linje «tid · sted · gjenstår», så sakslista; Sammendrag, Forrige møte, Mine notater, Dokumenter og «Ta opp møtet» under; «Endre program og saker» i søylen. (3) Program og saker: bare «Ferdig», lagres av seg selv, søppelbøtte på hvert punkt med angre-boble | Designgjennomgangen 12.12, skissene 1–3. Tor: «kjør på … så kan jeg heller angre siden». Angres per del: hent SakView.swift, MoteView.swift eller ProgramRedigering.swift fra commit 8304dd4 | (denne) | Gjeldende |
| 12.12.2026 | Jobb iOS 0.4.13 (skriptet gjelder også Android) | Bare regelbrudd: navn i «På jobb» i TPO kuttes ikke; «Sett» heter «Merk som sett»; interne adresser lagres ved Tilbake og koder/telefonnumre ved hver endring; Ja/Nei og toppknappene i skjemaet har 44 pt usynlig trykkflate (utseendet uendret); månedstittel og dagruter i Jobb-kalenderen er ekte knapper | Gjennomgangen 12.12. Prøv at dagrutene i kalenderen svarer som før | (denne) | Gjeldende |
| 12.12.2026 | Gjøreliste iOS 1.5.18 / Mac 1.1.14 | Bare regelbrudd: teksten i angre-boblen brytes i stedet for å kuttes; ► i ukeoversikten er et symbol; oppgaveraden leses som knapp av VoiceOver; DESIGN.md sier 3 sekunder for angre-boblen (Tor 7.12). Nettsiden er uendret (ingen tekst ble endret) | Gjennomgangen 12.12 | (denne) | Gjeldende |
| 12.12.2026 | Alle (regler) | `TORS-SMAK.md`: punkt 9 (handlinger skal synes uten å lete) og 10 (én skjerm, én skisse – ikke lapp på lapp), «bygget skal ligne skissen», fem nye spørsmål i testen. `IOS-DESIGNREGLER.md`: synlig knapp for hver handling, autolagring, lesbar tekst på Mac, og designsjekken teller nå tekst som kuttes (`// kutt-ok` for forhåndsvisninger) | Design- og flytgjennomgangen 12.12: ellipser, gjemte handlinger og stykkevis redesign gikk igjen i klagene 8.–12.12 | (denne) | Gjeldende |
| 12.12.2026 | Regnskap 1.32 | Bare regelbrudd, ingenting flyttet: fem tekster kuttes ikke lenger (Innboks-undertekst, «Legg til alle klare», stegraden); fem valgknapper sier hva som skjer («Send som EHF til …», «Bruk beløpet», «Lag fakturautkastet i Fiken», «Legg til N linjer og kvitter ut», «Registrer N utbetalinger i Fiken»); ✓ ↓ ↑ er symboler | Gjennomgangen 12.12 (Tor: rett rene regelbrudd) | (denne) | Gjeldende |
| 12.12.2026 | Almanakk iOS 0.13.25 / Mac 0.11.24 (+ Brevs kalender) | Bare regelbrudd: sted, kalendernavn, deltakernavn, vedleggsnavn og nabohendelser på hendelseskortet brytes i stedet for å kuttes; Mac-knappene «Slett hendelse», «Fjern kontoen fra denne Macen», «Avlys møteforslaget», «Slett møteforslaget»; feilbokser har «Lukk» i stedet for «OK» | Gjennomgangen 12.12 | (denne) | Gjeldende |
| 12.12.2026 | Brev iOS 0.160 / Mac 0.115 | Bare regelbrudd: 34 tekster kuttes ikke lenger (adresser i kontaktforslag, gjøremålstitler, vedleggsnavn, regelsammendrag, «Ikke sendt: …», «Ingen svar fra …», avsendernavn i leserhodet); «OK» → «Skjul forslaget» på kalenderforslaget, «Fortsett» → «Fortsett å skrive», Mac «Slett» → «Slett kladden»; feilbokser har «Lukk» | Gjennomgangen 12.12. Se på leserhodet ved første bygg: avsendernavnet bryter nå, datoen står fast ved siden av | (denne) | Gjeldende |
| 12.12.2026 | Møter iOS 0.8.21 / Mac 0.4.19 | Bare regelbrudd: dokumentnavn, møtetittel og «organ · kl.» i møtelista kuttes ikke; «Endre program og saker» uten «…»; ● ✓ › er symboler; feilbokser har «Lukk» | Gjennomgangen 12.12 | (denne) | Gjeldende |
| 12.12.2026 | Regnskap (+ felles BokforView) | Kilden til bilaget (hvordan og når det kom til Fiken, opprinnelig e-post) som grå linjer på føringssiden, kurskort, bilag uten betaling og Innboks | Tor: «Jeg må se kilde … hvor og når kom den til meg» | (denne) | Gjeldende |
| 12.12.2026 | Regnskap | Kurssiden: bilag uten betaling fra foreningens kontoer får eget kort (utlegg til personen / finn betalingen / hører ikke til kurset), bilag med banklinje åpner banklinja, «alt er fylt ut» fjernet. Superføring: ny flis «Bilag uten betaling» i «Må letes opp» | Tor: «Hvis alt er fylt ut, kvittering er på plass, hvor er flisen?» – Joe & The Juice 1 726 kr var betalt av Odin selv (skissen – «Ja») | (denne) | Gjeldende |
| 12.12.2026 | Regnskap | Kjøpssiden (VfKjopView): Konto-raden kan trykkes for å bytte konto (internt bilag); fra kurssiden ny seksjon «Viderefakturering» med «Hører ikke til <kurs>et» og «Ikke viderefakturer – foreningen dekker N kr selv» | Tor ville kunne ta Snacks 1 830,80 ut av viderefaktureringen og føre den på en annen konto (skissen – «Ja») | (denne) | Gjeldende |
| 11.12.2026 | Regnskap | Kurs-oversikten: seksjonen «Mangler kvittering» og bunnteksten under «Til faktura» fjernet; hver kursrad har merkelapper for hva som er kommet inn (grønt: Lunsj 2/2, Middag, Hotell 4, Snacks) og hva som mangler (oransje: Middag mangler, «Kvittering mangler: <butikk> N ›» som åpner butikksiden) | Tor: slippe å trykke seg inn for å se hva som har og mangler (skisse A) | (denne) | Gjeldende |
| 11.12.2026 | Brev iOS + Mac | «Gå til EHF-oversikten» flyttet fra bunnen av Fiken-e-posten til knapp øverst i leseren, åpnes i nettleseren i Brev | Tor ba om det | (denne) | Gjort |
| 11.12.2026 | Brev iOS/Mac | Linja «Påminn meg hvis ingen svarer» under teksten på det sendte kortet i samtalen (iPhone) og på raden i Utboks (Mac); viser «Påminner <dag> hvis ingen svarer» når valgt | Tor fant aldri valget under Send senere (skisse A) | (denne) | Gjort |
| 11.12.2026 | Almanakk og Brev (iOS+Mac) | Hendelseskortet får Ja / Kanskje / Nei under deltakerne når du er invitert og ikke arrangør – svarer rett i Google Kalender. Brevs invitasjonsknapper er flyttet til samme felles komponent (`felles/Kalender/Svar.swift`); Brev på Mac får iPhone-utseendet | Tor kunne ikke svare på FU-møtet; valgte Brevs knapper framfor segmentkontroll | (denne) | Gjeldende |
| 11.12.2026 | Regnskap | Kurs: banklinje uten kvittering får tre steg (Før i Fiken uten kvittering → Legg til fakturaen → Be om kvitteringen), ny seksjon «Venter på kvittering» i kursoversikten | Tor: føre, fakturere og følge opp kvitteringen, og kunne spore alle | (denne) | Gjeldende |
| 11.12.2026 | Regnskap | Kursutkast: synlig knapp «Ikke fakturer – foreningen dekker N kr selv» (meny ved flere linjer); hakeradene åpner kjøpet og har kortere undertekst; Send faktura har «Fakturer N %» per linje; Annen viderefakturering: ett utkast = én rad, «Lag ny faktura til …» for linjer som venter | Tor 11.12.2026 (sveip er usynlig, unødvendig tekst, Make 50 %) | 0.94–0.99 | Gjeldende |
| 11.12.2026 | Regnskap | Kurs: «Logg inn med Google» er nå et rødt kort øverst («Kalenderen er ikke lest – kursene under er gjettet») med grunnen og en rød knapp; appen ber om Google-innlogging ved oppstart; linjene under «Klart til faktura» åpner kjøpet med vedlegget | Tor: kalenderen er kritisk, feilen må være mye mer synlig; vil se detaljer og vedlegg | (denne) | Gjeldende |
| 10.12.2026 | Møter (iOS+Mac) | Dokumentradene: større skrift (Mac: tittel 13 pt medium, sammendrag 13 pt, info 12 pt; iPhone: sammendrag 15 pt, info 13 pt), venstrejustert, opptil 4 linjer sammendrag | Tor: «for liten og uleselig tekst» | – | Gjort |
| 10.12.2026 | Almanakk (+ Brevs kalender) | Kalendervalget: «Andre» er nå bare en pil › på samme linje som Privat/Jobb/Kasserer (erstatter egen linje under) | Tor ville ha alt på én linje | – | Aktiv |
| 10.12.2026 | Almanakk (+ Brevs kalender) | Kalendervalget i ny hendelse: får ikke Privat/Jobb/Kasserer/Andre plass på én linje, havner «Andre kalendere ›» på egen linje under | «Andre» ble brukket bokstav for bokstav etter at Kasserer kom med | – | Aktiv |
| 10.12.2026 | Almanakk iOS 0.13.15 + Mac 0.11.15 (og Brevs kalender) | Skjemaet: Kasserer er hurtigvalg ved siden av Privat og Jobb. Rediger fra hendelseskortet ruller ikke lenger ned til bunnen. | Tor: «det scroller alltid ned kortet til bunn og det suger»; trengte Kasserer som hurtigvalg | (denne) | Ny |
| 10.12.2026 | Almanakk iOS 0.13.14 + Mac 0.11.14 (og Brevs kalender, Brev iOS 0.147 / Mac 0.104) | Hendelseskortet: den opprinnelige e-posten vises i hovedkortet (avsender, tid, tekst, vedlegg, «Åpne i Brev») i stedet for notatet når det bare er en kopi av e-posten. På iPhone står alle de andre hendelsene samme dag over og under, ikke bare forrige og neste. | Tor: «Denne må vise meg opprinnelig e-post»; valgte skisse B med «Åpne i Brev», og ville ha alle dagens hendelser i lista | (denne) | Ny |
| 10.12.2026 | Regnskap 0.63 | Innboks: bilag i Fiken-innboksen kan få nytt navn (sveip til høyre eller hold inne → «Endre navn»). Navnet gjelder bare i Regnskap på telefonen. | Tor ville endre navn på bilag; Fiken-API-et kan ikke endre innboksbilag | (denne) | Aktiv |
| 09.12.2026 | Regnskap iOS | 0.56: Innboks – bilag som er ditt eget svar uten vedlegg (Fiken laget PDF av e-posten fordi bilagsadressen var på kopi) får forklaringen «Ditt eget svar uten vedlegg …» og sveip/langt trykk «Slett fra Fiken». Slettingen venter til angre-boblen er borte. | Tor: takkemailen til en innleder dukket opp som bilag; «Gi heller beskjed i Regnskap så jeg kan review» | (denne) | Ny |
| 9.12.2026 | Møter iOS/Mac/artefakt | Kort referat (3–5 punkter med tidspunkt) rett i saken under «Opptak og referat»; tidspunktet åpner transkripsjonen der det ble sagt. Lenken heter «Hele transkripsjonen» når referatet finnes. | Tor valgte skisse B: «poenget med møterappen er sakslisten og notater i hver sak» | (denne) | Ny |
| 09.12.2026 | Møter (iPhone, Mac, artefakt) | Saken: «Kort fortalt» og «Forslag til vedtak» delt i linjer (én setning per linje, «Forslag» med eget merke, korte «Etikett: verdi» som rad). Tabeller i sakspapirene vises som liste i Innstillinger-stil (navn til venstre, øvrige kolonner under, siste kolonne til høyre); «… +» skrives helt ut. | Tor: tabellen var uleselig og «Kort fortalt» en tett tekstblokk; valgte A i skissen | (denne) | Ny |
| 09.12.2026 | Regnskap iOS | 0.54: Annen viderefakturering – sveip «Fjern» åpner valgboks uten tittel og tekst: «Fjern kjøpet fra denne fakturaen» (linja flyttes til «Venter til neste faktura», kan tas med igjen) og «Fjern kjøpet fra all viderefakturering» (rød, Angre-boble). | Tor: boksen hadde for mye tekst og for korte knapper; knappene skal si hva som skjer; sa ja til skissen | (denne) | Ny |
| 09.12.2026 | Regnskap iOS | 0.53: Annen viderefakturering – trykk på en linje åpner kjøpet: beskrivelse, beløp, når/hvorfra betalt, konto, leverandør, hvem det faktureres til, bilaget og «Åpne kjøpet i Fiken». | Tor: «Jeg må kunne trykke på de for å faktisk se hva de er»; sa ja til skissen | (denne) | Ny |
| 09.12.2026 | Regnskap iOS | 0.52: Annen viderefakturering – sveip «Ikke viderefakturer» tar linja ut med en gang med Angre-boble nederst (ingen bekreftelsesboks); bunnteksten sier at en linje som bare ikke skal på denne fakturaen, tas bort med haken i Lag faktura. | Tor: sveipet bort Office til Thomas, fikk en boks han trykket bort uten å lese, og visste ikke om linja var borte for godt | (denne) | Ny |
| 09.12.2026 | Regnskap iOS | 0.51: Søknad – beløpet appen fant ved hvert vedlegg, «Sjekket», ny Sum-seksjon (flyttet Sum fra Linjer); vedlegget åpnes med grønn ramme rundt beløpet og flytende hake + Endre som følger zoom | Tor: «Her må jeg mye lettere kunne verifisere summen»; valgte skissen | (denne) | Ny |
| 09.12.2026 | Brev iOS/Mac | iOS 0.140 / Mac 0.99: utvidet navneboble viser hele adressen på egen linje (aldri forkortet), domenet halvfett; «undefined»/«null» fjernes fra navn i e-posten | Tor: «Tor undefined» fra LinkedIn, og domenet var skjult («notifica…din.com») så han ikke kunne se om det var svindel | se git log | Aktiv |
| 08.12.2026 | Brev iOS/Mac | Vedleggene i skrivevinduet kan trykkes på og vises i forhåndsvisning; bla med sveip sidelengs eller pilene ‹ › (iOS: glassknapper på sidene i Vedleggsvisning, Mac: Hurtigvisning) | Tor ba om det | se git log | Aktiv |
| 08.12.2026 | Regnskap iOS | 0.49: ny grønn flis «Fest på ført kjøp» øverst i «Alt er klart» + siden den åpner (avhuking, Fest N). | Tor: vedlegg som bare skal kobles til et eksisterende kjøp skal ha egen flis; valgte skissen | (denne) | Ny |
| 08.12.2026 | Regnskap iOS | 0.48: Innboks – forklaringen under bilagene og søknadene vises i sin helhet (ingen «…»), filnavnet får to linjer. | Tor: «teksten blir kuttet av og det kommer ellipser» | (denne) | Ny |
| 08.12.2026 | Almanakk iOS 0.13.12 + Mac 0.11.13 (og Brevs kalender) | Månedsvisningen: nattevakter i «Tor jobbkalender» tegnes som ett dag-bredt bånd midtstilt over midnatt, så netter på rad deler én linje. Andre bånd uendret | Tor: med tre netter i uka ble raden uleselig og «2 til …»; valgte skissen der bare jobbnettene flyttes | (denne) | Ny |
| 08.12.2026 | Brev iOS | 0.131: Svar-knapp (pil) i hodet på det åpne e-postkortet, til venstre for «…». Svar ligger fortsatt også i «…»-menyen. | Tor: «Jeg vil ha en Reply-knapp her også» – den var skjult bak prikkene | (denne) | Ny |
| 08.12.2026 | Regnskap iOS | 0.45: stegene i ett kort (som skissen), innholdet åpnes under kortet; oransje «✓ er grå»-boks øverst fjernet (forklaringen står under stegene); Føring sier Inntekt/Kjøp og hva som mangler med vanlige ord; kalender og vedtak bak et trykk (KontekstKnapp). | Tor: 0.44 lignet ikke skissen; «la meg heller kunne klikke for å få frem kontekst og gjør det lett å skjønne» | (denne) | Ny |
| 08.12.2026 | Regnskap iOS | 0.44: banklinjesiden i tre steg (Bilag, Føring, Internt bilag) med grønn hake/oransje tall, som foldes sammen til én linje når de er klare. Grå låste felt (dato, mva, beløp, betalt til/fra) fjernet – står i banklinja, mva i «Slik føres det i Fiken». Viderefakturer flyttet inn i Føring; utkast og ignorer under «Utkast og ignorer». Lange footere forkortet. | Tor: siden var «veldig veldig lang og rotete»; valgte skisse B | (denne) | Ny |
| 07.12.2026 | Regnskap iOS | 0.42: kurssiden er en sjekkliste – grønne haker per utgift, oransje kort for det som mangler (Se kjøpet – alt er fylt ut / Åpne banklinja), «Alt er klart og trygt å sende» øverst. | Tor: vil se hva som mangler og trykke registrer, ikke lete | (denne) | Ny |
| 07.12.2026 | Regnskap iOS | 0.41: ny fane «Superføring» først (bolt.shield.fill) laget likt Fikens Superføring – banklinjer per dag, eldste først, rad folder ut forslaget med Alternativer + Legg til/Registrer. Gamle forsiden heter «Start». | Tor: ingen av skissene lignet Fiken; vil se de lette linjene og manglende linjer kronologisk | (denne) | Ny |
| 7.12.2026 | Almanakk iOS 0.13.10 + Brev iOS 0.126 (felles dagsliste) | Kommende digitale møter får et lite «Husk alarm»-merke til høyre i raden i dagslista; trykk åpner Klokke på Alarmer og merket blir grønt «Satt» | Tor setter alarm før digitale møter; valgte skisse B | (denne) | Ny |
| 7.12.2026 | Gjøreliste iOS 1.5.14 + Mac 1.1.11 + nett | «Siden sist»: poeng fra andre apper/enheter mens appen var lukket – tallet teller opp fra der det sto, og én grønn linje under tallet sier hvor de kom fra. Neste åpning: brikke «Siden sist +N» | Tor: så ikke poengene fra Regnskap/Fiken/Brev og ble skuffet; valgte skisse B | (denne) | Ny |
| 7.12.2026 | Regnskap iOS 0.38 (+ Brev, flyttet side) | Etter Bokfør av ubetalt regning åpnes Fikens side for kjøpet i et ark, som i Brev, så den kan legges til utbetaling og godkjennes med SMS. `FikenBetalingsside` flyttet fra Brev til `felles/Regnskap/` (samme side i begge) | Tor: «samme i Regnskap som i Brev» | (denne) | Ny |
| 7.12.2026 | Regnskap iOS 0.37 (+ Betal i Fiken i Brev) | Bokfør kjøp: bryteren «Betalt – banklinje / Ikke betalt ennå» er byttet ut med «Hvordan betales den?» – to valg som hver sier hva appen fant. Linja funnet: øverste valg grønt med linja under. Ikke funnet: oransje linje med beløp, kontoer og periode det ble lett i. «Betales fra nettbanken»: forfall og tre steg for hva som skjer videre | Tor: for utydelig om regningen er koblet til en banklinje eller skal betales; slo sammen skisse A og B | (denne) | Ny |
| 7.12.2026 | Regnskap iOS 0.35 (+ Bokfør kjøp i Brev) | Kontovelgeren: søkefeltet velges med en gang (tastaturet kommer opp), og kontoene sorteres med valgt konto og de mest sannsynlige først (læringen: mottaker, org.nr., ord i beskrivelsen), så resten i kontoplanens rekkefølge | Tor ba om det fra skjermbilde av «Konto» | (denne) | Ny |
| 7.12.2026 | Brev iOS 0.122 + Mac 0.83, Almanakk iOS 0.13.8 + Mac 0.11.11 | Nytt kort «Nye detaljer om …» øverst i e-posten når hendelsen alt står i kalenderen og e-posten har sted, tid eller program som mangler: endringene (gammelt overstreket, trykk slår linjen av/på), Oppdater / Ikke nå. Samme kort i hendelseskortet («Ny info i e-post fra …», Se endringer / Åpne e-posten) | Tor: Brev og Almanakk skal foreslå oppdatering, aldri gjøre det selv; valgte skisse A | (denne) | Ny |
| 7.12.2026 | Almanakk iOS 0.13.7 + Mac 0.11.10 (og Brevs kalender) | Ny hendelse: tidsrad (dato, start – slutt) under Sted; Starter/Slutter flyttet opp derfra; kalendervalget på én linje (Privat ✓, Jobb, Andre ›); tittelen tolkes («fre 19 på Lorry /jobb») | Tor: tid og kalender skal synes over tastaturet; valgte skisse A1 i sitt eget skjermbilde | (denne) | Ny |
| 7.12.2026 | Jobb iOS 0.4.4 | Live-aktiviteten på Apple Watch: egen visning (oppgave, klokkeslett, lok/vogner/sted, nedtelling) i stedet for bare togikon + «25:17» | Tor: intetsigende; valgte skisse A, som bytter innhold etter oppgaven | (denne) | Ny |
| 7.12.2026 | Brev iOS | ☰-menyen: trykk på en mappe går rett til felles mappe (alle kontoer); undermenyene per mappe er fjernet, kontoen velges i én «Konto: Alle ›»-rad nederst | Tor: ville rett til felles mappe; Apples meny kan ikke ha egen pil på raden, Tor valgte kontoraden | (denne) | Ny |
| 7.12.2026 | Brev iOS + Mac | «Ikke spam»: raden blir liggende grønn med hakemerke i stedet for å forsvinne; samme spam i to kontoer vises som én rad | Tor: lista hoppet og spratt, og dobbeltlinjer fra sparhell/torsparhell | (denne) | Ny |
| 7.12.2026 | Brev iOS + Mac | «Ikke spam» i Søppelpost: fra stor grønn knapp med tekst til høyre → liten rund grønn ikonknapp (skuff med pil) til venstre på raden | Tor: for stor og for lett å trykke på når han ruller med høyre hånd | (denne) | Ny |
| 7.12.2026 | Regnskap iOS 0.28 | Kurs: «Annen viderefakturering» flyttet fra bunnen til øverst som seksjonen «Viderefakturering uten kurs» med linjene synlige og sum i overskriften; knappen «Lag faktura eller ta ut linjer» åpner den gamle siden. Linjer der tekst («lønnskurs», «kurs …») eller kunde (annen lokal forening) viser kurs, legges nå på kurset | Tor: siden var alt for bortgjemt, kunne glemt noe; Drammen-linja står jo «Lønnskurs» | (denne) | Ny |
| 7.12.2026 | Brev iOS 0.114, Mac 0.76 | Ny skjerm «Gamle Gmail-filtre» (regelpakke): én linje øverst i Regler som åpner pakken, sortert etter om filtrene treffer (skisse B): fargeknapp «Tell treff i all e-post», bryter for testmodus, seksjonene Gjør noe nå / Bør sjekkes / Ikke talt ennå / Ingen treff på 3 år med rød knapp «Fjern de N døde filtrene». Gruppe: bryter På, «Gjør dette», avsendere med treff, sveip for å fjerne, angre-boble. Mac: samme skjerm som ark fra Innstillinger → Regler | Tor valgte skisse B med tydelige knapper (piler, brytere, fargeknapper) | (denne) | Ny |
| 7.12.2026 | Brev iOS 0.112, Mac 0.74 | ☰-menyen: Innstillinger flyttet opp rett under Innboks/Festet/Utsatt. «Ulest» fjernet fra ☰-menyen, tittelmenyen, Mac-sidemenyen og Postkasse-menyen på Mac (⌘2 er ledig) | Tor: Innstillinger må høyere, trenger ikke Uleste | (denne) | Ny |
| 7.12.2026 | Regnskap iOS 0.26 | Vipps-banklinja: «Internt bilag» viser arrangementet/arrangementene fra Vipps-oppgjøret (med beløp) i stedet for et tomt Arrangement-felt, så ✓ er grønn med en gang. Feltet vises fortsatt når linja ikke finnes i oppgjøret. | Tor: ✓ var grå på «hvilket arrangement» selv om oppgjøret var kjent | (denne) | Aktiv |
| 7.12.2026 | Almanakk Mac 0.11.8 (delt med Brev Mac 0.73) | «Lag møtenotater» deler ikke lenger dokumentet med deltakerne av seg selv. Ny avkrysning «Del med deltakerne» ved siden av knappen (vises bare når det er gjester), av som standard | Tor valgte av som standard med bryter (gjennomgangen 7.12, gj-b18-06) | (denne) | Ny |
| 7.12.2026 | Almanakk (iOS/Mac, delt med Brev) | Kalendervalget flyttet opp under tittel/sted, hurtigvalg Privat + Jobb, resten bak «Andre kalendere» | Tor ba om det | (denne) | Aktiv |
| 07.12.2026 | Brev iOS 0.110 | Mangler innloggingen i gjørelista, åpnes innloggingsarket én gang ved oppstart (halvt ark, «Senere» lukker). «Send til Fiken» på raden står slått av med hjul og «Sender til Fiken …» mens den sender. | CLAUDE.md «Innlogging skal synes»; den felles nøkkelen er fjernet, så gjøremål krever innlogging. Tor: «gjør de gjenværende oppgavene». | se git log 7.12 | Aktiv – `git revert` på commiten |
| 07.12.2026 | Brev Mac 0.72 | Ingen synlig endring: lenkestatusen nederst til venstre tegnes for seg selv, så lange samtaler ikke hakker når musa går over lenker. | Gjennomgangen 7.12 (gj-b14-02) | se git log 7.12 | Aktiv |
| 07.12.2026 | Gjøreliste iOS 1.5.13 | Widgeten: frist-teksten er ikke lenger rød på oppgaver som haster. | DESIGN.md: «Ikke vis rødt» (gjennomgangen 7.12) | se git log 7.12 | Aktiv – `git revert` på commiten |
| 7.12.2026 | Almanakk Apple Watch (iOS 0.13.3) | Ukevisningen: navnet i kalenderfargen uten prikk; sluttid høyrestilt under navnet (A, standard) eller start og slutt på én linje over (B) – valg i Innstillinger → Apple Watch. Vaktkortet: tidslinje med bare TPO-tider, oppgaver med klokkeslett, pass dempet, kjøring uthevet, «Neste: … om …»; uten dagsverknr, varighet, startstedskode og gangtid | Tor: tidene var lite lesbare; vaktkortet hadde for mye. Valgte A + B som innstilling og tidslinje (skisse B) | (denne) | Ny |
| 07.12.2026 | Regnskap | Salg: kundelista fjernet fra forsiden, flyttet inn under «Ny faktura»; «Ikke betalt» får neste steg, sveip = Påminnelse | Tor: «hva i helvete skal jeg klare å gjøre med den på mobil?» – ingen rad uten handling | (se git log, 0.25.1) | Gjort |
| 7.12.2026 | Brev (iOS 0.102, Mac 0.64) og Møter (iOS 0.8.7, Mac 0.4.3) | Google-dokumenter fra lenker i e-post vises som PDF i et ark i Brev (Ferdig, Del og ⋯ med «Åpne i Møter» for protokoller/sakslister og «Åpne i nettleseren»). «Åpne i Møter» legger dokumentet i Møter og åpner møtet når Claude har lest det (moter://dokument/<id>, boble «Claude leser dokumentet …»). | Tor: Google Dokumenter-appen på iPhone er dårlig; valgte PDF i Brev + Åpne i Møter | (denne) | Ny |
| 7.12.2026 | Regnskap 0.21.4 | Innboks har undertittelen «62 i Fiken · 31 fra e-post» (summen = merket på fanen) | Tor skjønte ikke hvorfor merket viste 93 når Fiken-innboksen hadde 62 | (denne) | Ny |
| 7.12.2026 | Brev iOS 0.100 | ☰-menyen viser alle mappene (Innboks, Sendt, Kladd …) i stedet for bare innboksene; hver mappe har undermeny for konto | Tor: innboksvalget gjorde ingenting i Sendt, og han trenger ikke hurtigvalg av innboks der | (denne) | Ny |
| 6.12.2026 | Regnskap 0.20 | Bilagene viser e-posten de kom med (avsender, emne, første linjer) øverst i bevisene og på bilagskortene | Tor: «alltid vis kontekst om du kan» (LIVINGSTEAM.pdf = Stigens utlegg for El18-lok) | (denne) | Ny |
| 6.12.2026 | Almanakk (iOS 0.12, Mac 0.11) | Kalendersett kan få egen knapp med ikon i søylen (Mac: verktøylinja), valgt i settets redigering. Omriss = av, fylt = settet vises; trykk igjen = alle kalendere. Jobb = tog og Privat = person forhåndsvalgt. | Tor ville hurtigbytte mellom Jobb og Privat | (denne) | Ny |
| 6.12.2026 | Møter (iOS, Mac, artefakt) | Ny seksjon «Venter på ny dato» øverst i møtelista for utsatte møter, og valg i «Mer» | Tor: møter utsatt på ubestemt tid forsvant på gammel dato | – | Bygget |
| 6.12.2026 | Jobb iOS 0.3 | Dagsverk vises med en gang fra en lagret kopi (bilde av siden, så skallet med lagrede data) mens TOPAS lastes; «Lagret kopi fra … – henter nytt». TPO: trykk på en dag (Mine dagsverk, Kommende) åpner dagsverket fra TPO, med «Åpne i Dagsverk» øverst når dagen også finnes i TOPAS. Ikke innlogget: kopien vises mens appen prøver å logge inn selv. Ny adresse jobb://dagsverk?dato=… | Tor: Jobb brukte lang tid før noe vistes, og dagsverkene i TPO måtte kunne åpnes | (denne) | Ny |
| 6.12.2026 | Almanakk iOS 0.11.1 (og Brev iOS) | Stor oransje «Se i Jobb»-knapp over Rediger/Dupliser/Del/Slett på hendelser i jobbkalenderen (kalendernavn med «jobb»). Åpner Jobb på dagsverket den dagen. | Tor ba om en stor Se i Jobb-knapp med lenke til dagsverket | (denne) | Ny |
| 6.12.2026 | Brev iOS 0.87 | Bilde åpnet fra vedlegg kan sveipes ned for å lukkes (egen Quick Look-visning, `Views/Vedleggsvisning.swift`); PDF og andre filer uendret | Tor: må kunne sveipe bildet ned for å lukke det | (denne) | Ny |
| 6.12.2026 | Gjøreliste (iOS 1.5.7, Mac 1.1.6, nett) | Grønn boble ved nådd dagsmål: «Ta fri, eller ta én til» erstattet av ajour-datoen og «Gjør X oppgaver til i dag for å bli ajour Y i stedet» | Tor: datoen forsvant ut til høyre og når målet var nådd | (denne) | Aktiv |
| 06.12.2026 | Regnskap iOS | Banklinja (0.17.7): bankteksten får etiketten «Skrevet i nettbanken» (uten «OPPGAVE»), Fikens gjenkjente motpart etiketten «Fiken kjenner igjen mottakeren», og en oransje linje når de nevner hvert sitt navn. | Tor: «Til Butikk AS» og «OPPGAVE Til: Ola Nordmann» sto uten forklaring – umulig å forstå forskjellen | (denne) | Ny |
| 06.12.2026 | Brev iOS og Mac | Ny blå KI-knapp (✨) øverst i søylen (Mac: verktøylinja ved Ny e-post) når Claude har laget utkast til deg; trykk åpner det eldste i skrivevinduet. Ingen utkast = ingen knapp. | Tor ville ha en rask vei til utkastene Claude lager | (denne) | Ny |
| 06.12.2026 | Almanakk Apple Watch | Ny klokke-app (0.11): månedsvisningens utseende med én ukesrad og tre dagskolonner (ukenummer, ukedagsbokstav, dagens dato i blå kapsel, bånd og prikk + tekst). Kronen eller sveip blar tre dager, trykk på måneden går til i dag, trykk på en dag gir dagslista. Kalendersett-knapp øverst. Smart Stack-widget med bare neste hendelse. Data fra iPhonen (WatchConnectivity). | Tor ba om Almanakk på klokka med smart stack, likt utseende som i appen | (denne) | Ny |
| 05.12.2026 | Gjøreliste iOS/Mac/nett | Nytt eksperiment «Merke på ikonet»: tallet på app-ikonet/Dock (fanetittelen på nettsiden) viser oppgaver igjen til dagsmålet, forsvinner ved målet. Auto/På/Av og 👍/👎 i Spill og eksperimenter. | Tor ba om badge for gjenstående i dag; bare mot dagsmålet for ikke å bli et stressende rødt tall | (denne) | Ny |
| 05.12.2026 | Regnskap iOS | Superføring 0.10: forsiden er store handlingsknapper for hele året (Godkjenn klare, Før med bilag inkl. kontingent, Innbetalinger, Finn manglende bilag), året med antall igjen per måned, og «Før året kan lukkes». «Start» i stedet for «Fortsett med <måned>». Kontingent-økt sier fra når arket mangler. | Tor: forsiden var passiv og ba ham starte med det tyngste; vil jobbe med hele året mot årsavslutningen | (denne) | Ny |
| 05.12.2026 | Regnskap iOS | Superføring 0.6: forsiden er poengtopp + økter (Ferdige forslag, Kontingent, Bilag funnet, Trenger deg) med «Start», én linje om gangen med Godkjenn/Hopp over, ferdig-skjerm med konfetti, poeng i Gjørelistes system. Den gamle lista ligger under «Alle linjer». | Tor: forsiden var passiv og inviterte ikke til å komme i gang | (denne) | Ny |
| 05.12.2026 | Regnskap iOS | «Legg til alle klare»: hver rad viser banklinjen over kjøpet den kobles mot, med hva som stemmer; alle klare avkrysset også når de kommer inn etter at arket er åpnet; «N av M blir lagt til»; trykk på raden åpner forslaget. | Tor: bare 12 av 17 var avkrysset uten forklaring, og umulig å sjekke om forslagene var riktige | (denne) | Ny |
| 04.12.2026 | Brev iOS | Har Brev vært i bakgrunnen i 10 minutter eller mer, åpnes innboksen i stedet for e-posten som sto åpen. Søket, skrivevinduet og e-post åpnet fra et varsel beholdes. Mac uendret (vinduet er synlig hele tiden). | Tor: appen husket e-posten fra flere timer siden | (denne) | Ny |
| 04.12.2026 | Brev iOS | «Send senere» (klokkeknappen) åpner et ark med vanlig liste (halv høyde, kan dras opp) i stedet for en meny. Samme valg: tidspunkter, Velg tidspunkt, påminnelse, Send og arkiver. | Tor: menyen var for liten – den ble klemt mellom toppen og tastaturet og viste én linje | (denne) | Ny |
| 04.12.2026 | Brev iOS og Mac | «Send til Fiken»: iPhone viser «Henter vedleggene og sender …» og eventuell feil i fakturakortet, og spør om Fiken-adressen der; Mac-knappen viser «Sender til Fiken …». Merkes som sendt først når serveren har tatt imot. | Tor fikk ingen respons på knappen | (denne) | Ny |
| 04.12.2026 | Brev iOS og Mac | Til/Kopi/Bcc viser adressene som blå bobler med navnet (røde hvis ugyldige); trykk i linja setter markøren bakerst; ⌫ i tomt felt markerer og fjerner siste boble; trykk på boble gir meny (kopier/fjern). iPhone: minimert svar vises nederst i samtalen som et kort merket «Utkast» med «Fortsett»; drar du skrivevinduet ned, minimeres det i stedet for å være låst. | Tor: markøren havnet midt i en adresse; minimert utkast var ikke synlig; dra ned skal minimere | (denne) | Ny |
| 2026-12-03 | Gjøreliste (nettside) | Ny nettbrettmodus «Kortvegg» med egen knapp i fanelinja; vanlig visning uendret | Tor ville lese oppgavene på nettbrettet på avstand | (denne) | Ny |
| 03.12.2026 | Almanakk + Brev (iOS og Mac) | Slettedialogen for møter med deltakere har fått «Skjul» (gjentakende: «Skjul bare denne» / «Skjul hele serien») under Slett. Skjul fjerner møtet bare fra din kalender, uten avlysning. Angre-boble nederst i 6 sek. «Vis skjulte hendelser igjen» i Kalendere og sett (iPhone) og Innstillinger (Almanakk Mac). | Tor: møter han arrangerer men ikke deltar på vil han ikke ha i kalenderen | se `git log -- felles/Kalender/Skjul.swift` (Almanakk iOS 0.10.1 / Mac 0.10.5) | Aktiv |
| 03.12.2026 | Brev Mac | Kalendervinduet (⌘⌥K) bruker nå de samme skjermene som Almanakk for Mac: måned/uke/dag, panel med dagen eller hendelsen, søk, dra og slipp, hurtigvindu og skjema, kalendersett. «Bare mine kalendere»-bryteren er erstattet av kalendersett. | Tor: «Som Almanakk + e-post», lik på iPhone og Mac | se `git log -- felles/KalenderSkjermerMac` | Aktiv |
| 03.12.2026 | Brev iOS | Kalenderen i Brev bruker nå de samme skjermene som Almanakk (felles/KalenderSkjermer): måned, dagspanel med tidslinje, søk, hendelseskort med varsel, «Bli med», vedlegg, dupliser og naboer, og redigering. Brevs invitasjoner og forslag fra e-post (oransje, uka under invitasjonen, forslagsboblen) er beholdt. Brevs egen farge (Theme.accent) beholdes. | Tor: «Som Almanakk + e-post» – nye kalenderfunksjoner skal komme i begge appene | se `git log -- felles/KalenderSkjermer` | Aktiv |
| 02.12.2026 | Brev Mac | Samtalen tar med svar fra Sendt (også sendt fra Spark/Gmail), nyeste først, egne merket «Du» med grønt fly. Øverst under emnet: grønt kort «Du svarte …» (eller «Nyere svar fra …») med de første linjene og «Vis». | Tor: umulig å se at han hadde svart; ville ha det øverst for maks synlighet | se `git log -- brev-mac/` (Brev Mac 0.16) | Aktiv |
| 02.12.2026 | Brev iOS + Mac | Svar: sitatet vises under teksten med en grønn strek (kan foldes ut og fjernes), ikke som «>»-linjer; sendes som HTML-sitat med grønn strek. Mac: ny innstillingsfane «Hurtigtaster» med enkelttaster som i Spark (E arkiver, # / Delete slett, R svar, A svar alle, F videresend, C ny, U lest/ulest, S fest, H utsett). | Tor: «>» ser gammeldags ut; ville ha E for arkiver og egen meny for hurtigtaster | se `git log` (Brev iOS 0.56 / Mac 0.16) | Aktiv |
| 02.12.2026 | Brev Mac | Skrivevinduet: Send står helt til høyre som en tydelig farget knapp med tekst; Lukk (X) til venstre; markøren står øverst i teksten når du svarer. | Tor: Send-knappen var lite synlig, og han ville kunne begynne å skrive med en gang | se `git log -- brev-mac/` (Brev Mac 0.16) | Aktiv |
| 02.12.2026 | Brev Mac | Bilder i e-posten vises med en gang i full bredde under teksten (også i ren tekst-e-post og cid-bilder). | Tor: «i Spark er bilder synlige med en gang» | se `git log -- brev-mac/` (Brev Mac 0.15) | Aktiv |
| 02.12.2026 | Brev Mac | Vedlegg: små kapsler er byttet ut med store kort med forhåndsvisning (første side/bilde), filtype og størrelse, «N vedlegg · størrelse» og «Lagre alle». Klikk markerer, mellomrom åpner Hurtigvisning (piltaster blar), dobbeltklikk åpner, dra til Finder. | Tor: vedleggene var altfor lite synlige; ville ha forhåndsvisning som i Spark | se `git log -- brev-mac/` (Brev Mac 0.15) | Aktiv |
| 02.12.2026 | Brev Mac | Svar-knappene er flyttet fra flytende kapsel til helt nederst i e-posten (ruller med teksten). «Svar alle» vises bare når andre også fikk e-posten (verktøylinja: grå). Overskriften viser Kopi og «Sendt til N til foruten deg». | Tor: kapselen dekket tekst og lenker; Svar alle sto der selv om bare han fikk e-posten | se `git log -- brev-mac/` (Brev Mac 0.15) | Aktiv |
| 02.12.2026 | Møter | Opptak og referat flyttet inn i Møter: rad over sakslista, opptaksskjerm med talere, notater og «Vi er her», «Vi er her» i saken, «Opptak uten møte» i møtelista | Tor: Referat og Møter skal være én app | se `git log -- mote-ios/` | Aktiv |
| 02.12.2026 | Brev Mac | Leseruten: flytende glasskapsel nederst med Svar / Svar alle / Videresend. Samtalelista: Svar- og Videresend-knapp på raden musa står over. | Tor: lettere å svare på og videresende enkelt-e-poster i tråder, som i Spark | se `git log -- brev-mac/` (Brev Mac 0.12) | Aktiv |
| 02.12.2026 | Møter | Møtelista: raden «Uten nett – viser det som er lagret …» når serveren ikke svarer. | Sakspapirene skal kunne leses uten dekning | se `git log -- mote-ios/` (Møter 0.4) | Aktiv |
| 02.12.2026 | Gjøreliste | iPhone: tittel og notat kan skrives rett i detaljene, søkefelt (dra ned) i lista og på den indre skjermen. Nettsiden: «Endre tekst» i en åpen oppgave og feltet «Søk i oppgavene» i Nå. | Gjennomgangen av grunnfunksjoner (Tor ba om å fortsette med listen) | se `git log -- gjoreliste-ios/ gjoreliste/` (Gjøreliste 1.3) | Aktiv |
| 02.12.2026 | Almanakk | Dagsvisningen: ny knapp som bytter mellom liste og tidslinje med timer. Hendelseskortet: «Bli med»-knapp for videomøter og linje for varsel. Redigering: ny seksjon «Varsel». | Gjennomgangen av grunnfunksjoner (Tor ba om å fortsette med listen) | se `git log -- almanakk-ios/` (Almanakk 0.9) | Aktiv |
| 02.12.2026 | Hjem | iOS: ny seksjon «Varsler» i Innstillinger (bryter for nye beskjeder og listeting). Android: bryter for varsler i Innstillinger. | Tor: få vite når den andre legger igjen en beskjed | se `git log -- hjem-ios/ hjem-android/` (Hjem 0.3) | Aktiv |
| 02.12.2026 | Referat | Opptaksskjermen: bølgeikonet under opptak er byttet med en Pause-knapp (rød ring), og under pause står «Fortsett» der Start sto. Lagret opptak: avspiller under datoen (spill/pause, ±15 s, fart, glidebryter), tidsmerkene ved teksten er trykkbare. Innstillinger → Opptak: «Behold lyden» og plassbruk. | Tor: kunne høre opptaket igjen og ta pause på konferanser | se `git log -- motelogg-ios/` (Referat 1.3) | Aktiv |
| 01.12.2026 | Brev | «Lag regel» øverst i søylen i lesevisningen; nytt ark med Claude-forslag, betingelser, flere handlinger (brytere) og «Treffer nå». Regelredigeringen bruker samme brytere for handlinger i stedet for én velger. | Tor: regler som Gmails filtre, med KI-forslag | se `git log -- brev-ios/` (Brev iOS 0.28) | Aktiv |
| 01.12.2026 | Brev | Innstillinger → Varsler: ny seksjon «Varsel med en gang» med bryteren «Ekte push» (og eventuelle feil per konto). Innstillinger → Gjøremål: «Gjøreliste-konto» (iPhone), fanen «Gjøreliste» på Mac. | Tor ba om ekte push og om å fjerne den felles nøkkelen | se `git log -- brev-ios/` (Brev iOS 0.27) | Aktiv |
| 30.11.2026 | Brev | Skrivevindu: Til/Kopi/Fra/Emne foldes sammen til én linje når du skriver i teksten (trykk for å åpne). Ved Send øverst i søylen: «Legg ved» (bilder/filer) og «Minimer». Minimerte utkast blir egne knapper øverst i søylen i innboks og lesevisning. Lesevisning: «Videresend» som egen knapp ved «Svar» nederst i søylen; arkivert e-post får «Til innboks» i stedet for «Arkiver». Arkiver/slett/flytt går tilbake til lista med en gang. | Tor: se mer tekst når han skriver, bruker videresending mye, arkivering føltes treg, trenger vedlegg, minimere utkast og ta e-post ut av arkivet | se `git log -- brev-ios/` (Brev iOS 0.25) | Aktiv |
| 30.11.2026 | Jobb | Ny seksjon «Personvern» nederst i Innstillinger med «Slett alt på denne telefonen» (med bekreftelse) | Tor: Jobb skal kunne deles med kolleger og bare lagre sensitivt lokalt | se `git log -- jobb-ios/` | Aktiv |
| 30.11.2026 | Budsjett | Rad «Uten nett – tallene er fra …» øverst i budsjettet når tallene kommer fra telefonen | Tor: lokal mellomlagring; viktig å se at tallene ikke er ferske | se `git log -- budsjett-ios/` | Aktiv |
| 30.11.2026 | Referat | Knappen «Transkriber på nytt» (eller «N bit(er) venter») til høyre for overskriften «Transkripsjon» i et lagret opptak | Tor: lyden skal aldri gå tapt, og et opptak skal kunne transkriberes på nytt | se `git log -- motelogg-ios/` | Aktiv |
| 30.11.2026 | Hjem | Rad «Uten nett» øverst i lista (iOS) / kort øverst (Android) når henting feiler: alder på dataene og antall endringer som venter | Tor: Hjem må virke uten nett og vise feilmelding | se `git log -- hjem-ios/ hjem-android/` | Aktiv |
| 30.11.2026 | Jobb | Fanene blir sidepanel på den indre skjermen (`.tabViewStyle(.sidebarAdaptable)`); dra-for-å-oppdatere på nettsidene | Design-review: alle ni sidene synlige på indre skjerm; føles som Safari | se `git log -- jobb-ios/` | Aktiv |
| 30.11.2026 | Alle | Felles designregler (`design/IOS-DESIGNREGLER.md`), `DESIGN.md` per app og designsjekk i alle iOS-byggene | Tor: reglene skal ikke glemmes av senere chatter; Jobb-søylen falt tilbake i noen bygg | se `git log -- design/` | Aktiv |
| 30.11.2026 | Gjøreliste | DESIGN.md: topp variant A er standard, B som valg i Innstillinger; husarbeid som egen seksjon under gjøremålene er standard | Bare dokumentasjon |
| 30.11.2026 | Gjøreliste (app + nett) | Ny topp: A «Poengtavla» (stort tall, +N, fremdrift, streak, gjort, ukas beste) som standard, B «Dagens strekning» (tog mot dagsmålet) i Innstillinger → Toppen, grønt feiringskort når dagsmålet nås. Innstillingen `topp` i config-raden. | `git checkout design-for-2026-11-30 -- gjoreliste-ios/ gjoreliste/` |
| 30.11.2026 | Almanakk | «+» (ny hendelse) og Kalendere flyttet nederst i søylen (`.bottomBar`), søk øverst. Innstillinger flyttet inn i Kalendere-arket (tannhjul øverst til venstre). | `git checkout design-for-2026-11-30 -- almanakk-ios/` |
| 30.11.2026 | Brev | «Ny e-post»/«Ny hendelse» flyttet nederst i søylen (`.bottomBar`). Resten av søylen uendret. | `git checkout design-for-2026-11-30 -- brev-ios/` |
| 30.11.2026 | Referat | Rask velger for språkmodell (✨) øverst i opptaket og i et lagret opptak. Stopp flyttet fra den store røde knappen til øverst i søylen, og må bekreftes («Stopp og lag referat» / «Fortsett opptaket»). Den store knappen er nå bare Start; under opptak vises en lydbølge. Haptikk ved start og stopp. | `git checkout design-for-2026-11-30 -- motelogg-ios/` |
| 30.11.2026 | Hjem (iPad) | Ny veggvisning på iPad: store fliser – klokke, vær (med regnvarsel og hver 3. time), husk i dag, siste beskjed, kalender i dag og i morgen (fra kalenderne på iPaden, ny tilgang), handleliste. Erstatter de tre listene. iPhone uendret. | `git checkout design-for-2026-11-30 -- hjem-ios/` |
| 30.11.2026 | Alle 7 iOS-apper | Nye appikoner med lys, mørk og tonet variant (AppIcon-light/-dark/-tint.png i AppIcon). Gamle ikoner ligger i før-grenen. | `git checkout design-for-2026-11-30 -- <app>-ios/<App>/Assets.xcassets/AppIcon.appiconset` |
| 1.12.2026 | Jobb | Dagsverk ryddet: systemfarger (lys/mørk), alle oppgaver i én gruppert liste med skillelinjer, overskrift «Oppgaver», pågående oppgave med grønn kant, skjemaet uten stiplet ramme, runde knapper, vognopptak som tolinjes rad, ferdig-tid samlet med oppmøte. Bare CSS og litt oppsett i `topas-skall.js`. | `git checkout design-for-2026-11-30 -- jobb-ios/Jobb/Scripts/topas-skall.js` |
| 1.12.2026 | Gjøreliste | Siri/Snarveier: «Legg til i Gjøreliste» og «Hvor mange poeng har jeg i Gjøreliste». Kjede-varslene har knappene «Gjort» og «I morgen». Varsler vises også mens appen er åpen. | `git revert` på commiten |
| 1.12.2026 | Hjem | Siri/Snarveier: «Legg til på handlelista i Hjem» og «Husk i Hjem». | `git revert` på commiten |
| 1.12.2026 | Referat | Live Activity: opptaket vises i Dynamic Island og på låseskjermen med klokke som teller. Ingen stoppknapp der (med vilje). | `git revert` på commiten |
| 1.12.2026 | Hjem | Ny widget-utvidelse HjemWidgets (no.sparhell.hjem.widgets, app-gruppe group.no.sparhell.hjem): handleliste og husk i dag på Hjem-skjermen, låseskjermen og i StandBy. | `git revert` på commiten |
| 1.12.2026 | Jobb | Ny widget-utvidelse JobbWidgets (no.sparhell.jobb.widgets, data via den delte nøkkelringen fordi Jobb signeres i skyen): «Neste tog» med oppmøte, tog og strekning, også på låseskjermen. Skallet sender nå stasjoner og dagsverknummer til appen. | `git revert` på commiten |
| 1.12.2026 | Budsjett | Ny widget-utvidelse BudsjettWidgets (no.sparhell.budsjett.widgets, app-gruppe group.no.sparhell.budsjett): «Klar til fordeling», kategorier over budsjett og transaksjoner å se på. Beløpene skjules på låst skjerm. | `git revert` på commiten |
| 1.12.2026 | Brev | Ny widget-utvidelse BrevWidgets (no.sparhell.brev.widgets, app-gruppe group.no.sparhell.brev): uleste fra ekte personer (ikke nyhetsbrev/noreply), også på låseskjermen. Avsender og emne skjules på låst skjerm. | `git revert` på commiten |
| 1.12.2026 | Budsjett | Godkjent Duo-design: måneden som tittel med meny (Forrige/Neste/Denne), «Klar til fordeling» som rolig linje med grønn/rød prikk i stedet for helgrønt felt, kolonnetitlene som første rad i lista, innboksen med systemmerke, «Fordel automatisk» uthevet nederst i søylen, og kategorien i panel til høyre på den indre skjermen. | `git checkout design-for-2026-11-30 -- budsjett-ios/Budsjett/BudsjettView.swift` |
| 1.12.2026 | Almanakk og Brev (kalenderen) | Månedsnavnet lavere (title2 i stedet for 34 pt) og som knapp til i dag, ukedager som én bokstav (M T O T F L S), ukenummer bare som tall (ikke «CW»). | `git revert` på commitene |
| 1.12.2026 | Brev | Innstillinger flyttet fra søylen inn i ☰-menyen (nederst). Søkefeltet blir i topplinja (Tor), bredden regnes ut fra lista i stedet for UIScreen.main. Rydding: ToolbarSpacer etter X, asyncAfter i e-postvisningen, VoiceOver på e-postoverskriften. | `git revert` på commiten |
| 1.12.2026 | Referat | Sletting av opptak: sveip eller langt trykk → «Slette opptaket?» → angre-boble i 6 s før det slettes. Langt trykk på opptak: Del referatet. Notater slettes med langt trykk (ikke liten «Slett»-knapp). Sammendraget står øverst når opptaket er stoppet. Varsel «Referatet er klart» når appen ligger i bakgrunnen. | `git revert` på commiten |
| 1.12.2026 | Gjøreliste (app + nett) | Oppgavearket: «Gjort» og «I morgen» øverst, scoren med delene bak «Vis hvorfor», Viktig/Kan vente med symboler i stedet for ☆ og ↓. Langt trykk på en oppgave: Gjort, I morgen, Viktighet, Åpne, Stryk (nettsiden: høyreklikk åpner detaljene). Innstillinger: lista først, husarbeidshistorikken lenger ned. | `git revert` på commiten |
| 1.12.2026 | Almanakk | Hendelsen: liten «Rediger»-knapp og ⋯-meny (Del, Slett hendelse) øverst; trykk rett på feltene virker som før. Langt trykk på hendelse i måneden: Åpne, Del. Varsler har «Om 10 min» og «Vis veien» (når hendelsen har sted). | `git revert` på commiten |
| 1.12.2026 | Budsjett | «Nullstill fordelingen» spør først. | `git revert` på commiten |
| 1.12.2026 | Jobb | TPO-varsler har knappen «Åpne TPO». Langt trykk på et tog i Dagsverk: meny med Vis toget, Vognopptak, Hent lokparkering på nytt. | `git revert` på commiten |
| 1.12.2026 | Hjem | Sletting på handlelista/huskelista: angre-boble i 6 s. Langt trykk på en rad: Ferdig, Slett. Innstillinger → Kalendere på veggen: velg hvilke kalendere iPaden viser. | `git revert` på commiten |
| 1.12.2026 | Almanakk | Langt trykk på hendelse: «Flytt til i morgen» (egne, enkle hendelser). Indre skjerm: måneden til venstre og dagen du trykker på til høyre. | `git revert` på commiten |
| 1.12.2026 | Referat | Indre skjerm: opptakene til venstre og opptaket til høyre (NavigationSplitView). Mens et opptak går, kan du ikke bytte til et annet. | `git revert` på commiten |
| 1.12.2026 | Gjøreliste | Husarbeid-knappene i søylen som SF Symbols med systemets merke (i stedet for tegnede bilder). «Ny oppgave» uthevet nederst i søylen. Avhuking: sirkelen fylles med hake, suksess-haptikk, raden står 0,8 s før den forsvinner. Indre skjerm: oppgaven åpnes i et panel til høyre. | `git revert` på commiten |
| 1.12.2026 | Hjem | «Ny beskjed» uthevet nederst i søylen (Innstillinger øverst). | `git revert` på commiten |
| 1.12.2026 | Almanakk | «I dag» nederst i søylen sammen med Kalendere og «+». Valg-haptikk når du trykker på en dag. | `git revert` på commiten |
| 1.12.2026 | Referat | Under opptak følger transkripsjonen bunnen bare når du står nederst; ellers kommer knappen «Ny tekst ↓». | `git revert` på commiten |
| 1.12.2026 | Brev | Angre-boble nederst («Arkivert · Angre», 5,5 s) etter arkivering, sletting og flytting fra sveip, leseren og menyen. Handlingen sendes til serveren først når boblen er borte, og overlever at appen lukkes. Sveipene har VoiceOver-handlinger og hopper over utglidingen med «Reduser bevegelse». Systemlyd når e-posten faktisk er sendt (følger lydbryteren). | `git revert` på commiten |
| 1.12.2026 | Gjøreliste (app + nett) | Radene viser bonuspoeng (+25) i stedet for 1–5 (4–5 fylt grønn). Brikkene under poengtallet på én lav linje (ikke stablet), kortere tekst. Avhukingssirkelen har 44 × 44 pt trykkflate. | `git revert` på commiten |
| 1.12.2026 | Brev | 0.30: Indre skjerm: lista til venstre og e-posten til høyre (NavigationSplitView, skillet ved bretten). Sveip-bort roligere (ca. 0,4 s ut, lista lukker seg etterpå, suksess-haptikk). Arkiver/slett/flytt fra leseren: raden glir synlig ut i lista når du er tilbake. Varsler: bare «Arkiver» (hurtigsvar fjernet). Invitasjoner viser uka fra kalenderen under kortet; ny kalenderknapp øverst i søylen i leseren, som åpner måneden med invitasjonen i oransje. | `git revert` på commiten |
| 1.12.2026 | Brev | 0.31: Arkiver øverst i søylen rett under tilbake-pila (var nederst). Kalenderen bruker Almanakks oppsett: heldags/flerdags som ett bånd med navnet én gang, pastelltekst i mørk modus, langt trykk-meny. Invitasjoner: datoflis som Spark (år i rødt når det ikke er i år), deltakere, beskrivelse, «Åpne tilhørende melding»; uka under har måned og år øverst, ingen ukenummer, og knapp for uka før og etter. Ny regel med Arkiver: treffene skjules med en gang og du er tilbake i innboksen. | `git revert` på commiten |
| 1.12.2026 | Brev | 0.31: Videresend-ikonet er en tynn rett pil (arrow.right), Lag regel er fylt filter (line.3.horizontal.decrease.circle.fill) – Tors valg. | `git revert` på commiten |
| 1.12.2026 | Referat | Les tidligere referater mens du tar opp: opptakeren eies av appen (ikke skjermen), tilbake og sveip virker alltid under opptak, rød rad «● Opptak pågår 12:34» øverst i lista tar deg tilbake, og på den indre skjermen kan du velge andre opptak mens det tas opp. Referatet lages når siste bit er ferdig, også om du har gått fra skjermen. | `git revert` på commiten |
| 1.12.2026 | Gjøreliste (app + nett) | Kompakt liste (Tors valg A): litt mindre skrift og maks to linjer per oppgave, feltet for ny oppgave er borte fra lista og åpnes som et lite ark fra «Ny oppgave» nederst i søylen (nett: knappen «+ Ny oppgave»). Toppen er uendret. Ny innstilling «Første oppgave stor» (forslag C): den viktigste står øverst under «Neste» med hele teksten. Indre skjerm (nett: bredt vindu): lister | oppgaver | oppgaven (NavigationSplitView), poengtoppen øverst i sidepanelet, listene I dag, Gjøremål, Husarbeid, Senere i dag, I morgen, Senere, Gjort i dag og prosjekter med antall, kilde og frist på radene, 5 flere før «Vis 5 til», og dra oppgaver til en liste for å utsette, hente tilbake, huke av eller bytte prosjekt. | `git revert` på commitene |
| 1.12.2026 | Almanakk | 0.8.5 (feilretting, oppsettet uendret): dagspanelet på den indre skjermen har ikke lenger egen NavigationStack inne i appens – tittelen («Tirsdag 1. desember») og «+» havnet i hovedlinja over hele skjermen. Panelet har datoen som overskrift, hendelser åpnes som ark, og «+» i søylen lager hendelsen på dagen i panelet. Dagsarket fra den ytre skjermen lukkes og dagen flyttes til panelet når telefonen brettes ut. | `git revert` på commiten |
| 1.12.2026 | Brev | 0.33: Svar på e-post med «Svar …»-gjøremål: rad i skrivevinduet «Huk av gjøremålet når du sender» (på), avhuking når svaret er levert og boble «Sendt · gjøremålet er huket av · Angre». Fakturaer med PDF får «Send til Fiken» (grønn knapp på raden, kort øverst i e-posten, langt trykk), «Sendt til Fiken» etterpå. Fiken-adresse i Innstillinger. | `git revert` på commiten |
| 1.12.2026 | Brev | 0.34: Fiken-skall del 1: «Betal via Fiken» på fakturakortet åpner et ark der Claude har lest fakturaen (leverandør, beløp, forfall, KID, kontonummer, med varsel hvis kontonummeret er nytt eller endret). «Betal via Fiken» åpner Fiken i skallet, logger inn i Fiken og Aritma fra nøkkelringen, og verdiene fylles inn med ett trykk i feltet du står i. Kodefelt for Aritma-koden (forslag over tastaturet, eller brev://kode fra Snarveier) med «Godkjenn». «Kartlegg siden» i søylen. | `git revert` på commiten |
| 1.12.2026 | Brev | 0.36: Svar-knappen blir en meny (Svar alle / Svar) når e-posten har flere mottakere. Detaljene under «Til:» viser navnene som knapper; trykk åpner arket «Navn» (navnet i e-posten og ditt eget navn). Linje øverst i e-posten mens Brev melder deg av. Markøren står øverst i svar. | `git revert` på commiten |
| 1.12.2026 | Almanakk | 0.8.6: hendelser med klokkeslett som går over midnatt (nattevakter) tegnes som bånd over dagene, ikke som prikk på hver dag (Tors ønske). | `git revert` på commiten |
| 1.12.2026 | Almanakk | 0.8.7: ny hendelse åpnes med tastaturet oppe og markøren i tittelen (Tors ønske). | `git revert` på commiten |
| 1.12.2026 | Brev | 0.37: Innstilling «Søk» (topplinjen / knapp i søylen / begge). Mens du skriver skjules «Innboks ⌄» og søkefeltet får hele linjen. «Ingen treff» vises ikke oppå søkeforslagene. | `git revert` på commiten |
| 1.12.2026 | Brev | 0.39: Skrivevinduet: Send først i søylen, Kopi/Bcc-knapp som setter fokus, Bcc-felt, lavere Til/Kopi/Bcc/Fra med mindre skrift, stort emne uten etikett, luft under teksten, toppen foldes når du ruller, trykk på emnet øverst åpner/folder. Utboks i «Innboks ⌄»-menyen (ark med status, Send nå, Rediger, Slett). | `git revert` på commiten |
| 1.12.2026 | Gjøreliste | Arket «Ny oppgave» lukkes i én bevegelse når du trykker Retur (tastaturet slippes ikke først, så arket faller ikke til en mellomstilling). Bare én høyde på arket. | `git revert` på commiten |
| 1.12.2026 | Brev | 0.40: Send-knappen: hold inne for «Send senere» (meny + tidsvelger), planlagte vises i Utboks. Advarsel «Ingen vedlegg» før sending. E-post som en regel tar ut av innboksen, vises ikke først. | `git revert` på commiten |

## 1.12.2026 – Møter (ny app, 0.1)
- Ny app `mote-ios` bygget etter designreglene fra start, se `mote-ios/DESIGN.md`. Ingen endringer i andre apper. Tilbakestilles ved å slette mappa og `.github/workflows/mote-ios.yml`.
| 2.12.2026 | Brev | 0.41: Søkefeltet på egen linje i full bredde øverst i lista mens du søker («Søk»-felt i topplinjen åpner det). Søkeresultater delt inn som innboksen og eldre år under årstallet. | `git revert` på commiten |
| 2.12.2026 | Brev | 0.41: «Send senere» flyttet fra å holde inne Send til egen klokkeknapp i søylen rett under Send (Tors valg). | `git revert` på commiten |
| 2.12.2026 | Brev | 0.42: Samtaler samlet i lista (antall ved datoen, sveip på hele samtalen, kan slås av). Invitasjon: deltakere bak én linje, «Åpne tilhørende melding» skjult når teksten alt står i kortet, «NYTT»/«Står alt i kalenderen»-linje over uka, andre hendelser dempet, eksisterende hendelse i oransje med hake. | `git revert` på commiten |
| 2.12.2026 | Brev | 0.42: «Legg i kalender» på invitasjoner legger møtet rett inn uten skjema. | `git revert` på commiten |
| 2.12.2026 | Brev | 0.42: Invitasjon: «Legg i kalender» vises også etter Ja/Kanskje når møtet ikke står i din egen kalender. | `git revert` på commiten |
| 2.12.2026 | Brev | 0.42: Stor «Legg i kalender»-knapp fjernet fra invitasjonskortet; liten kalender+-knapp i «NYTT»-linja over uka i stedet. | `git revert` på commiten |
| 2.12.2026 | Brev | 0.42: Fiken-kortet og Fiken-knappen i lista vises på fakturaer selv om Fiken-adressen ikke er satt; første «Send til Fiken» spør om adressen. | `git revert` på commiten |
| 2.12.2026 | Brev | 0.42: Sammenfoldede e-poster i en samtale viser hva de er (ditt svar på invitasjonen, videresending, «Du til …») i stedet for tom linje. | `git revert` på commiten |
| 2.12.2026 | Brev | 0.42: Invitasjonen viser alltid året (i datoflisen og teksten), og «Møtet var for N dager siden» når det har vært. | `git revert` på commiten |
| 2.12.2026 | Brev | 0.42: Teksten i skrivevinduet byttet fra SwiftUI TextEditor til UITextView (hoppet nedover ved hvert tegn når markøren sto øverst). Samme utseende og luft under teksten. | `git revert` på commiten |
| 2.12.2026 | Brev | 0.42: Ditt svar vises nederst i samtalen med en gang (kort «Du» med status), som Spark. | `git revert` på commiten |
| 2.12.2026 | Brev | 0.43: Fiken-skallet: «Kartlegg siden» heter «Lagre siden for Claude» og viser en linje med beskjed når siden er lagret. | `git revert` på commiten |
| 2.12.2026 | Møter | 0.2: Møtelista viser datoen stort til venstre (ukedag + dag), «Nylig» øverst, kommende møter per måned, historikken under «Tidligere møter». | `git revert` på commiten |
| 2.12.2026 | Møter | 0.2: Trykk på ikonet i sakslista gir meny for å ta stilling rett der. | `git revert` på commiten |
| 2.12.2026 | Møter | 0.2: «Ferdig» over tastaturet i notatfeltene. | `git revert` på commiten |
| 2.12.2026 | Brev | 0.43: Fiken-skallet laster opp faktura-PDF-en på kjøpssiden av seg selv; ny knapp «Last opp PDF» i linja øverst. | `git revert` på commiten |
| 2.12.2026 | Møter | 0.3: Filteret delt i hovedkategorier (NLF/LO/SV). Forrige møte i samme organ som egen post. Grønn hake for vedtatt og kort utfall per sak fra referatet. | `git revert` på commiten |
| 2.12.2026 | Brev | 0.44: Fiken-skallet viser nye vinduer (bankgodkjenning) inne i skallet; krysset lukker vinduet først. Brev trykker på Fikens «Gjenkjent:»-forslag. | `git revert` på commiten |
| 2.12.2026 | Brev | 0.44: Fiken-skallet dobbeltsjekker beløp, datoer, fakturanummer, konto og KID mot fakturaen og viser avvik i rødt øverst; «Beløpet stemmer» når det stemmer. | `git revert` på commiten |
| 2.12.2026 | Brev | 0.45: Fiken-skallet velger foretaket Lokomotivpersonalets Forening Oslo selv; dobbeltsjekken gjelder bare kjøpssiden og betalingsvinduet. | `git revert` på commiten |
| 2.12.2026 | Brev | 0.45: Kalenderforslag også for konferanser/arrangementer med dato (heldag uten klokkeslett). | `git revert` på commiten |
| 2.12.2026 | Brev | 0.45: Kalenderuka (som ved invitasjoner) vises også under kalenderforslag fra e-post. | `git revert` på commiten |
| 2.12.2026 | Brev | 0.46: Fiken-skallet: 0,00 er ikke et avvik; «Funnet beløp» trykkes, ellers fyller Brev inn bruttobeløpet selv. | `git revert` på commiten |
| 2.12.2026 | Brev | 0.46: Fiken-arket vises fra RootView (lukkes ikke ved oppdatering); Aritma-innlogging i to steg; kodefeltet får fokus når banken ber om kode. | `git revert` på commiten |
| 2.12.2026 | Brev | 0.47: Fiken-skallet trykker «Jeg har kjøpt noe» selv; lim inn-knapp ved kodefeltet. | `git revert` på commiten |
| 2.12.2026 | Brev | 0.47: Fiken-arket kan ikke lukkes med sveip (bare krysset), så varslingssenteret ikke lukker det. | `git revert` på commiten |
| 2.12.2026 | Brev | 0.48: Fiken-skallet («Betal via Fiken») er fjernet etter ønske fra Tor; «Send til Fiken» står igjen. | `git revert` på commiten |
| 2.12.2026 | Almanakk | 0.8.8: den snurrende sirkelen ved månedsnavnet er fjernet. Den gjorde linja høyere og flyttet hele kalenderen et halvt sekund hver gang appen ble åpnet. Henting skjer stille (dra ned virker som før). | `git revert` på commiten |
| 2.12.2026 | Brev Mac | 0.9: Regler (innstillinger + høyreklikk), Send til Fiken, samtaler som én rad, sveip som handler med en gang, adresseforslag i Til/Kopi. | `git revert` på commiten |
| 2.12.2026 | Brev Mac | 0.9: invitasjoner, kalenderforslag, vedlegg, avmelding, gjøremål, navnekilde, Bcc, Send senere, vedleggsvarsel og Utboks – som på iPhone. | `git revert` på commiten |
| 2.12.2026 | Brev Mac | 0.10: Lag regel med Claudes forslag, smarte filtre i sidemenyen og innstillinger, månedskalender (⌥⌘K). | `git revert` på commiten |
| 2.12.2026 | Brev | 0.50 / Mac 0.11: Påminn meg hvis ingen svarer (klokke-menyen + rader øverst i innboksen), Send og arkiver, Formatering (av som standard), Skriv ut / PDF. | `git revert` på commiten |
| 2.12.2026 | Brev | 0.50: Delingsutvidelse «Del til Brev» (no.sparhell.brev.share). | `git revert` på commiten |
| 2.12.2026 | Gjøreliste (Mac) | Ny Mac-app: tre kolonner som Påminnelser (poengtopp og lister | oppgaver | oppgaven), samme lister, score og innstillinger som iPhone, dra-og-slipp, sveip på styreflaten, høyreklikk-meny, husarbeid-kjeder i verktøylinja, angre-boble og ⌘Z, søk, menyer og hurtigtaster, innstillinger i ⌘,. | Slett `gjoreliste-mac/` og workflowen |
| 2.12.2026 | Brev Mac | 0.11: Innloggingsark ved oppstart og fast linje nederst i sidemenyen når gjøreliste-innloggingen mangler. Ny regel i CLAUDE.md: innlogging skal synes. | `git revert` på commiten |
| 2.12.2026 | Almanakk | iOS 0.9.1 og Mac 0.9: Mac-utgave (almanakk-mac/), synk av innstillinger og kalendersett mellom iPhone og Mac (iPhone: ny rad «Synk med Mac» i Innstillinger), norsk fritekst-tolk (Hurtigtolk, brukes på Mac). | `git revert` på commiten |
| 2.12.2026 | Almanakk | Mac 0.10 / iOS 0.9.2: møteforslag som Doodle (svarside almanakk/forslag/, Supabase mote_forslag*), vedlegg og møtenotater via Google Disk (drive.file). iPhone-skjermene for dette kommer senere; iPhone viser vedlegg i modellen men ikke i kortet ennå. | `git revert` på commiten |
| 2.12.2026 | Møter | 0.5: Skann sakspapirer på papir med kameraet («Legg til dokument» → «Skann papir»). | `git revert` på commiten |

## Møter iOS 0.7.2 / Mac 0.2.2 (2.12.2026)
- Opptak og referat fra en sak står rett under saken i sakslista, og i selve saken (seksjonen «Opptak og referat»). Et opptak hører til en sak når det er tatt opp fra saken eller merket med «Vi er her».
- Raden «Opptak og referat» øverst i møtet viser bare opptak av hele møtet, og åpner nå det valgte opptaket (ikke det sist viste).
- Opptaksradene bruker vanlige NavigationLink med mål, fordi verdilenken ikke åpnet noe på Mac.

## Møter Mac 0.2.3 / iOS 0.7.3 (2.12.2026)
- Mac: når et møte åpnes, blir sakslista menyen til venstre, og saken/opptaket/møteinfo vises til høyre (Tor ba om det). «Alle møter» (⌘[) går tilbake til møtelista.
- Klokkeslett i møtelista vises som 10:00, ikke 10:0.

## Møter Mac 0.2.4 (2.12.2026)
- Valg per møte («Visning» i verktøylinja): sakslista i menyen til venstre, eller sakene folder seg ut i lista med alle detaljene under tittelen. Standard (folder seg ut) settes i Innstillinger.
- Opptak åpnes i et eget ark på Mac.

## Møter iOS 0.7.4 / Mac 0.2.5 / artefakten (2.12.2026)
- «Ta opp denne saken» i saken (iPhone): bruker møtets opptak og merker saken når opptaket starter, som «Vi er her». Opptaket vises da under saken.
- Artefakten «Møter» har fått samme saksliste som appene: vedtatt grønt, standpunkt, notater per sak og møte, dokumenter, forrige møte, filter NLF/LO/SV, og opptak og referat rett under saken. Kilden ligger i `mote-web/artefakt.html`.

## Møter iOS 0.8 / Mac 0.3 / artefakten (2.12.2026)
- «Claude følger med» (av som standard, slås på per opptak under «Mer» / knapp i artefakten): det som sies sjekkes ca. hvert minutt mot Tors arkiv, og Claude legger en oransje lapp i transkripsjonen når et tall eller en opplysning ikke stemmer eller er ulik. Edge-funksjonen `mote-vakt` (Haiku vakter, Sonnet sjekker funn), søket `mote_arkiv_sok`.
| 2.12.2026 | Almanakk | iOS 0.9.3 / Mac 0.10.1: Lagre lukker skjemaet med en gang; endringen vises straks og sendes til Google i bakgrunnen (køen). Feil vises som varsel på hovedskjermen. | `git revert` på commiten |

## Møter iOS 0.8.1 / Mac 0.3.1 / artefakten (2.12.2026)
- Programmet med klokkeslett vises over sakslista, delt per dag («Dag 1 · onsdag 2. desember»), med pauser, lunsj og middag, og «Nå» på punktet som pågår. Forsvinner når møtet er over. Data: `mote_moter.tidsplan`, hentes ut automatisk når sakspapirer med program leses inn.
| 2.12.2026 | Almanakk | iOS 0.10 / Mac 0.10.2: nytt hendelseskort (skisse B): naboene som rader over og under, fire handlingsknapper (Rediger, Dupliser, Del, Slett), ingen tilbakeknapp/«…» i arket. Nytt ark «Dupliser» med stor kalender, store månedspiler og prikker. Mac: Dupliser …, Del og høyreklikk «Dupliser til andre dager …». | `git revert` på commiten |
| 3.12.2026 | Almanakk | Mac 0.10.3: månedsvisningen ruller jevnt gjennom ukene som på iPhone (6 uker synlig), i stedet for å hoppe måned for måned. Tittelen følger måneden du ser; pilene og «I dag» ruller dit. | `git revert` på commiten |
| 3.12.2026 | Almanakk | Mac 0.10.4: «Nytt møteforslag» tegnet på nytt i tre fargede steg (Hva · Når · Hvem) som i Doodle: stor tittel, varighet som brikker, ukekalender der du klikker inn tider og ser det du allerede har, «Finn ledige tider», deltakere som brikker med avatar, og en ny «Forslaget er klart»-side. Tor ba om sprekere design. | `git revert` på commiten |
| 2.12.2026 | Brev | iOS 0.57 / Mac 0.17: oransje merke «Bare i <konto>» under emnet på e-post som bare ligger i en skjult innboks. | `git revert` på commiten |
| 2.12.2026 | Brev | iOS 0.57 / Mac 0.17: navn i Til/Kopi er klikkbare (Mac) / har langt-trykk-meny (iPhone) med Kopier adressen, Ny e-post og Legg til i Kontakter. Ryddede lenker i ren tekst. | `git revert` på commiten |
| 3.12.2026 | Brev | Mac 0.18: sveip og arkivering som i Spark: fargefelt som følger fingrene, sterkere farge og haptikk ved terskelen, raden fylles og krymper bort med animasjon. | `git revert` på commiten |

## 2026-12-03 – Møter: tidsplanen flettet inn i sakslista (iOS 0.8.3, Mac 0.3.3, artefakten)
- Programmet og sakslista er nå én liste per dag. Hver sak står med klokkeslettet fra tidsplanen, pauser og måltider står som grå rader imellom, og en sak som tas opp igjen senere får en kort «Sak N fortsetter»-rad. Saker som ikke står i programmet havner under «Saker uten tid i programmet». Uten program (eller når møtet er over) er sakslista som før.
| 3.12.2026 | Brev | Mac 0.19: det egne sveipet fra 0.9/0.18 er byttet ut med Apples swipeActions (som Mail), og neste e-post velges etter arkivering. | `git revert` på commiten |
| 3.12.2026 | Brev | Mac 0.20: direkte sveip på Apples swipeActions (handlingen skjer idet du slipper), valget «Gjør handlingen med en gang» også i Mac-innstillingene. | `git revert` på commiten |
| 3.12.2026 | Brev | Mac 0.21: mottakerne samlet til én linje som standard (klikk for alle), vedleggene flyttet fra overskriften til bunnen av e-posten. | `git revert` på commiten |
| 3.12.2026 | Brev | iOS 0.58 / Mac 0.22: møteforslaget viser «Står alt i kalenderen: «…»» + OK i stedet for «Legg til» når møtet finnes. | `git revert` på commiten |

## 2026-12-03 – Møter: utsatte saker følger med til neste møte (iOS 0.8.4, Mac 0.3.4, artefakten)
- En sak som utsettes eller sendes videre, ligger både i det gamle og det nye møtet, koblet sammen (`mote_saker.fra_sak`). Saken viser «Sakens gang» (møtene den har vært oppe i, med hva som skjedde) og «Dokumenter fra <møte>» fra de andre møtene. I sakslista står «Utsatt fra et tidligere møte».
| 3.12.2026 | Brev | Mac 0.23: samtalen vises etter hverandre (eldste øverst, nyeste åpen) i stedet for samtaleboksen; hele uka i kalenderen under invitasjoner og møteforslag med «Uka før og etter». | `git revert` på commiten |
| 3.12.2026 | Brev | Mac 0.23: arkivering/sletting med tastatur og meny får en kort utgangsanimasjon (grønn/rød rad med ikon, innholdet glir ut) før raden krymper bort. | `git revert` på commiten |
| 3.12.2026 | Gjøreliste (iPhone, Mac, nettside) | Spill og eksperimenter: dagsmål «mer ut enn inn» (teksten under poengtallet og stripa), ajour-brikke, gull ×3 og kombo i angre-boblen, sorteringsrunde (ny knapp i søylen/verktøylinja), spørsmålsboble med 👍/👎, eksperimentene i Innstillinger. | Sett eksperimentene til Av i Innstillinger, eller gå tilbake til commiten før «Gjøreliste 1.4» |
| 3.12.2026 | Brev | iOS 0.59 / Mac 0.24: poeng fra Gjøreliste i Brev – «+N» på e-post med gjøremål, poeng i angre-boblen, poengene under tittelen (iPhone) og poengkort nederst i sidemenyen (Mac), «Tom innboks!» i den tomme lista. | `git revert` på commiten |

## 2026-12-03 – Møter Mac 0.4.0: tre nye møtedesign å prøve (Tor)
- Menyknappen «Design» nederst i sidemenyen bytter mellom Klassisk liste, A · Tidslinje, B · Kalenderdag og C · Nå-fokus (`MoteDesign.swift`, lagres i `mote.design`). Skissene: lerretet «Møter – nytt design» (claude.ai/artifact/3gTaTn7EHVroq4xttWwAvM).
- Bryter bevisst med noen regler (Tor sa ja 3.12.2026 for å prøve dem): egne kortflater, organisasjonsfarger, store saksnummer og titler (skaleres med Dynamic Type), stor rød opptaksknapp. Klassisk er uendret. Når Tor har valgt, bygges valget på iPhone og i artefakten, og reglene oppdateres.
| 3.12.2026 | Gjøreliste (iPhone) | Ny widget «Dagsmålet» (låseskjerm og hjemskjerm) og kombo-nedtelling i Dynamic Island. | Fjern DagsmalWidget og KomboLiveActivity fra widget-samlingen |
| 3.12.2026 | Brev | iOS 0.60 / Mac 0.24: lenker åpnes i Brev (Safari-arket på iPhone, eget vindu på Mac), «Send til Fiken» på fakturaradene på Mac. | `git revert` på commiten |
| 3.12.2026 | Brev | iOS 0.62 / Mac 0.26: kalenderforslaget samlet i én boble med uka bak «Vis uka»; gjøremålet flyttet fra toppen av e-posten til en knapp (søylen på iPhone, verktøylinja på Mac). | `git revert` på commiten |

## 2026-12-03 – Møter: endre programmet underveis, to kolonner på Mac (iOS 0.8.5, Mac 0.4.1, artefakten)
- «Endre program og saker …» (Mer-menyen, høyreklikk på en sak, verktøylinja i de nye designene, knapp under tittelen i artefakten): flytt tider, legg til/ta bort punkter, velg hvilke saker et punkt gjelder, stryk saker eller ta dem inn igjen, og legg til nye saker.
- Mac: klikk på sakstittelen folder ut saken (før bare den lille pila).
- Mac og artefakten på stor skjerm: to kolonner i stedet for tre. Møter / Ta stilling / Spør / Søk er en knapperad midt i verktøylinja (som Dag/Uke/Måned i Kalender), og Design-knappen står i verktøylinja. Hurtigtastene ⌘1–3 virker som før.
| 3.12.2026 | Brev Mac | 0.29: svar skrives inne i hovedvinduet under samtalen (som Gmail) i stedet for i eget vindu; ↗ flytter det til eget vindu. | `git revert` på commiten |
| 3.12.2026 | Gjøreliste (iPhone, Mac, nettside) | Viktighet 1–5 erstattet av prioritet: ↑ Hev / ↓ Demp med ett trykk (tre nivåer). «Vis hvorfor» klikkbar på hele teksten (Mac). | Gå tilbake til commiten før «Gjøreliste: prioritet» |

- 4.12.2026 Brev iOS 0.71 / Mac 0.39: Fra/Til/Kopi i e-posthodet vises som navnebobler (adressen bak trykk/langt trykk) – Tor ba om det. Tittelen i Gjøremål-arket kan redigeres ved å trykke på den.
- 4.12.2026 Brev iOS 0.73 / Mac 0.40: Sitert historikk fra Outlook på mobil (og Spark, Yahoo) skjules i samtaler, som Gmail-historikk allerede ble. Mac skjuler nå også historikk i samtaler med flere e-poster, med «Vis historikk» ved svarknappene (som iPhone). Høyden på e-posten måles riktig, så det store tomme feltet under teksten er borte – Tor ba om det.
- 4.12.2026 Brev iOS 0.78: Med tastaturet oppe står bare Send i søylen i skrivevinduet; Legg ved, Send senere og «…» (Formatering, Minimer) flyttet til linja «Til: …» over teksten – Tor ba om at Send alltid skal synes. Tilbake: `git revert` på commiten.
- 4.12.2026 Brev iOS 0.80 / Mac 0.45: Ett gjøremål øverst i innboksen – en lav rad i lista (ikke i topplinja, der søkefeltet står). Trykk åpner det i Gjøreliste, sirkelen huker av (angre-boble med poeng), sveip = Gjort / Vis en annen, langt trykk = 👍/👎 og Skjul linja. Valget gjøres i Supabase (`brev_neste_gjoremal`). Av/på i Innstillinger → Gjøremål. Tor ba om det. Tilbake: slå av i Innstillinger, eller `git revert` på commiten.
- 4.12.2026 Regnskap iOS 0.1: ny app (foreningens Fiken på iPhone) – Oversikt, Innboks, Bank (plassholder for Superføring), Salg. Valg i `regnskap-ios/DESIGN.md`. Tor ba om appen.
- 4.12.2026 Regnskap iOS 0.2: Bank-fanen er Superføring (banklinjer, Fikens forslag, bilagssøk, Legg til, Registrer/utkast, viderefakturering) og Fiken-innlogging ved oppstart. Tor ba om banklinjer.
- 4.12.2026 Regnskap iOS 0.3: Superføring er første fane og sortert i Klare/Bilag funnet/Trenger deg, «Legg til alle klare», ferdig utfylt linje med beste bilag og Fiken-feltnavn, læring av konto, gjøremål fjernet, «Registrert, ikke betalt» kan åpnes. Tor ba om det.
- 4.12.2026 Regnskap iOS 0.3.1: Superføring kan registrere betaling av kjøp som allerede er ført (som i Fiken); sikre treff (samme beløp og leverandør) er med i «Legg til alle klare». Tor ba om det.
- 4.12.2026 Regnskap iOS 0.4: Superføring samler overføringene til klubbene i en egen seksjon «Kontingent til klubbene». Hver utbetaling åpner en side som finner månedsarket på den delte disken «Kontingentutbetaling», kontrollerer det og registrerer alle klubbene med arket som bilag. Google-innlogging (bare lesetilgang til Disk) vises på siden når den mangler. Tor ba om det.
- 5.12.2026 Regnskap iOS 0.5: øverst i Salg er det kommet en rad, «Kurs og viderefakturering». Den åpner en liste over kursene (Nettside Kalender), med «Trenger deg» øverst. Hvert kurs viser kostnadene, en kontroll av det som pleier å komme inn, e-post om kurset og fakturaer per kunde. Fakturaen lages i Fiken fra viderefaktureringen. Du kan sende en test til deg selv før den går til kunden. Tor ba om det.
- 5.12.2026 Regnskap iOS 0.6.1: poeng tonet ned (toppen viser linjer igjen, ført i dag og à jour-måned; ingen poeng i øktene), «…»-menyene i økta og på banklinja fjernet («Ignorer linjen» er en rad), fanelinja skjult under en økt. Tor ba om det. Tilbake: `git revert` på commiten.
- 5.12.2026 Regnskap iOS 0.7: designskissen bygget – forsiden med måned i fokus og året, bilaget som miniatyr i gjennomgangen, bilagskort ved manglende bilag, «Måned ført»-skjerm, to kolonner i økta på indre skjerm. Tor sa ja til skissen. Tilbake: `git revert` på commiten.
- 5.12.2026 Regnskap iOS 0.7.1: kontroll mot banksaldo (Måned ført-skjermen og egen side) og «Be om kvittering» (e-postvindu, Tor sender selv). Tor ba om det. Tilbake: `git revert` på commiten.
- 5.12.2026 Regnskap iOS 0.8: Oversikt – «Kunder som ikke har betalt» er blitt «Penger vi venter på» med neste steg på hver rad (kanskje betalt / send påminnelse / påminnelse sendt), restbeløp i stedet for fakturabeløp, ikke-forfalte samlet i én rad. Nye sider: ubetalt faktura og påminnelse. Registrerte kjøp viser banklinja som kan være betalingen, bankkontoene fører til Superføring. Tor ba om det. Tilbake: `git revert` på commiten.
- 5.12.2026 Regnskap iOS 0.9: banklinja viser «Funnet i e-post og meldinger» når bilaget mangler (kasserer-e-post og kvitteringer fra meldinger, «Hent til Fiken-innboksen»); e-postlista under «Andre bilag» er fjernet. Tor ba om det. Tilbake: `git revert` på commiten.

## 5.12.2026 – Regnskap 0.12: Utlegg og utbetalinger
- Ny seksjon i Oversikt med én rad «Utlegg og utbetalinger», og ny side med Ikke betalt / Betalt to ganger? / Betalt i år. Tor ba om siden. Se `regnskap-ios/DESIGN.md`.

## 5.12.2026 – Regnskap 0.14: tydelig hva ✓ gjør
- Banklinja: rad rett under banklinja sier hva ✓ gjør, eller hva som mangler når den er grå. Bilag må med også på innbetalinger. Bilagskortene viser bare bilag med en grunn (samme beløp, dato nær banklinja, samme navn), og grunnen står på kortet. Tor: «jeg forstår ikke hva jeg godkjenner». Tilbake: `git revert` på commiten.
- Kontingent: «Føres nå» (banklinje, konto, bilag, betalt fra per klubb) og «Ført fra før» som egne seksjoner; rad øverst sier hva ✓ gjør. Erstatter sirkel/hake-ikonene.
- 5.12.2026 Regnskap iOS 0.15: Banklinja (føringsskjemaet) redesignet for presisjon – banklinja som fakta med inn/ut i farge, type-overskrift (Inntekt/Kjøp), endrebare felt i appens farge og faste felt grå med lås, Beskrivelse med etikett, kontonummer med farget kontoklasse og advarsel ved feil klasse, og «Slik føres det i Fiken» med debet/kredit. Tor ba om det («mer nøyaktig og presist design»). Tilbake: `git revert` på commiten.
- 5.12.2026 Regnskap iOS 0.15.1: bilagskort åpner bilaget (Velg/Fjern valget), «Fjern valgt bilag», forslag med annet beløp eller leverandørfaktura på innbetaling vises ikke som kort, «Påbegynt i Fiken» henter bilaget tilbake fra feilede utkast. Tor ba om det. Tilbake: `git revert` på commiten.
- 5.12.2026 Regnskap iOS 0.16: føringsmønsteret fra 0.15 brukt i økta (klar linje), Kontingent og Bokfør kjøp. Tor ba om det. Tilbake: `git revert` på commiten.
- 5.12.2026 Brev iOS 0.83 / Mac 0.48: vedleggsmerke (binders + filnavn i appens farge) på rader med vedlegg i lista, og tydeligere binders med antall på sammenfoldede kort i samtalen. Tor ba om det («vedlegg skulle være mye mer synlige»). Tilbake: `git revert` på commiten.


## 5.12.2026 – Brev: endre navn med synk-valg, signaturvarsel
- Ny: arket «Endre navn» erstatter «Navn»-arket (NameSourceSheet) på iPhone og popoveren på Mac. Nås også fra adresseforslagene og boblene i skrivevinduet.
- Ny: oransje rad i leseren når avsendernavnet ikke stemmer med signaturen. Tilbake: fjern `SignaturVarsel` i MessageDetailView og ReaderView.
- 5.12.2026 Regnskap iOS 0.17: bevis på bilagene under «Andre bilag» (beløp/dato/ord lest fra bilaget på telefonen, med sitat fra bilaget), gruppert i passer / annet beløp / uten tegn, og trykk på rad åpner bilaget med bevisene i stedet for å velge direkte (sveip til høyre velger). Tor ba om det. Tilbake: `git revert` på commiten.

## 5.12.2026 – Brev iOS: toppen i skrivevinduet kan foldes sammen igjen
- Feil: åpnet Tor Til/Kopi/Emne mens han skrev, tok toppen hele plassen over tastaturet og han kom ikke tilbake til teksten. Nå: tastaturet legges ned når toppen åpnes, trykk i teksten folder sammen, og ⌃ i Til-linja folder sammen og skriver videre. Tilbake: `git revert` på commiten.

## 6.12.2026 – Brev iOS 0.86 / Mac 0.50: EHF videre som PDF
- Ny: kort i leseren på EHF-varsler fra Fiken («Mottatt EHF-faktura fra …») for leverandører i `brev_ehf_regler` (to strømleverandører → hver sin kasserer). Henter PDF-en fra Fiken, viser til/emne/tekst/vedlegg, «Send PDF og slett EHF-en». Tor bestilte det 5.12. Samme stil som Fiken-kortet, appens farge. Tilbake: fjern `EHFKort` i MessageDetailView og ReaderView.

## 6.12.2026 – Regnskap iOS 0.17.7
- Kursside: kostnader som ikke er viderefakturert kan trykkes på (åpner «Viderefakturer»), og advarselen under Kontroll har en trykkbar «Viderefakturer …». Sveip og hold-inne virker som før. Tor: «la meg klikke et sted for å sette opp viderefaktureringen».

## 6.12.2026 – Regnskap iOS 0.18: kalenderen på banklinja
- Ny seksjon «I kalenderen» på banklinja (utbetalinger som føres som nytt kjøp), under hake-forklaringen: hendelser i Nettside Kalender fra uka før til dagen etter, best treff først (maks 3), med «Bruk». Kurs like før (≤3 dager) eller lagt inn av personen på banklinja fyller ut konto 6864 og kursnavnet selv («Kurs togleder/krise», «Lønnskurs lunsj» …). Tor: «9. sept var det jo toglederkurs, det står i kalenderen. Dette er kontekst jeg forventer at du ser og foreslår». Tilbake: fjern `KalenderSeksjon` og `brukKalender` i BanklinjeView.

## 6.12.2026 – Brev iOS 0.89 / Mac 0.52: lim inn kopiert bilde i utkast
- Ny: Lim inn i teksten i skrivevinduet med et kopiert bilde på utklippstavla legger bildet ved e-posten (vedleggsraden, «Bilde N.png/jpg»), som bilder valgt fra Bilder. Ren tekst limes inn som før. På Mac gir ⌘V også filer kopiert i Finder som vedlegg. Tor bestilte det 6.12. Tilbake: fjern `LimInnBilde.swift`, `LimInnTextView` og `LimInnNSTextView`.

## 6.12.2026 – Brev iOS 0.91 / Mac 0.54: innlimte bilder inni teksten (som Mail og Gmail)
- Endret fra samme kveld: Lim inn med et kopiert bilde setter nå bildet inn i teksten der markøren står (ikke som vedlegg), og slår på formatering. Sendes som inline-bilde (cid). Tor ba om det 6.12. Tilbake: `git revert` på commiten.
## 6.12.2026 – Brev iOS 0.92 / Mac 0.55: reaksjoner og «viktig»
- Ny: reaksjoner vises som merker nederst til venstre i kortet de hører til (ikke som egne kort/rader), med «reager»-knapp (smilefjes +) i samme linje; lista viser «X reagerte med 😊» som forhåndsvisning. Sendes i Gmails format. Tor bestilte det 6.12. Tilbake: fjern `Reaksjon.swift`, `MailStore+Reaksjon.swift`, `ReaksjonsRad` i MessageCard/ReaderView og `Reaksjon.utenReaksjoner`/valget av `top` i `collapseThreads`.
- Ny: rødt «!» for e-post merket viktig (lista og leseren), og «Merk som viktig» i Send senere (iPhone-arket og Mac-menyen). Tilbake: fjern `Viktighet.swift`, `ViktigMerke` og `context.viktig`.

## 6.12.2026 – Brev iOS 0.93 / Mac 0.56: kladder tar vare på bilder, «Bildestørrelse» ved sending
- Kladder (lokale, minimerte og i Kladd på serveren) beholder bildene i teksten og vedleggene. Ved sending med store bilder spør Brev «Krymp» eller «Originalstørrelse» (som Mail), i stedet for å krympe automatisk. Tor ba om det 6.12. Tilbake: `git revert` på commiten.

## 6.12.2026 – Regnskap iOS 0.21: bilag fra hele e-posttråden og vedtak i protokollen
- Banklinja: «Funnet i e-post og meldinger» viser e-post du sendte til Fiken sammen med e-posten du mottok, med knappen «Velg de N vedleggene i Fiken-innboksen». Valgt bilag kan ha flere bilag under («Legges også ved»). Ny seksjon «Vedtak i protokollen» med «Legg ved protokollutdraget». Tor ba om det 6.12. Tilbake: `git revert` på commiten.
## 6.12.2026 – Brev iOS 0.95 / Mac 0.58: kalendersvar, flaggfarger og lesekvittering
- Ny: svar på dine invitasjoner, «Fjern fra kalenderen» på avlyste møter og «svar på nytt» når et møte er endret, i invitasjonskortet. Tilbake: fjern `InvitasjonsTillegg` og `Kalendersvar.swift`.
- Ny: «Fest med farge» i menyene ved Fest, og farget festenål i lista. Tilbake: fjern `FlaggfargeMeny`/`FestMerke` og `Flaggfarge.swift`.
- Ny: oransje rad «X ber om lesekvittering» over teksten, og «Be om lesekvittering» i Send senere. Tilbake: fjern `LesekvitteringRad` og `Lesekvittering.swift`.

## 6.12.2026 – Brev iOS 0.97 / Mac 0.60: avmelding med e-post, autosvar og falsk avsender
- Ny: «Autosvar»-merke i lista; autosvar gir ikke poeng og fjerner ikke oppfølgingspåminnelser. Tilbake: fjern `Autosvar.swift`, `AutosvarMerke` og `erAutosvar`-sjekkene i MailStore/Oppfolging.
- Ny: rød rad «Avsenderen kan være falsk» over teksten. Tilbake: fjern `FalskAvsenderRad` og `FalskAvsender.swift`.
- Ny: avmelding med e-post (mailto:) når det ikke finnes lenke. Tilbake: fjern steg 3 i `Unsubscriber.unsubscribe` og `avmeldViaEpost`.

## 7.12.2026 – Regnskap iOS 0.21.2: velge flere bilag på samme banklinje
- Endret: når ett bilag er valgt, sier forhåndsvisningen «Velg også» (før: «Velg», som byttet ut det valgte). «Velg bare dette» bytter ut. Alle valgte kort har ramme; trykk på et valgt → «Fjern valget» tar bare det ut. Sveip til høyre i «Andre bilag» legger ved. Tilbake: `git revert` på commiten.

## 7.12.2026 – Regnskap iOS 0.21.3: kontoforslaget lærer av titlene
- Ingen endring i utseendet. Kontoen på banklinja foreslås nå ut fra hvor ofte mottaker, org.nr. og ordene i tittelen har gått til hver konto (hele Fiken-historikken + valg i appen), ikke bare forrige kjøp. Endres Beskrivelse, foreslås kontoen på nytt; en konto Tor har valgt selv, røres ikke. Tor: «Veldig slitsomt … skal ikke den være smart og lære av mine titler og kontoer?» Tilbake: `git revert` på commiten (databasen tåler begge).

- 0.21.3 (7.12.2026): samme bilag vises ikke lenger to ganger (sammenligner også filnavn). Filnavn og beskrivelse som lastes opp til Fiken får vanlige tegn (æ→ae, ø→o, å→a, «·»/«–» → «-»), fordi Fiken gjorde «møte» til «mÃ¸te». Tilbake: `git revert` på commiten.
- 7.12.2026 Regnskap iOS 0.22: Tilbakebetalinger. En innbetaling fra en leverandør med samme beløp som en betaling til dem får seksjonen «Tilbakebetaling» under banklinja (ny, ingenting etablert er endret), med «Før som tilbakebetaling» som lager et internt bilag (PDF) og fører pengene tilbake på kjøpets konto (3900 → kjøpets konto med fri postering, som Vipps). «Betalt to ganger?» i Utlegg ser nå etter pengene tilbake før den varsler. Tor ba om det (Nilz-refusjonen 23.7.).

## 7.12.2026 – Gjøreliste iOS 1.5.9 / Mac 1.1.7 / nett: tellere og trinnvis hjelp
- Ny seksjon «Innbokser» over Gjøremål med tellere som teller ned av seg selv (kasserer-innboksen og Fiken-innboksen), i stedet for oppgavene «Ta 10 e-poster» / «Ta 5 vedlegg». Ny seksjon «Claude kan hjelpe» i oppgaven (trinn med brytere og valg, «Lag utkastet»). Toppen og lista ellers er uendret. Tor: «sånn det er nå funker ikke» – kompromisset han godkjente. Tilbake: `git revert` på commiten (tabellene `tellere` og `tasks.hjelp` kan stå).

## 7.12.2026 – Gjøreliste iOS 1.5.10 / Mac 1.1.8 / nett: alle innboksene, blyant på redigerbare felt
- E-posttelleren heter «Innboksene i Brev» og teller alle fire kontoene (før bare kasserer). Den gir ingen egne poeng; Brevs poeng gjelder som før. Tor: «hvorfor bare kassererinnboksen … jeg hadde jo et flott system i Brev».
- Blyant ved tittelen i en åpen oppgave, «Legg til notat» som tom tekst; på Mac kan tittel og notat nå endres rett i feltene. Tor: «gjør det lettere å se at redigerbare felt er redigerbare». Tilbake: `git revert` på commiten.

## 7.12.2026 – Almanakk iOS 0.13 (Apple Watch) og Jobb iOS 0.3.1
- Klokka: start- og sluttid på egne linjer over og under hver hendelse, tider på båndene, måneden flyttet opp i topplinja, loddrett rulling når dagen er full, trykk på en hendelse åpner den direkte. Kalendersett-knappen er grå med iPhonens ikon (eller settets eget ikon). Tor bestilte det 7.12. Tilbake: `git revert` på commiten.
- Vakter i jobbkalenderen får detaljene fra Jobb (på klokka og i notatene i Google), med oransje varsel når en endring i TPO ikke er merket «Sett» i Jobb. Tilbake: fjern `JobbSynk.swift`, `JobbDetaljer.swift` og `JobbEksport.swift`.

## 7.12.2026 – Brev iOS 0.104 / Mac 0.66: kortet «Søknad om utgiftsdekning»
- Nytt kort i leseren for reiseregning/utlegg med kvitteringer (`brev-ios/Brev/Models/Utgiftsdekning.swift`). Erstatter «Send til Fiken»-kortet for slike e-poster. Tilbake: fjern kortet i `MessageDetailView.swift` og `ReaderView.swift` og `Utgiftsdekning.gjelder`-sjekken i `Models/Fiken.swift`.

## 7.12.2026 – Regnskap iOS 0.23: kurs og viderefakturering redesignet
- Tor: «Redesign denne fra grunnen opp», «kursene … må stå i kronologisk rekkefølge», «Lag faktura» krasjet, og lista hadde langt flere kurs enn de 3–4 som manglet. Ny oversikt (klar / ikke lagt til / i utkast / annen / ferdige), kursside med farger per status og kategori, tydelige knapper, eldste først, og «Lag fakturautkast» som bare lager et utkast i Fiken (ingen føring eller sending fra appen). Kostnader fakturert på vanlig faktura eller merket «Oslo dekker» varsles ikke lenger. Detaljer i `regnskap-ios/DESIGN.md`. Tilbake: `git revert` på commiten (tabellen `regnskap_kurs_oslo` kan stå).

- 7.12.2026 Regnskap 0.23.1: kurssiden – stor tittel med kursnavnet, forklaring på at kurset er delt på flere kunder, «Faktura N av M – kunde» og større seksjonsoverskrifter.

## 7.12.2026 – Gjøreliste iOS 1.5.11 / Mac 1.1.9 / nett: innboksene av som standard
- «Innbokser» vises ikke lenger øverst. Den er av som standard og kan slås på i Innstillinger → Lista → «Vis innbokser under gjøremålene»; da står den under Gjøremål og Husarbeid. Tor: «jeg vil åpne den og se listen over gjøremål». Tilbake: `git revert` på commiten.
## 7.12.2026 – Brev iOS 0.105 / Mac 0.67: kortet «Søknad om utgiftsdekning» tatt ut igjen
- Tor: Brev skal bare sende til Fiken; det er Regnskap som skal forstå filene som ett kjøp. Kortet og `Models/Utgiftsdekning.swift` er fjernet; utlegg med kvitteringer får det vanlige Fiken-kortet («Utlegg med kvitteringer – send til Fiken»). Søknaden vises nå i Regnskap → Innboks.

## 7.12.2026 – Regnskap iOS 0.25: søknad om utgiftsdekning i Innboks
- Ny seksjon øverst i Innboks og ny side `regnskap-ios/Regnskap/Soknad.swift`. Filene i en søknad skjules fra de vanlige listene. Tilbake: fjern seksjonen og filtrene `store.iSoknad` i `InnboksView.swift` og `Store.innboksAntall`.

## 7.12.2026 – Regnskap iOS 0.27: send faktura med kvitteringene
- Nytt ark «Send faktura» (`regnskap-ios/Regnskap/FakturaSend.swift`), bygget som Påminnelse-arket: EHF/e-post, kvitteringene fra kjøpene bak hver linje (alt valgt, som «Legg til» i Fiken), test til deg selv, farget «Send som EHF til …» med bekreftelse.
- Kurssiden: utkast i Fiken har fått «Send faktura …» (fylt). «Åpne utkastet i Fiken» er nå knapp med ramme i stedet for fylt, så det er én hovedhandling. Tilbake: fjern ListeKnappen og sett `.borderedProminent` igjen i `Kurs.swift`.
- Salg: ny seksjon «Opprettet, ikke sendt» øverst (fakturaer uten utsendelse siste 120 dager). Tilbake: fjern seksjonen og `UsendteFakturaer` i `SalgView.swift`.
| 7.12.2026 | Brev (iPhone, Mac) | Søppelpost: grønn «Ikke spam»-knapp til høyre på hver rad (Tor valgte variant A). Flytter e-posten og kopiene i de andre kontoene til innboksen, boble «Ikke spam · alltid fra … · Angre». Mac: samme knapp, valg i høyreklikkmenyen og boble nederst. | `git revert` på commiten |
| 7.12.2026 | Regnskap (iPhone) 0.29 | Én føringsside for kjøp (Tor: «aldri dobbelt opp av samme side»). «Bokfør kjøp» fra Innboks/kurssiden har nå «Betalt – banklinje / Ikke betalt ennå» øverst: betalt finner banklinja med samme beløp på alle kontoene og åpner banklinjesiden (BanklinjeView) med bilaget valgt; ikke betalt = regning med forfall i banklinjesidens design. Kontantkjøp/«Allerede betalt» fjernet derfra (føres fra banklinja). | `git revert` på commiten |

## 07.12.2026 – Jobb 0.4.3
- Dagsverk: stedkodene (grå boks med svarte fliser) er byttet med én kompakt rad per kode, valgt av Tor fra skisse. Tilbake: gjeninnfør `.stedinfo`/`.sk` i `stedInfo()` i `jobb-ios/Jobb/Scripts/topas-skall.js` (commit før 0.4.3).
- Tog: trykk på en stasjon gir «Varsle når toget går herfra»; 🔔 på raden mens det står på.
- Jobb 0.4.6: live-aktiviteten (og klokka) viser toget («Følger 5732», status, tid, framdriftslinje) mens «Varsle når toget går herfra» står på (valgt fra skisse). Tilbake: fjern `folg` fra `JobbAktivitet.ContentState` og `FolgView` i `JobbWidgets/LiveAktivitet.swift`.
- Jobb 0.4.7: Tog → stasjon → «Varsle før toget kommer hit …» (20/30/45/60 min), ingen alarmer.
- Jobb 0.4.8: flere togvarsler samtidig (avgang og «før toget kommer», flere stasjoner).

## 7.12.2026 – Brev iOS 0.119 / Mac 0.80: ryddigere historikk
- Sitert historikk: Outlook-hoder og «… skrev …:» vises som én linje «Navn · 7. des. 13:12» (trykk for hele hodet), signaturer i siterte e-poster foldes til «Signatur …», «I N T E R N» fjernes, lange mottakerlister foldes («og 32 til»). Kode: `Historikk.ryddJS`/`mottakereJS` i brev-ios/Brev/Models. Tilbake: fjern de to `addUserScript`-linjene i MessageDetailView/ReaderView.
- 7.12.2026 Brev iOS 0.124 / Mac 0.85: «Ryddet av Brev · Vis original» nederst i kort som er ryddet, og arket Original (Slik den kom / Ren tekst / Kilde) fra ⋯-menyen. Tilbake: fjern `ryddetLinje` og `originalArk` i MessageDetailView/ReaderView.

## 7.12.2026 – «Betal i Fiken» i Brev iOS, Regnskap 0.30 (Tor valgte skisse A: «Bygg A så den delen av Regnskap blir felles»)
- Fiken-kortet i Brev får raden «Betal i Fiken» (blå knapp) og status: Registrert – ikke sendt til banken (oransje, «Legg til utbetaling») / Lagt til utbetaling – venter på SMS (oransje) / Betalt i Fiken (grønn). Kode: `brev-ios/Brev/Views/BetalIFiken.swift`, `FikenCard` i MessageDetailView.
- Arket er Regnskaps egen føringsside (BokforView), flyttet til `felles/Regnskap/` sammen med Store, API, tolkeren, FikenWeb og føringsdesignet. I Brev: alltid ubetalt regning, nederst «Registrer og legg til utbetaling» og «Fortsett i Regnskap» (regnskap://bokfor?d=…, Regnskap åpner samme side med utfyllingen – `FraBrev.swift`).
- Etter registrering åpnes Fikens egen side for kjøpet i Brev, der Tor trykker «Betal»; status står i tittelfeltet. Tilbake: fjern `BetalIFikenRad` fra `FikenCard`.
- Regnskap: føringssiden låses mens bilaget leses, og nytt forsøk stoppes etter uvisst svar fra Fiken (feiljakt gj-b33-03/-04).

## 7.12.2026 – Regnskap 0.31: klare bilag (Tor valgte skisse A)
- Superføring: grønt kort øverst «N bilag er klare – Start føringen» for bilag i Fiken-innboksen som er ferdig utfylt (beløp, banklinje på en av kontoene, konto eller kurs). Økta bruker banklinjesiden; Registrer spør ikke ekstra i denne økta. «Start» tar klare bilag først.
- Kursgjenkjenning leser innholdet i bilagene, ikke bare filnavnet.
- Gå tilbake: fjern `KlareBilagKort`-seksjonen i `Superforing.swift` (og `direkte: true` i `KlareBilag.swift`).

## 7.12.2026 – Regnskap 0.34: Registrer synlig med tastaturet oppe (Tor: «La Registrer ta plassen til de tre prikkene»)
- Med tastaturet oppe er det bare plass til Tilbake og én knapp i søylen; Registrer/Godkjenn og Hopp over havnet under «…». Nå skjules «Hopp over» i øktene mens tastaturet er oppe, så Registrer står synlig. Tilbake står som før. Kode: `TastaturVakt.swift`, `if !tastatur.oppe` rundt Hopp over i `Okt.swift` og `KlareBilag.swift`. Tilbake: fjern de tre `if !tastatur.oppe`.

## 7.12.2026 – Jobb: klokka viser siste stasjon og forsinkelse mens Tor kjører (Tor valgte skissen med avgang etter stasjonen)
- Live-aktiviteten på Apple Watch (Smart Stack) viser «5732 – Jessheim +5» under «Kjør»-oppgaver: rødt + når forsinket, grønt 0/− i rute eller før ruta. På stasjon: «5732 – Eidsvoll 17:12 +3». Lange navn krymper. Kode: `KjoringView` i `JobbWidgets/LiveAktivitet.swift`, data fra `Jobb/Kjoring.swift`.
- Tilbake: fjern `if let k = state.kjorer { KjoringView … }` i `KlokkeView` (og `Kjoring.shared.sett`-linjene i `Widgetdata.swift` for å stoppe hentingen).

## 7.12.2026 – Regnskap 0.39: Fiken-siden lukket seg selv etter «Bokfør» (feilretting, ingen designendring)
- Etter Bokfør på et ubetalt kjøp (frikjøpet til CN) blinket Fiken-siden hvitt og forsvant sammen med føringssiden. Årsak: varselet «Bokført i Fiken» ble vist fra roten mens Fiken-arket åpnet seg, og SwiftUI lukket arket. Nå vises varselet og lista lastes på nytt først når Tor lukker Fiken-siden. Regningen huskes også i `regnskap_regninger` (som fra Brev), så appen vet hva som venter på godkjenning. Kode: `ventendeMelding` i `felles/Regnskap/BokforView.swift`.

## 7.12.2026 – Regnskap 0.40: «Godkjenn utbetalinger»-kort på forsiden (Tor godkjente skissen)
- Indigo kort øverst i Superføring når Fiken har betalinger til godkjenning; knappen åpner Utbetalingsoversikt i den interne Fiken-siden. Kode: `regnskap-ios/Regnskap/GodkjennUtbetalinger.swift`, `utbetalinger`/`visGodkjenning` i `Superforing.swift`, parameteren `sti` i `felles/Regnskap/FikenBetalingsside.swift`.
- Tilbake: fjern seksjonen med `GodkjennUtbetalingerKort` og arket `visGodkjenning` i `Superforing.swift`.

## 7.12.2026 – Brev iOS 0.130 / Mac 0.90: utvidet navneboble på egen linje + bobler i sendte svar (Tor valgte skisse A)
- Trykk på en navneboble i Fra/Til/Kopi: boblen tar en hel linje, grå bakgrunn (`.fill.tertiary`), navnet i vanlig tekstfarge og større (`.body` medium), adressen grå bak, kopier/endre-ikon til høyre (44 pt). Før: utvidet på plass, helblå, adressen avkortet. Kode: `Models/NavneBoble.swift` (`HelLinje`, `utvidetRad`), `MottakerLayout` i `Models/MottakerFelt.swift`, `FlytLayout` i `brev-mac/BrevMac/MacReaderExtras.swift`.
- Svar du nettopp har sendt («Du · Sendt»): «Til: … +N» kan trykkes og viser Til/Kopi/Blindkopi som de samme boblene (`PersonRad`, felles med e-postkortene). Mac: Til/Kopi som bobler under «Du»-linja.
- Tilbake: sett `body` i `NavneBoble` tilbake til én kapsel (git show 11f9eb0:brev-ios/Brev/Models/NavneBoble.swift), fjern `HelLinje`-grenene i de to layoutene og `visMottakere` i `OutgoingCard`.

## 8.12.2026 – Regnskap: forsidens fliser (skisse A)
Fra rutenett med fire kvadratiske fliser til tre brede rader med pil: to fylte («Alt er klart – bare sveip») og én grå «Mangler bilag» (inn og ut slått sammen). Tilbake: commiten før denne.

## 8.12.2026 – Brev: nye svar dukker opp i åpen samtale
Svar som kommer mens en samtale står åpen, legges inn nederst med en gang (åpne, varsel fjernet, merket lest som resten). Er svaret utenfor skjermen, står en liten boble nederst: «↓ Nytt svar fra X» / «2 nye svar». Trykk ruller ned; boblen forsvinner når svaret er synlig. iPhone og Mac (`Models/NyeSvarBoble.swift`, felles).
- Tilbake: fjern `NyeSvarBoble.swift`, `oppdaterSamtalen()`/`nyeSvar` i `MessageDetailView` og `kjente`/`nyeSvar` i `MacSamtaleView`.
| 8.12.2026 | Regnskap (iPhone) 0.46 | Søknader om utgiftsdekning som flis på Superføring-forsiden (åpner eldste søknad). Innboks: grå forklaring under hvert Fiken-bilag på hvorfor det ligger der. | `git revert` på commiten |

## 9.12.2026 – Brev: vedlegg i samtalen samlet øverst, med status i Møter
Ny linje under emnet i samtaler med flere e-poster: «N vedlegg · M i Møter», folder ut til bobler med alle vedleggene, «Legg i møtet» og «Åpne i Møter». Arkiverte e-poster tidligere i samtalen hentes og står øverst. iPhone og Mac.
- Tilbake: fjern `Models/SamtaleVedlegg.swift` og `SamtaleVedlegg(...)` i `MessageDetailView` og `MacSamtaleView`.

## 10.12.2026 – Regnskap 0.64: mer på den grønne flisen
«Godkjenn klare linjer» tar nå også Vipps-utbetalinger med Vipps-bilag fra CSV-en, og linjer der Fiken har funnet registrert kjøp/overføring med litt avvik (før havnet de i «Mangler bilag»). Flisteksten er «Alt er funnet». Ingen ny side – samme økt, ett kort om gangen.
- Tilbake: `git revert` på commiten (Okt.swift `okttype`).

## 10.12.2026 – Regnskap 0.65: forsiden viser alle bankkontoene samlet
Flisene, året og øktene på Superføring-forsiden teller nå linjene på alle kontoene, ikke bare den som er valgt i menyen (appen starter på driftskontoen, så kortkontoens linjer – bl.a. 58 Vipps-utbetalinger – kom aldri på noen flis). Kontovalget gjelder bare «Alle linjer»-lista. Føringer går mot kontoen linja står på.
- Tilbake: `git revert` på commiten.

## 10.12.2026 – Regnskap 0.66: samleflis «Vipps fra nettsiden»
Ny grønn flis og liste (skissen Tor valgte): Vipps-utbetalinger gruppert per arrangement, alle avhuket, «Før N». Trykk på linja åpner banklinjesiden, der arrangementet kan rettes. Vipps-linjene er tatt ut av «Godkjenn klare linjer».
- Tilbake: `git revert` på commiten (VippsSamle.swift, vippsFlis i Superforing.swift, okttype i Okt.swift).

## 10.12.2026 – Regnskap 0.71
- Salg: ny seksjon «Fakturautkast» øverst; trykk åpner Ny faktura-siden for utkastet med autolagring; sveip sletter (angre-boble). Tor godkjente skissen.

## 10.12.2026 – Brev iOS 0.146 / Mac 0.103
- Endre navn: ny del «Navnet har skiftet person» (skisse godkjent av Tor) for adresser som går videre ved vervbytte. Nytt navn gjelder fra en dato, eldre e-post får navnet før. Brev finner skiftet selv i navnene i e-postene. Lista, leseren og Mac viser navnet som gjaldt da e-posten ble sendt.
- Tilbake: `git revert` på commiten (Navneskifte.swift, NameBook.tidligere, NavnSynk.lastOppTidligere, tabellen brev_navn_tidligere).

## 10.12.2026 – Regnskap iOS 0.74
- Regnskap-lista: «Alle kontoer (N)» øverst i kontomenyen viser linjene fra alle bankkontoene i én liste, eldste først, med kontoen i grått bak navnet. Tor valgte skisse A.
- Tilbake: `git revert` på commiten (FikenSuperforing.swift).

## 10.12.2026 – Møter Mac 0.4.9 / iOS 0.8.13
- Mac: ny møteside «Magasin» (Tor valgte skisse A1): indigo topp med stor dato i serif, sammendrag som ingress, «Du må ta stilling»-boks, store kort med standpunktknapper for vedtakssaker, små kort for resten. Møtelista skjules når et møte er åpent («Alle møter» / ⌘[). Prøveordningen Tidslinje/Kalenderdag/Nå-fokus er tatt ut av designvelgeren.
- iPhone og Mac: møtelista har «I dag» rett under «Pågår nå»; «Venter på ny dato» og «Nylig» er flyttet under de kommende møtene.
- Nytt møte: knappen heter «Lag møtet», slås av mens møtet lages, og arket blir stående med feilen hvis det ikke gikk.
- Tilbake: `git revert` på commiten (MoteMagasin.swift, MoteDesign.swift, MoteMac.swift, MoterView.swift). Den gamle visningen finnes også som «Klassisk liste» i palett-knappen.

## 10.12.2026 – Møter Mac 0.4.10 / iOS 0.8.14
- Skriv sakslista selv: skrivefelt når møtet ikke har saksliste, Claude (edge `mote-saksliste`) rydder det til saker. «Skriv flere saker selv» under sakene ellers.
- Tilbake: `git revert` på commiten (SkrivSaksliste.swift, MoteMagasin.swift, MoteView.swift).

## 10.12.2026 – Møter Mac 0.4.11
- Notater blir hovedpunkter: Claude rydder det Tor skriver til hovedpunkter som vises først; de egne notatene ligger sammenfoldet bak. Mens møtet pågår står notatene over sakene.
- Tilbake: `git revert` på commiten (MoteNotater i SkrivSaksliste.swift, MoteMagasin.swift, Models.swift, kolonnen mote_moter.notat_punkter).
- 10.12.2026 Regnskap 0.78: ny rad «Les selv» i Superføring med egen side for filer telefonen ikke klarte å lese (skisse valgt av Tor).

## 10.12.2026 – Møter Mac 0.4.12 / iOS 0.8.15
- Opptak: live-tekst fra Apple mens det tas opp; seksjonen «Tekst» øverst viser live-tjenesten og velgeren for ferdig tekst (flyttet fra «Mer»); merke med tjenesten ved hver tekstbit.
- Tilbake: `git revert` på commiten (LiveTale.swift, Opptak.swift, OpptakView.swift).

## 10.12.2026 – Møter Mac 0.4.13 / iOS 0.8.16 og artefakten
- Taletjenestene får bakgrunn (møtet, sakene, navnene og det som ble sagt rett før), så navn og fagord blir riktige. Tor syntes Whisper bommet.
- Artefakten «Møter» har fått Magasin-designet som Mac-appen: møtet i fokus (lista skjules på stor skjerm), indigo topp, ingress med «Du må ta stilling», sakskort med standpunktknapper, «Skriv sakslista selv», notater som blir hovedpunkter, «I dag» øverst i møtelista, og en linje i opptaket som sier at teksten kommer fra Claudes diktering.
- Tilbake: `git revert` på commiten (Opptak.swift, mote-web/artefakt.html).

### Regnskap iOS 0.80 – ingen «…» i Regnskap-lista (Tor 10.12.2026)
- Butikknavnet fra kortteksten kortes ned til selve navnet (butikknummer og adresse tas bort: «Kiwi 364 Byport Jernb» → «Kiwi», «Clas Ohl 2820 Torgga» → «Clas Ohl»).
- Navn som fortsatt er for lange brytes til to linjer i stedet for å kuttes med «…». Det samme i det utfoldede forslaget.
- Tilbake: `git revert` på commiten (FikenSuperforing.swift).
## 10.12.2026 – Møter Mac 0.4.14 og artefakten
- Saken folder seg ut på møtesiden (skisse A) i stedet for eget vindu. Ny del «Det som ble sagt». Notatene alltid rett under ingressen, større felt.
- Tilbake: `git revert` på commiten (MoteMagasin.swift, SkrivSaksliste.swift, mote-web/artefakt.html).

## 10.12.2026 – Møter Mac 0.4.15 / iOS 0.8.17 og artefakten
- Opptaket på møtesiden (skisse A): rød stripe med klokke, Vi er her, hvem snakker, taletjeneste og Stopp; «Det som sies nå» og «Mitt notat» under toppen. Forklaringsteksten under «Tekst» i opptaksarket kuttes ikke lenger.
- Tilbake: `git revert` på commiten (MoteMagasin.swift, OpptakView.swift, mote-web/artefakt.html).

## 10.12.2026 – Regnskap 0.86
- Ny flis «Fakturautkast» i «Alt er klart» på Superføring-forsiden (Tor: utkastene var for usynlige i Salg). Åpner samme FakturaEditor som Salg.
- Tilbake: `git revert` på commiten (Superforing.swift).

## 10.12.2026 – Møter: forslagene og «Nytt siden sist» i saken (skisse A+B)
iPhone 0.8.18, Mac 0.4.16 og artefakten. Forslagene gruppert på tema med farge for innstillingen, rader som åpnes på stedet med begrunnelse, ny tekst og originalen. «Nytt siden sist» sier hva og hvem, og åpner sammendrag og original. Tilbake: fjern seksjonene i `SakView.swift`/`MoteMagasin.swift` og slett `SakForslag.swift`.
- 11.12.2026 Regnskap 0.89: kurssiden viser «Trolig denne»-kort (blågrønne) under manglende lunsj/middag/hotell, med status for Fiken, vedlegg, viderefakturering og faktura. Tor godkjente skisse v2.
- 11.12.2026 Regnskap 0.91: kurssiden markerer kostnader som er merket, i utkast eller fakturert for et annet kurs (oransje, «Flytt til dette kurset» / «Hører til …»). Tor godkjente skissen.

## 2026-12-11 · Regnskap 0.92 · Fakturautkast i Salg gruppert, klikkbar viderefakturering uten kurs
Hva: Salg viser fakturautkast gruppert etter fakturatekst med korte kundenavn; kurs-utkast bare under Kurs og viderefakturering. Linjene i «Viderefakturering uten kurs» åpner kjøpet. Hvorfor: Tor 11.12.2026 «Dette er uleselig», «fiks så jeg her kan klikke på linjene». Tilbakestill: revert commiten «Regnskap iOS: 0.92».

## 2026-12-11 · Regnskap 1.01 · Viderefakturering uten kurs skiller ut linjer i utkast
Hva: linjer som ligger i et fakturautkast (f.eks. Make-utkastet til forbundet) vises under sitt utkast i stedet for blant det som venter. Hvorfor: Tor trodde utkastet hans manglet. Tilbakestill: revert commiten «Regnskap iOS: 1.01».

## 2026-12-11 · Regnskap 1.02 · Vedlegg kan åpnes, lesbare navn
Hva: vedleggsradene i Send faktura åpner fila ved trykk; maskinlagde filnavn vises som leverandør og dato, eller KI-navnet. Hvorfor: Tor 11.12.2026 («Wtf er dette?» om ITEPMIPPSAProjInvoice…). Tilbakestill: revert commiten «Regnskap iOS: 1.02».

- 11.12.2026 Regnskap 1.05: Kurs-oversikten slår sammen «Klare til fakturautkast» og «Ligger som utkast i Fiken» til «Til faktura» (Tor). Kursnavn og kunder kuttes ikke med «…».

## 11.12.2026 – Ny hendelse: sluttdag (Almanakk iOS 0.13.21, Brev iOS 0.154)
- Tidsraden i redigeringen (felles/KalenderSkjermer/EventEditorView.swift): sluttiden er en knapp som åpner et ark med dag og klokkeslett, så hendelser kan gå over flere dager (Tor valgte skisse A). Slutter den en annen dag, står f.eks. «søn. 13. des. 18:00». Får det ikke plass, går slutten ned på egen linje. Før: bare klokkeslett, ingen måte å velge sluttdag uten «Hele dagen».
- 11.12.2026 Regnskap 1.06: «Venter på kvittering» (én rad per kjøp) erstattet av «Mangler kvittering» per butikk med én samlet e-post (Tor).
| 11.12.2026 | Almanakk (iPhone 0.13.22, Mac 0.11.21), Brev (0.155, Mac 0.111) | Skjemaet for hendelser: knappen «Book Møterom» når Kasserer er valgt (Tor valgte skisse B), med ledig/opptatt under og «Sendes fra kasserer-adressen». Rommet legges inn som gjest. | `git revert` på commiten |

- 11.12.2026 Brev iOS 0.156: i en e-post alene viser trykk hvor som helst i toppen (avsender, dato, «Til:») Fra/Til/Kopi, og avsenderens boble er utvidet med adressen med en gang (Tor). I samtaler åpner/lukker trykk på toppen kortet som før.

- 11.12.2026 Regnskap 1.07: forsiden i Superføring – det store grønne «bilag er klare»-kortet er nå en flis, e-postsøket er én tynn rad, undertittelen «Alle kontoer», ny flis «Regninger å betale» (Tor valgte skisse A). Tilbake: commit før 1.07.

- 11.12.2026 Regnskap 1.10: banklinjesiden på én skjerm – stegkortet fjernet, banklinja og valgt bilag på én rad hver, ✦-forklaringen bak et trykk, kortholder bare uten bilag, debet/kredit som to rader (Tor valgte skissen). Tilbake: `git revert` på commiten.

- 11.12.2026 Regnskap 1.11: forsiden i Superføring har en fast toppseksjon – e-post og bilag i én rad, KI-sjekken med «Kjør nå» under (Tor valgte skisse B). «Leter etter bilag»-raden som hoppet inn og ut er fjernet. Tilbake: `git revert` på commiten.
- 11.12.2026 Regnskap 1.14: kurs – årstall per seksjon, utkast med blå klokke adskilt fra ferdig (foldet «Ferdig – N kostnader»), «For gammelt – foreningen tar det selv». Før: alt i «Utgiftene» med grønn hake.

- 11.12.2026 Regnskap 1.15: valgt bilag på banklinjesiden er én rad igjen (beløpet fikk null bredde og raden ble seks linjer høy), beskrivelsen brytes i stedet for å kuttes, og gamle «Epost-emne:»-beskrivelser tas ikke tilbake fra autolagringen.

- 11.12.2026 Regnskap 1.17: langt kontonavn legger seg ikke lenger over Viderefakturer-raden. KI-sjekken navngir alltid møtet og datoen ved «internt møte» (edge regnskap-kikonto v4).

- 11.12.2026 Regnskap 1.19: «Les selv» – arket over kvitteringen er borte; «Skriv beløpet» og «Ikke foreningens bilag – fjern fra lista» står i søylen, beløpet skrives i en liten boks. Maskinlagde filnavn vises som e-postens emne.

- 11.12.2026 – Regnskap 1.24: «Legg til utbetaling i Fiken» (rad + kort-ikon i søylen) på regningssiden (KjopDetaljView). Tilbake: fjern seksjonen, toolbar og arket i KjopDetaljView.
- 11.12.2026 Regnskap 1.25: fanen Oversikt → Oppfølging med merke (fakturaer å purre); merke på Salg (fakturering/viderefakturering som må gjøres); «Ikke betalt» fjernet fra Salg (kopi av Oppfølging); undermenyen «Kurs og viderefakturering» fjernet – kursene, viderefaktureringen og fakturautkastene står i egne kort rett på Salg (KursSeksjoner, samme seksjoner som Kurs-siden). Tilbake: NavigationLink til KursOversikt i SalgView.

- 12.12.2026 Brev (iOS + Mac): valgt søkeforslag legger ned tastaturet, og fra:/til: først i søket vises som navnebobler i søkefeltet (UISearchToken / .searchable tokens). Models/SokeBobler.swift.

- 12.12.2026 Kodegjennomgang (Regnskap 1.31, Brev iOS 0.159 / Mac 0.114, Møter iOS 0.8.20 / Mac 0.4.18, Almanakk iOS 0.13.24 / Mac 0.11.23): bare feilrettinger, men fire ting synes. (1) Føringssiden: faktura i utenlandsk valuta kan ikke føres direkte – oransje linje «Fakturaen ser ut til å være i EUR …» med knappen «Beløpet over er i kroner». Tilbake: fjern `valuta == nil` i `klar` og seksjonen i BokforView. (2) Vipps fra nettsiden viser «Fikk ikke hentet Vipps-oppgjøret» i stedet for «Alt er ført» når hentingen feiler. (3) Almanakk/Brev Mac: forrige/neste på hendelseskortet går bare til hendelser samme dag, som på iPhone. (4) Brev Mac: «Send til Fiken» er grå mens sendingen pågår; Arkiver/Slett i leseren tar bare e-postene i innboksen/samme mappe. Møter: feilmelding når et dokument ikke lar seg laste opp (MoteView, MoteMagasin).

- 12.12.2026 Jobb 0.4.19: ny fane «Innsett og uttak» (adressen legges inn under Innstillinger → Interne adresser; uten adresse en tom-tilstand med «Legg inn»), og knappen «Registrer uttak» / «Registrer innsett» på uttak- og innsett-oppgavene i Dagsverk. Tilbake: fjern `case innsettuttak` i Sites.swift og `iu`-grenen i `renderTaskList` (topas-skall.js), eller skjul fanen under «Sider i menyen».

- 12.12.2026 Jobb 0.4.20: ny fane «Lokhjelp» (feilsøking på lok med Claude ut fra håndbøker Tor selv importerer som PDF; svar med kilder som åpner siden) og ny seksjon «Lokhjelp (KI)» i Innstillinger for API-nøkkelen. Fanen er skjult til nøkkelen er lagt inn. Tilbake: fjern `case lokhjelp` i Sites.swift, filene Lokhjelp.swift og LokhjelpPage.swift og seksjonen i Innstillinger.swift – eller bare fjern nøkkelen, så forsvinner fanen.

- 12.12.2026 Regnskap 1.41: røde bannere for kostnader med andre dager enn kurset (kursrad, kurssiden, Send faktura), Send låst til «Send likevel», linjetekster med dato og leverandør. Angre: fjern seksjonen `feilD` i KursView, banneret i KursRad og `kontrollSeksjon` i FakturaSend.swift.
| 12.12.2026 | Hjem (iPhone 0.3.2, Mac 1.0.2, Android 0.3.2) | «Logg ut» med endringer som venter: valgboks «Send endringene først, så logg ut» / «Logg ut og forkast N endringer» / «Avbryt», som i Gjøreliste. Uten ventende endringer logges det ut som før. | Feiljakt gj-b22-04 (usendte endringer ble slettet ved utlogging) | `git revert` på commiten |
| 12.12.2026 | Almanakk (iPhone 0.13.31, Mac 0.11.30) | Slår du av en kalender under «Alle kalendere», lages alltid et nytt sett («Mitt kalendersett», «Mitt kalendersett 2» …) i stedet for å overskrive et sett som finnes. Moteforslag på Mac: fristen kan ikke settes bakover i tid. | Feiljakt gj-b17-09, gj-b04-05 | `git revert` på commiten |
| 12.12.2026 | Hjem nettsiden | Sletting på handle- og huskelista gir angre-boble nederst i 6 s, som i iPhone-appen. | Feiljakt gj-b24-11 (lik funksjon på tvers av utgavene) | `git revert` på commiten |
| 12.12.2026 | Møter (iPhone 0.8.28, Mac 0.4.26) | «Velg saker» i programmet: saker uten nummer kan nå velges (vises med tittel). | Feiljakt gj-b30-10 | `git revert` på commiten |
| 12.12.2026 | Hjem (iPhone 0.3.4, Android 0.3.5) | Veggvisningen velges av innstillingen «Visning: Veggskjerm», ikke av skjermbredden. Ellers vanlig liste, også på innsiden av Duo. iPad uten valgt visning får «Veggskjerm» som standard. Android: klokka på brede skjermer bare med Veggskjerm/E-ink. | Feiljakt gj-b22-06, Tor valgte A | `git revert` på commiten |
| 12.12.2026 | Møter (iPhone 0.8.29, Mac 0.4.27, artefakten) | Sletting av opptak: med en gang, med «Angre» i boblen i 6 s (ingen valgboks); i skyen og lydfilene først når boblen er borte eller appen går i bakgrunnen; slettet uten nett kommer ikke tilbake. Artefakten fikk knappen «Slett» under transkripsjonen. | Feiljakt gj-b29-09, Tor valgte B 12.12.2026 | `git revert` på commiten |
| 12.12.2026 | Brev (iPhone 0.172, Mac 0.126) | Ny innstilling «Hent bilder på forhånd»: «Alltid» (standard, som før), «Bare fra folk jeg har skrevet med», «Aldri på forhånd». iPhone: egen gruppe under «Lesing» i Innstillinger; Mac: Generelt. Bilder over 3 MB stoppes tidlig under nedlasting. | Feiljakt gj-b06-09, Tor 12.12.2026 | `git revert` på commiten, eller velg «Alltid» |
| 12.12.2026 | Brev (iPhone 0.173, Mac 0.127) | Designvalg fra feiljakten: 44 pt trykkflate på «Legg til»/«Nei takk» i kalenderforslaget; «Send alle nå» øverst til høyre i Utboks (undertittel «N i utboksen», spør ikke); nytt navn bare på kontaktkortet med adressen; delt tekst blir med i utkast med bilder; synlig «− Fjern» på avsendere i regelgrupper; «Møter» som egen knapp ved ⋯ i Google-dokumentet. | Designvalg fra feiljakten 12.12, Tor krysset «Ja, gjør dette» | `git revert` på commiten |
| 12.12.2026 | Hjem (iPhone 0.3.5, Android 0.3.6) | «Ny beskjed»-arket kan rulles, så tegneflata nås på den lave ytre skjermen også når tastaturet er ute. Nettsiden kunne rulles fra før; Mac har ikke problemet. | Designvalg fra feiljakten 12.12, punkt 19 | `git revert` på commiten |
| 12.12.2026 | Budsjett (iPhone 0.3.3, Mac 1.0.3) | «Skjul» på en konto gir angre-boble («Sparekonto skjult  Angre») i 6 s. Ny rad «Skjulte kontoer  N» i Innstillinger under Kategorier (Mac: knapp i Kontoer-fanen) med «Vis igjen» per konto. | Designvalg fra feiljakten 12.12, punkt 20 og 21 | `git revert` på commiten |
| 12.12.2026 | Regnskap (iPhone 1.45) | «Del» og lesbar EHF også i bilagsletingen, vedlegg i Send faktura og «Fest vedlegg» – samme `BilagFilVisning` som ellers i appen. | Designvalg fra feiljakten 12.12, punkt 22 | `git revert` på commiten |
| 12.12.2026 | Gjøreliste (iPhone 1.5.29, Mac 1.1.23, nettsiden) | Oppgaven: rad under tittelen med små vedleggsknapper (PDF-/bildesymbol, åpner vedlegget) og «Legg ved» (Bilder/Filer, filvelger på nett); vedlegg i Storage-bøtta `gjoreliste`, kolonnen `tasks.vedlegg`. Lenkerader under notatet viser «domene – sti ›» (nettsiden fikk radene også). Nettsiden: «viktig» (`--star`) er grønn som i appene. | Designvalg fra feiljakten 12.12, punkt 6 og 7, Tor krysset «Ja» | `git revert` på commiten (kolonne og bøtte kan stå) |

## 12.12.2026 – Brev for Windows: første skisse og lån fra Spark
- Ny utgave `brev-windows/`. Skissen (tre kolonner som Brev Mac, oppdateringsknapp nederst til venstre) godkjent av Tor. Lån fra Spark for Windows er lagt inn uten egen skisse (Tor: «bare stjel det og pek på det senere») og står punktvis i `brev-windows/DESIGN.md`. Angres ved å stryke punktet der og ta det ut av koden.

- 13.12.2026 Regnskap: grått «Hotell · Finn»-merke på kurssiden for lønns- og listekurs uten hotell; svar om hotell øverst i forslagsarket; kjøpssiden har gjelder-datoene som tittel. Angre: fjern grenen `kat == .hotell && har.isEmpty && skal == 0` i sjekkMerker og `gjelder ??` i VfKjopView.
- 13.12.2026 Regnskap: raden «Gjelder» (fra–til) på kjøpssiden. Angre: fjern LabeledContent("Gjelder") i VfKjopView.
- 13.12.2026 Regnskap: «Noe gikk galt»-boksen er byttet med et banner øverst (FeilBanner i RegnskapApp.swift) med Prøv igjen; feil lagres i app_feil. Angre: sett tilbake .alert i RegnskapApp.swift.
- 13.12.2026 Regnskap: merket «+ Legg til» på kurssiden. Angre: fjern knappen med ForslagValg(kat: nil, leggTil: true).


## 13.12.2026 – Regnskap iOS 1.53 / Mac 1.1.4: KI-sjekken på Forsiden viser hva den fant
- Raden «KI-sjekk for … siden · neste …» øverst i Superføring viser nå når HELE KI-sjekken sist kjørte og en kort oppsummering, f.eks. «KI-sjekk for 12 t siden: Ingenting nytt · neste tirsdag 20:41» (Tor: «legg inn det på Forsiden … så jeg alltid ser det»). Samme rad og plass som før.
- «Kjør nå» lager bare kontoforslag for nye banklinjer (sparer KI-kreditter).
- Angre: fjern `oppsummering` fra teksten i `KISjekkRad` (regnskap-ios/Regnskap/KIKonto.swift).

## 13.12.2026 – Regnskap iOS 1.54 / Mac 1.1.5: billig og full sjekk på Forsiden
- KI-sjekk-raden har to linjer: «Sjekk for N t siden: <hva den fant>» (den billige sjekken, hver planlagte kjøring) og «Full sjekk for N d siden · neste <dag> 20:41» (den dyre, bare når noe var nytt). Tor: «nedtelling for når sist billige sjekk gikk og når den dyre gikk».

## 13.12.2026 – Regnskap iOS 1.55 / Mac 1.1.6: felles bilagsrad og bilagshode
Tor: «gjør det om til en felles kode som henter utseende og funksjon fra et felles sted så jeg slipper at denne visningen varierer fra side til side» – skissen «Bilagsraden – lik på alle stedene» godkjent med «bygg».
- Ny `BilagRad` (regnskap-ios/Regnskap/BilagVisning.swift): kalenderbrikk med datoen som brukes mot banken («kjøpt», «faktura», eller «forfall» for ubetalt regning) · logisk navn · type og hvem det kom fra · status-merke (grønt ferdig, grått venter, oransje se på det) · beløpet stort til høyre. Brukt i Innboks (Fiken og Fra e-post), valgt bilag og «Andre bilag» på banklinja, «Legg til alle klare», Klare bilag-økta, Fest på ført kjøp, Bilag uten betaling. Kortene i «Bilag som kan passe» viser samme navn/dato/beløp.
- Ny `BilagHode` øverst på kjøpssiden (BokforView): navnet (trykk = endre), datoene som brikker (oransje ramme = brukes mot banken, trykk = rett), forfall, kom inn, betalt, «Hva Claude fant» og «Kom inn». Forklaringen og kilden står ikke lenger i lista.
- Navn Tor gir lagres på serveren (regnskap_bilag_navn_sett, kilde 'tor') og gjelder på alle enheter og i KI-sjekken; de gamle navnene på telefonen flyttes dit én gang. Datoen han retter (regnskap_bilag_dato_sett) brukes av koblingen mot banken.
- Ikke endret ennå: Bilagsletingen (funn i e-post og meldinger), søknadens vedleggsliste og vedleggene på førte kjøp.
- Angre: `git revert` på commiten; data i regnskap_bilag_rettet/regnskap_bilag_merke kan stå.

## 13.12.2026 – Regnskap iOS 1.56 / Mac 1.1.7: rydding av dobbel kode (Tor: «Ja rydd punkt 2, 3 og 4»)
- Datoer for visning: én plass i felles/Regnskap/RegnskapHjelpere.swift (`datoTekst`, `kortDato`, `tallDato`). Kopiene i FikenSuperforing, Mac Magasin, banklinja, kurssiden, kjøpssiden og Okt bruker dem. Utseendet er det samme som før.
- Bilagets dato: telefonen bruker serverens dato (regnskap_bilag_info – den bilagsraden viser og Tor kan rette) i Klare bilag, kurssidens bilagsforslag, bevisene på banklinja og sperren mot bilag med dato langt fra banklinja. Telefonens egen lesing brukes bare når serveren ikke kjenner bilaget.
- Filvisning: kjøpssiden åpner bilaget med samme visning som resten av Regnskap (lesbar EHF og «Del»). De andre visningene brukte den alt.
- kr() kopiert i Bilagsletingen fjernet.

## 13.12.2026 – Regnskap iOS 1.57 / Mac 1.1.8: felles banklinjerad
Tor: «Lag felles skissen også» (skissen «Etter – én banklinjerad overalt»).
- Ny `BanklinjeRad` + `BanklinjeNavn.hvem` (BilagVisning.swift): kalenderbrikke («belastet»/«inn», grå bankfarge) · navnet slik kortet/banken sier det · bankkonto · kort *NNNN · person · status-merke · beløpet til høyre (ut vanlig farge, inn grønt med +, aldri rødt).
- Brukt i Regnskap-lista, Superføring (alle linjer), toppen av banklinjesiden (med lås, trykk viser nettbankteksten), kjøpssiden («Betalt – kobles til banklinje»), Oversikt, «Legg til alle klare» og økt-lista. Kontingent-kortets beløp ikke lenger rødt.
- Ikke endret: Mac «Magasin» (eget desktopdesign som testes til ca. 20.12).
- Angre: `git revert` på commiten.
- 2026-12-13 Regnskap: kostnadsradene på kurssiden viser navnet Tor ga kjøpet som tittel, kategori og dato under, ikke «Kontantkjøp» (skisse B). Angre: tilbake til k.tittel og leverandorNavn i KostnadRad.

## 13.12.2026 – Møter iOS 0.8.34 / Mac 0.4.32: feilretting uten synlig designendring (gk-mote-10, -12, -13)
- Klokka «Opptak pågår · MM:SS» er egen liten visning (`OpptakKlokke`), så bare den tegnes på nytt hvert sekund. Ser lik ut.
- «Hjelp meg ta stilling» / «Spør om saken» i saken åpner samme ark som før, nå med `sheet(item:)` så startspørsmålet alltid er riktig.
- Angre: tilbake til `Label("Opptak pågår · …")` i MoteView/MoteMagasin og `sheet(isPresented:)` + `kiStart` i SakView.

## 13.12.2026 – Gjøreliste iOS 1.5.35 / Mac 1.1.30: Venter, Gjort og «Gi til» også i appene (skisse 2026-12-12-fg-gjoreliste-07, Ja i Skisser til valg)
- **Hva:** sidepanelet «Lister» (indre skjerm og Mac) har fått «Venter» (`person.2.wave.2`, antall til høyre, «2 · purr i dag» under) og «Gjort» (`clock.arrow.circlepath`, hele historikken) under «Gjort i dag». Ytre skjerm: radene står nederst, som «Lagt bort». Venter-lista har det samme som nettsidens Venter-fane (navn, «purr nå»/«purr man 16.12», «Har svart»/«Purr senere», for oppgaver gitt bort «Ferdig»/«Tilbake til meg») som knapper på raden, sveip og langt trykk/høyreklikk. Gjort-lista er historikken per dag med poeng og «Angre» der nettsiden har det. I oppgaven står «Gi til …» (`person.crop.circle.badge.arrow.forward`) ved «Ikke nå», med navnene fra config `gjoreliste-personer`. Mac: ⌘7 Venter, ⌘8 Gjort.
- **Hvorfor:** nettsiden hadde Venter, Gjort og «Gi til», appene ikke (regelen om lik funksjon på tvers av plattformene). Tor sa Ja til skissen 13.12.2026.
- **Kode:** logikken i `Store.swift` (Venter, Gi til, Gjort-historikk, samme felt som nettsiden: `waiting.answered/answered_at/snooze`, `tasks.deleg/deleg_at/deleg_purr`), visningene delt i `Tellere.swift` (`VenterSeksjon`, `GjortSeksjoner`, `GiTilMeny`). Alt går gjennom køen uten nett. Appen henter nå alle ekstrapoengene (wins), ikke bare siste uke, så poengene per dag i Gjort er like nettsiden.
- **Angre:** `git revert` på commiten. Databasen er ikke endret.

## 13.12.2026 – Gjøreliste iOS/Mac: «Gjort i dag» og «Gjort» slått sammen til én side (Tor: «Ja slå sammen gjort og gjort i dag»)
- **Hva:** sidepanelet «Lister» (indre skjerm og Mac) og radene nederst på den ytre skjermen har nå én rad «Gjort» (`checkmark.circle`, antall gjort i dag) i stedet for «Gjort i dag» + «Gjort» (`clock.arrow.circlepath`). Siden viser dagens gjort øverst (samme handlinger: åpne oppgaven, Angre/Sett tilbake) og historikken per dag under. Mac: ⌘6 Gjort, ⌘7 Venter, ⌘8 fjernet.
- **Hvorfor:** samme side to ganger (regelen i CLAUDE.md). Tor sa ja 13.12.2026.
- **Kode:** `SideList.gjortAlt` / `MacListe.gjortAlt` og Macens `doneSection` er fjernet; `.gjort` viser `GjortSeksjoner` (Tellere.swift), som har fått «I dag» øverst og `apne` (iPhone) / `.tag` (Mac) så gjorte oppgaver kan åpnes. `GjortRad.oppgaveId` i Store.swift. Nettsiden er ikke endret.
- **Angre:** `git revert` på commiten. Databasen er ikke endret.


## Regnskap: to feilrettinger (13.12.2026)
- **Ny faktura → kunde:** trykk på en tidligere kunde (NLF) kastet Tor tilbake til lista. Kunden og fakturaene åpnes nå med lenker som ikke lukker «Ny faktura». Samme sider som før (`KundeView`, `FakturaSide` = den gamle fakturasiden flyttet ut).
- **Kurskoblingen:** kostnader med dato i bilaget går til kurset som holdes den dagen, før et kurs dagen før/etter (± én dag). Lunsj 12.11 havner på pensjonskurset 12.11, ikke lønnskurset 11.11.
- **Angre:** `git revert` på commiten. Databasen er ikke endret.

## Regnskap: Ny faktura til NLF går via kursene, grå liste fjernet, færre kopier (13.12.2026)
- **Hva:** Ny faktura → Norsk Lokomotivførerforbund åpner den samme kurslista som ellers (`KursOversikt`), og et kurs åpner den vanlige kurssiden. Nederst: «Annet enn kurs – tom faktura». «Pleier å fakturere» er borte fra alle kundesider. Kundevalget ved viderefakturering fra kurssiden er nå det felles `KontaktVelger` (forbundet som forslag øverst). Viderefaktureringslinjene vises med samme rad som kostnadene på kurssiden (`KostnadRad`, Tors valg B). Ubrukt `KvitteringButikkRad` slettet.
- **Hvorfor:** Tor 13.12.2026: «Bruk samme kode så en retting ett sted blir lik andre steder» og «fjern alltid den grå listen».
## Regnskap: kortet du kom fra lyser opp (13.12.2026)
- **Hva:** på kurssiden lyser kortet du åpnet noe fra (kjøpet og vedlegget, banklinja, «Se kjøpet …», «Be om kvitteringen») kort opp i appens farge når du går tilbake, og toner ut på drøyt ett sekund – som når Mail og Innstillinger fjerner markeringen på raden du kom fra. Gjelder iPhone og Mac.
- **Hvorfor:** Tor: «når jeg åpner en meny og sjekker noe og så går tilbake er det vanskelig å huske hva jeg trykket på».
- **Kode:** `SistApnet.swift` (`.apnetFra(merke)` på siden som åpnes, `SistApnetLys` i radbakgrunnen); `ManglerKort` har fått `merke:`. Kan brukes på flere skjermer.
- **Angre:** `git revert` på commiten. Databasen er ikke endret.
## 13.12.2026 – Almanakk: «Hele dagen» i «Endre tid»
- Arket «Endre tid» fra hendelseskortet har fått bryteren «Hele dagen» over Starter/Slutter, så en heldags- eller flerdagshendelse kan få start- og sluttidspunkt (Tor 13.12.2026). Arket er litt høyere (540).
- Slås «Hele dagen» av på en flerdagshendelse, beholdes siste dag (09:00 første dag – 17:00 siste dag) i stedet for å krympe til én time. Gjelder hele skjemaet på iPhone og Mac.
- Angre: fjern heleDagenBryter fra endreTidInnhold i felles/KalenderSkjermer/EventEditorView.swift.

## Regnskap: én kjøpsside (13.12.2026, skisse godkjent: «Ja lag felles side»)
- **Hva:** kjøpssiden fra kurssiden (`VfKjopView`, nå `KjopSide`) og siden for registrerte, ubetalte kjøp fra Oppfølging/Superføring (`KjopDetaljView`) er én side. Rekkefølge: beløp (med «Ikke betalt · forfall» i oransje når kjøpet er ubetalt), bilaget, konto/leverandør/gjelder/KID, så «Betaling» (bare ubetalt: «Kanskje betalt: banklinje …» og «Legg til utbetaling i Fiken») og «Viderefakturering» (bare kurs/videre: «Faktureres til», «Hører ikke til …», «Ikke viderefakturer»), til slutt «Åpne kjøpet i Fiken». Tittelen er fortsatt dagene kjøpet gjelder (Tors regel fra 13.12). Utlegg har sin egen side (forespørsel, ikke et kjøp i Fiken).
- **Kode:** `KjopSide` i Kurs.swift med `ubetalt:` og `kanskjeBetalt:`; `KjopDetaljView` er bare en innpakning. Linjeseksjonen med beløp per linje på den gamle Oppfølging-siden er borte – kontoene står i faktadelen.
- **Angre:** `git revert` på commiten.

## 13.12.2026 – feiljakt-rest (chat)
- Almanakk iPhone: «Svarfrist» i steg «Hvem» når du lager en spørreundersøkelse – samme som på Mac (feiljakt 2026-12-13-almanakk-svarfrist-ios). Angre: fjern Toggle/DatePicker «Svarfrist» i MoteforslagView.swift.
- Møter-artefakten: knappen «Skriv ut sakslista med notater» ved siden av «Del notatene mine» – som i appen (feiljakt 2026-12-13-mote-utskrift-artefakt).

## 13.12.2026 – de åpne funnene fra feiljakten i gammel kode (chat)
Feilrettinger, ingen nye skjermer. Det som kan merkes på skjermen:
- Regnskap, Søknad: under «Sjekk» står det nå når kontonummeret i skjemaet ikke er det leverandøren har i Fiken. Beløpsfeltet på linja formateres først når du går ut av det. Angre: `advarsler(_:)` og `SoknadBelopFelt` i `Soknad.swift`.
- Regnskap, Kurs: et kjøp med linjer på to kurs telles bare på kurset linja hører til. «Fakturert på faktura N» gis bare én kostnad per fakturalinje. Angre: `kursets(_:)` og `manueltFakturert` i `Kurs.swift`.
- Regnskap, banklinje: Vipps-overføringen går fra kontoen inntekten ble ført på (ikke alltid 3908). Kjøpsutkast som hører til en annen banklinje vises ikke. Angre: `vippsFra` og filteret på `utkastListe` i `BanklinjeView.swift`.
- Referat: et opptak med lyd står i lista også før teksten er kommet. Angre: `hasContent` i `MoteloggApp.swift`.
- Almanakk Mac: ⌘N, ⌘⇧N, ⌘E, ⌘D og ⌘⌫ virker ikke mens et skjema eller ark er oppe. Angre: `arkApent` i `AlmanakkMacApp.swift`.
- Almanakk-widgeten: «I dag» og «I morgen» regnes fra tidspunktet widgeten gjelder for.
- Hjem: lysbryteren sier «på» eller «av» i stedet for «veksle». Utlogging på iPhone tar enheten ut av varsellista først (høyst to sekunder).
- **Angre alt:** `git revert` på commitene merket «åpne funn fra feiljakten».

## 13.12.2026 – Regnskap: ✓ Viderefakturer på kjøpssiden fra kurset
- Tor: «Jeg ønsker en OK/Godkjenn knapp direkte herfra hvis det ser rett ut». Kjøpssiden som åpnes fra et kurskort «… er ikke lagt til viderefakturering» har nå ✓ (Viderefakturer) øverst i søylen. Den åpner det samme kundevalget som «Viderefakturer» på kortet, og siden lukkes når kunden er valgt. iPhone og Mac.
- **Angre:** `git revert` på commiten «Regnskap: ✓ Viderefakturer på kjøpssiden».

## 13.12.2026 – Regnskap: bekreft banklinje til kurs uten bilag (skisse godkjent, brikke A)
- Banklinja åpnet fra kurssiden har «Bekreft til <kurset>» under «Be om kvittering» (uten bilag, føres ikke i Fiken; angre-boble).
- Kurssiden: bekreftet linje får grønt kort «Bekreftet <kategori> · av deg <dato>» med Før i Fiken uten kvittering, Åpne banklinja og Angre bekreftelsen.
- Andre kurs: linja står grå nederst i forslagslista med grønt merke «Bekreftet til <kurset>», uten Bruk.
- Forslagslista: banklinjer uten bilag har oransje kalenderbrikke «uten bilag» i stedet for grå «belastet».
- Lagres i `regnskap_kurs_linje_bekreftet`. **Angre:** `git revert` på commiten «Regnskap: bekreft banklinje til kurs».
- 2026-12-14 · Regnskap iOS 1.82 / Mac 1.1.33: fakturalista på kurssiden har stedet som tittel og kategorien liten under, små haker (grønn = bekreftet, grå = ikke ennå) og sveip for å bekrefte; kjøpssiden er strammet inn (navn, beløp og betaling øverst, bilag med logisk navn, korte rader, «Hører ikke hit?») med grønn Bekreft i søylen som går til neste. Hvorfor: Tor ville bekrefte kostnadene én og én og fant kjøpssiden uoversiktlig (siste skisse valgt 14.12). Angre: `git revert` på commiten «Regnskap: bekreft kostnader én og én».


## 14.12.2026 – Regnskap iOS 1.84 / Mac 1.1.35: «Ferdige kurs» nederst på Salg
- Hva: lenken «Ferdige kurs» (historikken) står nå nederst på Salg, etter fakturautkastene, i stedet for midt mellom kursene og utkastene. På Kurs-siden står den som før.
- Hvorfor: Tor 14.12.2026: «bør vel heller bare stå i bunn … ineffektivt og rart at det står midt i».
- Angre: fjern `visFerdige: false` i SalgView og `FerdigeKursLenke()` nederst i SalgView.

## 14.12.2026 – Regnskap iOS 1.85 / Mac 1.1.36: fakturautkastene på Salg som kurskortene, påminnelse via Fikens betalingspåminnelse
- Hva: hver rad under fakturautkastene (f.eks. Profilprodukter) har ikon, kunde og sum i tittelfargen, blå «I utkast, ikke sendt» og blå brikker med varene og antallene i utkastet. Trykk og ··· gjør det samme som før. «Send påminnelse» lager nå en ekte betalingspåminnelse i Fiken (14 dagers ny frist, uten gebyr) og sender den, i stedet for å sende fakturaen på nytt.
- Hvorfor: Tor 14.12.2026: «Det i rødt er kjedelig. Kan vi gjøre lignende der også» (skisse godkjent: «push skissen»), og «påminnelsen via fiken på rett måte».
- Angre: rad-HStacken i SalgView (utkastGrupper) og send()/betalingspaminnelse() i PaminnelseView (Oppfolging.swift).

## 14.12.2026 – Almanakk (og kalenderen i Brev): vakter uten parentes i måneden, kort som stopper halvveis, lesbare vaktnotater
- Hva: i månedsoversikten (iPhone og Mac) vises vakter i jobbkalenderen uten parentesen bak («Kveld (fuel)» → «Kveld»); hendelseskortet, dagslista og widgetene viser hele tittelen. Hendelseskortet åpner aldri høyere enn halvveis (stoppet `.medium` lagt til). Notatene på vakter vises lesbart: turen delt på linjer, det i parentesen som overskrift, strekning og tognumre tydelig, tider og varighet (uten dagsverknummer, gjentakelse og turnusnavn, Tor 14.12), én oppgave per linje (gangtid dempet), TPO-endringer i oransje – i stedet for tre grå linjer som ble kuttet.
- Hvorfor: Tor 14.12.2026: parentesen tar for mye plass i månedsoversikten; jobbkortene «ryker helt til topps»; beskrivelsen var «helt uten linjeskift og formatering så det er veldig grå boks».
- Angre: `JobbNotat.kortTittel` i CalendarMonthView/MacMonthView, `.medium` i FitSheet (EventDetailView), `JobbNotatVisning` i EventDetailView/MacEventDetail (felles/Kalender/JobbNotat.swift).
- 14.12.2026: hendelseskortet på iPhone viser ikke lenger raden «Ingen varsel» (Tor: «Jeg trenger heller ikke se «ingen varsel» når det ikke er varsel»). Varsel legges til via Rediger. Angre: `m != -1` i EventDetailView.
- 14.12.2026: vaktnotatene på hendelseskortet viser bare det i parentesen (overskrift), strekningen og tognumrene én gang. Turnummer, tider, varighet og oppgavelista vises ikke (ligger i Jobb). Ukvitterte TPO-endringer vises fortsatt i oransje. Tor: «Den listen er for lang … du lister tognr to ganger». Angre: `rader` i JobbNotatVisning.

- 14.12.2026 Regnskap (kurssiden og banklinja): banklinje uten kvittering spør «Hører den til kurset?» med Hører til / Hører ikke til; stegene kommer etter bekreftelsen. Bekreft-knappen på banklinja flyttet fra bilaglista til egen grønn del øverst. Før: tre steg med en gang og stor «Hører ikke til»-knapp; bekreft lå under «Be om kvittering».
- 14.12.2026 Regnskap (kjøpssiden fra fakturalista): ny del «Hvorfor <forening>» med påmeldingsarket og fakturalinja som dokumentasjon; detaljene (Gjelder, Konto, Leverandør, linjer) samlet bak én grå linje. Før: alle detaljradene åpne og bilagsraden øverst.
- 14.12.2026 Regnskap (kurssiden): «Ikke sendt ennå – utkast i Fiken» slått sammen med «Klart til faktura» per mottaker. Før: to seksjoner for samme mottaker.
- 14.12.2026 Regnskap (kurssiden): merket «Avvist N» fjernet; «+ Legg til» viser forslagene øverst og det avviste nederst i rødt. Før: to merker.
- 14.12.2026 Regnskap (Salg og «Legg til»): «✓ Alt er kommet inn» vises bare når alt i «Legg til» er brukt, ikke aktuelt eller aldri kurs. Ny knapp «Aldri kurs» på radene i «Legg til» (avvist på alle kurs, rødt nederst, kan angres). Knappene bryter til ny linje når de ikke får plass. Overskriften «Avvist av deg for dette kurset» heter nå «Avvist av deg». Det avviste lagres i databasen, så iPhone og Mac er like. Før: merket så bare på kategoriene; avvist lå bare på enheten.
- 14.12.2026 Almanakk (søylen på iPhone, verktøylinja på Mac): ny knapp «Bursdager» (gave) etter hurtigknappene for sett – omriss når bursdagene er skjult, fylt når de vises; trykk slår «Skjul bursdager» av/på. Flyttes til «…» før Kalendere og «+» når søylen er full. Før: bare bryteren i Innstillinger.
- 15.12.2026 Brev iOS (skrivevinduet): Minimer står i søylen under Send også med tastaturet oppe (kan forsvinne når Dynamic Island gjør søylen kort; finnes fortsatt i «…» i Til-linja). Før: bare Send i søylen med tastaturet oppe.

## 15.12.2026 – Gjøreliste: «Flere valg» (skisse B)
Tre prikker i oppgaven (iPhone, Mac, nettsiden) med «Legg bort: Noen uker / På ubestemt tid» og «Stryk fordi: Var allerede gjort / Ikke viktig / Stemmer ikke / Ikke lag flere sånne», samme valg i langt trykk. Ny seksjon «Det Claude har lært» i Innstillinger. Angre: fjern `FlereValgMeny` fra arket og `LaertSection` fra innstillingene.

## 15.12.2026 – Regnskap: «Kvittering ettersendes» (skisse A)
Ny flis «Kvittering ettersendes» under «Må letes opp» på Superføring, ny side for saken (finn kvitteringen → send til forbundet) og utkast-ark med Send. I Send faktura: grå linje under «Mangler kvittering». Angre: fjern `kvitteringFlis` i Superforing.swift, `KvitteringEttersendes.swift`, linja i `avvikRad` i FakturaSend.swift og `uten_kvittering` i sendingen.


## 15.12.2026 – Regnskap: «Grunnlag» i fakturautkastet (skisse godkjent)
Ny del «Grunnlag» i FakturaEditor for utkast med varer i `regnskap_grunnlag_vare` (profilproduktene), og ny linjeside med skjemasvar, prisen underveis (bare når den finnes), fakturaene og utregningen. Angre: fjern `GrunnlagSeksjon`-linja og `.task(id: kunde?.id …)` i FakturaEditor.swift og fila Grunnlag.swift.
- 15.12.2026 Regnskap iOS 2.6 / Mac 1.1.57: bilagsraden (BilagRad) – beløp og ··· på linja under navnet, beløp ikke dobbelt, «Arrkom». Tilbake: commit før denne, regnskap-ios/Regnskap/BilagVisning.swift og InnboksView.swift.

- 15.12.2026 Almanakk (og kalenderen i Brev): samme Google-kalender abonnert fra flere kontoer (f.eks. Møterom stort og privatkalenderen både på kasserer og privat) vises bare én gang – kopien skjules, ikke slått sammen. Kopien i kalendersettet som vises vinner. Gjelder også varsler, widget og klokka. Før: samme hendelse to ganger i to farger.
- 15.12.2026 Almanakk og Brevs kalender (skisse A1): «Samme dag» uten dato/varighet; møterom med stiplet strek, dør-rute og romnavn; andres jobbkalendere med kalendernavn og uten knappene Rediger/Dupliser/Del/Slett (også Mac). Før: «tir. 15. des. · 8 t» under hver rad og knapper på alle hendelser.
- 15.12.2026 Almanakk og Brevs kalender: «+ Ny hendelse» nederst i søylen på hendelseskortet (samme dag, vanlig skjema; Mac: knapp i panelet). Trykk på en dag med bare én hendelse åpner kortet direkte. Før: + bare i hovedvisningen, og alltid dagsvisningen først.
- 15.12.2026 Almanakk og Brevs kalender: på den ytre skjermen åpner trykk på en hendelseslinje i måneden dagen (eller kortet når dagen har én hendelse), ikke hendelsen. Bånd åpner fortsatt hendelsen. Før: trykk på en linje åpnet alltid den hendelsen.
- 15.12.2026 Gjøreliste iOS 1.5.48: knappene på oppgavekortet (Gjort, Ikke nå, ⋯) og Hev/Demp fikk ikke plass på den ytre skjermen og ble sirkler/ovaler uten tekst. Nå på én linje når det er plass, ellers Gjort øverst og Ikke nå + ⋯ under (Prioritet: knappene under ordet). Hele teksten alltid.

- 15.12.2026 Almanakk/Brev (felles/KalenderSkjermer/EventEditorView.swift): trykk på sluttiden folder ut tidshjulet i skjemaet rett under tidsraden (dag-knapp over hjulet), i stedet for et ark med stor kalender og «Ferdig». Hendelsen lagres med ett trykk. Tor valgte skissen.

## 15.12.2026 – Brev iOS 0.190: Lagre-knapp på bilder i vedlegg
- Bildevisningen (Views/Vedleggsvisning.swift) har en synlig «Lagre»-knapp i søylen til høyre, under pila ›. Lagrer originalbildet i Bilder; knappen blir «Lagret» med hake en liten stund. Bare på bilder, ikke PDF.
- BrevInfo.plist fikk NSPhotoLibraryAddUsageDescription – uten den skjuler iOS «Arkiver bilde» i delemenyen.
## 15.12.2026 – Brev: mappen «Fra Claude»
- KI-knappen åpner mappen «Fra Claude» med alle Claudes utkast som kort (før: bare det eldste). Antall på knappen, rad i ☰ og på Mac. Angre: sett knappen tilbake til å åpne `claudeUtkast.forste` (se git-historikken for InboxView.swift/MainView.swift).
## 15.12.2026 – Regnskap iOS 2.8 / Mac 1.1.59: vedlegg på fakturautkast, tre forsøk før «Mistet nettforbindelsen»
- Utkastarket (FakturaEditor) har en ny seksjon «Vedlegg» under fakturateksten med vedleggene på utkastet i Fiken (navnelister, kvitteringer). Trykk åpner dem i den vanlige FilVisning. Edge regnskap-faktura/utkast_hent gir nå `vedlegg`. Angre: fjern seksjonen «Vedlegg» i FakturaEditor.swift.
- Brutt nettforbindelse (f.eks. når Tor sveiper bort fra appen et øyeblikk) prøves tre ganger (1 og 2 s opphold) før feilen vises – for databaseoppslag og Edge-handlinger som bare leser/lagrer utkast. Kall som lager eller sender noe i Fiken prøves ikke på nytt (fare for doble fakturaer). Angre: `medNyeForsok` i felles/Regnskap/RegnskapAPI.swift.
## 15.12.2026 – Brev: Tilbake-knapp i kalenderarket fra e-posten
- Kalenderen som åpnes fra en invitasjon/et forslag i en e-post (CalendarSheet) har «Tilbake» (‹) i stedet for haken «Ferdig», som så ut som å godta invitasjonen. Knappen gjør det samme som før: lukker arket uten å legge noe i kalenderen. Angre: sett tilbake ToolbarItem(.confirmationAction) med «Ferdig»/checkmark i Kalenderforslag.swift.
## 15.12.2026 – Brev: Lagre-knappen for bilder står i søylen
- «Lagre» i bildevisningen fløt midt på bildet. Nå er den en rund knapp med bare symbolet (pil ned i skuff) i søylen til høyre, rett over Del-knappen, og blir en hake når bildet er lagret. Angre: Vedleggsvisning.swift, `leggTilLagre`/`festOverDel`.
- Samme dag: dra ned for å lukke et bilde virket ikke når e-posten hadde flere bilder (nabobildene utenfor skjermen ble tatt for «zoomet inn»). Nå teller bare bildet under fingeren.
- Samme dag: alle knappene i bildevisningen synes når bildet åpnes; ett trykk på bildet skjuler alle (også Lagre og pilene), trykk igjen viser dem. Dobbelttrykk zoomer som før. Angre: `leggTilTrykk`/`trykket` i Vedleggsvisning.swift.
## 15.12.2026 – Regnskap iOS 2.9 / Mac 1.1.60: feil på fakturautkast vises øverst
- «Lag faktura» fra et utkast feilet i det stille (Fiken avviste, meldingen lå nederst i skjemaet utenfor skjermen). Nå står feilen øverst i utkastarket og lagres i app_feil (sted fakturautkast). Utkastet lagres alltid rett før fakturaen lages, så fakturadato og bankkonto er med. Angre: flytt de to feilseksjonene tilbake under «Fakturatekst» i FakturaEditor.swift.
## 15.12.2026 – Brev: ikke grått slør over lista
- iOS 26-sløret øverst i e-postlista vokste og dekket hele lista når du rullet i Sendt. Sløret er slått av øverst (`scrollEdgeEffectHidden(true, for: .top)` i InboxView.mailList), og dagsoverskriften («I dag») som står fast, har egen bakgrunn i appens farge. Angre: fjern de to i InboxView.swift.
## 15.12.2026 – Ro 0.1.0: ny app (Safari-utvidelse)
- Første versjon etter skissen med fem skjermer (første start, Verktøy, Fokus, menyen i Safari, blokkert side), Tor: «Bygg som skissen». Eneste avvik: første start har et fjerde steg «Åpne en nettside i Safari», fordi appen bare kan se at utvidelsen er på når Safari har spurt den. Angre: slett `ro-ios/` og `.github/workflows/ro-ios.yml`.
## 15.12.2026 – Brev: vedleggsliste, flytt mottakere, følg opp
- 15.12.2026 Brev iOS/Mac: vedleggene i skrivevinduet er en foldbar liste i stedet for bobler som rulles sidelengs (skisse A). Angre: sett `attachmentStrip`/`vedleggsliste` tilbake til ScrollView-versjonen fra commiten før.
- 15.12.2026 Brev iOS/Mac: mottakerbobler kan dras mellom Til/Kopi/Bcc og har «Flytt til …» i menyen; hele navnet vises (ingen «…»). Angre: fjern `.draggable`/`.dropDestination` og `flyttTil` i `MottakerFelt.swift`.
- 15.12.2026 Brev iOS/Mac: «Følg opp» på angre-boblen etter Send. Angre: fjern `FolgOppKnapp` fra `UndoSendBar` og Mac-boblen.

## 16.12.2026 – Regnskap: fakturautkastet tettere, utseende A og B
- 16.12.2026 Regnskap iOS/Mac: fakturaarket (`FakturaEditor`, både utkast og Ny faktura) har to utseender med bryter «Utseende A/B» øverst i søylen (standard B). A = kunde, dato+forfall på én rad, Referanser som egen side, linjene som rader på to linjer (antall × pris · konto, sum til høyre) og et lite linjeark ved trykk. B = som selve fakturaen: dato/forfall og referanser i to kolonner, linjene som tabell (Tekst, Antall, Pris, Sum) der tallene skrives rett i raden, Totalt nederst. Mva vises ikke lenger (Tor: «vi forholder oss aldri til mva»); mva-koden på linja beholdes. Kontoen foreslås ut fra tidligere fakturaer (samme linjetekst → samme kunde → mest brukt), og kontolista er sortert etter bruk. Angre: hent `regnskap-ios/Regnskap/FakturaEditor.swift` fra commiten før denne.

## 16.12.2026 – Brev: Fiken-knapp på kvitteringer
- 16.12.2026 Brev iOS/Mac: «Send til Fiken» vises nå også på kvitteringer/utlegg med bilde eller PDF (også skrivefeil som «Kvitering», «Kontonr»), ikke bare fakturaer med PDF (`Fiken.erKvittering`). Maskinlagde vedleggsnavn i lista vises som «Bilde», «PDF» eller «Vedlegg» (`VedleggMerke.lesbart`). Angre: fjern `erKvittering`-linja i `looksLikeInvoice` og `lesbart`-mappingen.
- 16.12.2026 Brev iOS/Mac: ny e-post står alltid fra kasserer-kontoen. Angre: fjern kasserer-linja i `MailStore.defaultAccountID`.

## 16.12.2026 – Brev: møtesvar samlet, utkastknappen
- 16.12.2026 Brev iOS/Mac: svar på møteinvitasjoner fra samme person samme dag er én rad («Kanskje på 6 møter»). Angre: fjern blokken «Svar på møteinvitasjoner» i `MailStore.collapseThreads` og `svar:`-parameteren på radene.
- 16.12.2026 Brev iOS: minimerte utkast er én knapp med `doc.text` i stedet for én blyant per utkast, borte fra leseren, og sendte utkast ryddes bort. Angre: hent `toolbar` i `InboxView.swift` og `MessageDetailView.swift` fra commiten før.
- 16.12.2026 Brev iOS/Mac: vedleggsmerket kutter aldri med ellipse; bilder med rar endelse heter «Bilde». Angre: sett tilbake `lineLimit(1)` i `VedleggMerke`.
- 16.12.2026 Brev iOS/Mac: samlede møtesvar vises i leseren som korte linjer (`MoteSvarLinje`), overskrift «Kanskje på N møter»; iPhone-samtalen (`MailStore.thread(for:)`) tar med alle svarene fra samme person samme dag. Angre: fjern `bareSvar`-grenene i `MessageDetailView.swift` og `ReaderView.swift`.

## 16.12.2026 – Regnskap iOS 2.11 / Mac 1.1.62: oppdater-knapp på Mac
Tor: «legg til refresh-knapper der jeg på ios kan trekke ned for å refreshe». Ny felles `.oppdaterbar { }` i
`regnskap-ios/Regnskap/Plattform.swift` erstatter `.refreshable` på alle de elleve stedene. iPhone: uendret (dra ned).
Mac: ↻-knapp i verktøylinja på de samme sidene, og ⌘R (Gå til → Oppdater) kjører oppdateringen til siden som vises.
Angre: bytt `.oppdaterbar` tilbake til `.refreshable` og fjern knappen i `Oppdaterbar`.

## 16.12.2026 – Regnskap iOS 2.12 / Mac 1.1.63: Send fra fakturaarket går til sendesiden
Tor: «Da må det stå det er at den går til EHF så det ikke er så forvirrende» og «her vil jeg velge annen kontaktperson
eller adresse». «Send til <kunde/e-post>» i fakturaarket (FakturaEditor) sendte rett med Fikens «auto» etter en
bekreftelsesboks – en egen sendeflyt ved siden av sendesiden. Nå åpner «Send» den samme sendesiden som resten av appen
(SendFakturaView): EHF/e-post vises og kan velges, forrige faktura står under. På sendesiden, ved e-post: kundens
adresse og kontaktpersonene fra Fiken som rader under adressefeltet – trykk for å bruke en (server: kunde.kontakter).
Angre: gjenopprett bekreftelsesboksen og send() i FakturaEditor fra commiten før.

## 16.12.2026 – Regnskap iOS 2.13 / Mac 1.1.64: laget, ikke sendt står i gruppa si (skisse A)
Tor: «Og dette er alt for lite synlig, grå bokser, virkelig?» – valgte skisse A. Fakturaer som er laget i Fiken men ikke
sendt, står nå øverst i samme gruppe som utkastene (gruppert på fakturateksten), med samme rad som utkastene: oransje
ikon, oransje linje «Faktura N · laget, ikke sendt», brikker med innholdet og en tydelig Send-knapp. Overskriften sier
«N ikke sendt, M utkast». Den grå lista «Opprettet, ikke sendt» nederst er fjernet. Angre: commiten før.

## 16.12.2026 – Regnskap iOS 2.15 / Mac 1.1.66: kvitteringer bare av seg selv på kursfakturaer
Tor: «driver du og legger ved kvittering på det som blir sendt nå? Når vi jacker opp prisene?» Sendesiden valgte alle
kvitteringene første gang på alle fakturaer. Nå bare på kursfakturaer (tekst med kursdager eller «kurs»). Andre fakturaer
viser i stedet «Legg ved kvitteringer» (binders) med teksten «Ingen kvitteringer følger med», og ingen er valgt.

- 16.12.2026 Brev iOS: vedleggslinja i skrivevinduet skjules mens du skriver (Til-linja viser 📎 N), lista foldes når du skriver videre; angre-boblene 6 s, Angre sending 6 s som standard. Angre: ta ut `skjult` i `attachmentStrip` (ComposeView.swift).

## 16.12.2026 – Regnskap iOS 2.17 / Mac 1.1.68: dokumentasjonen tilbake på sendesiden for alle fakturaer
Tor: «Du skulle jo ikke fjerne ikke-kurs, bare feilmeldingen om ikke kurs!» Delen med linjer og kvitteringer vises igjen
som før på alle fakturaer. Det som står igjen fra 2.14/2.15: kursdato-kontrollen bare på kursfakturaer, og kvitteringer
huket av av seg selv bare på kursfakturaer (ellers velger Tor dem selv).

## 16.12.2026 – Regnskap iOS 2.18 / Mac 1.1.69: e-postfeltet og adressevalget på sendesiden ser trykkbare ut
Tor: «syyyyykt vanskelig å skjønne at jeg kunne trykke på navnet … Dårlig design». E-postfeltet har nå teksten «Skriv
e-postadressen» (og ramme på Mac). Under står «Eller velg en adresse fra Fiken:», og hver adresse har person-ikon i
appens farge og «Bruk» til høyre (hake når den er valgt).

## 16.12.2026 – Brev Mac 0.149: emoji-knapp i skrivevinduet og markert øverste adresseforslag
Tor: «Jeg vil ha knapp i Brev for å legge til emoji» og «kan øverste forslag være markert i blått og med teksten
"Trykk tabb"». Ny knapp (smilefjes) mellom Aa og binders i verktøylinja (og i svarlinja inne i e-posten) åpner
Apples egen emoji-velger der markøren står (samme som ⌃⌘Mellomrom). Det øverste adresseforslaget i Til/Kopi/Bcc
har nå blå bakgrunn, hvit tekst og et lite «Tab ⇥»-merke – det er det Tab og Retur allerede valgte. Angre: ta ut
emojiKnapp og variabelen `først` i forslagsliste() i MacComposeView.swift.


## 16.12.2026 – Brev iPhone/Mac: invitasjonskortet kortere, e-posten under
Tor: «kan ikke hele den stå som standard som e-post body … kortes ned litt … ikke noe stort redesign». Skisse godkjent («push»).
Arrangør og deltakere på én linje, svaret som én liten linje, e-posten vises under uka uten «Åpne tilhørende melding», møteteksten
ikke dobbelt i kortet, Googles gjentatte detaljer ryddet (Vis original viser alt). Angre: knappen og `showRelated` i
MessageDetailView.swift, `visNotater` i InvitationCard, punkt 9 i Historikk.ryddJS.

## 16.12.2026 – Møter Mac/iPhone/artefakt: «Det som ble sagt» viser hele referatet
Tor: «tungvindt å finne oppsummeringen … der jeg kunne tenke meg å se Kort sammendrag … godt lesbart med god formatering og overskrifter». Skisse godkjent («bygg og push»).
Hele referatet med overskrifter (sammendrag, hovedpunkter, beslutninger, oppgaver, uavklart) i stedet for bare det korte sammendraget; «Ingen sammendrag ennå.» skjules i Magasin når referatet finnes.
Angre: `HeleReferatet` i MoteMagasin.swift og bruken i `detSomBleSagt` (MoteMagasin.swift og MoteView.swift), `heleReferatet()` i mote-web/artefakt.html.

## 16.12.2026 – Innboks: «Ikke vurdert ennå»
Vedlegg i kasserer-e-posten som den daglige gjennomgangen ikke har vurdert, vises nå under «Fra e-post» med en liten oransje merkelapp «Ikke vurdert ennå» i stedet for å være skjult (Tor). Vurderte som ikke hører hjemme, er fortsatt skjult.

- 16.12.2026 Gjøreliste (iPhone, Mac, nett): «dager på rad» og «ny ukerekord» ut av den grønne toppen og brikkene; inn «X gjøremål gjort og Y andre ting» og brikken «+Y andre». Angre: tilbakestill commiten.

- 16.12.2026 Brev Windows: ny del Stemme i Innstillinger, pil for mikrofonvalg ved mikrofonknappen, versjonsnummer ved Innstillinger.
- 16.12.2026 Brev Windows: Claude-knappen nederst i venstremenyen og Claude-vinduet (tilbakemeldinger som bygges senere).

- 17.12.2026 Almanakk/Brev (iPhone, Mac): møteromsdelen i skjemaet – begge rom som egne rader med status og egen Book/Fjern (før: én knapp + «Velg et annet rom»), ny rad «Andre rom i Møllergata» til Loopbooking. Fil felles/Kalender/Moterom.swift. Angre: tilbakestill commiten.
- 17.12.2026 Brev Mac: sidemenyen – radene øverst og Mapper er én liste som kan dras i egen rekkefølge (Tor: «flytte Sendt over Innboks»); overskriften «Mapper» er borte. Utsatt viser alltid antallet, også 0 (også iPhone-menyen). Mottakerbobler på Mac: klikk markerer (⌫ fjerner), høyreklikk gir menyen, boblene kan dras mellom Til/Kopi/Bcc. Innboks-raden «Gjøremål» vises ikke i Festet. I Sendt står svaret ditt åpent, resten av samtalen lukket. Angre: tilbakestill commiten (rekkefølgen ligger i brev.mac.sidemenyRekkefolge).
- 17.12.2026 Brev Mac og iPhone: ny mappe «Venter på svar» (Mac: rad i sidemenyen med antall, iPhone: i ☰-menyen, åpnes som ark) med alle «Påminn meg hvis ingen svarer», det som har gått ut først. Raden er den samme som «Venter på svar» øverst i innboksen (flyttet ut som MacOppfolgingRad / OppfolgingRad). Tor valgte skissen 17.12. Angre: tilbakestill commiten.
- 17.12.2026 Regnskap Mac: Superføring-økta – sidemenyen skjules mens du fører, smal linjeliste (dato · navn · beløp på én linje), føring og bilag får resten (skisse A). Minste vindusbredde 1060 så sidemenyen ikke kuttes. Angre: tilbakestill commitene.

## 17.12.2026 – Ro 0.1.3: Indre skjerm
- Ny gruppe «Indre skjerm» nederst i Verktøy med siden Indre skjerm (Som Safari / Zoom ut / PC-visning, størrelse, mindre overskrifter). Ny rad «Indre skjerm her» i menyen i Safari og under hvert nettsted i Nettsteder. Tor valgte skissen («Ja»).
- Angre: `git revert` på commiten.

## 17.12.2026 – Gjøreliste iPhone/Mac/nettside: grunnen i «Lagt bort»
- Den grå linja i «Lagt bort» viser hvorfor oppgaven venter når kjøringene har skrevet en grunn («Bursdagen er 16.1. Den kommer tilbake om 30 dager.»). Ingen ny side eller knapp. Tor sa «Ja».
- Angre: `git revert` på commiten (kolonnen `snooze_grunn` kan bli stående).

## 17.12.2026 – Gjøreliste-widgeten når dagsmålet er nådd (skisse A)
Stor og mellomstor widget: grønn poengtopp som i appen og bonuskort (stiplet sirkel, stedssymbol, «+poeng») når dagsmålet er nådd. Før målet: uendret. Ringen viser hele poengtallet (krymper i stedet for «14…»). Angre: tilbakestill `gjoreliste-ios/GjorelisteWidgets/GjorelisteWidgets.swift` til commiten før.

## 18.12.2026 – Regnskap: KI-linja på forsiden viser Regnskap live
Første linje i KI-raden øverst i Superføring er nå «Sist vurdert HH:MM · N venter på Claude» (Regnskap live, hvert 10. minutt). Andre linje heter «Ukessjekk …» og viser neste fredag 20:41 (KI-sjekken er ukentlig reserve). Samme rad, samme plass – Tor godtok skissen («ser ikke forskjellen … det er jo en god ting»). Angre: `git revert` på commiten «Regnskap iOS/Mac: …live».

## 18.12.2026 – Brev iPhone/Mac: linje under vedlegget
Under filnavnet på et vedlegg står det som alt er lest og hvor langt det har kommet, i liten grå tekst: «Faktura LO Media · 18 818,75 kr · forfall 30.10 · Ført i Fiken». Ingen linje når ingenting er lest. Mac: samme linje under kortet. Tor godtok skissen. Angre: `git revert` på commiten «Brev iOS/Mac: …vedlegg».

## 18.12.2026 – Brev iPhone/Mac: «Sendt til Fiken» huskes på alle enheter
Feilretting, ikke nytt design. «Send til Fiken» lagres også i databasen (`brev_fiken_sendt`), og ligger samme fil (sha256) alt i Fiken-innboksen eller på et ført kjøp, viser kortet «Sendt til Fiken» i stedet for å spørre igjen (Tor: Høgenhoff-fakturaen han alt hadde sendt). Angre: `git revert` på commiten.

## 18.12.2026 – Regnskap: «Ikke foreningens bilag – fjern» i Bilag uten betaling
Ny knapp nederst i kortet (samme stil som «Ikke kurset»): bilaget forsvinner med en gang, angre-boble i 6 sekunder, så slettes det fra Fiken-innboksen (Fikens papirkurv) med den samme funksjonen som rydder brukte bilag. Tor: et bilag lastet opp ved en feil (verneutvalgets kvittering) ble liggende uten vei ut. Knappetekstene i kortet brytes nå over flere linjer i stedet for å kuttes med «…». Angre: `git revert` på commiten.

## 18.12.2026 – Tors verktøy 0.7.6: «Fjern noe på siden» og «Spør før nye faner»
Tor valgte den tegnede skissen («ja bygg de tre skissene», popupen skal springe ut fra T-ikonet). T-menyen får tre nye rader: «Fjern noe på siden», «Fjernet her: N ting – Vis igjen» og «Nye faner her: Spør/Tillat». Når en nettside vil åpne ny fane, åpner menyen seg selv med spørsmålet øverst. Innstillinger > Mas får «Spør før nye faner» og to lister. Angre: `git revert` på commiten.

## 18.12.2026 – Brev iPhone/Mac: ✦ Gjøremål alltid i søylen (ønskeliste, skisse A)
Den oransje «Gjøremål +N»-knappen i leseren (som bare viste seg med gjøremål/forslag) er byttet ut med ✦ (`sparkles`) som alltid står i søylen (Mac: verktøylinja): grå = lag gjøremål, blå med merke = Claude har forslag, grønn = ligger i Gjøreliste. Arket viser «Ligger i Gjøreliste», gjøremålet som i Gjøreliste (tittel, grå notat, frist, poeng), «Huk av og arkiver», ny «Arkiver, behold gjøremålet» og «Åpne i Gjøreliste». Tor valgte «Bygg nå» på skissen. Angre: `git revert` på commiten «Brev iOS …/Mac …: ✦ Gjøremål» (tabellen `brev_behold_gjoremal` og sjekken i `innsamling.epost_arkivert` kan bli stående).

## 18.12.2026 – Tors verktøy 0.7.7: finere spoling i lange videoer
Ny modul `scrubbing` (skisse A, valgt av Tor). I videoer på 3 timer eller mer (alle nettsider, YouTube viktigst) vises tre små merkelapper over tidslinja når musa er over spilleren: «Del 1 · 0:00–1:05» osv. Klikk på en del bretter ut en egen tidslinje for bare den delen i et mørkt felt med blå kant; dra for å spole, Esc eller samme del lukker. Spillerens egen tidslinje er urørt. Slås av med «Finere spoling i lange videoer» i Innstillinger > YouTube (og i T-menyen på YouTube). Angre: `git revert` på commiten.

- 18.12.2026 Almanakk/Brev (felles/KalenderSkjermer/EventEditorView.swift): trykk på sluttiden lukker tastaturet og ruller skjemaet så hele tidshjulet synes; trykk i tittel/sted lukker hjulet igjen. Før: hjulet foldet seg ut bak tastaturet. Tor valgte skissen («Ja»).

## 18.12.2026 – Gjøreliste iPhone/Mac/nettside: nye poeng, Hjemme-ringen, «Dagens hjemmeting» og kortet «Klar til å trykke»
Tor valgte skissen i chatten («ok push bygg»).
- **Poeng:** en oppgave gir halve scoren (prioritet 5/15/25, frist 0–10, Claudes høyeste hast 0–10) + 1 poeng annenhver dag den har ligget, uten tak. Synker aldri mens den ligger (`tasks.hast_maks`). Husarbeid gir 15 + min/3 (maks 25), hurtigknappene 15–20 per trykk (som i Tody). Dager før 18.12 regnes som før. Kapselen på radene er den samme, bare tallet er nytt.
- **Hjemme-ringen** til høyre for det store tallet (i hvitt nederst til høyre når dagsmålet er nådd): husarbeid i dag mot dagens mål (1, 3 på fridager, config `hjemme-mal`). Full ring gir +25. Poengtallet og stripa har samme størrelse.
- **«Dagens hjemmeting»:** 2–3 husarbeid øverst til ringen er full. Erstatter husarbeid-seksjonen nederst – Tor godtok at det bryter «husarbeid fortrenger aldri gjøremål», siden det er høyst 3 rader som forsvinner når ringen er full. Hele husarbeidslista: sidepanelet, og raden «Husarbeid» nederst på den ytre skjermen / smal nettside.
- **Kortet «Klar til å trykke»** etter de tre første oppgavene (ett om gangen) for oppgaver som har ligget 14+ dager og har et forslag fra Claude: Purr / Ring / Åpne / Godkjenn, resten bak ⋯ (Åpne oppgaven, Lagre i Kontakter, Del opp, Legg bort noen uker, Avvis forslaget, Stryk). Utkastet vises på to linjer, trykk for hele.
- **Kombo er fjernet** (Tor: irriterende).
- Angre: `git revert` på commiten «Gjøreliste iOS/Mac/nett: nye poeng …». Databasen (`hast_maks`, `hjemme_bonus`, `hjemme-mal`) kan bli stående.
- Tillegg samme kveld: «Vis N andre» nederst i «Dagens hjemmeting» blar videre i husarbeidet på samme sted (Tor ser aldri sidelistene).

## 18.12.2026 – Gjøreliste iPhone/Mac/nettside: Del opp i steg, to forslag og «Gjør noe annet» i kortet
Tor godkjente skissene («Bra bygg dette»). Kortet «Klar til å trykke»: sirkel for å krysse av, +poeng, to likestilte knapper (ikke én uthevet), grå linje med hva forslaget bygger på, ⋯ med Gjør noe annet / Åpne oppgaven / Lagre i Kontakter / Del opp / Legg bort / Stryk. «Avvis forslaget» er tatt ut (erstattet av Gjør noe annet). Del opp lager stegene med en gang fra oppdelingen Claude har gjort i kjøringen; bare neste steg vises, i kortet, med «Steg N av M» som viser resten. Angre: `git revert` på commiten «Gjøreliste iOS/Mac/nett: Del opp i steg …» (kolonnene kjede_id/steg/steg_av kan bli stående).

## 18.12.2026 – Gjøreliste iPhone/Mac/nettside: «Si noe om denne»
Fritekstfelt nederst i kortet «Klar til å trykke» og øverst i en åpen oppgave. Claude (Opus via Edge-funksjonen gjoreliste-si) leser oppgaven og e-postene rundt og gir 2–3 valg; trykk = gjort med Angre. «Gjør noe annet» i ⋯ er fjernet (erstattet av feltet). Tor valgte skissen («Ja»). Angre: `git revert` på commiten «Gjøreliste iOS/Mac/nett: Si noe om denne».

## 18.12.2026 – Gjøreliste iPhone/Mac/nettside: «Si noe om denne» i bakgrunnen, «lootbox light», sveip bort, flere valg
Tor godkjente den interaktive skissen og ba om push. Låst grønn rad med spinnende ring mens Claude jobber, gave + risting + dunk når klart, boks som åpnes med glimt og valg som glir inn, sveip bort forslag, ta flere valg, «Fortell mer» og «Ferdig» med lukkeanimasjon. Rettet samtidig: ajour-teksten i «Dagsmålet er nådd»-boksen gikk inn under Hjemme-ringen (feiljakt gjoreliste-dagsmal-tekst-under-hjemme-ring) – ringen har nå egen plass. Angre: `git revert` på commiten «Gjøreliste iOS/Mac/nett: Si noe i bakgrunnen …».

## 18.12.2026 – Brev Windows: dubletter, Arkiver på raden og «✦ Hva gjør vi med denne?»
- Samme e-post i flere kontoer vises én gang (kontoer som skjuler dubletter, som på iPhone/Mac); handlinger gjøres på alle kopiene.
- Arkiver-knapp på hver rad i lista (bare Windows).
- Claude-kortet rett under e-posten: valg å klikke seg gjennom, retninger til i morgen, mikrofon. Tor godkjente skissen og ba om knappen under e-posten, ikke i verktøylinja.
Angre: `git revert` på commiten «Brev Windows: dubletter, Arkiver på raden og Hva gjør vi med denne».

## 18.12.2026 – Gjøreliste: flere klar-kort, ✦, 12 rader
Opptil fire «Klar til å trykke»-kort spredt i lista (etter rad 3/6/9/12), ✦ på klare oppgaver uten kort, 12 rader om gangen, knapper på én linje (ViewThatFits), «Åpne oppgaven» ut av ⋯-menyen. iPhone, Mac og nett. Tilbake: forrige commit.

## 18.12.2026 – Gjøreliste iOS 1.5.70 / Mac 1.1.56: knappene i klar-kortet
Purr/Åpne/Godkjenn i «Klar til å trykke» ble høye piller med bare hake (Label i .bordered). Nå KnappEtikett, som Gjort/Ikke nå siden 15.12. Også sorteringsrunden og «Sett tilbake». Ny feil-sjekk: label-knapp.

## 18.12.2026 – Gjøreliste iOS 1.5.71 / Mac 1.1.57: knapperaden i klar-kortet på én linje
⋯ opp i overskriften, knappetekst i listeskrift, ingen hake-symbol på «annet», regel for knappetekst (vanlige ord, ~24 tegn til sammen). Knappetekstene på de klare oppgavene skrevet om. Tilbake: forrige commit.
- 18.12.2026 Brev Windows: Claude-svaret under e-posten fikk «Skjul» som folder det til én linje (trykk for å vise igjen). Angre: fjern TegnFoldet og Skjul-knappen i brev-windows/Brev.App/Views/ClaudeKort.cs.

## 19.12.2026 – Ro: «Mindre» i Fjern noe på siden
Ny knapp ved siden av «Større», går ett steg tilbake mot det Tor trykket på. Angre: fjern knappen i `ro-ios/Utvidelse/moduler/plukk.js`.

## 19.12.2026 – Gjøreliste (iPhone, Mac, nettsiden): runde med Tors feil og ønsker
Toppen (skisse A): «God dag» borte, pokalen (ukas beste) ut av brikkene – vises når du trykker på det store tallet; brikkene ruller aldri sideveis, tekstene kortes når det er trangt; liten pil ved Ajour (grønn ned = tar innpå, grå opp = flytter seg fram). Innstillinger: Historikk rett under Lista (tre siste + «Vis alle», også valgene i «Claude foreslår»), forklaringsteksten og «Standard prioritet» fjernet, «Det Claude har lært» bare når den har innhold. «Claude foreslår»: animeres bare første gang, boksen står til Ferdig også når et valg legger oppgaven bort, sveip stjeler ikke lenger loddrett rulling, Enter = Send, feltet rulles opp over tastaturet. «(Tody)» → lite hus-ikon. Søppel-menyen: alle stegene i ett rutenett i stedet for kjeder side om side i sideveis rulling. Lagt bort ut av lista teller i dagsmålet (en tredjedel av poengene, én gang per oppgave per dag). Angre: forrige commit for gjoreliste-ios/, gjoreliste-mac/ og gjoreliste/.

## 19.12.2026 – Gjøreliste runde 2
Hvit liste uten grå kant (plain), trykk på oppgave = «Si noe»-feltet spretter ut (ⓘ åpner oppgaven), «Claude foreslår» uten egen boks, «5 av 23 oppgaver» ved tallet, Hjemme-ringen uten hurtigknappene, tannhjul i egen kapsel, lukkeknapp ✕ i ark, Angre i Historikk, «Hent tilbake» under tittelen, Venter-knappene rettet, «Innlogget som» ut av lista. Angre: forrige commit for gjoreliste-ios/, gjoreliste-mac/ og gjoreliste/.
- 19.12.2026 Gjøreliste: den hvite lista (plain) trukket tilbake etter en halvtime – grå bunn med hvite bokser igjen (Tor: «tung og firkantet»).
- 19.12.2026 Gjøreliste: tettere rader (poengkapselen tar ikke lenger 44 pt høyde i raden), husarbeid i vanlig skrift. Angre: fjern `.padding(.vertical, -10)` på ImportanceMenu.
- 19.12.2026 Gjøreliste: husarbeidsmenyen vannrett eller loddrett (innstilling), åpner til venstre for søylen, trykk på ikonet lukker. Rutenettet fjernet. Angre: forrige commit.
- 19.12.2026 Gjøreliste: stokke-knapp i overskriften «Dagens hjemmeting» i stedet for raden «Vis 3 andre»; Tody-titler «Gjøremål · rom» med rommet i grått (gamle titler i backup.tody_titler_20261219). Angre: forrige commit + titlene fra backupen.
- 19.12.2026 Gjøreliste: Hjemme-ringen større (70 pt) uten ordet «Hjemme» (skisse A); ringeknapp med navn og nummer ved feltet som spretter ut (skisse B); uka fra kalenderen med «Behold» i avtale- og kollisjonsoppgaver (tasks.avtale, rpc gjoreliste_uke); «Lukk tastaturet» over tastaturet; «+N andre» med grønn hake; Ajour med likhetstegn; «Vis 5 til» uten hopp. Angre: de to siste commitene for gjoreliste-ios/, gjoreliste-mac/ og gjoreliste/.
- 20.12.2026 Alle appene (feiljakt, Tor: «fiks alle disse og alle andre fra feilregisteret nå»): knapper med ramme bruker ikke lenger `Label` (ble høy pille uten tekst når raden var trang) – `KnappEtikett` er flyttet til `felles/Sources/Felles/KnappEtikett.swift` og brukt i Regnskap, Brev, Jobb, Almanakk, Referat, Gjøreliste Mac og kalenderskjermene; lange tekster er `HStack { Image; Text }` som brytes. Høydene er holdt som før. Angre: denne dagens commits per app.
- 20.12.2026 Regnskap Mac: minstebredden på vinduet 1060 → 1140 og høyre rute 600 → 610 (sidemenyen ble kuttet i venstrekanten). Angre: tallene i `RegnskapApp.swift` og `MacHoved.swift`.
- 20.12.2026 Kalender Mac (Almanakk og Brev): høyreklikk i tidsrutenettet heter «Ny hendelse her» (før «Ny hendelse kl. HH:MM» med feil tid) og bruker tiden der musa står. Angre: `felles/KalenderSkjermerMac/MacTimeGrid.swift`.
- 20.12.2026 Løft iOS 0.4.0 (designgjennomgangen, Tor: «gjør forbedringene på Løft for iPhone»): legg til og bytt øvelse selv under økta – «Bytt» ved Usikker/Opptatt, «Legg til øvelse» nederst i «Resten av økta» og i den tomme skjermen, begge også bak prikkene; ett felles søkeark (`OvelseVelger.swift`) med øvelser du har gjort, utstyret og et grunnbibliotek; angre-boble. Angre: revert commiten.
- 20.12.2026 Ro (designgjennomgangen): synlig «Nullstill» nederst på nettstedsiden (i tillegg til sveipet, angres i boblen); ikonene i Ro-menyen i Safari er innebygde SVG-er (SF Symbols-stil) i stedet for tegnene ◐ ◫ ☝︎ ⊘ ⏸︎ ⚙︎. Angre: commiten for ro-ios/.
- 20.12.2026 Gjøreliste (designgjennomgang): sveip «Stryk» spør «Stryk fordi» med de samme valgene som ⋯ (iPhone, Mac, nettsiden); husarbeid-stegtitler brytes i stedet for å kuttes med «…». Angre: denne commiten for gjoreliste-ios/, gjoreliste-mac/ og gjoreliste/.
- 20.12.2026 Løft iOS 0.4.1 (designgjennomgangen): knappen «Klar» på hvilekortet i økta heter «Hopp over hvile» med symbol (låseskjermens «Klar» er uendret). Angre: revert commiten.
- 20.12.2026 Brev Mac og Windows (Tor: «sett opp designsjekken for brev på Mac og Windows så jeg slipper elipsene»): designsjekken dekker nå `brev-mac` og `brev-windows`. Mac: 16 steder med «…» rettet – emne og mottakere i Utboks, emnet i treffene i «Lag regel» og i svarlinja, avsendernavnet i lista, undertekst og «ferdig»-tekst på gjøremålet, kalendertitler og kalenderforslaget brytes nå over flere linjer; i uke-kalenderen kuttes titlene i kanten uten «…», og trykk på en dag viser hele titlene. Forhåndsvisning (e-posttekst, lenkeadressen) er merket `kutt-ok`. Windows: bare forhåndsvisning kutter. Angre: denne commiten.
- 20.12.2026 Møter iPhone (FORSLAG, grenen forslag/moter-magasin-iphone): Magasin-toppen og den røde opptakstripa fra Mac som valg i Innstillinger → Utseende (standard Klassisk). Angres ved å velge Klassisk liste, eller ved å ikke flette grenen.
- 20.12.2026 Almanakk iPhone/Mac (designgjennomgang): feil fra Google Kalender vises som banner øverst med tjeneste, feilkode, «Prøv igjen» (sender den avviste endringen på nytt) og ×, ikke popup; lagres i `app_feil`. Den ubrukte «Kunne ikke lagre»-popupen i skjemaene er fjernet. Angre: commiten «Almanakk 0.13.62».
- 20.12.2026 Almanakk iPhone/Mac og Brevs kalender (designgjennomgang): Slett virker med en gang med angre-boble; valgboks bare for serier og møter med andre, uten tittel, knappene sier hele handlingen. Mac-menyen «Slett …» heter «Slett». Angre: commiten «Almanakk 0.13.63».
- 20.12.2026 Almanakk iPhone (designgjennomgang): Finn et tidspunkt har svarfrist i detaljen, Avlys og Slett, og «Finn ledige tider» som på Mac. Angre: commiten «Almanakk 0.13.64».
- 20.12.2026 Brev iPhone/Mac (designgjennomgangen): popupen «Det gikk ikke» og «Feil i adressen» er byttet med et feilbanner øverst (tjeneste, feilkode, «Prøv igjen»/«Bruk …», ×; lagres i app_feil) – `Models/Feilbanner.swift`; sletting i Utboks skjer med en gang med angreboble (før «Slette e-posten?»); Mac-skrivevinduet lagrer kladden når du lukker uten å spørre, og har egen «Forkast»-knapp med angreboble i hovedvinduet; «Fikk ikke forkastet utkastet» har knappen «Behold utkastet i lista» (før «OK»); kontoene i Innstillinger har synlig pause/fortsett-knapp i tillegg til sveip. Angre: denne commiten for brev-ios/ og brev-mac/.
- 20.12.2026 Gjøreliste iOS: trykk på et varsel åpner gjøremålet (task_id) eller, uten gjøremål, et infopunkt med hele teksten, tid, kilde og detaljer i arket som en åpen oppgave (`VarselDetaljView` i PushVarsler.swift); varslene lagres i `gjoreliste_varsler`. Angre: revert commiten (tabellen kan stå).
- 20.12.2026 Regnskap (designgjennomgang): én felles popup «Beløpet på bilaget» (`SkrivBilagsbelop`) og én felles «Endre navn på bilaget» (`EndreBilagsnavn`) i `BilagPopuper.swift`, brukt i BelopIBilag, EpostForslag, Innboks, BilagVisning og Kurs; knappene sier hele handlingen; «Be om kvittering» uten «…». Angre: denne commiten for regnskap-ios/.
- 20.12.2026 Løft iOS 0.4.2 (designgjennomgangen): tannhjul på I dag åpner Innstillinger (navn, senteret, Venner, Logg ut). Ny venneliste (`Innstillinger.swift`, `VenneListe`) med Godta/Avslå på forespørsler, Fjern med angre-boble, vennekode å sende og lime inn; samme liste åpnes fra Venner-fanen. Database: trening_deling status «forespurt», ny tabell trening_navn. Angre: revert commiten (databasen tåler gammel app).
- 20.12.2026 Brev iPhone/Mac (designgjennomgangen): popupen «Det gikk ikke» og «Feil i adressen» er byttet med et feilbanner øverst (tjeneste, feilkode, «Prøv igjen»/«Bruk …», ×; lagres i app_feil) – `Models/BrevFeilbanner.swift`; sletting i Utboks skjer med en gang med angreboble (før «Slette e-posten?»); Mac-skrivevinduet lagrer kladden når du lukker uten å spørre, og har egen «Forkast»-knapp med angreboble i hovedvinduet; «Fikk ikke forkastet utkastet» har knappen «Behold utkastet i lista» (før «OK»); kontoene i Innstillinger har synlig pause/fortsett-knapp i tillegg til sveip. Angre: denne commiten for brev-ios/ og brev-mac/.
- 20.12.2026 Brev iPhone/Mac (designgjennomgangen): feilen «Kunne ikke legge vedlegget i møtet» i samtalevedleggene og «Kalender»-popupen i Mac-kalendervinduet er byttet med feilbanner (tjeneste, feilkode, «Prøv igjen», ×). Angre: denne commiten.
- 20.12.2026 Jobb (designgjennomgang): «Varsle før toget kommer hit» uten «…». Håndbok i Lokhjelp hadde allerede synlig søppelbøtte og angreboble – ingen endring. Budsjett: «GJELDER NÅ» i DESIGN.md (bare sammendrag, ingen kode). Angre: denne commiten.
- 20.12.2026 Jobb: kalenderruten viser «+N til» i stedet for «N til …»; trykk på dagen åpner den som før. Angre: denne commiten.
- 20.12.2026 Brev iPhone/Mac (Tor: boblen skal si tydelig at kladden er lagret): skrivevinduet har × (Lukk) og søppelbøtte i stedet for «Avbryt» med Slett/Lagre kladd. Lukk lagrer, boblen sier «Kladd lagret · Forkast»; Forkast (i boblen eller søppelbøtta) gir «Kladd forkastet · Angre», og Angre åpner kladden igjen. Angre: denne commiten.
- 20.12.2026 Løft iOS 0.4.3 (designgjennomgangen): lagrede rutiner. «Lagre som rutine» i øktdetaljen i Fremgang (verktøylinja og langt trykk i øktlista); kortet «Rutiner» på I dag under «Gjenta» – trykk starter uten coachen, prikkene har Endre navn og Slett (angre-boble). Lagres i profilen (loft_tor_profil, rutiner). Gjenta beholder nå supersett. Angre: revert commiten.
- 20.12.2026 Løft iOS 0.4.4 (designgjennomgangen): fremgang per øvelse (`OvelseFremgang` i Fremgang.swift, Swift Charts): velg Estimert 1RM / Tyngste / Volum, rekordene og hver gang du har gjort øvelsen. Åpnes fra Rekorder-radene i Fremgang og fra «Fremgang i …» under hver øvelse i øktdetaljen. Angre: revert commiten.
- 20.12.2026 Løft iOS 0.4.5 (designgjennomgangen): settyper (Vanlig, Oppvarming, Dropsett, Til failure) og valgfri RPE 6–10. To små knapper under settstripa i økta: settype for neste sett og «RPE siste sett». Oppvarmingssett er svakere i stripa og gir ikke rekord. Notatfelt per øvelse i økta (lagres mens du skriver, siste notat vises neste gang). Typen, RPE og notatet vises i Hele økta og øktdetaljen. Angre: revert commiten.
- 20.12.2026 Løft iOS 0.4.6 (designgjennomgangen): ferdige økter kan rettes. I øktdetaljen i Fremgang er kg og reps små felt du trykker rett på; lagres mens du skriver (lastes opp etter 1,5 s). Sveip eller langt trykk sletter et sett, med angre-boble. Angre: revert commiten.
- 20.12.2026 Løft iOS 0.4.7 (Tor sa ja): synlig sletteknapp (søppelbøtte) på hvert sett i øktdetaljen, med angre-boble; «Logg ut» i Innstillinger er grå, ikke rød. Angre: revert commiten.
- 20.12.2026 Ro 0.1.6 (Tor valgte forslaget): «Kan åpne likevel: Etter 10 s» i Fokus og modusen Pusterom er slått sammen til én Pusterom-bryter per nettsted; eldre innstillinger flyttes over. Angre: revert commiten.

## 20.12.2026 – Almanakk: langt trykk på rader og reisetid (Tor sa ja, flettet inn fra forslag/almanakk-langtrykk-reisetid). Angre: revert flettingen.
Hendelsemeny.swift og Reisetid.swift i felles/KalenderSkjermer.

## 20.12.2026 – Almanakk: uke- og listevisning (Tor: «lag men gjem det bak en innstilling»)
Flettet inn fra forslag/almanakk-ukeliste. Liste-knappen i søylen vises bare når bryteren «Liste-knapp i søylen» (Innstillinger → Månedsvisning) er på; av som standard. ListeVisning.swift. Angre: revert flettingen.

## 20.12.2026 – Gjøreliste: gjentakelse i appen (Tor sa ja, flettet inn fra forslag/gjoreliste-gjentakelse). Angre: revert flettingen.
Velger «Gjentas» i åpen oppgave på iPhone, Mac og nettsiden.

## 20.12.2026 – Budsjett: planlagte transaksjoner (Tor sa ja, flettet inn fra forslag/budsjett-planlagte). Angre: revert flettingen.
Planlagte.swift og rad i Innstillinger.

## 20.12.2026 – Budsjett: rapporter (Tor sa ja, flettet inn fra forslag/budsjett-rapporter). Angre: revert flettingen.
Inntekt mot utgift og Alder på pengene i Plan (iPhone) og verktøylinja i Plan (Mac).
- 20.12.2026 Brev Mac (Tor sa ja): VIP-avsendere og «Demp samtalen» (høyreklikk) flettet inn fra forslag/brev-vip-demp, og egne IMAP-mapper i sidemenyen og Magasin-menyen med dra-til-mappe flettet inn fra forslag/brev-mac-dra-til-mappe. Se brev-mac/DESIGN.md. Angre: revert flettingen.

## 20.12.2026 – Hjem: Mac-delene på iPhone (Tor sa ja, flettet inn fra forslag/hjem-iphone-paritet). Angre: revert flettingen.
Seksjoner.swift og MacData flyttet til hjem-ios/Hjem og delt; ny seksjon nederst i lista på iPhone.
## 20.12.2026 – Regnskap: Innstillinger bak tannhjul (Tor sa ja, flettet inn fra forslag/regnskap-tannhjul). Angre: revert flettingen.
Innstillinger.swift, tannhjul på alle fanene, ⋯-menyen på Oppfølging fjernet.
- 20.12.2026 Almanakk iOS (Tor sa ja, skisse 1): Innstillinger bak tannhjul øverst i søylen i stedet for i Kalendere-arket. Brevs kalender uendret. Angre: revert commiten.
- 20.12.2026 Regnskap (Tor sa ja): «Endre navn på bilaget» fra Innboks sier igjen at navnet i Fiken-innboksen ikke endres. Angre: revert commiten.
## 20.12.2026 – Almanakk og Jobb: vakter endret i TPO (Tor valgte skissene 20.12 kl. 23:20). Angre: revert commiten.
Almanakk: endrede vakter oransje med ⚠ i måneden (iPhone og Mac), vaktbånd lysere med kant i mørk modus, høyere trykkflate og trykkmarkering på bånd, ⚠ med antall i søylen/verktøylinja, kortet åpner i full høyde, strekning og tog for det nye dagsverket under «Nå», Avvis lager gjøremål. Jobb: Før/Nå med Godta/Avvis i TPO-lista (Sett for avvik uten forslag), gult banner på Dagsverk, sirkulærbanneret uten numrene.

## 21.12.2026 – Jobb: kalender og piler i TPO (skisse B)
- TPO: «Kalender» i søylen, «Kommende» viser alle dager. Kalenderen viser dagsverknummer stort og fri/koder i grått; trykk på dag åpner dagssiden i stedet for et ark. Dagssiden har ▲▼ og viser private avtaler og ledige tjenester. Hvorfor: Tor ville bla mellom dagsverk og ha kalender som i TPO, og valgte én kalender (B). Angre: tilbakestill commiten.

## 21.12.2026 – Symptomer (ny app til Elisabeth) og fellesmodulen elisabeth-felles
- Ny Android-app `symptomer-android/` etter skisse v2 (Tor: «da kan du sette i gang og bygge»): I dag med Pågår nå, Faste plager (fysio per uke), Logg noe nytt og Bra dag; loggeark der ett trykk på 1–10 lagrer; Kalender; Mønstre med PDF til legen; Innstillinger; første oppstart. Søt goth/creepy-cute fra de andre appene, flaggermus-pynt, ikon med svart hjerte og flaggermusvinger (eget silhuettlag).
- Fellesmodul `elisabeth-felles/` (chat, innlogging, tema, oppdatering, varsler, krasj) – foreløpig bare brukt av Symptomer; Vaner, Løft og 75 Hard er uendret.
- Angre: slett mappene `symptomer-android/` og `elisabeth-felles/` og workflowen `symptomer-android.yml`.

## 21.12.2026 – Jobb: fire faner, Innstillinger i stedet for meny-i-meny, TPO tettere (runde uten skisse)
- Se jobb-ios/DESIGN.md «Runde 21.12.2026». Hvorfor: Tor ba om det i en lang rekke meldinger og sa «push og bygg». Angre: tilbakestill commiten.

## 21.12.2026 – Gjøreliste: «Klar til å trykke» kompakt med knappene bak et trykk, lys grønn bunn (uten skisse, Tor: «bygg du det du føler er best»)
- Se gjoreliste-ios/DESIGN.md «Klar til å trykke kompakt». Gjelder iPhone, Mac og nettsiden. Angre: tilbakestill commiten.

## 21.12.2026 – Brev: «Ser etter møter i e-posten» med snurrende ikon øverst i e-posten (Tor beskrev den selv)
- Se brev-ios/DESIGN-lese.md 21.12. iPhone og Mac. Angre: tilbakestill commiten.

## 21.12.2026 – Ro: kodegjennomgang, tomme tilstander og bevegelse (lette funn)
- Fokus og Nettsteder: tom tilstand som ContentUnavailableView med korte linjer. Angre-boblen respekterer Reduser bevegelse. Størrelses-glidebryteren har VoiceOver-etikett. Angre: tilbakestill commiten.

## 21.12.2026 – Budsjett: kodegjennomgang, lette funn
- Ingen tekst kuttes med «…» (kategori, gruppe, mottaker), rødt → oransje for negative tall og feil, «Mer» → «Flere valg», feilbanneret med systemglass uten skygge, feil i Diverse og Over tid går til feilbanneret. Død kode fjernet. Angre: tilbakestill commiten.
## 21.12.2026 – Brev: kodegjennomgang, lette funn (iPhone og Mac)
- Ingen «…» i knapper, menyer og statuslinjer; navn, emne og angre-bobler brytes i stedet for å kuttes. Feil og «ikke sendt» er oransje i stedet for rødt. Mac: større tekst (.callout) i utboks, regler, vedlegg og innstillinger; «Flere valg» på tre-prikker-menyene; riktig sjekkeintervall i innstillingene. Angre-sending-boblen respekterer Reduser bevegelse. Angre: tilbakestill commiten.
## 21.12.2026 – Jobb: lette funn fra kodegjennomgangen (v0.4.37)
Ellipser fjernet (nettskript bryter linja, widgeter skalerer ned), rødt → oransje for ting Tor skal gjøre, «CW» → «Uke», «Mer» i togsiden → symbol med «Flere valg», feilkode i TOPAS-feilen, kortere grå footere i Innstillinger, dobbel «Koder og telefonnumre» fjernet, statiske datoformattere.
## 21.12.2026 – Regnskap: kodegjennomgang, lette funn
- Ingen «…» i status og knapper. «Penger ut»-beløpet er ikke lenger rødt og kuttes aldri; kontoadvarselen er oransje. «Fortsett i Regnskap» bruker KnappEtikett. Månedsmilepælen sier «Start neste måned». Fikens meldinger har knapper som sier hva som skjer. Fjær-animasjonene i Kurs følger Reduser bevegelse. Dato-formatene lages én gang. Angre: tilbakestill commiten.

## 21.12.2026 – Ro 0.1.8 / utvidelsen 0.1.7: resten av kodegjennomgangen (skisse 6 A)
- Endeløs rulling: liten boble nederst «Du har rullet i 10 minutter» med «Last mer» og «Til toppen» (Tor valgte A) i stedet for kortet med «Fortsett» etter tre lastinger.
- Angre-boble i Safari etter «Fjern noe på siden» og etter «Blokker nettstedet» (på blokkert-siden de første sekundene).
- Feilbanner øverst (oransje, «Prøv igjen») i appen når nøkkelringen ikke lagrer/leser, og i Safari når noe ikke ble lagret; menyen viser en linje nederst.
- Nettsteder viser fjernede ting med lesbart navn («Boks: Abonner nå», «Sidefelt (newsletter-box)») i stedet for CSS-velgere.
- Første start: «Hopp over» oppe til høyre, og «Åpne Innstillinger» viser alltid tekst og symbol.
- Safari-delene (meny, blokkert side, Fjern-linja) bruker appens grønnblå i stedet for systemblått.
- Angre: revert commiten for ro-ios/.

## 21.12.2026 – Hjem (iPhone 0.3.13, Mac 1.0.12, Android 0.3.10, nettsiden): kodegjennomgangen 21.12
- Synlig Slett-knapp (søppelbøtte) på listerader og Fjern-knapp (arkiveske) på beskjeder på iPhone og Mac, i tillegg til sveip.
- Angre-boble når en beskjed fjernes (iPhone, Mac, nett, Android) og når en listerad slettes på Android; angre når fliser tilbakestilles og et sparemål slettes på nettsiden.
- Feil fra Gjøremål, Sparing, Julegaver og Huset vises i feilbanneret øverst med «Prøv igjen» (iPhone og Mac). Android: banner i stedet for «Noe gikk galt»-popup med OK. Nettsiden: tjeneste, kode og Prøv igjen.
- iPhone: sparemål- og «Fest oppgaver»-arkene har Avbryt/Lagre/Ferdig i verktøylinja og fyller skjermen (før fast Mac-bredde).
- Dra for å oppdatere på Gjøremål, Sparing, Julegaver og Huset. «Prøv igjen» i uten-nett-linja.
- Angre: revert commiten for hjem.

## 21.12.2026 – Pausespill (felles): rettinger fra kodegjennomgangen
- Sudoku: bytter du nivå eller tar «Nytt brett» midt i et brett, kommer en angre-boble nederst («Angre nytt brett», 6 sekunder). «Visk ut» i en tom rute fjerner notatene. Klokka tegner bare seg selv hvert sekund.
- Ordet: bokstavene du har skrevet lagres; dagens ord kommer tilbake neste dag også etter «Nytt ord».
- Minesveiper: langt trykk åpner bare menyen (satte før flagg og åpnet menyen samtidig).
- Bokstavbrikker: tastatur på Mac (bokstav, ⌫, ↩), brikkene er knapper.
- Alle spillene: «Reduser bevegelse» slår av animasjonene. Navngivelse av ordlistene (CC BY-SA) i bunnteksten.
- Angre: tilbakestill commiten «Felles: rettinger fra kodegjennomgangen 21.12».
## 21.12.2026 – Jobb iOS: kodegjennomgang rettet
Se jobb-ios/DESIGN.md «Kodegjennomgang 21.12.2026». Angres ved å gå tilbake til commiten før «Jobb iOS: retter funnene fra kodegjennomgangen 21.12».
## 21.12.2026 – Budsjett iPhone 0.4.1 og Mac 1.0.7: rettinger fra kodegjennomgangen 21.12
- Logg ut med endringer som venter på nett: valgboks «Logg ut når de er sendt» / «Logg ut og kast N endringer» / Avbryt (skisse 1 A, Tor 21.12.2026). Uten ventende endringer: som før.
- Feilbanneret vises også inni ark, og «Prøv igjen» gjør handlingen som feilet på nytt. Innloggings- og bankfeil vises i banneret (før oransje tekst i skjemaet).
- Synlige knapper: «Forny» ved hver bank, øye-knapp for Skjul/Vis kategori, ⋯-meny med «Gi nytt navn» og «Skjul kontoen» i kontoen, knapp for «Skill ut» i Diverse. Mac: «Gi nytt navn» og «Skjul» under kontotabellen.
- Én felles angre-boble: skjul konto, slett planlagt, slett regel (iPhone og Mac), godkjenn enkeltvis, «Godta alle» på Mac.
- Mac: «Klar til fordeling» som linje med prikk og farget beløp, lik iPhone (før helgrønt/helrødt felt). Ingen «…» i knapper. Planlagte kan endres og få kategori og notat (samme skjema som iPhone).
- Autolagring: «Fordelt» i kategoriarket, mål (eksisterende har nå «Ferdig» i stedet for Avbryt/Lagre), planlagte og Mac-transaksjoner ved appbytte. «Ferdig» lukker med en gang.
- Appen åpner på måneden og stedet i lista der Tor var. Kortere tekster i stedet for grå tekstvegger.
- Angre: revert commiten for Budsjett.

## 21.12.2026 – Gjøreliste iPhone 1.6.3, Mac 1.2.3 og nettsiden: rettinger fra kodegjennomgangen 21.12
- Feil står i et banner øverst med tjeneste, kode, «Prøv igjen» og lukk (iPhone, Mac, nettsiden) – før liten rød tekst nederst i lista eller en boble i tre sekunder. Mac-innloggingsfeil også i banneret.
- Bytt konto mens endringer venter på nett: valgboks «Send endringene først, så bytt konto» / «Bytt konto og forkast N endringer» / Avbryt (skisse 1 A, Tor 21.12.2026). Uten ventende endringer: som før.
- Innstillinger: eksperimentene viser første setning, resten med et trykk; «Hvor mye teller» som punkter (iPhone og Mac). Nettsiden likt.
- Mac: «Viktig for meg» er tatt ut av Oppgave-menyen (slått sammen med Prioritet). Widgeten: stjernemerkede har grønn sirkel som i appen, systemskrift i stedet for fast størrelse/monospace.
- Nettsiden: ingen tegn/emoji på knappene (Behold, Angre, Hev, Demp, Sorter nye), «Lag passord» i eget ark med skjult felt, tittel og notat autolagres når skjemaet lukkes.
- Kombo-nedtellingen i Dynamic Island er fjernet (kombo ble fjernet 18.12.2026).
- Angre: revert commiten for Gjøreliste.
## 21.12.2026 – Almanakk og den delte kalenderen: rettinger fra kodegjennomgangen
- Finn et tidspunkt (skisse B): «Svar · N av M» med hvem som svarte hva på iPhone, «Ny på lenken» med «Legg til»/«Avvis» på iPhone og Mac; nye adresser får ikke invitasjonen før Tor legger dem til. Mac heter nå «Finn et tidspunkt»/«Ny spørreundersøkelse», valgboksene har ingen tittel.
- Feil som før var liten rød eller grå tekst (Finn et tidspunkt, synk, vær, innlogging, vedlegg, møtesvar, endringsforslag) vises som banner øverst med «Prøv igjen». Brevs kalender på iPhone viser kalenderfeil som banner.
- Aldri «…»: klokka, widgetene og Mac-svarene bryter teksten eller krymper den litt og klipper uten ellipse.
- Søket sier fra når noen kalendere ikke svarte. Angre-boblen synes over søket. Ukedager i egendefinert gjentakelse på iPhone, «2 dager før» på Mac, Mac lagrer uten tittel som iPhone.
- Klokka viser «Fra 13:05» når kalenderen er gammel eller iPhonen ikke svarer.
- Angre: revert commitene «Almanakk iOS/Mac: rettinger fra kodegjennomgangen 21.12» og «Felles kalender: rettinger fra kodegjennomgangen 21.12».
## 21.12.2026 – Brev: Send synlig, Send nå på utkastet, hyttekortet, Haiku avgjør Fiken
- iPhone skrivevindu: med tastaturet oppe bare Lukk og Send i søylen; Forkast kladden og Minimer i «…» i Til-linja.
- Utkast-kortet: liten «Send nå» til venstre.
- «Send til Fiken» bestemmes av Claude Haiku; hytteregninger får merket «Til Lillebu/Granholtet» og hyttekortet (samme som EHF-kortet).
- Angre: tilbakestill commitene «Brev iOS/Mac: … 21.12» fra Fiken-chatten.


## 21.12.2026 – Almanakk: vedlegg i kortet (iPhone) og reisetid på Mac (skisse B)
- iPhone og Brevs kalender: «Møtenotater» og «Legg ved» som bobler under vedleggene i hendelseskortet. Mac: reisetid under stedet i panelet.
- Angre: revert commiten «Almanakk: vedlegg i hendelseskortet på iPhone og reisetid på Mac».

## 21.12.2026 – Budsjett iPhone 0.4.2 / Mac 1.0.8: «Over tid» regnes én gang
- Grafene i «Over tid» (iPhone) og Plan (Mac) regnes ut én gang når valgene eller tallene endres, med samme utregning i begge (før flere ganger per tegning, i to kopier). «Nå» for nettoformue er alltid siste måned. Ellers likt.
- Angre: revert commiten.

## 21.12.2026 – Gjøreliste iPhone 1.6.4 / Mac 1.2.4: angre-boble for avkrysninger fra widgeten
- Når appen åpnes og sender det som ble krysset av i widgeten, vises angre-boblen nederst («‹tittel› krysset av i widgeten» eller «N krysset av i widgeten»). Angre setter oppgavene tilbake. Tor 21.12.2026.
- Angre: revert commiten.

## 21.12.2026 – Gjøreliste iPhone 1.6.5 / Mac 1.2.5: kontekst ved trykk, uka i full bredde, tykkere glass i kjedemenyen
- iPhone: trykk på en rad viser notatet (høyst tre linjer) og kilde/frist over «Si noe». Uka fra kalenderen får hele radbredden (også Mac). Kjedemenyen har `.thickMaterial`.
- Angre: revert commitene «Gjøreliste iOS…: …» fra 21.12.2026 kl. 17.

## 21.12.2026 – Brev: Ikke spam i leseren, Innboks i Flytt til, Slett i «…» på ytre skjerm
Leseren i Søppelpost viser «Ikke spam» i stedet for Arkiver (iPhone og Mac). «Flytt til» har Innboks øverst. På den ytre skjermen ligger «…»-valgene rett i verktøylinja, så systemet viser én flat «…» (før: «…» inni «…»). Trykk på bilde åpner bildevisningen. Angre: fjern `bredde == .compact`-grenen og `onBilde` i MessageDetailView.swift.
- 21.12.2026 Regnskap iOS 2.36 / Mac 1.1.90: toppen av Superføring er ett statuskort (Alt sjekket / N bilag til grundig KI-sjekk + Sjekk nå / Leser N nye bilag) med siden «Grundig KI-sjekk» bak; e-post/bilag-telleren og «Kjør nå»/«Ukessjekk» er borte (skissen 21.12). Tilbake: `git revert` commiten.
- 21.12.2026 Regnskap iOS/Mac: «Nytt bilag» tar flere filer om gangen (Velg filer, Velg fra Bilder, slipp på Mac), og maskinsjekken kjører rett etter opplasting (valg B). Fra 2.35 (alternativ e) starter opplastingen ingen Opus-agent: Haiku leser filene og live foreslår kobling; boblen sier «Leser dem nå.». Tilbake: fileImporter uten allowsMultipleSelection og photosPicker med ett valg i NyttBilag.swift.

## 21.12.2026 – Gjøreliste iPhone 1.6.6 / Mac 1.2.6 / nett: knappetrykk vises med en gang, Gjort har nyeste øverst
- Trykk på kjøkkenknappen (Home Assistant) vises ett og ett i det øyeblikket de kommer, uten å vente på at hele lista hentes. «Gjort» sorterer nyeste øverst også innenfor dagen (Tor: «ingenting kom opp i Gjort-listen»).
- Angre: revert commitene «Gjøreliste iPhone, Mac og nett: …» fra 21.12.2026 kl. 22.

## 21.12.2026 – Feiring ved knappetrykk hjemme: Gjøreliste og Hjem (iPhone, Mac, nett, Hjem Android)
- Hele skjermen blir grønn med konfetti, poeng og hva som ble gjort i 1,2 sekund (skisse A, Tor 21.12.2026). Raske trykk får hvert sitt blink. Bare fysiske knapper (`chore_log.feires`). Koden: `felles/Sources/Felles/Feiring.swift`; nett og Android har egne kopier. «Reduser bevegelse» og e-ink: uten konfetti.
- Angre: fjern `.feiring()` i appene, eller sett `feires` til null i `husarbeid_knapp`.

## 21.12.2026 – Handle: ny app (skjelett)
- Ny iPhone-app `handle-ios/` (bundle-ID `no.sparhell.handle`), foreløpig bare tittelen «Handle». Farge: rolig eplegrønn, ikon: hvit handlevogn (Claudes valg, Tor har ikke sett det). Lista bygges etter skisse 3A i `felles/Handle/`.

## 21.12.2026 – Handle 1.1: hovedlista og «Ny vare» (skisse 3A), felles kode i `felles/Handle/`
- Hovedlista (sirkel + vare, hvem som la den inn i grått når det er den andre, «Pleier å kjøpe» som brikker, tannhjul og klokke i søylen, uthevet + nederst), arket «Ny vare» (forslag fra tidligere kjøp, «Lagt til: …», Ferdig), «Handlet» bak klokka og Innstillinger bak tannhjulet. Angre i boblen nederst, virker uten nett.
- Avvik fra skissen: liten grå Slett-knapp på raden (som Hjem har i dag), og en «Legg til»-knapp ved tekstfeltet.
- Angre: revert commitene «Handle: …» fra 21.12.2026; databasen: `drop function public.handle_varer(integer); drop policy handle_delt on public.hjem_liste;`.

## 22.12.2026 – Gjøreliste iPhone 1.6.8 / Mac 1.2.8: raden «Handle N ting» (skisse 3A)
- Én rad øverst i Gjøremål som åpner den felles handlelista, +15 poeng når alt er krysset av. Nettsiden mangler raden. Angre: revert commiten «Gjøreliste iPhone og Mac: raden Handle N ting».

## 22.12.2026 – Hjem iPhone 0.3.16 / Mac 1.0.15: handlelista er den felles lista
- iPhone: «Handleliste» i velgeren er én rad som åpner den felles lista (før: varene og «Legg til vare» rett i lista). Mac: «Handleliste» i sidepanelet viser den felles lista. Veggvisning, oversikt, widget og Siri er ikke endret. Angre: revert commiten «Hjem iPhone og Mac: handlelista er den felles lista».

## 22.12.2026 – Jobb 0.4.41: rettinger etter gjennomgangen (ingen ny skjerm)
- Innstillinger → Personvern: teksten under «Slett alt» lister nå de tre tingene som forlater telefonen (Lokhjelp, krasjrapport, Almanakk), én kort linje hver med fet start. Før sto det at bare «Spør» sendte noe.
- TPO, «Endret i TPO»: Godta/Slett vakta og Avvis bruker `KnappEtikett` (44 høy) i stedet for Label. Fargene er som Tor valgte 20.12 (grønn, rød på «Slett vakta»).
- Bretting: siden som vises følger med mellom ytre skjerm («Mer») og indre skjerm (sidepanelet).
- 0.4.43: krasjrapportene er slått av i Jobb (Tor: «skru av krasjrapportering i jobb»). Personvernteksten sier «Ingenting sendes til han som har laget appen» og lister to ting (Lokhjelp, Almanakk).
- Angre: revert commiten «Jobb iOS: …» fra 22.12.2026.

## 22.12.2026 – Brev Windows: Windows-pakka natt til 22.12 (11 punkter, Tor 21.12 kl. 23:11 «Ja start med … 5») – ført i etterkant
Bygget uten ny skisse fordi alt fantes på iPhone/Mac; valgene står i `brev-windows/DESIGN.md` «Paritet med Mac, natt til 22.12.2026». Angre ett punkt: `git revert <commit>`.
- Ikke spam i leseren fra Søppelpost + Innboks øverst i «Flytt til mappe» (7a05d36).
- Svar merker originalen som besvart på serveren (ec19d48) – synes ikke på skjermen.
- Fra Claude: telleren går ned ved Send, Angre legger tilbake, 10 poeng når levert (e7a9542).
- Kladder aldri som kort i samtalen (d73ccbb).
- Mottakerbobler flyttes mellom Til/Kopi/Blindkopi fra meny på boblen, Backspace markerer så fjerner (9195693). Valg: meny, ikke dra (snudd 22.12 – nå begge).
- Linje under vedlegg fra brev_vedlegg_info (6af11b1). Valg: henter PDF/bilde/XML under 8 MB i bakgrunnen for å regne sha256.
- Adresseforslag fra Sendt-mappen, ingen fra Søppelpost (8eb33b9).
- Festet viser også arkivert e-post du har festet (2380872).
- Meld av i leseren (102cb36). Valg: trykker ikke på nettsider og sender ikke avmeldings-e-post selv.
- Kladden synkes til serveren mens du skriver (a94c614) – synes ikke på skjermen.
- VIP-avsendere: høyreklikk, gul stjerne, postkassen VIP (695db95). Valg: VIP-postkassen vises bare når det finnes VIP-avsendere; Demp samtalen ikke bygget.

## 22.12.2026 – Brev Windows: de ni tingene uten skisse (Tor 21.12 kl. 23:41 «bygg de ni tingene på windows uten skisse. jeg fikser i etterkant heller»)
Hele beskrivelsen: `brev-windows/DESIGN.md` «Ni ting uten skisse». Ikke prøvd på PC. Angre ett punkt: `git revert` commiten med navnet under (alle heter «Brev Windows: …», 22.12.2026).
- Navneboblene kan dras mellom Til, Kopi og Blindkopi. Angre: revert «navneboblene kan dras» (menyen på boblen står uansett).
- Knappen «Sending» i skrivevinduet (påminn, viktig, lesekvittering, send senere, send og arkiver) + Utboks «Send nå» på planlagt og «Send alle nå». Angre: revert «Sending i skrivevinduet». Planlagt e-post som alt ligger på serveren, sendes da fortsatt av serveren.
- Utsett (knapp i leseren, på raden, høyreklikk) og postkassen Utsatt + postkassene i egen rekkefølge (Innstillinger → Generelt). **Endrer etablert design:** hver rad har fått en klokkeknapp til venstre for Arkiver. Angre: revert «Utsett (knapp i leseren …» (tar begge deler; utsatt e-post dukker da opp i innboksen igjen).
- Vedlegg i skrivevinduet som foldbar liste. **Erstatter vedleggskortene** (etablert design fra 13.12). Angre: revert «vedlegg i skrivevinduet som foldbar liste».
- Bildevisning i leseren og utkast-kort i samtalen. **Endrer oppførsel:** klikk på et bildevedlegg åpner det i Brev, ikke i Windows' bildeprogram (høyreklikk → Åpne gjør det gamle). Angre: revert «bildevisning i leseren».
- Invitasjonskort (Ja, kommer / Kanskje / Nei, kommer ikke / Legg i kalender), møtesvar som linjer, møter Claude finner («Ser etter møter»). Angre: revert «invitasjonskort med Ja/Kanskje/Nei».
- Fiken-kort (Send til Fiken, Til Lillebu/Granholtet). Angre: revert «Fiken-kort i leseren».
- Blå ✦ «Claude har forslag» med Legg til og Avvis. Angre: revert «blå ✦ når Claude har forslag».


## 22.12.2026 – Nettsidene Gjøreliste og Hjem: den felles handlelista (`felles/HandleWeb/handle.js`)
- Gjøreliste-nettsiden: raden «Handle N ting» øverst i Gjøremål (som i appene), åpner den felles lista; +15 poeng når alt er krysset av.
- Hjem-nettsiden: Handleliste-flisa bruker den felles lista. Synlig endring: en vare som krysses av, forsvinner fra flisa med Angre i boblen (før sto den gjennomstreket i seks timer); nye brikker «+ vare» (Pleier å kjøpe) og «Hele lista» under feltet.
- Angre: revert commitene «Gjøreliste nett: …» og «Hjem nett: …» fra 22.12.2026.
- Brev Windows 22.12.2026: søkefeltet heter «Søk i all e-post» og viser treff fra det lokale lageret og serveren, med linja «N treff i innboks og arkiv», knappen «Alle mapper» og blå navnebobler foran feltet. **Endrer oppførsel:** søket viste før bare det som var hentet i postkassen. Angre: revert «lokal søkeindeks».

## 22.12.2026 – Møter 0.8.52 / Mac 0.4.49 og Budsjett 0.4.4 / Mac 1.0.10: feilrettinger fra gjennomgangen 22.12 som synes
- Møter: den store opptaksklokka er oransje mens det tas opp (var rød), som «Opptak pågår». «Nytt møte» har tomt Organ og Sted (før sto forrige møtes organ og sted ferdig utfylt, uansett verv) – som i artefakten. iPhone: møtet åpner der han var i sakslista sist.
- Budsjett iPhone: «Ferdig» i en transaksjon lukker ikke når beløpet mangler eller delene ikke går opp; oransje tekst ved feltet sier hva som mangler (Mac hadde dette fra før). Rente leses med punktum som desimaltegn.
- Budsjett: en skjult konto teller ikke lenger i budsjettet og vises ikke i «Til gjennomgang».
- Angre: revert commitene «Møter …» og «Budsjett …» fra 22.12.2026; databasen: migreringene `2026-12-22-budsjett_*` (visningene `budsjett.posteringer`/`budsjettposteringer` uten `NOT k.lukket`).

## 22.12.2026 – Brev Windows: rettinger etter de ni tingene (samme bestilling, Tor 21.12 kl. 23:41)
- Utsatt e-post kommer alltid tilbake (også når den er eldre enn de 60 nyeste), angre på «Avvis forslaget» og på «Send og arkiver», møtetidspunkt på møtesvar-linjene, Googles invitasjonstekst ryddes («Ryddet av Brev · Vis original»), merket «· Til Lillebu»/«· Til Granholtet» på raden, og «Ingen svar fra …» med «Ferdig» øverst i innboksen. Nytt på skjermen: merket på raden og linjene øverst i innboksen. Angre: `git revert` commiten «Brev Windows: utsatt e-post kommer alltid tilbake …».
- Brev Windows 22.12.2026: bilder som limes eller dras inn i teksten i skrivevinduet, settes inn der markøren står. **Endrer oppførsel:** før ble de vedlegg. Angre: revert «bilder inni teksten i skrivevinduet».

## 22.12.2026 – Budsjett iOS 0.4.5 / Mac 1.0.11: rettinger fra ytelsesgjennomgangen (yt-budsjett-1 til -6)
- **Endrer oppførsel:** appen åpner med tallene fra sist med en gang (før: tomt skjermbilde og hjul), og ferske tall kommer rett etter. Bytte av måned viser også lagrede tall straks. Kommer appen fram igjen under 30 sekunder etter forrige henting, hentes det ikke på nytt. Angre: revert «visLagret» og «framkomst» i `budsjett-ios/Budsjett/Store.swift`.
- Mac: «Legg til» i ny transaksjon lukker arket så snart den er lagret; Type og «I budsjettet» i Innstillinger → Kontoer svarer med en gang. «Til overs» under null i Plan er oransje, ikke rød (Tors regel om rødt; resten av appen ble oransje i gk-budsjett-23). Ingen skjermer, knapper eller menyer er flyttet.

## 22.12.2026 – Brev iOS 0.230 / Mac 0.187: rettinger fra gjennomgangene (fl-brev-01–04, fe-brev-09–12)
- **Nytt på skjermen, Mac:** skrivevinduet har avkrysningen «Huk av gjøremålet når du sender» under Emne/Fra når du svarer på en e-post med gjøremål – samme valg som raden på iPhone. Angre: revert `gjoremalRad` i `brev-mac/BrevMac/MacComposeView.swift`.
- **Nytt på skjermen, iPhone og Mac:** et utkast fra Claude som er bestilt fra et gjøremål, viser den samme raden med gjøremålets tittel, og gjøremålet krysses av når e-posten er sendt.
- **Endrer oppførsel:** etter «Betal i Fiken» viser Fiken-kortet «Sendt til Fiken», og knappen på raden og menyvalget er borte – samme faktura kan ikke sendes en gang til. Mac: knappen «Sendt til Fiken» i verktøylinja er grå, og menyvalget «Send til Fiken» vises ikke for det som alt er sendt (som på iPhone). De to knappene er IKKE slått sammen til ett kort – det er Tors valg.
- **Endrer oppførsel:** avmelding per e-post til en adresse hos en utsendelsestjeneste avvises ikke lenger; statuslinja i e-posten har knappen «Send avmelding til <adresse>». Angre: revert `bekreftAdresse` i `brev-ios/Brev/Services/Unsubscriber.swift`.
- **Endrer oppførsel:** Nei på en invitasjon tar møtet ut av kalenderen også når Ja ble gitt på en annen enhet (samme start og tittel i egen kalender).
- Mac, Innstillinger → Varsler: teksten sier hvert 2. minutt når ekte push er på, ellers hvert 30. sekund. Ingen skjermer, knapper eller menyer er flyttet.

## 22.12.2026 – Møter: feiljakt 22.12 (iPhone, Mac og artefakten)
- Politikk → «Brukt i møter»: organet står foran møtetittelen på hver rad («Organ · møte · dato»), så vervene ikke blandes. Organet gjentas ikke når møtetittelen alt sier det. Angre: revert «organet på Brukt i møter».
- En sak som utsettes til et nytt møte, får med standpunktet og notatene (notatene merket «Fra <møtet>:»). Bare tomme felt fylles. **Endrer oppførsel:** før startet saken tom i det nye møtet.
- Artefakten: svaret fra «Spør om saken» og «Hjelp meg ta stilling» står igjen når sakslista tegnes på nytt.

## 22.12.2026 – Budsjett iOS 0.4.6 / Mac 1.0.12: resten av ytelsesgjennomgangen (yt-budsjett-3)
- iPhone, Til gjennomgang: raden forsvinner med en gang kategorien er valgt, og lista hentes ikke på nytt etter hvert kort. Ingen skjermer, knapper eller menyer er flyttet. Angre: revert `velg` i `budsjett-ios/Budsjett/ForslagView.swift`.

## 22.12.2026 – Kalenderen (Almanakk og Brev): Slett fra langt trykk-menyen er lik Slett i kortet, og uke/dag på Mac hopper ikke
- Langt trykk → Slett bruker nå samme kode som hendelseskortet (`felles/Kalender/SlettValg.swift`): enkle hendelser slettes med en gang med angre-boble; serier og møter med andre får samme valgboks uten tittel, knappene sier «… og send avlysning» når deltakerne får beskjed, og «Skjul bare i min kalender» er med. Før hadde menyen den gamle boksen med tittel og sendte avlysning uten at knappen sa det. Almanakk for Mac bruker samme kode (ingen synlig endring der).
- Uke- og dagsvisningen på Mac ruller til kl. 07 bare første gang den åpnes, ikke ved hvert bytte av uke eller dag.
- «Legg til»/«Avvis» (Ny på lenken) og «Prøv igjen» i søket bruker KnappEtikett.
- Angre: revert commiten «Almanakk … (felles kalender): ytelse og Slett fra langt trykk» fra 22.12.2026.
- Runde 2 samme natt: ingen tekster med «…» igjen i kalenderen («Sletter», «Søker», «Henter gjentakelse», «3 til»), høyreklikkmenyen i måneden på Mac og «Legg ved»-menyen har symboler i stedet for prikker, «Fant ikke Jobb-appen» vises som banner øverst i kortet med «Prøv igjen» (ikke rød tekst), og knappen «Gi tilgang til e-posten» i kortet bruker KnappEtikett med kontoen på en egen linje over. Menylinjefeltet på Mac lagrer i bakgrunnen som hurtigvinduet. Angre: revert commiten «Almanakk … runde 2» fra 22.12.2026.

## 22.12.2026 – Brev iOS 0.231 / Mac 0.188: ytelse og Slett i kalendervinduet på Mac
- **Endrer oppførsel, Mac:** Slett i Brevs kalendervindu bruker samme boks som hendelseskortet og Almanakk (`felles/Kalender/SlettValg.swift`): enkle hendelser slettes med en gang med angre-boble; serier og møter med andre får valgene uten tittel, med «og send avlysning» på knappene når deltakerne får beskjed og «Skjul bare i min kalender».
- **Endrer oppførsel:** sammenfoldede e-poster i en samtale hentes fra serveren først når de åpnes (invitasjoner, møtesvar og reaksjoner hentes som før). Ligger de på enheten, vises de som før.
- Tallene for «treff» i regel- og filterskjermene på iPhone oppdateres 0,3 s etter siste tastetrykk, som på Mac. Resten er fart uten synlig endring. Ingen skjermer, knapper eller menyer er flyttet.
- Angre: revert commitene «Brev iOS/Mac: ytelse …» og «Brev Mac: sletteboksen …» fra 22.12.2026.
- Brev Windows 22.12.2026: postkasser du har åpnet før, står der med en gang i stedet for tom liste med «Henter e-posten», og det du trykker på går foran i køen mot serveren (bv 49). Angre: revert «mappekø».
- Brev Windows 22.12.2026: innboksen hentes når e-post kommer eller forsvinner, ikke hvert 2. minutt (bv 34). Ingen skjerm endret. Angre: revert «innboksen endret».


## 22.12.2026 – Møter iOS 0.8.55 / Mac 0.4.52 / artefakten: resten av gjennomgangen (yt-mote-3, -4, -11)
- **Tatt ut igjen:** iPhone rullet sakslista til forrige sted et øyeblikk etter at møtet ble åpnet (fra 0.8.52). Rullingen kunne synes som et hopp, og stedet kunne skli oppover for hver gang. Møtet åpner igjen på toppen, som før 0.8.52. Hente tilbake: `Rullested` i `mote-ios/Mote/MoteView.swift` før denne commiten.
- Statustekster, knapper og hjelpetekster i felt har ikke lenger tre prikker på slutten («Henter sakslista», «Notater til saken»).
- Artefakten: teksten du har begynt på i «Spør om saken», står igjen når sakslista tegnes på nytt. Ellers ser den ut som før.


## 22.12.2026 – Handle for Android 1.0 (ny), Hjem Android 0.3.12, Hjem iPhone 0.3.19 / Mac 1.0.18
- Handle for Android: ny app (`handle-android/`), samme skjermer som iPhone etter skisse 3A, tilpasset Android. Lista ligger i `felles/HandleAndroid/`.
- Hjem Android: «Handleliste» bruker den felles lista. Synlig: sirkel i stedet for avkryssingsboks, avkrysset vare forsvinner med Angre i boblen (før sto den gjennomstreket), brikker «Pleier å kjøpe» og «Hele lista».
- Hjem iPhone/Mac: veggvisning, Mac-oversikt, menylinje, widget og Siri bruker den felles datakoden. Ikke noe endret på skjermen.
- Angre: revert commitene «Handle Android: …», «Hjem Android: …» og «Hjem iPhone og Mac: resten av handlelista …».

## 22.12.2026 – Handlelista: poeng fra databasen, raden henter lista (Gjøreliste 1.6.12 / 1.2.12, Handle 1.2)
- Poeng (15, én gang per dag) gis nå av databasen når Tor krysser av siste vare, uansett app eller nettside, med riktig antall («Handlet 4 ting»). Angre tar dem tilbake. Før: bare i Gjøreliste-appen, og alltid «Handlet 1 ting».
- Raden «Handle N ting» i Gjøreliste dukket aldri opp (lista ble aldri hentet) – rettet i 1.6.10 / 1.2.10.
- «Handlet» og tidligere kjøp hentes høyst hvert tiende minutt; «Ny vare» på nett bytter ikke lenger ut tekstfeltet mens man skriver. Ikke noe annet endret på skjermen.

## 22.12.2026 – Uavhengig kontroll: Møter 0.8.56 / 0.4.53, Budsjett 0.4.7 / 1.0.13, Jobb 0.4.46, Ro 0.1.9
- Ingen skjermer, knapper eller menyer er flyttet. **Endrer oppførsel:** Møter: Angre etter markering i et dokument tar bort bare den siste markeringen. Budsjett: står du i inneværende måned, åpner appen i den nye måneden etter et månedsskifte. Angre: revert commitene «… uavhengig kontroll 22.12».

## 22.12.2026 – Brev iOS 0.233 / Mac 0.190, Almanakk iOS 0.13.71 / Mac 0.11.65: uavhengig kontroll av endringene siden 21.12
- Ingen skjermer, tekster eller menyer er endret. Send-knappen i Brev på iPhone er grå det øyeblikket et skann eller kamerabilde legges ved, så e-posten ikke går uten det.
- Nei på en invitasjon sletter ikke et møte Tor selv har kalt inn andre til. Angre: revert commiten «Kontroll 22.12: Brev og Almanakk …».

## 22.12.2026 – Kontroll runde to: Møter 0.8.57 / 0.4.54, Budsjett 0.4.8 / 1.0.14, Jobb 0.4.47, Ro 0.1.10
- Ingen skjermer, knapper eller menyer er flyttet. **Synes:** Møter-artefakten viser år i datoene i topplinja, som appene (kilden er rettet, ikke publisert). Budsjett på Mac: øre kan skrives i delt beløp, og rader i gjennomgangen blir stående når serveren avviser. Jobb: et tog du kjører to dager på rad viser ikke lenger lok, lengde og ATC-tall fra dagen før.
- Angre: revert commitene «… kontroll runde to …».

## 22.12.2026 – Gjøreliste 1.6.15 / 1.2.15 / nett, Hjem 0.3.22 / 1.0.21 / Android 0.3.15 / nett, Handle 1.2.2 / Android 1.0.2: kontroll, runde tre
- Ingen skjermer, knapper eller menyer er flyttet. **Det som synes:**
  - Hjem på iPhone: Angre-boblen vises nå også på sidene «Gjøremål» og «Sparing» (den lå skjult bak siden), og slettet sparemål kan angres som på Mac.
  - Gjøreliste på Mac: brikkene under poengtallet kortes når sidepanelet er smalt, som på iPhone (regelen i «GJELDER NÅ» › Toppen). Appen åpner i lista du sto i sist, som på iPhone.
  - Gjøreliste: teksten du har begynt på i «Si noe om denne» og «Ny oppgave» (iPhone), står igjen når feltet eller arket lukkes. «Avbryt» tømmer den fortsatt.
  - Gjøreliste: uka fra kalenderen er grå til den er hentet, i stedet for å se ledig ut uten nett.
- Angre: revert commitene «… kontroll runde 3 (22.12)».
- Brev Windows 22.12.2026: åpner ikke lenger kladder ved oppstart, og vinduene husker størrelse, plass og maksimert per skjermoppsett. Angre: revert «åpner ikke kladder».


## 22.12.2026 – Kontroll runde tre: Møter 0.8.58 / 0.4.55, Budsjett 0.4.10 / 1.0.16, Jobb 0.4.48
- Ingen skjermer, knapper eller menyer er endret. Møter: linja di i et Politikk-tema kan ikke skrives i før temaet er hentet. Artefakten viser ikke strøkne saker i «Ta stilling», som appene (kilden er rettet, ikke publisert).
- Angre: revert commitene «… kontroll runde tre …».

## 22.12.2026 – Budsjett iOS 0.4.9 / Mac 1.0.15: «Bruk alltid for» er av fra start
- «Bruk alltid for «…»» og «Husk valget» er av fra start på iPhone, som på Mac. Mac forklarer på og av når pekeren holdes over bryteren (Tor 22.12.2026). Angre: sett `husk = true` i TransaksjonEditor.swift og ForslagView.swift.
- Brev Windows og Mac 22.12.2026: åpner alltid i Innboks, ikke i postkassen som var i bruk sist (Tor 22.12.2026). Angre: revert «åpner alltid i Innboks».

## 22.12.2026 – Designgjennomgang av alle Tors apper: rene regelbrudd rettet
Brev 0.236 / 0.194, Almanakk 0.13.74 / 0.11.68, Budsjett 0.4.11 / 1.0.17, Jobb 0.4.49, Møter 0.8.59 / 0.4.56, Hjem 0.3.24 / 1.0.23, Gjøreliste 1.6.17 / 1.2.17, Løft 0.4.13, Ro 0.1.11, Regnskap 2.44 / 1.1.98. Ikke bestilt punkt for punkt av Tor: hver ting retter et brudd på en regel han har gitt. Ingen skjermer er flyttet eller tegnet om. Ikke prøvd på telefon.
- **Norsk overalt (30.11):** Brev, Almanakk (iPhone og Mac) og Møter på Mac var satt opp som engelske apper, så systemets egne ting (Slett ved sveip, Kopier/Lim inn, datovelgeren, systemfeil) kunne stå på engelsk. Nå norsk, som de andre appene.
- **Feil på norsk (13.12):** Brev viser ikke lenger rå engelsk tekst fra e-postserveren; den rå teksten ligger i `app_feil`. Samme for innlogging (felles), Lokhjelp og sider som ikke åpnes i Jobb, og tekniske råd i Hjem («HA_TOKEN i Supabase»). Gjøreliste sier ikke lenger «Noe gikk galt».
- **Bokser (9.12):** uten tittel og forklaring der knappene kan si alt: endre/lagre hendelse med gjentakelse eller deltakere, flytte hendelse (Mac), fjerne konto, meld av, bildestørrelse, slett alt i Jobb. Knappene sier hele handlingen («Endre hele serien», «Meld meg av e-poster fra …», «Lag kategorien», «Lagre det nye navnet»). «Fortsett» alene er borte (Brev konto på pause, Løft).
- **Aldri kuttet tekst (9.12/11.12):** Utboks, angre-boblen for skjult hendelse, «til»-linja i opprinnelig e-post, «Samme dag» i kalenderforslaget, treff i Lag regel, navn på reaksjoner. Prikker fjernet fra «Henter …» i Hjem og Jobb.
- **Synlig knapp (11.12):** Godkjenn på kontosiden i Budsjett, tre prikker på radene i Utboks (Brev), fjern feiltrykk i Historikk (Gjøreliste iPhone, som på Mac).
- **Autolagring (7.12):** langtidsmål og kategorimål i Budsjett Mac lagres når de lukkes, som på iPhone (langtidsmål har «Ferdig», ikke Avbryt/Lagre). Interne adresser i Jobb lagres når appen legges bort. Nye ting i Budsjett, Møter og Ro går ikke tapt ved et sveip ned; bare «Avbryt» forkaster, som i Almanakk og Hjem.
- **Rødt (12.12):** feilmeldinger i Hjem og på reaksjoner i Brev er oransje. **Grå tekst (21.12):** lange forklaringer i innstillingene i Brev og Almanakk og ved «Arkiver møtet» er delt opp.
- **Samme ord for det samme:** «Endre navn» (Budsjett sa «Gi nytt navn»), «Logget inn som» (Hjem sa «Innlogget»), «Del opp på flere kategorier», «Nådd» og «Følg saldoen til» likt på iPhone og Mac, «Hvem snakker?» likt i Møter.
- **VoiceOver:** navn på knapper med bare symbol i Brev, kalenderen, Hjem Mac, Gjøreliste og Budsjett.
- Designsjekkens grunnlinje er senket for Almanakk, Brev, Budsjett Mac, Løft og felles.
- Angre: revert commiten «Design: rene brudd på Tors regler rettet».

## 22.12.2026 – Gjøreliste: «N/A» i Ajour-brikken er borte (Tor kl. 10:24 og 10:31)
- Vokser bunken, står det «Ajour: 4 til om dagen» med det ekte tallet, og den lange linja «Du må gjøre 4 til om dagen for å komme ajour.» iPhone, Mac, nettsiden, widgetene og klokka.
- Angre: revert commiten «Gjøreliste iPhone 1.6.18».

## 22.12.2026 – Handle for Mac 1.0.0 (ny)
- Tors valg: «Lag A og B, at A kan utvides til full størrelse». Ett vindu som er Lappen (A) når det er smalt og Kjøkkenbenken (B) når det er bredt. Se `handle-ios/DESIGN.md` «Mac (22.12.2026)».
- `felles/Handle/`: raden i «Handlet» og brikkene i «Pleier å kjøpe» er trukket ut som egne visninger (`HandleHandletRad`, `HandlePleier`), og innloggingskoden i Handle iPhone ligger i `HandleInnlogging.swift`. Ingen synlig endring i Handle iPhone, Hjem eller Gjøreliste.
- Angre: revert commiten «Handle Mac 1.0.0: …».

## 22.12.2026 – Brev iOS 0.238 / Mac 0.196: raskt søk og Slett for hele samtalen
- Søket ser ut som før. Treffene kommer mens du skriver, også fra teksten i e-posten og uten nett, og samme e-post vises aldri to ganger.
- «Slett» i en åpen e-post på iPhone tar hele samtalen, som «Arkiver» (Tor 22.12.2026). Angre: revert «Brev iOS 0.238 / Mac 0.196».

## 22.12.2026 – Gjøreliste: «Klar til å trykke» åpner alt med ett trykk (Tor kl. 11:59)
- Alle stegene, notatet, knappene og feltet kommer samtidig, uten tastaturet. Neste trykk lukker alt. iPhone, Mac og nettsiden.
- Uka i avtalekortet: hele ord i dagsrutene, og hele navnet på avtalene den valgte dagen under uka.
- Angre: revert commiten «Gjøreliste iPhone 1.6.19».

## 22.12.2026 – Gjøreliste og Almanakk: «Almanakk» på datoforslaget (Tor kl. 12:00)
- Knappen åpner Almanakk på dagen, med forslaget midlertidig blant avtalene. Trykk på det går tilbake til gjøremålet.
- Angre: revert commiten «Almanakk og Gjøreliste: datoforslaget».

## 22.12.2026 – Brev iOS 0.241 / Mac 0.199: tettere innboks og ny topp i e-posten
- **Innboksen (skisse A):** raden er ca. 72 pt med tre linjer, binders i stedet for filnavn, tynn strek mellom e-postene og nesten ingen luft rundt «I dag»/«I går». Poengmerket er grønt som i Gjøreliste. Fiken er tatt ut av lista; innstillingen «Fiken-knapp i innboksen» gir den tilbake.
- **Åpen e-post:** navnet har hele bredden, dato og «Til» på linja under. Fiken, EHF og hytteregning er flate seksjoner uten farget boks.
- **Utkast lagt til side:** knappen forsvinner når utkastet er sendt, etter ett døgn (da ligger det i Kladd), og kommer ikke når ingenting er endret.
- Angre: revert commiten «Brev iOS 0.241 / Mac 0.199».

## 22.12.2026 – Brev iOS 0.244 / Mac 0.202: utkast fra Claude på alle kontoene (Tor kl. 14:56)
- Ser ut som før. Claude kan lage utkast på alle kontoene i Brev, ikke bare kasserer. Brev legger dem i Kladd hos kontoen første gang appen åpnes.
- Angre: revert commiten «Brev iOS 0.244 / Mac 0.202».

## 22.12.2026 – Brev iOS 0.245 / Mac 0.203: mer luft i innboksen, og «E-poster på skjermen» (Tor kl. 15:08–15:12)
- Ny glidebryter i Innstillinger, fra 4,5 til 7,5 e-poster. Standard 5,5; omtrent 7,4 er slik det var i 0.241. Mac: «Luft mellom e-postene».
- Angre: revert commiten «Brev iOS 0.245 / Mac 0.203».

## 22.12.2026 – Hjem Android 0.3.16: Huset og Sparing på forsiden (Tor kl. 15:28: «Og skissene er gode bygg det»)
- Nederst på forsiden: «Hjemme» med «Huset» (lys, støvsuger, musikk) og «Sparing» (sum, graf, kontoer, sparemål). Bare når enheten står på «Tor» og «Vanlig». Veggskjerm og e-ink er som før.
- Dra ned for å oppdatere på forsiden og de to sidene.
- Avvik fra skissen: «Kalenderen» vises ikke (Hjem har ingen delt kalender på Android), og «Huset» viser antall lys på, ikke temperatur (ingen innetemperatur er valgt i Hjem).
- Angre: revert commiten «Hjem Android 0.3.16».

## 22.12.2026 – Almanakk Mac: Liste (Tor kl. 15:28, skissen «Liste i vinduet»)
- Fjerde valg ved Dag/Uke/Måned: dagene nedover med dato, ukedag og vær til venstre og hendelsene til høyre. iPhone ser ut som før.
- Angre: revert commiten «Almanakk Mac 0.11.74: Liste».

## 22.12.2026 – Almanakk Mac: widgeter (Tor kl. 15:28, skissen «Almanakk Mac: widgeter på skrivebordet»)
- «Hendelsesliste» i liten, middels og stor på Mac. Klikk på en hendelse åpner den, «+» lager en ny. Widgetene på iPhone ser ut som før.
- Angre: revert commiten «Almanakk Mac: widgeter».

## 22.12.2026 – Brev iOS 0.248 / Mac 0.205: bare kasserer-kontoen leses for fakturaer (Tor kl. 23:05)
- Fiken-knappen og hyttekortet kommer ikke lenger av seg selv på private kontoer. «Send til Fiken» i menyen er som før.
- Angre: revert commiten «Brev iOS 0.248 / Mac 0.205».

## 22.12.2026 – Hjem Android 0.3.18: Kalenderen på forsiden (Tor kl. 23:05: «5: ja»)
- Hendelsene fra kalenderne på telefonen, under «Husk i dag». Første gang står det «Vis kalenderen»; trykk der for å gi tilgang. Av og på i Innstillinger. Veggskjerm og e-ink er som før.
- Angre: revert commiten «Hjem Android 0.3.18».

## 23.12.2026 – Budsjett: tryllestaven fordeler med ett trykk
Før: trykk åpnet menyen. Nå: trykk dekker mål og forbruk (angreboble), langt trykk åpner menyen. iPhone og Mac.

## 23.12.2026 – Budsjett: ny kategoriside og inntektsside
Før: kategorien var et skjema med tall, hurtigvalg, mål og så transaksjonene. Nå: transaksjonene først, delt Fordel-knapp, resten bak «…». «Klar til fordeling» åpner Inntekter; pengealder er flyttet dit. iPhone og Mac.

## 23.12.2026 – Marit iOS (ny app)
- iPhone-utgave av Android-testhandlelista: liste og pluss-knapp. Angres ved å fjerne marit-ios/ og marit-ios.yml.
## 23.12.2026 – Budsjett: framtidige måneder
Før: framtidige måneder så ut som inneværende. Nå: forventede tall, med bryter til vanlig budsjett, og siden «Framover». iPhone og Mac.

## 23.12.2026 – Brev Mac Magasin: liste til venstre, blå topp over hele vinduet
Før: lista over hele bredden, åpnet e-post fylte vinduet (⌘[ tilbake). Nå: lista til venstre og e-posten til høyre, med avsender og emne i den blå toppen. Kilde: brev-mac/BrevMac/MacMagasin.swift.

- 23.12.2026 – Budsjett: «Fordel» på en kategori regnes på enheten (opp til faktisk forbruk, i denne måneden og framover også målet); lister og sider viser det lagrede først. Ingen utseendeendring.

## 23.12.2026 – Gjøreliste: «Ring meg»
Før: ingen samtaler. Nå (skisse A): telefonsymbol på raden og bryter på åpen oppgave; iPhonen ringer når Tor drar hjemmefra med en merket oppgave som ikke er krysset av. iPhone, Mac og nett.

## 23.12.2026 – Handle og Gjøreliste: ringing ved sted
Handle ringer ved butikken (bryter «Ring meg ved butikken» i Innstillinger). Gjøreliste ringer ved hentestedet for pakker.

- 24.12.2026 Budsjett (iPhone og Mac): gruppene i Til gjennomgang beholder rekkefølgen mens appen er åpen, også når antallet endres.

- 24.12.2026 Budsjett (iPhone og Mac), bestilt av Tor i samtale: i en framtidig måned ruller trykk på Inntekt eller en kategori ned historikken under raden (20 siste inntekter / forbruk per måned i snittperioden). Trykk på beløpet endrer som før og viser samme liste. Angres ved å reverte commiten.
- 24.12.2026 Budsjett (iPhone og Mac), bestilt av Tor i samtale: endret beløp i Framover videreføres til senere måneder; Ferie-linje med turkostnader; «Legg til eller skjul poster» med angre; kategoriarket viser hele historikken. Bare iPhone: fast kolonneoverskrift og faste kolonnebredder (loddrett strek gjennom «FORDELT» rettet). Angres ved å reverte commiten.

- 25.12.2026 Gjøreliste (iPhone og Mac), bestilt av Tor: ny hurtigknapp «Fontene» (Bytt vann, Rengjør, Nytt filter) i søylen/verktøylinja etter søppel. Nettsiden har ingen husarbeidsknapper.

- 25.12.2026 Mat iPhone, 18 funn fra skjermbilderunden (Tor: rett i løpet av natten): feilbanneret ligger i siden og skyver innholdet ned (ikke oppå tittelen) og forsvinner når jobben lykkes; − på én porsjon tar et lite steg; bildet av maten vises; med stor skrift tre næringsfelt per rad og like høye valg; Uka uten logg viser én setning i stedet for tom graf; skann-oppslag som feiler har «Prøv igjen» i stedet for å lese koden om igjen; større trykkflater med samme utseende. Angres ved å reverte commiten.
- 25.12.2026 Budsjett (iPhone og Mac), feiljakt: angrepila i «Framover» står i den første måneden framover når måneden beløpet ble satt i, er passert; videreført beløp på et sparemål stopper ved målet. Angres ved å reverte commiten «Budsjett iOS 0.4.21 / Mac 1.0.27».
- 25.12.2026 Jobb iPhone (skjermbildegjennomgang): «NÅ» på egen linje når raden er full, stasjonsraden vokser med lange navn, tom knapp i SharePoint fjernet, ukjent tognummer gir klar beskjed. Angre: revert «Jobb iOS 0.4.54».
- 25.12.2026 Jobb iPhone 0.4.55 (skjermbildegjennomgang): widgeter uten prikker, tak på TPO-banneret, nummerfelt på egen linje, «Velg lok» uten blå tekst, feilbanner og TPO tåler stor skrift. Angre: revert «Jobb iOS 0.4.55».

- 25.12.2026 Brev (iPhone og Mac), feilretting etter skjermbilderunden (Tor: rett i løpet av natten): angreboblene og feilbanneret vises også over en åpen e-post og i skrivevinduet; «Prøv igjen» gjør det som feilet og er borte når det ikke finnes noe; «Logg inn» i linja når Google-innloggingen er utløpt; kontofarger som fargede prikker; lange navn og store skrifter brytes; «Original» har meny på smal skjerm; «Bare festede». Mac har fått de fire valgene, deltakerne i invitasjonen og «Hvor», «Start senere» og «La morgenkjøringen sortere den» i gjøremålet. Angres ved å reverte commiten.
- 25.12.2026 Budsjett (iPhone og Mac), 19 funn fra skjermbilderunden og kodegjennomgangen (Tor: rett i løpet av natten): «Prøv igjen» i stedet for evig hjul i Framover, framtidige måneder og Inntekter; «Flytt» øverst, ikke bak tastaturet; oppdelt kjøp viser delen som hører til kategorien («av 2 345» i grått) og kan ikke lagres med en del uten kategori; navnet over søylen i «Utgifter per kategori»; hele beløp på gjeldsgrafen; lange navn på kategori og konto står øverst på siden; årstall på datoer som ikke er i år; tomme sider sier hva som mangler; beløp brytes ikke. Mac: ikke «Slett» på kjøp fra banken, langtidsmål åpnes med ett klikk. Angres ved å reverte commiten «Budsjett iOS 0.4.22 / Mac 1.0.28».
- 25.12.2026 Brev iPhone 0.263 / Mac 0.220, ettersyn av skjermbildene: «Sender»-boblen stables ved største skrift, taket på skriftstørrelse i feilbanneret, den lange tittelen og «Til»-linja, og en linje i innloggingsarket om hva som ikke virker uten innlogging.
- 25.12.2026 Brev iPhone 0.266 / Mac 0.223, feilregisteret (Tor: «fikse alle»): emnet synes alltid i «Videresend» på den ytre skjermen; fornavnet fra e-posten i «Til»-linja; lange filternavn og avsenderadressen brytes i stedet for å kuttes; «Kladd lagret · Forkast» og «Kladd forkastet · Angre» blir stående i 6 sekunder også når en e-post åpnes; «Del til Brev» sier fra når det ikke er noe å sende. Angre: revert «Brev iOS 0.266».
- 25.12.2026 Brev iPhone 0.267 / Mac 0.224 (Tor: «Ja, kjør den»): VIP og «Demp samtalen» er felles for iPhone, Mac og serveren som sender varslene. Dempede samtaler varsles ikke, VIP varsles også fra kontoer med varsler av. Ingen utseendeendring. Angre: revert «Brev iOS 0.267».
- 25.12.2026 Handle iPhone 1.2.13 / Mac 1.0.2 / Android 1.0.3 (og lista i Gjøreliste og Hjem), bestilt av Tor: lista åpner nøyaktig der du slapp, ikke bare ved nærmeste vare. Ingen utseendeendring. Angre: revert «Handle 1.2.13».

## 25.12.2026 – Budsjett 0.4.24 / Mac 1.0.30
- «Venter på faktura»: ny del i Til gjennomgang (skisse godkjent). Tryllestaven og hurtigvalgene for hele måneden reduserer aldri fordelt.

## 25.12.2026 – Gjøreliste iPhone 1.6.37 / Mac 1.2.29 og nettsiden: feilregisteret
- iPhone: «8 av 12 unna» i Dagens strekning og rådet i «Dagsmålet er nådd!» brytes i stedet for å kuttes. Stor skrift: teksten står under tallet, og brikkene får tak på skriftstørrelsen, så toppen ikke er bredere enn skjermen; datoen i ukevisningen får hele bredden. «Gjort» står igjen i en gjort oppgave.
- Mac: lange titler vises helt i oppgaveruta, og en lenke til en oppgave åpner et ark over plakaten. Nettsiden: brikkene har full bredde, og «Ny oppgave» og Innstillinger står under plakaten. Angres ved å reverte commiten.

## 25.12.2026 – Budsjett iOS 0.4.25 / Mac 1.0.31
- «Til gode for felles» på forsiden og i Plan. Dra-ned henter i bakgrunnen uten hjul. Kontonummer vises ikke som avsender.

## 25.12.2026 – Budsjett iOS 0.4.26 / Mac 1.0.32
- Linja «Felles skylder Buffer» på forsiden, med tilbakebetaling av alt eller en del på kategorisiden.

## 25.12.2026 – Handle Android 1.0.5
- Går innloggingen ut etter at lista er hentet, blir lista stående med «Du er logget ut» og «Logg inn» øverst, og innloggingen har «Avbryt» (som på iPhone). Angre: revert commiten «Handle Android 1.0.5».

## 25.12.2026 – Regnskap iOS 2.52 / Mac 1.1.106
- Lange kvitteringsmerker, arrangementsnavn og referanser brytes. Med størst skrift står dato/forfall og referansene under hverandre, og kontonavnet vises helt. Mac: ingen ledetekst foran antall og pris i fakturautkast.
## 25.12.2026 – Hjem iPhone 0.3.31 / Mac 1.0.30 / nett (feilregisteret)
- Veggskjerm på smal skjerm: værsymbolet legger seg over temperaturen og timeraden viser færre klokkeslett når det er trangt. Sparemål: langt navn brytes på iPhone, bredere ark på Mac (også «Ny beskjed»). Nettsiden sier fra når vær eller oppgaver ikke kan hentes.

## 25.12.2026 – Almanakk iOS 0.13.88 / Brev iOS 0.267
- Stor skrift: «Lag spørreundersøkelsen» blir «Lag undersøkelsen» (eller «Lag») når hele teksten ikke får plass, og skjematittelen blir «Rediger»/«Ny» i stedet for å kuttes med prikker. Vanlig skrift er uendret.

## 25.12.2026 – Mat iOS 0.1.1
- Stor skrift: næringstallene på I dag står i tre kolonner fra XXXL, ukedagene i Uka får to bokstaver, og knappen for ukjent vare heter «Ta bilde». Eksempelteksten i Legg til er «F.eks. smør» (f11018ef).

## 25.12.2026 – Møter iOS 0.8.65 / Mac 0.4.62 + artefakten
- Åtte funn fra etterkontrollen: teksten tilbake på «Legg til», «Skann papir» og brikkene i Magasin, grå søppelbøtte, Ferdig-tasten i opptaksnavnet, kortere hjelpetekster og brytning med stor skrift, hele forslaget til vedtak på Mac. Angres: `git revert` av commiten.

## 26.12.2026 – kontrollrunden (synk)
- Gjøreliste nettsiden, nettbrettvisningen: knappen «Sett opp plakaten» står ved «Vanlig visning» når plakaten er tatt ned (fanelinja med knappen er skjult der). Angre: ta ut `plakatTattNed()`-knappen i `vNettbrett`.
- Gjøreliste iPhone, «Ring meg»: stemmen sier «Et øyeblikk» når tolkingen av svaret tar over to sekunder (teksten `vent` i `Ringtekster`, kan endres i config `ring_tekster`). Svaret sies før endringen er sendt.
- Gjøreliste Mac: tittelen på en oppgave står i sin helhet mens du skriver i notatet, og «Velg dato» virker i oppgavearket over plakaten. Ingen endring i utseendet ellers.

## 26.12.2026 – Budsjett iOS 0.4.28 / Mac 1.0.34 (kontrollrunden)
- «Betal tilbake» på Buffer: beløpet på knappen går ned med en gang (også uten nett), og «Angre» kommer i boblen nederst som på Fordel-knappen. Knappene vises ikke i måneder før gjelden oppsto. Angres: `git revert` av commiten.

## 26.12.2026 – Regnskap iOS 2.53 / Mac 1.1.107, Brev iOS 0.270 / Mac 0.226 (kontrollrunden)
- Brev, «Betal i Fiken»: banneret etter registreringen har ikke «Prøv igjen» når det ikke finnes noe appen kan prøve på nytt («Uvisst … Sjekk i Fiken»). Da står meldingen til den lukkes med krysset. Angres: `git revert` av commiten.

## 26.12.2026 – Gjøreliste iOS 1.6.39 / Mac 1.2.31 og nettsiden: plakaten (Tor: «14: ja gjør det»)
- På plakaten krysser sirkelen av, og trykk på teksten åpner oppgaven: på iPhone og Mac i arket som en lenke alt åpnet, på nettsiden som det vanlige kortet. Før krysset hele raden av. Utseendet er ellers likt. Widgeten virket slik fra før. Angres: `git revert` av commiten.

## 26.12.2026 – Gjøremål, Budsjett og Almanakk for Windows (nye apper)
- Magasin-stilen fra Brev for Windows: ingen sidemeny, tittelen er menyen, og det som åpnes, fyller vinduet. Gjøremål er mørkegrønn, Budsjett mørkeblå og Almanakk mørk lilla. Skissene er godkjent av Tor 26.12.2026. Appene er frosset etter lansering.

## 26.12.2026 – Budsjett, «Framover»: lista under Inntekt (Tor: «ja endre listen under lønn til å vise det»)
- Lista viser bare lønn, med navn som «Lønn CargoNet». Før viste den alt ført som inntekt. Ligger på serveren, så alle utgavene får det uten nytt bygg. Angres: `git revert` av commiten.
- Under en kategori står måneden vi er i øverst, «Desember 2026, hittil», og den teller i snittet når den trekker det opp (Tor: «Ta med de i Fremover også»). Angres: `git revert` av commiten.

## 26.12.2026 – Budsjett iOS 0.4.29 / Mac 1.0.35 / Windows: forklaringer i «Framover» (Tor: «Ja lag skissene du viste»)
- En åpen rad viser «Derfor …» og hvorfor beløpet er slik. Kategorier med egne beløp måned for måned spør om endringen gjelder bare måneden eller også de neste, med rutenett over månedene og angreboble. Støtte til en kategori samler seg på raden. Gjeld som betales tilbake, er en egen linje under Inntekt. Angres: `git revert` av commiten.

## 26.12.2026 – Lokal KI iOS 0.1.0 / Mac 0.1.0 (ny app i reserven ny1)
- Chat mot modellene på Tors egen PC: ferdige jobber, samtaler, «Snakk sammen», modeller, deling, widget, låst skjerm, Kontrollsenter og Siri, og «Vekk PC-en» (Tor: «Ja bruk det skallet og sett i gang å konvertere det til en llm chatbot mot denne tjenesten», skisse v2). Den tomme startskjermen og det stiplede ikonet er borte. Angres: `git revert` av commitene «Lokal KI».
- Etter skjermbildene (27.12.2026, før første opplasting): én tittel på start, vanlig marg i samtalen, symbolrad under svaret, fast bakgrunn bak titlene, norsk 24-timers klokke, og Modeller som PC-siden med avhuking, stripet plass og én knapp (Tors godkjente «Kompakt side» 26.12 kl. 23.56). Angres: `git revert` av commiten «Lokal KI (ny1): skjermene rettet, og modellene hukes av som på PC-siden».
- Inkognito og gruppen «Usensurerte» (27.12.2026, Tor: «de usensorerte modellene skal kune kjøre i incognito modus», «resultatet ikke lagres noe sted med mindre jeg eksplisitt velger å lagre»). Angres: `git revert` av commiten «Lokal KI (ny1): inkognito».
- Brev: kodeskanneren og regelen for adressen er flyttet til felles kode. Ingen endring i utseendet.
| 27.12.2026 | Lokal KI: arbeidsområde i stolpen, statusikoner i samtalen, svar fortsetter i bakgrunnen, mikrofonen bruker Apples diktering | Tor, skisse A og chat |
| 27.12.2026 | Lokal KI: samtaleoversikten som i Claude-appen, med festede samtaler | Tor, skisse |
| 27.12.2026 | Hjem iPad-vegg: Gjøremål-flis og kalender rett fra Google (samme kode som Almanakk). Angres: git revert av commiten «Hjem iOS: veggen henter kalenderne fra Google» | Tor, skisse |
| 27.12.2026 | Hjem iPad-vegg: rutenett med seks flisstørrelser, hold for å redigere, bilde-flis og Brev-flis. Angres: git revert av commiten «Hjem: veggen som rutenett» | Tor, skisse |
| 27.12.2026 | Hjem iPad-vegg: to oppsett (nær og borte) og flisene Jobb, Sparemål, Formue og Budsjett. Angres: git revert av commiten «Hjem iOS: to oppsett og fliser for Jobb og Budsjett» | Tor, skisse |
| 27.12.2026 | Jobb → Hjemme: vaktene og Dagsverk-skjermen synkes gjennom iCloud-nøkkelringen til Jobb-flisa. Angres: git revert av commiten «Jobb: dagsverk til Hjemme gjennom iCloud» | Tor |
| 27.12.2026 | Hjem iPad-vegg: Gjøreliste-flisa (Gjørelistas egen kode), Almanakk-flisa (Almanakks månedsskjerm), Liten måned, måling av nærhet, redigeringsrammene treffer flisene. Angres: git revert av commitene «Hjem iOS: …» fra 27.12 ettermiddag | Tor, «Lag B» |

## 27.12.2026 – Hjem: ny runde på veggen (skisser godkjent av Tor kl. 18.27)
- Hva: se hjem-ios/DESIGN.md, «Veggen: redigering, stiler, fullskjerm, besøk og profiler». Ny fil VeggNytt.swift, TegneView.swift slettet.
- Hvorfor: Tors liste 27.12 kveld.
- Angre: revert commiten «Hjem iPad: stiler, fullskjerm, Legg til som galleri …».

## 27.12.2026 – Hjem: låst fullskjerm, Google Foto og justeringer (Tor kl. 19.31)
- Hva: se hjem-ios/DESIGN.md, «Låst fullskjerm, Google Foto og justeringer». Nye filer Laas.swift, Galleri.swift, Selfie.swift, GoogleFoto.swift.
- Hvorfor: Tors liste og bilde fra veggen 27.12 kveld, og tidligere godkjent skisse for låst fullskjerm.
- Angre: revert commitene «Hjem iPad: …» og «Jobb iOS: …» fra 27.12 kveld.
- Også: «Album til veggen» i Hjem for Android og kilden «Telefonen» i bildeflisa (kl. 19.39). Angre: revert commitene «Hjem Android: …» og «Hjem iPad: «Telefonen» …».
- 27.12: Hjem viser nattevakter bare på dagen de starter. Angre: revert commiten «Hjem: nattevakt bare på startdagen».
- 27.12: Jobb-flisa og Husarbeid-flisa justert, spilleautomat på «Vis tre andre». Angre: revert commiten «Hjem iPad: fem jobbrader og spilleautomat».
- 27.12: fullskjermikonet fjernet, Jobb-toppen på én linje, skjev flis etter vugging rettet. Angre: revert commiten «Hjem iPad: uten fullskjermikon».
- 27.12: Jobb-flisa har innstillingen «Sluttid» (Nederst, Skjul, På samme linje). Angre: revert commiten «Hjem iPad: valg for sluttid».

## 27.12.2026 – Gjøreliste: husarbeid i Historikk, hjemmeting blir stående (Tor kl. 21.13)
- Hva: Historikk viser også husarbeid krysset av i lista, med «Angre». «Dagens hjemmeting» står 20 sekunder etter krysset som fylte ringen. iPhone, Mac og nettsiden. Se gjoreliste-ios/DESIGN.md nederst.
- Hvorfor: Tor rakk ikke Angre etter et feiltrykk, lista forsvant, og han fant ikke avkryssingene.
- Angre: revert commiten «Gjøreliste: husarbeid i Historikk med Angre …».

## 28.12.2026 – Hjemme: iPhone Duo viser iPad-veggen på den indre skjermen (Tor kl. 02.44)
- Hva: den indre skjermen er iPad-veggen i samme mål, krympet, og flisene er live på begge. Ytre skjerm er uendret. Se hjem-ios/DESIGN.md nederst. Nye filer: VeggSpeil.swift.
- Hvorfor: Tor vil feilsøke og utvikle iPad-veggen fra telefonen.
- Angre: revert commiten «Hjemme: iPad-veggen live på den indre skjermen til iPhone Duo».
- 28.12 kl. 03.13: veggskjermen får beskjed fra serveren når klokka trykkes, i stedet for å spørre hvert 3. sekund. Ikke noe synlig er endret. På besøk sier klokka ikke lenger at veggen er åpen. Angre: revert commiten «Hjemme: klokka åpner veggen uten stadige spørsmål».

## 28.12.2026 – Gjøreliste og Hjem: fontenen øverst, husarbeid som gjentas i Historikk (Tor, natt)
- Hva: forfalte fontene-oppgaver står aller øverst i alle lister, widgeter og fliser. Historikk viser også husarbeid som gjentas, med «Angre». Nettsiden: «Dagens hjemmeting» står 20 sekunder etter full ring. Se gjoreliste-ios/DESIGN.md nederst.
- Hvorfor: Tors bestilling 28.12.
- Angre: revert commiten «Gjøreliste og Hjem: fontenen øverst …».
- Også: gjøremålslinja øverst i innboksen i Brev viser forfalt fontene først (bare databasen, `2026-12-28-brev_fontenen_forst.sql`). Angre: kjør de forrige versjonene av `brev_neste_gjoremal` og `brev_fullfor_oppgave`.
- 28.12 kl. 04: Hjemme har fått prøveveggen (alternativ, ikke standard), valg i Innstillinger → «Veggskjerm». Angre: velg «Vanlig», eller revert commiten «Hjemme: prøvevegg styrt fra serveren».

## 28.12.2026 – Gjøry: ny Android-app for husarbeid (Tor, natt)
- Hva: rom, oppgaver med måler og hjerter, stablede grafer måned for måned, historikk. Egne farger, former og tegninger. 0.3.0: oppgaver i faste måneder, og «Uten navn» i grafene for historikk uten person.
- Hvorfor: Tors bestilling 28.12. Prøveapp ved siden av Tody.
- Angre: revert commitene som begynner med «Gjøry (e1)».

## 28.12.2026 – Hjemme: lister på veggen, blyant, hele rader og bevegelse (Tor kl. 09.40)
- Hva: kryss av og legg til på handleliste- og huskeliste-flisa, «+ N eldre» på Beskjeder, ingen blyant uten innstillinger, aldri halve rader i notat og egne lister, åpninger og vugging på React Native-veggen. Se hjem-ios/DESIGN.md nederst.
- Hvorfor: Tors ja til funnene i feilregisteret.
- Angre: revert commitene «Hjem: … [bestilt]» for hver del.

## 28.12.2026 – Hjemme: egen vegg for hver iPad (Tor kl. 09.13 og 09.17)
- Hva: hver iPad har egne fliser og eget navn. iPhone Duo velger hvilken vegg den viser, med miniatyrer. Se hjem-ios/DESIGN.md nederst.
- Hvorfor: Tor: «alle iPadene skal ha sin egen skjerm».
- Angre: revert commiten «Hjem: hver iPad har sin egen vegg». De gamle radene (`hjem.vegg.*`) står urørt, så veggen fra før er der fortsatt.

## 29.12.2026 – Lokal KI: «Snakk sammen» i samtalen, ord for ord (Tor kl. 01.31 og 01.34)
- Hva: egen side fjernet. Hele samtalen vises mens de snakker, lydbølgen står der skrivefeltet er, tastaturknapp for å skrive i stedet. Appen ber PC-en velge modell og maskin. Se ny1-ios/DESIGN.md.
- Hvorfor: Tor: «det er ingen chat historikk eller skrivefelt», og ja til skissen.
- Angre: revert commiten «Lokal KI iPhone+Mac: Snakk sammen i samtalen».

## 29.12.2026 – Tors verktøy (Chrome): roligere forside på YouTube (Tor kl. 14.08)
- Hva: videoer under 50 000 visninger fra kanaler Tor ikke abonnerer på, vises ikke. Ny knapp på miniatyren skjuler en video i 30 dager. Resten hopper opp.
- Hvorfor: Tor: «tusen like videoer i en måned», og «Ikke interessert» påvirker algoritmen.
- Angre: velg «Av» under YouTube i innstillingene, eller revert commiten «Tors verktøy: roligere forside på YouTube».

## 30.12.2026 – Hjemme: «Noe annet» på husarbeid, og like fliser står i ro (Tor kl. 10.57–10.59)
- Hva: knapp med byttepil på husarbeidskortet i Smartflisa; bonus når oppgaven kommer igjen. Fliser som er like låst og åpen, animeres ikke når han går mot iPaden.
- Hvorfor: Tor: noen oppgaver er «skikkelig blæ», og da får han ikke lyst til å gjøre noe.
- Angre: `send-rn.py --tilbake`, eller revert commiten «Hjem vegg: Noe annet». Databasen: supabase/migrasjoner/2026-12-30-husarbeid-noe-annet.sql.

## 30.12.2026 – Hjemme: rolig bytte av innhold i Smartflisa (Tor kl. 11.19)
- Hva: det gamle toner bort mens det nye toner inn og siger på plass, omtrent ett sekund.
- Hvorfor: Tor: «bare poppe ut og inn», «litt jarring».
- Angre: `send-rn.py --tilbake`, eller revert commiten «Hjem vegg: rolig bytte i Smartflisa».

## 30.12.2026 – Hjemme: tre husarbeid med byttesymbol, og tettere handleliste i Smartflisa (Tor kl. 11.20–11.21)
- Hva: to–tre husarbeid i stedet for ett, symbol i stedet for «Noe annet»-knapp, tettere varerader.
- Hvorfor: Tor: «alltid skal vise to eller tre ting og bare ha Refresh-knappen», «plass til 1 ting til».
- Angre: `send-rn.py --tilbake`, eller revert commiten «Hjem vegg: tre husarbeid».

## 30.12.2026 – Hjemme: samleplakat etter knappetrykk på iPad og iPhone (Tor kl. 11.50)
- Hva: én stor grønn plakat som summerer flere trykk, i stedet for ett blink per trykk. Krevde bygg (bro 6); utseendet endres siden over nett.
- Hvorfor: Tor: «den ene skyver de andre vekk».
- Angre: fjern `<Plakat />` i hjem-rn/App.tsx og send over nett, så kommer den gamle tilbake.

## 30.12.2026 – Hjemme og Almanakk: riktige kalendere (Tor kl. 00.07 og 00.16)
- Hva: veggen viser kalenderne i det private settet i Almanakk, også de delte. Andres jobbkalendere kan ikke velges for nye avtaler, og appene skriver ikke lenger «(digitalt)» i titlene deres.
- Hvorfor: Tor: «Ja bare vis samme kalendere som Almanakk viser i Privat», og ja til å bare kunne se de andres.
- Angre: revert commiten «Kalender: andres jobbkalendere kan bare leses».

## 30.12.2026 – «(digitalt)» settes av serveren (Tor kl. 13.08)
- Hva: Almanakk og Brev skriver ikke lenger i titlene. Serveren gjør det innen et kvarter, bare i Tors egne møter, og aldri igjen når noen har fjernet det.
- Hvorfor: Tor: «alle sammen ikke skal gjøre en endring jeg ikke ønsker lengre».
- Angre: config `digitalt-merking` til `"paa": false`, og revert commiten «Kalender: appene setter ikke (digitalt)».

## 30.12.2026 – Lokal KI: flere samtaler, blå prikk, deling som PDF (Tor kl. 14)
- Hva: flere samtaler kan svare samtidig, blå prikk til svaret er lest, «Del» har «Som tekst» og «Som PDF», lys/mørk under Innstillinger. Sletting av inkognito fra lista skjer med en gang, med «Angre».
- Hvorfor: Tor ba om det.
- Angre: revert commitene «Lokal KI: …» fra 30.12.

- 30.12.2026 Lokal KI Mac: startskjerm som Claude med skjult sidefelt (skisse A, «Ja lag A»), modellpanel bak knapp øverst til høyre, Automatisk som standard.
- 30.12.2026 Tors verktøy 0.7.46: Tekstretter bruker appen Lokal KI på PC-en når den er på, ellers Ollama som før. Angre: revert commiten.
- 30.12.2026 Tors verktøy 0.7.47: Ollama og LM Studio tatt ut av Tekstretter («ja helt ut»). Lokal KI brukes; adressefelt og modellvalg er borte. Angre: revert commiten.
- 30.12.2026 Tors verktøy 0.7.48: Tekstretter når Lokal KI også fra Tors andre PC-er (adressen deles med Chrome-synk). Krever oppdatert Lokal KI på PC-en. Angre: revert commiten.
- 30.12.2026 ny1: fremdriftslinje for kodejobber nederst i samtalen (navn, tid, strek, milepæler), snurrende ring og blå prikk i lista (bestilt av Tor med bilde av Claude-appen). Angre: revert commiten.
- 30.12.2026 ny1: stykket i framdriftslinja som pågår, fylles etter hvor langt Muse er i sin egen plan (Tor: «at de oransje barene faktisk også hadde reel fremgang i seg»). Angre: revert commiten.
- 30.12.2026 ny1 iPhone: nytt spørsmål rulles til toppen og svaret skrives under, som i Claude (Tor viste at det ble klemt nederst). Angre: revert commiten.
- 30.12.2026 Lokal KI iPhone og Mac: meldingskø under svaret, steg-linje over svaret og «Rydd og fortsett» over skrivefeltet (Tor sa ja etter tegnet skisse). Angre: revert commiten.
- 30.12.2026 Lokal KI iPhone og Mac: bryter «Varsler» på Innstillinger, med lokalt varsel når et svar eller en kodejobb blir ferdig mens appen ikke er framme (Tor sa ja etter tegnet skisse). Angre: revert commiten.

## 30.12.2026 – Handle: lenker vises kort og kan åpnes (iPhone, Mac, Android)
- Hva: en vare med en adresse vises som navn + domene i lenkefargen, og et trykk åpner den. Sirkelen krysser av som før. Varen i databasen er uendret. Delt kode, så lista i Gjøreliste, Hjem og Hjem for Android får det samme.
- Hvorfor: Tor: «istedenfor bare viser kort hva dette er og at linken funker».
- Angre: revert commiten «Handle: lenker».

- 31.12.2026 Hjemme: nyttårslista (hjem_nyttaar) står i den store bildeflisa til alt er krysset av, så kommer bildene tilbake. Midlertidig, fjernes etter nyttår (Tor).
- 31.12.2026: Hjem iPhone: siden «Før midnatt» (nyttårslista, legge til og krysse av; nye går til Tody). Midlertidig.
- 31.12.2026: Hjemme (veggen og telefonsidene, over nett): felles animasjon på avkryssing og «Gjort» (hjem-rn/kryss.tsx): hake som spinner, lysglimt med ringer og partikler, haptikk, raden glir ut, de andre glir på plass, nye toner inn. Ringen og fyrverkeriet i «Før midnatt» smeller ut. Av med «Reduser bevegelse». Oppsett og menyer er uendret. Tilbake: `git revert` av commiten eller `send-rn.py --tilbake` (Tor: «alle avkryssinger på Hjem … må ha satisfying animasjoner»).
- 31.12.2026 Ønskeliste (e3): første utgave med innhold, bestilt av Elisabeth i appen. Angre: revert commiten «Ønskeliste Android (e3) 0.2.0».
- 31.12.2026: Hjemme (over nett): avkrysset rad står stille i 1,4 s mens animasjonen spiller, og glir så ned til de avkryssede (liste, Vaner, Dagen, «Før midnatt») eller ut nedover (der de ikke vises). Lister med fast rekkefølge (platting, møte, gjester, pakkelista i stor visning, rutenett) flytter ikke på noe. Tilbake: git revert av commiten.

## 31.12.2026 – Hjemme: tre lydbilder å bytte mellom på Lysshow-flisa
Tor: «Lag alle tre visualiseringene og la meg bytte mellom de» (skisse A søyler, B bølger, C pulsringer). Ny stil «Ringer», og to knapper på flisa: neste lydbilde (A, B, C) og mikrofon av/på. Ingen ny flis og ingen nytt bygg (over nett). Bare iPad-veggen; Android deler koden. Angre: revert commiten.
## 31.12.2026 – Handle: pakker, «Claude foreslår», middager og avkryssing som i Hjemme (iPhone, iPad)
- Hva: tre middagsfliser øverst, forslagsrader under butikkene, arket Pakker, animert hake før raden glir ned. Ligger i felles/Handle, så Hjem og Gjøreliste får det samme.
- Hvorfor: Tor godkjente punktene.
- Angre: revert commiten «Handle: pakker, forslag, middager».
- 31.12.2026: Hjemme (veggen): ny flis «Tomt for noe?» med store knapper som legger faste varer på handlelista (Tor bestilte den uten skisse). Ingen eksisterende fliser er flyttet eller endret. Angre: revert commiten «Hjem: flisa Tomt for noe».
- 31.12.2026: Handle iPhone: ny widget «Handlelista» (låst skjerm, StandBy, Smart-stabelen, hjemskjermen). Appen får en delt nøkkelringgruppe og en egen widget-del (`no.sparhell.handle.widgets`). Skjermene i appen er uendret. Angre: revert commiten «Handle: widget på låst skjerm».

## 31.12.2026 – Handle iPhone: kompakt liste og ny «Ny vare» (Tors godkjente skisse)
Butikkdeler med avkryssede og forslag inni, sveip for Senere/Aldri, dra mellom butikker, butikkfelt, send-tast, «Pleier å kjøpe» flyttet til «Ny vare». iPad og Mac uendret. Angre: forrige commit av felles/Handle.
| 1.1.2027 | Lokal KI (ny1) iPhone og Mac: velger over skrivefeltet som viser hvor chatten går (Visning eller MacBooken, inkognito), Visning går foran MacBooken, erstatter modellinja på start og «Går til …»-linjene. Angres: git revert av commiten «Lokal KI (ny1): velger over skrivefeltet» | Tor, «lag A» |

## 1.1.2027 – Handle (iPhone)
- Langt trykk på en vare: «Flytt» åpner arket med alle butikkene.
- «Aldri» og «Ikke for oss» kan angres i boblen nederst.

## 1.1.2027 – Budsjett (iPhone og Mac): reservekoden og flyttingen til PC-en
- «Bruk reservekoden» under «Lås opp og hent», ark med kodefelt, «Lim inn», «Lås opp». Rad «Flytt tallene til PC-en» i Sikkerhet. (Tor, «ja»). Angre: revert commiten.

## 1.1.2027 – Budsjett (iPhone og Mac): PC-en uten sky, forslag fra Lokal KI
- Er PC-en satt opp, går appen ikke til skyen uten kontakt med den. Overskriften over et lokalt forslag er «Forslag fra Lokal KI». (Tor, «ja»). Angre: revert commiten.

## 1.1.2027 – Budsjett (iPhone og Mac): banknøkkelen
- Fottekst under Sikkerhet sier om nøkkelfila er lagret kryptert og slettet. (Tor). Angre: revert commiten.

## 2.1.2027 – Budsjett (iPhone, Mac og Windows): Les inn faktura
- Knapp i Til gjennomgang og arket «Kortfaktura». Teksten «Send lista i chatten» er byttet ut. (Tor, «bygg uten skisse»). Angre: revert commiten.

## 2.1.2027 – Budsjett (iPhone, Mac og Windows): tryllestaven uten KI, «Spør Lokal KI»
- Tryllestaven dekker forbruk og mål og fyller resten opp til snittet, uten KI. Egen knapp «Spør Lokal KI» på alle tre. (Tor). Angre: revert commiten.
