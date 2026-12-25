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
--  * beløpet: det Tor har bekreftet, ellers det Haiku leste (regnskap_ai_belop), ellers tall i teksten
--  * datoen (rettet av Tor, ellers fra teksten, ellers mottatt) er eldre enn 7 dager
--  * ingen banklinje med samme beløp fra 10 dager før til 60 dager etter
--  * ingen ført postering med samme beløp fra 30 dager før til 90 dager etter
--  * intet registrert kjøp (fiken.kjop) med samme beløp i samme tidsrom – ubetalte regninger og API-kjøp har ikke beløp på posteringen (12.12.2026, legges inn av koble.sql)
--  * person: «Hi <Navn> ,» (app-kvitteringer), «<Navn> bestilte», «utlegg til/fra <Navn>» → kontakt i fiken.kontakter
-- Hele definisjonen står under (hentet fra databasen 21.12.2026, så fila er fasit – gjennomgang gk-regnskap-3-16).

-- Kilden til innboksbilag (Tor 12.12.2026): regnskap_innboks_kilde (lagret av appen fra fiken.no
-- innkommende-bilag/dokumenter/paginering via regnskap_innboks_kilde_lagre(p jsonb)),
-- regnskap_innboks_kilde_json(document_id) → regnskap_data.innboks[].kilde_info
-- {hvordan EPOST|WEB|APP|API, opprettet, av, av_epost, fra_epost, fra_navn, emne, epost{konto, dato, fra, fra_navn, emne}}.
-- epost = siste e-post i regnskap_epost_lest/_vedlegg (alle postkassene) med samme filnavn, før bilaget kom til Fiken.

alter table public.regnskap_uten_betaling enable row level security;
drop policy if exists owner_all on public.regnskap_uten_betaling;
create policy owner_all on public.regnskap_uten_betaling for all using (public.is_owner()) with check (public.is_owner());

CREATE OR REPLACE FUNCTION public.regnskap_uten_betaling_merk()
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'fiken', 'innsamling', 'pg_temp'
AS $function$
declare n int;
begin
  delete from regnskap_uten_betaling where true;
  with innb as (
    select 'innboks'::text kilde, i.document_id id, i.opprettet::date mottatt,
           -- Navn, beløp og dato leses som i regnskap_koble_beregn (feiljakt 2026-12-23-regnskap-utenbetaling-belop): et navn som bare er
           -- et tidsstempel er ikke bilagsdatoen, og det Haiku leste vinner over tall plukket fra teksten («800 kr pr person» i et referat)
           coalesce(f.tekst,'') || ' ' || (case when i.navn ~ '^\d{1,2}\.\d{1,2}\.\d{4}-\d{1,2}:\d{2}$' then '' else coalesce(i.navn,'') end) || ' ' || coalesce(i.beskrivelse,'') || ' ' || coalesce(s.tekst,'') || ' ' || coalesce(f.tlf_tekst,'') tekst,
           case when f.belop is not null then array[abs(f.belop)]
                else coalesce(regnskap_ai_belop(s.ai), regnskap_belop_i(coalesce(f.tekst,'') || ' ' || coalesce(s.tekst,'') || ' ' || coalesce(f.tlf_tekst,''))) end belop,
           f.fest_kjop_id, f.fest_bilag_id,
           case when regnskap_dato_i(f.tekst, i.opprettet::date) is null then regnskap_ai_dato(s.ai, i.opprettet::date) end aidato
      from fiken.innboks_ubrukt i
      left join regnskap_innboks_forklaring f on f.document_id = i.document_id
      left join fiken.innboks_skann s on s.document_id = i.document_id
     where i.document_id is not null and not coalesce(fiken.er_svarstoy(i.filnavn, i.opprettet), false)
  ),
  b as (
    select x.*, x.belop[1] bel, coalesce((select r.dato from regnskap_bilag_rettet r where r.nokkel = x.kilde || ':' || x.id), x.aidato, regnskap_dato_i(x.tekst, x.mottatt), x.mottatt) d
      from innb x
     where coalesce(array_length(x.belop, 1), 0) = 1 and x.belop[1] >= 10
       and x.fest_kjop_id is null and x.fest_bilag_id is null
       and not exists (select 1 from regnskap_kobling k where k.kilde = x.kilde and k.kilde_id = x.id)
  ),
  kandidat as (
    select b.* from b
     where b.d < current_date - 7
       and not exists (select 1 from regnskap_banklinjer l where abs(l.belop) = b.bel and not coalesce(l.ignorert,false)
                        and l.dato::date between b.d - 10 and b.d + 60)
       and not exists (select 1 from fiken.posteringer p where abs(p.belop) = b.bel and p.dato between b.d - 30 and b.d + 90)
       and not exists (select 1 from fiken.kjop kj where abs(kj.belop) = b.bel and kj.dato between b.d - 30 and b.d + 90)
  ),
  person as (
    select k.*, coalesce(
      substring(k.tekst from 'Hi ([A-ZÆØÅ][A-Za-zÆØÅæøå-]+(?: [A-ZÆØÅ][A-Za-zÆØÅæøå-]+)*) ?,'),
      substring(k.tekst from '([A-ZÆØÅ][a-zæøå]+(?: [A-ZÆØÅ][a-zæøå]+)?) bestilte'),
      substring(k.tekst from 'utlegg (?:til|fra) ([A-ZÆØÅ][a-zæøå]+(?: [A-ZÆØÅ][a-zæøå]+)?)')) navn
      from kandidat k
  )
  insert into regnskap_uten_betaling (kilde, kilde_id, belop, dato, person, kontakt_id, grunn, type)
  select p.kilde, p.id, p.bel, p.d, p.navn,
         (select c.contact_id from fiken.kontakter c where not c.inaktiv and p.navn is not null
            and (c.navn ilike p.navn or c.navn ilike p.navn || ' %') order by c.leverandor desc limit 1),
         'Ingen betaling på ' || replace(replace(to_char(p.bel, 'FM999G999G990D00'), ',', ' '), '.', ',') || ' kr fra foreningens kontoer',
         -- Ubetalt regning (forfall, ikke betalt) er ikke et utlegg (Claude 12.12.2026)
         -- «Forf.dato», «Fakt.nr.», KID: også forkortet er det en faktura (Tor 18.12.2026: LO Media 47535 ble merket utlegg)
         case when p.tekst ~* '(forfall|forf\.|forfallsdato|fakt\.?\s*nr|fakturanr|faktura\s*nr|\mkid\M|due date)'
                   and p.tekst !~* '\mbetalt (med|[0-9])' then 'regning' else 'utlegg' end
    from person p;
  get diagnostics n = row_count;
  return n;
end $function$;
