-- Vaner: tabeller og tilgang i Supabase-prosjektet «gjoreliste». Allerede kjørt 30.11.2026 (migreringene
-- vaner_konto_og_tilbakemeldinger og vaner_marker_lest). Ligger her som dokumentasjon.
--
-- NB: Unntak fra regelen om owner_all: vaner_data er låst per bruker (auth.uid()), ikke til Tor.
-- Elisabeths vaner skal bare være synlige for henne selv i appene.

create table if not exists public.vaner_data (
  user_id uuid primary key default auth.uid() references auth.users(id) on delete cascade,
  data jsonb not null,
  oppdatert timestamptz not null default now()
);
alter table public.vaner_data enable row level security;
create policy vaner_data_egen on public.vaner_data for all to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));

create table if not exists public.vaner_tilbakemeldinger (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  tekst text not null check (length(tekst) between 1 and 5000),
  bilde text check (bilde is null or length(bilde) < 1500000),   -- skjermbilde, base64-JPEG
  skjerm text, versjon text,
  status text not null default 'ny' check (status in ('ny','under_arbeid','ferdig','spurt','avvist')),
  svar text, svar_lest boolean not null default false,
  opprettet timestamptz not null default now(), besvart timestamptz
);
alter table public.vaner_tilbakemeldinger enable row level security;
create policy vaner_tb_les_egen on public.vaner_tilbakemeldinger for select to authenticated using (user_id = (select auth.uid()));
create policy vaner_tb_ny_egen on public.vaner_tilbakemeldinger for insert to authenticated
  with check (user_id = (select auth.uid()) and status = 'ny' and svar is null and svar_lest = false);
create policy vaner_tb_lest_egen on public.vaner_tilbakemeldinger for update to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create policy owner_all on public.vaner_tilbakemeldinger for all to authenticated using (public.is_owner()) with check (public.is_owner());
revoke update on public.vaner_tilbakemeldinger from authenticated, anon;
grant update (svar_lest) on public.vaner_tilbakemeldinger to authenticated;

-- Gjenopprettingskoder (bare SHA-256). Bare Edge-funksjonen vaner-konto (service role) bruker tabellen.
create table if not exists public.vaner_gjenoppretting (
  user_id uuid primary key references auth.users(id) on delete cascade,
  epost text not null unique, kode_hash text not null,
  feil_forsok int not null default 0, sperret_til timestamptz,
  oppdatert timestamptz not null default now()
);
alter table public.vaner_gjenoppretting enable row level security;
revoke all on public.vaner_gjenoppretting from authenticated, anon;

create or replace function public.vaner_marker_lest(p_id uuid) returns void
language sql security invoker set search_path = '' as $$
  update public.vaner_tilbakemeldinger set svar_lest = true where id = p_id and user_id = (select auth.uid());
$$;
grant execute on function public.vaner_marker_lest(uuid) to authenticated;

-- 30.11.2026 (migreringene vaner_claude_chat og vaner_meldinger_har_bilde): gjenopprettingskoder og ønsker er erstattet
-- av chatten med Claude. vaner_tilbakemeldinger, vaner_gjenoppretting og vaner_marker_lest(uuid) er slettet.
create table public.vaner_meldinger (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  rolle text not null check (rolle in ('bruker','claude')),
  tekst text not null check (length(tekst) between 1 and 10000),
  bilde text check (bilde is null or length(bilde) < 1500000),
  har_bilde boolean generated always as (bilde is not null) stored,
  skjerm text, versjon text,
  status text not null default 'ny' check (status in ('ny','behandlet')),
  lest boolean not null default false,
  opprettet timestamptz not null default now()
);
-- 03.12.2026: kolonnene knapp («oppdater» = knappen «Hent oppdateringen») og oppgave (byggejobbens beskrivelse).
alter table public.vaner_meldinger add column if not exists knapp text, add column if not exists oppgave text;
-- RLS (kontrollert i databasen 12.12.2026): les egne, oppdater egne (appen setter bare lest), sett inn egne (policy under).
alter table public.vaner_meldinger enable row level security;
create policy vaner_meld_les_egen on public.vaner_meldinger for select to authenticated using (user_id = (select auth.uid()));
create or replace function public.vaner_marker_lest() returns void language sql set search_path to ''
as $$ update public.vaner_meldinger set lest = true where user_id = (select auth.uid()) and rolle = 'claude' and not lest; $$;
create policy vaner_meld_lest_egen on public.vaner_meldinger for update to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create table public.vaner_kontoer (user_id uuid primary key references auth.users(id) on delete cascade, epost text not null unique, opprettet timestamptz not null default now());
-- RLS på uten policyer: bare Edge-funksjonene (service role) kommer til.
alter table public.vaner_kontoer enable row level security;
-- vaner_oppsett (agent_nokkel, invitasjonskode_sha256, kode_feil, siste_versjon …): RLS på, bare policyen owner_all
-- (is_owner(), Tor). Elisabeths konto har ingen tilgang; Edge-funksjonene bruker service role.
alter table public.vaner_oppsett enable row level security;

-- 30.11.2026 (Tor): bare Elisabeths konto kan sende meldinger/ønsker. Lista ligger i vaner_oppsett.onske_brukere.
create or replace function public.vaner_kan_onske(p_uid uuid)
 returns boolean language sql stable security definer set search_path to ''
as $$ select coalesce((select (o.verdi::jsonb) ? p_uid::text from public.vaner_oppsett o where o.nokkel = 'onske_brukere'), false) $$;
drop policy if exists vaner_meld_ny_egen on public.vaner_meldinger;
create policy vaner_meld_ny_egen on public.vaner_meldinger for insert to authenticated
  with check (user_id = (select auth.uid()) and rolle = 'bruker' and status = 'ny' and lest = false
              and public.vaner_kan_onske((select auth.uid())));
