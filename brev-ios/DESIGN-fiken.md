# Design – Brev: Fiken og regnskap i Brev

Flyttet uendret fra `DESIGN.md` 12.12.2026, eldst først. **Nyere seksjoner går foran eldre** når de sier noe annet. Reglene for hele appen står i `DESIGN.md`.

## GJELDER NÅ (sammendrag – les dette først)
Skrevet 12.12.2026 ut fra seksjonene under og et søk i koden. Sier sammendraget og en seksjon forskjellige ting, gjelder den NYESTE seksjonen og koden – rett da sammendraget. Ny beslutning: ny seksjon nederst OG oppdater punktet her.
- **Bare kasserer-kontoen leses for fakturaer** (Tor 22.12). På andre kontoer vises ingen Fiken-knapp eller hyttekort av seg selv; «Send til Fiken» finnes fortsatt i menyen.
- **Hvem som får «Send til Fiken»** (21.12): Claude Haiku avgjør (Edge `brev-fiken-sjekk`, instruksen i config `brev-fiken-instruks`), ikke ordsjekk. Mens Haiku leser, vises ingen knapp; svarer ikke Haiku, brukes den gamle ordsjekken. Usikker: både Fiken og hytta vises. Langt trykk → Send til Fiken virker alltid.
- **Hytteregninger** (21.12): regning for Lillebu/Granholtet foreslås sendt videre til hyttekomiteen – merket «Til Lillebu» på raden og hyttekortet i e-posten (samme kort og sending som EHF videre, vedleggene fra e-posten). Regninger fra/for Fiken (Fiken AS) går alltid til foreningens Fiken.
- **Fiken-kortet** øverst i e-poster med bilag: «Send til Fiken». Utlegg med kvitteringer sendes bare til Fiken og merkes som søknad – Brev viser ingen linjer, kontoer eller beløp; Regnskap gjør det til ett kjøp.
- **«Betal i Fiken»**: rad under Fiken-kortet for vanlige fakturaer. Arket er SAMME side som «Bokfør kjøp» i Regnskap (`felles/Regnskap/BokforView.swift`) – aldri en kopi. Etterpå Fikens side for kjøpet; status i tittelfeltet. Mac har samme rad og ark, også «Fortsett i Regnskap» (fra 0.204: Regnskap finnes som Mac-app fra 12.12). Er kontonummeret på fakturaen et annet enn leverandøren har i Fiken, eller ugyldig, står det en oransje linje under KID (0.246).
- **«Registrer likevel»** i banneret i «Betal i Fiken» (0.243): som i Regnskap, se `regnskap-ios/DESIGN.md`.
- **Fila i «Betal i Fiken»** vises som i Regnskap (`FilVisning` → `BilagFilVisning`, felles/Regnskap/EHFVisning.swift, 0.183): EHF/XML som lesbar faktura med «Vis rå fil» nederst, «Del» øverst i søylen (Mac: verktøylinja).
- **Aritma-innlogging:** nøkkel i søylen på Fiken-siden, lagret i nøkkelringen per app, uten Face ID.
- Skannede fakturaer uten tekst fanges også opp (11.12). Bilag sendes med logisk navn som emne, ett bilag per e-post.
- **Linje under vedlegget** (18.12.2026): det som alt er lest i fila og hvor langt den har kommet, i liten grå tekst («Faktura LO Media · 18 818,75 kr · forfall 30.10 · Ført i Fiken»). RPC `brev_vedlegg_info` (sha256), intet KI-kall. Mac: under kortet.

# Historikk – beslutningene slik de ble tatt

## Vedtatt (Tor 7.12.2026) – utlegg med kvitteringer sendes bare til Fiken
- Tor: «i Brev skal det bare stå at det skal sendes til Fiken. Mens i Regnskap som mottar den må den da forstå det som ett kjøp.»
- E-post med reiseregning/utleggsskjema + kvitteringer (minst to vedlegg, `Fiken.erUtgiftsdekning`) får det vanlige Fiken-kortet med teksten «Utlegg med kvitteringer – send til Fiken». «Send til Fiken» virker som før; i tillegg merker Brev e-posten i Supabase (RPC `regnskap_soknad_ny`: Message-ID, emne, avsender, filnavnene), så Regnskap viser filene som én søknad. Brev viser ingen linjer, kontoer eller beløp.

## Vedtatt (Tor 7.12.2026) – «Betal i Fiken»
- Tor: «Slike er veldig viktige at jeg får lagt til i Fiken og betalt med en gang, at de ikke blir glemt der.» Valgte skisse A: Regnskaps føringsside som ark inne i Brev, med «Fortsett i Regnskap».
- Raden ligger under Fiken-kortet (`BetalIFikenRad`), for vanlige fakturaer (ikke kontingentfordeling, utlegg med kvitteringer eller e-post du har sendt selv). Blå knapp «Betal i Fiken»; status etterpå: oransje til betalingen er sendt til banken og godkjent, grønn «Betalt i Fiken».
- Arket er den SAMME siden som «Bokfør kjøp» i Regnskap (felles/Regnskap/BokforView.swift) – ikke en kopi. Nederst: «Registrer og legg til utbetaling» (farget) og «Fortsett i Regnskap».
- Etter registrering: Fikens egen side for kjøpet i Brev. Tor trykker «Betal» og godkjenner med SMS (det kan ikke appen gjøre). Status i tittelfeltet, ikke en egen linje.
- Gjøreliste får et gjøremål to dager før forfall hvis regningen ikke er sendt til banken (Supabase `regnskap_regninger_sjekk`, hver morgen).
- Mac: samme rad under e-posthodet (ReaderView) og samme ark; «Fortsett i Regnskap» finnes ikke på Mac (Regnskap er bare iPhone).


## Aritma-innlogging på Fiken-siden (12.12.2026, felles med Brev)
- **Skissen valgt av Tor 12.12.2026, uten Face ID:** Fiken-siden (`FikenBetalingsside`, felles/Regnskap) har en nøkkel i søylen («Aritma-innlogging»). Den åpner arket «Aritma-innlogging» med Brukernavn og Passord (Avbryt / Lagre, «Slett innloggingen» når den finnes). Dras arket ned, lagres det som er skrevet; Avbryt lagrer ikke.
- Innloggingen ligger i nøkkelringen på denne enheten (`kSecAttrAccessibleWhenUnlockedThisDeviceOnly`, ikke iCloud), ikke delt mellom Regnskap og Brev – lagres én gang i hver app. Ingen Face ID (Tor: telefonen er låst uansett, og SMS-koden kommer til samme telefon).
- Når Aritma (vinduet Fiken åpner) har tomme felt for brukernavn eller passord, fyller appen dem inn og trykker Fortsett. Skriptet sender bare hvilket felt som mangler; passordet sendes bare inn i rammer på Aritmas adresse. SMS-feltet merkes som engangskode, så iPhone kan foreslå koden fra Meldinger.
- Status står i undertittelen: «Trykk nøkkelen for å lagre Aritma-innloggingen», «Fyller inn Aritma-innloggingen», «Skriv koden fra SMS-en», og «Aritma godtok ikke passordet – trykk nøkkelen» (da fylles ingenting mer inn før innloggingen er endret).

## Vedtatt (Tor 13.12.2026) – «Del» og lesbar EHF-faktura i «Betal i Fiken» (Brev iOS 0.183 / Mac 0.139)
- Skisse «Del-knapp og lesbar EHF-faktura også her» (Ja i Skisser til valg 13.12.2026). Før viste vedlegget i «Betal i Fiken» bare Hurtigvisning (EHF som rå XML) og hadde ingen «Del».
- Nå: samme visning som bilag fra Fiken i Regnskap – EHF som lesbar faktura (Fra, Fakturanr., Dato, Forfall, KID, linjer, Uten mva, Mva, «Sum å betale», nederst «Vis rå fil») og «Del» (`square.and.arrow.up`) øverst i søylen. PDF og bilder som før i Hurtigvisning. Koden ligger i `felles/Regnskap/EHFVisning.swift` – ingen kopi.


## Vedtatt (Tor 18.12.2026) – linje under vedlegget
- Plan «Brev og Regnskap live – les hvert dokument én gang», trinn 5. Tor godtok skissen.
- Under filnavnet: hva som er lest (type, leverandør, beløp, forfall) og status: «Sendt til Fiken», «I Fiken-innboksen» eller «Ført i Fiken». Slås opp på sha256 av fila (`brev_vedlegg_info`), bare fra det som alt er lest – intet KI-kall. Ingen linje når ingenting finnes.
- iPhone: i `AttachmentRow`. Mac: i `VedleggKort`. Felles kode: `Services/VedleggFakta.swift`. Windows: i `brev_windows_venter` (id 36).

## 21.12.2026 – Haiku avgjør Fiken, hytteregninger videre (Tor)
- «Lokomotivpersonalets forening Drammen vil ha dine fakturaer som EHF» fikk «Send til Fiken» (alt fra fiken.no med «faktura» i emnet). Tor: «slutt med den maskinelle sjekken og ta det via api calls». Testet 21.12: Haiku 34 av 34 riktige, Sonnet ikke bedre.
- Lillebu/Granholtet: «Better safe than sorry og foreslår» – kortet foreslår, Tor sender. Tor: «Hvis det er snakk om regninger FOR eller FRA Fiken så skal foreningen dekke det for alle hyttene og klubbene». Tor valgte å bruke samme kort som EHF videre i stedet for et nytt Videresend-vindu.

## Vedtatt (Tor 22.12.2026) – Fiken er en flat seksjon i e-posten, og borte fra lista
Se `DESIGN-lese.md` (toppen av åpen e-post) og `DESIGN-liste.md` (tettere innboks). Den grønne boksen og «Ikke faktura» som knapp er erstattet av seksjonen med ×.

## 22.12.2026 – «Fortsett i Regnskap» på Mac, og advarsel om kontonummeret (feilregisteret)
- Seksjonen fra 7.12 sier at «Fortsett i Regnskap» ikke finnes på Mac fordi Regnskap bare var på iPhone. Regnskap kom som Mac-app 12.12, så knappen er nå med der også, etter den faste likhetsregelen (Tor 2.12.2026). Ikke bestilt særskilt. Er Regnskap ikke installert på Macen, sier banneret det.
- Oransje linje på «Betal i Fiken» og «Kjøp»: fakturaen har et annet kontonummer enn leverandøren har i Fiken, eller nummeret er ugyldig (`Tolker.kontonummerAdvarsel`). Stopper ingenting.

## Vedtatt (Tor 22.12.2026 kl. 23:05) – bare kasserer
«Og nei bare les fakturaer fra kasserer.» Gjelder iPhone, Mac, Windows og serveren (brev-fiken-sjekk svarer nei for andre kontoer uten å spørre Claude).
