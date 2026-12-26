# Gjøremål for Windows: paritet med Mac

Fasit for hva Windows-appen skal kunne. Mac-utgaven er målet; iPhone og nettsiden er tatt med der Mac mangler noe.
Etter lansering er appen frosset, så alt her skal være på plass før første utgave. Skjermene ble bygget 26.12.2026.

**Status**

| Ord | Betyr |
|---|---|
| bygget | Virker i appen. Regelen ligger i `Gjoreliste.Core` når siste kolonne nevner et kall, ellers bare i `Gjoreliste.App`. |
| endret | Bygget på en annen måte enn på Mac. Forskjellen står i raden. |
| nei | Gjelder ikke Windows. Grunnen står i raden. |

**Kildene** er forkortet: `M` = `gjoreliste-mac/GjorelisteMac/MacViews.swift`, `App` = `GjorelisteMacApp.swift` samme sted.
De andre ligger i `gjoreliste-ios/Gjoreliste/`: `Store`, `Spill`, `SpillV` (SpillViews), `Tell` (Tellere), `Score`, `Ko`, `API`,
`Views`, `Ring`, `Push` (PushVarsler). `Widget` = `gjoreliste-ios/Shared/WidgetShared.swift`. Tallet er linja det begynner på.

Alt i motoren henger på klassen `Motor`. Skjermen lytter på `Motor.Endret` (samlet beskjed) eller `PropertyChanged` og leser
på nytt. Alle kall gjøres fra skjermtråden. Handlinger virker straks og ligger i køen på disken når metoden er ferdig, så de har
ikke `Async` i navnet. Bare det som må vente på nettet, har det.

**Slik kobles den til:** lag `Motor` med `SupabaseKlient` og en `Motoroppsett` (`Mappe`, `Filer = new SupabaseFillager(…)`,
`Feillogg` til `Feilko`). Kall `LastAsync()` ved oppstart, `HentFramAsync()` når vinduet hentes fram, `MerkSidenSistSett()` når det
legges bort, `TikkAsync(sanntid)` hvert 30. sekund og `SkrivNaa()` når det lukkes. `Sanntid` følger `Motor.LiveTabeller` og
kaller `MeldEndring` på skjermtråden.

---

## 1. Hovedvinduet og sidepanelet

| Funksjon | Kilde | Status | I motoren |
|---|---|---|---|
| Tre kolonner: lister, liste, oppgave | M 122 | endret | Én flate, som skissen: listene ligger i tittelmenyen, og oppgaven fyller vinduet |
| Sist valgte liste huskes | App 48 | bygget | `Valg.Liste` |
| Listene I dag, Gjøremål, Husarbeid, Senere i dag, Lagt bort, Gjort, Venter | M 14, 195 | bygget | `DagensListe`, `Husarbeidsliste`, `SenereIDag`, `LagtBort`, `Prosjektliste`, `Sidetall()` |
| «Senere i dag» vises bare når den har noe | M 209 | bygget | `Sidetall().Senere` |
| Venter med «N · purr i dag» under | Tell 610 | bygget | `VenterTall()`, i tittelmenyen |
| To største prosjekter, valgt prosjekt alltid, «Vis alle prosjekter» huskes | M 217 | bygget | `SideProsjekter()` |
| Dra en oppgave til en liste (ikke Husarbeid, Senere i dag eller Venter) | M 240 | endret | Det finnes ingen sidemeny å dra til. «Flytt til prosjekt», «Ikke nå» og «Gjort» i menyen gjør det samme |
| Tom rute: «Velg en oppgave for å se den her» og «Pausespill» | M 135 | endret | Ingen egen rute. «Pausespill» ligger i tittelmenyen og i en tom liste |
| Esc tømmer valget | M 320 | bygget | |
| Søk i alle oppgaver, åpne først, så gjort og strøket, høyst 60 | M 372, Store 1316 | bygget | `Sok(q)` |
| «1 treff» / «N treff», «Ingen oppgaver med «…».» uten treff | M 403 | bygget | |
| Oppdater med en gang (⌘R) | M 352 | bygget | `LastAsync()` |
| Live: endringer fra andre enheter kommer av seg selv | Store 2349 | bygget | `MeldEndring(tabell)` fra `Felles.Core.Sanntid` |
| Klokkeslett som nås, og døgnskille, tegner lista på nytt | Store 1392, M 500 | bygget | `TikkAsync()` hvert 30. sekund |
| Lenken `gjoreliste://task/<id>` åpner oppgaven | M 175, Store 1080 | bygget | `Lenker.OppgaveFra(uri)`, så `Finn(id)` |
| Feilbanner øverst: tekst, tjeneste og kode, «Prøv igjen», lukk. Oransje | Tell 1304 | bygget | `Feil`, `ProvIgjenAsync()`, `LukkFeil()` |
| Angre-boblen nederst i 3 sekunder (4 for hjelp) | M 1427, Store 1362 | bygget | `Angre`, `AngreSiste()`. Står så lenge mikrofonen er i bruk (`AngreHoldes`) |
| Spørsmål fra eksperimentene med tommel opp og ned | Spill 450, SpillV 290 | bygget | `Sporsmal`, `Svar` |
| Grønn feiring når noen trykker på en knapp hjemme | felles/Feiring 8 | bygget | hendelsen `Feiring` |

## 2. Toppen (poengtavla)

| Funksjon | Kilde | Status | I motoren |
|---|---|---|---|
| Poeng i dag som stort tall, «N av M oppgaver» | M 838 | bygget | `Topp()` |
| Bytte mellom Poengtavla og Dagens strekning | M 868 | bygget | `Innstillinger.Topp`, `Topp().Andel` |
| Dagsmålet nådd: grønt kort med gjøremål, andre ting og ajour-linje | M 896 | bygget | `Topp().Nadd`, `GjortLinje`, `AjourLinje()` |
| «+N» i 1,4 s etter egen avkryssing | M 820 | bygget | `SisteHandling` |
| Ukas beste ved klikk på tallet | M 846 | bygget | `UkasBeste()` |
| Hjemme-ringen: husarbeid i lista mot dagens mål | SpillV 654, Spill 719 | bygget | `HjemmeStatus()` |
| Brikken «+N andre» fra Brev, Regnskap og Fiken | Store 1227 | bygget | `AndreTing(dag)`. Borte når målet er nådd, som «N av M oppgaver» og strekningen (M 918) |
| Ajour-dato med pil ned, opp eller rett fram | Spill 280–323 | bygget | `AjourTekst()`, `AjourTrend()` |
| Siden sist: tallet teller opp, linja sier hvor poengene kom fra | Spill 590–707 | bygget | `SidenSist`, `SjekkSidenSist()` |
| Siden sist: grønne rader som klapper sammen én og én | SpillV 585 | bygget | `SidenSist.Rader` |
| Merke på ikonet: igjen til dagsmålet, aldri hele bunken | Spill 394 | bygget | `Merketall`: oppgavelinje-merke på Windows |

**Dagsmålet er serverens tall.** Planen hentes fra config-raden `dagsmal-plan`. Mangler dagens plan (rett etter midnatt, eller
uten nett over et døgn), viser Windows «N gjort i dag» i stedet for et mål, og merket på ikonet er borte. Apple-appene har da en egen reserveregning;
den er med vilje ikke tatt med, for bestillingen sier at målet aldri skal regnes ut lokalt.

## 3. Lista «I dag»

| Funksjon | Kilde | Status | I motoren |
|---|---|---|---|
| Dagens hjemmeting øverst til ringen er full, «Vis N andre» | M 432, Spill 737 | bygget | `Hjemmedel()`, `VisAndreHjemmeting()` |
| I møte eller på kontoret: hjemmetingene lagt sammen til «Vis N hjemmeting – du er borte nå» | M 394 | bygget | `Hjemmedel()`, `VisHjemmeLikevel()`. Vises på samme sted, til møtet er over |
| Lagt sammen når kalenderen sier møte eller kontor | M 441, Spill 948 | bygget | `BorteNa`, holdt ved like av `TikkAsync()` |
| Handlelista som én rad: «Handle N ting» | M 482 | bygget | `Handle` (egen klasse `Handleliste`) |
| Gjøremål: antall fra innstillingene + 5, «Vis 5 til», «Vis færre» | M 474 | bygget | `DagensListe(ekstra)` |
| Klar til å trykke-kort etter rad 3, 6, 9 og 12, høyst fire | M 524, Spill 756 | endret | `DagensListe(ekstra).Rader`. Det første kortet står øverst, som i skissen, og så etter hver tredje rad. Med «Første oppgave stor» er det som på Mac |
| ✦ på oppgaver som er klare, men ikke har fått kort | M 672 | bygget | `KanKlar(t)` |
| Første oppgave stor | M 480 | bygget | `Listerad.Stor` |
| Innbokser som teller ned, når de er slått på | Tell 135 | bygget | `Tellere` |
| Senere i dag med klokkeslett | M 458 | bygget | `SenereIDag()` |
| Raden: tittel som aldri kuttes, kilde, frist, viktig, lagt bort-tekst, poeng | M 588 | bygget | `KildeKort`, `Poeng`, `LagtBortTekst` |
| Haken står i 0,9 s med overstreket tittel før raden glir ut | M 606 | bygget | kall `Fullfor` etterpå |
| Dobbeltklikk gir aldri to avkryssinger | Store 1401 | bygget | sperre på 1,5 s i `Fullfor` |
| Uka fra kalenderen glir ned under avtale-oppgaver | M 701, SpillV 1461 | bygget | `Uke(t)`, `AvtaleLinje(t)`, se punkt 7 |
| Høyreklikk: Gjort, Ikke nå, Hev/Demp, Flere valg, Flytt, Kopier, Stryk | M 745 | bygget | samme kall som i oppgaven |
| Poengkapselen åpner Hev og Demp | M 774 | bygget | `Hev`, `Demp` |
| Rekkefølgen holdes 1,2 s etter endret prioritet | Store 893 | bygget | i `DagensListe` |

## 4. Oppgaven til høyre

| Funksjon | Kilde | Status | I motoren |
|---|---|---|---|
| Tittel og notat redigeres rett i feltet | M 1165, Store 1307 | bygget | `EndreTekst` (bare feltene som er endret) |
| Fra-linja, med sitat og lenke per kilde | SpillV 472 | bygget | `FraLinje(t)`, `Kilde` |
| Åpne i Brev (`brev://epost?mid=`), Gmail som reserve | Store 39, SpillV 1764 | bygget | `Lenker.BrevLenke(kilde)` |
| Gjort | Store 1404 | bygget | `Fullfor` |
| Ikke nå: forslag fra Claude, Noen dager, En ukes tid, årstid, Noen uker, På ubestemt tid, Velg dato | Tell 1015, Store 1475 | bygget | `IkkeNaaValgene(t)`, `LeggBort`, `LeggBortLenge`, `LeggBortTil` |
| Hent tilbake | Store 1333 | bygget | `HentTilbake` |
| Gi til: Claude skriver e-posten, saken går til Venter når den er sendt | Tell 933, Store 2182 | bygget | `GiTil`, `KanGisBort` |
| Flere valg, Stryk fordi: Var allerede gjort, Ikke viktig, Stemmer ikke, Ikke lag flere sånne | Tell 981 | bygget | `Strykvalg.Alle`, `Stryk(id, valg)` |
| Sett tilbake på gjort og strøket | Store 1342 | bygget | `SettTilbake` |
| Lenkene i notatet som egne rader | Tell 247 | bygget | `Lenker.Finn`, `Lenker.Kort` |
| Vedlegg: legg ved bilde eller PDF, åpne, fjern | Tell 303, Store 1280 | bygget | `LeggVedAsync`, `HentVedleggAsync`, `FjernVedlegg` |
| Bilder gjøres om til JPEG, høyst 1600 punkter | Tell 438, API 312 | bygget | WIC i skjermprosjektet før `LeggVedAsync` |
| Lenkene i `docs` | M 1240 | bygget | `Oppgave.Lenker` |
| Si noe om denne | SpillV 1240, Spill 1252 | bygget | se punkt 6 |
| Raske knapper: Ring (navn og nummer) og nettside | SpillV 1852 | bygget | `RaskeHandlinger(t)` |
| Utkastet fra Brev, med «Vis hele» | SpillV 1682 | bygget | `HentUtkastAsync`, `UtkastGjelder` |
| Claude kan hjelpe: trinn av og på, valg, Lag utkastet, Jeg gjør det selv | Tell 454 | bygget | `HjelpTrinn`, `HjelpVelg`, `HjelpBestill`, `HjelpSelv`, `HjelpEndre` |
| Ring meg når jeg drar hjemmefra (iPhonen ringer) | M 1292, Store 1301 | bygget | `SettRing` |
| Prioritet Dempet, Normal, Hevet | SpillV 393 | bygget | `SettPrioritet` |
| Poeng «N av 100» med delene, Full, Halv eller Av | SpillV 423 | bygget | `Scoredeler`, `SettJustering` |
| Gjentas | SpillV 552 | bygget | `SettGjentas` (lagres, se avvik) |
| Ikke før kl. | SpillV 523 | bygget | `SettKl` |
| Prosjekt | M 1300 | bygget | `SettProsjekt` |
| Mini-uke med forslag | M 1334 | bygget | `Oppgave.Uker` |

## 5. Klar til å trykke

| Funksjon | Kilde | Status | I motoren |
|---|---|---|---|
| Kort for steg i en kjede, eller ligget i 14 dager med ferdig forslag | Spill 756–782 | bygget | `KanKlar`, `KlarKontekst` |
| Ett trykk åpner alt, neste lukker | SpillV 686 | bygget | `ErApnet`, `VeksleApen` |
| Alle stegene i rekkefølge, gjort med hake | SpillV 780 | bygget | `KjedeSteg` |
| Notatet delt i punkter, aldri en tekstvegg | Store 2229 | bygget | `Tekst.Deler` |
| Forslagsknapper: e-post, ring, åpne, godkjenn | SpillV 1910 | bygget | `UtforForslag` gir lenken skjermen åpner |
| Engangslenker til innlogging åpner forsiden i stedet | SpillV 1899 | bygget | `Lenker.Trygg` |
| Del opp, også når Claude må lage planen først | Spill 806 | bygget | `KanDelesOpp`, `DelOpp` |
| Lagre i Kontakter | SpillV 840 | bygget | `Lenker.Kontaktkort` åpner en .vcf i Kontakter |
| Gjør noe annet | Spill 848 (nettsiden) | nei | Finnes bare på nettsiden. «Si noe» gjør det samme. Motoren har `GjorAnnet` |
| Legg bort noen uker, Stryk | SpillV 880 | bygget | |

## 6. Si noe om denne

| Funksjon | Kilde | Status | I motoren |
|---|---|---|---|
| Send tekst til Claude, «jobber» vises med en gang | Spill 1252 | bygget | `SiSendAsync` |
| Feiler sendingen, står teksten og feilen i feltet | Store 404 | bygget | `SiFeil(id)` |
| Kladden huskes per oppgave | SpillV 1363 | bygget | `Valg.SiKladd` |
| Valgene kommer fram når Claude er ferdig | Spill 1232 | bygget | `Si(id)` henter hvert 3. sekund, hendelsen `SiKlar` |
| Ta flere valg, sveip bort, Ferdig, Fortell mer | Spill 1275–1450 | bygget | `SiVelg`, `SiSveip`, `SiFerdig`, `SiSendAsync(…, fortellMer)` |
| Klikk på et tatt valg angrer det | Spill 1398 | bygget | `SiAngreValg` |
| Legg bort, Stryk og Gjort skjer først ved Ferdig | Spill 1415 | bygget | |
| Gamle datoer i forslag blir «i dag» eller «i går» | Spill 1371 | bygget | `Tekst.RelativeDager` |
| Ring, gave og risting | SpillV 957 | bygget | |

## 7. Avtaler og uka

| Funksjon | Kilde | Status | I motoren |
|---|---|---|---|
| Uka fra egne kalendere rundt foreslått dag | SpillV 1461, Spill 932 | bygget | `HentUkeAsync`, `Uke(t).Hentet` |
| Godta foreslått dato, Behold én av to, Angre | Spill 968–984 | bygget | `GodtaDato`, `VelgAvtale` |
| Skru kalendere av og på, og hvor uka vises | SpillV 1791 | bygget | `Valg.Ukevisning`, `Valg.SkjulteKalendere` |
| Åpne i Almanakk | SpillV 1530 | bygget | `almanakk://forslag`, samme lenke som Mac. Vises bare når Almanakk er registrert på PC-en |

## 8. Husarbeid og kjeder

| Funksjon | Kilde | Status | I motoren |
|---|---|---|---|
| Menyer for Oppvask, Klesvask, Søppel og Fontene med steg og poeng | M 1089, Store 1806 | bygget | `Kjeder.Grupper`, `KjedeMeny(gruppe)` |
| Antall i dag på knappen, «ikke ferdig» når en runde er åpen | M 1115 | bygget | `StegIDag`, `HarApenRunde` |
| Hvert trykk teller, flere runder samtidig | Store 1905 | bygget | `LoggSteg` |
| Bonus når hele kjeden er gjort av deg | Store 1973 | bygget | |
| Neste steg legges i lista og varsles når tiden er inne | Store 2006 | bygget | hendelsen `VarselEndret`, se punkt 12 |
| Var alt ren, Elisabeth tok den, Ikke aktuelt | Store 1847 | bygget | `LoggSteg(id, slag)` |
| Fjern et feiltrykk, også bonusen og oppfølgingen | Store 1594 | bygget | `FjernHusarbeid` |

## 9. Gjort og Venter

| Funksjon | Kilde | Status | I motoren |
|---|---|---|---|
| I dag øverst, så dag for dag med poeng, siste 60 dager, «Vis eldre» | Tell 792 | bygget | `Gjort(dagerVist)` |
| «N ting gjort i dag», poeng siste 7 dager, beste dag | Tell 821 | bygget | `Gjort(...).Fotnote` |
| Angre på gjort, strøket og svart | Store 2342 | bygget | `AngreGjort` |
| Venter: hvem, hva, purr nå eller purr dato | Tell 639, Store 2117 | bygget | `VenterListe()`, `PurrTekst` |
| Har svart, Purr senere, Ikke purr, Ferdig, Tilbake til meg | Store 2153–2222 | bygget | `HarSvart`, `PurrSenere`, `IkkePurr`, `GittBortFerdig`, `TilbakeTilMeg` |
| Vis mer: resten som punkter, dato i fet | Tell 657 | bygget | `Tekst.Deler`, `Tekst.DatoForst` |

## 10. Ny oppgave og sortering

| Funksjon | Kilde | Status | I motoren |
|---|---|---|---|
| Legg til, Neste (skriv en til), Gjort med en gang | M 1375 | bygget | `NyOppgave`, `NyGjort` |
| Kladden overlever at vinduet lukkes, ikke Avbryt | Store 57 | bygget | `Valg.NyKladd` |
| Finnes en åpen oppgave med samme tekst, krysses den av | Store 1632 | bygget | `NyGjort` |
| «Jeg har kjøpt tannbørste» forstås som gjort | Store 1700 | bygget | `Tekst.AlleredeGjort`, brukes av tale |
| Sorteringsrunde med kort, 20 om gangen: stryk, ikke nå, behold, angre | SpillV 67, Spill 535 | bygget | `SorteringsListe`, `Sorter`, `AngreSortering`, `SorteringFerdig` |
| Del til Gjøreliste (Mac: del-utvidelse) | gjoreliste-mac/GjorelisteMacDel, Store 1673 | endret | `NyDelt`. Et delingsmål krever pakket app. Slipp tekst eller en lenke på vinduet i stedet |

## 11. Handlelista

| Funksjon | Kilde | Status | I motoren |
|---|---|---|---|
| Legg til, finnes fra før, forslag mens du skriver | felles/Handle/HandleLager 225 | bygget | `Handleliste.LeggTil`, `Forslag` |
| Kryss av, slett, Angre i seks sekunder | HandleLager 250 | bygget | `KryssAv`, `Slett`, `AngreSiste` |
| Pleier å kjøpe (3), Handlet per vare siste 30 dager | HandleLager 175 | bygget | `Pleier`, `HandletPerVare` |
| «Melk, egg og kaffe», fem første «og N til» | HandleLager 195 | bygget | `Handleliste.Varetekst` |
| Avviste endringer nevner varen, «Prøv igjen» | HandleLager 420 | bygget | `Handleliste.Feil`, `Handleliste.ProvIgjenAsync` |
| Uten nett: «N endringer sendes når nettet er tilbake.» | HandleLager 215 | bygget | `VentendeTekst`, `Frakoblet` |
| 15 poeng når lista er tom | Spill 191 | bygget | gis av databasen, vises med `Handleliste.Poeng` |
| Ring meg ved butikken | HandleLager 45 | nei | Krever posisjon på telefonen. Bryteren finnes bare i Handle på iPhone. |

## 12. Innstillinger, konto og varsler

| Funksjon | Kilde | Status | I motoren |
|---|---|---|---|
| Toppen, første stor, husarbeid i samme liste, innbokser, antall 3–15 | M 1530 | bygget | `Innstillinger`, `EndreInnstillinger` |
| Hvor mye teller: frist, hast, ventetid | M 1560 | bygget | `EndreInnstillinger(i => i.SettVekt(…))` |
| Plakaten: ferie, dager av, bursdag | Widget 275 | bygget | `Plakat`, `EndreInnstillinger` |
| Plakaten oppe: bare Ring meg-oppgaver synes, Ta ned, Sett opp | M 85, Store 1028 | bygget | `Plakat`, `PlakatOppgaver`, `SettPlakat` |
| Spill: Auto, På, Av per eksperiment, med måling | SpillV 290 | bygget | `Modus`, `SettModus`, `Maling(e)` |
| Historikk: husarbeid og valg i Claude foreslår, med Angre | Tell 1145 | bygget | `Historikk()`, `AngreHistorikk` |
| Det Claude har lært, Glem | Tell 1110 | bygget | `Laert`, `Glem` |
| Logg inn i hovedvinduet, tydelig når den mangler | M 1449 | bygget | `LoggInnAsync` |
| Logg ut med valgboks når endringer ikke er sendt | M 1620 | bygget | `HarVentende`, `VentendeTekst`, `SendVentendeAsync`, `LoggUtAsync` |
| Flere kontoer samtidig | M 1590, Store 936 | nei | Felles innlogging på Windows har én konto. Bytt ved å logge ut og inn. |
| Varsler med Gjort og Ikke nå | App 158 | endret | `VarselEndret`, `VarselTrykk`. Kommer bare mens appen går, også fra kurven. Et trykk når appen er lukket, starter den og gjøres når vinduet er klart |
| Automatisk oppdatering | Brev for Windows | bygget | Velopack, som i Brev |

## 13. Stemmestyring (som i Brev for Windows)

Tolkes av `Felles.Core.Talekommandoer`; `Tale.Lag(motor, skjerm)` registrerer alle. Skjermen
implementerer `ITaleskjerm` (hva som er valgt, bytt liste, søk, kort svar). Hele setningen må passe, så et diktat som
begynner med «stryk» aldri stryker noe. Alt annet blir «Si noe om denne» når en oppgave er åpen, ellers en ny oppgave.

| Si | Gjør |
|---|---|
| ferdig, gjort, kryss av | Gjort på valgt oppgave |
| ikke nå, legg bort | Noen dager |
| en uke, legg bort en uke | En ukes tid |
| noen uker / på ubestemt tid | Lagt bort lenge |
| hent tilbake | Hent tilbake |
| stryk, stryk den | Stryk |
| ikke viktig / stemmer ikke / ikke lag flere sånne | Stryk med grunn |
| hev, viktig / demp / normal prioritet | Prioritet |
| ring meg | Ring meg på |
| gi til NAVN | Gi til, bare navn som står i lista over personer |
| neste, forrige | Flytter valget (skjermen gjør det) |
| ny oppgave TEKST, legg til TEKST | Ny oppgave. «jeg har …» blir gjort med en gang |
| handle TEKST, legg til i handlelista TEKST | Varer på handlelista, også med en oppgave åpen. Boblen sier hvilke, med Angre |
| søk etter TEKST | Søk |
| vis i dag, gjøremål, husarbeid, lagt bort, gjort, venter | Bytter liste |
| satt inn i oppvaskmaskinen, tømt oppvaskmaskinen, satt på vask, tatt ut søpla, byttet vann i fontenen | Steget i kjeden |
| angre / avbryt | Angre siste, også på handlelista, i sorteringen og etter «finn». Er det ingenting, sies det / lukk |

## 14. Pausespill

Reglene ligger i `Gjoreliste.Core/Pausespill/`, uten tegning. Hvert spill lagres av seg selv med `Lokalt` (`new Tall2048(motor.Spillager)`) under navnet
`pausespill.<navn>`. Kilde: `felles/Pausespill/`. Skjermen lager brettet og tar imot klikk og taster. Aldri rødt.

| Spill | Motor | Slik bygges skjermen |
|---|---|---|
| 2048 | `Tall2048` | Rutenett 4 × 4. Brikkene har fast id, så flytting kan animeres. Piltaster eller dra. Angre ett trekk, Nytt |
| Minesveiper | `Minesveiper` | 9 × 9, 10 miner. Første klikk er trygt. Veksle Åpne og Flagg, høyreklikk setter flagg. Miner i grått og oransje |
| Sudoku | `Sudoku` | 9 × 9, Lett (38 tall står) og Middels (30). `LagAsync(niva)` når `Tomt`, det går på en bakgrunnstråd. Notater, klokke mens det er åpent, kollisjon i oransje |
| Bokstavbrikker | `Bokstavbrikker` | Ordet øverst, hylla under. Bokstavtaster legger brikker, ⌫ tar tilbake, ↩ legger ordet. Stokk, Bytt alle (koster en runde) |
| Ordet | `Ordet` | 6 × 5 ruter og norsk tastatur. Grønn, gul og grå. Dagens ord er det samme på alle enheter |

Ordlistene er `Pausespill/ordlister.txt`, kopiert fra `felles/Pausespill/Ordlister.swift`: ordfrekvens for bokmål fra **wordfreq**
(Robyn Speer m.fl.), data under **CC BY-SA 4.0**. Kilden må stå i appens «Om».

«Nytt» (og «Bytt alle») kan angres: vis en knapp i seks sekunder mens `KanAngreNytt` er sann, og kall så `GlemForrige()`.

Spillene krever ikke nett og gir ingen poeng.

## 15. Finnes på iPhone eller nettsiden, ikke på Mac

| Funksjon | Kilde | Status | Vurdering |
|---|---|---|---|
| Synk med Apples Påminnelser | RemindersSync | nei | Windows har ingen tilgang til Påminnelser. iPhonen gjør synken, og resultatet kommer hit som vanlige oppgaver, som på Mac |
| Widgeter på hjemskjerm og låst skjerm | Widget | nei | Windows-widgeter krever pakket app og egen leverandør i Widgets-panelet, og finnes ikke i Windows 10. Merket på oppgavelinja dekker tallet |
| Klokka, Smart Stack | Klokke, tabellen `klokke` | nei | Apple Watch. Windows skriver aldri i `klokke` |
| Dynamic Island | | nei | Finnes ikke |
| Siri og Snarveier | Shared | nei | Erstattes av stemmestyringen i punkt 13 |
| Samtalen «Ring meg» | Ring, Edge `gjoreliste-ring` | nei | Bruker CallKit og posisjon. Bryteren finnes på Windows, iPhonen ringer |
| Push: morgenhilsen og stille oppdatering | Push, `gjoreliste_varsler` | nei | Går gjennom Apples tjeneste. Sanntid dekker oppdateringen mens appen er åpen |
| Haptikk | Store 15 | nei | Ingen motor i PC-en |
| Sidemarg-test, søylen på iPhone Duo | Views | nei | Gjelder telefonskjermen |
| Nettbrettmodus | gjoreliste/index.html | nei | Bare for nettbrettet på veggen |
| Gjør noe annet | nettsiden | nei | Se punkt 5 |

## 16. Tabeller, funksjoner og hva som skrives

| Navn | Leses | Skrives | Merknad |
|---|---|---|---|
| `tasks` | ja | ja | Bare feltene som er endret, pluss `updated_at` |
| `waiting` | ja | oppdater | |
| `wins` | ja | sett inn, slett | `utsatt-…` og `spill-…`. `chore-…` og `hjemme-…` lager databasen |
| `chore_log` | ja, siste 500 | sett inn, slett | |
| `meetings`, `projects` | ja | nei | |
| `config` | ja | `gjoreliste-innstillinger`, `gjoreliste-laert` | Leser også `dagsmal-plan`, `dagsmal-nadd`, `gjoreliste-personer`, `hjemme-mal` |
| `spill_logg` | 30 dager | sett inn | |
| `gjoreliste_si` | 7 dager | oppdater | Raden lages av Edge-funksjonen |
| `gjoreliste_hendelser` | 30 dager | sett inn, oppdater | |
| `tellere_vis` (view) | ja | nei | |
| `hjem_liste` (`liste = handle`) | ja | ja | Delt med Handle og Hjem |
| `app_feil` | nei | sett inn | Gjennom `Felles.Core.Feilko` |
| `klokke`, `gjoreliste_varsler`, `paaminnelse_kobling`, `gjoreliste_ring_svar` | nei | nei | Bare Apple |
| RPC `gjoreliste_uke` | ja | nei | |
| RPC `handle_varer` | ja | nei | |
| Edge `gjoreliste-si` | | ja | Lager en runde og starter Claude |
| Edge `gjoreliste-utkast` | ja | nei | Leser bare |
| Storage `gjoreliste` | ja | last opp | Vedlegg. Fjernes et vedlegg, blir fila liggende så Angre virker |
| Realtime | ja | nei | `tasks`, `waiting`, `wins`, `meetings`, `chore_log`, `tellere` |

## 17. Regler for lagring, konflikt og dubletter

- Endringen vises med en gang, legges i køen på disken og sendes i rekkefølge. Køen har sin egen fil, `ko.json`.
- To endringer av samme rad slås sammen, aldri inn i en innsetting som kan være sendt.
- Bare felt som er endret, sendes. Har Claude endret andre felt imens, står de. Samme felt: den siste vinner.
- Nye rader får id på PC-en før de sendes. 409 betyr at raden alt finnes, og regnes som levert. Slik gir et nytt forsøk aldri dubletter.
- Id-ene er de samme som i Swift: `i<tid i base 36>`, `kjede-<runde>-<steg>`, `<mor>-s<n>`, `utsatt-<id>-<dag>`, `spill-<uuid>`, `s<18 tegn>`.
- Uten nett, 408, 429 og 5xx: køen venter. 401: venter til du er logget inn. Andre svar: endringen tas ut, og banneret sier fra.
- Ukjente felt fra serveren beholdes, også inne i forslag, hjelp, avtale og innstillinger. Felt som mangler eller har feil type, blir tomme.
- `updated_at` styrer hentingen: full henting første gang og hver sjette time, ellers bare rader med nytt stempel. Det er trygt fordi
  triggeren `tasks_touch` (BEFORE UPDATE, `touch_updated_at`) setter nytt stempel ved hver endring, også når serveren endrer selv.
- Skifter datoen mens appen står åpen, hentes alt. Er ikke planen for dagen klar, spørres det etter den hvert tredje minutt.
- En ny oppgave serveren avviser: banneret viser teksten, og den legges tilbake i kladden til «Ny oppgave».
- Kunne ikke innloggingen fornyes, er endringen aldri sendt (`SupabaseFeil.IkkeSendt`), og den ligger uansett hvilken kode som kom.
- Før appen avsluttes, fullføres kryss som står og viser haken, og det som er på vei, får opptil 30 sekunder. Resten ligger på disken.
- Et svar som var underveis da en endring kom fram, overskriver den aldri.
- Døgnet følger PC-ens tidssone, også ved sommertid.

## 18. Avvik fra Apple-appene, med vilje

| Avvik | Grunn |
|---|---|
| «Gjentas» lagres | Apple-koden sender aldri feltet `e` til databasen. Nettsiden gjør det, og Windows følger den |
| Ukjente felt i forslag, hjelp, avtale og innstillinger beholdes | Appen skal tåle å stå urørt mens de andre får nye felt |
| Ingen lokal reserveregning av dagsmålet | Se punkt 2 |
| Køen ligger i egen fil | En skadet hurtigbuffer kan da ikke ta med seg usendte endringer |
| Sanntid henter tabellen på nytt i stedet for å flette inn raden fra signalet | `Felles.Core.Sanntid` sier bare hvilken tabell. Hentingen er liten, siden bare endrede rader hentes |
| Det første kortet «Klar til å trykke» står øverst | Skissen Tor valgte 26.12.2026 |
| Dato og sitat er ikke med i «Fra e-post» på oppgaven | Skissen. De står når linja åpnes |
| Én konto om gangen | Se punkt 12 |
| Et svar i Venter viser ingen poeng i Gjort | Apple viser +10, men de er ikke med i toppen. Windows viser tallet toppen teller |
| En oppgave som er gjort samme dag som den står i loggen, vises én gang i Gjort | Apple viser den to ganger, men teller den én gang |
| Angre setter bare tilbake feltene handlingen endret | Apple skriver tilbake hele raden, og kan ta med seg det Claude endret imens |
| Fremgangen i pausespillene er bare på PC-en | Slik er det mellom Apple-enhetene også |
| Nye oppgaver merkes `origin: ios` | De andre appene og databasen kjenner `ios`, `web` og `paaminnelser` som egne oppgaver. Mac gjør det samme |

## 19. Hurtigtaster

| Mac | Windows | Gjør |
|---|---|---|
| ⌘N | Ctrl+N | Ny oppgave |
| ⇧⌘S | Ctrl+Shift+S | Sorter nye oppgaver |
| ⌘Z | Ctrl+Z | Angre (i tekstfelt: angre skriving) |
| ⌘↩ | Ctrl+Enter | Gjort |
| ⌘T | Ctrl+T | Ikke nå |
| ⌥⌘↑ / ⌥⌘↓ | Ctrl+Alt+Pil opp / ned | Hev / Demp |
| ⌘⌫ | Delete | Stryk (ikke i tekstfelt) |
| ⌘R | F5 eller Ctrl+R | Oppdater |
| ⌘F | Ctrl+F | Søk |
| ⌘1–⌘7 | Ctrl+1–Ctrl+7 | Listene i tittelmenyen |
| ⌘, | Ctrl+komma | Innstillinger |
| Esc | Esc | Fjern valget |

## 20. Skjermene

| Skjerm | Viser |
|---|---|
| Hovedvinduet | Tittelmenyen (`Sidetall`, `VenterTall`, `SideProsjekter`), toppen og lista. Feilbanner, angre-boble, spørsmål med tommel, feiring, talefelt, søk. Uten innlogging: innloggingen midt i vinduet, og siden en fast linje i toppen |
| Toppen | `Topp()` som poengtavle eller strekning, grønt kort når målet er nådd, Hjemme-ringen, «+N andre», ajour-dato med pil, «Siden sist» med grønne rader |
| I dag | Dagens hjemmeting, handleraden, innboksene, gjøremålene med kort innimellom, «Vis 5 til», senere i dag, knappene for husarbeid |
| Kortet Klar til å trykke | Kontekst, tittel, forslag eller steg, «Si noe», menyen med Del opp, noen uker og Stryk |
| Oppgaven | Tittel, notat, kilder, knappene, Si noe, utkast, Claude kan hjelpe, lenker, vedlegg, prioritet, poengdeler, gjentas, klokkeslett, prosjekt, uka |
| Claude foreslår | `Si(id)`: jobber, feil eller valg som slås av og på, sveip bort, Fortell mer, Ferdig |
| Gjøremål, Husarbeid, Senere i dag, prosjekt | Samme rad som i I dag |
| Lagt bort | `LagtBort()` med `LagtBortTekst` |
| Gjort | `Gjort(dager)`: overskrift per dag, rader med Angre, fotnote, «Vis eldre» |
| Venter | `VenterListe()` med purretekst, Vis mer og menyen |
| Handlelista | Felt med forslag, varene, Pleier å kjøpe, Handlet, angre, feil og «uten nett» |
| Ny oppgave | Felt med kladd, Legg til, Neste, Gjort med en gang |
| Sorteringsrunden | Ett kort om gangen: stryk, ikke nå, behold, tilbake |
| Plakaten | Tittelen, Ring meg-oppgavene, Ta ned |
| Innstillinger | Visning, hvor mye teller, plakat, spill med måling, kalendere, det Claude har lært, historikk, konto, stemme, om (med kilden til ordlistene), oppdatering |
| Pausespill | Menyen og de fem spillene i punkt 14 |
