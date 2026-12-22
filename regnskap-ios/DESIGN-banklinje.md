# Design – Regnskap: Banklinjesiden, føring og bilag

Flyttet uendret fra `DESIGN.md` 12.12.2026, i samme rekkefølge (eldst først). **Nyere seksjoner går foran eldre** når de sier noe annet om samme skjerm. Reglene for hele appen står i `DESIGN.md`.

## GJELDER NÅ (sammendrag – les dette først)
Skrevet 12.12.2026 ut fra seksjonene under og et søk i koden. Sier sammendraget og en seksjon forskjellige ting, gjelder den NYESTE seksjonen og koden – rett da sammendraget. Ny beslutning: ny seksjon nederst OG oppdater punktet her.
- **Hele siden står åpen på én skjerm** (1.10): seksjonene Bilag, «Kjøp – føres som kostnad» / «Inntekt – føres som salg», Internt bilag (bare Vipps og tilbakebetaling) og «Slik føres det i Fiken». Ingen steg å folde ut.
- **Banklinja er én rad** (`BanklinjeKompakt`): pil, «d.m · hvem · bankkonto», beløp i farge, lås. Trykk viser teksten fra nettbanken. Er Fiken og nettbanken uenige om navnet: oransje linje under.
- **Valgt bilag er én rad:** kildesymbol, logisk navn (`Bilagsnavn`), grønn hake med beløpet når det stemmer (oransje «Annet beløp» ellers) og «Bytt». Trykk på navnet åpner bilaget. «Bytt» viser forslagene, e-posten, «Andre bilag» og søket.
- **Føringen:** etikett til venstre, verdi i appens farge til høyre. Hvorfor kontoen er foreslått ligger bak ✦ (`HvorforKnapp`), ikke som tekst. Kontekst (kalender, vedtak) bak en rad med antall (`KontekstKnapp`). Kortholder-feltet vises bare når bilaget mangler. Mangler noe: bunnteksten «✓ er grå: mangler …» i oransje. ✓ er aldri grå uten forklaring.
- **«Slik føres det i Fiken · uten mva»:** to rader, Debet og Kredit, med kontomerke og beløp.
- **Nederst:** «Lagre som utkast» og «Ignorer linjen» som to små knapper uten bakgrunn.
- **Bilagsregler som gjelder uansett utseende:** alle banklinjer må ha bilag, også innbetalinger (0.14) · et bilag med annet beløp, eller en leverandørfaktura på en innbetaling, velges aldri av seg selv (0.15.1) · bevisene vises på raden: beløp, dato, ord, med sitat fra bilaget (0.17) · e-posten bilaget kom med vises først i bevisene (0.20) · flere bilag kan velges, «Velg også» (0.21.2) · «Påbegynt i Fiken» viser utkast med samme beløp (0.15.1) · advarsel i rødt når kontoklassen ikke passer retningen, og innbetaling på kostnadskonto stopper ✓ (0.15).
- **Kontoforslaget** teller hele historikken per mottaker, org.nr. og ord i tittelen, og sier hvorfor med tall (0.21.3). KI-sjekkens forslag brukes før det appen har lært (se `DESIGN-forside.md`). En konto Tor har valgt, røres aldri.
- **Bilag fra e-posten** (0.70, fra 12.12 del av `regnskap_koble()`): bare eksakt beløp, legges i Fiken-innboksen og velges av seg selv med raden «Fra e-posten: avsender · dato» og «Ikke dette bilaget». «Funnet i e-post og meldinger» viser bare treff med samme beløp, og vises når bilaget mangler, eller etter «Bytt» – aldri når bilaget er kjent (22.12.2026).
- **Blå og grønn linje åpner ferdig utfylt** (2.46, Tor 22.12.2026: «Trenger denne faktisk søke?»): bilaget, beskrivelsen og kontoen står der fra første bilde. `Bilagsvalg` er eneste regel for om bilaget passer, både for fargen på forsiden og for siden.
- **Kvittering er boble, aldri OK-boks** (1.33): `store.melding` → `KvitteringBoble`. Feil går til `store.feil` med «Lukk». **«Alle linjer» er samme liste som fanen Regnskap.** Utfoldet rad har synlig «Ignorer». **Fullt sveip fører ikke** – trykket fører.

**Erstattet – les ikke som gjeldende utseende:** stegkortet «1 Bilag / 2 Føring / 3 Internt bilag» i 0.44/0.45 (→ 1.10) · den store banklinjeboksen «Penger inn/ut» med etiketter og bunntekst i 0.15 (→ én rad 1.10) · de grå låste feltene Dato, Mva, Beløp, Betalt til/fra (fjernet 0.44) · blyanten på Beskrivelse og «✦ hvorfor» som tekst under kontoen (→ ✦-knappen 1.10) · raden øverst som sier hva ✓ gjør, og den oransje «✓ er grå»-boksen (→ bunnteksten 0.45/1.10) · raden «Utkast og ignorer» (→ to små knapper 1.10) · det trege e-postsøket per linje og «Fra samme person – annet beløp» (tatt bort 0.70) · `AlleLinjerView` med egne seksjoner (→ felles liste 1.33) · «Uten bilag» inne i «Andre bilag» (borte 0.15.1).

# Historikk – beslutningene slik de ble tatt, eldst først

## Funnet i e-post og meldinger (0.9, Tor 5.12.2026: «Når det mangler bilag så søk på kasserereposten … Og sjekk meldingsappene», også private chatter med dem det gjelder)
- På banklinja, når bilaget mangler: egen seksjon **«Funnet i e-post og meldinger»** rett under Bilag (ikke gjemt under «Andre bilag»). Rader med ikon (binders = vedlegg, konvolutt = kvitteringen står i e-posten, snakkeboble = melding), avsender, dato, chat/emne og grønt «Samme beløp». Trykk viser bilaget (Hurtigvisning) eller e-posten. Under hvert funn: «Hent til Fiken-innboksen» (e-post uten vedlegg: «Lagre e-posten som bilag», PDF laget på telefonen). Etterpå velges bilaget på linja av seg selv.
- Den gamle e-postlista under «Andre bilag» er erstattet av seksjonen.
- E-post: hele kasserer-postkassen søkes (Gmail-søk, også PDF-innhold), ikke bare kopien fra november.
- Meldinger: den daglige gjennomgangen leter i foreningschattene og i samtaler med den linja gjelder, og noterer funnet (aldri rett i Fiken). Raden viser hvem, hvilken chat og dato; knappen er «Velg bildet fra Bilder» (Tor lagrer bildet fra chatten først).

## Tydelig hva ✓ gjør (0.14, Tor 5.12.2026)
- Alle sider med ✓ (Registrer) har en rad øverst i innholdet som sier hva ✓ gjør, eller hva som mangler når den er grå. ✓ blir aldri grå uten forklaring.
- Alle banklinjer må ha bilag, også innbetalinger.
- Bilag foreslås bare som kort når appen kan si hvorfor (samme beløp, dato nær banklinja, samme navn) – grunnen står på kortet. Resten ligger under «Andre bilag».
- Kontingent: «Føres nå» viser per klubb banklinje, konto, bilag og betalt fra (Fikens ord); «Ført fra før» for seg.

## Presist føringsskjema (0.15, Tor 5.12.2026: «UTROLIG vanskelig å skjønne … et regnskapsprogram må ha et mer nøyaktig og presist design»)
Bakgrunn: en kontingentinnbetaling fra forbundet ble foreslått som «SAFETEC rapport» på 7798 (kostnad), og det var ikke lett å se at det var feil – beskrivelsen hadde ingen etikett, og alle felt så like ut.
- **Banklinja øverst er fakta:** «Penger inn» (grønn) / «Penger ut» (rød) med pil, beløpet stort i samme farge, bankkontoen, så «Skrevet i nettbanken» (bankteksten uten «OPPGAVE»/«OVERFØRT») og «Fiken kjenner igjen mottakeren/avsenderen» – hver med liten etikett, aldri et navn uten forklaring. Nevner de to hvert sitt navn, sier en oransje linje det og at bilaget avgjør (Tor 6.12.2026: «Til Butikk AS» og «OPPGAVE Til: Ola Nordmann» var forvirrende). Footer: «Fra nettbanken – kan ikke endres.»
- **Overskriften sier hva som føres:** «Inntekt – føres som salg» (grønn) eller «Kjøp – føres som kostnad» (oransje).
- **Endrebart vs. fast:** felt du kan endre har verdien i appens farge (blågrønn) og pil; Beskrivelse har etikett med blyant. Felt fra banklinja (Dato, Mva, Beløp, Betalt til/fra) er grå med lås. Mangler en verdi, står «Velg» i oransje.
- **Kontoen med kontoklasse:** kontonummeret som farget merke (inntekt grønn, kostnad oransje, balanse grå, finans lilla), navnet og klassen under, og «✦ <hvorfor appen foreslo den>» bare når kontoen er appens forslag.
- **Advarsel i rødt** når kontoklassen ikke passer retningen (penger inn på kostnadskonto, penger ut på inntektskonto). Innbetaling på annet enn inntekts-/finanskonto stopper ✓ («✓ er grå til … en inntektskonto»).
- **«Slik føres det i Fiken»:** posteringen som debet/kredit-tabell (bankkonto og valgt konto) før ✓, med én linje om hva som skjer.
- Byggeklossene ligger i `Foringsdesign.swift` og skal brukes på andre føringssider også (økta, kontingent, bokfør kjøp).

## Bilag på banklinja (0.15.1, Tor 5.12.2026)
- **Trykk på et bilagskort viser bilaget** (ark med Lukk og Velg / Fjern valget øverst). Hold inne: Velg / Fjern valget / Vis bilaget.
- **Valgt bilag kan fjernes:** rad «Fjern valgt bilag» (rød) rett under det valgte bilaget, og sveip på raden. («Uten bilag» inne i «Andre bilag» er borte.)
- **Beløp og retning styrer forslagene:** et bilag med kjent beløp som er et annet enn banklinja, eller en leverandørfaktura på en innbetaling, blir aldri kort eller valgt av seg selv – heller ikke når Fiken foreslår det. I «Andre bilag» står de nederst med oransje «Annet beløp: X». Rekkefølge: samme beløp, samme navn, dato nær, resten.
- **«Påbegynt i Fiken»:** finnes et utkast i Fiken med samme beløp (et feilet forsøk flytter bilaget inn i utkastet), vises det over Bilag med kontomerke, tekst og bilaget, og «Legg bilaget tilbake og slett utkastet» (med spørsmål) – bilaget velges da på linja. Edge-funksjonen `regnskap-utkast` (kilde `regnskap-ios/supabase/utkast/index.ts`).

## Bevis for bilagene (0.17, Tor 5.12.2026: «gjør det tydelig hvorfor du tror disse vedleggene er korrekte og gjør det lett for meg å verifisere»)
- Appen leser hvert bilag i Fiken-innboksen på telefonen (PDFKit / Apples tekstgjenkjenning, gratis), én gang per bilag (huskes i telefonens mellomlager), og finner beløp, datoer og ord.
- Hver rad under «Andre bilag» viser bevisene: **beløpet** (grønt «1 799,04 står i bilaget», oransje «står ikke i bilaget – største beløp er X»), **datoen** nærmest banklinja (antall dager før/etter), og **ord fra banklinja** (mottaker/melding) som står i filnavnet eller bilaget. Under hvert bevis står linja fra bilaget i grått som sitat, så Tor kan se det uten å åpne filen.
- «Andre bilag» er delt: bilag med grunn øverst (best først), «Annet beløp i bilaget (N)» og «Uten tegn på at de passer (N)» foldet sammen. Mens appen leser: «Leser bilagene på telefonen … 12 av 71».
- Trykk på en rad åpner bilaget med bevisene øverst (sjekk mot det du ser) og Velg øverst til høyre. Sveip til høyre = Velg med en gang. Hold inne = Velg / Vis. (Før valgte trykk bilaget direkte.)
- Det valgte bilaget og kortene øverst bruker de samme bevisene.

## Kontekst ved bilagene (0.20, Tor 6.12.2026: «alltid vis kontekst om du kan og du tror det er nødvendig»)
- Et bilag i Fiken-innboksen har bare et filnavn (f.eks. BILAG123.pdf). Appen finner e-posten bilaget kom med i kasserer-postkassen (Edge-funksjonen `regnskap-kilde`, søk på filnavnet) og viser **først i bevisene** en linje med konvolutt: «E-post fra Kari Nordmann 16.9: Utlegg X», med de første linjene i e-posten i grått under («Utlegg Lokomotiv, Ola Nordmann»).
- Er bilaget videresendt av Tor, vises den opprinnelige avsenderen og teksten. Står avsenderens navn også på banklinja, er linja grønn («– samme navn som banklinja») og teller som bevis.
- Bilagskortene øverst viser det samme kort med konvolutt («Nordmann: Utlegg Lokomotiv, Ola Nordmann»).
- Bare de ti mest lovende bilagene (og det valgte) slås opp, og svaret huskes på telefonen, så det ikke koster mer enn nødvendig.
- Regel for videre arbeid: der appen kan finne konteksten (e-post, chat, kalender, protokoll), skal den vises ved forslaget, så Tor slipper å spørre hvorfor.

## Flere bilag på samme linje (0.21.2, Tor 7.12.2026: «Jeg må kunne velge opp til flere bilag»)
- Første bilag velges med **Velg**. Er ett valgt, sier forhåndsvisningen **Velg også** (legges ved i tillegg), med en liten «Velg bare dette» over bilaget for å bytte ut. Sveip til høyre i «Andre bilag» og hold inne på kort gjør det samme.
- Alle valgte bilag har ramme på kortet og står som rader under kortene (det første med bevisene, resten «Legges også ved»). «Fjern valget» på et valgt bilag tar bare det ut; «Fjern alle N valgte bilag» tømmer.

## Kontoforslaget lærer av titlene (0.21.3, Tor 7.12.2026: «skal ikke den være smart og lære av mine titler og kontoer?»)
- Før husket appen bare den siste kontoen per mottaker/ord, så forslaget ble «samme som forrige kjøp». Nå teller den hvor ofte hver mottaker, hvert org.nr. og hvert ord i titlene har gått til hver konto – i hele kjøpshistorikken i Fiken og i det Tor velger i appen (valg i appen teller dobbelt).
- Alle sporene stemmer sammen. En mottaker som føres på mange ulike kontoer (utlegg) veier lite; da avgjør ordene i tittelen.
- Skriver Tor om Beskrivelse, foreslås kontoen på nytt ut fra tittelen (etter en liten pause). En konto Tor selv har valgt, røres aldri.
- Linja under kontoen sier hvorfor, med tall: «‹lønnskurs› har gått til 6864 alle 16 gangene».

## Banklinjesiden i tre steg (0.44, Tor 8.12.2026: «veldig veldig langt og rotete» – valgte skisse B)
- Under banklinja står tre steg: **1 Bilag**, **2 Føring** (med «Inntekt/Kjøp – føres som …» som overskrift) og **3 Internt bilag** (bare Vipps og tilbakebetaling). Hvert steg er én rad: grønt merke med hake når det er klart, oransje tall og oransje oppsummering når noe mangler, pil som viser at det kan foldes ut.
- Steg som er klare når appen har fylt ut, er sammenfoldet; steg som mangler noe, er åpne. Etter det bestemmer Tor (valget låses, så et steg ikke klapper sammen mens han velger flere bilag).
- Alt innhold er det samme som før, bare inne i stegene: kort, valgt bilag, Andre bilag, Funnet i e-post og meldinger og Vedtak i Bilag; Kunde, Beskrivelse, Konto, advarsel, Viderefakturer og Kalender i Føring; Vipps-overføringen og tilbakebetalingen i Internt bilag.
- **Endret fra 0.15 (Tor sa ja):** de grå låste feltene Dato, Mva, Beløp og Betalt til/fra er fjernet – de står i banklinja øverst, og mva står i bunnteksten til «Slik føres det i Fiken». Den lange forklaringen under Bilag og under føringen er tatt bort.
- Grå ✓ forklares fortsatt øverst (0.14). Når alt er klart, står «Alle steg er klare. ✓ fører …» under stegene.
- «Lagre som utkast» og «Ignorer linjen» ligger under én rad «Utkast og ignorer» nederst. Linjer som bare kobles (Legg til) har Ignorer som egen rad som før.
- **0.45 (Tor 8.12.2026: «Ja gjør det … la meg heller kunne klikke for å få frem kontekst og gjør det lett å skjønne»):** alle stegradene står i ETT kort rett under banklinja. Et åpent steg vises som egne seksjoner under kortet («1 Bilag», «Inntekt/Kjøp – føres som …», «3 Internt bilag»). Den oransje «✓ er grå»-boksen øverst er borte – forklaringen står i bunnteksten under stegkortet, og det oransje steget sier hva som mangler med vanlige ord («Inntekt – velg konto: hva er pengene?»). Kontekst (kalenderen, vedtak i protokollen) ligger bak en rad med antall som Tor trykker på (`KontekstKnapp`). «Funnet i e-post og meldinger» vises fortsatt med en gang når bilaget mangler – det er der bilaget hentes.

## Kortholder (0.69, Tor 10.12.2026)
- Føring-steget har feltet «Kortholder – kort *NNNN» når bankteksten har et kortnummer. Skrives rett i feltet og lagres av seg selv.
- Historikk i `regnskap_kort`: bytter Tor navn på en kortholder senere, gjelder det fra den dagen. Retter han innen 30 dager etter at navnet ble satt, gjelder det bakover (rpc `regnskap_kort_sett`).
- Oppsummeringen viser «Betalt fra <bankkonto> med kort *NNNN (kortholder på kjøpsdatoen)».

## Bilag fra e-posten – én gjennomgang for alle linjene (0.70, Tor 10.12.2026, valgte skissen)
Tor: e-postsøket «finner bare gammelt shit», foreslo en CargoNet-regning som alt lå til forfall, og sa aldri at noe faktisk stemte.
- Edge `regnskap-epostindeks` leser hver e-post med vedlegg ÉN gang og lagrer beløp + fil-hash i `regnskap_epost_lest`/`regnskap_epost_vedlegg`. Hvilke e-poster: Gmail-søket i config-raden `regnskap-epostsok` (kvittering/faktura/receipt … med PDF eller bilde, ikke reklame, fra 75 dager før eldste ikke-førte linje – ca. 390 e-poster 10.12.2026; hele postkassen var 9 600). Kjøres i timeskjøringen (cron `fiken-hent`, Tor 10.12.2026: «gjør det på timeskjøringen») og når appen henter data (`EpostForslag.oppdater`). Bruker ingen Claude-kvote. Bildevedleggene leser appen selv (Vision, gratis).
- `regnskap_bilag_finn()` samkjører alle linjene i SQL: bare eksakt beløp, e-post 60 dager før til 20 dager etter linja, ikke vedlegg som ligger på et kjøp eller i innboksen i Fiken (samme fil), ikke e-post sendt til Fiken, ikke beløp der et kjøp alt er registrert. Én e-post per linje. Kjøres også når banklinjene lagres (trigger). **Fra 12.12.2026 er dette en del av `regnskap_koble()`**: forslagene ligger i `regnskap_kobling` (kilde `gmail`), `regnskap_bilag_finn()` kjører bare hele jobben, og tabellen `regnskap_bilag_forslag` er borte. Nytt: bare banklinjer som faktisk er åpne, og e-post fra private postkasser eller til kortkjøp i valuta foreslås bare når avsenderen står i bankteksten.
- Banklinja: finnes et forslag, legges vedlegget i Fiken-innboksen og velges av seg selv, med raden «Fra e-posten: avsender · dato» og «X kr står i vedlegget · ikke brukt i Fiken» i grønt, og «Ikke dette bilaget» (huskes i `regnskap_bilag_avvist`). Bilag-steget sier «Fra e-posten – stemmer med linja».
- «Funnet i e-post og meldinger» viser bare treff med samme beløp. Det trege søket i hele postkassen per linje og «Fra samme person – annet beløp» er tatt bort.

## Banklinjesiden på én skjerm (1.10, Tor 11.12.2026: «kortene tar for stor plass … må scrolle 2-3 sider» – valgte skissen)
- **Erstatter stegkortet fra 0.44/0.45.** Ingen «1 Bilag / 2 Føring / 3 Internt bilag»-rader å folde ut: seksjonene Bilag, «Kjøp – føres som kostnad»/«Inntekt – føres som salg», Internt bilag (bare Vipps/tilbakebetaling) og «Slik føres det i Fiken» står alltid åpne.
- **Banklinja er én rad** (`BanklinjeKompakt`): pil, «d.m · hvem · bankkonto», beløpet i farge og en lås. Trykk viser teksten fra nettbanken og hvem Fiken kjenner igjen. Er Fiken og nettbanken uenige om navnet, står en oransje linje under. Ingen overskrift eller bunntekst.
- **Valgt bilag er én rad:** symbol for kilden, logisk navn (`Bilagsnavn.tittel`), grønn hake med beløpet når det stemmer (oransje «Annet beløp» når ikke) og «Bytt». Trykk på navnet åpner bilaget. «Bytt» viser forslagene, e-posten, «Andre bilag» og søket som før; velges et annet bilag, går raden tilbake til én linje.
- **Føringen:** etikett til venstre, verdien i appens farge til høyre (Beskrivelse uten blyant, Konto med kontomerke og navn). Hvorfor appen foreslo kontoen ligger bak ✦-knappen (`HvorforKnapp`, popover) – ikke som tekst. Kortholder vises bare når bilaget mangler. Mangler noe, sier bunnteksten «✓ er grå: mangler …» i oransje.
- **Slik føres det i Fiken · uten mva:** to rader, «Debet»/«Kredit», kontomerke (+ bankkontoens navn) og beløp. Føringskontoens navn står ikke en gang til.
- «Lagre som utkast» og «Ignorer linjen» er to små knapper nederst uten bakgrunn.

## Kvitteringsboble, én banklinjeliste og kursfaktura uten ekstra spørsmål (1.33, 12.12.2026 – Tor: «kjør på, kan angres»)
- **Kvittering = boble nederst, aldri OK-boks.** `store.melding` vises av `KvitteringBoble` (RegnskapApp.swift): grønn hake + teksten, samme plass og glass som angre-boblen, borte etter ca. 6 s (9 s for lange tekster). «+N poeng» står fortsatt i teksten. Feil er ikke kvitteringer: de går til `store.feil` («Noe gikk galt», knappen «Lukk»). Sett aldri en feil i `store.melding`.
- **«Alle linjer» er samme liste som fanen Regnskap** (`Banklinjeliste` i FikenSuperforing.swift). Den gamle `AlleLinjerView` med egne seksjoner er fjernet. Fra forsiden viser den alltid alle kontoene (uten kontovalg). Søk («Tekst eller beløp») og «Legg til alle klare (N)» fulgte med inn i den felles lista – også i fanen.
- **Utfoldet rad har synlig «Ignorer»** (til venstre for «Alternativer»; bare symbolet når raden er trang). Ignorer gir angre-boble, også fra sveip og meny.
- **Fullt sveip fører ikke i Fiken lenger.** Sveip til høyre viser «Legg til»/«Betaling», og trykket fører (føring kan ikke angres i appen).
- **Kursfaktura:** «Lag faktura» i arket lager utkastet uten å spørre og går rett til Send faktura; knappen heter «Lag faktura» både øverst og nederst. Den ene bekreftelsen står før sendingen. Etterpå boble, ikke boks. Linjevalg og tekster settes fortsatt i arket før Send (ikke slått sammen til ett ark ennå).


## Felles banklinjerad (1.57, Tor 13.12.2026, skisse godkjent)
- Alle lister og topper med en banklinje bruker `BanklinjeRad` (BilagVisning.swift): kalenderbrikke «belastet»/«inn», navn (BanklinjeNavn.hvem – kortets butikk, mottaker), bankkonto · kort · person, status-merke, beløp (ut vanlig, inn grønt +, aldri rødt). Toppen av banklinjesiden har lås og viser nettbankteksten ved trykk. Lag aldri en ny banklinjerad.
