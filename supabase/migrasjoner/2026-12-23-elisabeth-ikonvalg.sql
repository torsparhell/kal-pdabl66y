-- IKKE KJØRT. Krever 2026-12-23-elisabeth-nye-apper.sql. Utlegging og angring: trening/ny-app/README.md.
-- Elisabeth velger app-ikonet til en ny app blant tre tegnede forslag i chatten (Tor 23.12.2026).
--  * Tegningene ligger bare her. Bare hun kan lese dem, og bare Edge-funksjonene kan skrive. Ikonet hun valgte, havner i koden til appen.
--  * Bryteren er den samme som før (nye_apper.paa). «ikon_fra» = første versjon av hver app som kan vise forslagene. Uten den tilbys ikke nye apper der.
--  * Ingen tabell appene bruker i dag, blir låst eller endret.
set local lock_timeout = '3s';

create table if not exists public.elisabeth_ikoner (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  fra_app text not null check (fra_app ~ '^(vaner|loft|hard75|symptomer|mat|e[0-9]{1,3})$'),
  melding uuid not null,                     -- svaret i chatten forslagene vises under
  nr int not null check (nr > 0),            -- tallet hun ser og kan skrive
  for_app text not null,                     -- hva slags app det er tegnet til (til Claude i chatten)
  navn text not null check (char_length(navn) between 1 and 24),
  bakgrunn text not null check (bakgrunn ~ '^#[0-9A-F]{6}$'),
  lag jsonb not null check (jsonb_typeof(lag) = 'array' and octet_length(lag::text) < 100000),
  mono text not null check (mono ~ '^[MLZ0-9.,-]+$' and length(mono) <= 16000),
  tema text,
  svg text not null check (length(svg) <= 5000),  -- det Claude leverte, til bruk når ett forslag skal justeres. Vises og brukes aldri direkte
  app text unique,                           -- appen den ble valgt til (e1 …)
  lukket timestamptz,                        -- kan ikke velges lenger
  opprettet timestamptz not null default now()
);
create unique index if not exists elisabeth_ikoner_apne on public.elisabeth_ikoner (user_id, fra_app, nr) where app is null and lukket is null;
create index if not exists elisabeth_ikoner_melding on public.elisabeth_ikoner (melding);
alter table public.elisabeth_ikoner enable row level security;
drop policy if exists ikoner_les_egen on public.elisabeth_ikoner;
create policy ikoner_les_egen on public.elisabeth_ikoner for select to authenticated using (user_id = (select auth.uid()));
revoke all on public.elisabeth_ikoner from anon, authenticated;
grant select on public.elisabeth_ikoner to authenticated;
grant select, insert, update, delete on public.elisabeth_ikoner to service_role;

-- Setter ikonet på en app hun har bestilt, til appen er levert. Nummeret er det hun ser i chatten hun skriver i.
create or replace function public.elisabeth_velg_ikon(p_user uuid, p_app text, p_fra text, p_nr int) returns text language plpgsql security definer set search_path to '' as $$
declare i uuid;
begin
  if not exists (select 1 from public.elisabeth_apper a where a.nokkel = p_app and a.eier = p_user and a.levert is null) then raise exception 'ukjent app, eller den er alt levert'; end if;
  select x.id into i from public.elisabeth_ikoner x where x.user_id = p_user and x.fra_app = p_fra and x.nr = p_nr and x.app is null and x.lukket is null for update;
  if not found then raise exception 'ukjent ikon'; end if;
  update public.elisabeth_ikoner x set app = null, lukket = now() where x.app = p_app;
  update public.elisabeth_ikoner x set app = p_app where x.id = i;
  return p_app;
end $$;
-- Bestillingen med ikonet, i én kjøring: finnes ikke ikonet, blir ingenting bestilt. Uten p_ikon (tegningen sviktet) tegner byggejobben det.
create or replace function public.elisabeth_ny_app_ikon(p_user uuid, p_fra text, p_navn text, p_tekst text, p_oppgave text, p_meldinger uuid[], p_lovet text, p_ikon int)
 returns text language plpgsql security definer set search_path to '' as $$
declare app_ text;
begin
  app_ := public.elisabeth_ny_app(p_user, p_fra, p_navn, p_tekst, p_oppgave, p_meldinger, p_lovet);
  -- Kom den samme bestillingen to ganger, er ikonet alt satt
  if p_ikon is not null and not exists (select 1 from public.elisabeth_ikoner x where x.app = app_ and x.user_id = p_user and x.fra_app = p_fra and x.nr = p_ikon) then
    perform public.elisabeth_velg_ikon(p_user, app_, p_fra, p_ikon);
  end if;
  return app_;
end $$;
revoke all on function public.elisabeth_velg_ikon(uuid, text, text, int), public.elisabeth_ny_app_ikon(uuid, text, text, text, text, uuid[], text, int) from public, anon, authenticated;
grant execute on function public.elisabeth_velg_ikon(uuid, text, text, int), public.elisabeth_ny_app_ikon(uuid, text, text, text, text, uuid[], text, int) to service_role;

-- Bryteren svarer også med ikon_fra
do $d$
declare d text; e text;
begin
  d := pg_get_functiondef('public.elisabeth_nye_apper_bryter'::regproc);
  e := replace(d, $q$then j->'lenke_fra' else '{}'::jsonb end);$q$, $q$then j->'lenke_fra' else '{}'::jsonb end, 'ikon_fra', case when jsonb_typeof(j->'ikon_fra') = 'object' then j->'ikon_fra' else '{}'::jsonb end);$q$);
  if e = d then raise exception 'bryteren: fant ikke lenke_fra'; end if; execute e;
end $d$;
update public.vaner_oppsett set verdi = (verdi::jsonb || '{"ikon_fra":{}}')::text where nokkel = 'nye_apper' and not (verdi::jsonb ? 'ikon_fra');
-- Tegningen er ett eller to Claude-kall per runde. Egen kvote, så den aldri spiser av chatten.
insert into public.ki_grense (funksjon, maks_time, maks_dogn, notat) values ('elisabeth-ikon', 20, 60, 'Tegner ikonforslag til nye apper i Elisabeths chat') on conflict (funksjon) do nothing;
