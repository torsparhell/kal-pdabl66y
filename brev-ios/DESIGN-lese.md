# Design – Brev: Åpen e-post og samtale: vedlegg, lenker, svar

Flyttet uendret fra `DESIGN.md` 12.12.2026, eldst først. **Nyere seksjoner går foran eldre** når de sier noe annet. Reglene for hele appen står i `DESIGN.md`.

## GJELDER NÅ (sammendrag – les dette først)
Skrevet 12.12.2026 ut fra seksjonene under og et søk i koden. Sier sammendraget og en seksjon forskjellige ting, gjelder den NYESTE seksjonen og koden – rett da sammendraget. Ny beslutning: ny seksjon nederst OG oppdater punktet her.
- **Vedlegg skal synes:** binders + filnavn i appens farge i lista, og antall på sammenfoldede kort. I samtaler med flere e-poster står linja «N vedlegg · M i Møter» under emnet og folder ut alle vedleggene som bobler (9.12). Bilder fra vedlegg og bilder trykket inne i e-posten sveipes ned for å lukkes (23.12).
- **E-posten er ferdig før den åpnes** (23.12): rydding, linjeskift og høyde er gjort på forhånd (`Services/FerdigEpost.swift`). Teksten skal aldri flytte seg etter at den er vist. **Hele siden vises i ett** (23.12 kl. 13:21, `Views/Apneklar.swift`): kortene, vedleggene og eldre e-poster er med i første bilde, og ingenting skyves inn over det Tor leser.
- **Samtalen:** arkiverte e-poster tidligere i samtalen hentes inn øverst, sammenfoldet. Nye svar dukker opp live nederst, med boblen «↓ Nytt svar fra X» når de er utenfor skjermen. Hele hodet kan trykkes for å vise Fra/Til/Kopi når én e-post vises, og avsenderadressen står utfoldet (11.12).
- **Toppen (22.12):** navnet har hele bredden. Under: «Til: Tor · i dag 12:53» (trykk: mottakerne og hele datoen), Svar og prikkene til høyre. Aldri linjeskift der: er det trangt, får mottakeren hele bredden og datoen står under, ved knappene (23.12). Samtalen åpnes på den nyeste, fra et søk på treffet, og den e-posten holdes øverst til Tor selv ruller (23.12). Kontoprikken sitter på avataren. Fiken, EHF og hytteregning er flate seksjoner med tynn linje over og under, aldri fargede bokser.
- **Kort øverst i e-posten:** EHF-kortet («Send PDF og slett EHF-en», knappen «Gå til EHF-oversikten» øverst), Fiken-kortet (se `DESIGN-fiken.md`), invitasjonskortet med kalendersvar (kompakt: «Fra X · N deltakere» på én linje, svaret som én liten linje under knappene; hele e-posten står rett under uka, ingen «Åpne tilhørende melding», 16.12), og «Nye detaljer om …» når hendelsen alt står i kalenderen (Oppdater / Ikke nå; påminnelser røres aldri).
- **Rader over teksten:** signaturvarsel (oransje), lesekvittering (oransje, sendes aldri av seg selv), «Avsenderen kan være falsk» (rød, bevisst forsiktig).
- **Reaksjoner** er et merke nederst i kortet de hører til, ikke egne kort; «reager»-knappen i samme linje som Svar og Videresend. **Viktig:** rødt «!». **Fest med farge** (sju farger). **Autosvar:** grått merke, fjerner ikke påminnelsen.
- **Ryddet historikk:** «Ryddet av Brev · Vis original» nederst i kortet; arket Original fra prikke-menyen.
- **Lenker:** Google-lenker åpnes som kontoen e-posten kom til; Google-dokumenter vises som PDF i et ark. For protokoller står «Møter» (Møter-symbol + «Møter») som egen knapp ved ⋯ øverst, ikke inne i menyen (12.12).
- **Kalenderforslaget** i e-posten: «Legg til» og «Nei takk» har minst 44 pt trykkflate, men ser ut som før (12.12).
- **«Ser etter møter i e-posten»** (21.12): liten linje med snurrende ikon der kalenderforslaget kommer, mens Claude Haiku leser e-posten. E-posten vises først; linja forsvinner når svaret kommer (iPhone og Mac).
- **Følg opp etter sending:** linja «Påminn meg hvis ingen svarer» på det sendte kortet nederst i samtalen (11.12).
- **✦ Gjøremål i søylen** (18.12): står alltid i søylen når en e-post er åpen (Mac: verktøylinja). Grå = lag gjøremål, blå med merke = Claude har forslag, grønn = ligger i Gjøreliste. Arket: «Ligger i Gjøreliste», gjøremålet som i Gjøreliste (tittel, grå notat, frist, poeng), «Huk av og arkiver», «Arkiver, behold gjøremålet», «Åpne i Gjøreliste». Arkiver-knappen huker fortsatt av.
- **Gjøremålet øverst i innboksen:** én lav rad øverst i lista (ikke i topplinja), sirkel huker av, av/på i Innstillinger.
- **Eldre navn:** et navn på en adresse kan gjelde fra en dato (verv som bytter person).
- **Bilder i e-post** (12.12): innstillingen «Hent bilder på forhånd» – «Alltid» (standard, som før), «Bare fra folk jeg har skrevet med», «Aldri på forhånd». iPhone: Innstillinger, egen gruppe rett under «Lesing»; Mac: Generelt.

**Erstattet:** Fikens lilla «Gå til EHF-oversikten»-knapp nederst i e-posten (→ knapp øverst 11.12) · «Merk som viktig velges i Send senere-arket» (→ arket «Sending» 12.12).

# Historikk – beslutningene slik de ble tatt

## Vedtatt (Tor 4.12.2026) – gjøremålet øverst
- **Ett gjøremål øverst i innboksen**, som en lav rad øverst i lista (samme stil som «Ingen svar fra …»), ikke i topplinja – der står søkefeltet til høyre for «Innboks ⌄», og plassen i høyden er knapp. Raden ruller bort med lista. Vises ikke i mapper, utsatt eller mens du søker.
- Trykk på teksten åpner gjøremålet i Gjøreliste (`gjoreliste://task/<id>`, nettsiden hvis appen mangler). Sirkelen til venstre huker av: hake og strek et øyeblikk, så angre-boblen «Gjort · +N p» og neste gjøremål. Sveip mot venstre = Gjort, mot høyre = Vis en annen (hoppes over resten av dagen). Langt trykk: Gjort, Åpne i Gjøreliste, Vis en annen, 👍/👎 «Hjelper dette valget deg i gang?», Skjul linja.
- Undertekst: grunnen (Frist i dag / Kjapp start / Kjapp en / Mye for lite / Viktigst nå) · minutter · poeng.
- Valget skjer gratis i Supabase (`brev_neste_gjoremal`, ingen KI). Tommel ned (netto −2) på en måte å velge på gjør at den hoppes over. Logg i `spill_logg`, eksperiment `brev_neste`.
- **Fontenen først (Tor 28.12.2026):** er en av de tre fontene-oppgavene forfalt, viser linja den («På tide») til den er krysset av eller hoppet over med «Vis en annen». Avkryssing og Angre virker som i Gjøreliste. Alt skjer i databasen, likt på iPhone og Mac.
- Mac: samme rad øverst i lista, med avkrysningsboks, «…»-meny og «Gjort · Angre» i raden i noen sekunder.
- Av/på: Innstillinger → Gjøremål (iPhone), Generelt (Mac).

## Vedtatt (Tor 5.12.2026) – vedlegg skal synes
- I lista (iPhone og Mac) får e-post og samtaler med vedlegg et merke under første linje: binders + filnavn (+ antall flere) i appens farge (`VedleggMerke` i Models). Gjelder hele samtalen, så vedlegg i en eldre e-post i samtalen også synes.
- Sammenfoldede kort i samtalen viser binders + antall i appens farge, ikke en liten grå binders.
- Kalenderinvitasjoner (.ics) og bilder inni teksten regnes ikke som vedlegg her.

## Vedtatt (Tor 5.12.2026) – EHF videre som PDF
- EHF-varsler fra Fiken for leverandører i Supabase-tabellen `brev_ehf_regler` får et kort øverst i e-posten (`Models/EHFKort.swift`, felles med Mac): Brev henter PDF-en Fiken har laget av EHF-en med en gang, og viser mottaker, emne, vedlegget og teksten som sendes (bak «Teksten som sendes»).
- «Send PDF og slett EHF-en»: sendes fra kontoen varselet kom til; når serveren har tatt imot e-posten, flyttes EHF-en til papirkurven i Fikens EHF-oversikt. Ingenting sendes uten trykket. Sendt-status ligger i `brev_ehf_sendt` (lik på iPhone og Mac).
- «Gå til EHF-oversikten» (Tor 11.12.2026): i alle EHF-varsler fra Fiken står den som knapp øverst i leseren (over EHF-kortet) og åpnes i nettleseren i Brev (iPhone: Safari-arket, Mac: nettleservinduet). Fikens egen lilla knapp nederst i e-posten fjernes (Historikk.ryddJS punkt 8; «Vis original» viser den).
- Krever at Brev er logget inn på Fiken (eget innloggingsark med Fikens side; e-post og passord). Mangler innloggingen, står «Logg inn på Fiken» i kortet.

## Vedtatt (Tor 6.12.2026) – bilder i vedlegg sveipes ned
- Et bilde åpnet fra et vedlegg kan sveipes ned for å lukkes, som i Bilder og Mail (`Views/Vedleggsvisning.swift`). E-posten synes under mens bildet dras. Er bildet zoomet inn, ruller du i bildet i stedet. PDF og andre filer lukkes fortsatt med Ferdig.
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
## Google-dokumenter vises som PDF i Brev (Tor 7.12.2026)
Lenker til Google Dokumenter, Regneark, Presentasjoner og filer i Disk åpnes ikke i nettleseren, men hentes som PDF (som kontoen e-posten kom til) og vises i et ark (`Models/GoogleDokument.swift`, felles med Mac). Verktøylinja: Ferdig, Del, og ⋯ med «Åpne i Møter» (bare når navnet ser ut som protokoll/saksliste/innkalling/referat) og «Åpne i nettleseren». Brev ber om lesetilgang til Disk (`drive.readonly`); kontoer logget inn før 7.12 får «Gi tillatelse» første gang. «Åpne i Møter» laster PDF-en opp som i «Del → Møter» (Claude finner møtet) og åpner `moter://dokument/<id>`. Har innboks-kjøringen allerede lest protokollen inn i et møte (dokument-ID-en står i mote_moter.kilde eller mote_dokumenter.kilde), åpnes det møtet rett med `moter://mote/<id>` – ingen ny opplasting og ingen KI-kostnad.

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

## Vedtatt (Tor 8.12.2026) – nye svar i åpen samtale
- Kommer et svar mens samtalen står åpen, dukker det opp nederst med en gang (live), uten å lukke og åpne. Ligger det utenfor skjermen: liten boble nederst «↓ Nytt svar fra X» (samme stil som angre-boblen), trykk ruller ned. Ingen boble for dine egne svar. Gjelder også Mac.

## Vedtatt (Tor 9.12.2026) – vedlegg i samtalen og arkiverte e-poster
- **Arkiverte e-poster tidligere i samtalen** hentes fra arkivet / «Alle e-poster» og står øverst, sammenfoldet, som i Spark. Et «Sv:» står aldri først bare fordi e-posten det svarer på er arkivert.
- **Linja «4 vedlegg · 3 i Møter»** står rett under emnet i samtaler med flere e-poster (valgt skisse: topplinja fra den kompakte, boblene fra A). Sammenfoldet er den én linje; trykk folder ut alle vedleggene i samtalen som bobler (filnavn uten endelse, fornavn · dato, «I møtet» eller «Legg i møtet»). Siste boble er møtet, «Åpne i Møter». Trykk på en boble åpner vedlegget, og du blar gjennom alle. Hold inne: «Vis e-posten det kom med». «Legg i møtet» legger fila i møtet med en gang, med «Angre» i boblen i 6 sekunder. E-postkortene er som før. iPhone og Mac (`Models/SamtaleVedlegg.swift`, felles; SQL-funksjonen `brev_vedlegg_i_moter`).

## Eldre navn på adresser som går på omgang (Tor 10.12.2026)
Foreningen flytter e-postkontoer videre ved vervbytte. Et navn du gir en adresse kan gjelde fra en dato; e-post sendt før får det eldre navnet (tabell `brev_navn_tidligere`, synkes mellom iPhone og Mac). Endre navn viser delen «Navnet har skiftet person» bare når navnet i e-postene har skiftet person, eller et eldre navn er lagret. Kontakter og Google-kontakter får bare det nyeste navnet.

- **Følg opp etter sending** (Tor 11.12.2026, skisse A): det sendte kortet nederst i samtalen har linja «Påminn meg hvis ingen svarer» (meny: om 1 dag / 3 dager / 1 uke, Fjern påminnelsen). Når valgt: «Påminner fre. 14.12 hvis ingen svarer». Mac: samme linje på raden i Utboks. `Models/FolgOppLinje.swift`. Valget under Send senere i skrivevinduet er beholdt.

## Vedtatt (Tor 12.12.2026) – bilder i e-post
Tor: «For bilder i brev så behold det som det er i dag, men lag en setting i innstillinger for å endre.» (feiljakt gj-b06-09)
- Innstillingen **«Hent bilder på forhånd»** med tre valg: **«Alltid»** (standard – bildene hentes og lagres på forhånd for alt i innboksen, også Søppelpost, som før), **«Bare fra folk jeg har skrevet med»** (kontakter og folk du har sendt e-post til; ukjente avsendere og Søppelpost får bildene først når e-posten åpnes) og **«Aldri på forhånd»**.
- iPhone: Innstillinger, egen gruppe rett under «Lesing», valgene som rader med hake. Mac: Innstillinger → Generelt, som radioknapper. Én setning under forklarer forskjellen.
- Når e-posten åpnes, viser leseren bildene fra nettet og lagrer dem, så den virker uten nett neste gang.
- Bilder over 3 MB stoppes mens de lastes ned (før ble hele fila hentet og så kastet).

## Designvalg fra feiljakten (Tor 12.12.2026, krysset «Ja, gjør dette» på tegnet skisse)
- **Kalenderforslaget:** «Legg til» og «Nei takk» får minst 44 pt trykkflate uten at de ser større ut (`storTrykkflate()` i `Kalenderforslag.swift`). Bare iPhone – Mac brukes med mus.
- **Google-dokumentet:** «Åpne i Møter» er en egen knapp (Møter-symbol + «Møter») ved ⋯-menyen øverst, ikke inne i menyen. Menyen har bare «Åpne i nettleseren». Gjelder iPhone og Mac (felles kode i `Models/GoogleDokument.swift`).


## Invitasjoner: e-posten under kortet (Tor 16.12.2026, skisse godkjent)
Tor: «kan ikke hele den stå som standard som e-post body også … det kortet på toppen kortes ned litt». Bare tre endringer, alt annet som før (uka, «Står alt i kalenderen», datoflis, Ja/Kanskje/Nei):
1. «Fra Eirik Larsson · 3 deltakere ⌄» på én linje (trykk viser navnene).
2. Svaret er én liten farget linje under knappene («Svart ja · arrangøren har fått beskjed»), ikke en stor farget boks.
3. Hele e-posten står under uka med en gang; knappen «Åpne tilhørende melding» er borte. Møteteksten står da ikke i kortet (den er i e-posten). Har e-posten ingen tekst utover møteteksten, står teksten i kortet som før. Googles gjentatte dato/gjester/svarknapper/bunntekst ryddes bort (`Historikk.ryddJS` punkt 9, aldri noe med møteteksten eller Meet/Teams/Zoom-lenker), med «Ryddet av Brev · Vis original».
Mac: viste allerede e-posten under kortet; får samme rydding.

## ✦ Gjøremål i søylen (Tor 18.12.2026, ønskeliste – skisse A)
Tor: «en sånn Spark/KI/fancy knapp i menyen til høyre … grå til standard … blå med et badge hvis du har forslag … grønn hvis gjøremålet er lagret … popper ut med en visning av hvordan gjøremålet ser ut i Gjøremål og en bekreftelse … en knapp for Arkiver men behold gjøremålet.»
- Knappen (`sparkles`) står alltid i søylen i leseren, der den oransje «Gjøremål +N» sto før (den viste seg bare med gjøremål eller forslag). Mac: samme knapp i verktøylinja med tekst.
- **Grå:** ingen gjøremål – trykk åpner «Lag gjøremål» (samme ark som i ⋯-menyen). **Blå med merke 1:** Claude har et forslag – arket «Forslag fra Claude» med «Legg til i Gjøreliste» / «Avvis». **Grønn:** gjøremålet ligger i Gjøreliste (også når det er gjort).
- Arket: grønn bekreftelse «Ligger i Gjøreliste» (Gjort/Strøket), så «Slik ser det ut i Gjøreliste» med tittel (kan endres), grå notat, frist og poeng. Så «Huk av og arkiver» (oransje) og **«Arkiver, behold gjøremålet»**, og til slutt «Åpne i Gjøreliste».
- «Arkiver, behold gjøremålet» arkiverer hele samtalen uten å huke av (2 poeng som vanlig arkivering). Brev sier fra til databasen (`brev_behold_gjoremal`), så triggeren `innsamling.epost_arkivert` heller ikke krysser av. Arkiver-knappen huker fortsatt av gjøremålet.

## 21.12.2026 – «Ser etter møter i e-posten» mens Claude leser
Tor: Brev foreslo «Møte med Odin Ihlen 5. januar» fra «kommer ikke tilbake før 5. januar». Fra nå avgjør Claude Haiku møteforslagene (ikke Apples modell på enheten). Tor: «det er helt ok at eposten kommer først også tar møtescanningen noen ekstra sekunder … progressbar eller spinnende ikon øverst i mailen». Linja står der forslaget kommer (`Models/MoteLeserLinje.swift`, felles iPhone/Mac).

## Vedtatt (Tor 22.12.2026) – toppen av åpen e-post (tegnet skisse)
«Den spacen må også redesignes da den ser stygg ut tar for mye plass.»
- **Navnet deler aldri linje med datoen.** Det brytes ved ord, aldri orddeling eller ellipse. Avataren viser bokstaver, aldri «(».
- **Linja under:** «Til: …» · «i dag 12:53» / «i går 12:53» / «3. des. 12:53» (år bare når det ikke er i år). Hele datoen står blant mottakerne og leses av VoiceOver.
- **Fiken (`Models/FikenSeksjon.swift`):** rad 1 er filene i blått, trykk åpner; over tre blir «N vedlegg» som foldes ut. Rad 2: «→ Send til Fiken» (fylt grønn, 40 pt), «Betal» (kantlinje), × («Ikke faktura», med angre-boble). «Dette ser ut som en faktura» er borte. Særtilfellene har én liten grå linje.
- **Sendt:** «✓ Sendt til Fiken 22. des.» · «Betal». Er regningen registrert, står betalingsstatusen der i stedet, på én linje: «Registrert, ikke betalt», «Venter på SMS i Fiken», «Betalt i Fiken».
- **Filene vises ikke to ganger:** står de i Fiken-seksjonen, er vedleggsrutene under teksten borte.
- **Mac:** samme topp og seksjon. Filene gjentas ikke i seksjonen, fordi vedleggsraden alltid står i vinduet (med dra ut og lagre).

## Vedtatt (Tor 23.12.2026) – mottakerlinja og hvor samtalen åpnes
- «Ikke gi meg linjeskift her på mottat e-post»: `EpostTopp` velger den første som får plass: alt på én linje, mottakeren alene i full bredde, samme med mindre skrift, og til slutt bare domenet (hele adressen ved trykk). Knappene er 44 × 44 pt, men tar 32 pt av høyden.
- «jeg ender opp med å se på helt feil e-post»: `holdMål` holder e-posten øverst hver gang noe i samtalen får ny høyde. Ingen ventetider. Første gang Tor ruller eller trykker, slipper den. Fra et søk åpnes treffet, og nyere e-poster i samtalen åpnes ikke av seg selv. Samme på Mac.

## Vedtatt (Tor 23.12.2026) – e-posten er ferdig før den åpnes
Tor: «jeg kan se at den blir "bygget" live … Det går ikke. For all e-post må du ha gjort det på forhånd før jeg i det hele tatt klikker på den.»
- `Ferdigstiller` rydder hver e-post som er lagret på enheten i en usynlig nettvisning når den er hentet, og lagrer den ferdige siden i `BodyDisk`. Nettet er sperret der, så avsenderen ser ingenting. Endres ryddeskriptene eller stilen, gjøres alt på nytt av seg selv.
- Gjelder de 1000 nyeste per konto (Tor 23.12: «hvorfor bare 150»). Innboksen først, resten på wifi og ikke i strømsparing. Arkivert e-post forblir klar. Bilder utenfor innboksen hentes fortsatt når e-posten åpnes.
- E-post som ikke er klargjort (ikke lagret, helt ny), vises først når den er ferdig ryddet og målt, høyst ett sekund. Den er klar neste gang.
- Om historikken skjules, bestemmes når teksten vises. Finner Brev flere e-poster i samtalen etterpå, står teksten som den er.
- Mac: samme, og bildene leses fra Mac-en i stedet for fra nettet ved hver åpning.
- Bilde trykket inne i e-posten: sveip ned lukker, som for vedlegg.

## Vedtatt (Tor 23.12.2026 kl. 13:21) – hele siden er ferdig, ikke bare teksten
Tor: «Epostene "bygges" fremdeles live jeg kan se boblene forme og teksten flyte på plass.»
- `Apneklar` gjør siden ferdig for radene som står på skjermen: samtalen, innholdet i kortene og nettvisningen (lastet, målt og tegnet bak appen, `Nettbasseng`, høyst 8). Ingen server, ingen KI, og e-posten merkes ikke lest. Bilder fra nettet hentes ikke på forhånd uten «Hent bilder på forhånd».
- Er en e-post ikke klar, er siden tom til alt er på plass, og vises så i ett. Hjul etter et halvt sekund, bare når teksten må hentes fra serveren.
- Arkiverte e-poster i samtalen hentes fra søkeindeksen på telefonen. Finnes det flere på serveren, venter de bak «↑ N eldre» øverst til Tor trykker, i stedet for å skyve på teksten.
- Nye deler på siden: ta dem med i `Apneklar.Side`, aldri legg dem inn over teksten etter at siden er vist.

## Rettet (Tor 23.12.2026 kl. 15:21) – teksten raste og ble forskjellig hver gang
- iOS forstørret skriften på egen hånd (`text-size-adjust`), men ikke linjehøyden. Slått av: e-posten vises i avsenderens størrelser.
- Nettvisningen ligger i `WebRamme`, så teksten ikke brytes på nytt mens siden glir inn. E-posten skaleres én gang per bredde.
- Siden vises først når iOS har tegnet teksten (`tegnet`).
- **Endrer du åpningen av en e-post: film den før du sender ut.** Push til `lesertest/<navn>`; filmen kommer i grenen `lesertest-ut/<commit>` etter ca. 3 minutter (`Lesertest.swift`, `.github/workflows/lesertest.yml`).
