-- Feiljakt 13.12.2026
-- 1) «Fakturer …»-oppgaver Tor har satt tilbake etter avkrysning fra Regnskap ble krysset av igjen hver time.
--    Rettet i 2026-12-12-gjoremal_fakturert.sql (gjort_av is null) og lagt ut her.
-- 2) Funksjoner som bare cron/triggere skal kjøre, var åpne for anon/authenticated (security definer uten eiersjekk).
create or replace function public.gjoreliste_fakturert_kryss()
 returns integer
 language plpgsql
 security definer
 set search_path to 'public', 'fiken'
as $function$
declare n integer;
begin
  with opp as (
    select id, created_at, kurs_nokkel(t) k from tasks
    where t ~* '^fakturer' and coalesce(done, false) = false and coalesce(dropped, false) = false
      and gjort_av is null
  ), fak as (
    select kurs_nokkel(tekst) k, min(fakturanr) forste, string_agg(fakturanr::text, ', ' order by fakturanr) nr,
           min(utstedt) utstedt
    from fiken.fakturaer
    where coalesce((data->'sale'->>'deleted')::boolean, false) = false
      and jsonb_array_length(coalesce(data->'associatedCreditNotes', '[]'::jsonb)) = 0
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
end $function$;

revoke execute on function public.gjoreliste_fakturert_kryss() from public, anon, authenticated;
revoke execute on function public.regnskap_koble_merk() from public, anon, authenticated;
revoke execute on function public.regnskap_koble_ved_behov() from public, anon, authenticated;
revoke execute on function public.regnskap_ki_sjekk_start(text) from public, anon, authenticated;
revoke execute on function public.regnskap_ki_sjekk_ferdig(bigint, text, int) from public, anon, authenticated;
