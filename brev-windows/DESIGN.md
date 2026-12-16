# Design – Brev for Windows

> Les først `design/TORS-SMAK.md`, `brev-ios/DESIGN.md` («GJELDER NÅ») og app-reglene (`config chat-apper`).
> Denne fila har beslutningene bare for Windows-utgaven. Før endringer i `design/ENDRINGSLOGG.md`.

## GJELDER NÅ
- **Ekte Windows-app** (C#, WinUI 3), ikke nettapp. Windows' egne komponenter og vindusramme, mørk Spark-grå og Brevs blå (`#2172F2`), som iPhone og Mac.
- **På skrivebord og et annet OS kan designet avvike litt** (Tor 12.12.2026): funksjonene er de samme som på Mac, men Windows-vaner går foran Apple-vaner der de kolliderer (Ctrl i stedet for ⌘, høyreklikk-menyer, vindusknappene til høyre).
- **Tre kolonner** som Brev Mac (Tor sa ja til skissen 12.12.2026): postkasser · liste · e-post.
  - Venstre: «Ny e-post» (blå) øverst, Innboks, Festet, Utsatt, Sendt, Kladd, Utboks (bare når noe venter), Arkiv, så Kontoer. Nederst: oppdateringsknappen og Innstillinger.
  - Midten: søkefelt øverst, rader med rund avatar, navn, emne, én linje forhåndsvisning, tid og binders ved vedlegg.
  - Høyre: knapperad øverst – Arkiver, Svar (blå, med pil for «Svar alle» når flere fikk e-posten), Videresend, Slett, og tre prikker for resten. Kompakt hode med navnebobler. Vedlegg som kort. Flere e-poster i samme samtale står som kort (eldst øverst), med «Svar / Svar alle / Videresend» under det nyeste.
- **Skrivevinduet er et eget vindu** (som Brev Mac): Send (blå, med tekst) står alltid først i knapperaden, så Legg ved og formatering (fet, kursiv, punktliste, nummerert liste, lenke); Forkast er søppelbøtta til høyre. Fra (bare med flere kontoer; svar går fra kontoen e-posten kom til), Til, Kopi og Blindkopi med navnebobler og forslag, emnet stort uten etikett. Vedlegg som kort over teksten (binders, Ctrl+Shift+A eller dra filer inn). Sitatet foldet til én linje «Vis sitert tekst», med «Fjern sitat». Signaturen (Innstillinger → Kontoer) står over sitatet.
- **Kladdene lagres av seg selv** 1,5 sekunder etter at du sluttet å skrive. X lukker og legger kladden i Kladd; ingen «Avbryt». Forkast sletter med en gang, med «Angre» i bobla.
- **Send med angre:** vinduet lukkes med en gang, og bobla «Sender · Angre» står i 10 sekunder (5/10/20/30 i Generelt). Uten nett: Utboks, prøves hvert minutt. Andre feil: kladden åpnes igjen og feilen står i banneret. «Vedlagt» uten vedlegg gir en gul linje under knapperaden med «Send likevel» og «Legg ved» – ingen boks.
- **Lista flytter seg aldri av seg selv** (Tor 13.12.2026: «aldri aldri aldri bytt hvor på en side jeg ser når appen åpner»): henting og ny e-post holder e-posten øverst på plass, hver postkasse husker plassen sin, og Brev åpner i samme postkasse og samme sted som sist.
- **Oppdatering som i Chrome:** den blå knappen «Start på nytt for å oppgradere» nederst til venstre vises bare når en ny versjon er lastet ned. Ingen bokser, ingen spørsmål.
- **Angre-boble** nederst etter Arkiver, Slett og Flytt (Ctrl+Z). Ingen bekreftelsesbokser.
- **Innlogging** spørres midt i vinduet ved første oppstart. Mangler en innlogging senere: fast linje nederst i venstre kolonne.
- **Kontosynk (Tor 16.12.2026, skisse godkjent):** ved første oppstart står «Hent kontoene dine» midt i vinduet (samme innlogging som Brev på iPhone = Gjøreliste-kontoen), med «Legg til konto for hånd» som lenke under. Etter innlogging kommer kontoene av seg selv, med «N kontoer hentet · Angre» i bobla. Ikke logget inn: fast linje «Logg inn og hent kontoene» nederst i venstre kolonne. Samme skjema øverst under Kontoer i Innstillinger. Kontoer hentet fra iPhone merkes «fra iPhone» og fjernes på iPhone, ikke her.
- **Stemmeknappen (Tor 16.12.2026, skisse godkjent):** blå rund mikrofon ytterst til høyre i knapperaden i leseren (Ctrl+M). Trykk og snakk; Brev stopper når du tar en pause (trykk igjen = stopp). Bobla nederst viser hva som skjer, med Avbryt. Korte kommandoer («arkiver», «slett», «neste», «lag gjøremål») gjøres med en gang med Angre; alt annet blir et svar fra Claude som åpner i skrivevinduet – sendes aldri av seg selv. Skrivevinduet har samme mikrofon til høyre («gjør det kortere»). Talen gjenkjennes på PC-en (NB-Whisper medium, 0,5 GB, lastes ned første gang).
- **Sveip med to fingre** på styreflaten arkiverer, som på Mac. Handlingene har alltid synlig knapp i tillegg.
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
- 13.12.2026, steg 3 (skriving), bygget uten skisse fordi Tor sa «bygg ferdig» og var borte til neste kveld: skrivevinduet, kladder, sending med angre og Utboks, Svar/Svar alle/Videresend, og Spark-punktene **2** (Ctrl+K kommandosenter), **4** resten (R, A, F, C), **5** (dobbeltklikk åpner e-posten i eget vindu, med samme leser og knapper) og **11** (samtalen som kort). Valg tatt underveis: Send er første knapp i knapperaden (fast plass, Tors krav om synlig Send), «vedlagt»-linja står under knapperaden så Send aldri flytter seg; formateringen er bare fet, kursiv, understrek (Ctrl+U), lister og lenker – innlimt tekst mister fremmed skrift og farger, og innlimte filer og bilder blir vedlegg (ikke bilder inni teksten som på iPhone, kommer senere); signaturen redigeres bak knappen «Signatur» på kontoen og lagres når feltet lukkes; Kladd viser kladdene på PC-en og Kladd-mappa på serveren (en serverkladd som er åpnet her, står bare én gang, og slettes på serveren når den er sendt – Brev på Windows lagrer ikke kladder tilbake til serveren ennå); kortene i samtalen tar med svarene dine fra Sendt (de 40 nyeste per konto hentes i bakgrunnen); et sammenfoldet kort foldes ut ved klikk, og da foldes det andre sammen (ett åpent kort om gangen, så e-posten får hele høyden); lyden ved sendt e-post er Windows' egen varsellyd. «Svar» merker ikke e-posten som besvart ennå (motoren kan ikke sette \Answered). Kopi og blindkopi vises sammen med lenken «Kopi og blindkopi».

## Stemme (16.12.2026, Tor godkjente skissen)
- Innstillinger → Stemme: mikrofon (Windows' standard først), testmåler med grensestrek, følsomhet (Automatisk eller fast 1–10), pause før Brev slutter å lytte, Forsterk svak lyd.
- Liten pil til høyre for mikrofonknappen i leseren og skrivevinduet åpner samme mikrofonliste + «Innstillinger for stemme».
- Versjonsnummeret står grått til høyre for Innstillinger i venstremenyen.
