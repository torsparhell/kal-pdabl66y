# Almanakk for Windows: paritet med Mac

Fasit for hva Windows-appen skal kunne. Mac-utgaven er målet; iPhone er tatt med der Mac mangler noe.
Etter lansering er appen frosset, så alt her skal være på plass før første utgave.

**Status**

| Ord | Betyr |
|---|---|
| bygget | Ferdig i appen. Siste kolonne sier hvor regelen ligger i `Almanakk.Core`. |
| bygget annerledes | Ferdig, men løst på en annen måte enn på Mac. Grunnen står i raden. |
| nei | Finnes ikke i Windows-utgaven. Grunnen står i raden. |

Bygget betyr at det er laget. Sidene er sett i prøvemodus med oppdiktede data. Hva som ikke er prøvd på ekte, står i 17.

**Kildene** er forkortet. Tallet er linja det begynner på.
`Main` = `almanakk-mac/AlmanakkMac/MainView.swift`, `App` = `AlmanakkMacApp`, `Liste` = `MacListeVisning`, `Forslag` = `MacMoteforslag`,
`Innst` = `MacSettingsView`, `Meny` = `MenuBarView`, `Utskrift` og `Bro` = `WidgetBridge` i samme mappe.
`Detalj`, `Skjema`, `UI`, `Måned`, `Timer`, `Vedl` = `MacEventDetail`, `MacEventEditor`, `MacKalenderUI`, `MacMonthView`, `MacTimeGrid`,
`MacVedlegg` i `felles/KalenderSkjermerMac/`. `Store`, `API`, `Modell` = `CalendarStore`, `GoogleCalendarAPI`, `CalendarModels` i
`felles/Kalender/`. Andre filnavn uten mappe ligger også i `felles/Kalender/`. `ios/` = `almanakk-ios/Almanakk/`.

**Slik kobles den til:** lag `Motor(ISupabase, mappe, posisjon, logg)` på skjermtråden, og bruk den derfra. `logg` går til `Feilko.Send`
(«almanakk» og «windows» er alt tillatt i `app_feil`). Kall `OppdaterAsync()` ved oppstart, `VisAsync()` når måneden som vises endres,
`ForgrunnAsync()` når vinduet får fokus, `LoepAsync(iFront, stopp)` så lenge appen er åpen, og `Dispose()` når den lukkes.
Skjermen leser på nytt ved `Endret` fra delen den viser. Lageret viser det som ligger på disken straks, også uten nett.

Tidssonen er PC-ens. Alle datoregler går i kalenderdager, så sommertid og netter over midnatt er riktige.

---

## 1. Hovedvinduet

| Funksjon | Kilde | Status | I motoren |
|---|---|---|---|
| Sidemeny, kalender, panel til høyre som kan skjules (⌥⌘I) | Main 110, 127, App 212 | bygget annerledes | Ingen sidemeny: tittelen er menyen. Hendelsen fyller vinduet, så det er ikke noe panel å skjule |
| Forrige, I dag, neste | Main 138, UI 70, 78 | bygget | `Navigasjon.Bla`, `IDag` |
| Bytte Dag, Uke, Måned, Liste. Sist valgte huskes | Main 148, UI 7 | bygget | `Navigasjon.Visning` |
| Tittel for perioden | UI 33 | bygget | `Navigasjon.Tittel` |
| «1 vakt endret i TPO»: åpner den første | Main 155 | bygget | `Lager.EndredeVakterTekst`, `EndredeVakter` |
| Hurtigknapper for kalendersett. Trykk på den aktive gjør ingenting | Main 170, HurtigSett 7 | bygget | `Innstillinger.VelgSett`, settenes `Ikon` |
| Vis eller skjul bursdager | Main 173 | bygget | `SkjulBursdager` |
| Meny med «Alle kalendere» og settene | Main 179 | bygget | `VelgSett`, `AktivtNavn` |
| + åpner hurtigfeltet | Main 191 | bygget | «Ny hendelse» |
| Feilbanner med tjeneste og kode, «Prøv igjen», lukk | Feilbanner 7, Store 1445, 1461 | bygget | `Lager.Meldinger.Feil`, `ProvIgjenAsync()` |
| Angreboble for slettet, flyttet og skjult | Skjul 106 | bygget | `Lager.Meldinger.Boble` |
| Hentes på nytt ved fokus og jevnlig | Main 84, Store 1122 | bygget | `ForgrunnAsync`, `LoepAsync` (5 min i front, 30 ellers) |
| Endringer som venter på nett, sendes av seg selv | Store 536, 677 | bygget annerledes | `VenterPaaSending`; `Motor` følger nettet. Endringer med ulikt valg om å sende slås aldri sammen, men går hver for seg i rekkefølge. En konto uten innlogging stopper ikke de andre. Linja under søket sier hvor mange som venter |
| Endringer Google avviste | Store 578 | bygget annerledes | `Lager.Avviste`, `ProvIgjenAsync`, `ForkastAvviste`. Alle ligger på disken og kan prøves igjen, også etter omstart. Mac husker bare den siste |
| Kalendere som ikke lot seg hente | (ny, Mac svelger feilen) | bygget | `Lager.IkkeHentet` |
| Velkomst uten innlogging | Main 223 | bygget | `Motor.ErInnlogget`, `LoggInnAsync`. Teksten sier Gjøreliste-kontoen, ikke Google |
| Innloggingen går ut av seg selv | (ny) | bygget | `InnloggingEndretAsync`. Køen og kalenderen blir liggende, knyttet til kontoen, og sendes bare etter innlogging med samme konto |
| «Logg ut» | Innst 12 | bygget | Sier først hva som ikke er sendt. Tømmer PC-en bare når Tor bekrefter |

**Hurtigtaster** (App 145–220, bygget. Ctrl+Alt+I er utelatt, det finnes ikke noe panel): Ctrl+N ny, Ctrl+Skift+N skjema, Ctrl+Alt+N spørreundersøkelse, Ctrl+P skriv ut, Ctrl+F søk, Ctrl+E rediger,
Ctrl+D dupliser, Delete slett, Ctrl+1–4 visning, Ctrl+T i dag, Ctrl+venstre og høyre bla, Ctrl+R eller F5 oppdater, Ctrl+M stemme, Ctrl+S lagre, Ctrl+Z angre, Esc tilbake. Piltastene velger dag, Enter åpner den.

## 2. Sidemenyen (menyen bak tittelen på Windows)

| Funksjon | Kilde | Status | I motoren |
|---|---|---|---|
| Liten månedskalender | Main 273 | bygget | `Navigasjon.Dato`, `VelgDag` |
| Kalendersett med hake | Main 281, 321 | bygget | `Innstillinger.Sett`, `AktivtSett` |
| Spørreundersøkelser: åpne, og endret siste to uker | Forslag 13 | bygget | `Forslag.IMenyen`, `StatusTekst` |
| Kalendere per konto med farge og av/på. Er et sett aktivt, endres settet | Main 289, 341, 351 | bygget | `SynligeKalendere`, `Innstillinger.Veksle` |
| En kalender som ligger på to kontoer, vises én gang | Store 885 | bygget | `SynligeKalendere` |
| «Gi tilgang til kalenderen» | Main 291 | bygget | `Lager.TrengerInnlogging`, `Tilgang.Tekst`. Rettes i Brev på iPhone, se 14 |
| Fast linje «Logg inn» når innloggingen mangler | Main 302 | bygget | `Lager.ManglerServerinnlogging` |

## 3. Måned

| Funksjon | Kilde | Status | I motoren |
|---|---|---|---|
| Ruller uke for uke, 260 uker, seks synlige, ukenummer | Måned 100, 223 | bygget | `Ukerad.ToppFor`, `SynligMaaned` |
| Bånd for heldags, flerdags og nattevakter, uten overlapp | Måned 14, 38 | bygget | `Ukerad.Lag(...).Baand` (`X0`, `X1`, `Linje`) |
| Nattevakt midtstilt over midnatt | Nattbaand 13, 33 | bygget | samme |
| Vaktslutt på mandag: skjult, avkortet eller hele teksten, med stil | Nattbaand 85, 99 | bygget | `Vaktslutt`, `VaktsluttStil`, `Baand.Slutten` |
| Kort slutt på dobbelttur | Nattbaand 49 | bygget | `KortDobbelttur` |
| «N til» når det ikke er plass | Måned 295 | bygget | `Dagrute.TilTekst` |
| Vær på dagen | Måned 261 | bygget | `Vaer.Paa(dag)` |
| Klikk velger dag eller hendelse, dobbeltklikk redigerer eller lager ny | Måned 308, 351, 392 | bygget annerledes | `Navigasjon.Velg`, `VelgDag`. Ett klikk åpner hendelsen. Dobbeltklikk i tomt felt lager ny. Dagtallet åpner dagen |
| Dra en hendelse til en annen dag | Måned 316, UI 139 | bygget | `Lager.Flytt`. Gir `Flytting` når deltakere må avklares |
| Rød trekant på vakt endret i TPO | Måned 333 | bygget annerledes | `JobbNotat.HarForslag`. Oransje, siden rødt ikke brukes om noe Tor skal gjøre |

## 4. Dag og uke

| Funksjon | Kilde | Status | I motoren |
|---|---|---|---|
| Timerutenett (52 per time), starter på kl. 07, strek for nå | Timer 5, 75, 285 | bygget | |
| Overlappende hendelser side om side | Timer 213 | bygget | `Timevisning.Lag(...).Blokker` (`Kolonne`, `Kolonner`) |
| Over midnatt deles, med pil på dag to | Timer 234 | bygget | `Timeblokk.Fortsetter` |
| Heldags og flerdags øverst | Timer 86, 264 | bygget | `Timevisning.Baand`, `Baandlinjer` |
| Klikk i tomt felt: ny hendelse på halvtimen | Timer 147 | bygget | `Timeblokk.KlikketTid` |
| Dra til ny tid, hvert kvarter | Timer 177 | bygget | `Timeblokk.SluppetTid`, `Lager.Flytt` |
| Vær ved dagen | Timer 119 | bygget | `Vaer.Paa` |
| Klikk på dagnavnet i uka åpner dagen | Timer 103 | bygget | `Navigasjon` |

## 5. Liste

| Funksjon | Kilde | Status | I motoren |
|---|---|---|---|
| Dager med hendelser, ett år tilbake og to fram, «Ingen hendelser i februar» | Liste 6, Listelogikk 8, 28 | bygget | `Listelogikk.Dager`, `Rader` |
| «16:00–00:30», «til 00:30», «hele dagen» for dagen raden gjelder | Listelogikk 63 | bygget | `Listelogikk.Tidstekst` |
| Rull til dagen, forslag fra Gjøreliste holdes synlig | Liste 68, Listelogikk 42 | bygget | `Navigasjon.Hopp`, `ForbiForslaget` |

## 6. Hendelsen

Rekkefølgen er Mac-ens (Detalj 26). For andres jobbkalender vises ingen handlinger.

| Funksjon | Kilde | Status | I motoren |
|---|---|---|---|
| Tittel, tid, «Over midnatt» | Detalj 26, 51 | bygget | `Hendelse.NaarTekst` |
| Gjentakelse som tekst | Detalj 46 | bygget | `Lager.GjentakelseAsync`, `Regel.Beskrivelse` |
| Svar Ja, Kanskje, Nei på invitasjon | Svar 28, 88 | bygget | `KanSvare`, `SvarAsync`. Ingen får e-post fra Google |
| «Bli med i møtet» | Detalj 65, Modell 86 | bygget | `Hendelse.BliMed`, `Videolenke` |
| Ny info fra e-post: velg linjer, «Oppdater», «Ikke nå», «Sett» med angre, «Åpne e-posten» | Endringsforslag 330–507 | bygget annerledes | `Endringer` (`For`, `OppdaterAsync`, `AvvisAsync`, `AngreAsync`). «Ikke nå» og «Sett» er slått sammen til «Sett», med angre |
| Sted, med kart | Detalj 79 | bygget | `Reisetid.Kartlenke` (Google Maps i nettleseren) |
| Reisetid og «Varsle» når Tor må dra | Reisetid 10, 67, 80 | nei | `Reisetid`, `VeksleReisevarsel`. Se 15. «Kart» åpner ruta |
| Varsel, kalender med «(bare lesing)» | Detalj 88, 96 | bygget | `Hendelse.Varsel`, `Kalender.KanSkrive` |
| «N deltakere» med arrangør og svar | Detalj 102, 263 | bygget | `Hendelse.Deltakere`, `Deltaker.Status` |
| Vedlegg: åpne, kopier lenke, fjern | Vedl 5 | bygget | `Lager.SettVedlegg` |
| Møtenotater, lenke fra Disk, fil fra PC-en | Vedl 40, GoogleDrive 39, 84, 101 | bygget | `Vedlegg` (`MotenotaterAsync`, `FilAsync`), `GoogleDisk.FraLenke`. Se 14 |
| Opprinnelig e-post, «Vis hele e-posten», «Åpne i Brev» | OpprinneligEpost 38, 66, 354 | bygget | `Epost.HentAsync`, `For`, `Brevlenke` |
| Endret i TPO: Før, Nå, «Godta», «Avvis», angre | JobbNotat 258, 379, 397 | bygget | `JobbNotat.Forslag`, `GodtaTpo`, `AvvisTpo`. Gjøremålet lages først når det ikke kan angres lenger |
| Notat. Fra Jobb vises ryddig. Skjult når det er en kopi av e-posten | Detalj 155, 212, JobbNotat 172 | bygget | `Notattekst`, `JobbNotat.Rader`, `Epostoppslag.NotatErEpost` |
| Rediger, Dupliser, Del, Slett | Detalj 173–182 | bygget | se 7, 8 og 9 |
| Slett eller skjul: knappen sier hele handlingen | SlettValg 8 | bygget | `SlettValg.TrengerValg`, `Valg`, `Lager.Utfoer` |
| Forrige og neste samme dag, «Ny hendelse» | Detalj 192, 223 | bygget | `Lager.Naboer` |
| Dagen når ingen hendelse er valgt | Detalj 285 | bygget annerledes | `Lager.VisteHendelser(dag)`, `Vaer.Paa`. Dagen ligger i dagsvisningen |
| Høyreklikk: Rediger, Dupliser, Flytt til dagen etter, Kopier, Slett | Måned 400 | bygget | `Hendelsesmeny.Valg`, `Kopitekst`, `FlyttTilDagenEtter` |

## 7. Skjemaet

Alt ligger i `Skjema` (`Motor.NyttSkjema`).

| Funksjon | Kilde | Status | I motoren |
|---|---|---|---|
| Tittelen fyller ut tid, sted og kalender for nye hendelser | Skjema 43, Hurtigtolk 209 | bygget | `SettTittel`, `Tolket` |
| Tre hurtigkalendere og «Andre» | Skjema 203, 521, Store 812 | bygget | `Hurtigkalendere`, `AndreKalendere` |
| Hele dagen, start, slutt og varighet. Slutt følger starten | Skjema 69–82, Modell 595 | bygget | `SettHeleDagen`, `SettStart`, `SettSlutt`, `Varighet` |
| Gjentakelse med intervall, dager og slutt | Skjema 335, Gjentakelse 5 | bygget | `SettGjentas`, `EndreRegel` |
| Varsel, notat, vedlegg | Skjema 96–118 | bygget | `SettVarsel`, `SettNotat`, `SettVedlegg` |
| Deltakere med forslag, hele adresser kreves | Skjema 238, CalendarStore+Folk 18 | bygget | `Personforslag`, `LeggTilDeltaker`, `Deltakerfeil` |
| Møterom: ledig eller opptatt, «Book», «Fjern» | Moterom 64–179 | bygget | `VisRom`, `Rom`, `VeksleRom` |
| «Endre bare denne», «denne og alle senere», «hele serien» | Skjema 142 | bygget | `Lagre()` gir `VelgOmfang` |
| «Lagre og send» eller «Lagre uten å sende» | Skjema 149 | bygget | `Lagre()` gir `VelgSending`. Uten svar er ingenting lagret |
| Kladd i ett døgn. «Avbryt» lagrer aldri kladd | Hendelseskladd 63 | bygget | `LagreKladd` ved lukking, `Avbryt` |

## 8. Hurtigfelt, dupliser og søk

| Funksjon | Kilde | Status | I motoren |
|---|---|---|---|
| Hurtigfelt med forhåndsvisning, valg av kalender og «Flere valg» | Skjema 390, 447 | bygget | `Motor.NyttHurtigfelt()` |
| Advarsel ved feil ukedag | Skjema 483, Datosjekk 39 | bygget | `Hurtigfelt.Advarsel` |
| Dupliser til flere dager. Deltakere er av som standard | Dupliser 6, 231 | bygget | `Dupliser` |
| Søk: treff på PC-en straks, så hele kalenderen. Kommende og «Tidligere» | Detalj 378, Store 921 | bygget | `Sok` (`Kommende`, `Tidligere`, `Feil`, `Mangler`) |

## 9. Finn et tidspunkt

Kalles aldri «møteinnkalling». Alt ligger i `Forslag` og `NyttForslag`.

| Funksjon | Kilde | Status | I motoren |
|---|---|---|---|
| Tre steg: Hva, Når, Hvem | Forslag 325, 420, 477, 719 | bygget | `KanGaaTil(steg)`, `Oppsummering` |
| Klikk i uka, helg, klokkeslett, «Finn ledige tider» | Forslag 535, 584, ios/Services/Moteforslag 459 | bygget | `Klikk`, `FinnLedige` |
| «Hold av tidene», svarfrist, kalender | Forslag 770–797 | bygget | `HoldAv`, `FristOk` |
| «Forslaget er klart!» med lenke, «Kopier», «Lag e-post» | Forslag 908 | bygget | `Lenke`, `Epostutkast`. Tor sender selv |
| Tabell med svar, beste tid, kommentarer, «Har ikke svart» | Forslag 64–145 | bygget | `SvarPaa`, `Tellingstekst`, `Beste`, `HarIkkeSvart` |
| «Ny på lenken»: «Legg til», «Avvis» | Forslag 197 | bygget | `NyePaaLenken`, `GodkjennAsync` |
| Velg tid: lag møtet, med eller uten invitasjon | Forslag 180, ios/Services/Moteforslag 324 | bygget | `Valg`, `AvgjorAsync` |
| Avlys, slett, oppdater, «Vis i kalenderen» | Forslag 151–190, 275 | bygget | `AvlysAsync`, `SlettAsync`, `HentVedVisningAsync` |

## 10. Innstillinger

| Funksjon | Kilde | Status | I motoren |
|---|---|---|---|
| Kontoer: hva hver konto har tilgang til | Innst 18 | bygget | `Lager.Kontoer`, `Tilgang` |
| Legg til eller fjern Google-konto | Innst 50, 66 | nei | Kontoene kommer fra serveren. Gjøres i Brev på iPhone |
| Standardkalender | Innst 86 | bygget | `Standardkalender` |
| Kalendersett: navn, kalendere, ikon på hurtigknapp, slett | Innst 94–134 | bygget | `Innstillinger.Endre` |
| Utseende: som systemet, lyst, mørkt | Innst 155 | nei | `Utseende`. Windows-appene er alltid mørke, som Brev for Windows |
| Bursdager, vaktslutt, skjulte hendelser «Vis igjen» | Innst 160–169 | bygget | `VisAlleSkjulte` |
| Varsler på eller av, og hvor lenge før | Innst 173 | bygget | `Varsler`, `VarselMinutter` |
| Vær: på eller av, søk etter sted, nåværende posisjon | Innst 200–225 | bygget | `Vaertjeneste.SokAsync` |
| Synk: konto, «Synk nå», sist synket, logg ut | Innst 12 | bygget | `Oppsett.SynkAsync`, `SistSynket`, `Feil`, `LoggUtAsync` |
| Autooppdatering | (Brev Windows) | bygget | ligger i `windows-felles` |

## 11. Varsler, filer, lenker, utskrift og systemkurv

| Funksjon | Kilde | Status | I motoren |
|---|---|---|---|
| Når varslene skal vises, høyst 50 på sju dager | ios/Services/Notifications 50 | bygget | `Lager.Varsler`, `VarslerEndret` |
| «Om 10 min» og «Vis veien» på varselet | ios/Services/Notifications 21 | bygget | `Varsel.Utsatt`, `Sted`. Også 30 minutter og 1 time. Windows utsetter selv |
| Vise varselet, også når appen er lukket | ios/Services/Notifications 90 | bygget | Planlagte Windows-varsler. Må prøves på ekte PC. Ligger i `Varsling.cs` |
| Åpne .ics fra filutforskeren eller sluppet i vinduet | App 60, ios/Services/Kalenderfil 11 | bygget | `Kalenderfil.Les` til skjemaet |
| Del som .ics, uten deltakere | KalenderfilDeling 9 | bygget | `Kalenderfil.Lag`, `Filnavn` |
| `almanakk://` ny, i dag, hendelse og forslag | almanakk-ios/Shared/Kalenderlenke 13 | bygget | `Kalenderlenke.Les`, `GaaTilAsync`. Skallet registrerer lenken |
| Forslag fra Gjøreliste vist stiplet i kalenderen | Gjoremalsforslag 12 | bygget | `VisForslag`, `VisteHendelser` |
| Skriv ut dag, uke eller måned på én side, svart på hvitt | Utskrift 11 | bygget | `Core.Utskrift.Lag` |
| Menylinja: hurtigfelt og sju dager | Meny 4 | bygget | Et panel fra systemkurven med `NesteDager()` og `NyttHurtigfelt()`. Kvittering med dag, tid og «Angre» |
| Merker digitale møter med «(digitalt)» | Digitalt 63 | bygget | skjer ved henting, aldri beskjed til deltakerne |

## 12. Gjelder ikke Windows

| Funksjon | Kilde | Grunn |
|---|---|---|
| Widgeter | Bro 7, ios/Services/Widgetskriver | Windows har ingen widgeter en slik app kan bruke uten egen pakketype. Systemkurven dekker behovet |
| Apple Watch og valg av klokkeslett der | ios/Models/SettingsStore 28 | Ingen klokke |
| Skrive vaktdetaljer fra Jobb inn i kalenderen | ios/Services/JobbSynk 27 | Jobb deler dem bare mellom appene på iPhone. Resultatet leses fra kalenderen og vises likt |
| «Se i Jobb» | felles/KalenderSkjermer/EventDetailView 397 | Jobb finnes ikke på Windows |
| «Husk alarm» som åpner Klokke | Digitalt 136 | Bare iPhone, også borte på Mac |
| Antall uker på skjermen, knapper i søylen, «I dag»-knapp | ios/Views/SettingsView 81, 87 | Bare iPhone |
| Dagen som tidslinje under måneden | felles/KalenderSkjermer/DagTidslinje | Dagsvisningen gjør det samme, som på Mac |
| Delt nøkkelring med Google-innlogging | ios/Services/Keychain | Kontoene kommer fra serveren |
| EventKit | – | Brukes ikke på Mac heller |

## 13. Stemmestyring

Motoren lager kommandoene med `Tale.Lag(motor, skjerm)`. Skjermen gir `ITaleskjerm`. Er tiden klar, legges hendelsen inn med en gang,
med «Hørte «…» · Angre». **Er den ikke klar, lagres ingenting, og hurtigfeltet åpnes ferdig utfylt.** Det gjelder når tiden mangler, kan være
både morgen og kveld («klokka sju»), er passert, eller når et tidsord blir til overs i tittelen. Tale sender aldri noe til deltakere.

**Klokkeslett i tale** (`Muntlig`): «i kveld», «ettermiddag» og «kveld» gir ettermiddag også for sifre. «Morgenen», «formiddag» og «natt» gjør
det ikke, og «i morgen» er en dag. Hele timer fra 1 til 6 uten tidsord er ettermiddag. «Fra to til fire», «ti over to», «fem på halv tre»,
«fjorten tretti», «i to timer», «en halvtime» og «den femtende januar» forstås. I hurtigfeltet tolkes sifre uten tidsord som på Mac, altså er
«kl 2» klokka 02:00. Med tidsord («kl 8 i kveld») gir Windows 20:00. Mac gir 08:00.

**Kommandoer blir aldri nye hendelser.** Det som begynner med flytt, slett, avlys, endre, hva, vis, når, finn eller inviter, åpner det det gjelder
når det finnes nøyaktig én slik hendelse, og Tor gjør resten med knappene. Ellers sier appen at ingenting er endret.

| Si | Hva skjer |
|---|---|
| «Vis dag», «uke», «måned», «liste» | bytter visning |
| «I dag», «neste», «forrige», «gå til fredag» | blar |
| «Bytt til jobb», «alle kalendere» | bytter kalendersett |
| «Ny hendelse kino i kveld», «Styremøte fredag klokka 18», «Lunsj med Per i morgen halv ett» | legger inn hendelsen, med Angre |
| «Vis fredag», «hva har jeg i morgen» | viser dagen |
| «Når er tannlegen», «finn styremøtet» | åpner hendelsen, eller søker |
| «Flytt møtet til fredag», «avlys kinoen», «endre styremøtet» | åpner hendelsen. Ingenting er endret |
| «Inviter Kari til møtet i morgen», «legg til Kari på møtet» | åpner hendelsen. Ingenting er sendt |
| «Rediger», «dupliser», «slett», «flytt til dagen etter» | gjelder hendelsen som er valgt |
| «Svar ja», «svar kanskje», «svar nei» | svarer på invitasjonen |
| «Bli med», «vis veien» | åpner møtet eller kartet |
| «Søk etter tannlege», «finn et tidspunkt» | søk, ny spørreundersøkelse |
| «Lagre», «avbryt», «angre», «oppdater», «skriv ut», «innstillinger» | som knappene |

## 14. Google-innlogging på Windows

**Valgt vei: kontoene og korte nøkler kommer fra serveren** etter én innlogging med Gjøreliste-kontoen (`ServerNokler`).

1. RPC `brev_kontoer_synk` gir kontoene. Bare Gmail-kontoene brukes. Svaret har også IMAP-passordene til andre kontoer; Almanakk leser dem aldri.
2. Edge-funksjonen `brev-google-tilgang` gir en nøkkel som varer i en time. Den ligger bare i minnet, fornyes 90 sekunder før den går ut, og hentes én gang om gangen per konto.
3. Den langvarige nøkkelen forlater aldri serveren. Er den ugyldig, sier appen at kontoen må logges inn på nytt i Brev på iPhone.

Leverandøren kan byttes ut (`INokkelleverandor`) uten at resten endres.

**Forutsetning:** kontoen må ligge i Brev på iPhone med Ekte push på. En konto som bare finnes i Almanakk, blir ikke med.

### Tilganger (scopes)

Brev: `brev-ios/Brev/Services/FellesOppsett.swift` 13. Almanakk: `ios/Services/FellesOppsett.swift` 15.

| Funksjon | Trenger | Ber Brev om det? | Uten tilgang |
|---|---|---|---|
| Kalender, søk, deltakere, svar, møterom | `calendar` | ja | «Kontoen har ikke gitt tilgang til Google Kalender.» |
| Opprinnelig e-post | `gmail.readonly` | ja, `mail.google.com` dekker det | står ved e-posten |
| Møtenotater, opplasting og deling | `drive.file` | **nei**, bare `drive.readonly` | står ved knappen, resten virker |
| Lenke fra Google Disk | ingen | – | virker alltid |

Appene bruker samme Google-klient og `include_granted_scopes`, så en nøkkel laget etter at Almanakk fikk samtykke, *kan* ha `drive.file`.
Det er ikke prøvd med ekte konto. Mangler det, må `drive.file` legges til i Brev og kontoene logges inn på nytt på iPhone. Det er Tors valg.

### Andre veier

| Vei | Krever | Vurdering |
|---|---|---|
| **Serveren (valgt)** | Bare Gjøreliste-kontoen | Én innlogging, alle kontoene, ingen Google-hemmelighet på PC-en |
| Egen innlogging i nettleseren (PKCE mot 127.0.0.1) | Ny skrivebordsklient hos Google med «client secret», og innlogging per konto | Gir alle tilganger, også `drive.file`. Mer å holde ved like i en frosset app |
| iPhone-klienten på Windows | – | Går ikke: den sender svaret til en iOS-adresse |

## 15. Det som ikke blir helt likt

| Hva | Hvorfor |
|---|---|
| Reisetid regnes ikke ut | Apple Kart finnes ikke på Windows. «Vis veien» åpner ruta i nettleseren. Appen viser derfor ingen reisetid og gir ikke noe varsel om å dra |
| Møtenotater og opplasting kan mangle tilgang | Se 14 |
| Legge til Google-konto | Skjer i Brev på iPhone |
| Stedsøk for vær bruker Kartverket | Apples søk finnes ikke. Finner bare steder i Norge |
| Lyst utseende | Windows-appene er alltid mørke, som Brev |
| Klokkeslett skrives 10:00 | Som på Mac. Skissen viste 10.00 |
| Værikonene | Skriften i Windows 10 har bare få: stjerne er snø, dråpe er regn. Ordet står når musa holdes over |
| Widget | Erstattes av panelet fra systemkurven |

### Bevisste små forskjeller fra Swift-koden

- Svar på invitasjon henter deltakerlista på nytt først, så andres ferske svar ikke skrives over.
- En invitasjon kan ikke flyttes til en kalender på en annen konto, og en .ics som er en møteinvitasjon, avvises. Ellers ble det en kopi.
- Ugyldig adresse i en spørreundersøkelse stopper «Lag forslag» i stedet for å bli glemt.
- Finnes ikke kalenderen til en undersøkelse på PC-en, gis feil i stedet for at møtet havner i standardkalenderen.
- Møtets id huskes på disken før det lages, så et nytt forsøk etter omstart ikke gir to møter.
- Felt i `almanakk_oppsett` som denne utgaven ikke kjenner, og kalendere fra kontoer den ikke har, beholdes.
- Avvist nøkkel (401) fornyes én gang. Mangler tilgangen, blir endringen liggende i køen.
- Er mappa «Almanakk-vedlegg» slettet i Disk, lages den på nytt.
- «Denne og alle senere» tilbys ikke når Tor er gjest. Det ville delt en annens møte.
- Videomøte, farge og synlighet følger med når en hendelse flyttes til en annen konto. Har den gjester, sier appen fra først.
- En .ics med flere hendelser eller gjentakelse sier fra om hva som ikke er med.
- «Angre» på en ny hendelse fjerner akkurat den, etter id. Boblen står så lenge mikrofonen er i bruk.
- «Annethvert år», «1 gang» og «1 t 15 min» der Mac skriver «Annenhver år», «1 ganger» og «1,5 t».

## 16. Kall til tjenester

### Google

| Kall | Skriver | Brukes til |
|---|---|---|
| `calendarList` | nei | kalenderne |
| `events` (list, get, instances, `q`) | nei | hendelser, søk, serier |
| `events` insert, patch, delete, move | **ja** | alle endringer. `sendUpdates` er alltid med, og er `none` uten Tors valg. Hver endring i køen har sitt eget valg. Svar på invitasjon henter møtet først og endrer bare Tors svar |
| `freeBusy` | nei | møterom |
| Drive `files`, `upload`, `permissions` | **ja** | møtenotater, vedlegg, deling (`sendNotificationEmail=false`) |
| Gmail `messages` list og get | nei | opprinnelig e-post |

### Supabase

| Kall | Skriver | Brukes til |
|---|---|---|
| rpc `brev_kontoer_synk` | nei | kontoene |
| Edge `brev-google-tilgang` | nei | nøkkel i en time |
| `almanakk_oppsett` GET, POST | **ja** | kalendersett og innstillinger |
| rpc `almanakk_tpo_avvist` | **ja, kan ikke angres** | lager eller utvider et gjøremål og sender et varsel når Tor avviser en vakt. Kalles først når angreboblen er borte. Ligger på disken til den er sendt |
| rpc `kalender_logg_synk`, `kalender_logg_egen` | **ja** | kalenderloggen |
| `kalender_endringsforslag` GET, PATCH | **ja** (status) | ny info fra e-post. Forslagene lages av Brev |
| `mote_forslag`, `mote_forslag_tider`, `mote_forslag_svar` | **ja** | spørreundersøkelser |
| `app_feil` | **ja** | feillogg, via `Feilko` |

Nettsiden for svar (`almanakk/forslag/`) bruker `mf_hent` og `mf_svar`. Windows kaller ikke dem.

### Uten nøkkel

Yr (`api.met.no`) for vær, og Kartverket (`ws.geonorge.no`) for stedsøk og stedsnavn.

## 17. Ikke prøvd på ekte

- **Google og Supabase.** Alt er prøvd med falske klienter. Første innlogging viser om alt henger sammen, også om `drive.file` er med.
- **Varsler på skjermen.** Windows tar imot, husker og sletter planlagte varsler for en app uten pakke, også fra en ny prosess.
  At de vises, og at knappene virker, må sees på PC-en.
- **Utskriftsvinduet** i Windows. Arket er sett i forhåndsvisningen.
- **Tale gjennom mikrofonen.** Tolken er prøvd med tekst.
- **Avlogging i Windows** mens noe er skrevet. Koden er lest, ikke prøvd.
- **Dra og slipp med musa**, og andre skaleringer enn 150 %.
- **`almanakk://` og .ics** åpnet utenfra. Lenken registreres først når appen er installert.
