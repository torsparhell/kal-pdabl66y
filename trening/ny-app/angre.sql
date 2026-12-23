-- Angrer 2026-12-23-elisabeth-nye-apper.sql. IKKE KJØRT. Følg README.md ved siden av, fra punkt 0: ingen app må være bestilt, og de gamle Edge-funksjonene legges ut igjen FØRST.
-- Vil du bare skru av bestillingen: update vaner_oppsett set verdi = jsonb_set(verdi::jsonb, '{paa}', 'false')::text where nokkel = 'nye_apper';
-- Er en ny app alt bestilt, stopper skriptet også her: da ville bestillingen gått tapt.
begin;
set local lock_timeout = '3s';
do $d$
declare d text; p record;
begin
  if exists (select 1 from public.elisabeth_apper) then raise exception 'en ny app er bestilt – angres ikke'; end if;
  d := pg_get_functiondef('public.elisabeth_husk_endre'::regproc);
  execute replace(d, ' || array(select n.nokkel from public.elisabeth_apper n where n.eier = p_user order by n.nr);', ';');
  d := pg_get_functiondef('public.elisabeth_vakt_data'::regproc);
  execute replace(d, $q$(app in ('loft','hard75','symptomer','mat') or app in (select n.nokkel from public.elisabeth_apper n where n.klar is not null))$q$, $q$app in ('loft','hard75','symptomer','mat')$q$);
  d := pg_get_functiondef('public.elisabeth_fast_status'::regproc);
  execute replace(d, $q$ and app not in (select n.nokkel from public.elisabeth_apper n where n.klar is null)$q$, '');
  d := pg_get_functiondef('public.elisabeth_bygg_si_fra'::regproc);
  execute replace(d, $q$ and o.app not in (select n.nokkel from public.elisabeth_apper n where n.klar is null)$q$, '');
  for p in select policyname, tablename, with_check w from pg_policies where schemaname = 'public' and (tablename, policyname) in (('krasjrapporter','krasj_inn'),('app_feil','feil_inn')) loop
    execute format('alter policy %I on public.%I with check (%s)', p.policyname, p.tablename, replace(p.w, $q$(app ~ '^e[0-9]{1,3}$'::text) OR $q$, ''));
  end loop;
end $d$;
alter table public.trening_data drop constraint trening_data_app_check, add constraint trening_data_app_check check (app in ('loft','hard75','symptomer','mat','felles'));
alter table public.trening_meldinger drop constraint trening_meldinger_app_check, add constraint trening_meldinger_app_check check (app in ('loft','hard75','symptomer','mat'));
alter table public.elisabeth_onsker drop constraint elisabeth_onsker_app_check, add constraint elisabeth_onsker_app_check check (app in ('vaner','loft','hard75','symptomer','mat'));
alter table public.elisabeth_onsker drop constraint elisabeth_onsker_fra_app_check, add constraint elisabeth_onsker_fra_app_check check (fra_app in ('vaner','loft','hard75','symptomer','mat'));
alter table public.elisabeth_husk drop constraint elisabeth_husk_app_check, add constraint elisabeth_husk_app_check check (app in ('vaner','loft','hard75','symptomer','mat'));
drop function public.elisabeth_ny_app(uuid, text, text, text, text, uuid[], text), public.elisabeth_app_navn(uuid, text, text, text, text, uuid[], text),
  public.elisabeth_appliste(uuid, boolean), public.elisabeth_nye_apper_varsle(text), public.elisabeth_nye_apper_venter(), public.elisabeth_ny_app_klar(text, text, text),
  public.elisabeth_app_navn_byttet(text, text), public.elisabeth_nye_apper_bryter(), public.elisabeth_rent_navn(text);
drop table public.elisabeth_apper;
delete from public.vaner_oppsett where nokkel = 'nye_apper';
commit;
