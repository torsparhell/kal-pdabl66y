# Design – Møter

> Les først `design/IOS-DESIGNREGLER.md` (felles for alle iOS-appene) og designreglene i `CLAUDE.md`. Denne fila har beslutninger bare for denne appen. Endre ikke noe som står her uten at Tor har bedt om det. Før endringer i `design/ENDRINGSLOGG.md`.

**Farge:** indigo (`AccentColor`, #4F46E5 lys / #7E7AFF mørk). Ingen andre apper bruker indigo.

## GJELDER NÅ (sammendrag – les dette først)
Skrevet 12.12.2026 ut fra seksjonene under og et søk i koden. Sier sammendraget og en seksjon forskjellige ting, gjelder den NYESTE seksjonen og koden – rett da sammendraget. Ny beslutning: ny seksjon nederst OG oppdater punktet her.
- **Innlogging (29.12.2026, godkjent skisse):** «Bruk passkey» øverst, «Eller med passord og kode» under, så e-post og passord. Har kontoen tofaktor: «Skriv koden». Delene er felles (`felles/Sources/Felles/Innloggingsdeler.swift`). Utløpt innlogging beholder møtene og køen.
- **Poenget med appen er sakslista og notatene i hver sak** (Tor 12.12). iPhone, Mac og artefakten trenger ikke være like (Tor 29.12.2026): spør hvilke som skal endres. Indigo.
- **Faner (iPhone):** Møter · Ta stilling · Politikk · Spør · Søk (Politikk fra 14.12). Mac: segmentert knapperad i verktøylinja, møtelista til venstre – ingen egen fanekolonne; Politikk er ⌘4 i menyen (⌘5 i artefakten).
- **Politikk (14.12):** temaene dine (din linje, spørsmål å ta stilling til, kilder, «Brukt i møter» med organet foran møtetittelen – 22.12), kildene (hele teksten ordrett, originalen, din holdning, mine ord, mine notater, punktene med din mening per punkt, «Verdt å vite»). «Ny kilde» nederst i søylen (lenke, fil, skann). «Din politikk» i saken når saken treffer et tema (Mac: blokk i den åpne saken, også Magasin). Se seksjonen nederst.
- **Møtelista:** datoen til venstre (ukedag over dagnummer). Rekkefølge: Pågår nå → I dag → kommende måneder → Venter på ny dato → Nylig (10.12). «Arkiverte møter (N)» nederst når det finnes noen. Raden under tittelen: «organ · kl. HH:MM», bare organet for heldagsmøter (`heldag`, 12.12). Søkefelt som filtrerer på tittel og organ. Filter i hovedkategorier (NLF og Osloforeningen · LO · SV). «Nytt møte» nederst i søylen.
- **Møtet (iPhone og Mac klassisk, 12.12):** øverst én linje «tid · sted · ta stilling: 3 av 7 gjenstår», så sakslista med tidene fra programmet flettet inn (én seksjon per dag, «Nå»-merke). Under sakslista: «Det som ble sagt» (iPhone, bare når det finnes referat – 13.12; viser HELE referatet med overskrifter fra 16.12, se nederst), Ta opp møtet, Sammendrag, Forrige møte, Mine notater, Dokumenter. På iPhone er Mine notater den samme visningen som i Magasin: «Hovedpunkter fra notatene dine» øverst, notatene sammenfoldet under (`MoteNotater`, 13.12). Et opptak som pågår, står over sakslista. «Endre program og saker» er egen knapp øverst i søylen. Menyen heter «Flere valg» og er tre prikker – aldri teksten «Mer» (`MoteFlereValg`, én felles meny). «Endre møtet» og «Arkiver møtet» (aldri slett) ligger der.
- **Sakslista:** trykk på ikonet til venstre = standpunktmeny; sveip og langt trykk som snarveier. Merker Ny/Endret/Trukket. Etter møtet: grønn hake og kort oppsummering fra referatet. Har møtet ingen saksliste: skrivefeltet «Skriv sakslista selv».
- **Saken (12.12):** tittelen i full lengde øverst, så «Mitt standpunkt» som korte knapper (For / Mot / Endring / Usikker / Avstår) med «Hjelp meg ta stilling», så Mine notater, så dokumenter med «Legg til» og «Skann papir». Under: Nytt siden sist, Kort fortalt (én setning per linje), forslagene (telling øverst, rader som foldes ut på stedet), vedtak, saksframstilling (tabeller som liste). Utsatte saker viser «Sakens gang».
- **Notater flettes mellom enhetene (26.12):** ny tekst fra begge blir med, sletting og endring gjelder (`mote_flett_tekst`). Aldri siste vinner.
- **Notater:** alle «Mine notater» er `NotatFelt` – autolagring etter 1 sekund, fet/kursiv/understrek, «Ferdig» over tastaturet. Del og skriv ut notatene fra «Flere valg» og deleknappen i saken.
- **Program og saker:** ingen Avbryt/Lagre – lagres av seg selv, arket har bare «Ferdig»; synlig søppelbøtte på hvert punkt; saker uten nummer kan velges i «Velg saker» (lagres som sak-id).
- **Opptak:** «Stopp» øverst med bekreftelse, «Ta opp» nederst. Live-tekst fra Apple mens opptaket går, ferdig tekst fra valgt tjeneste; seksjonen «Tekst» øverst viser og velger tjenesten. Slett opptak (12.12): sveip «Slett» (fullt sveip kan stå) sletter med en gang med «Angre» i boblen i 6 s – ingen valgboks; i skyen og lydfilene først når boblen er borte eller appen går i bakgrunnen. Artefakten: knappen «Slett» under transkripsjonen, samme angre-boble. Fra 21.12: se seksjonen «Kodegjennomgangen 21.12» nederst.
- **Mac Magasin** (10.12, bevisst unntak fra systemlister): fokus på ett møte, mørk indigo topp, store kort for vedtakssaker, saken folder seg ut på møtesiden i to kolonner, opptaket som rød stripe under verktøylinja, notater blir hovedpunkter. Verktøylinja har «Legg til dokument» og «Flere valg». Designvelgeren har bare Magasin og Klassisk liste.
- **Utsatte møter:** status `utsatt`, seksjonen «Venter på ny dato». Gi aldri møtet nytt navn som «(Flyttet)».
- **Import:** «Del → Møter»; lenkene `moter://mote/<id>` og `moter://dokument/<id>`. Skann papir blir PDF med tekst lest på telefonen.
- **Feil og innstillinger (20.12):** feil vises som oransje banner øverst (tjeneste, feilkode, Prøv igjen, ×) og lagres i `app_feil` – aldri popup (`Feilbanner` i `Dokumentopplasting.swift`; artefakten `visFeil`). «Legg til dokument» er én felles funksjon (`.leggTilDokument`, `Dokumentopplasting`) i møtet, saken og Magasin. Dokumentrader har synlig søppelbøtte (angre-boble). iPhone: Innstillinger bak tannhjul i møtelista – samme side som ⌘, på Mac (`Innstillinger.swift`: konto og Logg ut, OpenAI-nøkkel); Logg ut ligger ikke lenger i filtermenyen. Fra 21.12: alle feil til banneret, Logg ut med valg, KI-venting – se «Kodegjennomgangen 21.12» nederst.
- **Varsler, widget, Snarveier, Spotlight, markering (Tor ja 20.12):** se seksjonen nederst. Mac mangler widget.
- **Like utgaver (22.12, se nederst):** Mac: blyant på PDF-radene for markering. Artefakten: Ferdig forberedt, nytt sammendrag, Spør om møtet, Merk som lest, organfilter. Flere opptak av samme sak: referatet fra hvert vises, siste først.

**Erstattet, søk og det artefakten mangler:** står først i «Historikk» under.

# Historikk – beslutningene slik de ble tatt

## Flyttet ordrett fra «GJELDER NÅ» 26.12.2026 (gjelder fortsatt)
- **Søk** (12.12): seksjonene Møter, Saker, Mine notater, Dokumenter, Opptak og referat. Arkiverte gir treff.
- **Mangler (sjekket 20.12):** artefakten har ikke widget, varsler eller markering (nettleser). Artefakten har hovedpunkter, «Skriv sakslista selv», autolagret programark og sletting av dokumenter.

**Erstattet – les ikke som gjeldende:** «Mer»-menyen som navn (→ «Flere valg») · standpunkt som meny i saken (→ knapper 12.12) · møtesiden med tid/sted, ta stilling, sammendrag og notater OVER sakslista (→ sakslista først 12.12) · sakstittelen som undertittel i navigasjonslinja · «Nylig» øverst i møtelista og utsatte øverst (→ dagen øverst 10.12) · programmet som egen liste over sakslista (→ flettet inn 3.12) · prøveordningen Tidslinje / Kalenderdag / Nå-fokus på Mac (→ Magasin 10.12) · Mac: saken i eget ark i Magasin (→ folder seg ut) · taletjenesten valgt i «Mer» (→ seksjonen «Tekst») · Avbryt/Lagre i «Program og saker» (→ autolagring).

## Bestilt av Tor 1.12.2026 – bygget 1.12.2026 (0.1)
Appen samler sakspapirene til alle møtene til Tor, gjør dem lettleste på mobilen og hjelper ham å ta stilling på forhånd.

- **Faner** (`TabView`, `.sidebarAdaptable`): Møter · Ta stilling · Spør · Søk (`Tab(role: .search)`). Maks 4 + søk.
- **Møter:** `NavigationSplitView` – møtelista til venstre (se «Endret 2.12.2026» under), møtet til høyre på den indre skjermen. «Nytt møte» er lag-ny-knappen nederst i søylen (prominent). Filter per organ og «Logg ut» i menyen øverst.
- **Møtet:** tid/sted, «Ta stilling: X av Y gjenstår», varsel om nye/endrede saker, sammendrag, saksliste, mine notater, dokumenter. «Spør Claude» og «Legg til dokument» nederst i søylen. «Mer»-menyen øverst: lag sammendrag på nytt, ferdig forberedt, åpne kilden.
- **Sakslista:** sveip fra venstre = For (fullt sveip), fra høyre = Mot / Usikker. Langt trykk gir alle standpunkt + merk lest/ulest. Ikon viser standpunkt; stiplet sirkel = ikke tatt stilling. Merker «Ny», «Endret», «Trukket» til saken er lest.
- **Saken:** «Nytt siden sist» øverst (endringer fra tilleggspapirer), «Kort fortalt» (KI), forslag til vedtak, vedtak, mitt standpunkt (meny) + «Hjelp meg ta stilling», mine notater, saksframstillingen (avkortet med «Les hele saken»), dokumenter til saken. «Spør om saken» nederst i søylen.
- **Notater** lagres av seg selv (etter 1 sekund), ingen lagre-knapp – trykk rett i feltet.
- **Originaldokumenter** åpnes i Kvikkvisning (lagret fil) eller i nettleseren (Gmail/Drive for historikken).
- **Import:** «Del» → «Møter» fra Mail/Filer åpner et ark der Tor velger møtet eller lar Claude finne det.
- **Sletting av dokument:** sveip → angre-boble nederst i 6 sekunder.
- **Ikon:** to ark med linjer og en grønn hake på indigo.

## Endret 2.12.2026 (0.2, bestilt av Tor)
- **Møtelista:** datoen står tydelig til venstre i hver rad (ukedag over dagnummer, som i Kalender; i dag i indigo), klokkeslett etter organet.
  «Kommende» (standard): «Nylig» (siste 14 dager) øverst, så alle kommende møter gruppert per måned. Nederst «Tidligere møter (N)».
  «Tidligere»: hele historikken per måned, nyeste først, med «Kommende møter» øverst. Byttes også i «Vis»-menyen.
- **Ta stilling rett i sakslista:** trykk på ikonet til venstre i en vedtakssak (stiplet sirkel eller standpunktet) → meny med standpunktene og «Fjern standpunkt». Resten av raden åpner saken. Sveip og langt trykk virker som før.
- **Notatfelt:** «Ferdig» over tastaturet tar ned tastaturet (møtet og saken).
- **Fet, kursiv og understrek i notatene (bestilt av Tor 9.12.2026, bygget 12.12.2026):** alle «Mine notater»-feltene (møtet og saken, iPhone, Mac og artefakten) er `NotatFelt` (`NotatFelt.swift`). iPhone: Fet, Kursiv og Understrek til venstre og «Ferdig» til høyre over tastaturet, og «Format» i tekstmenyen når tekst er merket. Mac: ⌘B, ⌘I og ⌘U (menyen «Format»). Artefakten: skrivbart felt der ⌘B/⌘I/⌘U og telefonens tekstmeny virker. Ingen andre nye knapper. Lagres som markdown i `mine_notater` (`**fet**`, `_kursiv_`, `<u>understrek</u>`, `~~strek~~`), så gamle notater er uendret. Lim inn gir ren tekst. Autolagring som før (1 sekund). Nye notatfelt skal bruke `NotatFelt`, ikke `TextField`. De korte opptaksnotatene («Mitt notat», Enter legger til) er vanlige tekstfelt.

## Endret 2.12.2026 (0.3, bestilt av Tor)
- **Møtefilteret** er delt i hovedkategorier: NLF og Osloforeningen · LO · SV (· Annet). Hver har «Alt i …» øverst og organene under. Valgt filter vises under tittelen.
- **Forrige møte i samme organ** vises som egen post i møtet (over sakslista), med sammendraget og lenke til møtet.
- **Sakslista etter møtet:** grønn hake = vedtatt, og under tittelen en kort oppsummering av hva som skjedde (fra referatet/protokollen). I saken: «Vedtak» med grønn hake og «Fra referatet».
- **Lasting:** «Henter sakslista …» mens den lastes, i stedet for «Ingen saksliste ennå».
- **Dokumenter** som ikke kan hentes, åpner e-posten i stedet, ellers kommer en melding.

## Mac-appen (2.12.2026, Tor)
- `mote-mac` bruker de samme skjermene som iPhone-appen. Endrer du iPhone-appen, endres Mac-appen også.
- Bruk `.oppe` / `.nede` fra `Plattform.swift` for verktøylinja (gir `.topBarTrailing` / `.bottomBar` på iPhone).

## Skann papir (2.12.2026, 0.5, bestilt av Tor)
- «Legg til dokument» i verktøylinja er en meny: «Skann papir» (systemets dokumentskanner, som i Notater) og «Velg fil».
- I møtet og saken: egen rad «Skann papir med kameraet» under «Legg til dokument»/«Legg til vedlegg».
- Skanningen blir en PDF, og teksten leses av på telefonen (Vision) før opplasting.

## Opptak og referat (2.12.2026, 0.7 – Tor: «slå sammen Referat inn i Møter, alt i ett»)
- **Møtet** har en egen rad «Ta opp møtet» / «Opptak (mm:ss)» / «Opptak pågår» over sakslista. Den åpner opptaksskjermen for møtet.
- **Opptaksskjermen** (`OpptakView`): klokke og status øverst, «Hvem snakker» (talerknapper, «Legg til», langt trykk = fjern), notatfelt («Notat til det som sies nå …», får tidspunktet), «Vi er her – velg saken møtet er på», referatet, transkripsjonen og andre opptak.
- **Søylen:** «Stopp» øverst og krever bekreftelse (aldri der tommelen hviler). «Ta opp»/«Fortsett opptak» (rød, prominent) nederst; under opptak er «Notat» nederst. «Mer» øverst: taletjeneste, OpenAI-nøkkel, lag referat, del, nytt opptak.
- **I saken:** under opptak av møtet står «Vi er her» nederst i søylen (sammen med «Spør om saken»).
- **Møtelista:** egen rad «Opptak uten møte» nederst, for opptak som ikke hører til et møte.
- **Taletjeneste** velges i «Mer»: Apple (på enheten, gratis), Gemini (via Edge-funksjonen mote-gemini; nøkkelen ligger bare i Supabase, fra 16.12.2026) eller OpenAI (nøkkel i nøkkelringen). En tjeneste som gjenkjenner talere kan legges til senere.
- **Lagring:** opptakene ligger i `referat_sessions` (samme format som Referat-appen og Møter-artefakten i Claude), med `mote_id` og `talere`. Referatet lages med Gemini.

## Mac: sakslista i menyen (Tor 2.12.2026)
Når et møte åpnes på Mac, blir sakslista menyen til venstre (med «Alle møter» / ⌘[ tilbake øverst). Klikk på en sak åpner saken med alle detaljer til høyre. «Om møtet» øverst viser møteinfo, forrige møte, notater og dokumenter. Opptak og referat står rett under saken de hører til. iPhone er som før.

Tor 2.12.2026 (samme dag): dette er nå ett av to valg. Det andre, og standard, er at saken folder seg ut i sakslista med alle bitene under tittelen (kort fortalt, forslag, vedtak, referat, standpunkt, opptak, notater, saksframstilling, dokumenter). Valget gjøres per møte med «Visning» i verktøylinja, og standarden står i Innstillinger (⌘,). På Mac åpnes opptak og «Åpne saken» i et eget ark over møtet.

## Program med tider (Tor 2.12.2026)
Når møtet har et program med klokkeslett, står det over sakslista som egne seksjoner per dag, med klokkeslettet til venstre (som i Kalender), pauser og måltider i grått, og «Nå» på punktet som pågår. Trykk på et punkt åpner saken. Programmet vises til møtet er over; sakslista står alltid under.

- **Tidsplan i sakslista (Tor 3.12.2026):** Ikke to lister. Tidene fra programmet flettes inn i sakslista, én seksjon per dag (Dag 1 · onsdag 2. desember · start 09:00), med pauser/måltider som grå rader og «Nå»-merke på det som pågår.
- **Utsatte saker (Tor 3.12.2026):** Saken finnes i begge møtene. «Sakens gang» står rett under «Kort fortalt», dokumentene fra de andre møtene under sakens egne dokumenter, gruppert per møte.
- **Prøveordning på Mac (Tor 3.12.2026):** Tre nye møtedesign (A Tidslinje, B Kalenderdag, C Nå-fokus) ved siden av den klassiske lista, valgt i sidemenyen. De bryter med kort-/fargereglene etter avtale med Tor. Ikke bygg dem på iPhone eller i artefakten før Tor har valgt.
- **Mac: to kolonner (Tor 3.12.2026):** Ingen egen fane-kolonne. Møter / Ta stilling / Spør / Søk er en segmentert knapperad midt i verktøylinja, møtelista til venstre og innholdet til høyre. iPhone beholder fanene nederst. Artefakten på stor skjerm gjør det samme.
- **Endre programmet:** Program og saker endres i arket «Program og saker» (Mer-menyen og høyreklikk/langt trykk på en sak). Strøkne saker står igjen med strek over.

## Utsatte møter (Tor 6.12.2026, 0.8.6 / Mac 0.4.2)
- Et møte som utsettes på ubestemt tid får status `utsatt`. Det ligger da i en egen seksjon **«Venter på ny dato»** øverst i møtelista (under «Pågår nå», over «Nylig»), ikke på den gamle datoen. Raden viser «Utsatt» i oransje og «var satt til <dato>».
- I møtet: «Tid» viser «Utsatt – venter på ny dato» og under den «Var satt til». «Mer» har «Utsatt – venter på ny dato» / «Ny dato er satt – ikke utsatt lenger».
- Sakene i et utsatt møte står fortsatt i «Ta stilling».
- Ikke gi møtet nytt navn som «(Flyttet)». Når ny innkalling kommer, setter innboks-kjøringen ny dato og status `kommende`.
- Artefakten gjør det samme.

## Lenkene moter://mote/<id> og moter://dokument/<id> (Tor 7.12.2026)
`moter://mote/<id>` åpner møtet rett.
Brev åpner Møter med denne lenka etter å ha lagt en protokoll fra Google Disk inn. Møter bytter til Møter-fanen, viser boblen «Claude leser dokumentet …» nederst til Claude har funnet møtet (opptil 3 min), og åpner så møtet. Gjelder iPhone og Mac (Mac fikk `moter`-skjemaet i `MoteMacInfo.plist`). Artefakten har ingen app-lenker, så den har ikke dette.

## Saken: tekst delt i linjer og tabeller som liste (Tor 9.12.2026, valg A)
- «Kort fortalt» og «Forslag til vedtak» vises med én setning per linje (skillestrek mellom). «Forslag:» får eget lite indigo-merke og egen linje. Korte «Etikett: verdi» (etikett ≤ 20 tegn) blir en rad med etiketten grå til venstre og verdien til høyre. (`OppdeltTekst` i `Felles.swift`, `delTekst` i artefakten.)
- Markdown-tabeller i saksframstillingen vises som liste i Innstillinger-stil: første kolonne til venstre, siste til høyre, kolonnene imellom som grå linje under («Antall: 38»). Rader som starter med «…» skrives helt ut med raden over. (`TabellListe`, `medTabeller` i artefakten.)

## Mac: møtesiden «Magasin» og fokus (Tor 10.12.2026, skisse A1)
Tor ba om et sprekere og mer visuelt Mac-design og valgte skisse A1. Han godtok at det bryter med reglene om systemlister og «samme skjermer på iPhone og Mac». iPhone og artefakten får en tilpasset utgave i neste runde, når Tor er fornøyd med Mac.
- **Fokus:** Åpner du et møte, skjules møtelista og møtet fyller vinduet. «Alle møter» (⌘[) oppe til venstre går tilbake. Knapperaden Møter / Ta stilling / Spør / Søk vises bare i møtelista.
- **Toppen:** mørk indigo (#3C3489) med dagen som stort tall i serif, ukedag, dato og organ i små versaler, tittelen i serif, brikker for tid (med nedtelling i dag), sted og «Pågår nå», og en hvit «Ta opp møtet»-knapp (rød med tid mens opptaket pågår).
- **Ingress:** sammendraget i serif, «Forrige møte …» med «Åpne forrige møte» under. Til høyre en gul boks «Du må ta stilling: N saker» (grønn «Klar til møtet» når alt er tatt stilling til).
- **Sakene:** saker som skal vedtas, får store indigo-kort med nummeret i serif, merker (klokkeslett, Ny, Endret, «Du er for»), forslag til vedtak, standpunktknapper rett på kortet og «Hjelp meg ta stilling». Andre saker (orienteringer, rutine, avgjorte) er små grå kort i rutenett. Klikk på tittel eller pil åpner saken.
- Under: opptak, mine notater og dokumenter som før.
- Designvelgeren (palett-knappen) har bare Magasin og Klassisk liste. Prøveordningen fra 3.12 (Tidslinje, Kalenderdag, Nå-fokus) er erstattet. Koden ligger i `MoteMagasin.swift`.

## Møtelista: dagen øverst (Tor 10.12.2026, iPhone og Mac)
Rekkefølgen er Pågår nå → I dag → kommende måneder → Venter på ny dato → Nylig. Utsatte og nylig avholdte møter står ikke lenger øverst.

## Skriv sakslista selv (Tor 10.12.2026, iPhone og Mac)
Har møtet ingen saksliste, står et skrivefelt der sakslista ellers ville stått: Tor skriver løst, og «Lag sakslista av det jeg skrev» sender teksten til Edge-funksjonen `mote-saksliste` (Haiku, noen øre). Den lager ordentlige saker (tittel, type, kort sammendrag) i `mote_saker` og legger råteksten under «Sakslista du skrev» i møtets notater. Utkastet lagres mens han skriver. Har møtet saker fra før, står «Skriv flere saker selv» under sakene. Felles visning: `SkrivSaksliste.swift`. Artefakten mangler dette til runde 2.

## Notater blir hovedpunkter (Tor 10.12.2026, Mac Magasin)
Skriver Tor notater i stedet for å ta opp, lager Claude (edge `mote-notatpunkter`, Haiku) ryddige hovedpunkter 20 s etter at han slutter å skrive (og når han går ut av møtet). Punktene vises først under «Hovedpunkter fra notatene dine», med saken de hører til i grått over. Notatene hans ligger urørt under «Mine notater (det du skrev)», sammenfoldet. Lagres i `mote_moter.notat_punkter` med notatet de ble laget av, så de bare lages på nytt når notatet er endret. Mens møtet pågår står notatene over sakene. Visning: `MoteNotater` i `SkrivSaksliste.swift`. iPhone, klassisk visning og artefakten får det i runde 2.

## Opptak: live-tekst og tydelig taletjeneste (Tor 10.12.2026, iPhone og Mac)
Tor fikk ingen tekst mens han tok opp (Gemini skriver først når en 30-sekunders bit er ferdig) og så ikke hvilken tjeneste som var valgt. Nå:
- **Live-tekst:** Apples talegjenkjenning på enheten (`LiveTale.swift`) skriver fortløpende mens opptaket går, grått og i kursiv med grønt «Live»-merke nederst i transkripsjonen. Når den ferdige teksten for tiden kommer, tas live-teksten bort.
- **Seksjonen «Tekst» øverst i opptaket:** «Live-tekst: Apple på Macen · skriver nå» og «Ferdig tekst: <tjeneste>» med velgeren rett der (flyttet fra «Mer»).
- Hver tekstbit har et lite merke med tjenesten som skrev den (`OpptakBit.kilde`).

## Mac: saken folder seg ut på møtesiden (Tor 10.12.2026, skisse A)
Tor syntes saken i eget vindu (ark) var kjedelig og vanskelig å lese. Nå folder kortet seg ut der det står i Magasin: stort nummer og tittel i serif, standpunktknapper, og to kolonner. Til venstre står «Kort fortalt» i serif, forslaget med indigo strek, vedtaket, «Fra opptaket» som tidslinje (tidspunktet åpner transkripsjonen), «Hele transkripsjonen» og «Saksframstilling». Til høyre står Mine notater (stort felt), dokumenter med «Legg til vedlegg», opptaksknappen og «Spør om saken». «Lukk saken» (Esc) folder den sammen. Små kort viser det første som ble sagt.
- **«Det som ble sagt»:** egen del på møtesiden med referatpunktene per sak og referatet av hele møtet.
- **Notatene** står alltid rett under ingressen, og feltet er større.
- Artefakten gjør det samme.

## Mac: opptaket på møtesiden (Tor 10.12.2026, skisse A – «prøv A, selv om jeg er usikker»)
«Ta opp møtet» i toppen starter opptaket rett på møtesiden. Mens det går, ligger en rød stripe fast under verktøylinja: klokke, «Vi er her: <sak>» (meny), «<navn> snakker» (meny, «Legg til navn»), «Live: Apple · Ferdig: <tjeneste>» (meny) og «Stopp opptaket». Under toppen står «Det som sies nå» (de siste linjene, live-teksten i kursiv) og «Mitt notat» (Enter legger notatet ved det som sies nå). «Hele transkripsjonen» åpner opptaksarket som før. Artefakten gjør det samme (live fra Claudes diktering). Tor var usikker – vurder B (panel til høyre) hvis han ikke liker det.

## Saken: forslagene og «Nytt siden sist» (Tor 10.12.2026, skisse «A+B»)
Tor fant sak 54/26 tom og «Nytt innspill fra AU 9.12» uten innhold: «Det er dårlig design. Ikke to separate lister og en wall of text.» Han valgte en blanding av A (detaljer som åpnes på stedet) og B (farger og lesbart).
- **Forslagene** (`mote_saker.oversikt`, laget av Claude): tellingen øverst («17 vedtas · 17 avvises · 1 åpent» i grønt/rødt/oransje), så én seksjon per tema. Hver rad har en farget prikk for innstillingen, en kort tittel som sier hva forslaget går ut på, og «hvem · nummer». Trykk folder raden ut der den står (systemets `DisclosureGroup`): begrunnelsen i en farget boks, «Ny tekst» ordrett og «Vis i originalen, side N».
- **Nytt siden sist:** hver linje sier hva det er og hvem som sendte det, og folder seg ut med sammendraget og «Vis originalen». Ikke lenger en egen dokumentliste man må lete i.
- Originalen åpnes med samme knapp overalt (`DokumentApner` i `Felles.swift`, også brukt av `DokumentRad`).
- Mac Magasin: samme rader i venstre kolonne i den utfoldede saken. Artefakten: `forslagHtml` og `nyttHtml`.
- Koden: `SakForslag.swift`.

## Saken, møtet og programmet: det viktigste øverst (12.12.2026 – Tor: «kjør på, kan angres»)
Tor: «poenget med møterappen er sakslisten og notater i hver sak». Bygget uten skisserunde; kan angres (se `design/ENDRINGSLOGG.md`).
- **Saken (iPhone og Mac-arket, `SakView`):** øverst sakstittelen i full lengde (ikke lenger som undertittel i navigasjonslinja, der den ble kuttet). Så «Mitt standpunkt» som korte knapper For / Mot / Endring / Usikker / Avstår (trykk på den valgte en gang til fjerner standpunktet; erstatter menyen) med «Hjelp meg ta stilling», så «Mine notater», så «Dokumenter til saken» med de korte knappene «Legg til» og «Skann papir» på én rad. Resten står under i samme rekkefølge som før. Mac Magasin er ikke endret (den var forbildet).
- **Møtet (`MoteView`):** øverst én linje «tid · sted · ta stilling: 3 av 7 gjenstår» (og «N saker er nye eller endret» under den), så sakslista. «Ta opp møtet», «Sammendrag», «Forrige møte i …», «Mine notater» og «Dokumenter» står under sakslista. Et opptak som pågår, står fortsatt over sakslista. «Endre program og saker» er egen knapp øverst i søylen (verktøylinja på Mac), ikke lenger i «Mer».
- **Program og saker:** ingen Avbryt/Lagre. Hver endring lagres av seg selv (ett sekund etter siste endring, og når arket lukkes); arket har bare «Ferdig». Hvert programpunkt har en synlig søppelbøtte («Ta bort punktet») i tillegg til sveip, med angre-boblen «Punktet er tatt bort». Saker uten nummer kan knyttes til et programpunkt fra 12.12.2026 (iPhone 0.8.28 / Mac 0.4.26): programmet lagrer da sak-id i stedet for nummer (se nederst).
- **Artefakten:** den klassiske saken har samme rekkefølge (standpunkt, notater, dokumenter først). Programarket der har fortsatt Avbryt/Lagre, og møtesiden er ikke flyttet om.

## Del og skriv ut notatene (funksjonsgjennomgangen 12.12.2026, iPhone 0.8.24 / Mac 0.4.22)
- **Møtets «Mer»-meny** (iPhone og Mac klassisk liste): «Del notatene mine» (systemets delingsark) og «Skriv ut sakslista med notater» (systemets utskriftsdialog). Står bare der når møtet har et notat, eller en sak har standpunkt eller notat.
- **Mac, Arkiv-menyen:** «Del notatene mine» og «Skriv ut sakslista med notater» (⌘P). Gjelder møtet som er åpent, også i Magasin (som ikke har noen «Mer»-meny – ikke lag den uten skisse).
- **Innholdet:** møtetittel og dato, møtenotatet, og hver sak som har standpunkt eller notat: «Sak 54/26: Tittel» (bare tittelen når saken ikke har nummer – en sak uten nummer får aldri et nummer), standpunktet og notatet. Delingen er ren tekst uten markdown-tegn; utskriften beholder fet, kursiv og understrek.
- **I saken:** liten deleknapp til høyre i overskriften «Mine notater» (`DelSakKnapp`), som deler den ene saken. Vises når saken har standpunkt eller notat. Også i Mac-lista og Magasin.
- **Artefakten:** «Del notatene mine» ved «Endre program og saker», og deleknappen i saken. Bruker telefonens delingsark der det finnes, ellers kopieres teksten. Utskrift finnes ikke der.
- Koden: `DelNotater.swift`. Mac-appen har fått rettigheten `com.apple.security.print`.

## Skisse 7, 4 og 12 (funksjonsgjennomgangen 12.12.2026, iPhone 0.8.25 / Mac 0.4.23)
- **Skisse 7 valgt av Tor 12.12.2026 (med merknaden «arkiver i stedet for slett»): «Endre møtet».** Nytt valg nederst i møtets prikke-meny (iPhone, Mac klassisk liste og Magasin). Det åpner samme ark som «Nytt møte» (`NyttMoteArk(endre:)`), fylt ut med Tittel, Organ, Tid og Sted. Hver endring lagres av seg selv (ett sekund etter siste endring, og når arket lukkes); arket har bare «Ferdig». En tom tittel lagres ikke. Nederst: «Arkiver møtet» – aldri slett. Et arkivert møte (`mote_moter.arkivert`, tidspunkt) går ut av møtelista, «Ta stilling» og «Forrige møte», men sakene, notatene, standpunktene, dokumentene og opptakene er urørt og gir treff i søk. Etter arkivering: tilbake til møtelista med angre-boblen «Møtet er arkivert · Angre». Nederst i møtelista står raden «Arkiverte møter (N)» bare når det finnes noen (også i «Vis»-menyen); den viser dem med «Hent tilbake». Et arkivert møte som er åpnet (fra søk eller arkivlista), har «Hent møtet tilbake fra arkivet» i prikke-menyen. Artefakten gjør det samme.
- **Skisse 4 valgt av Tor 12.12.2026: verktøylinja i Magasin (Mac).** «Legg til dokument» (binders) åpner filvelgeren – samme opplasting som den klassiske lista og som å dra filer inn. Prikke-menyen (`ellipsis.circle`, «Flere valg») har de samme valgene som den klassiske lista: lag sammendrag på nytt, ferdig forberedt, utsatt / ny dato, åpne kilden, del notatene mine, skriv ut sakslista med notater og «Endre møtet». Menyen er én felles visning, `MoteFlereValg` i `MoteView.swift` – lag aldri en egen meny for Magasin. «Dokumenter» vises også når den er tom, med teksten «Dra filer hit, eller trykk Legg til dokument».
- **Aldri teksten «Mer» (Tor 12.12.2026):** menyene i møtet og i opptaket heter «Flere valg» og vises som tre prikker. Der denne fila skriver «Mer»-menyen lenger opp, menes prikke-menyen.
- **Skisse 12 valgt av Tor 12.12.2026: søk som finner alt.** Søk-fanen deler treffene i seksjoner: «Møter» (tittel og organ – åpner møtet), «Saker» (som før), «Mine notater» (utdrag fra notatene på sak og møte – åpner saken eller møtet), «Dokumenter» (filnavn og utdrag – åpner originalen med `DokumentApner`) og «Opptak og referat» (utdrag – åpner opptaket). Arkiverte møter gir fortsatt treff og er merket «arkivert». Sakene kommer fra `mote_sok`, resten fra SQL-funksjonen `mote_sok_mer` (security invoker, så radtilgangen gjelder). Møtelista har systemets søkefelt (`.searchable`) som filtrerer på tittel og organ: på iPhone ligger det skjult over lista til du drar ned, på Mac står det øverst i sidemenyen. Mac: ⌘F («Finn» i Vis-menyen) setter markøren i søkefeltet i møtelista; i Søk-fanen i feltet der; er et møte åpent, åpnes Søk-fanen. Artefakten har de samme seksjonene.

## Saker uten nummer i programmet (feiljakt b30-10, 12.12.2026, iPhone 0.8.28 / Mac 0.4.26)
- «Velg saker» i «Program og saker»: saker uten nummer er ikke lenger grået ut. Programpunktet lagrer saksnummeret, og sak-id når saken ikke har nummer (`Sak.punktnokkel` / `erPunktnokkel` i `Models.swift`). Menyknappen viser nummeret, eller tittelen for en sak uten nummer. Programmet i møtet (flettet sakliste, Magasin) finner saken på nummer eller id. Artefakten viser og beholder slike koblinger; tekstfeltet «Saker» der tar fortsatt bare nummer. Ingen endring i utseendet ellers.

## Bestilt av Tor 12.12.2026 – sletting av opptak med angre-boble (iPhone 0.8.29, Mac 0.4.27)
Tor valgte B i designdokumentet 12.12.2026 kl. 21.30: «Sletting av opptak: B – bare angre-boble» (feiljakt gj-b29-09).
- Sveip «Slett» på et opptak under «Andre opptak» tar det ut av lista med en gang, og «Opptaket er slettet · Angre» står i boblen nederst i 6 sekunder – samme mønster som når et dokument slettes. Ingen valgboks. Fullt sveip kan stå.
- Først når boblen er borte (eller appen går i bakgrunnen) settes opptaket slettet i skyen og lydfilene tas bort, så Angre henter tilbake opptak, transkripsjon og referat.
- Slettet uten nett: id-en huskes til serveren har bekreftet, så opptaket ikke kommer tilbake ved neste henting.
- Mac: boblen vises også over opptaksarket. Artefakten: knappen «Slett» (søppelbøtte) ved «Lagre»/«Kopier alt» sletter opptaket som vises, med samme angre-boble.

## Bestilt av Tor 12.12.2026 – klokkeslett i møtelista, eget felt for heldag (iPhone 0.8.30, Mac 0.4.28)
Tor 12.12.2026 kl. 21.52: «OK til tidspunkter i Møter-appen», etter skissen der et møte kl. 12:00 viser «Styret · kl. 12:00» og en juleavslutning uten tid viser bare «Styret» (feiljakt gj-b29-10).
- Ny kolonne `mote_moter.heldag` (boolean). Før var «kl. 12:00» et tegn på heldag, så ekte møter kl. 12 mistet klokkeslettet.
- Møtelista: heldagsmøte → bare organet. Ellers «organ · kl. HH:MM», også kl. 12. Samme i iPhone, Mac og artefakten (artefakten viste før «organ · HH:MM» uten «kl.»).
- Toppen av møtet, deling og utskrift: heldagsmøter viser datoen uten klokkeslett; Magasin-brikken viser «Hele dagen».
- «Nytt møte» / «Endre møtet»: bryteren «Hele dagen» over datofeltet, som i Kalender. På viser den bare datoen, og møtet lagres kl. 12:00 med `heldag = true`. Artefakten har samme bryter i begge skjemaene.
- Edge-funksjonen `mote`: møter fra dokumenter med bare dato blir heldag; møter laget når en sak sendes videre til en dato, blir heldag (før kl. 09:00).
- Eksisterende møter kl. 12:00 uten sluttid ble satt til heldag (ser ut som før); de med sluttid (kalenderinvitasjoner, regionråd 12–15) viser nå «kl. 12:00».

## Hovedpunkter og «Det som ble sagt» også på iPhone (skisse 2026-12-12-gj-38, Ja i Skisser til valg 13.12.2026, iPhone 0.8.35 / Mac 0.4.33)
- **Mine notater** på iPhone-møtesiden er nå den delte visningen `MoteNotater` (samme som Magasin på Mac): «Hovedpunkter fra notatene dine» øverst når Claude har laget dem, «Mine notater (det du skrev)» sammenfoldet under. Uten hovedpunkter står notatfeltet åpent som før. Lagres av seg selv (1 s), hovedpunktene lages etter 20 s uten skriving eller når du går ut av møtet.
- **«Det som ble sagt»** står rett under sakslista (før «Ta opp møtet»), bare når det finnes referat: referatet av hele møtet, og én rad per sak med referat (nummer i indigo + tittel) som foldes ut (`DisclosureGroup`) til opptil fire referatpunkter med tidspunkt og «Åpne saken». Tidspunktet åpner transkripsjonen der det ble sagt. Samme innhold som Magasinets «Det som ble sagt»; `ReferatTidslinje` er delt.
- Ikke med (venter): den mørke indigo-toppen og den røde opptakstripa. Mac er uendret; søylen er uendret.


## Politikk (bestilt av Tor 14.12.2026, skisse valgt: «ja bygg Politikk», bygget 14.12.2026)
Tor sender inn artikler og innlegg om politiske temaer (KI, kjernekraft …) og vil ha dem for hånden når han tar avgjørelser i møtene.
- **Ny fane «Politikk»** (`PolitikkView.swift`) mellom Ta stilling og Spør, symbol `flag`. Fire faner + søk, som designreglene tillater.
- **Forsiden:** «Temaene dine» (linja di som forhåndsvisning, antall kilder og spørsmål), «Nytt tema», «Sist lagt inn». «Ny kilde» er lag-ny-knappen nederst i søylen.
- **Ny kilde** (ark): lim inn lenke, velg fil (PDF/bilde) eller skann papir; «Hva mener du?» med fire korte knapper (Enig / Delvis / Usikker / Uenig) og et tekstfelt. Avbryt lagrer ikke. Teksten leses av på enheten (PDFKit), bilder krympes til høyst 1600 px JPEG (`Komprimering.bilde`). Claude lager tittel, sammendrag, punkter, fakta og tema i timekjøringen (instruks-time 4c).
- **Temaet:** «Din linje» (NotatFelt, autolagring – bare Tor skriver her, Claude aldri), «Hjelp meg forme linja» (KI-arket, samtalene lagres per tema), «Ta stilling til (N)» med de fire knappene, «Kilder», «Brukt i møter» (databasefunksjonen `politikk_saker`, søkeord per tema).
- **Kilden:** tittel, ingress og byline; din holdning; Mine ord; Mine notater; Kort fortalt; Punktene (trykk = meny med din mening om punktet); Verdt å vite (fakta, egeninteresser); Hele teksten; Originalen (Kvikkvisning, samme henting som dokumentene, `Store.apneFil`) eller «Legg til originalen»; Åpne artikkelen på nett; Tema (huk av).
- **I saken:** seksjonen «Din politikk» rett under Mitt standpunkt når saken treffer et tema (`politikk_for_sak`). «Hjelp meg ta stilling» og «Spør» får linja og kildene med (edge `mote`, `politikk_kontekst`).
- **Feil:** banner øverst med tjenesten og «Prøv igjen», ingen popup.
- **Artefakten:** samme fane med temaer, kilder, linja, spørsmålene og «Brukt i møter»; ny kilde bare som lenke (filer og skanning i appen); originalen kan ikke åpnes der.

## Bestilt av Tor 16.12.2026 – «Det som ble sagt» viser hele referatet
Tor syntes det var tungvint at referatet bare lå i opptaksvinduet (undermeny under undermeny), og at «Det som ble sagt» bare viste KORT SAMMENDRAG. Valgte skissa «Bygg denne».
- «Det som ble sagt» viser hele referatet av møtet (`HeleReferatet`, felles for Mac og iPhone; `heleReferatet()` i artefakten): KORT SAMMENDRAG som ingress i serif, så HOVEDPUNKTER med indigo strek til venstre, BESLUTNINGER med grønn hake, OPPGAVER med navnet i indigo, UAVKLART / TIL NESTE MØTE. «Hode: resten» vises med hodet i fet.
- Mac og artefakten: BESLUTNINGER og OPPGAVER står side om side. iPhone: alt under hverandre.
- Deler som bare sier «Ingen …» (f.eks. MINE NOTATER uten notater) vises ikke.
- Mac Magasin: «Ingen sammendrag ennå.» vises ikke når møtet har et referat.
- Kortene per sak (referatpunkter med tidspunkt) står under, som før.

## FORSLAG 20.12.2026 – varsler og lesing uten nett (grenen forslag/moter-varsler, ikke vedtatt)
- Varsel 15 minutter før et møte starter (ikke heldagsmøter), planlagt lokalt for møter de neste 14 dagene.
- Varsel «Nytt sakspapir» / «N nye sakspapirer» med møtet som undertittel og filnavnene, når en henting finner nye
  dokumenter til et kommende møte. De nye lastes ned med en gang, så de kan leses uten nett.
- Trykk på varselet åpner møtet. Av/på: seksjonen «Varsler» i Innstillinger (to brytere), lik på iPhone og Mac.
## FORSLAG 20.12.2026 – Magasin på iPhone (grenen forslag/moter-magasin-iphone, ikke vedtatt)
- Innstillinger → Utseende → «Møtesiden: Klassisk liste / Magasin». Standard Klassisk, så ingenting endres før Tor velger.
- Magasin på iPhone: møtesiden starter med den mørke indigo toppen fra Mac – dagen i stor serif, overlinja
  («MANDAG 15. FEBRUAR · STYRET»), tittelen i serif, brikker for tid («17:00 · om 3 t»), sted og «Pågår nå» (brytes til
  ny linje, aldri kuttet), og boksen «DU MÅ TA STILLING · 3 saker av 7» / «KLAR TIL MØTET».
- Mens opptaket går: den røde stripa rett under toppen med klokka, «Åpne opptaket ›» og «Vi er her»-menyen.
  Ingen Stopp i stripa (Stopp står øverst i opptaket med bekreftelse, som før).
- Alt under toppen (sakslista, Det som ble sagt, notater, dokumenter) er de samme radene som i Klassisk.
## FORSLAG 20.12.2026 – varsler og lesing uten nett (grenen forslag/moter-varsler, ikke vedtatt)
- Varsel 15 minutter før et møte starter (ikke heldagsmøter), planlagt lokalt for møter de neste 14 dagene.
- Varsel «Nytt sakspapir» / «N nye sakspapirer» med møtet som undertittel og filnavnene, når en henting finner nye
  dokumenter til et kommende møte. De nye lastes ned med en gang, så de kan leses uten nett.
- Trykk på varselet åpner møtet. Av/på: seksjonen «Varsler» i Innstillinger (to brytere), lik på iPhone og Mac.

## Varsler, widget, Snarveier, Spotlight og markering (Tor 20.12.2026)
Tor sa ja til grenene forslag/moter-varsler og forslag/moter-magasin-iphone (Magasin gjemt bak en innstilling, av som standard) og ba om widget med neste møte, Snarveier og Spotlight, og markering i PDF – likt på iPhone og Mac der det passer. Widgeten og markeringen er bare på iPhone foreløpig.
- Varsel 15 min før møtet og ved nye sakspapirer (brytere i Innstillinger, `Varsler.swift`).
- Widget «Neste møte» på iPhone: liten, middels, stor og låseskjerm (`MoteWidgets/`, data i delt nøkkelring `…mote.widget`).
- Snarveier «Neste møte» og «Åpne møte», og møtene i Spotlight – iPhone og Mac (`Snarveier.swift`).
- Markering i PDF og bilder med Apples markeringsverktøy i forhåndsvisningen på iPhone; lastes opp over originalen (`Markering.swift`).
- Magasin på iPhone er av som standard og slås på i Innstillinger (`MoteMagasinTelefon.swift`).
## Designgjennomgang 20.12.2026 – rettet (ctx designgj-moter)
Feilpopupene ble feilbanner øverst, «Legg til dokument» ble én felles funksjon, iPhone fikk Innstillinger bak tannhjul (samme side som Mac), synlig søppelbøtte på dokumentrader, ingen kutt med ellipse (brikker brytes, saksnummer krymper). Artefakten fikk samme feilbanner for opplasting.


## Kodegjennomgangen 21.12.2026 (gk-retting-2026-12-21)
- ALLE feil i appen går til banneret (`Store.feil` og `OpptakStore.feil` viser det selv) – ingen rød tekst i skjermene.
- Logg ut spør bare når noe ikke er sendt («Logg ut når de er sendt» / «Logg ut og kast N endringer» / Avbryt, skissevalg 1 A).
- KI-venting: `KIVenter` (spinnende ring i indigo), svaret spretter inn (`kiSvarInn`); artefakten `kiVent`.
- Fanen og møtet huskes (`SceneStorage`). Dokumenter i saken har søppelbøtte.
- Opptak: synlig søppelbøtte på hver rad i «Andre opptak»; Stopp i den røde stripa (Mac Magasin) har samme bekreftelse; referatet vises oppdelt (`HeleReferatet`) også i opptaket; transkripsjonen følger bunnen bare når Tor alt står nederst. `NesteMoter` (widgeten) ligger nå én gang i `mote-ios/MoteDelt/` (mappa er med i app, widget og Mac).

## Like utgaver, og to opptak av samme sak (22.12.2026, iPhone 0.8.60 / Mac 0.4.57)
Bygget etter den faste regelen om at alle utgaver av en app skal ha de samme funksjonene (Tor 2.12.2026, `CLAUDE.md`). Ikke noe Tor har godkjent særskilt: funksjonene fantes alt i en annen utgave.
- **Markering i PDF på Mac:** et klikk på dokumentet åpner Kvikkvisning som før. Blyanten på raden åpner PDF-en i et ark med Marker (⌃⌘H), Understrek (⌃⌘U), tekst som settes inn der du klikker, og Angre (⌘Z). Lagres av seg selv over originalen, som på iPhone, og «Angre» står i boblen når arket er lukket. Bilder kan bare markeres på iPhone. Kode: `MarkeringMac.swift`, opplastingen er felles (`MarkeringLager`). Er dokumentet markert på en annen enhet imens, skrives det aldri over: markeringene herfra legges i et eget dokument ved siden av, og banneret sier fra (0.8.61 / 0.4.58).
- **Artefakten:** «Ferdig forberedt» og «Lag sammendrag på nytt» står i knapperaden øverst i møtet. «Spør om møtet» står over Dokumenter, med de samme forslagene og samtalene som i appene. «Merk som lest/ulest» står ved «Stryk saken»; en sak som åpnes, blir lest, og merkene Ny/Endret vises bare på uleste saker, som i appene. Filteret i møtelista har «Alt i NLF» og hvert organ under sin hovedkategori.
- **To opptak av samme sak (alle utgavene):** før erstattet referatet fra det siste opptaket det første. Nå ligger de andre i `mote_saker.referat.tidligere`. I saken står hvert referat ved sitt opptak; i Magasin og «Det som ble sagt» står overskriften og når det ble tatt opp over hvert referat. Med bare ett opptak ser alt ut som før. Det som ble skrevet over før 22.12.2026, kommer ikke tilbake av seg selv.

## Appen åpner der han sto i møtet (22.12.2026, iPhone 0.8.62 / Mac 0.4.59, feiljakt yt-mote-3)
Regelen er Tors: «aldri bytt hvor på en side jeg ser når appen åpner» (13.12.2026). Har iOS kastet appen ut av minnet, åpnes møtet han sto i, på det samme stedet i lista (`Rullested.swift`). Stedet settes før lista tegnes første gang; går ikke det, åpner møtet på toppen – lista flyttes aldri mens han ser på. Gjelder den første åpningen etter oppstart; åpner han et møte selv, begynner det på toppen som før. Mac: Magasin. Ikke Klassisk liste på Mac, og ikke artefakten (den åpner på møtelista). Var han inne i en sak, åpnes møtet der saken står i lista.

## Notater flettes mellom enhetene (Tor 26.12.2026)
Tor: «Møter skal synke. Ny tekst skal begge legges til, sletting eller endring av tekst skal synke.» Ingenting synlig er endret.
- Hver lagring av et fritekstfelt (notat på sak og møte, «Din linje», «Mine ord» og notater på en kilde) sender teksten den bygde på sammen med den nye, og databasen fletter linje for linje (`mote_flett_tekst`, `supabase/migrasjoner/2026-12-26-mote-flett-tekst*.sql`). Likt i iPhone, Mac og artefakten, fordi flettingen gjøres ett sted.
- Ny tekst på begge enhetene blir med. Slettet eller endret på den ene og urørt på den andre: slettingen eller endringen gjelder, og slettet tekst kommer aldri tilbake. Samme linje endret ulikt på begge: begge linjene står under hverandre. Ingen dialogboks.
- Det flettede svaret vises bare når han ikke har skrevet mer imens. Skriver han, står teksten og markøren i ro; det nye kommer inn ved neste lagring eller henting. Artefakten bytter aldri teksten i feltet markøren står i.
- Eldre appversjoner lagrer som før (siste vinner) til de er oppdatert.
- Prøver: `supabase/tester/mote/flett_test.sql`, `tester/nett/mote_flett_test.mjs`, `MoteKoTester` i `tester/Tester/Mote/MoteTester.swift`.
