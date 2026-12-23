-- Angrer 2026-12-23-elisabeth-byggsperre.sql. IKKE KJØRT. Legg de gamle Edge-funksjonene ut igjen FØRST (trening/BYGGSPERRE.md).
-- Vil du bare skru av bremsen, holder dette: update vaner_oppsett set verdi = '{"maks":100000,"morgen":5}' where nokkel = 'bygg:grense';
set local lock_timeout = '3s';
do $d$
declare d text := pg_get_functiondef('public.elisabeth_fast_status'::regproc); e text;
begin
  e := replace(d, 'greatest(opprettet, public.elisabeth_bygg_sluppet())', 'opprettet');
  e := replace(e, $q$(select nullif(min(t), 'infinity') from$q$, '(select min(t) from');
  if e ~ 'elisabeth_bygg' then raise exception 'fast_status er endret siden: rett den først'; end if;
  execute e;
end $d$;
drop function public.elisabeth_bygg_si_fra(text), public.elisabeth_bygg_sagt(), public.elisabeth_bygg_sluppet(), public.elisabeth_bygg_start(text, text),
  public.elisabeth_bygg_status(), public.elisabeth_bygg_dogn(timestamptz);
delete from public.vaner_oppsett where nokkel in ('bygg:grense', 'bygg:sagt');
drop table public.elisabeth_bygg;
