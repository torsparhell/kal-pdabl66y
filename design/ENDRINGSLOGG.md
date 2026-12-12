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
