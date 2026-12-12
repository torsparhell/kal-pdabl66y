-- Bilag uten betaling (Tor 12.12.2026). Kjøres fra regnskap_koble() (hver time) via regnskap_uten_betaling_merk().
-- regnskap_data().innboks[].uten_betaling = {belop, dato, person, kontakt_id, grunn, type}
-- type: 'utlegg' (betalt av en person selv / privat kort) eller 'regning' (forfall, ikke betalt).
-- Kurssiden og flisen «Bilag uten betaling» i Superføring leser dette (regnskap-ios/Regnskap/UtenBetaling.swift).

create table if not exists public.regnskap_uten_betaling (
  kilde text not null, kilde_id bigint not null, belop numeric not null, dato date not null,
  person text, kontakt_id bigint, grunn text, laget timestamptz default now(), type text not null default 'utlegg',
  primary key (kilde, kilde_id));

-- Regler i regnskap_uten_betaling_merk():
--  * innboksbilag (ikke svarstøy) med ett kjent beløp ≥ 10 kr, ikke festet og ikke i regnskap_kobling
--  * datoen (fra teksten, ellers mottatt) er eldre enn 7 dager
--  * ingen banklinje med samme beløp fra 10 dager før til 60 dager etter
--  * ingen ført postering med samme beløp fra 30 dager før til 90 dager etter
--  * person: «Hi <Navn> ,» (app-kvitteringer), «<Navn> bestilte», «utlegg til/fra <Navn>» → kontakt i fiken.kontakter
-- Hele definisjonen: select pg_get_functiondef('regnskap_uten_betaling_merk'::regproc);
