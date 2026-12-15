-- Løft for Tor (iPhone, loft-ios), 15.12.2026.
-- Tors egne data: loft_tor_* (bare Tor, is_owner()).
-- Deling mellom personer (kudos som i Strava/Fitness): trening_deling, trening_delte_okter, trening_kudos.
-- Ingen data deles før den som eier dem selv har skrevet en godkjenning (trening_deling.status = 'godtatt',
-- skrevet av deler = auth.uid()). Elisabeths Løft skriver ingenting her før hun selv slår på deling.

create table if not exists public.loft_tor_okter (
  id uuid primary key default gen_random_uuid(),
  start timestamptz not null default now(),
  slutt timestamptz,
  navn text not null default 'Økt',
  data jsonb not null default '{}'::jsonb,        -- øvelser, sett, hvile, dagsform, humørlogg, coach-endringer
  oppsummering text,
  delt boolean not null default false,
  oppdatert timestamptz not null default now()
);
create index if not exists loft_tor_okter_start on public.loft_tor_okter (start desc);

create table if not exists public.loft_tor_utstyr (
  id uuid primary key default gen_random_uuid(),
  senter text not null default 'Mitt senter',
  navn text not null,
  merke text,
  type text,
  ovelser jsonb not null default '[]'::jsonb,
  bilde_sti text,                                   -- Storage-bøtta trening, loft-tor/utstyr/…
  opprettet timestamptz not null default now()
);

create table if not exists public.loft_tor_profil (
  id text primary key default 'tor',
  data jsonb not null default '{}'::jsonb,          -- mål, liker, liker ikke, det coachen har lært, rolige tider
  oppdatert timestamptz not null default now()
);

alter table public.loft_tor_okter enable row level security;
alter table public.loft_tor_utstyr enable row level security;
alter table public.loft_tor_profil enable row level security;
drop policy if exists owner_all on public.loft_tor_okter;
drop policy if exists owner_all on public.loft_tor_utstyr;
drop policy if exists owner_all on public.loft_tor_profil;
create policy owner_all on public.loft_tor_okter for all using (is_owner()) with check (is_owner());
create policy owner_all on public.loft_tor_utstyr for all using (is_owner()) with check (is_owner());
create policy owner_all on public.loft_tor_profil for all using (is_owner()) with check (is_owner());

-- Deling. deler = den som eier dataene og deler dem; ser = den som får se.
create table if not exists public.trening_deling (
  id uuid primary key default gen_random_uuid(),
  deler uuid not null default auth.uid(),
  ser uuid not null,
  status text not null default 'godtatt' check (status in ('godtatt', 'stoppet')),
  opprettet timestamptz not null default now(),
  unique (deler, ser)
);
alter table public.trening_deling enable row level security;
drop policy if exists deling_les on public.trening_deling;
drop policy if exists deling_skriv on public.trening_deling;
create policy deling_les on public.trening_deling for select using (deler = auth.uid() or ser = auth.uid());
-- Bare den som deler sine egne data kan opprette, endre eller stoppe en deling.
create policy deling_skriv on public.trening_deling for all using (deler = auth.uid()) with check (deler = auth.uid());

-- Et kort sammendrag av en økt som eieren selv har valgt å dele (ikke rådata).
create table if not exists public.trening_delte_okter (
  id uuid primary key default gen_random_uuid(),
  eier uuid not null default auth.uid(),
  app text not null,                                -- 'loft-tor', senere 'loft'
  kilde_id text,
  tid timestamptz not null default now(),
  sammendrag jsonb not null default '{}'::jsonb,    -- navn, minutter, kg, sett, rekorder
  unique (eier, app, kilde_id)
);
alter table public.trening_delte_okter enable row level security;
drop policy if exists delt_les on public.trening_delte_okter;
drop policy if exists delt_skriv on public.trening_delte_okter;
create policy delt_les on public.trening_delte_okter for select using (
  eier = auth.uid() or exists (select 1 from public.trening_deling d
    where d.deler = trening_delte_okter.eier and d.ser = auth.uid() and d.status = 'godtatt'));
create policy delt_skriv on public.trening_delte_okter for all using (eier = auth.uid()) with check (eier = auth.uid());

create table if not exists public.trening_kudos (
  okt uuid not null references public.trening_delte_okter(id) on delete cascade,
  fra uuid not null default auth.uid(),
  tid timestamptz not null default now(),
  primary key (okt, fra)
);
alter table public.trening_kudos enable row level security;
drop policy if exists kudos_les on public.trening_kudos;
drop policy if exists kudos_gi on public.trening_kudos;
drop policy if exists kudos_angre on public.trening_kudos;
-- Synlig for den som gav og for eieren av økta.
create policy kudos_les on public.trening_kudos for select using (
  fra = auth.uid() or exists (select 1 from public.trening_delte_okter o where o.id = okt and o.eier = auth.uid()));
-- Kudos kan bare gis på økter du faktisk får se.
create policy kudos_gi on public.trening_kudos for insert with check (
  fra = auth.uid() and exists (select 1 from public.trening_delte_okter o where o.id = okt));
create policy kudos_angre on public.trening_kudos for delete using (fra = auth.uid());

-- Tors Løft-tabeller logges i endringslogg som de andre appene.
do $$ begin
  if exists (select 1 from pg_proc where proname = 'logg_endring') then
    drop trigger if exists loft_tor_okter_logg on public.loft_tor_okter;
    create trigger loft_tor_okter_logg after insert or update or delete on public.loft_tor_okter for each row execute function logg_endring();
    drop trigger if exists loft_tor_utstyr_logg on public.loft_tor_utstyr;
    create trigger loft_tor_utstyr_logg after insert or update or delete on public.loft_tor_utstyr for each row execute function logg_endring();
  end if;
end $$;
