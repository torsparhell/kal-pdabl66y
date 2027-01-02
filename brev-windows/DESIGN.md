# Design – Brev for Windows

> Les først `design/TORS-SMAK.md`, `brev-ios/DESIGN.md` («GJELDER NÅ») og app-reglene (`config chat-apper`).
> Denne fila har beslutningene bare for Windows-utgaven. Før endringer i `design/ENDRINGSLOGG.md`.

## GJELDER NÅ
- **Ekte Windows-app** (C#, WinUI 3), ikke nettapp. Windows' egne komponenter og vindusramme, mørk Spark-grå (eller lys, sol/måne-knappen) og Brevs blå (`#2172F2`).
- **På skrivebord og et annet OS kan designet avvike litt** (Tor 12.12.2026): funksjonene er de samme som på Mac, men Windows-vaner går foran Apple-vaner der de kolliderer (Ctrl i stedet for ⌘, høyreklikk-menyer, vindusknappene til høyre).
- **To design, Magasin er standard** (Tor 20.12.2026, skisse godkjent): Magasin (ingen venstremeny, mørkeblå topp, postkassen i serif som meny, lista alltid til venstre og e-posten til høyre, 26.12) eller Klassisk. Bryter i Innstillinger → Generelt. Detaljer: «Magasin på Windows» nederst.
- **Klassisk – tre kolonner** som Brev Mac (Tor sa ja til skissen 12.12.2026): postkasser · liste · e-post.
  - Venstre: «Ny e-post» (blå) øverst, Innboks, Festet, Utsatt, Sendt, Kladd, Utboks (bare når noe venter), Arkiv, så Kontoer. Nederst: oppdateringsknappen og Innstillinger.
  - Midten: søkefelt øverst, rader med rund avatar, navn, emne, én linje forhåndsvisning, tid og binders ved vedlegg.
  - Høyre: knapperad øverst – Arkiver, Svar (blå, med pil for «Svar alle» når flere fikk e-posten), Videresend, Slett, og tre prikker for resten. Kompakt hode med navnebobler. Vedlegg som kort. Flere e-poster i samme samtale står som kort (eldst øverst), med «Svar / Svar alle / Videresend» under det nyeste.
- **Skrivevinduet er et eget vindu** (som Brev Mac): Send (blå, med tekst) står alltid først i knapperaden, så Legg ved og formatering (fet, kursiv, punktliste, nummerert liste, lenke); Forkast er søppelbøtta til høyre. Fra (bare med flere kontoer; svar går fra kontoen e-posten kom til), Til, Kopi og Blindkopi med navnebobler og forslag, emnet stort uten etikett. Vedlegg som foldbar liste over teksten (22.12; binders, Ctrl+Shift+A eller dra filer inn). Knappen «Sending» ved Legg ved (22.12). Sitatet foldet til én linje «Vis sitert tekst», med «Fjern sitat». Signaturen (Innstillinger → Kontoer) står over sitatet.
- **Kladdene lagres av seg selv** 1,5 sekunder etter at du sluttet å skrive. X lukker og legger kladden i Kladd; ingen «Avbryt». Åpnes aldri av seg selv ved oppstart (Tor 22.12.2026). Forkast sletter med en gang, med «Angre» i bobla.
- **Send med angre:** vinduet lukkes med en gang, og bobla «Sender · Angre» står i 6 sekunder (6/10/20/30 i Generelt). Uten nett: Utboks, prøves hvert minutt. Andre feil: kladden åpnes igjen og feilen står i banneret. «Vedlagt» uten vedlegg gir en gul linje under knapperaden med «Send likevel» og «Legg ved» – ingen boks.
- **Tor 26.12.2026:** én rad per samtale; Arkiver, Slett og Flytt åpner ingen ny e-post; ingen lyd ved sending; svart skrift blir lys; lys og mørk modus; PDF i eget vindu, aldri i nettleseren. Se «Rettet» og «Bygget 26.12.2026» nederst.
- **Lista flytter seg aldri av seg selv** (Tor 13.12.2026: «aldri aldri aldri bytt hvor på en side jeg ser når appen åpner»): henting og ny e-post holder e-posten øverst på plass, hver postkasse husker plassen sin. **Åpner alltid i Innboks** (Tor 22.12.2026), der den sto.
- **X skjuler i kurven**; høyreklikk ikonet → «Avslutt Brev» (Tor 19.12).
- **Oppdatering som i Chrome:** den blå knappen «Start på nytt for å oppgradere» nederst til venstre vises bare når en ny versjon er lastet ned. Ingen bokser, ingen spørsmål. Ligger den nedlastet når Brev åpnes, legges den inn stille før vinduet vises (2.1.2027).
- **Angre-boble** nederst etter Arkiver, Slett og Flytt (Ctrl+Z). Ingen bekreftelsesbokser.
- **Innlogging** spørres midt i vinduet ved første oppstart. Har kontoen kode-app: «Skriv koden» i samme skjema (29.12.2026, nederst). Mangler en innlogging senere: fast linje nederst i venstre kolonne.
- **Kontosynk** (Tor 16.12.2026): «Hent kontoene dine» ved første oppstart. Hele punktet ordrett: «Kontosynk – hele punktet» nederst.
- **Stemmeknappen (Tor 16.12.2026, skisse godkjent):** blå rund mikrofon ytterst til høyre i knapperaden i leseren (Ctrl+M). Trykk og snakk; Brev stopper når du tar en pause (trykk igjen = stopp). Bobla nederst viser hva som skjer, med Avbryt. Korte kommandoer («arkiver», «slett», «neste», «lag gjøremål») gjøres med en gang med Angre; alt annet blir et svar fra Claude som åpner i skrivevinduet – sendes aldri av seg selv. Skrivevinduet har samme mikrofon til høyre («gjør det kortere»). Talen gjenkjennes på PC-en (NB-Whisper medium, 0,5 GB, lastes ned første gang).
- **Sveip med to fingre** på styreflaten arkiverer, som på Mac. Handlingene har alltid synlig knapp i tillegg.
- **Arkiver-knapp på hver rad i lista** (Tor 18.12.2026: på Windows sveiper han ikke og bruker ikke tastatur, og musa skal flyttes kort). Gjelder bare Windows – på iPhone/Mac er sveip nok (design/IOS-DESIGNREGLER.md, «Unntak: e-postlista i Brev»).
- **Samme e-post i flere kontoer** (Tor 18.12.2026, som iPhone/Mac): en konto kan skjule dubletter (`hideInbox`, bryteren «Vis alt fra innboksen» under Kontoer i Innstillinger). Kopien vises da ikke i Innboks og Festet, men står i kontoens egen innboks. Arkiver, slett, lest og festet gjøres på alle kopiene; Angre tar dem tilbake. Bryteren følger kontosynken (`brev_push_kontoer.skjul_innboks`); sparhell.no er satt til å skjule.
- **«✦ Hva gjør vi med denne?»** (Tor 18.12.2026, skisse godkjent): stor blå knapp rett under e-posten i leseren, med «Si noe» ved siden av; svaret kommer på samme sted, med «Sonnet»/«Haiku» og «Skjul». Hele punktet ordrett: seksjonen «Hva gjør vi med denne – hele punktet» nederst.
- **De ni tingene uten skisse (Tor 21.12.2026 kl. 23:41):** dra navnebobler, Sending, Utsett/Utsatt, Fiken-kort, invitasjon og møter, utkast-kort, bildevisning, foldbar vedleggsliste, egen menyrekkefølge, blå ✦. Valgene står i seksjonen «Ni ting uten skisse» nederst – Tor kan snu hver av dem.
- **Søk** (Tor 21.12.2026, uten skisse): «Søk i all e-post» – treff fra PC-en med en gang, serveren fyller på; linje med antall treff og «Alle mapper»; blå navnebobler foran feltet. Se «Søk og lokalt lager» nederst.
- **Aldri ellipser** i knapper, titler og navn. Forhåndsvisningen av e-postteksten kan kuttes, som i Mail.
- Rødt brukes ikke for ting Tor skal gjøre.
- **Feil vises i et banner øverst**, aldri i bokser (Tor 13.12.2026): hva som feilet, feilkoden, meldingen, «Prøv igjen», «Kopier feilteksten» og ×. Rolig mørk grå med rav-gult merke, ikke rødt. Høyst tre, nyeste øverst.
- **Brevs blå i stedet for Windows' aksentfarge** overalt (valgt postkasse, uleste-merket, «Legg til» o.l.), selv om Windows er satt til en annen farge.

## Lånt fra Spark for Windows (Tor 12.12.2026: «bare stjel det og pek på det senere»)
Lagt inn uten egen skisse. Tor kan si nei til hver av dem:
1. **Sammenleggbar venstrekolonne:** smal stripe med bare ikoner, eller full bredde med navn. Knapp øverst i kolonnen og tasten `/`. Valget huskes.
2. **Kommandosenter med Ctrl+K:** ett søkefelt midt i vinduet som finner handlinger (arkiver, svar, gå til mappe, ny e-post) og viser hurtigtasten ved siden av.
3. **«Hent ny e-post»-knapp** øverst i venstrekolonnen (og F5).
4. **Enkelttaster som i Spark** (samme som Brev Mac): E arkiver, Delete slett, R svar, A svar alle, F videresend, C ny, U lest/ulest, S fest, H utsett.
5. **Åpne i eget vindu:** dobbeltklikk på en e-post, og skrivevinduet er alltid et eget vindu (som Brev Mac).

Fra skjermbildene Tor sendte 12.12.2026 (Spark for skrivebord):
6. **Kontofarge som smal strek foran avsendernavnet** i lista, så han ser hvilken konto e-posten kom til. Samme farge ved kontoen i venstrekolonnen. Innboks kan foldes ut til én innboks per konto.
7. **Blå prikk til venstre på uleste rader**, og **datooverskrifter** i lista («I dag», «I går», så måned og år).
8. **Sveip viser farge og navn på handlingen** mens raden flyttes (oransje «Utsett», grønn «Arkiver», lilla «Flytt»), samme farger som på iPhone.
9. **Runde ikonknapper for resten av handlingene** i knapperaden over e-posten: Fest, Lest/ulest, Utsett og Flytt til mappe, med navnet når musa holdes over. Arkiver, Svar, Videresend og Slett beholder tekst (Tors regel om synlige knapper).
10. **Lukk e-posten med X eller Esc:** da fyller lista hele bredden med én linje per e-post (avsender · emne og forhåndsvisning · tid), som Sparks brede liste. Klikk på en rad åpner e-posten til høyre igjen.
11. **Hver e-post i en samtale er et eget kort** med eget hode, svar-pil og tre prikker, og «Svar / Videresend» under kortet (finnes alt i Brev Mac).
12. **Innstillinger som eget vindu** med kategoriene i en liste til venstre med fargede ikoner (Generelt, Kontoer, Utseende, Varsler, Sveip, Hurtigtaster).
13. **Mappene i venstrekolonnen kan foldes**, og «Filtre» (Brevs smarte filtre) står som egen gruppe, som Sparks smarte mapper.

Ikke lånt (kan komme senere hvis Tor vil – det er nye funksjoner, ikke bare utseende): «Nye avsendere» med Godta/Blokker øverst i innboksen, og at varsler og nyhetsbrev samles i egne grupper.

Ikke lånt: Sparks hjemskjerm med bakgrunnsbilde og klokke (pynt uten handling, bryter punkt 1 i `TORS-SMAK.md`).

## Historikk
- 12.12.2026: Første skisse (tre kolonner, oppdateringsknapp nederst til venstre) godkjent av Tor: «skissen ser bra ut og et bra sted å starte».
- 12.12.2026, steg 2 (hovedvinduet): tre kolonner bygget etter skissen – postkassene i Windows' egen `NavigationView` (Innboks med uleste og én innboks per konto, Festet, Sendt, Kladd, Arkiv, Kontoer med mappene), lista med datooverskrifter og leseren med WebView2. «Ny e-post», Svar og Videresend vises ikke før skrivingen kommer i steg 3 (ingen døde knapper); Utsatt og Filtre likeså. Lånt fra Spark, bygget nå: **1** (sammenleggbar venstrekolonne, knapp øverst og `/`, huskes), **3** (Hent ny e-post og F5), **4** delvis (E, Delete/#, U, S – R, A, F, C og H kommer med skriving og utsett), **6** (kontofarge-strek, innboks per konto), **7** (blå prikk, datooverskrifter), **8** delvis (sveip med grønn «Arkiver» bak raden – bare arkiver foreløpig), **9** delvis (runde knapper Fest, Lest/ulest og «…» med Flytt til mappe – Utsett senere), **10** (X/Esc gir bred liste med én linje per e-post), **12** (Innstillinger som eget vindu: Generelt, Kontoer, Hurtigtaster), **13** delvis (kontoene foldes ut til mappene sine; Filtre senere). Ikke bygget ennå: 2 (Ctrl+K), 5 (eget vindu), 11 (samtalekort). Valg tatt underveis: kontoer som ikke kunne hentes står som stille linje øverst i lista med «Prøv igjen»; mangler en konto innlogging eller passord, står «Logg inn: <konto>» fast nederst i venstre kolonne til det er ordnet; «Festet» viser festede e-poster i innboksene; søket leter i det som er hentet; e-post uten egen bakgrunn vises mørk, med egen bakgrunn på hvitt (som Spark).
- 13.12.2026, rettelser etter første beta (Tor så den på PC-en): Windows' aksentfarge (oransje hos Tor) er byttet ut med Brevs blå i hele appen; forhåndsvisningen i lista renses for markdown, lenker, HTML-tegn og fylltegn som på iPhone; «Legg til konto» foreslår `mail.<domene>` for både IMAP (993) og SMTP (465) for andre enn de kjente tilbyderne, og sertifikatfeil sier at servernavnet trolig er feil; feilboksen er byttet med feilbanneret øverst (Tors regel 13.12), og feilene lagres i Supabase (`app_feil`) så Claude finner dem; WebView2 som mangler, og kontolista som ikke kan leses, vises i banneret ved oppstart. Valg tatt underveis: banneret er mørk grå med rav-gult merke (ikke rødt, ikke blått, så det ikke ligner en knapp); samme tjeneste og kode erstatter den gamle raden i stedet for å stable like feil; feil i bakgrunnen som ikke stoppet noe (uobserverte oppgaver) går bare til loggen og Supabase, ikke banneret.
- 13.12.2026, steg 3 (skriving), bygget uten skisse fordi Tor sa «bygg ferdig» og var borte til neste kveld: skrivevinduet, kladder, sending med angre og Utboks, Svar/Svar alle/Videresend, og Spark-punktene **2** (Ctrl+K kommandosenter), **4** resten (R, A, F, C), **5** (dobbeltklikk åpner e-posten i eget vindu, med samme leser og knapper) og **11** (samtalen som kort). Valg tatt underveis: Send er første knapp i knapperaden (fast plass, Tors krav om synlig Send), «vedlagt»-linja står under knapperaden så Send aldri flytter seg; formateringen er bare fet, kursiv, understrek (Ctrl+U), lister og lenker – innlimt tekst mister fremmed skrift og farger, og innlimte filer og bilder blir vedlegg (ikke bilder inni teksten som på iPhone, kommer senere); signaturen redigeres bak knappen «Signatur» på kontoen og lagres når feltet lukkes; Kladd viser kladdene på PC-en og Kladd-mappa på serveren (en serverkladd som er åpnet her, står bare én gang, og slettes på serveren når den er sendt – Brev på Windows lagrer ikke kladder tilbake til serveren ennå); kortene i samtalen tar med svarene dine fra Sendt (de 40 nyeste per konto hentes i bakgrunnen); et sammenfoldet kort foldes ut ved klikk, og da foldes det andre sammen (ett åpent kort om gangen, så e-posten får hele høyden); lyden ved sendt e-post er Windows' egen varsellyd (fjernet 26.12.2026). «Svar» merker ikke e-posten som besvart ennå (motoren kan ikke sette \Answered). Kopi og blindkopi vises sammen med lenken «Kopi og blindkopi».

## Stemme (16.12.2026, Tor godkjente skissen)
- Innstillinger → Stemme: mikrofon (Windows' standard først), testmåler med grensestrek, følsomhet (Automatisk eller fast 1–10), pause før Brev slutter å lytte, Forsterk svak lyd.
- Liten pil til høyre for mikrofonknappen i leseren og skrivevinduet åpner samme mikrofonliste + «Innstillinger for stemme».
- Versjonsnummeret står grått til høyre for Innstillinger i venstremenyen.
- Claude-knappen (16.12.2026, skisse godkjent): stor blå «✦ Claude» nederst i venstremenyen over «Se etter ny versjon», Ctrl+Shift+M også i skrivevinduet. Tar bilde av vinduet, lytter (pause 3 s), noterer musa ved «her/dette», Claude-vinduet viser bilde med ringer, tekst, tittel, type, Avbryt/Lagre og køen «Venter på bygging». Lagres i app_tilbakemelding, bygges når Tor sier «bygg tilbakemeldingene».

## Claude-svaret kan foldes sammen (Tor 18.12.2026)
Tor: «etter jeg har fått svaret fra Haiku eller andre KI modeller ønsker jeg å kunne kollapse den store blå boblen igjen». «Skjul» øverst til høyre i svaret folder det til én linje; trykk på linja viser det igjen. Liten forbedring uten ny skjerm, så ingen skisse.

## X skjuler i systemkurven (Tor 19.12.2026)
X på hovedvinduet avslutter ikke, Brev-ikonet står nede til høyre på oppgavelinja. Klikk på ikonet henter fram vinduet; høyreklikk gir «Åpne Brev» og «Avslutt Brev». Bare «Avslutt Brev», oppgraderingsknappen og at Windows logger av avslutter helt. Ligger Brev skjult i kurven (og ingen andre Brev-vinduer er åpne) når en ny versjon er lastet ned, oppgraderer Brev seg selv og starter igjen skjult i kurven (Tor 19.12.2026: «da arbeider jeg jo åpenbart ikke med den»). Ren Win32 (Services/Systemkurv.cs), ingen ekstra pakke.

## Magasin på Windows (Tor 20.12.2026, skisse godkjent kl. 19:52)
Tor godkjente skissen av Magasin for Brev på Windows og ville ha en bryter i Innstillinger for å skru det av igjen.
- **To design, Magasin er standard** (Tor 20.12.2026, skisse godkjent kl. 19:52): bryteren står i Innstillinger → Generelt («Design: Magasin / Klassisk»), byttes med en gang og huskes. Ingen bryter i toppen.
- **Magasin** (som Brev Mac, `HovedSide.Magasin.cs`): ingen venstremeny, Windows' tittellinje med vindusknappene til høyre (mørkeblå som toppen). Mørkeblå topp (#042C53) med lys blå tekst (#B5D4F4): små bokstaver «søndag · desember · innboks», postkassen i stor serif (Georgia) som meny «Innboks ⌄» (postkasser, kontoer med mappene, Legg til konto – bygget fra de samme menypunktene som Klassisk). Til høyre: tannhjul (Innstillinger), «Hent», «✦ Claude» (kompakt) og blå «Ny e-post». Søkefeltet står under, i toppen. Innlogging som mangler, står også i toppen. Oppdateringsknappen står i knapperaden mellom sol/måne og tannhjulet (Tor 26.12.2026): bare symbol med hjelpetekst, og blå «Start på nytt for å oppgradere» når en ny versjon er lastet ned. Lista går over hele bredden med de samme radene som Klassisk (blå prikk, kontofarge-strek, avatar, navn, emnet i serif, forhåndsvisning, tid, Arkiver), datoskillene og angrebobla som før. Åpnet e-post fyller vinduet: mørkeblå knapperad med «← Innboks» (Esc) først, så Arkiver, Svar, Videresend, Slett, ⋯ og mikrofonen; emnet i serif; «✦ Hva gjør vi med denne?» under e-posten. Tilbake til lista: samme plass som før, og hver postkasse husker sin plass.
 Bygget som Magasin på Mac (`brev-mac/BrevMac/MacMagasin.swift`): samme liste, leser, knapper og logikk som Klassisk – bare ramme, skrift og luft er byttet. Magasin er standard; Innstillinger → Generelt → «Design» bytter til Klassisk med en gang. Kontrollene fra venstremenyen (Claude-knappen, innloggingslinja, oppgraderingsknappen) flyttes til den blå toppen, så ingenting finnes to ganger. Valg tatt underveis: tittellinja blir mørkeblå i Magasin så den henger sammen med toppen; uleste-tallene står til høyre i «Innboks ⌄»-menyen; mappene til en konto hentes første gang menyen åpnes (som når kontoen foldes ut i Klassisk); «/» gjør ingenting i Magasin (det finnes ingen venstremeny å folde).

## Paritet med Mac, natt til 22.12.2026 (Tor 21.12.2026: «Ja start med … 5», Windows-pakka)
Bygget uten ny skisse fordi alt er funksjoner som finnes på iPhone/Mac, lagt inn i skjermene Windows alt har. Tor kan si nei til hver av dem:
- **Ikke spam i leseren:** åpnet fra Søppelpost står grønn «Ikke spam» der Arkiver ellers står. «Flytt til mappe» har Innboks øverst.
- **Mottakerbobler:** klikk på navnet i en boble (eller høyreklikk) gir «Flytt til Kopi/Blindkopi/Til» og «Fjern». Første Backspace i tomt felt markerer siste boble (lysere blå), neste fjerner. En adresse du velger, står bare i ett felt.
- **Linje under vedlegg:** liten grå linje under filnavnet på vedleggskortet («Faktura … · beløp · forfall · Ført i Fiken») når serveren har lest fila. Ingen linje ellers.
- **Meld av:** liten lenke til høyre under hodet i leseren når e-posten har avmelding (List-Unsubscribe). Ett trykk gjøres i bakgrunnen; ellers «Avmeldingen må bekreftes på siden til avsenderen» med «Åpne siden», eller en ferdig utfylt e-post i skrivevinduet. Windows sender aldri avmeldingen av seg selv og trykker ikke på knapper på nettsider (det gjør Mac).
- **VIP:** høyreklikk på en e-post → «Legg <navn> til VIP» / «Fjern <navn> fra VIP». Gul stjerne foran navnet i lista. Postkassen «VIP» står under Festet (og i «Innboks ⌄» i Magasin) bare når det finnes VIP-avsendere. Lista er felles med iPhone og Mac (26.12.2026). «Demp samtalen» er ikke bygget: Brev på Windows har ingen varsler å dempe.
- **Festet** viser også arkivert e-post du har festet. Arkiver på en slik rad sier «Ligger alt i arkivet».
- Uten endring på skjermen: besvart-merke på serveren, kladder ut av samtalekortene, telleren på «Fra Claude» går ned ved Send (og 10 poeng når utkastet er levert), adresseforslag fra Sendt-mappen, kladden synkes til serveren mens du skriver.

## Hva gjør vi med denne – hele punktet (flyttet ordrett fra GJELDER NÅ 20.12.2026)
- **«✦ Hva gjør vi med denne?»** (Tor 18.12.2026, skisse `brev_windows_hele_vinduet_claude_svar` godkjent): stor blå knapp rett under e-posten i leseren (ikke i verktøylinja – Tor: «usynlig, kjedelig, langt vekke»), med «Si noe» (mikrofonen) ved siden av. Svaret kommer på samme sted: hva det gjelder, merker med hva det bygger på, «Gjør nå» med 2–4 valg i to kolonner (et valg kan åpne et nytt nivå; «Claude / …» går tilbake), «Gi meg retning til i morgen» med brikker som krysses av og «Lagre til i morgen (n)», og bunnlinja «Si noe om denne», «Andre valg» og «Opus · N s». Utkast-valg har blyant og linja «Åpner utkast i skrivevinduet. Du sender selv.» – de skal aldri se ut som Send. Svaret huskes per e-post mens Brev er åpent. Edge-funksjonen `brev-si`, loggen `brev_si`. Helt til høyre i den store knappen står to små deler, «Sonnet» og «Haiku» (Tor 18.12.2026), som sender samme spørsmål til en billigere modell; bunnlinja viser hvilken modell som svarte, og «Andre valg» bruker samme modell. Svaret har «Skjul» (pil opp) øverst til høyre som folder det til én smal linje «✦ Claude · N valg · modell · Vis»; et trykk på linja viser det igjen (Tor 18.12.2026). Foldingen huskes per e-post mens Brev er åpent.

## Ni ting uten skisse, natt til 22.12.2026 (Tor 21.12.2026 kl. 23:41)
Tor: «Og brev på windows vil jeg drag and droppe navneboblene. Og bygg de ni tingene på windows uten skisse. jeg fikser i etterkant heller. […] så vi går for kvote og tidsbesparelse her ikke nøyaktighet.» Bygget som på Mac, tilpasset Windows (synlige knapper, ingen sveip, ingen ny venstremeny). Ikke prøvd på PC. Hvert punkt kan angres for seg (`design/ENDRINGSLOGG.md`).
- **Navneboblene dras** mellom Til, Kopi og Blindkopi. Når du begynner å dra, vises Kopi og Blindkopi, og feltet du holder over, blir lyst blått med «Flytt til Kopi». Menyen på boblen står som før.
- **Sending** (knapp med klokke etter «Legg ved» i skrivevinduet, åpner en flate – ikke et vindu): «Påminn hvis ingen svarer» (ikke / 1 dag / 3 dager / 1 uke), Viktig, Be om lesekvittering, «Send senere» (de vage tidsvalgene + egen dag og tid) og nederst «Send og arkiver» (bare i svar). Det som er valgt, står som én blå linje over teksten. Send senere går via serveren (brev_planlagt) og virker bare for kontoer hentet fra iPhone; e-posten står i Utboks som «Sendes i morgen 08:00». Send og arkiver: samtalen går ut av lista med en gang og arkiveres når svaret er levert; Angre gir den tilbake.
- **Utboks:** «Send nå» også på planlagt e-post (tas tilbake fra serveren og sendes med «Sender · Angre» – ingen spørreboks som på iPhone), og linja «N e-poster venter på nett · Send alle nå» øverst.
- **Utsett:** rund klokkeknapp i leseren, klokkeknapp på hver rad (til venstre for Arkiver) og «Utsett» i høyreklikkmenyen – samme meny alle steder: Senere i dag, I kveld, I morgen, Denne helgen, Neste uke, med tidspunktet i parentes. Postkassen «Utsatt» står under Festet med antallet alltid (også 0). Utsatt e-post viser «Tilbake i morgen 08:00» der tiden ellers står. Lista ligger på PC-en (som på iPhone/Mac).
- **Fiken-kort** over e-posten når Claude Haiku mener den er et bilag: «Send til Fiken» (blå), og «Til Lillebu» / «Til Granholtet» for hytteregninger. Første gang spør kortet om Fikens e-postadresse for bilag. Etterpå står «Sendt til Fiken» i grønt. **«Betal i Fiken» er ikke bygget** (på Mac er det hele føringssiden fra Regnskap).
- **Invitasjonskort** over e-posten: tittel, tid, sted, «Fra X · N deltakere», knappene «Ja, kommer» (blå), «Kanskje», «Nei, kommer ikke» og «Legg i kalender»; under står «Du har svart ja» i farge. Knappene heter ikke bare «Ja»/«Nei» (Tors regel om knappetekster). **Uka rundt møtet vises ikke** – Brev på Windows har ingen kalender å lese. «Legg i kalender» åpner kalenderfila i programmet Windows bruker.
- **Samlede møtesvar** (raden «Kanskje på 8 møter»): ett svar per linje med grønn hake / oransje spørsmålstegn / grått kryss, klikk åpner svaret. **Møteforslag:** «Ser etter møter i e-posten» med grønn ring mens Haiku leser, så et kort med møtet og «Legg i kalender».
- **Utkast-kort** under e-posten («Du · Utkast», oransje kant) med «Send nå» til venstre og «Skriv videre». Mangler mottaker eller vedlegget teksten snakker om, åpnes skrivevinduet i stedet.
- **Bildevisning:** bildevedlegg åpnes over hele leseren (i Magasin = hele vinduet) med «Lagre» (rett i Bilder-mappa), «Kopier» og «Lukk» øverst til høyre, piler ved flere bilder, klikk på bildet skjuler knappene, Esc lukker. Høyreklikk på vedlegget → «Åpne» bruker fortsatt Windows' program. «Del» er ikke med (Kopier dekker det).
- **Vedlegg i skrivevinduet** er én linje «N vedlegg · størrelse» som foldes ut til én rad per fil (ikon, hele navnet, størrelse, ×). **Erstatter vedleggskortene** som sto der.
- **Rekkefølge i menyen:** Innstillinger → Generelt → «Rekkefølge i menyen», med pil opp og pil ned på hver postkasse og «Tilbake til vanlig rekkefølge». Gjelder venstremenyen i Klassisk og «Innboks ⌄» i Magasin. Ikke dra.
- **Blå ✦:** når Claude har et forslag til gjøremål, er ✦ i leseren blå («Claude har forslag»); menyen har «Legg til i Gjøreliste», «Avvis forslaget» og «Lag eget gjøremål».
- «Filtre som egne postkasser» fantes alt (under postkassene i venstremenyen og i «Innboks ⌄»).

### Rettet og lagt til etterpå samme natt (22.12.2026)
- **Utsatt e-post kommer alltid tilbake:** Brev tar vare på hodet til e-posten når den utsettes. Er den ikke blant de nyeste innboksen henter når den våkner, legges den likevel øverst i innboksen (med tidspunktet den våknet), og den står i «Utsatt» til da. Arkivert eller slettet et annet sted: den tas bort igjen (sjekkes mot serveren).
- **Angre** i bobla på «Avvis forslaget» (serveren får beskjed først etter 7 sekunder) og på «Sendt, og samtalen er arkivert» (samtalen tilbake i innboksen; svaret er sendt og angres ikke).
- **Møtesvar-linjene** viser møtetidspunktet (og stedet) under tittelen, hentet fra kalenderdelen i hvert svar.
- **Googles invitasjonstekst ryddes** når invitasjonskortet står over (gjentatt dato, gjesteliste, svarknapper, bunntekst – aldri blokker med lenke til Meet, Teams, Zoom, Drive eller Docs, og aldri blokker over 350 tegn). Under knappene på kortet: «Ryddet av Brev · Vis original».
- **Merket «· Til Lillebu» / «· Til Granholtet»** i lys blått etter avsenderen på raden. Windows spør ikke Haiku for å vise merket; det leser svarene som alt ligger i databasen.
- **«Ingen svar fra Kari på «Emne»»** øverst i innboksen (høyst tre) når en påminnelse har gått ut, med «Ferdig» (angre i bobla). Kommer det et svar, forsvinner påminnelsen av seg selv.
- «Send nå» på planlagt e-post uten spørreboks er beholdt (i tråd med regelen om ingen bekreftelsesbokser).

## Søk og lokalt lager (Tor 21.12.2026: «Lokal søkeindeks … søk i teksten, og søk på serveren med navnebobler», ingen skisse)
- Det lokale lageret (`%LOCALAPPDATA%\Brev\sok\epost.db`, SQLite): de 1000 nyeste e-postene per konto fra innboks, arkiv og sendt, med hode, tekst og HTML uten bilder og vedlegg. Fylles i bakgrunnen, én e-post om gangen, høyst hvert 20. minutt, ikke på målt nett. En e-post kjennes igjen på Message-ID, så den finnes igjen etter flytting.
- Søket: lokale treff med en gang, serveren etter 0,45 s pause (Enter: straks) – innboks og arkiv, eller mappen du står i; «Alle mapper» tar også Søppelpost, Papirkurv og Sendt. Siste 35 dager først, så resten. Høyst 300 treff, nyeste først, i de vanlige datogruppene.
- `fra:`, `til:`, `emne:` og "eksakt frase" kan også skrives rett i feltet (som på iPhone/Mac).
- Svarer ikke serveren når en e-post åpnes, vises teksten som ligger på PC-en.
- Valg tatt uten Tor: navneboblene står foran feltet (ikke inni), og knappen heter «Alle mapper» (Mac har «Innboks / Alle mapper» som to valg).

## Bilder inni teksten i skrivevinduet (Tor 21.12.2026: «innlimte og dratte bilder settes inn der markøren står, andre filer legges ved», ingen skisse)
- Lim inn et bilde (skjermklipp, kopiert bilde) eller bildefiler (PNG, JPEG, GIF, BMP), eller dra bildefiler inn i teksten: bildet settes inn der markøren står, høyst 560 punkter bredt, og markøren står rett etter. Andre filer legges ved som før. Filer sluppet utenfor teksten legges alltid ved.
- Bilder i teksten står ikke i vedleggslista og gir ikke binders i Kladd. De sendes sammen med teksten (cid), ikke som vedlegg. Et bilde som er tatt ut av teksten igjen, sendes ikke.
- Bilder med lengste kant over 1600 punkter krympes til JPEG før de settes inn.
- Erstatter «innlimte filer og bilder blir vedlegg» fra steg 3 (13.12.2026).

## Mappekø og husket postkasse (Tor 21.12.2026: «Mappekø i e-postmotoren (bv 49)», ingen skisse)
- Det du trykker på, går foran alt annet som venter hos kontoen: først postkassen eller e-posten du åpnet (nyeste trykk først), så vanlig henting og flytting, til slutt bakgrunnsarbeid. Bytter du postkasse før den forrige slapp til, hentes den aldri.
- Sendt, Kladd, Arkiv og mapper du har åpnet før, står der med en gang og oppdateres stille. Sendt, Kladd og Arkiv hentes i bakgrunnen høyst hvert 5. minutt. Det du har flyttet eller slettet, kommer ikke tilbake i en husket liste. Svarer ikke én konto, står de gamle radene derfra, og de andre er ferske.
- I loggen: linjer som starter med «Mappekø».

## «Innboksen endret» med en gang (Tor 21.12.2026: «via Realtime i stedet for henting hvert 2. min», bv 34, ingen skisse)
- Brev-lytteren merker når e-post kommer eller forsvinner fra innboksen, og Brev får beskjed med en gang (raden `brev_innboks_signal`, som bare sier når). Innboksen hentes da, høyst hvert 5. sekund.
- Klokka er reserve: omtrent hvert 6. minutt når forbindelsen står og alle kontoene svarte sist. Ellers hvert 2. minutt som før (ingen forbindelse, en konto som feilet, eller en konto lagt til for hånd på PC-en, som lytteren ikke kjenner). Lest og festet på en annen enhet gir ikke beskjed og kommer med klokka.
- Skjult i kurven: hvert 10. minutt som før, og med en gang vinduet vises hvis noe er endret.

## Kladd uten mottaker (Tor sa ja 22.12.2026)
- En kladd lagres i Kladd på serveren også når Til-feltet er tomt eller adressen ikke er skrevet ferdig (den halve adressen tas ikke med på serveren, men står på PC-en). Sending krever fortsatt en gyldig mottaker.

## Oppstart: Innboks, ingen kladd, og samme vindusstørrelse (Tor 22.12.2026: «Har jeg lukket kladden så la den være lukket», «størrelsen på vinduet alltid reverted»)
- «Brev skal alltid åpne i Innboks» (Tor 22.12.2026): ved oppstart, og når den hentes fram etter at X la den i kurven. Erstatter «samme postkasse som sist» fra 13.12.2026; plassen i Innboks huskes fortsatt.
- Brev åpner aldri skrivevinduer av seg selv ved oppstart, heller ikke etter en oppgradering. Kladdene ligger i Kladd. Unntaket er som før: en e-post som ikke lot seg sende, åpnes igjen med feilen.
- Alle vinduene husker størrelse, plass og om de var maksimert, for hvert skjermoppsett (oppløsning og skalering). Bytter noe annet oppløsningen, lagres ikke det Windows gjør med vinduet, og størrelsen kommer tilbake når skjermen gjør det.

## Rettet etter kodegjennomgangen (25.12.2026, uten skisse: feil, ikke redesign)
- **«Sender · Angre» har sin egen boble** over den vanlige: arkiverer du rett etterpå, kan begge angres. Ctrl+Z tar den nyeste.
- **Kanskje sendt:** brøt nettet under sending fra en konto som ikke er Gmail, blir e-posten i Utboks til Tor velger «Prøv igjen» eller «Send nå».
- **Send venter på filer** som fortsatt hentes: «Henter vedlegget. E-posten sendes når det er på plass.»
- **Ny regel er av** til bryteren slås på. En regel som er på, lagres når Tor går ut av feltet, ikke midt i et ord. Siste handling kan ikke krysses av.
- **Kladd fra serveren** røres ikke når den bare åpnes og lukkes. Blindkopi, svarkobling, formatering og bilder følger med.
- **Bilag:** «Sendes til …» mens e-posten er på vei, «Sendt til …» når den er levert – også for hyttene, og felles med iPhone og Mac.

## Rettet 26.12.2026 (Tors feilregister, uten skisse: feil, ikke redesign)
- **Én rad per samtale** (Tor 26.12.2026, som iPhone og Mac): raden er den nyeste e-posten og står på datoen til den, med antallet i et lite grått merke ved tiden. Svar i samme kjede, og din egen videresending til deg selv sammen med originalen. Likt emne alene slår aldri sammen. Arkiver, Slett, Flytt, Utsett og Lest gjelder hele samtalen («Arkivert (3)», Angre tar alle). Ikke i søk, Kladd, Utboks og Utsatt. Kommer det et nytt svar mens samtalen er åpen, blir leseren stående, og raden vises som ulest.
- **Arkiver, Slett og Flytt på en åpen e-post** (Tor 26.12.2026: «likt som Arkiver.»): ingen ny e-post åpnes. Høyre side blir tom, lista blir stående på samme sted, og Angre virker som før. Gjelder knapp, tast, høyreklikk og stemme, i begge designene.
- **Ingen lyd** når e-post er sendt (Tor 26.12.2026).
- **E-post i mørk modus** (Tor 26.12.2026: «må takle svart skrift»): all HTML-e-post snus, så svart og mørkeblå skrift blir lys, som på iPhone og Mac. E-post som selv er mørk, snus ikke. Utskrift og PDF er lys.
- **«Prøv igjen» etter en sending som feilet**, forsvinner når e-posten er sendt på nytt, planlagt eller forkastet.
- **VIP-lista** er felles med iPhone, Mac og varslene.

## Kontosynk – hele punktet (flyttet ordrett fra GJELDER NÅ 26.12.2026)
- **Kontosynk (Tor 16.12.2026, skisse godkjent):** ved første oppstart står «Hent kontoene dine» midt i vinduet (samme innlogging som Brev på iPhone = Gjøreliste-kontoen), med «Legg til konto for hånd» som lenke under. Etter innlogging kommer kontoene av seg selv, med «N kontoer hentet · Angre» i bobla. Ikke logget inn: fast linje «Logg inn og hent kontoene» nederst i venstre kolonne. Samme skjema øverst under Kontoer i Innstillinger. Kontoer hentet fra iPhone merkes «fra iPhone» og fjernes på iPhone, ikke her.

## Bygget 26.12.2026 etter skisse (Tor kl. 10:24: «bygge det slik skissen viser»)
Erstatter «lista over hele bredden» og «← Innboks» fra 20.12.2026.
- **Magasin har lista til venstre hele tiden** (340 punkter, som Mac) og e-posten til høyre, under én mørkeblå topp over hele vinduet. Tettere rader, emnet i serif, antallet i samtalen ved navnet, valgt rad markert. Utsett og Arkiver står ved emnet, så navnet får hele bredden. Er ingen e-post åpen (Esc, eller etter Arkiver, Slett og Flytt), er høyre side tom. Lista mister aldri plassen.
- **Knappene øverst til høyre:** sol/måne, ny versjon, tannhjul, «Hent», «✦ Claude», «Ny e-post». Smalt vindu: først bare symboler, så egen linje. Knapperaden over e-posten gjør det samme. Aldri kuttet tekst.
- **Lys og mørk modus:** sol i mørk modus, måne i lys. Bytter i alle åpne vinduer med en gang og huskes. Mørk er standard, toppen er mørkeblå i begge. I Klassisk står knappen nederst i venstremenyen. E-post vises som den er laget i lys modus. Fargene ligger ett sted (`Services/Tema.cs` og `App.xaml`): bruk aldri faste gråfarger i koden.
- **PDF i eget vindu, som Forhåndsvisning:** tittelen er filnavnet. Vis/skjul sider, «1 av 2», zoom, søk med gul markering, Skriv ut, Lagre. Miniatyrer til venstre med blå ramme på siden som vises. Marker og kopier tekst. Ctrl+F, Ctrl+P, Ctrl+S, Ctrl+C, Ctrl+hjul og Esc. Følger modusen, siden er hvit. Låst eller ødelagt PDF: forklaring i vinduet (låst: felt for passordet). Skript, lenker og innebygde filer i PDF-en brukes ikke. PDF-en lagres ikke lenger i Nedlastinger når den åpnes.
- **Valg tatt underveis:** PDF-lenker til nettsider åpnes fortsatt som andre lenker. Bildevisningen er mørk i begge modusene.

## Koden ved innlogging (tofaktor, Tor 29.12.2026, godkjent)
Etter riktig e-post og passord, når kontoen har kode-app: «Skriv koden», «Fra Proton Authenticator», ett felt og «Tilbake», i det samme skjemaet. Sender av seg selv ved siste siffer. Feil kode: «Feil kode. Prøv igjen.» under feltet, og feltet tømmes. Ingenting lagres eller hentes før koden er godtatt. Kontoene som er hentet, blir liggende. Bare Gjøreliste-kontoen (kontosynken); Google-innloggingen er uendret. QR-koden settes opp i Gjøreliste på iPhone eller Mac. Passkey finnes ikke på Windows.
