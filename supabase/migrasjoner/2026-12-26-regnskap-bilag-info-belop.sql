-- Regnskap: bilagsraden bruker totalen Haiku leste, som koblingen mot banken og «Bilag uten betaling» alt gjør
-- (kontrollrunden 26.12.2026, funn 2026-12-25-gj-regnskap-bilagsrad-belop). Før sto «Finner ikke beløpet» på bilag med
-- flere tall i teksten, selv om totalen var lest. Bare de to linjene med regnskap_ai_belop er nye; resten er som i databasen.
-- Samme tekst som i regnskap-ios/supabase/sql/bilag_info.sql. Prøve: bash supabase/tester/regnskap/kjor.sh
insert into backup.config_arkiv (id, tekst, oppdatert, version, arkivert)
select 'regnskap_bilag_info-20261226', pg_get_functiondef(p.oid), now(), 1, now()
  from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = 'regnskap_bilag_info';

create or replace function public.regnskap_bilag_info()
returns jsonb language sql stable security definer set search_path to 'public', 'fiken', 'innsamling', 'pg_temp' as $$
  with
  innb as (
    select 'innboks:' || i.document_id nokkel, 'innboks'::text kilde, i.document_id id, i.opprettet kom_inn,
           coalesce(f.tekst,'') || ' ' || (case when i.navn ~ '^\d{1,2}\.\d{1,2}\.\d{4}-\d{1,2}:\d{2}$' then '' else coalesce(i.navn,'') end) || ' ' || coalesce(i.beskrivelse,'') || ' ' || coalesce(s.tekst,'') || ' ' || coalesce(f.tlf_tekst,'') tekst,
           case when f.belop is not null then array[abs(f.belop)]
                -- Totalen Haiku leste vinner over tall plukket fra teksten, som i koblingen og «Bilag uten betaling» (kontroll 26.12.2026:
                -- raden sa «Finner ikke beløpet» om bilag med flere tall i teksten, selv om totalen var lest og koblingen brukte den)
                else coalesce(regnskap_ai_belop(s.ai), regnskap_belop_i(coalesce(f.tekst,'') || ' ' || coalesce(s.tekst,'') || ' ' || coalesce(f.tlf_tekst,''))) end belop,
           f.belop is not null belop_sjekket,
           (f.fest_kjop_id is not null or f.fest_bilag_id is not null) fest,
           case when regnskap_dato_i(f.tekst, i.opprettet::date) is null then regnskap_ai_dato(s.ai, i.opprettet::date) end aidato
      from fiken.innboks i
      left join regnskap_innboks_forklaring f on f.document_id = i.document_id
      left join fiken.innboks_skann s on s.document_id = i.document_id
     where i.document_id is not null and i.ubrukt
  ),
  epost as (
    select 'epost:' || v.id, 'epost'::text, v.id, p.dato,
           coalesce(p.emne,'') || ' ' || coalesce(v.filnavn,'') || ' ' || coalesce(v.tekst,''),
           coalesce(regnskap_ai_belop(v.tekst), regnskap_belop_i(coalesce(v.tekst,'') || ' ' || coalesce(p.emne,''))), false, g.fort_postering is not null,
           regnskap_ai_dato(v.tekst, p.dato::date)
      from innsamling.epost p join innsamling.vedlegg v on v.epost_id = p.id
      join regnskap_vedlegg_vurdering g on g.vedlegg_id = v.id and g.hjemme
     where p.konto like 'kasserer' || chr(64) || '%' and p.rolle = 'innboks' and p.dato > now() - interval '120 days'
       and not exists (select 1 from regnskap_sendt s where s.vedlegg_id = v.id and s.svar <> 'sending uvisst')
  ),
  b as (
    select x.*, r.dato rettet_dato, r.type rettet_type,
           x.tekst ~* '\m(faktura|invoice|fakturanr|forfallsdato|forfall)' er_faktura
      from (select * from innb union all select * from epost) x
      left join regnskap_bilag_rettet r on r.nokkel = x.nokkel
  ),
  d as (
    select b.*,
           coalesce(b.rettet_dato, b.aidato, regnskap_dato_i(b.tekst, b.kom_inn::date)) dato,
           coalesce(b.rettet_type, case when b.er_faktura then 'faktura' else 'kjøpt' end) type,
           case when b.er_faktura then regnskap_dato_i(substring(b.tekst from '(?i)forfall[^\n]{0,40}'), b.kom_inn::date + 120) end forfall,
           case when array_length(b.belop, 1) = 1 then b.belop[1] end ett_belop,
           (select k.dato from regnskap_kobling k where k.kilde = b.kilde and k.kilde_id = b.id and k.mal = 'banklinje'
             order by k.laget desc limit 1) betalt,
           (select u.type || '|' || coalesce(u.person,'') from regnskap_uten_betaling u where u.kilde = b.kilde and u.kilde_id = b.id limit 1) ub,
           m.tekst merke, m.art merke_art
      from b left join regnskap_bilag_merke m on m.nokkel = b.nokkel
  )
  select coalesce(jsonb_agg(jsonb_build_object(
    'nokkel', nokkel,
    'dato', dato,
    'type', type,
    'dato_rettet', rettet_dato is not null,
    'forfall', forfall,
    'kom_inn', kom_inn,
    'belop', ett_belop,
    'belop_sjekket', belop_sjekket,
    'betalt', betalt,
    'status', coalesce(merke, case
        when betalt is not null then 'Koblet til banklinje'
        when fest then 'Hører til ført kjøp'
        when split_part(ub, '|', 1) = 'utlegg' then 'Utlegg' || coalesce(nullif(' – ' || split_part(split_part(ub, '|', 2), ' ', 1), ' – '), '')
        when split_part(ub, '|', 1) = 'regning' then 'Ikke betalt ennå'
        when ett_belop is null then 'Finner ikke beløpet'
        when dato is null then 'Finner ikke datoen'
        else 'Venter på banklinje' end),
    'status_art', coalesce(merke_art, case
        when betalt is not null or fest then 'ok'
        when ett_belop is null or dato is null then 'sjekk'
        else 'venter' end)
  )), '[]'::jsonb)
  from d
  where is_owner();
$$;
grant execute on function public.regnskap_bilag_info() to authenticated;
