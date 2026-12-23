-- Angrer 2026-12-23-elisabeth-nye-apper.sql og 2026-12-23-elisabeth-byggsperre.sql. IKKE KJØRT.
-- Bare hvis noe går galt. Edge-funksjonene tåler at dette er borte (de bygger da som før), så rekkefølgen er fri.
-- Er en ny app alt bestilt, stopper skriptet: da ville bestillingen gått tapt. Skru i så fall bare av sperren:
--   update vaner_oppsett set verdi = '{"maks":1000,"morgen":5}' where nokkel = 'bygg:grense';
begin;
do $d$
declare d text; p record;
begin
  if exists (select 1 from public.elisabeth_apper) then raise exception 'en ny app er bestilt – angres ikke'; end if;
  d := pg_get_functiondef('public.elisabeth_husk_endre'::regproc);
  execute replace(d, ' || array(select n.nokkel from public.elisabeth_apper n order by n.nr);', ';');
  d := pg_get_functiondef('public.elisabeth_vakt_data'::regproc);
  execute replace(d, $q$(app in ('loft','hard75','symptomer','mat') or app in (select n.nokkel from public.elisabeth_apper n where n.klar is not null))$q$, $q$app in ('loft','hard75','symptomer','mat')$q$);
  d := pg_get_functiondef('public.elisabeth_fast_status'::regproc);
  execute replace(d, $q$ and app not in (select n.nokkel from public.elisabeth_apper n where n.klar is null)$q$, '');
  for p in select policyname, tablename, with_check w from pg_policies where schemaname = 'public' and (tablename, policyname) in (('krasjrapporter','krasj_inn'),('app_feil','feil_inn')) loop
    execute format('alter policy %I on public.%I with check (%s)', p.policyname, p.tablename, replace(p.w, $q$(app ~ '^e[0-9]{1,3}$'::text) OR $q$, ''));
  end loop;
end $d$;
alter table public.trening_data drop constraint trening_data_app_check, add constraint trening_data_app_check check (app in ('loft','hard75','symptomer','mat','felles'));
alter table public.trening_meldinger drop constraint trening_meldinger_app_check, add constraint trening_meldinger_app_check check (app in ('loft','hard75','symptomer','mat'));
alter table public.elisabeth_onsker drop constraint elisabeth_onsker_app_check, add constraint elisabeth_onsker_app_check check (app in ('vaner','loft','hard75','symptomer','mat'));
alter table public.elisabeth_onsker drop constraint elisabeth_onsker_fra_app_check, add constraint elisabeth_onsker_fra_app_check check (fra_app in ('vaner','loft','hard75','symptomer','mat'));
alter table public.elisabeth_husk drop constraint elisabeth_husk_app_check, add constraint elisabeth_husk_app_check check (app in ('vaner','loft','hard75','symptomer','mat'));
alter table public.elisabeth_onsker drop column app_navn;
drop function public.elisabeth_ny_app(uuid, text, text, text, text, uuid[], text), public.elisabeth_appliste(), public.elisabeth_nye_apper_varsle(text),
  public.elisabeth_nye_apper_venter(), public.elisabeth_ny_app_klar(text, text), public.elisabeth_bygg_start(text, text), public.elisabeth_bygg_fullt();
drop table public.elisabeth_apper, public.elisabeth_bygg;
delete from public.vaner_oppsett where nokkel = 'bygg:grense';
commit;
