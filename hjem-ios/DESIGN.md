# Design – Hjem

> Les først `design/IOS-DESIGNREGLER.md` (felles for alle iOS-appene) og designreglene i `CLAUDE.md`. Denne fila har beslutninger bare for denne appen. Endre ikke noe som står her uten at Tor har bedt om det. Før endringer i `design/ENDRINGSLOGG.md`.

**Farge:** systemets blå.

## GJELDER NÅ (28.12.2026, versjon 0.8.0) – les dette først; resten er historikk
- **Innlogging (29.12.2026):** passkey, eller passord og kode. Se «Innlogging» nederst.
- **Forsiden er ren.** Forklaringer («hvorfor ser jeg dette»), valg og knapper hører hjemme i Rediger, bak blyanten eller i den store flisa.
- **Veggens oppsett bytter aldri av seg selv.** Alt automatisk er av til Tor slår det på. Unntak: Nær/Borte, Smartflisa, og en sluttid på noe han selv har startet. Claude på veggen er av til han slår den på.
- **Ett trykk legger til en flis**, i sin vanlige størrelse, med Angre. Ingen side imellom. Alle valg har en standard og finnes bak blyanten etterpå. Dra og slipp av e-post er av som standard.
- **Flytt, størrelse, stil, ta bort og menyen har Angre.** Ingen popup.
- **Toppmenyen** (skisse A): Tor, Elisabeth, lås, Rediger, innstillinger, Besøk. Klokka er borte som standard. I Rediger dras alt til ny plass; lås, klokke og veggvelger kan skjules og hentes fram fra «Skjult:». Innstillinger, Ferdig og Besøk kan flyttes, aldri skjules. Lagres for hver vegg. Plassen velges i Innstillinger: alltid (standard), når noen rører skjermen (plassen står, så flisene ikke hopper), nederst, eller skjult bak en strek øverst. I Rediger og Besøk vises den alltid.
- **Bilen:** å låse og lukke virker også på låst vegg, å åpne krever åpen vegg. «Lukk» og Angre for bagasjerommet vises bare når bilen kan lukke selv.
- **Fliser Swift tegner** viser Angre i den samme bobla, og står i «Nylig gjort».
- **Smartflisa** er én samlet, rolig flis (Tor 29.12.2026, skisse 4A): det viktigste stort øverst, så én del for hver app med symbol i appens farge, navn og strek imellom. Temaet farger den ikke, og bare snøen langs kanten er med. Høyden følger innholdet, med mindre «Fast størrelse» er på. 4B (kort i egne farger) er et mulig senere valg.
- **Levende tegninger i Smartflisa** (Tor 29.12.2026): bare den øverste delen har en tegning, under teksten og aldri bak den. Den beveger seg noen sekunder når den dukker opp og hvert femte minutt, også om natta, og står ellers stille. Regler velger tegningen på enheten. Alvorlige avtaler får aldri tegning. Av og på: «Levende tegninger» bak blyanten. Kode: `hjem-rn/smart/motiver/`.
- **Smartflis låst og Smartflis åpen** er to fliser, én for hver vegg. Merket med lås og navn vises bare i Rediger. Innholdet hukes av på samme side, i to kolonner. Låst starter med kalenderen, åpen med kalender, jobb, gjøremål, brev og budsjett. Er veggen låst, vises bare antall brev og prosent av budsjettet.
- **Samme kalendere som det private settet i Almanakk** (Tor 30.12.2026 kl. 00.07; settet heter «Hverdag»). «Kjører tog» fra en annens kalender sto som hans, og stresset ham. Gjelder alle flisene. Endrer han settet, følger veggen med. Avtalene slettes eller endres aldri.
- **Åtte nye fliser** (Tor 29.12.2026 kl. 23.52–23.56, skisse 1, 2, 4 og 5–9): Neste tog, Bursdager, Billetter, Maskinene, Uka som gikk, Sesongen, Strømpris og «Akkurat nå» på Strømbruk. Alle er med i Smartflis åpen fra start, unntatt Strømpris: han har fastpris. Neste tog kommer bare de dagene han har kontordag eller Elisabeth har styremøte. Uka som gikk viser aldri det som ikke ble gjort, Sesongen sier aldri at noe er for sent, og Strømbruk viser aldri kroner.
- **Smartflisa er klokere** (Tor 29.12.2026 kl. 23.33–23.39): vakta vises bare når den er under to døgn unna. Har han fri lenge, står det han skal i fridagene («Fri til 8. januar»). Det som er bra, får større plass i stedet for at det fylles på med noe svakt. Aldri en liste over gjøremål som er gjort: er dagsmålet nådd, vises det grønne kortet fra Gjøreliste med antallet stort, konfetti, ajour-datoen og hvor mange til som flytter den. Husarbeid har eget kort. Et trykk på en linje åpner akkurat den (hendelse, e-post, gjøremål, app); resten av flisa gjør den stor.
- **Kalenderen er live** (Tor 29.12.2026 kl. 23.37): en endring i Almanakk eller Brev skal stå på veggen med en gang, ikke etter to minutter.
- **«Legg til»** (Tor 29.12.2026, skisse A): øverst Smartflisene, det han bruker mest og «Lag din egen», under alle appene som ikoner. Trykk på en app viser flisene som bilder; ett trykk legger til. Søket ligger bak symbolet øverst til venstre. Ingen faner, miniatyr eller knapperader. Tastaturet krymper aldri veggen.
- **Låsen på iPhone er en vanlig bryter** (Tor kl. 18.49, fra appen med bro 5): ett trykk låser eller låser opp, uten finger, og den står til han velger noe annet, også når appen startes igjen. Profilbytte og Besøk endrer ikke valget. iPaden på veggen er som før. Regelen ligger på serveren.
- **Per flis:** «Når veggen er låst» (Skjul, Litt, Vis alltid) og «Vis tittel». E-post og penger er skjult som standard, så de ikke synes ved et uhell.
- **Alle flisene skal etter hvert tegnes i React Native** og kan endres over nett. Swift leverer data, handlinger, innlogging, lås, Bluetooth og bilder. Swift-flisene er reserve til de nye er godkjent.
- «Noe annet», like fliser, senere-lista: se 30.12 nederst.
- **Husarbeid vises ett sted:** står Husarbeid på veggen, er det ikke i Gjøreliste.
- **Synlig og lett å angre, ikke sperrer (Tor kl. 13.44, OVERORDNET):** «Hvis jeg gjør noe uheldig så gjør det heller da mer synlig, lettere å undoe». Aldri hold, kode, bekreftelse eller ekstra trykk mot uhell. Boblen sier hva som skjedde; viktige ting står i 20 sekunder, andre i 6. Tilstanden synes på flisa til den er rettet, også på den minste, aldri i rødt. «Nylig gjort» har de siste 50. Kan noe ikke angres, sies det. Unntak: hold på veggen for Rediger er innarbeidet.
- **Bilen:** ett vanlig trykk på alt. Skjermen melder seg inn selv i bakgrunnen; Tor merker ingenting. Kan den ikke styre bilen, sier flisa hvorfor, og det ordnes i chatten. Aldri lysknapp, hold eller godkjenning (Tor kl. 13.43: «nei det er bare plagsomt»). Uttak som ikke er kontrollert, kan ikke styres.
- **Helse:** bare lesing, bare Tors profil på åpen vegg. Tallene forlater ikke skjermen. Spør først når han legger til en helseflis.
- **Elisabeth:** hennes egne fliser vises på profilen hennes når veggen er åpen. Koden er valgfri og av som standard, og det står «Alle som velger profilen din her, kan se flisene dine» der hun logger inn. Bare hun kan velge at en flis også vises når veggen er låst, eller når Tor er her. Tor bestemmer fra sin iPhone hvilke andre fliser profilen hennes kan bruke.
- **iPad-veggen er lik på iPad og den indre skjermen på iPhone Duo.** Nettsiden får ikke veggen.


## Vedtatt (Tor 30.11.2026)
- **Hjem er iPad-først.** Den henger på veggen og skal gi oversikt med et blikk, på avstand. iPhone og Duo er sekundært.
- Det viktigste på veggen: **været**, **hva vi må huske i dag** og **kalenderen**. Deretter beskjeder og handleliste.
- Store, rolige fliser som leses fra noen meter unna. Ingen små knapper man må lete etter.
- På Duo: to kolonner med skillet ved bretten; «Ny beskjed» uthevet nederst i søylen.

## Veggvisning følger innstillingen (Tor 12.12.2026, valg A)
- Veggvisningen (store fliser) vises **bare når «Visning: Veggskjerm»** er valgt i Innstillinger – ikke etter skjermbredden. Ellers vanlig liste, også på en iPad som står på «Vanlig». Innsiden av iPhone Duo viser fra 28.12.2026 alltid iPad-veggen (se nederst).
- På iPad er standarden «Veggskjerm» så lenge ingenting er valgt, så veggskjermen ikke bytter visning av seg selv.
- Android gjør det samme: klokka på brede skjermer vises bare med Veggskjerm/E-ink. Nettsiden og Mac-appen hadde ikke breddestyrt veggvisning.

## «Ny beskjed» kan rulles (Tor 12.12.2026, designvalg punkt 19)
- Arket «Ny beskjed» kan rulles: «Til», «Tekst», så rull ned til tegneflata – også på den lave ytre skjermen med tastaturet ute. Gjelder iPhone og Android; nettsiden kunne rulles fra før.

## Sparing, Julegaver, Huset og Gjøremål også på iPhone (Tor sa ja 20.12.2026)
- Vanlig visning (ikke veggskjerm): ny seksjon nederst i lista med fire rader: Gjøremål (antall), Sparing, Julegaver og Huset. Hver åpner den samme siden som på Mac – koden er delt (hjem-ios/Hjem/Seksjoner.swift og HjemData.swift, flyttet fra hjem-mac).
- Veggvisningen er ikke endret. iPad på veggen får de nye sidene bare i vanlig visning.
- Kjent svakhet arvet fra Mac: sparemål endres med dobbelttrykk/langt trykk, ingen synlig Endre-knapp (står i designgjennomgangen).

## Handlelista er den felles lista (Tor 21.12.2026, skisse 3A)
- Tor: «Handleliste appen skal definitivt ha felles kodebase så det er mulig å se samme listen på samme måten i Hjem».
- iPhone (vanlig visning): under «Handleliste» i velgeren står én rad (handlekurv, «Handle N ting», varene i grått) som åpner den felles lista som ark (`felles/Handle/`). Før sto varene og feltet «Legg til vare» rett i lista. Huskelista er som før.
- Mac: «Handleliste» i sidepanelet viser den felles lista i stedet for Hjems egen.
- Ikke endret: veggvisningen, oversikten på Mac, menylinjevinduet, widgeten og Siri – de leser og legger til som før (samme tabell). Nettsiden `hjem/` (22.12.2026): Handleliste-flisa ser ut som før, men bruker den felles nettlista (`felles/HandleWeb/handle.js`): avkryssing klapper raden sammen med Angre i boblen (før ble den stående gjennomstreket), «Pleier å kjøpe» som brikker under feltet, og «Hele lista» åpner den felles lista med Handlet.
- Angre: revert commiten «Hjem iPhone og Mac: handlelista er den felles lista».
- 22.12.2026: veggvisningen, oversikten og menylinjevinduet på Mac, widgeten og Siri får handlelista fra den felles datakoden (`Store.handleFraFelles`) – ingenting er endret på skjermen. Android (0.3.12): «Handleliste» viser radene fra den felles lista (sirkel i stedet for avkryssingsboks, en avkrysset vare forsvinner med Angre i boblen), «Pleier å kjøpe» som brikker og «Hele lista».

## Android: Huset og Sparing på forsiden (Tor 22.12.2026: «Og skissene er gode bygg det»)
- Android «Vanlig», én kolonne: «Hjemme» nederst med Huset (hvor mange lys som er på) og Sparing (første mål som ikke er nådd, i prosent – aldri beløp på forsiden). Bare når enheten står på «Tor».
- Huset: lys to i bredden, «Alle av», støvsuger, musikk. Forrige, neste og volum vises bare når noe spilles eller er satt på pause. Bilen og lydboka er ikke med på Android; de var ikke tegnet.
- Veggskjerm og e-ink er ikke endret. Kalenderen: se under.

## Android: Kalenderen på forsiden (Tor 22.12.2026 kl. 23:05: «5: ja», på spørsmålet om den skal hente fra kalenderne på telefonen)
- Mellom «Husk i dag» og «Beskjeder», som i skissen: tid, fargestrek og navn. I dag og i morgen, ellers den neste. Trykk åpner hendelsen i telefonens kalenderapp.
- Uten tilgang: én rad, «Vis kalenderen». Nei tar bort raden; bryteren «Kalenderen på forsiden» i Innstillinger slår den på igjen. Spør aldri ved oppstart.
- Alt blir på telefonen. Bare «Vanlig» i én kolonne; veggskjerm og e-ink er ikke endret.

## Android og nettsiden: radene glir (22.12.2026, Android 0.3.17)
- Krysses noe av, slettes eller legges til, glir radene til den nye plassen, som på iPhone. E-ink og «fjern animasjoner»/«reduser bevegelse»: ingen bevegelse. Kode: `Rader.kt` (Android), `glirRader` i `hjem/index.html`.

## Veggen: Gjøremål og Kalender fra felleskoden (Tor 27.12.2026, skisse «Skissene ser bra ut lag det sånn»)
- «Husk i dag» heter «Gjøremål»: huskelista og alle gjøremål med frist i dag eller før.
- Kalenderen hentes fra Google med felles/Kalender (som Almanakk), bare lesing, bare Tors egne kalendere.
- Ingen egen Google-innlogging på veggen (Tor 27.12): nøklene hentes fra serveren (brev_kontoer_synk + brev-google-tilgang), alle Gmail-kontoene.
- Neste steg (skissen): hold inne på en flis for å flytte, fjerne, legge til og stille inn. Brev og Budsjett viser bare antall til man trykker.
- Ikke gjort ennå på Mac og Android.

- Navnet på ikonet er «Hjemme» (App Store Connect: Hjemmestyring) (Tor 27.12).

## Brev-flis og nærhet (Tor godkjente skissen 27.12)
- Låst: antall nye, lås og grå streker. Åpen: avsender, emne, tid (3), «og N til».
- Åpnes når noe med Bluetooth er helt inntil (Naerhet.swift, passiv lytting, alle typer). Andres enheter helt inntil åpner også; godtatt av Tor 27.12. Kan slås av, og grensene og fingerens minutter stilles i Innstillinger.

## Rutenettet (Tor godkjente 27.12)
- 3 × 4. Liten 1×1, Medium 1×2, Lang 1×3, Bred 2×2, Stor 2×4, Full 3×4 (dekker over de andre).
- Hold på en flis: dra, størrelse, innstillinger, legg til og ta bort (Rutenett.swift). Bilder.swift: album fra Bilder, tid per bilde, tilfeldig.

## To oppsett på veggen, og flisene Jobb og penger (Tor godkjente skissen 27.12.2026)
- To oppsett: «Nær» (Bluetooth helt inntil eller fingeren, Naerhet.swift) og «Borte». Bytter av seg selv, aldri midt i redigering. Under redigering velges «Nær / Borte» nederst.
- Sparemål, Formue og Budsjett finnes bare i «Nær»-oppsettet, og tallene tegnes bare når noe er nær.
- Budsjett: velg poster, og «Igjen», «Brukt av budsjett» eller «Prosent». Sparemål: hvilke, prosent eller beløp. Formue: 6, 12 eller 24 måneder.
- Jobb: pågående eller neste vakt fra jobbkalenderen, med «Fra Jobb»-linjene. Større flis viser mer.

## Jobb-flisa får dagsverket fra Jobb (Tor 27.12.2026: «Ja synk via iCloud»)

- Jobb legger de neste vaktene og Dagsverk-skjermen i Tors iCloud-nøkkelring; flisa viser skjermen på store fliser, oppgavene på mindre. Uten dette brukes jobbkalenderen. Ingenting via Supabase.

## Redigering, nærhet med finger og ekte apper i flisene (Tor «ja» 27.12.2026)
- Redigering som hjemskjermen: hold → flisene vugger, minus øverst til venstre, dra-hjørne nede til høyre, trykk gir meny ved flisen, dra for å flytte. Øverst: Legg til · Nær/Borte · tannhjul · Ferdig. Ingen tannhjul over flisene ellers.
- Gjøremål-flisa er Gjøreliste (samme kode), Almanakk-flisa er Almanakks månedsskjerm; «Liten måned» er egen flis til å prøve.
- Nærhet: klokka helt nær; reserve er trykk på Brev-flisa og fingeren på hjemknappen (to minutter). Ikke iPhone som sender.


## Profiler på veggen (27.12.2026)
- Tre måter å bytte på, til utprøving: liten knapp øverst til høyre (standard), fast linje over flisene, eller profilflis. Valget står i Innstillinger.
- Hver profil har egne fliser. Den andre profilen viser bare fellesting (klokke, vær, handleliste, beskjeder, bilder) til egen innhenting er satt opp.
- Alle kan bytte fritt; sikring vurderes senere. Nærhetsoppsettet gjelder bare Tor.

## Låseknappen (Tor 27.12.2026, skisse A)
- Klokkeappen er tatt bort (Tor 28.12.2026: «jeg trenger ikke klokke app for å åpne veggen lengre så bare dropp hele funksjonen»). Bluetooth fra en knyttet enhet og fingeren åpner som før.
- Øverst på veggen: «Lås opp» (fingeren) eller «Lås nå», bare i Tors profil. Minuttene velges i Innstillinger.
- Innstillinger på veggen har en levende liste over Bluetooth-enheter i nærheten (seks, så «Se alle»). «Ikke åpne» sperrer enheten fra å åpne skjermen; sperrede står øverst med «Tillat».
- Historikk (bare på skjermen): besøk, først og sist sett, og alt enheten sender; trykk på raden for detaljer. Valg: Bluetooth åpner for alle, eller bare sett over 10 eller 100 ganger.

## Fargerik vegg uten topp- og bunnlinje (Tor 27.12.2026, godkjent skisse)
- Ingen verktøylinje eller bunnlinje på veggen: én tynn klokkelinje med tid, profil, lås, tegning og batteri. Går foran regelen om systemets verktøylinje, bare på veggskjermen.
- Jobb: indigo til lilla, stor tid og vakta som tidslinje. Formue: grønn med flate under grafen. Sparemål: korall med hvite søyler. Budsjett: ringer. Brev: forbokstav, navn og emne, uten «N nye».
- Gjøreliste og Almanakk vises slik de ser ut i appene. Tett: 10 pt mellom og rundt flisene. Aldri halve rader: «og N til».
- Formue, Budsjett og Sparemål har valget «Utseende»: Stort (den første skissen, standard) eller Kompakt (Tor 27.12.2026).

## Bare knyttede enheter åpner (Tor 27.12.2026 kl 16.21)
- Bluetooth åpner bare for enheter knyttet til kontoen som vises (Tors klokke for Tor). Touch ID virker som før. Går foran sperrelista og «sett over 10/100 ganger», som er tatt bort.
- Innstillinger: «Åpner skjermen» (knyttede), «Andre enheter i nærheten» med «Knytt», og historikk. Lista oppdateres hele tiden, sterkeste øverst.

## Alt i toppmenyen (Tor 27.12.2026 kl 16.23)
- Alltid i toppmenyen: klokke, Tor/Elisabeth, Lås, Ny beskjed, Rediger (blir Ferdig), tannhjulet og batteri. Under redigering også «Legg til» og Nær/Borte.
- Valget «Knapp/Linje/Flis» for profilbytte og profilflisa er tatt bort.
- Lås, Ny beskjed og tannhjulet er bare symboler (Tor 27.12.2026 kl 16.25).

## Veggen: redigering, stiler, fullskjerm, besøk og profiler (Tor 27.12.2026 kl. 18.27, godkjente skisser: «Ellers alt bra, bygg»)
- Redigering: minus oppe til venstre, blyant oppe til høyre (rett til innstillingssiden – ingen meny og ingen størrelsesliste), stil-knapp nede til venstre (Livlig/Tradisjonell), dra-hjørne nede til høyre.
- Hver flis har alltid en fullskjermknapp. Fullskjerm har «Lukk» og lukker seg etter 15 minutter.
- «Legg til» som widgetgalleriet: først app, så størrelse med forhåndsvisning.
- To stiler: Tradisjonell (hvit/svart) og Livlig (farger). Almanakk, Kalender og Bilder har bare sin egen stil.
- Jobb: «I morgen» stort uten boble, «04:10 – 11:09» på én linje, ikke dagsverknummer, ingen klokkeslett i dagslista.
- Husarbeid (egen flis) og Gjøreliste: som Gjøreliste-appen (rom i grått, hus i stedet for «(Tody)», poeng på hver rad).
- Kalender (før «Liten måned»): Apples tradisjonelle stil. Almanakk-lista bruker Almanakks egne dagsrader.
- Ny flis «Hjemmet»: lys, støvsuger, bil og musikk; rekkefølgen velges i flisas innstillinger.
- Besøk: BARE en av/på-bryter i toppmenyen, uten tekst og uten ramme (Tor: det blir rart overfor gjester å vise hvor tydelig vi skjuler noe). På = verken Bluetooth eller fingeren åpner.
- Profilknappene har egne farger og ikoner; i Rediger åpner de «Profil». Elisabeth starter i søt goth.
- Åpninger: Vend (standard), Gli opp, Bølge, Gardin, Kortstokk, Fokus – velges i Innstillinger.
- Knappen for å tegne/skrive beskjeder er tatt bort (TegneView slettet).
- Parkert av Tor: «Hey Claude» og Elisabeths Bluetooth-signal.

## Låst fullskjerm, Google Foto og justeringer (Tor 27.12.2026 kl. 19.31, godkjente skisser)
- Låst fullskjerm er tatt bort (Tor 28.12.2026: «Besøkmodus er bra nok»). Fullskjerm uten lås skal finnes. Hold på en flis er fortsatt redigering.
- Bildeflisa i fullskjerm: sveip, «Album» (rutenett) og «Selfie».
- Bildekilde per flis: Bilder på iPaden eller Google Foto (bare bildene man selv velger). Samsung Galleri har ingen åpning for iPad.
- Jobb: dagslista uten «Dagsverk N», uten vakttiden gjentatt og uten «Varighet».
- Husarbeid: stor grønn topp, hvite hurtigknapper med navn, så mange oppgaver som flisa rommer.
- Brev: antall e-poster velges (standard 5); ved 3–4 vises to linjer fra innholdet.
- Almanakk: tomme dager skjules, ikke kalendernavn.
- Toppmenyen: besøksbryteren helt til høyre, ikke batteri.
- iPaden som henger på veggen: Elisabeth logger også inn på den. E-ink og Android er ute for nå.
- Bildekilde «Telefonen» (27.12 kl. 19.39): Elisabeth velger et album i Hjem på Android, og veggen viser det. E-ink og Android som veggskjerm er ute for nå.

- Nattevakter over døgnskillet (27.12 kl. 20.31): kalenderlistene viser dem bare på dagen de starter, ikke en gang til dag to. Gjelder ikke måned-skjermen.

## 27.12 kl. 20.32–20.34 (Tor)
- Jobb-flisa: ingen «Fra Jobb»-linje; opptil fem rader med litt mindre skrift.
- Husarbeid: teksten under poengtallet (ikke i en smal kolonne), ingen forklaring. «Vis tre andre» er en knapp med spilleautomat og konfetti (i stedet for «Vis N andre»).
- Brev-flisa: ingen «og N til»; plassen går til utdrag fra e-postene, øverst først (27.12 kl. 20.34).

## 27.12 kl. 20.37–20.41 (Tor)
- Fullskjermikonet på flisene er fjernet «for nå». Fullskjerm har dermed ingen inngang på den vanlige veggen. På React Native-veggen kan flisene maksimeres (se nederst).
- Jobb: «I morgen 04:10 – 11:09» på én linje der det får plass.

## Sluttid i Jobb-flisa (Tor 27.12.2026: «Ja bygg det»)

- Toppen viser «I morgen 04:10». Flisinnstillingen «Sluttid»: Nederst (standard, liten «til 11:09»), Skjul eller På samme linje.

## iPhone Duo: den indre skjermen er iPad-veggen (Tor 28.12.2026, FAST REGEL)
> Endret 28.12.2026 kl. 09.17: hver iPad har sin egen vegg, og telefonen speiler den som er valgt. Se «Egen skjerm per iPad» nederst. Resten av regelen gjelder fortsatt.
- Tor: «indre skjerm blir en 1-1 speiling av iPad», «all fremtidig utvikling for iPad også blir speilet», «den skal være live og speilet slik at hvis jeg flytter på tiles i indre skjerm skal det skje med en gang på iPaden».
- Den indre skjermen viser den samme `VeggView`, tegnet i iPadens mål og krympet (`VeggSpeil.swift`). Lag ALDRI en egen iPhone-utgave av veggen, og ikke sjekk `userInterfaceIdiom` i flisene. Bruker du fingerens avstand på skjermen (`.global`), del på `veggSkala`.
- Live begge veier (`VeggSynk`): fliser, plass, størrelse og valg i flisene for Nær og Borte og begge profilene, åpning, besøk, og profilenes navn, ikon og farge. Får veggen et nytt valg som endrer utseendet, legg det inn der.
- Hver skjerm for seg: om Nær eller Borte er framme, og hvilken profil. Nær/Borte-valget i Rediger og låseknappen er de samme som på iPaden. Bluetooth virker bare på selve veggskjermen.
- Den ytre skjermen har sin egen visning og endres bare når Tor sier det. Vil han prøve ut noe der først, flyttes det til den felles veggen bare når han sier det.

## Prøveveggen (Tor 28.12.2026: «ikke den nye standarden … teste det ut først»)
- Alternativ veggskjerm (`ProveVegg.swift`). Vanlig vegg er standard. Velges i Innstillinger → «Veggskjerm»: «Indre skjerm» (bare iPhone Duo: «Som iPaden» eller «Ny (prøve)», Tor 28.12 kl. 03.48) og «iPaden viser» (virker over nett).
- Ramma styres fra raden `hjem.prove` i `hjem_innstillinger`: plass, størrelse, form, farger, animasjon, vri, innholdsstørrelse, lag bak og foran, og frie fliser (nettside). Flisene er de ekte, med appenes egen kode.
- Uten endringer viser den samme oppsett som den vanlige veggen. Ingen redigering med fingeren her ennå, så den vanlige veggen aldri flyttes ved et uhell.
- Velger Tor «Prøve» på den indre skjermen mens iPaden viser vanlig, er de bevisst ulike; speil-regelen over gjelder ellers.

## React Native-skjermen (Tor 28.12.2026: «hele poenget mitt var jo at jeg ønsket å kunne lage helt nye funksjoner over nett»)
- Alternativ for den indre skjermen på iPhone Duo (`ReactVegg.swift`): Innstillinger → «Veggskjerm» → «Indre skjerm» → «React Native (prøve)». iPaden byttes med «iPaden viser» på samme sted, også fra iPhone. Vanlig vegg er standard.
- Koden ligger i `hjem-rn/` og kan byttes over nett (raden `hjem.prove.rn`). Tor godtar at Gjøreliste, Almanakk og Jobb kan se litt annerledes ut her.
- Toppmenyen er den samme Swift-linja som på veggen, med «Rediger», «Legg til», Nær/Borte og «Ferdig».
- Nye fliser (skissen Tor godkjente 28.12): nedtelling med konfetti på dagen (én gang per dag på hver skjerm, trykk for å lukke), egen liste (husarbeid, handle eller tom – ikke koblet til Gjøreliste og handlelista), notat, kjøkkentimer og gjestenett med QR-kode.
- Redigering: dra for å flytte, dra-hjørnet for størrelse, minus for å ta bort (med Angre), blyant for å endre. Blyanten finnes på alle flisene: de ekte åpner den samme innstillingssiden som på den vanlige veggen (kalendere i Almanakk, antall e-poster osv., 28.12 kl. 08.04). Tatt bort innhold ligger under «Legg til» → «Tatt bort før» til det slettes for godt.
- De ekte flisene tegnes av Swift under React Native-laget (`RNBro.swift`), så de er alltid like som på den vanlige veggen. Elisabeth får aldri Tors fliser, og penger vises bare når han er nær: det passer Swift på.
- Palett nede til venstre bytter mellom Livlig og Tradisjonell på flisene fra appene, som på den vanlige veggen (Tor 28.12 kl. 08.55). Bilder, Almanakk og Kalender har bare sin egen stil. De nye flisene velger farge bak blyanten.
- «Legg til»: alle flisene har farget ikon, også de fra appene (Tor 28.12 kl. 08.07: «de «gamle» appene hadde bare grått ikon»).
- Swift-prøven (`ProveVegg`) fjernes når denne tar over.

## Runden 28.12.2026 (Tor kl. 09.03: «Skissene er gode, bygg det», og kl. 09.10)
- **Pluss på tom plass** (React Native-veggen, bare i Rediger): stiplet, mørk plakat med blått pluss. Tomme ruter slås sammen til størst mulige rektangler; et L-formet hull blir flere plakater. Trykk åpner den samme «Legg til», og flisa fyller akkurat den plassen. «Legg til» øverst finner plass selv; for flisene fra appene velges størrelsen først, på den samme siden som på den vanlige veggen (`FlisStorrelser`).
- **Profilknappene** deler all plassen mellom klokka og knappene til høyre, 56 punkter høye, med egne tegninger (`ProfilTegning.swift`): Tor har fjell, sol og tog, Elisabeth måne, flaggermus og gravsteiner. Tegningen hører til profilen; fargen, ikonet og navnet følger profilsiden. Valgt har hvit ramme, den andre er dempet.
- **Besøk:** av = «Besøk» og «Holder veggen låst» til venstre for bryteren. På = bare bryteren (gjestene skal ikke se at noe er skjult).
- **Spotify-flisa** styrer Spotify-appen på den samme skjermen. Ingen egen «sover»-visning: Spill vekker Spotify, og skjermen er innom den et øyeblikk. Siste låt står alltid. Listeknappen øverst til høyre (fra Medium) åpner spillelistene. Aldri Spotifys logo eller grønnfarge. Hver profil logger inn på sine egne spillelister.
- **Huskeliste** er en egen flis: den samme lista som på telefonen og «Husk» til Siri. Det som haster øverst, avkryssing med Angre i boblen.
- **Maksimer** (React Native-veggen, prøves ut): knapp, tittel eller hele flisa, valgt med raden `hjem.prove.rn.valg.stor`. Går tilbake etter 15 minutter. På Spotify-flisa (Medium og større) står Maksimer 48 punkter til venstre, så den ikke dekker listeknappen.
- **Hold på en flis** starter redigering også på React Native-veggen.
- **Kjøkkentimeren** på en liten flis: «Nullstill» er bare et symbol (pil i ring), og «−1» viker for den, så alt får plass på én rad.
- **Brev-flisa:** «Ingen uleste e-poster.» når den er tom, «Prøv igjen» ved feil, og trykk på en e-post åpner den i Brev.
- **Aldri halve rader:** Kalender-flisa viser stor dato, så lav dato, så bare denne uka, etter hva som får plass. Handlelista viser hele varer og «og N til» (fra 28.12 kl. 09.40 som rader, se nederst). En lang beskjed får mindre skrift, og kan til slutt rulles.
- «Kalendere på veggen» er tatt ut av Innstillinger: den styrte ingenting på iPhone og iPad. Kalenderne velges bak blyanten på flisa.

## Fra feilregisteret 28.12.2026 (Tor kl. 09.40: «Ja og fiks de på feilregisteret»)
- **Handleliste-flisa:** én rad per vare, trykk krysser av, med den samme Angre-boblen som i Handle. Antallet står i tittelen. Pluss øverst til høyre åpner «Ny vare», det samme arket som i Handle.
- **Huskeliste-flisa:** pluss øverst til høyre åpner det samme feltet med dato som på telefonen (`NyttAHuske`), som ark, så tastaturet ikke dekker det.
- På React Native-veggen står Maksimer til venstre for plussen (og for listeknappen i Spotify).
- **Beskjeder:** «+ N eldre» viser alle i den samme flisa. «Bare den siste» går tilbake.
- **Blyanten** finnes bare på fliser som har noe å stille inn, på begge veggene. Trykk på de andre i Rediger gjør ingenting. Bestemmes ett sted: `FlisType.harInnstillinger`.
- **Notat og egne lister:** aldri halve rader. Notatet får mindre skrift først. «og N til» og «Les resten» maksimerer flisa, der alt vises og kan rulles.
- **Egne lister på to skjermer:** endringer slås sammen punkt for punkt. Er det samme feltet endret begge steder, vinner den som sender sist. Slettet ett sted og endret det andre: punktet blir stående.
- **Åpningene og vuggingen** finnes også på React Native-veggen. Knappene og ramma i Rediger vugger ikke. For de nye flisene er Gardin en utfolding fra midten av flisa, og Fokus er uten uskarphet. «Reduser bevegelse» slår av begge.
- **Feil:** gjøremål som ikke lot seg hente, gir banner én gang. «Ingen sparemål ennå» står bare når målene er lest.

## Veggen lages ikke på nettsiden (Tor 28.12.2026 kl. 09.48, FAST BESLUTNING)
- Tor: «Trenger ikke nettsideversjon av dette heller». Veggen, flisene og React Native-skjermen skal ikke bygges på nettsiden `hjem/`. Går foran regelen om lik funksjon på alle plattformer. Ikke meld det som en mangel.
- Android som veggskjerm er også ute for nå.
- Den gamle nettsiden blir stående som den er.

## Egen skjerm per iPad (Tor 28.12.2026 kl. 09.13, skisse godkjent kl. 09.17: «ja bygg skissen»)
- Tor: «alle iPadene skal ha sin egen skjerm. iPhone skal da kunne velge hvilkens skjerm den skal speile». Erstatter regelen om én felles vegg.
- **iPhone Duo:** navnet på veggen er en knapp ved klokka i toppmenyen, bare på iPhone. Trykk viser alle veggene som miniatyrer (fliser i farger, ikke levende innhold) med navn. Den valgte har blå ramme. Ett trykk bytter, og veggen kan redigeres med en gang. Telefonen husker valget.
- **iPad:** Innstillinger, «Denne skjermen»: Navn. En ny iPad får også «Start med flisene fra» en annen vegg eller «Tom vegg», med Angre.
- **Eget for hver vegg:** fliser, plass, størrelse, valg i flisa, Nær og Borte, begge profilene, skjermmålet og om den viser vanlig vegg eller React Native.
- **Felles:** innholdet i lister, notater og nedtellinger, profilenes navn, ikon og farge, åpningen, og Besøk (står det gjester i huset, er alle veggene låst).
- Dagens iPad beholder alt og heter «Gang». Får veggen et nytt valg som endrer utseendet, legg det inn i `VeggSynk` for veggen som vises (`Vegger.swift`).

## Alt kan endres over nett (Tor 28.12.2026, skissene godkjent kl. 11.25 «Og ja skissene er gode bygg» og kl. 12.40 «Ja gode skisser»)
- Tor: «ja poenget er å slippe den jævla byggingen bare for å flytte på en knapp». Broen (nr. 4) er laget så nye fliser, menyer, innstillinger, kilder og handlinger kan komme uten nytt bygg. Hva som fortsatt krever bygg, står i `hjem-rn/README.md`.
- **Toppmenyen** i `hjem-rn/topp.tsx`. Feiler koden eller svarer den ikke, tegner appen sin egen meny igjen.
- **Smartflisa:** egen flis med regler («Jobb når det er under 48 timer til vakt») og «Ellers». Den sier hvorfor i Rediger.
- **Bilder** holder tiden han har valgt, også når appen har vært lukket, og klippes rundt det viktigste i bildet.
- **Brev** får beskjed når en e-post kommer, og henter et halvt sekund etter.
- **Almanakk:** skriver ikke «1 til» om noe langt fram; viser hendelsen eller ingenting. Luft mellom kalenderen og dagene i den store.
- **Låsen** holder seg åpen lenger, og tiden kan stilles.
- **Fliser fra telefonen:** én rad, «Fliser til iPaden», i den vanlige ytre visningen. Raden vises når siden er slått på fra serveren. iPaden kvitterer, og han kan angre.
- **Kjøkkentimeren** ringer uansett hvilken vegg og profil som vises. En stor flis minimeres 15 minutter etter siste berøring.
- Mac: egne fliser («Lag din egen») som regner av tellere og datoer, står i menylinja. Mac får ikke egen widget; det krever en ny bundle-ID.

## Låsen på iPhone, Smartflisa med flere kort og «Legg til» i mapper (Tor 28.12.2026 kl. 18.39–18.50)
- Tor: «Jeg orker ikke måtte bruke tommelen for å låse opp på iPhone, la den da bare være rett låst eller ulåst og la den stå som jeg velger til jeg velger noe annet». Gjelder begge skjermene på iPhone Duo. Erstatter 15 minutter og fingeren der. Besøk holder fortsatt skjult så lenge det er på. Er Elisabeth logget inn på telefonen, gjelder låsen hennes som før på hennes profil.
- Hvordan låsen virker, står i raden `hjem.tillatt` (`laas`), som koden over nett ikke kan skrive. Neste endring i låsen trenger ikke et bygg.
- Tor: «ja bygg C med knappen». Smartflisa blander flere fliser i én ramme, med bryteren «Fast størrelse».
- Tor: «det var vanskelig å finne nye fliser da de ikke lå i noen mapper etter appen de kommer fra». «Populære» og «Min rekkefølge» finnes fortsatt.
- Tor: «UIet er ubrukelig med tastatur oppe». Bare søkefeltet og treffene står igjen mens han søker, og «Angre» ligger over tastaturet.

## Bildene beskjæres etter flisa (Tor 29.12.2026 kl. 17.07: «La oss lage begge og så teste de begge to på ekte bilder»)
- iPaden finner hodene (også folk som er snudd bort) og dyr, og husker dem etter omstart. Utsnittet regnes ut for hver flisform (`hjem-rn/fliser/kjente2/utsnitt.ts`, samme regel som `Bildeutsnitt.swift`).
- Valget «Når ikke alle får plass» på Bilder: «Fyll flisa» (standard, som før) eller «Hele bildet» (hele bildet med uskarpe kanter, bare når noen ellers blir kuttet). Bare i React Native-veggen.
- **Tor kl. 17.36: «velg Fyll Flisa som standard».** Et bilde som ikke egner seg for størrelsen, går ut av rotasjonen for den, og bare den (`kjente2/bildevalg.ts`): helheten blir dårlig, eller flisa viser for lite av bildet. **Myk regel (Tor kl. 17.49: «ikke ALTID kutt bare fordi du mangler ett hode»):** mangler ett hode av flere, er bildet fortsatt med; et hode delt midt i trekker mer. Med «Hele bildet» er alle med. Egner ingen seg, vises det likevel et bilde.
- Flisa ber selv om ti nye bilder når den snart har vist alle som passer. Før var det seks bilder i timen.

## 30.12.2026 – «Noe annet», like fliser, og det som ligger til senere
- **«Noe annet» på husarbeid** (Tor 30.12.2026, skisse): knapp med byttepil på Smartflisas husarbeidskort. Oppgaven viker i tre dager, så lenge det finnes annet å vise, og kommer tilbake med «+N bonus» (1–10, én per uke siden sist) og «N uker siden sist». Boble med Angre. Den slettes aldri.
- **Lukke opp veggen:** en flis som står likt låst og åpen (slag, plass og valg) spiller ikke animasjonen (Tor 30.12.2026).
- **Ligger til senere** (Tor kl. 23.56): 3 Ringeklokka (når han får en smart), 10 Beste timen ute, 11 Klar for natta, 12 Toget forbi, 13 Dagen vår.
- **Endret kl. 11.21 (Tor):** husarbeidskortet viser to–tre oppgaver, hver med sin sirkel, og «Noe annet» er bare byttesymbolet øverst til høyre (erstatter knappen med tekst). Trykket bytter alle som står framme.
- Handlelista inne i Smartflisa står med tettere rader, så det får plass til en vare til (Tor kl. 11.20).
- **Samleplakat etter knappetrykk** (Tor kl. 11.18 og 11.50, skisse): tegnes i React Native (`hjem-rn/meny/plakat.tsx`), grønn som før, står 7 sekunder etter siste trykk, summen øverst og lista under. Den gamle grønne helskjermen vises bare når React Native ikke har meldt at den tar den. Gjøreliste og Mac er uendret.


## Elisabeths delte kalender på veggen (Tor 30.12.2026 kl. 00.16)
Veggen viser alle kalenderne i det private settet i Almanakk, også dem som er delt med Tor. Før krevde Swift-koden at han eide dem.
Nye avtaler lages fortsatt bare i hans egne. `RNBro.paaVeggen` avgjør. Trenger nytt bygg.

## Innlogging (29.12.2026)
- **Innlogging (29.12.2026, godkjent skisse):** «Bruk passkey» øverst, «Eller med passord og kode» under, så e-post og passord. Har kontoen tofaktor: «Skriv koden». Delene er felles (`felles/Sources/Felles/Innloggingsdeler.swift`). Elisabeths innlogging på veggen spør aldri om kode.

## Flisa «Tomt for noe?» (Tor 31.12.2026, uten skisse: «bare bygg det du tror er best»)
- En egen flis ved siden av Handleliste-flisa, under «Legg til» (vanlig vegg: «Hjemmet»; React Native-veggen: lista over fliser appen tegner). Swift tegner den (`VeggTomtFor.swift`).
- Store knapper for det som går tomt. Ett trykk legger varen på den felles handlelista og viser hake. Ett trykk til tar den bort, med Angre i boblen. Haken følger lista: den går bort når varen er krysset av.
- Varene velges bak blyanten (legg til, fjern med Angre) og lagres i flisas `poster`. Standard: toalettpapir, håndsåpe, tannkrem, kaffe, melk, egg, oppvaskmiddel og tørkerull.
- Bare hele rader. Får ikke alle plass, står «og N til».
