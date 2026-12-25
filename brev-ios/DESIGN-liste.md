# Design – Brev: Innboks, søk, mapper, regler og velgemodus

Flyttet uendret fra `DESIGN.md` 12.12.2026, eldst først. **Nyere seksjoner går foran eldre** når de sier noe annet. Reglene for hele appen står i `DESIGN.md`.

## GJELDER NÅ (sammendrag – les dette først)
Skrevet 12.12.2026 ut fra seksjonene under og et søk i koden. Sier sammendraget og en seksjon forskjellige ting, gjelder den NYESTE seksjonen og koden – rett da sammendraget. Ny beslutning: ny seksjon nederst OG oppdater punktet her.
- **Søk:** i topplinja står «Søk» som et felt du trykker på, og «Innboks ⌄» står alltid. Mens du søker, står søkefeltet fast på egen linje i full bredde over lista, også når treffene rulles, og linja under tittelen sier hvor det søkes i stedet for poengene (23.12). Forslagene (kontakter først, så nylige søk) blir stående når rulling legger ned tastaturet; bare krysset, Søk eller et valg avslutter dem (23.12). «Innboks» gir innboks og arkiv, aldri det som bare er sendt; «Alle mapper» gir også sendte og egne mapper, men ikke Søppelpost og Papirkurv. «Søk i vedlegg» er bindersen ved «Innboks | Alle mapper» og en bryter i Innstillinger, av fra start (23.12). Treffene er delt inn som innboksen. Velger du et forslag (en person), lukkes tastaturet og navnet står som boble i feltet (12.12, `SokeBobler.swift`). Innstillingen «Søk» velger topplinja, knapp i søylen eller begge. Treffene fra enheten kommer mens du skriver, serverne fyller på uten at radene hopper, og samme e-post er alltid ÉN rad (22.12). Forhåndsvisningslinja viser teksten rundt treffet, eller «I vedlegg: filnavn» (23.12). Eldre treff hentes når du nærmer deg bunnen (23.12). Svarte ikke en konto, står «uten Gmail ↻» under antallet; trykk prøver igjen. «uten e-postkopien ↻» står bare når «Søk i vedlegg» er på, eller når ingen andre svarte: PC-en sover ofte (23.12). Nylige søk lagres ved Søk, valgt forslag og åpnet treff; sveip fjerner ett (23.12). Treff fra e-postkopien på Visning er vanlige rader; kobles til i Innstillinger → «Søk i e-postkopien» (22.12).
- **Raden (22.12, skisse A, mer luft kl. 15:08):** tre linjer. Luften velges i Innstillinger → «E-poster på skjermen», glidende fra 4,5 til 7,5 (standard 5,5, ca. 86 pt): avsender · emne · én linje forhåndsvisning. Til høyre på avsenderlinja: poeng (grønn pille som i Gjøreliste), antall, binders uten filnavn, klokkeslett. Tynn strek mellom e-postene, 12 pt luft over «I dag»/«I går». Fiken vises IKKE i lista; innstillingen «Fiken-knapp i innboksen» (av) gir en liten «→ Fiken» på emnelinja.
- **Lista samler samtaler:** én rad per samtale med antall; sveip gjelder hele samtalen. Utsett gjelder hele samtalen og alle kopier (11.12).
- **☰-menyen** viser alle mappene (Innboks, Festet, Utsatt, Innstillinger, Kladd, Sendt, Arkiv, Søppelpost, Papirkurv, Utboks, filtrene), konto velges i én rad nederst. «Ulest» er fjernet. Mac: sidemenyen som før.
- **Velg flere** (iPhone, 12.12): «Velg» øverst i «Innboks ⌄»; sirkler på radene; søylen har Ferdig og Slett øverst, Lest, Flytt og Arkiver nederst; ÉN angre-boble for alle. Flytt fra flere kontoer: «Alle kontoene» øverst, og «Finnes ikke i alle kontoene» med valgboks («Opprett mappa i … og flytt alle N» / «Flytt bare de M som har mappa» / «Avbryt»).
- **VIP og dempet samtale** (25.12.2026, skisse 3A): «Legg <navn> til VIP» og «Demp samtalen» i menyen ved langt trykk og i leserens valg – ingen egne knapper ved avsenderen. Gul stjerne ved navnet for VIP, grå overstreket bjelle for dempet. Postkassa «VIP» står under Festet i ☰ og «Innboks ⌄». Angre i boblen nederst.
- **Mac:** høyreklikk → «Flytt til mappe» og «Til innboks»; «Flytt»-knapp ved Utsett i leseren; angre-boble.
- **Søppelpost:** liten grønn rund «Ikke spam»-knapp TIL VENSTRE på raden; raden blir liggende grønn til du går ut av mappa; boble med Angre. Samme e-post i flere kontoer = én rad. Offentlige avsendere lagres som domene, andre som adresse.
- **Regelpakker:** «Gamle Gmail-filtre» som én linje øverst i Regler; sortert etter om filtrene treffer; testmodus. I en gruppe har hver avsender en synlig «− Fjern»-knapp i tillegg til sveip, med angre-boblen (12.12).
- **Svar på møteinvitasjoner** (16.12): flere svar fra samme person samme dag er ÉN rad: «Kanskje på 6 møter» (eller «Svar på 6 møter: 4 ja, 2 kanskje»), møtene i linja under (gjentatte med antall). Trykk åpner alle svarene som en samtale med overskriften «Kanskje på 8 møter» og hvert svar som én kort linje (symbol, møte, tid) – trykk på en linje viser hele kortet med uka (16.12, skissen godkjent); sveip gjelder alle. Gjelder bare rader som består av svar alene.
- **Invitasjoner i lista/leseren:** deltakere bak «N deltakere ⌄», liten kalender+-knapp i «NYTT»-linja, ingen stor «Legg i kalender»-knapp.

**Erstattet:** seksjonene «Bare <kontonavn>» i flytt-lista (→ «Finnes ikke i alle kontoene», 0.167) · stor «Ikke spam»-knapp med tekst til høyre (→ liten til venstre) · undermeny per mappe for konto i ☰ (→ én rad nederst) · Send senere som meny (→ ark; står nå i `DESIGN-skrive.md`).

# Historikk – beslutningene slik de ble tatt

## Vedtatt (Tor 2.12.2026, natt) – søk
- Mens du søker, står søkefeltet på egen linje i full bredde øverst i lista (Tor: «da må det dette ned på ny linje så jeg faktisk ser hva jeg skriver»). I topplinjen står «Søk» som et felt du trykker på; «Innboks ⌄» står alltid.
- Søkeresultatene er delt inn som innboksen (I dag, I går, Denne uken, Forrige uke, månedene i år) og eldre år under årstallet.
- Send senere: klokkeknapp i søylen rett under Send (Tor 2.12.2026, valgt framfor å holde inne Send). Knappen åpner et ark med liste (halv høyde), ikke en meny – menyen ble for liten med tastaturet oppe (Tor 4.12.2026).
- Lista samler samtaler: én rad per samtale (nyeste e-post) med antallet ved datoen; sveip gjelder hele samtalen. Kan slås av i Innstillinger («Samle samtaler»).
- Invitasjoner: deltakerne skjult bak «44 deltakere ⌄». «Åpne tilhørende melding» vises ikke når e-posten bare inneholder beskrivelsen som alt står i kortet.
- Uka under invitasjonen: linje øverst med «NYTT» + tittel og tid i oransje, eller «Står alt i kalenderen» i grønt. Andre hendelser i uka dempes. Ligger møtet alt i kalenderen (samme navn, lignende navn eller samme tid), vises den hendelsen i oransje med hake, og «Legg i kalender» blir «Står i kalenderen».
- Invitasjon: ingen stor «Legg i kalender»-knapp i kortet (Ja legger møtet inn). I stedet en liten kalender+-knapp til høyre i «NYTT»-linja over uka (Tor 2.12.2026).

## Vedtatt (Tor 7.12.2026) – ☰ viser mapper, konto i undermeny
- ☰-menyen (øverst til venstre) viser ikke lenger bare innboksene. Den viser alle mappene: Innboks, Festet, Utsatt, Innstillinger, Kladd, Sendt, Arkiv, Søppelpost, Papirkurv, Utboks og filtrene. Innstillinger står rett under Innboks-gruppa så den synes uten å rulle, og «Ulest» er fjernet (Tor 7.12.2026) (Tor: innboksvalget gjorde ingenting når han sto i Sendt).
- Trykk på en mappe går rett til felles mappe (alle kontoer). Kontoen velges i én rad nederst, «Konto: Alle ›», med «Alle kontoer» og hver konto; den bytter konto og blir i samme mappe. Vises bare med flere kontoer (Tor 7.12.2026, erstatter undermeny per mappe: Apples meny kan ikke ha egen pil på raden).
- «Innboks ⌄» (tittelen) er som før: ett trykk bytter mappe og beholder kontoen som er valgt.
- Mac er uendret: sidemenyen har alt mappene samlet og per konto.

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

## Designvalg fra feiljakten (Tor 12.12.2026, krysset «Ja, gjør dette» på tegnet skisse)
- **Regelgruppe:** hver avsender har en synlig knapp «− Fjern» til høyre på raden, i tillegg til sveip og langt trykk. Fjerning gir angre-boblen som før. iPhone og Mac (felles `Models/RegelPakkeVisning.swift`).

## Mac: alternativt design «Magasin» (Tor 13.12.2026, tegnet skisse v3, «bygg dette som et alternativt design vi kan teste»)
- Bryter i verktøylinja (to knapper side om side, som visningsvalget i Finder) og «Bytt til Magasin/Klassisk» i menyen Postkasse (⇧⌘M). Klassisk er standard. Koden: `brev-mac/BrevMac/MacMagasin.swift`.
- **Ingen venstremeny** («i vår magasinmal liker vi ikke venstremenyer»). Postkasser, filtre, mapper og kontoer ligger i tittelmenyen «Innboks ⌄», som ☰ på iPhone. ⌘1–6 virker som før. «Hent ny e-post» står i verktøylinja.
- **Mørkeblå topp** (#042C53, Brevs blå slik Møter har indigo): dagen som stort tall i serif, ukedag · måned · postkasse, antall e-poster i serif, og dagens poeng. Uten gjøreliste-innlogging står «Logg inn i gjørelista» der i stedet.
- **E-postene er rader, delt etter dato** som på iPhone (I dag, I går, Denne uken …). ALDRI fliser og ALDRI grupper etter type (folk/nyhetsbrev/fakturaer) – Tor avviste begge. Dato-skillene og emnene i serif, to linjer forhåndsvisning, litt mer luft. Sveip, høyreklikk og alt på radene er som i Klassisk.
- **Åpnet e-post fyller vinduet** (fokus som i Møter). «‹ Innboks» oppe til venstre eller ⌘[ går tilbake. ⌘-/⇧-klikk velger flere uten å åpne. Emnet stort i serif med datoen over.
- Bare på Mac, som Magasin i Møter.



## Vedtatt (Tor 16.12.2026) – svar på møteinvitasjoner samlet
- Seks «Tentative: Styremøte» fra Aleksander ble seks rader. Nå blir alle svar (Accepted/Tentative/Declined, Godtatt/Foreløpig/Avslått) fra samme avsender samme dag én rad. Emnelinja sier svaret og antallet, linja under lister møtene. Ingen ny skjerm: trykk åpner dem som samtale, sveip arkiverer alle. Kjennes igjen på emnet (`MailStore.kalenderSvar`), sammenslåingen skjer i `collapseThreads`, teksten i `svarOppsummering`. Samme på Mac.
- Vedleggsmerket i lista bryter heller enn å kutte med ellipse, og et bilde med rar filendelse (Outlooks «…templateTenant») vises som «Bilde».
- Leseren for samlede møtesvar (skissen godkjent av Tor 16.12.2026: «Ja»): overskriften er oppsummeringen, hvert svar er én kort linje (`MoteSvarLinje`: ✓ grønn / ? oransje / ✕ grå, møtet, «ons. 3. feb 2027 kl. 09:00», pil), ingen kort åpne fra start, ingen rulling til nyeste. Klikk/trykk viser hele kortet med uka. Invitasjoner du selv får, er som før. Likt på iPhone og Mac.

## Vedtatt (Tor 22.12.2026) – raskt søk uten doble
- Utseende og oppsett er uendret. Søket leter i hele teksten på enheten, også uten nett.
- Samme e-post i Innboks, «Alle e-poster», Sendt og videresendt fra tor@sparhell.no vises én gang. Vist kopi: konto som vises i Brev, så Innboks, så kontoen e-posten gjelder (riktig svaradresse).
- En rad som alt vises, byttes eller flyttes ikke når flere treff kommer. Nye settes inn på datoen sin.

## Vedtatt (Tor 22.12.2026) – tettere innboks (tegnet skisse A)
«i Spark ser jeg 6, neste 7 e-poster. I Brev ser jeg 4. Det er for liten info density.» Mål: minst sju på den ytre skjermen.
- **Raden** er tre linjer og ca. 72 pt: avsender (17 pt), emne, én linje forhåndsvisning. Luft over og under er 4 pt (var 10). Bare varsler (regel som feilet, «Bare i …», svar på møter) gir en linje til.
- **Binders uten filnavn** ved klokkeslettet. Navnene står i e-posten, og leses opp av VoiceOver.
- **Fiken er borte fra lista** («Det holder at den er inni e-posten under header»), både knappen, «Sendt til Fiken» og «Til <hytte>». Innstillinger → «Fiken-knapp i innboksen» (av fra start, også for den som hadde den før; lagres på hver enhet) gir den tilbake på emnelinja, med 44 pt trykkflate (`Models/FikenILista.swift`).
- **Tynn strek** mellom e-postene, ikke over datooverskriftene. «I dag»/«I går»: 6 pt over, 2 pt under.
- **Poengmerket** er grønt som i Gjøreliste, ikke oransje. «✓ N» når det er gjort, som før.
- **Gjøremålet øverst:** tittel 16 pt, linja under som før, høyde 44 pt.
- **De største tekststørrelsene:** merkene og Fiken får egne linjer, så ingenting klemmes.
- **Mac:** det samme, men Magasin beholder to linjer forhåndsvisning. Innstillinger → E-postlista har «Samle samtaler» og «Fiken-knapp i innboksen».

## Vedtatt (Tor 22.12.2026 kl. 15:12) – mer luft, og «E-poster på skjermen»
Tor: designet og oppsettet «så faktisk kjempebra ut», men sju e-poster ble for tett. Han vil velge antall i stedet for piksler, med glidende overgang («5,5 da, eller 6,5»), og standarden skal være «5-6».
- **Innstillinger → «E-poster på skjermen»:** glidebryter fra 4,5 til 7,5, med tallet ved siden av. Standard 5,5. `ListeLuft` (`SettingsStore.swift`) regner ut luften. De tre linjene i raden er like hele veien.
- Regnet for den ytre skjermen med vanlig tekststørrelse og to datoer synlig. Større tekst eller varselrader gir færre.
- **Mac:** samme bryter heter «Luft mellom e-postene», fra Luftig til Tett.

## 22.12.2026 – «Søk i e-postkopien» i Innstillinger (`VisningSeksjon.swift`, felles for iPhone og Mac)
- Bestilt gjennom hovedchatten etter Tors «Tailscale installert på iOS og visning». Tor har ikke sett skisse; det er vanlige rader rett under «Søk», og ingen etablert skjerm er endret.
- **Ikke koblet:** iPhone har «Skann kode» (systemets skanner, `KodeSkanner.swift`). Mac har ingen skanner, bare «Skann koden i Brev på iPhone. Da kobles Mac-en til av seg selv.»
- **Koblet:** «Koblet til Visning» / «Får ikke kontakt nå», bryteren «Søk også i e-postkopien» og «Fjern» (med en gang, angre-boble). Gjelder begge enhetene.
- **Treffene** er vanlige rader på datoen sin, uten merke. Ligger e-posten ikke i indeksen på enheten, hentes den fra serveren etterpå. Søket venter aldri.
- Ingen lenke eller URL-skjema kan sette adressen. Ikke legg til det: da kan en nettside peke søket et annet sted.

## Vedtatt (Tor 23.12.2026) – søket
- «jeg tror ikke at jeg ønsker å søke i vedlegg som standard. Da må jeg i så fall ha en toggle for det»: bryteren «Søk i vedlegg», av fra start. iPhone: bindersen på linja med «Innboks | Alle mapper», og med tekst i Innstillinger → Søk. Mac: avkryssing ved antall treff, og i Innstillinger. Filnavn søkes det alltid i.
- «nå søkte jeg jo også i Innboks og du ga meg Sendte e-poster da, som er feil»: fra Innboks er en sendt e-post bare med når samtalen også har mottatt e-post. Arkiverte er med som før.
- «jeg har da søkt på Leder og Nestleder kommer opp? Det er feil»: et søkeord treffer fra starten av et ord, i alle felt («leder» finner «lederen», ikke «nestleder»; «møte» finner ikke «styremøte»).
- «Når den er blitt innkapslet slik betyr det at jeg bare skal få opp e-poster som den kontaktinfoen har sendt meg»: kontaktboblen er et filter på nøyaktig den avsenderadressen. Ord etter boblen søkes i de e-postene. I Sendt og Kladd betyr boblen mottakeren.
- Egne e-poster i treffene viser «Til: …» eller «Kladd: …» i stedet for Tors eget navn.
- «Der ser du hva som skjer når søkefeltet er gjemt»: feltet står fast hele søket. Lista glir bare når noen få rader endres, aldri når søket åpnes eller lukkes. Tett bakgrunn bak tittelen, så rader aldri synes gjennom «Innboks».
- Kontaktforslag: starten av et ord foran midt i ord, så de han har mest og nyligst kontakt med. Kilder: hele søkeindeksen, Kontakter og dem han har skrevet til. Kontaktene står over nylige søk, fordi det bare er plass til et par rader over tastaturet.

## 23.12.2026 – resten av gjennomgangen av søket (iOS 0.251 / Mac 0.208)
Bestilt av Tor («sett en opus agent til å fikse feilene etterpå»). Valgene under er tatt av hovedchatten på Tors vegne, uten skisse. Han kan omgjøre dem.
- **V1:** ren ordstart. **V5:** Søppelpost og Papirkurv er utenfor «Alle mapper». **V6:** ingen nye forslagsrader. **V7:** nyeste først.
- **V4:** samme rad og høyde. Linja viser teksten fra et par ord før treffet når ordet ikke alt står i emnet, navnet eller den vanlige forhåndsvisningen. Står ordet bare i et vedlegg: «I vedlegg: filnavn». Lages bare av det som ligger på enheten, i bakgrunnen.
- **Ufullstendig svar:** liten tekst under antallet («uten Gmail ↻», «uten 2 kilder ↻», uten nett «bare fra telefonen ↻»). Ingen popup og ikke feilbanner. Ingen treff og ufullstendig svar: tom-visningen sier hvorfor, med «Prøv igjen».
- **Flere treff:** 250 om gangen. «250+ treff» til alt er hentet. Nye rader kommer bare under dem som vises. Stopper det, står «Hent flere» nederst.
- **Nylige søk** viser navnet på personen, ikke `fra:adresse`. «Tøm nylige søk» finnes også på Mac, i Innstillinger → Søk (ikke i forslagene: der er det ikke sikkert at en knapp virker).
- **Søkespråket:** `-ord`, `-"to ord"`, `-fra:`, `har:vedlegg`, `vedlegg:navn`, `før:1.12.2026`, `etter:1.12.2026`. To kontaktbobler betyr en av dem. Likt i alle kildene.
- **Kontrollen samme dag (0.252 / 0.209):** PC-en som sover, nevnes bare når «Søk i vedlegg» er på eller ingen andre svarte. Får ikke antallet plass ved «Innboks | Alle mapper», står det på linja under; er mappenavnet for langt, heter valget «Denne mappa». En valgt person blir alltid en boble, foran ordene. Egne navn treffer også bare fra starten av ord. `-ord`: en e-post der teksten ikke er lest ennå, vises først når serveren har svart. Bytter Tor mappe, lukkes forslagene.
- Felles for iPhone og Mac: `Models/Sokeforslag.swift` (forslagene, antallet, det som mangler og tom-visningen).
- **Ikke endret:** tallet på samtaleraden i et søk er antall treff i samtalen, fordi sveip gjelder nettopp dem. Mac samler ikke samtaler i søk.

## Mac Magasin: liste til venstre og blå topp over hele vinduet (Tor 23.12.2026, tegnet skisse, «ja»)
- Forsiden og e-posten er samme skjerm: innbokslista (340 pt) til venstre, åpnet e-post til høyre. Erstatter «åpnet e-post fyller vinduet» og ⌘[.
- Den blå toppen går over hele bredden, også verktøylinja: dato, antall og poeng over lista, avsender og emne over e-posten. Emnet kuttes aldri.
- Fortsatt ingen venstremeny: postkassene ligger i «Innboks ⌄».

## Vedtatt (Tor 25.12.2026) – VIP og demp samtalen på iPhone (skisse 3A)
Tor fikk to tegnede varianter (A: i menyene, B: synlige knapper ved avsenderen) og valgte A. B ble anbefalt; ikke legg til knapper ved avsenderen uten at han ber om det. Samme ord, symboler og merker som på Mac.
