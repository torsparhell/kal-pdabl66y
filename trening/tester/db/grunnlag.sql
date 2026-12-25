-- Oppdiktet utgave av det migrasjonene 23.12.2026 bygger på. Funksjonskroppene hentes av kjor.sh fra migrasjonene i repoet.
create role anon; create role authenticated; create role service_role; create role kjoring;
create schema auth; create schema vault;
create table auth.users (id uuid primary key);
create function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('test.uid', true), '')::uuid $$;
create table vault.decrypted_secrets (name text, decrypted_secret text); insert into vault.decrypted_secrets values ('brev_push_cron', 'hemmelig');
create function public.is_owner() returns boolean language sql stable as $$ select false $$;
create table public.vaner_oppsett (nokkel text primary key, verdi text, oppdatert timestamptz default now());
insert into public.vaner_oppsett values ('onske_brukere', '["11111111-1111-4111-8111-111111111111"]');
insert into auth.users values ('11111111-1111-4111-8111-111111111111');
create function public.vaner_kan_onske(p_uid uuid) returns boolean language sql stable security definer set search_path to '' as $$
  select coalesce((select (o.verdi::jsonb) ? p_uid::text from public.vaner_oppsett o where o.nokkel = 'onske_brukere'), false) $$;
create table public.vaner_meldinger (id uuid default gen_random_uuid(), user_id uuid, rolle text, status text, oppgave text, opprettet timestamptz default now(), tekst text, knapp text);
create table public.trening_meldinger (id uuid default gen_random_uuid(), user_id uuid, rolle text, status text, oppgave text, opprettet timestamptz default now(),
  tekst text, knapp text, app text constraint trening_meldinger_app_check check (app in ('loft','hard75','symptomer','mat')));
create table public.trening_data (user_id uuid, app text constraint trening_data_app_check check (app in ('loft','hard75','symptomer','mat','felles')), data jsonb);
create table public.elisabeth_onsker (id uuid primary key default gen_random_uuid(), user_id uuid,
  app text constraint elisabeth_onsker_app_check check (app in ('vaner','loft','hard75','symptomer','mat')),
  fra_app text constraint elisabeth_onsker_fra_app_check check (fra_app in ('vaner','loft','hard75','symptomer','mat')),
  tekst text not null, oppgave text, status text not null default 'ny', opprettet timestamptz not null default now(), meldinger uuid[], lovet text);
alter table public.elisabeth_onsker enable row level security;
create table public.elisabeth_husk (nr bigint generated always as identity primary key, user_id uuid, app text constraint elisabeth_husk_app_check check (app in ('vaner','loft','hard75','symptomer','mat')),
  linje text, dato date default current_date, bygget boolean default false);
create table public.krasjrapporter (app text); create table public.app_feil (app text);
alter table public.krasjrapporter enable row level security; alter table public.app_feil enable row level security;
create policy krasj_inn on public.krasjrapporter for insert to anon, authenticated with check (app = any (array['vaner'::text, 'mat'::text]) and octet_length(app) < 50);
create policy feil_inn on public.app_feil for insert to anon, authenticated with check (app = any (array['vaner'::text, 'mat'::text]) and octet_length(app) < 50);
grant usage on schema public, auth to anon, authenticated, service_role, kjoring;
grant insert on public.krasjrapporter, public.app_feil to anon; grant select on public.elisabeth_onsker to authenticated;
create table public.ki_grense (funksjon text primary key, maks_time int, maks_dogn int, notat text);
create table public.push_logg (tekst text, tittel text);
create function public.planlagt_push(p_tekst text, p_tittel text default 'x', p_kilde text default 'x', p_detaljer jsonb default null, p_task_id text default null) returns bigint language sql as $$
  insert into public.push_logg values (p_tekst, p_tittel) returning 1::bigint $$;
-- Avskrift av funksjonen i databasen 23.12.2026.
CREATE OR REPLACE FUNCTION public.elisabeth_fast_status()
 RETURNS jsonb
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
  -- Bare tall og tidspunkt, aldri tekst (Elisabeths data er hellige). Brukes av morgensjekken «Nye feilmeldinger i appene» (Tor 15.12.2026).
  select jsonb_build_object(
    'vaner', (select count(*) from vaner_meldinger where rolle='bruker' and status='ny' and oppgave is not null and opprettet < now() - interval '90 minutes'),
    'trening', (select count(*) from trening_meldinger where rolle='bruker' and status='ny' and oppgave is not null and opprettet < now() - interval '90 minutes'),
    'onsker', (select count(*) from elisabeth_onsker where status='ny' and opprettet < now() - interval '90 minutes'),
    'eldste', (select min(t) from (select min(opprettet) t from vaner_meldinger where rolle='bruker' and status='ny' and oppgave is not null union all select min(opprettet) from trening_meldinger where rolle='bruker' and status='ny' and oppgave is not null union all select min(opprettet) from elisabeth_onsker where status='ny') x));
$function$
;
