-- Angrer 2026-12-23-elisabeth-ikonvalg.sql. IKKE KJØRT. Følg README.md: de gamle Edge-funksjonene legges ut igjen FØRST, og før angre.sql.
begin;
set local lock_timeout = '3s';
do $d$
declare d text;
begin
  if exists (select 1 from public.elisabeth_ikoner where app is not null) then raise exception 'et valgt ikon hører til en app som er bestilt – angres ikke'; end if;
  d := pg_get_functiondef('public.elisabeth_nye_apper_bryter'::regproc);
  execute replace(d, $q$, 'ikon_fra', case when jsonb_typeof(j->'ikon_fra') = 'object' then j->'ikon_fra' else '{}'::jsonb end);$q$, ');');
end $d$;
drop function public.elisabeth_ny_app_ikon(uuid, text, text, text, text, uuid[], text, int), public.elisabeth_velg_ikon(uuid, text, text, int);
drop table public.elisabeth_ikoner;
update public.vaner_oppsett set verdi = (verdi::jsonb - 'ikon_fra')::text where nokkel = 'nye_apper';
delete from public.ki_grense where funksjon = 'elisabeth-ikon';
commit;
