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
--  * intet registrert kjøp (fiken.kjop) med samme beløp i samme tidsrom – ubetalte regninger og API-kjøp har ikke beløp på posteringen (12.12.2026, legges inn av koble.sql)
--  * person: «Hi <Navn> ,» (app-kvitteringer), «<Navn> bestilte», «utlegg til/fra <Navn>» → kontakt i fiken.kontakter
-- Hele definisjonen: select pg_get_functiondef('regnskap_uten_betaling_merk'::regproc);

-- Kilden til innboksbilag (Tor 12.12.2026): regnskap_innboks_kilde (lagret av appen fra fiken.no
-- innkommende-bilag/dokumenter/paginering via regnskap_innboks_kilde_lagre(p jsonb)),
-- regnskap_innboks_kilde_json(document_id) → regnskap_data.innboks[].kilde_info
-- {hvordan EPOST|WEB|APP|API, opprettet, av, av_epost, fra_epost, fra_navn, emne, epost{konto, dato, fra, fra_navn, emne}}.
-- epost = siste e-post i regnskap_epost_lest/_vedlegg (alle postkassene) med samme filnavn, før bilaget kom til Fiken.
