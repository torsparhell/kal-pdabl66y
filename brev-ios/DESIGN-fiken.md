# Design – Brev: Fiken og regnskap i Brev

Flyttet uendret fra `DESIGN.md` 12.12.2026, eldst først. **Nyere seksjoner går foran eldre** når de sier noe annet. Reglene for hele appen står i `DESIGN.md`.

## GJELDER NÅ (sammendrag – les dette først)
Skrevet 12.12.2026 ut fra seksjonene under og et søk i koden. Sier sammendraget og en seksjon forskjellige ting, gjelder den NYESTE seksjonen og koden – rett da sammendraget. Ny beslutning: ny seksjon nederst OG oppdater punktet her.
- **Fiken-kortet** øverst i e-poster med bilag: «Send til Fiken». Utlegg med kvitteringer sendes bare til Fiken og merkes som søknad – Brev viser ingen linjer, kontoer eller beløp; Regnskap gjør det til ett kjøp.
- **«Betal i Fiken»**: rad under Fiken-kortet for vanlige fakturaer. Arket er SAMME side som «Bokfør kjøp» i Regnskap (`felles/Regnskap/BokforView.swift`) – aldri en kopi. Etterpå Fikens side for kjøpet; status i tittelfeltet. Mac har samme rad og ark, uten «Fortsett i Regnskap».
- **Aritma-innlogging:** nøkkel i søylen på Fiken-siden, lagret i nøkkelringen per app, uten Face ID.
- Skannede fakturaer uten tekst fanges også opp (11.12). Bilag sendes med logisk navn som emne, ett bilag per e-post.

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
