-- Handle: pakker, «Claude foreslår» og middager (Tor 31.12.2026). Migreringen heter handle_pakker_middag.
-- Angre: drop table public.handle_pakke, public.handle_forslag, public.handle_middag, public.handle_middag_valg;
create table if not exists public.handle_pakke (
  id text primary key default gen_random_uuid()::text,
  navn text not null default '',
  varer jsonb not null default '[]'::jsonb,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
-- Svaret på et forslag: «Senere» (utsatt_til) eller ✕ (aldri). id = varenavnet med små bokstaver.
create table if not exists public.handle_forslag (
  id text primary key,
  aldri boolean not null default false,
  utsatt_til timestamptz,
  updated_at timestamptz not null default now()
);
-- Mellomlager for handle-middag: forslagene for én dag
create table if not exists public.handle_middag (
  dato date primary key,
  forslag jsonb not null,
  created_at timestamptz not null default now()
);
-- «Lik» / «Ikke for oss». id = rettens navn med små bokstaver.
create table if not exists public.handle_middag_valg (
  id text primary key,
  navn text not null,
  liker boolean not null,
  updated_at timestamptz not null default now()
);
alter table public.handle_pakke enable row level security;
alter table public.handle_forslag enable row level security;
alter table public.handle_middag enable row level security;
alter table public.handle_middag_valg enable row level security;
create policy owner_all on public.handle_pakke for all to authenticated using (public.is_owner()) with check (public.is_owner());
create policy owner_all on public.handle_forslag for all to authenticated using (public.is_owner()) with check (public.is_owner());
create policy owner_all on public.handle_middag for all to authenticated using (public.is_owner()) with check (public.is_owner());
create policy owner_all on public.handle_middag_valg for all to authenticated using (public.is_owner()) with check (public.is_owner());
grant select, insert, update, delete on public.handle_pakke, public.handle_forslag, public.handle_middag, public.handle_middag_valg to authenticated;
-- Endringslogg-triggerne legges på av databasen selv (backup_etter_ddl).
