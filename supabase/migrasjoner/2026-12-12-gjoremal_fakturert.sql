-- Gjøreliste: «Fakturer …»-oppgaver krysses av av seg selv når Regnskap har sendt fakturaen (Tor 12.12.2026)
-- «DERSOM et gjøremål matcher noe i Regnskap 1-1 så skal den da huke av seg selv neste gang jeg åpner gjøremål.»
--
-- Kjører når Fiken-kopien (fiken.fakturaer) oppdateres, dvs. hver time (fiken-hent kl. xx:23).
-- Avkryssingen får done_at = nå, så appene viser den som «Siden sist +N fra Regnskap» og teller opp poengtoppen.
--
-- 1-1-regelen: en åpen oppgave med tittel «Fakturer …kurs…» og en gruppe fakturaer (samme tekst, til NLF og
-- andre foreninger) matcher når kurstype (listekurs, beredskapskurs …), måned og eventuelle dager er like.
-- Bare når oppgaven passer nøyaktig én fakturagruppe OG gruppa passer nøyaktig én åpen oppgave. Ellers: ingenting.

alter table public.tasks add column if not exists gjort_av text;
comment on column public.tasks.gjort_av is 'Hvem som krysset av når det ikke var Tor i appen, f.eks. regnskap (vises som kilde i «Siden sist»)';

create or replace function public.kurs_nokkel(p text)
returns jsonb language sql immutable as $$
  with t as (select lower(coalesce(p, '')) s),
  m as (
    select (regexp_match(s, '(januar|februar|mars|april|mai|juni|juli|august|september|oktober|november|desember)'))[1] mnd,
           (regexp_match(s, '([a-zæøå]*kurs)(et|en|ene)?\M'))[1] art,
           s
    from t
  )
  select jsonb_build_object(
    'art', art,
    'mnd', mnd,
    'dager', coalesce((select jsonb_agg(d::int order by d::int)
                       from (select distinct (x)[1] d
                             from regexp_matches(split_part(s, mnd, 1), '(\d{1,2})\.', 'g') x) q), '[]'::jsonb))
  from m
$$;

create or replace function public.gjoreliste_fakturert_kryss()
returns integer language plpgsql security definer set search_path = public, fiken as $$
declare n integer;
begin
  with opp as (
    select id, created_at, kurs_nokkel(t) k from tasks
    where t ~* '^fakturer' and coalesce(done, false) = false and coalesce(dropped, false) = false
      and gjort_av is null   -- satt tilbake etter avkrysning fra Regnskap: ikke kryss av igjen (feiljakt 13.12.2026)
  ), fak as (
    select kurs_nokkel(tekst) k, min(fakturanr) forste, string_agg(fakturanr::text, ', ' order by fakturanr) nr,
           min(utstedt) utstedt
    from fiken.fakturaer
    where coalesce((data->'sale'->>'deleted')::boolean, false) = false
      and jsonb_array_length(coalesce(data->'associatedCreditNotes', '[]'::jsonb)) = 0   -- kreditert teller ikke
      and utstedt >= current_date - 120
    group by 1
  ), par as (
    select o.id, f.k fk, f.nr from opp o join fak f
      on (o.k->>'art') is not null and o.k->>'art' = f.k->>'art'
     and (o.k->>'mnd') is not null and o.k->>'mnd' = f.k->>'mnd'
     and (jsonb_array_length(o.k->'dager') = 0 or o.k->'dager' = f.k->'dager')
     and f.utstedt >= o.created_at::date
  ), en_til_en as (
    select p.* from par p
    where (select count(*) from par x where x.id = p.id) = 1
      and (select count(*) from par x where x.fk = p.fk) = 1
  )
  update tasks t set done = true, done_at = now(), gjort_av = 'regnskap',
         note = concat_ws(' ', nullif(t.note, ''), 'Fakturert i Regnskap (faktura ' || e.nr || ').')
  from en_til_en e where t.id = e.id;
  get diagnostics n = row_count;
  return n;
end $$;

create or replace function fiken.fakturaer_kryss_gjoremal()
returns trigger language plpgsql security definer set search_path = public, fiken as $$
begin
  perform public.gjoreliste_fakturert_kryss();
  return null;
end $$;

drop trigger if exists kryss_gjoremal on fiken.fakturaer;
create trigger kryss_gjoremal after insert or update on fiken.fakturaer
  for each statement execute function fiken.fakturaer_kryss_gjoremal();
