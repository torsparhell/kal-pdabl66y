# Design – Brev

> Les først `design/IOS-DESIGNREGLER.md` (felles for alle iOS-appene) og designreglene i `CLAUDE.md`. Denne fila har beslutninger bare for denne appen. Endre ikke noe som står her uten at Tor har bedt om det. Før endringer i `design/ENDRINGSLOGG.md`.

**Farge:** blå, mørk Spark-grå bakgrunn (Tors valg – beholdes).

## Vedtatt (Tor 30.11.2026)
- **Ny e-post nederst i søylen**, der tommelen hviler.
- Innboks-menyen som tittel med `toolbarTitleMenu`, ikke egen tekstmeny i verktøylinja.
- **Søkefeltet blir i topplinja** (Tor 1.12.2026: «Jeg trenger ikke at søkefeltet tar opp en egen linje hele tiden når jeg har så lite vertikal plass»). Det skal ikke flyttes inn i innholdet.
  - Innstilling «Søk» (Tor 1.12.2026, kveld): i topplinjen (standard), som knapp øverst i søylen, eller begge. Mens du skriver, skjules «Innboks ⌄» og søkefeltet får hele linjen.
- Innstillinger flyttes ut av verktøylinja (inn i postkasselista).
- Søkefeltets bredde skal ikke regnes ut fra `UIScreen.main`.
- Sveipet (DirectSwipe) beholdes, men skal ha VoiceOver-handlinger og respektere «Reduser bevegelse».
- Lyd når e-posten faktisk er sendt (følger lydbryteren).
- Indre skjerm: liste og e-post side om side, som Mail.

## Vedtatt (Tor 30.11.2026, kveld)
- Skrivevinduet: toppen (Til/Kopi/Fra/Emne) foldes sammen til én linje mens du skriver i teksten.
- Ved Send (øverst i søylen): «Legg ved» og «Minimer». Minimerte utkast vises som egne knapper øverst i søylen og åpnes med ett trykk.
- Lesevisningen nederst i søylen: Svar, **Videresend**, **Slett**, «…» (Arkiver / «Til innboks» står øverst i søylen). Slett ble synlig 12.12.2026 (Tor: kjør på, kan angres) – før lå den bare bak «…». Slett gir angre-boblen. Svar-ikonet i kortet er samme knapp som Svar nederst (meny «Svar alle / Svar …» når flere fikk e-posten); «Svar alle» er derfor tatt ut av «…».
- Arkiver/slett/flytt: tilbake til lista med en gang, serveren tar jobben etterpå.

## Vedtatt (Tor 1.12.2026, natt)
- Sveip-bort skal være rolig og tilfredsstillende, ikke «poppe» ut: raden bruker ca. 0,4 s ut, så lukker lista seg.
- Arkiver/slett/flytt fra leseren: tilbake til lista, og raden glir synlig ut der (fargen bak som ved sveip).
- Varsler har bare «Arkiver» (ikke hurtigsvar).
- Invitasjoner: uka fra kalenderen vises under invitasjonskortet, i samme stil som kalenderen. Invitasjonen vises i oransje med stiplet kant.
- Kalenderknapp øverst i søylen i leseren. Med invitasjon åpner den måneden med møtet og viser forslaget i oransje.

## Vedtatt (Tor 1.12.2026, morgen)
- Arkiver står øverst i søylen i leseren, som første knapp under tilbake-pila.
- Kalenderen i Brev følger Almanakk (bånd for flerdagshendelser med navnet én gang). **Fra 3.12.2026 er skjermene felles** (`felles/KalenderSkjermer`, Tor: «Som Almanakk + e-post»): endringer i kalenderskjermene gjøres der og gjelder begge appene. Invitasjoner og forslag fra e-post er Brevs tillegg (`brev-ios/Brev/Views/Kalenderforslag.swift`). Brev Mac bruker Almanakk Macs skjermer (`felles/KalenderSkjermerMac`) i kalendervinduet (`MacKalenderVindu`) fra 3.12.2026.
- Invitasjoner som Spark: datoflis, tid, sted, arrangør, deltakere, beskrivelse og «Åpne tilhørende melding». Året vises når møtet ikke er i år.
- Uka under invitasjonen: måned og år tydelig, ingen ukenummer, knapp for å vise uka før og etter.
- Ny regel som arkiverer: tilbake til innboksen med en gang, treffene skjules mens de arkiveres. Feiler noe, kommer e-posten tilbake etter et minutt med rødt emne og forklaring.
- Regelforslag fra Claude ser på reglene du har og foreslår å utvide en av dem når e-posten er samme slags (Tor 1.12.2026).

## Vedtatt (Tor 1.12.2026, sent kveld) – skrivevinduet
- Send står først i søylen, foran «Legg ved» og «Minimer», så den aldri havner bak «…».
- Til/Kopi/Bcc/Fra er lave linjer med litt mindre skrift (som Spark). Fra er bare adressen med ⌃⌄. Emnet står stort, uten etikett.
- «Kopi/Bcc» i Til-linjen viser Kopi og Bcc og setter markøren i Kopi.
- Luft under siste linje i teksten. Ruller du i teksten, foldes toppen sammen; trykk på emnet øverst åpner/folder den.
- Åpner du toppen fra den sammenfoldede linja, legges tastaturet ned så teksten har plass. Trykk i teksten eller på ⌃ til høyre i Til-linja folder toppen sammen og setter markøren i teksten igjen (Tor 5.12.2026: kom seg ikke tilbake til teksten).
- Utboks i «Innboks ⌄»-menyen (under mappene) med status per e-post, Send nå, Rediger og Slett.

## Vedtatt (Tor 2.12.2026, natt) – søk
- Mens du søker, står søkefeltet på egen linje i full bredde øverst i lista (Tor: «da må det dette ned på ny linje så jeg faktisk ser hva jeg skriver»). I topplinjen står «Søk» som et felt du trykker på; «Innboks ⌄» står alltid.
- Søkeresultatene er delt inn som innboksen (I dag, I går, Denne uken, Forrige uke, månedene i år) og eldre år under årstallet.
- Send senere: klokkeknapp i søylen rett under Send (Tor 2.12.2026, valgt framfor å holde inne Send). Knappen åpner et ark med liste (halv høyde), ikke en meny – menyen ble for liten med tastaturet oppe (Tor 4.12.2026).
- Lista samler samtaler: én rad per samtale (nyeste e-post) med antallet ved datoen; sveip gjelder hele samtalen. Kan slås av i Innstillinger («Samle samtaler»).
- Invitasjoner: deltakerne skjult bak «44 deltakere ⌄». «Åpne tilhørende melding» vises ikke når e-posten bare inneholder beskrivelsen som alt står i kortet.
- Uka under invitasjonen: linje øverst med «NYTT» + tittel og tid i oransje, eller «Står alt i kalenderen» i grønt. Andre hendelser i uka dempes. Ligger møtet alt i kalenderen (samme navn, lignende navn eller samme tid), vises den hendelsen i oransje med hake, og «Legg i kalender» blir «Står i kalenderen».
- Invitasjon: ingen stor «Legg i kalender»-knapp i kortet (Ja legger møtet inn). I stedet en liten kalender+-knapp til høyre i «NYTT»-linja over uka (Tor 2.12.2026).

## Vedtatt (Tor 4.12.2026) – Send alltid synlig
- **Send skal alltid være synlig i skrivevinduet, uansett.** Med tastaturet oppe (og en Live Activity i søylen) var søylen så kort at alt havnet i «…», også Send. Når tastaturet er oppe, står derfor bare Send i søylen. Legg ved (binders), Send senere (klokke) og «…» (Formatering, Minimer) står da til høyre i linja «Til: …» over teksten. Uten tastatur er søylen som før.

## Vedtatt (Tor 4.12.2026) – gjøremålet øverst
- **Ett gjøremål øverst i innboksen**, som en lav rad øverst i lista (samme stil som «Ingen svar fra …»), ikke i topplinja – der står søkefeltet til høyre for «Innboks ⌄», og plassen i høyden er knapp. Raden ruller bort med lista. Vises ikke i mapper, utsatt eller mens du søker.
- Trykk på teksten åpner gjøremålet i Gjøreliste (`gjoreliste://task/<id>`, nettsiden hvis appen mangler). Sirkelen til venstre huker av: hake og strek et øyeblikk, så angre-boblen «Gjort · +N p» og neste gjøremål. Sveip mot venstre = Gjort, mot høyre = Vis en annen (hoppes over resten av dagen). Langt trykk: Gjort, Åpne i Gjøreliste, Vis en annen, 👍/👎 «Hjelper dette valget deg i gang?», Skjul linja.
- Undertekst: grunnen (Frist i dag / Kjapp start / Kjapp en / Mye for lite / Viktigst nå) · minutter · poeng.
- Valget skjer gratis i Supabase (`brev_neste_gjoremal`, ingen KI). Tommel ned (netto −2) på en måte å velge på gjør at den hoppes over. Logg i `spill_logg`, eksperiment `brev_neste`.
- Mac: samme rad øverst i lista, med avkrysningsboks, «…»-meny og «Gjort · Angre» i raden i noen sekunder.
- Av/på: Innstillinger → Gjøremål (iPhone), Generelt (Mac).

## Vedtatt (Tor 5.12.2026) – vedlegg skal synes
- I lista (iPhone og Mac) får e-post og samtaler med vedlegg et merke under første linje: binders + filnavn (+ antall flere) i appens farge (`VedleggMerke` i Models). Gjelder hele samtalen, så vedlegg i en eldre e-post i samtalen også synes.
- Sammenfoldede kort i samtalen viser binders + antall i appens farge, ikke en liten grå binders.
- Kalenderinvitasjoner (.ics) og bilder inni teksten regnes ikke som vedlegg her.

## Vedtatt (Tor 5.12.2026) – endre navn og signaturvarsel
- **Endre navn på en kontakt** fra adresseforslagene i skrivevinduet (ⓘ til høyre på raden, eller langt trykk/sveip mot venstre), fra boblene i Til/Kopi (trykk → «Endre navn …») og fra navnene i leseren. Arket «Endre navn» (`Models/EndreNavnArk.swift`, felles med Mac) har navnet øverst og under «Synk navnet til» et valg per sted: Brev på iPhone og Mac (tabellen `brev_navn`), Kontakter (iCloud) og Google-kontakter for hver Gmail-konto. Valgene huskes. Finnes ikke kontakten, lages den.
- **Signaturvarsel:** når navnet på avsenderen ikke stemmer med navnet i signaturen (f.eks. «Nestleder Foreningen» signert «Janne L. Håkonsen»), vises en oransje rad over teksten i e-posten med «Endre navn» (navnet i signaturen er fylt inn) og «…» → «Ikke vis igjen for adressen». Finnes på enheten uten KI (`Models/Signaturnavn.swift`).

## Vedtatt (Tor 5.12.2026) – EHF videre som PDF
- EHF-varsler fra Fiken for leverandører i Supabase-tabellen `brev_ehf_regler` får et kort øverst i e-posten (`Models/EHFKort.swift`, felles med Mac): Brev henter PDF-en Fiken har laget av EHF-en med en gang, og viser mottaker, emne, vedlegget og teksten som sendes (bak «Teksten som sendes»).
- «Send PDF og slett EHF-en»: sendes fra kontoen varselet kom til; når serveren har tatt imot e-posten, flyttes EHF-en til papirkurven i Fikens EHF-oversikt. Ingenting sendes uten trykket. Sendt-status ligger i `brev_ehf_sendt` (lik på iPhone og Mac).
- «Gå til EHF-oversikten» (Tor 11.12.2026): i alle EHF-varsler fra Fiken står den som knapp øverst i leseren (over EHF-kortet) og åpnes i nettleseren i Brev (iPhone: Safari-arket, Mac: nettleservinduet). Fikens egen lilla knapp nederst i e-posten fjernes (Historikk.ryddJS punkt 8; «Vis original» viser den).
- Krever at Brev er logget inn på Fiken (eget innloggingsark med Fikens side; e-post og passord). Mangler innloggingen, står «Logg inn på Fiken» i kortet.

## Vedtatt (Tor 6.12.2026) – bilder i vedlegg sveipes ned
- Et bilde åpnet fra et vedlegg kan sveipes ned for å lukkes, som i Bilder og Mail (`Views/Vedleggsvisning.swift`). E-posten synes under mens bildet dras. Er bildet zoomet inn, ruller du i bildet i stedet. PDF og andre filer lukkes fortsatt med Ferdig.
## Vedtatt (Tor 6.12.2026) – utkast fra Claude
- Har Claude laget utkast til deg (rad i Supabase-tabellen `brev_claude_utkast` + utkastet i Kladd i kontoen), står en **blå KI-knapp (✨ «Utkast fra Claude»)** øverst i søylen i innboksen, under kalenderknappen. Trykk åpner det eldste utkastet i skrivevinduet. Er det ingen utkast, er knappen borte. Mac: samme knapp i verktøylinja, til venstre for Ny e-post.
- Brev finner utkastet i Kladd ut fra konto + emne + mottaker. Når det ikke ligger der lenger (sendt eller slettet), merkes raden ferdig. Ingen KI-kreditter brukes (`Services/ClaudeUtkast.swift`).
- **For Claude:** lager du et utkast til Tor, legg alltid inn en rad i `brev_claude_utkast` (konto = adressen utkastet ligger hos, til, emne, grunn), ellers vises det ikke på knappen.

## Vedtatt (Tor 6.12.2026) – lim inn bilde i utkast, inni teksten
- Har du kopiert et bilde, setter Lim inn (iPhone) / ⌘V (Mac) bildet inn i teksten der markøren står, skalert til tekstbredden, med et linjeskift under – som Apple Mail og Gmail. Formatering slås på av seg selv (bilder krever formatert e-post). Lim inn vises i menyen også når det bare ligger et bilde på utklippstavla. Vanlig tekst limes inn som før.
- Bildet sendes som inline-vedlegg (Content-ID, `<img src="cid:…">`), ren tekst-utgaven får «[Bilde]». Originalen beholdes i utkastet. Slår du av formatering, tas bildene ut av teksten.
- Ved sending (også Send senere), når bilder kan bli merkbart mindre: spørsmålet «Bildestørrelse» med «Krymp (x MB)», «Originalstørrelse (y MB)» og Avbryt. Krymp = høyst 2048 punkter på lengste side, JPEG 80 %; bilder under ca. 1 MB og innenfor 2048 sendes som de er, og da spørres det ikke. Gjelder også bilder lagt ved fra Bilder (Tor 6.12.2026).
- Kladder tar vare på bilder og vedlegg (Tor 6.12.2026): på telefonen/Macen (filene i mappa KladdFiler, `KladdFil` i LocalDrafts.swift), i minimerte utkast, og i Kladd på serveren – åpnes en kladd derfra, settes bildene inn igjen der teksten har «[Bilde]», og vedleggene kommer med.
- Mac: andre filer enn bilder kopiert i Finder legges ved i vedleggsraden.
- Kode: `Models/LimInnBilde.swift`, `InnlimtBilde` i `Services/RikTekst.swift` (felles med Mac), `LimInnTextView` / `LimInnNSTextView`.
## Vedtatt (Tor 6.12.2026) – lim inn bilde i utkast
- Har du kopiert et bilde, gir Lim inn (iPhone) / ⌘V (Mac) i teksten i skrivevinduet et vedlegg i vedleggsraden, ikke et bilde inni teksten (ren tekst kan ikke vise bilder). Lim inn vises i menyen også når det bare ligger et bilde på utklippstavla. Er det vanlig tekst der, limes teksten inn som før. Mac: filer kopiert i Finder legges også ved. `Models/LimInnBilde.swift`, felles med Mac.

## Vedtatt (Tor 6.12.2026) – reaksjoner og viktig
- **Reaksjoner** (Tor: «Brev må støtte reaksjoner»): en reaksjon er ikke et eget kort i samtalen, men et merke nederst til venstre i kortet den hører til (😊 Stine Høivik, 👍 2), som i Gmail. Dine egne er blå. Knappen «reager» (smilefjes med +) står i samme linje, Svar og Videresend til høyre. Trykk gir en liten rad med emojier (som tapback i Meldinger). Mac: samme rad under e-posten. `Models/Reaksjon.swift`, felles med Mac.
- Reaksjoner sendes i Gmails format (`text/vnd.google.email-reaction+json` mellom tekst og HTML, så andre programmer viser «… reagerte med 😊»), til avsenderen med kopi til de andre. Brev leser også den åpne standarden (RFC 9078). Ingen reager-knapp på nyhetsbrev/e-postlister, automatiske e-poster eller e-post med over 20 mottakere (samme grenser som Gmail).
- I lista står reaksjonen ikke som egen rad: raden viser e-posten det ble reagert på, med «Stine Høivik reagerte med 😊» som forhåndsvisning.
- **Viktig:** rødt «!» i lista og i e-posten når avsenderen har merket den viktig (Importance/X-Priority/Priority). «Merk som viktig» velges i Send senere-arket (iPhone) og Send senere-menyen (Mac); klokka får da et «!».

## Vedtatt (Tor 6.12.2026, kveld) – kalendersvar, flaggfarger, lesekvittering
- **Kalendersvar** (i invitasjonskortet, iPhone og Mac – `Models/Kalendersvar.swift`): svar på invitasjoner du har sendt vises som «Stine Høivik har svart ja» i grønt/oransje/rødt, uten Ja/Kanskje/Nei-knapper. Avlyst møte som står i kalenderen din får «Fjern fra kalenderen» (ellers «Står ikke i kalenderen din»). Er møtet endret etter at du svarte (høyere SEQUENCE), står det i oransje «Svar på nytt», og et nytt Ja flytter møtet i kalenderen.
- **Flaggfarger:** «Fest» er det samme som stjerne i Gmail og flagg i Apple Mail/Outlook (har alltid synket). Nytt: «Fest med farge» i menyen ved Fest (langt trykk / «…» / høyreklikk) med Apple Mails sju farger, lagret på serveren som $MailFlagBit0–2. Festenåla i lista får fargen. `Models/Flaggfarge.swift`.
- **Lesekvittering:** ber avsenderen om kvittering, vises en oransje rad over teksten (som signaturvarselet) med «Send kvittering» / «Ikke send». Sendes aldri av seg selv; svaret merkes med $MDNSent så du ikke blir spurt igjen. «Be om lesekvittering» velges i Send senere, ved «Merk som viktig». `Models/Lesekvittering.swift`.

## Vedtatt (Tor 6.12.2026, natt) – avmelding, autosvar, falsk avsender
- **Avmelding:** ettklikk (RFC 8058) var på plass. Nytt: har avsenderen bare en e-postadresse for avmelding (mailto:), sender Brev avmeldingen for deg fra kontoen e-posten kom til, som Gmail.
- **Autosvar** (fraværsmeldinger, kjent på Auto-Submitted/X-Autoreply/Precedence og emner som «Automatisk svar»): lite grått «Autosvar»-merke i lista, ingen poeng når de arkiveres, og de fjerner ikke «Påminn meg hvis ingen svarer». `Models/Autosvar.swift`.
- **Falsk avsender:** rød rad «Avsenderen kan være falsk» over teksten (iPhone og Mac) når navnet viser en annen adresse enn avsenderen, eller når DMARC feilet for et domene som ber om karantene/avvisning og ARC ikke bekrefter videresending. Bevisst forsiktig, så vanlig e-post (også videresendt fra sparhell) ikke får varsel. `Models/FalskAvsender.swift`.

## Google-lenker åpnes som riktig konto (Tor 7.12.2026)
Lenker til Google (Dokumenter, Regneark, Disk …) i en e-post åpnes som Gmail-kontoen e-posten kom til, ikke som kontoen nettleseren i Brev sist var logget inn med. `Nettleser.forKonto` (delt med Mac) legger `authuser=<kontoens adresse>` på lenka. Første gang for en konto ber Google om innlogging i Safari-arket; etterpå huskes den.
## Vedtatt (Tor 7.12.2026) – ☰ viser mapper, konto i undermeny
- ☰-menyen (øverst til venstre) viser ikke lenger bare innboksene. Den viser alle mappene: Innboks, Festet, Utsatt, Innstillinger, Kladd, Sendt, Arkiv, Søppelpost, Papirkurv, Utboks og filtrene. Innstillinger står rett under Innboks-gruppa så den synes uten å rulle, og «Ulest» er fjernet (Tor 7.12.2026) (Tor: innboksvalget gjorde ingenting når han sto i Sendt).
- Trykk på en mappe går rett til felles mappe (alle kontoer). Kontoen velges i én rad nederst, «Konto: Alle ›», med «Alle kontoer» og hver konto; den bytter konto og blir i samme mappe. Vises bare med flere kontoer (Tor 7.12.2026, erstatter undermeny per mappe: Apples meny kan ikke ha egen pil på raden).
- «Innboks ⌄» (tittelen) er som før: ett trykk bytter mappe og beholder kontoen som er valgt.
- Mac er uendret: sidemenyen har alt mappene samlet og per konto.

## Google-dokumenter vises som PDF i Brev (Tor 7.12.2026)
Lenker til Google Dokumenter, Regneark, Presentasjoner og filer i Disk åpnes ikke i nettleseren, men hentes som PDF (som kontoen e-posten kom til) og vises i et ark (`Models/GoogleDokument.swift`, felles med Mac). Verktøylinja: Ferdig, Del, og ⋯ med «Åpne i Møter» (bare når navnet ser ut som protokoll/saksliste/innkalling/referat) og «Åpne i nettleseren». Brev ber om lesetilgang til Disk (`drive.readonly`); kontoer logget inn før 7.12 får «Gi tillatelse» første gang. «Åpne i Møter» laster PDF-en opp som i «Del → Møter» (Claude finner møtet) og åpner `moter://dokument/<id>`. Har innboks-kjøringen allerede lest protokollen inn i et møte (dokument-ID-en står i mote_moter.kilde eller mote_dokumenter.kilde), åpnes det møtet rett med `moter://mote/<id>` – ingen ny opplasting og ingen KI-kostnad.

## Vedtatt (Tor 7.12.2026) – utlegg med kvitteringer sendes bare til Fiken
- Tor: «i Brev skal det bare stå at det skal sendes til Fiken. Mens i Regnskap som mottar den må den da forstå det som ett kjøp.»
- E-post med reiseregning/utleggsskjema + kvitteringer (minst to vedlegg, `Fiken.erUtgiftsdekning`) får det vanlige Fiken-kortet med teksten «Utlegg med kvitteringer – send til Fiken». «Send til Fiken» virker som før; i tillegg merker Brev e-posten i Supabase (RPC `regnskap_soknad_ny`: Message-ID, emne, avsender, filnavnene), så Regnskap viser filene som én søknad. Brev viser ingen linjer, kontoer eller beløp.

## Vedtatt (Tor 7.12.2026) – «Ikke spam» i Søppelpost
- Hver rad i Søppelpost har en liten grønn rund «Ikke spam»-knapp (bare ikon, skuff med pil) **til venstre** på raden. Først var den stor med tekst til høyre, men den ble for lett å treffe når Tor ruller med høyre tommel (Tor 7.12.2026). Bare i Søppelpost, ellers er lista som før.
- Trykk: e-posten (hele samtalen) og kopiene med samme Message-ID i de andre kontoene flyttes til innboksen på serveren, men **raden blir liggende i lista, grønn, med hvitt hakemerke i knappen** – lista hopper ikke (Tor 7.12.2026). Radene forsvinner fra Søppelpost først når du går ut av mappa. Gmail lærer av det. Boble nederst: «Ikke spam · alltid fra <adresse/domene> · Angre» (5 s).
- Samme e-post i flere kontoer (sparhell videresender til torsparhell-Gmail) vises som **én rad** i Søppelpost (Gmail-kopien foretrekkes) (Tor 7.12.2026).
- Avsenderen lagres i `brev_ikke_spam`. Offentlige avsendere (stortinget.no, kommune.no, nav.no o.l., `IkkeSpam.tryggeDomener`) lagres som hele domenet, alle andre som enkeltadresse (Tor: «Stortingets mailer må være whitelistet, ellers enkeltadresser»). Angre fjerner en adresse, men aldri et offentlig domene.
- Edge-funksjonen `brev-spam`: avsendere på lista flyttes aldri til Søppelpost, og e-post fra dem hentes tilbake fra Søppelpost i alle kontoene ca. hvert 10. minutt. Nattsjekken (04:17 UTC) flytter e-post i Søppelpost som er svar i en samtale du har, eller er fra noen du har skrevet til, og legger avsenderen på lista. Ingen KI-kostnad.
- Mac: samme knapp på raden, «Ikke spam» i høyreklikkmenyen og boble med Angre (⌘Z) nederst. `Models/IkkeSpam.swift` er felles.


## Vedtatt (Tor 7.12.2026) – regelpakker (de gamle Gmail-filtrene)
- De 174 gamle Gmail-filtrene fra batblib ble til 138 regler i pakken «Gamle Gmail-filtre», delt i 9 grupper. De gjelder alle kontoer. Pakken vises som én linje øverst i Regler (iPhone) / Innstillinger → Regler (Mac) og åpner `RegelPakkeVisning` (`Models/RegelPakkeVisning.swift`, felles med Mac).
- Tor valgte skisse B: sortert etter om filtrene fortsatt treffer. Det skal være tydelig hva som er knapper: pil = åpner, bryter = av/på, farget tekst = knapp, grå tekst = bare info.
- Treffene telles med IMAP-søk i alle kontoene (Gmail: «Alle e-poster»), uten KI (`TreffTeller`, `MailService.tellTreff`). Testmodus: reglene er av (`enabled = false`) og `pakkeOnsketPa` sier hva de skal være når testen slås av, så push-serveren og eldre versjoner ikke gjør noe med dem. Bank og betaling (og «Mega») er av fra start.
- Nye pakker legges i Supabase-tabellen `brev_regelpakker` (kompakt format, se `RegelPakkeImport`); den første enheten som synker regler, importerer dem.

## Vedtatt (Tor 7.12.2026) – nye detaljer om en hendelse som alt står i kalenderen
- **Skisse A:** står hendelsen alt i en av dine egne kalendere, og e-posten har noe som mangler der (sted, annen starttid, program med klokkeslett), vises kortet «Nye detaljer om «…»» øverst i e-posten i stedet for «Står alt i kalenderen». Oransje stiplet kant som de andre forslagene.
- Hver endring på egen linje: feltnavn, det gamle overstreket, det nye under. Trykk på linja slår den av og på. Tittel er slått av som standard; tid bare på når navnet stemmer.
- **Oppdater** (farget) og **Ikke nå**. Ingenting endres før du trykker Oppdater. Notatet får programmet lagt til nederst, med «Fra e-post «emne» – avsender». **Påminnelser røres aldri** (Tor 7.12.2026).
- Felles kort for Brev og Almanakk, iPhone og Mac: `felles/Kalender/Endringsforslag.swift`. Forslaget lagres i `kalender_endringsforslag`, så Almanakk viser det i hendelseskortet til du har svart.
- `brev://epost?id=…&mid=…` åpner e-posten (fra «Åpne e-posten» i Almanakk), på iPhone og Mac.

## Ryddet historikk og «Vis original» (Tor 7.12.2026)
- Brev rydder sitert historikk (hoder til én linje, signaturer foldet, INTERN fjernet) – `Historikk.ryddJS`.
- Har Brev endret noe i en e-post, står «Ryddet av Brev · Vis original» nederst i kortet (Mac: over svarknappene). «Vis original» bytter på stedet til e-posten uendret («Original, uendret · Vis ryddet»).
- «Vis original» i kortets ⋯-meny (Mac: høyreklikk på overskriften / «Kilde …») åpner arket Original med Slik den kom / Ren tekst / Kilde (`Models/OriginalArk.swift`, delt iPhone/Mac).

## Vedtatt (Tor 7.12.2026) – «Betal i Fiken»
- Tor: «Slike er veldig viktige at jeg får lagt til i Fiken og betalt med en gang, at de ikke blir glemt der.» Valgte skisse A: Regnskaps føringsside som ark inne i Brev, med «Fortsett i Regnskap».
- Raden ligger under Fiken-kortet (`BetalIFikenRad`), for vanlige fakturaer (ikke kontingentfordeling, utlegg med kvitteringer eller e-post du har sendt selv). Blå knapp «Betal i Fiken»; status etterpå: oransje til betalingen er sendt til banken og godkjent, grønn «Betalt i Fiken».
- Arket er den SAMME siden som «Bokfør kjøp» i Regnskap (felles/Regnskap/BokforView.swift) – ikke en kopi. Nederst: «Registrer og legg til utbetaling» (farget) og «Fortsett i Regnskap».
- Etter registrering: Fikens egen side for kjøpet i Brev. Tor trykker «Betal» og godkjenner med SMS (det kan ikke appen gjøre). Status i tittelfeltet, ikke en egen linje.
- Gjøreliste får et gjøremål to dager før forfall hvis regningen ikke er sendt til banken (Supabase `regnskap_regninger_sjekk`, hver morgen).
- Mac: samme rad under e-posthodet (ReaderView) og samme ark; «Fortsett i Regnskap» finnes ikke på Mac (Regnskap er bare iPhone).


## Vedtatt (Tor 8.12.2026) – nye svar i åpen samtale
- Kommer et svar mens samtalen står åpen, dukker det opp nederst med en gang (live), uten å lukke og åpne. Ligger det utenfor skjermen: liten boble nederst «↓ Nytt svar fra X» (samme stil som angre-boblen), trykk ruller ned. Ingen boble for dine egne svar. Gjelder også Mac.

## Vedtatt (Tor 9.12.2026) – vedlegg i samtalen og arkiverte e-poster
- **Arkiverte e-poster tidligere i samtalen** hentes fra arkivet / «Alle e-poster» og står øverst, sammenfoldet, som i Spark. Et «Sv:» står aldri først bare fordi e-posten det svarer på er arkivert.
- **Linja «4 vedlegg · 3 i Møter»** står rett under emnet i samtaler med flere e-poster (valgt skisse: topplinja fra den kompakte, boblene fra A). Sammenfoldet er den én linje; trykk folder ut alle vedleggene i samtalen som bobler (filnavn uten endelse, fornavn · dato, «I møtet» eller «Legg i møtet»). Siste boble er møtet, «Åpne i Møter». Trykk på en boble åpner vedlegget, og du blar gjennom alle. Hold inne: «Vis e-posten det kom med». «Legg i møtet» legger fila i møtet med en gang, med «Angre» i boblen i 6 sekunder. E-postkortene er som før. iPhone og Mac (`Models/SamtaleVedlegg.swift`, felles; SQL-funksjonen `brev_vedlegg_i_moter`).

## Eldre navn på adresser som går på omgang (Tor 10.12.2026)
Foreningen flytter e-postkontoer videre ved vervbytte. Et navn du gir en adresse kan gjelde fra en dato; e-post sendt før får det eldre navnet (tabell `brev_navn_tidligere`, synkes mellom iPhone og Mac). Endre navn viser delen «Navnet har skiftet person» bare når navnet i e-postene har skiftet person, eller et eldre navn er lagret. Kontakter og Google-kontakter får bare det nyeste navnet.

- **Følg opp etter sending** (Tor 11.12.2026, skisse A): det sendte kortet nederst i samtalen har linja «Påminn meg hvis ingen svarer» (meny: om 1 dag / 3 dager / 1 uke, Fjern påminnelsen). Når valgt: «Påminner fre. 14.12 hvis ingen svarer». Mac: samme linje på raden i Utboks. `Models/FolgOppLinje.swift`. Valget under Send senere i skrivevinduet er beholdt.

## Redesign 12.12.2026 (Tor: «kjør på, kan angres»)
- **Arket «Sending»** (før «Send senere», klokkeknappen i skrivevinduet): øverst bryteren «Påminn meg hvis ingen svarer» (på = «Om 3 dager», med valgene Om 1 dag / Om 3 dager / Om 1 uke som knapperad under), så «Merk som viktig» og «Be om lesekvittering», så «Send senere» med tidene og «Velg tidspunkt …», nederst «Send og arkiver». Valgt påminnelse står som en linje over teksten i skrivevinduet («Påminner fre. 14.12 hvis ingen svarer»); trykk på linja åpner arket. Mac: menyen heter «Sending» og har samme rekkefølge; hjelpeteksten på knappen sier hva som er valgt.
- **Regler og Filtre:** «Endre»-knapp (systemets) i søylen for rekkefølge og sletting. Sletting (sveip, Endre, langt trykk «Slett regelen»/«Slett filteret») gir angre-boblen. En regel eller et filter du har fra før, lagres av seg selv ved Tilbake og appbytte – «Lagre» finnes bare for nye. «Flytt til mappe» uten mappe eller «Videresend til» uten adresse kan ikke lagres: «Lagre» er grå, og det som mangler står under handlingene (`MailRule.mangler`). Mac: minus og «Slett regelen» gir angre-boblen; arket har fortsatt Avbryt/Lagre (Avbryt betyr avbryt).
- **Kontoer:** sletting spør først, med knappen «Slett kontoen fra Brev» (iPhone: Endre/sveip i Innstillinger; Mac: minus).
- **Mac:** angre-boblen nederst i lista vises nå også etter Arkiver og Slett («Arkivert · Angre», ⌘Z), ikke bare «Ikke spam».

## Vedtatt (Tor 12.12.2026) – skann og ta bilde i skrivevinduet
- Legg ved-menyen (bindersen i søylen og i linja over tastaturet) har fire rader: Bilder, Filer, **Skann dokument**, **Ta bilde** (godkjent skisse). De to siste står også i boksen «Ingen vedlegg», og skjules når enheten ikke har kamera.
- Skann bruker Apples dokumentskanner; alle sidene blir ÉN PDF, «Skannet dokument 12.12.2026.pdf». Ta bilde legges ved som bilder fra Bilder («Bilde N.jpg»; størrelsen velges ved Send som før). `Views/KameraVedlegg.swift`.
- Mac: «Søk» (⌘F) øverst i menyen Postkasse setter markøren i søkefeltet over lista. Skann/kamera finnes ikke på Mac.

## Skisse 2 valgt av Tor 12.12.2026 – Mac: «Flytt til mappe» og «Til innboks»
- Høyreklikk på en rad i lista: under «Fest» står undermenyen «Flytt til mappe» med kontoens mapper, og «Til innboks» når e-posten ligger i arkivet. Gjelder alle markerte når de ligger i samme konto og mappe.
- Leseren: knappen «Flytt» (mappesymbol) ved siden av «Utsett» åpner samme mappeliste som nedtrekksmeny (`MacFlyttValg`). For arkivert e-post står «Til innboks» der «Arkiver» ellers står, som på iPhone.
- Raden glir ut (indigo med mappesymbol), neste e-post vises, og boblen nederst sier «Flyttet til <mappe> · Angre» – samme tekst og samme `MailStore.move` som iPhone. «Til innboks» har ikke angre (heller ikke på iPhone).
- Mappene hentes i bakgrunnen per konto (`MacState.mapper`). Ingen egen hurtigtast.

## Skisse 9 valgt av Tor 12.12.2026 – iPhone: velg flere e-poster
- «Velg» står øverst i «Innboks ⌄»-menyen (ikke i Kladd). I velgemodus har hver rad en sirkel til venstre (fylt når valgt), og trykk på raden velger eller fravelger i stedet for å åpne. Ingen sveip eller knapper på radene i velgemodus; utenfor er lista som før.
- Søylen viser da bare: **Ferdig** og **Slett** øverst (Slett ikke der tommelen hviler), **Lest**, **Flytt** og **Arkiver** nederst. Handlingen gjelder alle valgte (hele samtalen for en samtalerad), velgemodus avsluttes, og ÉN angre-boble angrer alle: «3 arkivert · Angre», «3 slettet», «3 flyttet til <mappe>».
- Flytt bruker den samme mappelista som ellers (`FolderPicker`). Er alt valgt fra én konto, er lista som før.
- **Rettelse fra Tor 12.12.2026 kl. 14:07 («Flytt skal ta fra alle kontoene til sine respektive mottakerkontoer», 0.166):** er det valgt e-post fra flere kontoer, viser den ene mappelista øverst seksjonen «Alle kontoene» med mappene som finnes i alle de berørte kontoene. Ett trykk der flytter ALLE de valgte – hver e-post til mappa i sin egen konto – velgemodus avsluttes, og boblen sier «3 flyttet til Arkiv · Angre» og angrer alle. Mappene sammenlignes på rollen der den finnes (arkiv, papirkurv, søppelpost, sendt, kladd – vist med appens norske navn), ellers på navnet uten hensyn til store/små bokstaver og uten «INBOX.»/«[Gmail]/» foran. Under står én seksjon per konto, «Bare <kontonavn>», med kontoens øvrige mapper: der flyttes bare den kontoens e-post, og resten står igjen som valgt. Mens mappene hentes står «Henter mappene»; svarer ikke en konto, står feilen fra serveren i lista med «Prøv igjen».
- **Tillegg fra Tor 12.12.2026 kl. 14:13 («Dersom en mappe ikke finnes … pop opp en liten boks», 0.167):** seksjonene «Bare <kontonavn>» er erstattet av ÉN seksjon, «Finnes ikke i alle kontoene». Hver mappe står én gang (også når den finnes i flere, men ikke alle, kontoene), med kontoene som har den i grått under navnet. Trykk åpner systemets valgboks uten tittel, med meldingen «Mappa «Kvitteringer» finnes ikke i Gmail.» (flere: «… i Gmail og Jobb.») og knappene:
  1. «Opprett mappa i Gmail og flytt alle 5» (flere kontoer: «Opprett mappa i 2 kontoer og flytt alle 5»). Mappa opprettes med samme navn i kontoene som mangler den (IMAP CREATE, `MailService.opprettMappe`; hos Gmail blir den en etikett; kontoer som har mappene sine under «INBOX.» får den der), og så flyttes alle valgte, hver til mappa i sin egen konto. Spesialmapper (arkiv, papirkurv, søppelpost, sendt, kladd) opprettes aldri – for dem står ikke denne knappen.
  2. «Flytt bare de 3 som har mappa» – resten blir liggende der de er og står fortsatt som valgt (dekker både «la ligge» og «bare flytt der mapper finnes»).
  3. «Avbryt» – mappelista står oppe, ingenting er gjort.
  Feiler opprettingen i en konto, kommer feilen fra serveren med kontonavnet («Fikk ikke opprettet mappa «Kvitteringer» i Gmail: …», lagres i Feillogg); e-postene i den kontoen blir liggende og står valgt, de andre flyttes. Angre-boblen er som før («5 flyttet til Kvitteringer · Angre») og flytter e-postene tilbake; **en mappe som ble opprettet, slettes ikke ved angre**. Valgt fra én konto: ingen endring.
- Bytter du mappe eller konto, avsluttes velgemodus. Mac har markering av flere fra før og er ikke endret for denne.

## Aritma-innlogging på Fiken-siden (12.12.2026, felles med Brev)
- **Skissen valgt av Tor 12.12.2026, uten Face ID:** Fiken-siden (`FikenBetalingsside`, felles/Regnskap) har en nøkkel i søylen («Aritma-innlogging»). Den åpner arket «Aritma-innlogging» med Brukernavn og Passord (Avbryt / Lagre, «Slett innloggingen» når den finnes). Dras arket ned, lagres det som er skrevet; Avbryt lagrer ikke.
- Innloggingen ligger i nøkkelringen på denne enheten (`kSecAttrAccessibleWhenUnlockedThisDeviceOnly`, ikke iCloud), ikke delt mellom Regnskap og Brev – lagres én gang i hver app. Ingen Face ID (Tor: telefonen er låst uansett, og SMS-koden kommer til samme telefon).
- Når Aritma (vinduet Fiken åpner) har tomme felt for brukernavn eller passord, fyller appen dem inn og trykker Fortsett. Skriptet sender bare hvilket felt som mangler; passordet sendes bare inn i rammer på Aritmas adresse. SMS-feltet merkes som engangskode, så iPhone kan foreslå koden fra Meldinger.
- Status står i undertittelen: «Trykk nøkkelen for å lagre Aritma-innloggingen», «Fyller inn Aritma-innloggingen», «Skriv koden fra SMS-en», og «Aritma godtok ikke passordet – trykk nøkkelen» (da fylles ingenting mer inn før innloggingen er endret).
