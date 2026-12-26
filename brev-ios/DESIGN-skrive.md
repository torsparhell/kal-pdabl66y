# Design – Brev: Skrivevinduet, utkast og sending

Flyttet uendret fra `DESIGN.md` 12.12.2026, eldst først. **Nyere seksjoner går foran eldre** når de sier noe annet. Reglene for hele appen står i `DESIGN.md`.

## GJELDER NÅ (sammendrag – les dette først)
Skrevet 12.12.2026 ut fra seksjonene under og et søk i koden. Sier sammendraget og en seksjon forskjellige ting, gjelder den NYESTE seksjonen og koden – rett da sammendraget. Ny beslutning: ny seksjon nederst OG oppdater punktet her.
- **Utkast lagt til side (22.12):** knappen i søylen er bare for det Tor nettopp la fra seg. Etter ett døgn ligger det i Kladd. Åpnet og dratt ned uten endringer: ingen knapp.
- **Send er alltid synlig.** Send står først i søylen. Med tastaturet oppe står bare Lukk og Send i søylen (21.12: søppelbøtta og Minimer skjøv Send ut); Legg ved, klokka og tre prikker (Formatering, Minimer, Forkast kladden) står da i linja «Til: …» over teksten.
- **Utkast-kortet i samtalen** (21.12): liten nøytral «Send nå» til venstre, «Fortsett å skrive» til høyre. Send nå bruker samme Send som knappen (sjekker og angre-boble).
- **Kladden synkes mens du skriver** (21.12): til Kladd på serveren første gang med en gang, så ca. 3 s etter siste tastetrykk og minst hvert 30. s, så den andre enheten ser den. Slettes når e-posten er sendt, lagret for godt eller forkastet.
- **Toppen** (Til/Kopi/Bcc/Fra/Emne) er lave linjer som i Spark, emnet stort uten etikett. Den foldes sammen til én linje når du ruller eller skriver; trykk på emnet åpner den, ⌃ eller trykk i teksten folder den sammen igjen.
- **Minimerte utkast** står som ÉN knapp øverst i søylen i innboksen med symbolet «side med tekst» (`doc.text`), ikke blyanten – ett utkast åpnes med ett trykk, flere viser emnene i en meny. Ikke i leseren. Utkast fra Kladd som alt er sendt et annet sted, tas bort av seg selv (16.12). **Utboks** ligger i «Innboks ⌄»-menyen med status, Send nå, Rediger og Slett. «Send alle nå» står øverst til høyre ved «3 i utboksen» (undertittelen) og sender med en gang, uten å spørre (12.12). Radene har tre prikker («Flere valg») med Send nå, Rediger og Slett i tillegg til sveip (22.12, regel 11.12). «Send nå» (sveip til høyre, ikke helt sveip) vises ikke på det som er sendt; på en planlagt e-post spør den først: «Send nå i stedet for <tid>» / Avbryt (13.12, også Mac). «Send senere» fra den andre enheten står i samme liste med de samme knappene; serveren sender (26.12).
- **Arket «Sending»** (klokka, 12.12): «Påminn meg hvis ingen svarer» øverst, så viktig og lesekvittering, så Send senere, nederst «Send og arkiver». Valgt påminnelse står som en linje over teksten. Ark med liste, ikke meny.
- **Legg ved** (12.12): Bilder, Filer, Skann dokument, Ta bilde. Skann blir ÉN PDF.
- **Lim inn bilde** setter bildet inn i teksten der markøren står (inline, formatering slås på). Ved sending spørres «Bildestørrelse» når bilder kan krympes merkbart. Kladder tar vare på bilder og vedlegg. Kopiert PDF og andre filer legges ved i vedleggsraden. «Del til Brev» legger innholdet i det åpne skrivevinduet (11.12); delt tekst blir med også når utkastet har bilder i teksten (12.12).
- **Endre navn** på en kontakt fra adresseforslag, bobler og leseren, med valg for hvor navnet synkes. I Kontakter får bare kortet som har adressen nytt navn, ikke andre kort med samme navn (12.12). **Signaturvarsel** når avsendernavnet ikke stemmer med signaturen.
- **Vedlegg** (15.12, skisse A): én linje «📎 N vedlegg · størrelse ⌄» over teksten som foldes ut til en liste med én rad per fil (hele navnet, brytes, aldri «…»). Trykk på raden åpner fila, × fjerner. Lista foldes sammen når du skriver i teksten og åpnes når noe nytt legges ved. Ingen rulling sidelengs. `Models/VedleggListe.swift`, felles med Mac. Mens du skriver (toppen foldet, lista lukket) er vedleggslinja borte – «Til: … 📎 N» viser vedleggene, så teksten får mer plass; den kommer tilbake når du åpner toppen, legger ned tastaturet eller legger ved noe nytt. Lista foldes også sammen når du skriver videre etter at noe ble lagt ved (16.12).
- **Standard avsender** (16.12): ny e-post (også mailto) står alltid fra kasserer-kontoen, uansett hvilken postkasse som er åpen. Svar sendes fra kontoen e-posten kom til. Fra-feltet kan fortsatt byttes.
- **Mottakerbobler** (15.12): langt trykk og dra en boble til Til/Kopi/Bcc flytter den (som Mail); menyen på boblen har også «Flytt til …». Hele navnet vises, brytes heller enn å kuttes. Adresseforslag skjuler bare adresser som alt står i feltet du skriver i; velger du en som står i et annet felt, flyttes den dit.
- **Angre-boblen etter Send** (15.12): har også «Følg opp» (bjelle) med de samme valgene som «Påminn meg hvis ingen svarer». `Models/FolgOppKnapp.swift`, iPhone og Mac.
- **Utkast fra Claude:** blå KI-knapp i innboksen (med antallet) når `brev_claude_utkast` har rader. Knappen og raden «Fra Claude (n)» i ☰ åpner mappen «Fra Claude»: blått kort øverst med antallet, ett kort per utkast (mottaker, emne, hvorfor, vedlegg, konto). Trykk åpner i skrivevinduet, sveip/høyreklikk forkaster (sletter kladden). Claude må alltid legge inn raden, med `grunn`. Fra 22.12 kan utkastet også ligge helt i raden (`tekst`, laget med `brev_utkast_ny`), for alle kontoene i Brev: appen legger det i Kladd hos kontoen når den åpnes, og viser det som de andre.

**Erstattet:** «Lim inn bilde gir et vedlegg, ikke et bilde inni teksten» (den korte seksjonen fra 6.12 → inline, samme dag) · «Legg ved» og «Minimer» ved Send i søylen også med tastaturet oppe (→ 4.12) · Send senere som meny (→ ark 4.12 → «Sending» 12.12).

# Historikk – beslutningene slik de ble tatt

## Vedtatt (Tor 1.12.2026, sent kveld) – skrivevinduet
- Send står først i søylen, foran «Legg ved» og «Minimer», så den aldri havner bak «…».
- Til/Kopi/Bcc/Fra er lave linjer med litt mindre skrift (som Spark). Fra er bare adressen med ⌃⌄. Emnet står stort, uten etikett.
- «Kopi/Bcc» i Til-linjen viser Kopi og Bcc og setter markøren i Kopi.
- Luft under siste linje i teksten. Ruller du i teksten, foldes toppen sammen; trykk på emnet øverst åpner/folder den.
- Åpner du toppen fra den sammenfoldede linja, legges tastaturet ned så teksten har plass. Trykk i teksten eller på ⌃ til høyre i Til-linja folder toppen sammen og setter markøren i teksten igjen (Tor 5.12.2026: kom seg ikke tilbake til teksten).
- Utboks i «Innboks ⌄»-menyen (under mappene) med status per e-post, Send nå, Rediger og Slett.

## Vedtatt (Tor 4.12.2026) – Send alltid synlig
- **Send skal alltid være synlig i skrivevinduet, uansett.** Med tastaturet oppe (og en Live Activity i søylen) var søylen så kort at alt havnet i «…», også Send. Når tastaturet er oppe, står derfor bare Send i søylen. Legg ved (binders), Send senere (klokke) og «…» (Formatering, Minimer) står da til høyre i linja «Til: …» over teksten. Uten tastatur er søylen som før.

## Vedtatt (Tor 5.12.2026) – endre navn og signaturvarsel
- **Endre navn på en kontakt** fra adresseforslagene i skrivevinduet (ⓘ til høyre på raden, eller langt trykk/sveip mot venstre), fra boblene i Til/Kopi (trykk → «Endre navn …») og fra navnene i leseren. Arket «Endre navn» (`Models/EndreNavnArk.swift`, felles med Mac) har navnet øverst og under «Synk navnet til» et valg per sted: Brev på iPhone og Mac (tabellen `brev_navn`), Kontakter (iCloud) og Google-kontakter for hver Gmail-konto. Valgene huskes. Finnes ikke kontakten, lages den.
- **Signaturvarsel:** når navnet på avsenderen ikke stemmer med navnet i signaturen (f.eks. «Nestleder Foreningen» signert «Janne L. Håkonsen»), vises en oransje rad over teksten i e-posten med «Endre navn» (navnet i signaturen er fylt inn) og «…» → «Ikke vis igjen for adressen». Finnes på enheten uten KI (`Models/Signaturnavn.swift`).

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

## Vedtatt (Tor 12.12.2026) – skann og ta bilde i skrivevinduet
- Legg ved-menyen (bindersen i søylen og i linja over tastaturet) har fire rader: Bilder, Filer, **Skann dokument**, **Ta bilde** (godkjent skisse). De to siste står også i boksen «Ingen vedlegg», og skjules når enheten ikke har kamera.
- Skann bruker Apples dokumentskanner; alle sidene blir ÉN PDF, «Skannet dokument 12.12.2026.pdf». Ta bilde legges ved som bilder fra Bilder («Bilde N.jpg»; størrelsen velges ved Send som før). `Views/KameraVedlegg.swift`.
- Mac: «Søk» (⌘F) øverst i menyen Postkasse setter markøren i søkefeltet over lista. Skann/kamera finnes ikke på Mac.

## Designvalg fra feiljakten (Tor 12.12.2026, krysset «Ja, gjør dette» på tegnet skisse)
- **Utboks:** «Send alle nå» flyttes fra nederst til øverst til høyre, ved undertittelen «3 i utboksen». Den spør ikke først (Tor sa nei til det). Mac hadde knappen øverst fra før og får samme undertittel.
- **Endre navn:** nytt navn på en adresse skrives bare til det ene kontaktkortet som har adressen (Ola (jobb) → Kari; Ola (privat) og Ola (forening) uendret). Kortene hentes uten sammenslåing (`unifyResults = false`). iPhone og Mac (felles `Models/NavnSynk.swift`).
- **Del til Brev:** delt tekst blir med selv om utkastet har bilder inni teksten. Teksten settes inn foran, og bildene blir der de var.

## Ja i Skisser til valg (Tor 13.12.2026) – «Send nå» på en planlagt e-post spør først (gj-b11-08)
- **Utboks (iPhone):** sveipet «Send nå» fra venstre har `allowsFullSwipe: false` og vises ikke på rader som allerede er sendt (heller ikke i langt trykk).
- På en planlagt e-post (`scheduled` og `sendAfter` fram i tid, `OutboxEntry.erPlanlagt`) åpner «Send nå» Apples `confirmationDialog` med tittelen «mottaker · emne», knappen «Send nå i stedet for <tid>» og Avbryt.
- Andre e-poster i utboksen sendes med en gang som før. «Send alle nå» øverst til høyre er uendret.
- **Mac:** samme spørsmål fra «Send nå» i høyreklikkmenyen i Utboks, og «Send nå» vises ikke på det som er sendt.

## Vedtatt (Tor 15.12.2026) – Minimer i søylen også med tastaturet oppe
- Med tastaturet oppe står **Minimer** i søylen rett under Send. Tor vet at den da kan forsvinne når Dynamic Island/Live Activity gjør søylen kort. Send står først og har forrang; Minimer står fortsatt også i «…» i Til-linja.

## Vedtatt (Tor 15.12.2026, godkjent skisse) – mappen «Fra Claude»
- KI-knappen åpnet bare det eldste utkastet – håpløst med flere. Nå åpner den **mappen «Fra Claude»**, en egen utboks for forslag. Knappen er blå som før og har et tall for hvor mange som venter.
- Mappen: blått kort øverst («Fra Claude · 2 utkast venter på deg»), så ett kort per utkast med blå kant: «Til <navn (adresse)>», tid, emne, hvorfor Claude laget det (💡, blått) og vedlegg/konto. Trykk åpner utkastet i skrivevinduet. Sveip (Mac: høyreklikk) «Forkast» sletter kladden og merker raden ferdig.
- Også i ☰ (iPhone, under Utboks) og i sidemenyen/postkassemenyen på Mac som «Fra Claude (n)» når det finnes utkast. Mac: arket åpnes fra knappen i verktøylinja.
- Kode: `Models/FraClaude.swift` (felles iPhone og Mac), `ClaudeUtkastStore.forkast`.

## Vedtatt (Tor 15.12.2026, skisse A) – vedleggene i skrivevinduet som foldbar liste
- Raden med vedleggsbobler som måtte rulles sidelengs (lange navn, mange vedlegg, bommet på knappene) er erstattet av én linje «📎 5 vedlegg · 236 kB ⌄», som i leseren (9.12). Utfoldet: én rad per fil med ikon, hele navnet (brytes over flere linjer), størrelse under, og × til høyre (44 pt). Trykk på raden åpner fila i forhåndsvisningen som før.
- Lista er åpen når vedlegg legges ved, og foldes sammen når du begynner å skrive i teksten (iPhone). Mac: åpen til du folder den.

## Vedtatt (Tor 15.12.2026) – flytt mottakere mellom Til, Kopi og Bcc
- Langt trykk på en boble og dra den til et annet adressefelt flytter mottakeren (feltet lyser svakt blått når du er over det). Slippes den der den kom fra, skjer ingenting. Adresser dratt inn fra andre apper legges til.
- Trykk på boblen gir i tillegg «Flytt til Til/Kopi/Bcc» i menyen (den synlige utgaven av samme handling). Kopi/Bcc vises hvis feltet var skjult.
- Boblene viser hele navnet (brytes heller enn «…», regelen om ellipser).
- Feilretting samme kveld: adresseforslagene skjulte adresser som sto i et hvilket som helst felt – kontrollkomiteen i Kopi ble aldri foreslått i Til. Nå skjules bare det som står i feltet du skriver i, og valget flytter adressen fra det andre feltet (som Mail).

## Vedtatt (Tor 15.12.2026) – «Følg opp» på angre-boblen
- Angre-boblen etter Send («Sender … · Angre sending») har en bjelle-knapp «Følg opp» med Om 1 dag / Om 3 dager / Om 1 uke (samme valg og påminnelser som linja på det sendte kortet). Valgt: «Følger opp» med fylt bjelle, og «Fjern påminnelsen» i menyen. Angre sending fjerner påminnelsen sammen med e-posten.


## 16.12.2026 – Standard avsender er kasserer
- Tor: «i brev må standard avsender alltid være kasserer». `MailStore.defaultAccountID` velger kontoen med adresse som starter på `kasserer@` (aktiv), ellers som før. Svar og videresending bruker kontoen e-posten kom til. Felles med Mac.


## Vedtatt (Tor 16.12.2026) – minimerte utkast
- De minimerte utkastene hadde samme blyant som «Ny e-post» og var umulige å skille (Tor: «de glir veldig i hverandre»). Nå: én knapp med `doc.text` (ett utkast) eller `doc.on.doc` med antall og meny med emnene (flere). Erstatter «én knapp per utkast» fra 30.11.
- Leseren viser ikke lenger knappene for minimerte utkast (Tor: «jeg trenger ikke den knappen inne i e-posten jeg leser»). Utkast i samme samtale står fortsatt nederst i samtalen.
- Et minimert utkast som ble åpnet fra Kladd på serveren, fjernes når det finnes en e-post i Sendt med samme emne og mottaker etter at kladden ble laget (`MailStore.ryddSendteMinimerte`, ved oppstart og når appen kommer fram). Lokale utkast røres ikke.


## Vedtatt (Tor 16.12.2026) – mer plass til teksten, angre i 6 sekunder
- Mens du skriver i teksten og toppen er foldet sammen, tar vedleggslinja ingen plass: linja «Til: … 📎 N» viser antallet. Lista foldes også sammen når du skriver videre etter at noe ble lagt ved midt i skrivingen.
- Alle angre-bobler i Brev står i 6 sekunder (arkiver/slett/flytt, «Sendt · gjøremålet er huket av»). «Angre sending» er 6 sekunder som standard (valgene 6/10/20/30); den som sto på 5, blir 6.

## 21.12.2026 – Send synlig, Send nå på utkastet, kladden synkes (Tor)
- «Send-knappen er borte i Brev for iPhone»: med tastaturet oppe tok Lukk + søppelbøtta + Minimer plassen i den korte søylen. Nå står bare Lukk og Send der; Forkast kladden og Minimer ligger i «…» i Til-linja.
- Utkast-kortet nederst i samtalen fikk «Send nå» (liten, nøytral, til venstre – vanskelig å treffe ved et uhell) – Tor: «må ikke være så lett å trykke på at jeg kan feiltrykke».
- «Kladd på iPhone og Macos må synkes UMIDDELBART»: kladden lagres i Kladd på serveren mens du skriver (X-Brev-Kladd), iPhone og Mac.

## Vedtatt (Tor 22.12.2026) – knappen for utkast lagt til side
«Hvorfor egen knapp på den måten?» Et Claude-utkast han hadde skrevet om og sendt fra et annet sted, sto igjen som grå knapp. Symbol og plass er som før når den vises. Reglene (`Models/LagtTilSide.swift`):
- Er Claude-utkastet ferdig, eller er samme emne sendt til samme mottaker etter siste endring her, forsvinner knappen. Ikke når han har skrevet noe eget i det.
- Eldre enn ett døgn: lagres i Kladd. Knappen og kopien på enheten forsvinner først når serveren har vist at den ligger der.
- Åpnet fra Kladd eller «Fra Claude» og dratt ned uten endringer: ingen knapp. Minimer-knappen gir fortsatt knapp.

## Vedtatt (Tor 26.12.2026, «11: ja») – «Send senere» i Utboks på begge enhetene
Ingen ny design: samme rader, status og knapper som før, på iPhone og Mac.
- E-post planlagt på den andre enheten vises i Utboks fra serverens liste. Den ligger ikke på denne enheten og kan ikke sendes herfra.
- «Send nå»: serveren sender i løpet av et minutt. «Slett»: stoppes på serveren, med Angre som før. «Rediger»: e-posten med vedlegg hentes hit og åpnes i skrivevinduet.
- Har serveren eller den andre enheten tatt den først, sier banneret hva som skjedde. Uten svar fra serveren står e-posten i Utboks som før, og banneret sier at ingenting er sikkert.
- Planlagt med en eldre versjon (før 0.270 / Mac 0.226): kan stoppes og sendes nå herfra, men bare rettes der den ble planlagt.
