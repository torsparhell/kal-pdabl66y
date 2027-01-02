# Paritet: Budsjett for Windows mot Mac og iPhone

Laget 26.12.2026 ut fra `budsjett-mac/`, `budsjett-ios/Budsjett/` og `budsjett-ios/supabase/index.ts`. Windows-appen fryses
etter lansering, så lista er fasiten for hva den skal kunne. Linjenumre gjelder denne datoen.

**Status** (skjermene er bygget 26.12.2026)
- **Bygget**: regnes ut og testes i `Budsjett.Core`, og vises i `Budsjett.App`.
- **Bygget (skjerm)**: ren visning eller Windows-funksjon i `Budsjett.App`.
- **Gjelder ikke**: finnes ikke på Windows, med grunn.

Kildefilene forkortes: `Mac…` og `BudsjettMacApp` ligger i `budsjett-mac/BudsjettMac/`, resten i `budsjett-ios/Budsjett/`.

## 1. Hovedvindu, sidemeny og innlogging

| Funksjon | Kilde | Status | Klasse på Windows |
|---|---|---|---|
| Logge inn med e-post og passord, siste e-post huskes | BudsjettMacApp 289-337 | Bygget | `Lager.LoggInnAsync`, `Innstillinger.Epost` |
| Budsjett, Til gjennomgang (med tall), Alle transaksjoner, Plan | BudsjettMacApp 129-150 | Bygget | `Sidemeny` |
| Nettoformue over kontoene, «Uten N skjulte kontoer» | BudsjettMacApp 238-258 | Bygget | `Sidemeny.Nettoformue`, `SkjulteTekst` |
| Kontoer i gruppene I budsjettet, Kredittkort, Utenfor budsjettet, med sum | BudsjettMacApp 151-153, 262-285 | Bygget | `Sidemeny.Seksjoner` |
| Varsel når banktilgangen går ut innen sju dager, med «Forny» | BudsjettMacApp 243-258, Models 108-147 | Bygget | `Sidemeny.Bankvarsler`, `Kobling` |
| «Uten nett – tall fra …» og «Uten nett – endringer venter» | BudsjettMacApp 160-164 | Bygget | `Lager.FrakobletTekst` |
| Pengealder nederst | BudsjettMacApp 165-167 | Bygget | `Sidemeny.Pengealder` |
| Høyreklikk: Koble til bank, Legg til konto for hånd | BudsjettMacApp 172-175 | Bygget (skjerm) | åpner `KobleBank`, `NyKontoSkjema` |
| «Slik virker budsjettet» | BudsjettMacApp 343-362 | Bygget | `OmMetoden` |
| Menyer og hurtigtaster (tabell nederst) | BudsjettMacApp 54-94 | Bygget (skjerm) | |
| Feilbanner med tjeneste, kode og «Prøv igjen» | Varsler 15-73, API 1-60, Store 155-180 | Bygget | `Lager.Feil`, `FeilKode`, `ProvIgjenAsync` |
| Angre-boble, 6 sekunder, ett tilbud om gangen | Varsler 124-181, Store 585-650 | Bygget | `Lager.AngreTilbud`, `Angre`, `FullforVentende` |
| Feil lagres i `app_feil` | Felles/Feillogg | Bygget, felleskoden sender | `Lager.FeilOppstod` |

## 2. Budsjett

| Funksjon | Kilde | Status | Klasse på Windows |
|---|---|---|---|
| Forrige, neste og denne måneden; lagrede tall straks, ferske etter 250 ms | MacBudsjett 306-325, Store 390-420 | Bygget | `Lager.ByttManed`, `GaTilDenneManed` |
| Måneden huskes; etter et månedsskifte åpnes den nye | Store 17-36, 211-224 | Bygget | `Lager` + `Innstillinger` |
| Klar til fordeling / Fordelt for mye / Alle kronene har en jobb | MacBudsjett 282-304 | Bygget | `BudsjettSide.KlarTittel`, `KlarBelop`, `KlarFarge` |
| «N uten kategori» på samme linje | MacBudsjett 296-298 | Bygget | `BudsjettSide.UtenKategoriTekst` |
| Inntektsstatus («Lønn kommet …», «Venter på …») | Sider 16-22, 484-513 | Bygget | `Inntekter.Status`, `BudsjettSide.InntektStatus` |
| Inntekt denne måneden | MacBudsjett 163 | Bygget | `BudsjettSide.InntektTekst` |
| Grupper og kategorier med Fordelt, Brukt, Tilgjengelig; kredittkort nederst | MacBudsjett 1-42 | Bygget | `BudsjettSide.Rader` |
| Folde grupper; valget huskes; Kredittkort er foldet fra start | MacBudsjett 25-51 | Bygget | `BudsjettSide.Veksle` |
| Farge på Tilgjengelig (oransje, gul, grønn, grå) | Models 36-70, Varsler 147-158 | Bygget | `BudsjettKategori.Status`, `Fargetone` |
| Målstrek (fremdrift) på kategorien | MacBudsjett 104-107 | Bygget | `BudsjettKategori.MalFremdrift` |
| Skrive beløp rett i Fordelt, «+500» legger til, urørt lagres ikke, byttet måned lagres i riktig måned | MacBudsjett 232-278 | Bygget | `FordeltFelt` |
| Høyreklikk: Fyll målet, Snitt siste 12 mnd, Dekk overforbruket, Brukt denne måneden, Nullstill | MacBudsjett 204-229 | Bygget | `Hurtigvalg.Liste` |
| Fordel automatisk: Dekk mål og forbruk, Fyll opp alle mål, Som forrige måned, Det som ble brukt forrige måned, Snitt siste 12 måneder | MacBudsjett 183-201 | Bygget | `Lager.FordelSmartAsync`, `AutoFordelAsync`, `FordelSnitt12Async` |
| Nullstill fordelingen, med angre | MacBudsjett 193, Store 679-692 | Bygget | `Lager.NullstillMedAngreAsync` |
| Til gode for felles, Felles skylder Buffer | MacBudsjett 81-86 | Bygget | `Oversikt.TilGode`, `SkylderBuffer` |
| Hent fra banken | MacBudsjett 327-338 | Bygget | `Lager.SynkAsync` |
| Sveip: Fyll målet, Dekk (iPhone) | BudsjettView 37-68 | Gjelder ikke | Samme valg finnes i høyreklikkmenyen |

Hurtigvalg for hele måneden øker bare. Serveren holder regelen for sine valg; `FordelSnitt12Async` holder den på Windows også
(Mac og iPhone kan senke beløp der, se «Avvik»).

## 3. Kategorien

| Funksjon | Kilde | Status | Klasse på Windows |
|---|---|---|---|
| Brukt og igjen for måneden | MacBudsjett 355 | Bygget | `KategoriSide.Undertekst` |
| «Fordel N» / «Fordelt N» med snitt, skriv beløp, flytt og nullstill bak pila, med angre | Sider 73-130 | Bygget | `KategoriSide.FordelBelop`, `FordelTekst`, `SkrivBelopAsync`, `NullstillAsync` |
| Betal tilbake til Buffer, hele eller en del | Sider 30-71 | Bygget | `TilbakebetalingBuffer` |
| Kjøpene i måneden; av delte kjøp vises delen som hører til | Sider 132-240 | Bygget | `KategoriSide.Kjop` |
| Eldre kjøp per måned, «Vis eldre» (100, så 200 til, høyst 900) | Sider 150-190, 320-334 | Bygget | `KategoriSide.Eldre`, `VisEldreAsync` |
| Forslag til flytting som knapp på raden | Sider 215-225, 310-316 | Bygget | `Kjopsrad.Forslag` |
| Flytt ett eller flere kjøp til en annen kategori, med angre | Sider 275-300 | Bygget | `KategoriSide.FlyttAsync` |
| Flytt penger: Hent hit eller Gi bort | MacBudsjett 415-433, KategoriDetalj 136-202 | Bygget | `FlyttSkjema` |
| Mål: ingen, fast hver måned, innen en dato, hold en saldo; urørt beløp beholder øre | MacBudsjett 444-511, KategoriDetalj 203-285 | Bygget | `MalSkjema` |
| Notat, snitt siste 12 mnd | MacBudsjett 398-411 | Bygget | `BudsjettKategori` |
| Undergrupper i Diverse, skill ut som egen kategori | Undergrupper 1-63 | Bygget | `UndergrupperSide` |

## 4. Inntekter

Alt i Sider 336-482. Bygget: `InntekterSide`.

- Summen som teller i budsjettet. I banken: saldo, «hentet 05:50», «Appen: N» når tallene er ulike med over 50 øre.
- Faste inntekter (kommet og ventet), Ikke tatt med (med «Ta med» og angre), Andre.
- Forrige måned, pengealder og Hent fra banken.

## 5. Framover

Alt i Framover 1-311. Bygget: `FramoverSide` (12 måneder) og `PrognoseSide` (én måned).

- Oversikt: til overs og til rådighet per måned.
- En framtidig måned viser anslaget i stedet for budsjettet, med bryteren «Vanlig budsjett» (MacBudsjett 60-103). Bygget: `BudsjettSide.VisPrognose`.
- Forklaring på hvert beløp, og spørsmålet «bare måneden eller også de neste» for kategorier med egne beløp (26.12.2026).
- Endre inntekt eller en post, tilbake til forslaget, historikk under raden, turer på Ferie.
- «Legg til eller skjul poster» åpner kategorilista (samme side som i Innstillinger).

## 6. Transaksjoner

| Funksjon | Kilde | Status | Klasse på Windows |
|---|---|---|---|
| Alle eller én konto, bare valgt måned eller alle, søk i mottaker, tekst og notat | MacTransaksjoner 30-276 | Bygget | `TransaksjonsListe` |
| Status, dato, konto, mottaker, kategori, notat, beløp; sortering på dato og beløp | MacTransaksjoner 48-80 | Bygget | `TransaksjonsListe.Sorter`, `Transaksjon.Status` |
| Kontotopp: saldo, i banken, type, oppdatert | MacTransaksjoner 133-165 | Bygget | `TransaksjonsListe.Konto` |
| Avstem saldo | MacTransaksjoner 126-131, 269-276 | Bygget | `TransaksjonsListe.AvstemAsync` |
| Bytt kategori i raden, forslag øverst | MacTransaksjoner 277-318 | Bygget | `TransaksjonsListe.SettKategoriAsync` |
| Godkjenn én eller flere, med angre | MacTransaksjoner 228-238 | Bygget | `TransaksjonsListe.Godkjenn` |
| Slett (aldri kjøp fra banken), med angre | MacTransaksjoner 199-211 | Bygget | `TransaksjonsListe.Slett` |
| Kopier mottaker | MacTransaksjoner 185-189 | Bygget (skjerm) | |
| Ny eller endre: konto, dato, utgift/inntekt, beløp, mottaker, kategori eller overføring, notat | MacTransaksjoner 570-784, TransaksjonEditor 1-327 | Bygget | `TransaksjonsSkjema` |
| Del opp på flere kategorier; delene må gå opp og ha kategori | MacTransaksjoner 625-655 | Bygget | `TransaksjonsSkjema.Deler` |
| «Bruk alltid for …» lager en regel | MacTransaksjoner 669-672, 770-773 | Bygget | `TransaksjonsSkjema.Husk` |
| Bankens konto, dato og beløp kan ikke endres | MacTransaksjoner 594-611 | Bygget | `TransaksjonsSkjema.FraBank` |
| Endringer lagres når skjemaet lukkes, også ved avslutning | MacTransaksjoner 712-725 | Bygget | `TransaksjonsSkjema.LukkAsync` |

## 7. Til gjennomgang

| Funksjon | Kilde | Status | Klasse på Windows |
|---|---|---|---|
| Grupper etter kategori og detalj, fast rekkefølge, uten kategori først | MacTransaksjoner 329-351, ForslagView 15-43 | Bygget | `Gjennomgang.Grupper` |
| Overføringer mellom egne kontoer som egen gruppe | ForslagView 30-43 | Bygget | `Gjennomgang.Grupper` |
| Godta én, valgte eller en hel gruppe, med angre | MacTransaksjoner 507-512 | Bygget | `Gjennomgang.Godta`, `GodtaValgte`, `GodtaAlle` |
| Endre kategori, andre forslag, overføring, ny kategori, gjør til egen kategori | MacTransaksjoner 440-480, 514-568 | Bygget | `Gjennomgang` |
| Husk valget | MacTransaksjoner 418-420 | Bygget | `Gjennomgang.Husk` |
| Venter på faktura med antatt fordeling i prosent | MacTransaksjoner 371-394 | Bygget | `Gjennomgang.VenterPaFaktura` |
| Sveip på rad (iPhone) | ForslagView 135-150 | Gjelder ikke | Knappene på raden gjør det samme |

## 8. Plan

| Funksjon | Kilde | Status | Klasse på Windows |
|---|---|---|---|
| Over tid: Inntekt, Utgifter, Nettoformue; linjer eller søyler; samlet eller fem største; velg kategorier og hvem | MacPlan 104-222, Models 458-541 | Bygget | `OverTid`, `PlanSide` |
| Snitt per måned over tre hele måneder, til overs | MacPlan 224-241 | Bygget | `PlanSide.SnittInntekt`, `SnittUtgifter`, `SnittTilOvers` |
| Til gode for felles, «Betalt N i desember» | MacPlan 243-268 | Bygget | `PlanSide.TilGodeTekst` |
| Gjeld og nedbetalingsplan | MacPlan 270-296, Nedbetaling 1-99 | Bygget | `Nedbetaling` |
| Langtidsmål: fremdrift, behov per måned, ny, endre, nådd, slett med angre | MacPlan 298-446 | Bygget | `PlanSide.Mal`, `LangtidsmalSkjema` |
| Inntekt mot utgift | Rapporter 15-100 | Bygget | `InntektMotUtgift` |
| Alder på pengene, 30-dagersmål | Rapporter 102-150 | Bygget | `PengealderSide` |
| Kortere grafmerker, rotasjon og haptikk (iPhone) | PlanView 295-460 | Gjelder ikke | Bare for telefonskjermen |

## 9. Innstillinger

| Funksjon | Kilde | Status | Klasse på Windows |
|---|---|---|---|
| Banker: status, samtykke, sist hentet, Forny, Fjern med angre | MacInnstillinger 24-69 | Bygget | `BankerSide`, `Kobling` |
| Koble til bank: søk, beta, BankID | MacInnstillinger 335-402, KontoerView 369-450 | Bygget | `KobleBank` |
| Kontoer: navn, type, i budsjettet, skjul med angre | MacInnstillinger 71-130, Store 725-790 | Bygget | `Lager.EndreKontoAsync`, `SkjulKontoAsync` |
| Skjulte kontoer, Vis igjen | MacInnstillinger 133-162 | Bygget | `Lager.HentSkjulteKontoerAsync`, `SkjulteKontoer`, `VisKontoIgjenAsync` |
| Legg til konto for hånd: type, saldo, rente | MacInnstillinger 404-459 | Bygget | `NyKontoSkjema` |
| Kategorier og grupper: ny, endre navn, skjul og vis med angre, høyst 24 tegn | MacInnstillinger 164-252 | Bygget | `KategorierSide` |
| Regler: vis og slett med angre | MacInnstillinger 254-306 | Bygget | `ReglerSide` |
| Planlagte: ny, endre, slett med angre, gjentakelse | MacPlanlagte 1-146, Planlagte 1-167 | Bygget | `Planlagte`, `PlanlagtSkjema` |
| Innlogget konto, antall som venter, Logg ut når de er sendt, Logg ut og kast | MacInnstillinger 308-331 | Bygget | `Lager.LoggUtAsync`, `LoggUtNarKoErSendtAsync` |
| Varsel 14, 3 og 0 dager før banksamtykket går ut, kl. 10 | Mellomlager 85-112 | Bygget | `Samtykkevarsler.Lag` |

## 10. Uten nett, lagring og live

| Funksjon | Kilde | Status |
|---|---|---|
| Alt som leses, lagres på PC-en og vises uten nett | Mellomlager 1-60, API 100-175 | Bygget: `Mellomlager`, `BudsjettApi` |
| Siste 12 måneder hentes i bakgrunnen, høyst hver 6. time | Store 358-388 | Bygget: `Lager.ForhandsHentAsync` |
| Ny kategori og ny gruppe krever nett, som på Mac; et nytt forsøk bruker samme `ny_id` | MacInnstillinger 164-252 | Bygget: `KategorierSide` |
| Endringer uten nett i kø på disk, regnet lokalt | Ko 1-138, Store 235-345 | Bygget: `Ko`, `Lager.SkrivAsync` |
| En flytting som kanskje gikk gjennom, sendes aldri på nytt | Store 228-262 | Bygget, også ved serverfeil (5xx) og når appen lukkes midt i. Tallene hentes, og banneret ber Tor se etter |
| Nye rader har `ny_id`, så et nytt forsøk ikke lager to | Store 500-540 | Bygget |
| Det som er skrevet når appen avsluttes, legges i køen | Store 268-290 | Bygget: `Lager.Avslutt`. Det som er sendt uten svar, går også i køen, og avslutningen venter i høyst fire sekunder (`SendFerdigAsync`) |
| Endringer gjort andre steder vises av seg selv | Store 48-95, 905-1031 | Bygget: `Lager.FolgMedAsync`, `BudsjettLive`. Appen lager `BudsjettLive` med `SupabaseKlient.TilgangEllerNullAsync` |
| Planlagte som har forfalt, føres ved oppstart og når appen kommer fram | Store 211-224, 880-900 | Bygget: `Lager.FramkomstAsync` |
| Filene kryptert når telefonen er låst | Mellomlager 45-50 | Bygget på en annen måte: `Dpapi`, så bare Windows-brukeren kan lese dem |
| Widget på hjemskjermen (iPhone) | BudsjettWidgets.swift | Gjelder ikke: Windows 10 har ikke slike widgeter. Tallene finnes i `Sammendrag` |

## 11. Handlingene i Edge-funksjonen

Alle kalles med POST til `functions/v1/budsjett/<handling>`. Linjene er i `budsjett-ios/supabase/index.ts`.

| Handling | Linje | Leser/skriver | Brukes av Windows |
|---|---|---|---|
| stempel | 773 | leser | ja, for å se om noe er endret |
| oversikt | 777 | leser | ja |
| transaksjoner | 801 | leser | ja |
| kategorier | 1028 | leser | ja |
| skjulte_kontoer | 1056 | leser | ja |
| banker | 1089 | leser (spør Enable Banking) | ja |
| flytt_forslag | 1114 | leser, men lagrer forslagene den lager | ja |
| inntekter | 1115 | leser | ja |
| prognose | 1116 | leser | ja |
| prognose_historikk | 1117 | leser | ja |
| undergrupper | 1169 | leser | ja |
| historikk | 1178 | leser | ja |
| koblinger | 1182 | leser | ja, bare forhåndshentet; skjermen bruker `oversikt.koblinger` |
| regler | 1190 | leser | ja |
| plan | 1193 | leser | ja |
| planlagte | 1220 | leser | ja, også forhåndshentet |
| pengealder_historikk | 1292 | leser | ja |
| sett_kategori | 835 | **skriver** | ja |
| godkjenn | 859 | **skriver** | ja |
| fordel | 864 | **skriver** | ja |
| fordel_flere | 871 | **skriver** | ja |
| flytt | 880 | **skriver**, legger til (kan ikke gjentas) | ja |
| auto_fordel | 890 | **skriver** | ja |
| fordel_ki | – | **skriver** | ja, aldri i kø |
| fordel_smart | 1112 | **skriver** | ja, aldri i kø |
| transaksjon_lagre | 937 | **skriver** (`ny_id`) | ja |
| transaksjon_slett | 1021 | **skriver** | ja |
| kategori_lagre | 1035 | **skriver** alle feltene (`ny_id`) | ja, hele raden sendes alltid |
| gruppe_lagre | 1047 | **skriver** (`ny_id`) | ja |
| konto_lagre | 1057 | **skriver** (`ny_id`) | ja |
| avstem | 1079 | **skriver** | ja |
| koble | 1093 | **skriver** en ventende kobling | ja |
| kobling_slett | 1183 | **skriver** | ja |
| synk | 1119 | **skriver** (henter fra bankene) | ja, med `fra_app` |
| skill_ut | 1160 | **skriver** (vern i ti minutter på navnet, høyst 24 tegn) | ja, aldri i kø |
| regel_slett | 1191 | **skriver** | ja |
| langtidsmal_lagre | 1209 | **skriver** alle feltene (`ny_id`) | ja, hele raden sendes alltid |
| langtidsmal_slett | 1217 | **skriver** | ja |
| planlagt_lagre | 1221 | **skriver** (id fra appen, `neste_sett`) | ja |
| planlagt_slett | 1243 | **skriver** | ja |
| planlagte_kjor | 1244 | **skriver** (fører det som har forfalt) | ja |
| prognose_sett | 1118 | **skriver** | ja |
| prognose_tilbake | – | **skriver** (Angre etter prognose_sett) | ja |
| fordel_belop | 1113 | leser | nei, heller ikke av Mac eller iPhone |
| motparter | 1192 | leser | nei, heller ikke av Mac eller iPhone |
| oppdater_kontoer | 1127 | **skriver** | nei, ingen skjerm bruker den |
| registrer_kontoer | 1146 | **skriver** | nei, ingen skjerm bruker den |
| callback | nederst | **skriver** | kalles av banken, ikke av appen |

## 12. BankID og returadressen

**På Mac** (MacInnstillinger 375-402):
1. Appen henter `banker` og kaller `koble` med bankens navn og `maks_dager`. Serveren lager en ventende kobling og svarer med `url`.
2. `url` åpnes i systemets innloggingsvindu (`ASWebAuthenticationSession`) med skjemaet `budsjett`. Tor logger inn med BankID i banken.
3. Banken sender ham til Edge-funksjonen (`…/functions/v1/budsjett/callback`). Den fullfører koblingen, lagrer kontoene og viser en side som går videre til `budsjett://koblet`.
4. Systemet fanger adressen, lukker vinduet, og appen henter tallene. Avbryter han, hentes tallene også.

**På Windows:**
- Åpne `url` i standardnettleseren. `KobleBank.StartAsync` gir bare fra seg `https`-adresser.
- Registrer protokollen `budsjett` for brukeren (`HKCU\Software\Classes\budsjett`), i installasjonen og på nytt ved hver oppstart.
- Bare én Budsjett kjører. Åpnes `budsjett://koblet`, startes en ny prosess av nettleseren; den gir adressen til den første og avslutter.
- `KobleBank.ErRetur` godtar bare `budsjett://koblet`. Alt annet overses, og ingen verdier i adressen brukes.
- Appen kaller `KobleBank.ReturAsync` når adressen kommer, og `AvbrytAsync` når han trykker «Avbryt». Begge henter tallene.
- Reserve: mens en kobling pågår, hentes tallene når vinduet får fokus igjen (`KobleBank.VinduFikkFokusAsync`). Da virker det også når nettleseren ikke får åpne appen.
- Serveren trenger ingen endring. Appen kan ikke se at han lukket nettleseren, så «Avbryt» må stå synlig mens den venter.

## 13. Hurtigtaster

| Mac | Windows | Handling |
|---|---|---|
| ⌘N | Ctrl+N | Ny transaksjon |
| ⌥⌘← / ⌥⌘→ | Alt+venstre / Alt+høyre | Forrige / neste måned |
| ⌘T | Ctrl+T | Denne måneden |
| ⇧⌘R | Ctrl+Shift+R | Hent fra banken nå |
| ⌘R | F5 eller Ctrl+R | Oppdater |
| ⌘1 til ⌘4 | Ctrl+1 til Ctrl+4 | Budsjett, Til gjennomgang, Alle transaksjoner, Plan |
| ⌘↩ | Ctrl+Enter | Godta eller godkjenn valgte |
| ⇧⌘N | Ctrl+Shift+N | Ny planlagt |
| ⌫ | Delete | Slett valgte, der det kan gjøres |
| ⌘, | Ctrl+komma | Innstillinger |
| (ingen) | Ctrl+Z | Angre det som står i boblen |
| (ingen) | Ctrl+M | Stemme, som i Brev |

## 14. Talte kommandoer

`Talekommando.Tolk` tolker dem. `UtforAsync` gjør det som ikke trenger en skjerm, og svarer nei når skjermen må gjøre det selv. Den utfører aldri noe den er usikker på: treffer navnet flere kategorier, svarer den med
kandidatene, og skjermen spør. Alt som endrer penger, får angre-boble.

| Si | Gjør |
|---|---|
| «neste måned», «forrige måned», «denne måneden», «gå til mars» (nærmeste mars) | bytter måned |
| «budsjett», «til gjennomgang», «transaksjoner», «plan», «framover», «inntekter», «innstillinger» | åpner siden |
| «vis mat» (navnet på en kategori) | åpner kategorien |
| «søk etter kaffe» | søker i alle transaksjoner |
| «ny transaksjon» | åpner skjemaet |
| «hent fra banken», «oppdater» | henter |
| «fordel automatisk» | Dekk mål og forbruk |
| «fordel 500 til mat», «legg til 200 på mat» | setter eller øker beløpet |
| «flytt 300 fra klær til mat» | flytter mellom kategorier |
| «godta alle» | godtar forslagene som har kategori. Skjermen kaller `Gjennomgang.GodtaAlle` |
| «angre», «avbryt» | angrer eller lukker |

Med vilje ikke med: sletting, nullstilling, bankkobling og utlogging. En feilhørt kommando skal ikke kunne gjøre noe stort.

## 15. Avvik fra Mac, med vilje

1. **Snitt siste 12 måneder øker bare.** Mac og iPhone kan senke beløp. Regelen fra 25.12.2026 gjelder hurtigvalg for hele måneden.
2. **`flagg` på en transaksjon og `type` og `manedlig` på et langtidsmål beholdes** når raden endres. På Mac og iPhone sendes de ikke, og serveren tømmer dem.
3. **«Bruk alltid for …» virker også på en ny transaksjon.** På Mac vises bryteren der, men gjør ingenting.
4. **Ny kategori fra Til gjennomgang sendes med `ny_id`**, så et nytt forsøk ikke lager to.
5. **Overføringer og oppdelte kjøp kan godtas i Til gjennomgang**, som på iPhone. På Mac havner de under «Trenger kategori» uten Godta.
6. **Valgte rader uten kategori blir stående valgt** når lista hentes på nytt.
7. **Små minusbeløp** (under 50 øre) vises som «0 kr», ikke «−0 kr». Rente vises med inntil tre desimaler.
8. **Lagrede lister uten nett tar med endringene som venter i køen.**
9. **Ukjente verdier** (gjentakelse, kontotype, status, kilde) beholdes og vises rolig i stedet for å velte lista. Ukjente felt på rader som sendes tilbake i sin helhet, følger med.
10. **Venter på faktura** viser mottakerens navn fra banken. Mac bytter ut ett navn med et personnavn som står i koden; det skrives ikke i denne koden, fordi repoet er offentlig. `Gjennomgang.Visningsnavn` kan settes av appen.
11. **Sletting av flere planlagte** gir én angre-boble for alle.
12. **Står appen åpen over et månedsskifte**, går den til den nye måneden når den hentes fram, hvis han sto i inneværende måned.
13. **Feiler en endring av kategori eller undergruppe**, kommer raden tilbake i lista.
14. **Endret navn, mål og synlighet på en kategori** legges i køen uten nett.
15. **Kategorien fyller vinduet**, ikke et felt til høyre. Kontoene ligger i tittelmenyen, ikke i en venstremeny (skissen).
16. **«Fordel 1 000 kr» viser det som mangler**, som i skissen. Mac viser summen Fordelt blir. Resultatet er det samme.
17. **Konto og notat står under mottakeren** i transaksjonslista, ikke i egne kolonner.
18. **«Vis tallene» under grafene** er nytt, for tastatur og skjermleser.
19. **Nye skjemaer blir kladd** når han går tilbake uten å lagre. «Avbryt» forkaster.
20. **Kategoriene i grafen i Plan** velges i en liste, og grafen tegnes på nytt når lista lukkes.
21. **Køen gir aldri opp ved midlertidige feil** (429, 500, 502, 503, 504, eller en innlogging som ikke kan fornyes akkurat da). Det serveren sier nei til, går ut av køen, og banneret sier hva som ikke ble lagret.
22. **Beløp følger måneden.** Feltene, hurtigvalgene, «Fordel automatisk» og tale er sperret til tallene for måneden i tittelen er hentet. Forrige måneds tall står dempet så lenge, med «Henter tallene for …» over.
23. **To endringer av det samme** sendes etter hverandre, så den siste alltid vinner.
24. **Køen hører til kontoen den ble skrevet på**, og sendes aldri på en annen.
25. **En ny transaksjon uten nett står i lista** med «Ikke sendt ennå».
26. **«Banken er koblet til» sies bare når koblingen er aktiv.** Avbrytes den hos banken, sier siden fra, og han kan prøve igjen.
27. **Det som blir sagt, lagres ikke på PC-en**, og feilloggen får verken beløp eller navn fra endringer som ikke ble lagret.

### Budsjettet på PC-en (2.1.2027)

- Windows slippes inn fra iPhone med en tosifret kode. Mac bruker passkeyen direkte med Touch ID, og har ikke «Slipp inn Windows».
- Windows har ikke «Flytt tallene til PC-en» og lager ikke passkey. Det gjøres på iPhone eller Mac.
- Med PC-en i bruk spør Windows PC-programmet hvert halve minutt om noe er endret, mens vinduet vises. Det teller ikke som bruk (låsingen kommer som før) og henter aldri fra banken. Står han i et felt eller har et ulagret skjema, venter oppdateringen.

## 16. Kan ikke bli likt på Windows

- **Innloggingsvinduet for BankID** blir standardnettleseren, ikke et vindu i appen.
- **Varsler om banksamtykke** kommer når appen kjører eller ligger i systemkurven. Var PC-en av klokka 10, kommer varselet når den er på igjen samme døgn. Tidspunktene kommer fra `Samtykkevarsler.Lag`.
- **Widget, sveip og haptikk** finnes ikke.

## 17. Kjente begrensninger, like på Mac og iPhone

- Uten nett kjenner ikke «Trenger kategori» forskjell på kontoer i og utenfor budsjettet, fordi serveren ikke sender det på transaksjonen.
- Undergrupper og snittene i Plan regnes på serveren i UTC, så de første en til to timene i en ny måned viser de forrige måned.

## 18. Hvor skjermene ligger

| Fil i `Budsjett.App` | Skjermer |
|---|---|
| `Hovedside.cs`, `Skjerm.cs` | vinduet, tittelmenyen, tilbake, hurtigtaster, angre-boble, feil |
| `Tale.cs` | talekommandoene og valgene når flere kategorier passer |
| `Vert.cs`, `Protokoll.cs`, `Dpapi.cs` | live, nett, samtykkevarsler, avslutning, `budsjett://`, kryptering |
| `Sider/BudsjettSkjerm.cs` | del 2 |
| `Sider/KategoriSkjerm.cs` | del 3, med Flytt penger, Mål og Undergrupper |
| `Sider/Prognose.cs` | del 4 og 5 |
| `Sider/TransaksjonerSkjerm.cs`, `Sider/TransaksjonSkjerm.cs` | del 6 |
| `Sider/GjennomgangSkjerm.cs` | del 7 |
| `Sider/PlanSkjerm.cs`, `Graf.cs` | del 8 |
| `Sider/InnstillingerSkjerm.cs`, `Sider/Skjemaer.cs` | del 9, innlogging, langtidsmål, planlagte, ny konto, koble til bank |
