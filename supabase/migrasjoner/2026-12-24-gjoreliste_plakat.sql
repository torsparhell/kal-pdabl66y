-- Plakaten i Gjøreliste (24.12.2026): fridag eller ferie = ingen varsler fra gjoreliste-push.
-- Samme dager som PlakatDag i gjoreliste-ios/Shared/WidgetShared.swift og PLAKATDAGER på nettsiden.
create or replace function public.gjoreliste_plakat_oppe() returns boolean language sql stable security definer set search_path to '' as $f$
with v as (select coalesce((select tekst::jsonb->'plakat' from public.config where id='gjoreliste-innstillinger'),'{}'::jsonb) p, (now() at time zone 'Europe/Oslo')::date d),
x as (select p, to_char(d,'YYYY-MM-DD') iso, to_char(d,'MM-DD') md from v)
select coalesce(p->>'nede','') <> iso and (
  coalesce((p->>'feriemodus')::boolean,false)
  or exists (select 1 from (values ('julaften','12-24'),('juledag','12-25'),('nyttarsaften','12-31'),('nyttarsdag','01-01'),('mai1','05-01'),('mai17','05-17'),('bursdag',p->>'bursdag')) k(nokkel,dato)
             where k.dato=md and not coalesce(p->'av','[]'::jsonb) ? k.nokkel))
from x $f$;
revoke execute on function public.gjoreliste_plakat_oppe() from public, anon, authenticated;
grant execute on function public.gjoreliste_plakat_oppe() to service_role;
