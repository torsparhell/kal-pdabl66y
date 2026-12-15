-- Ønsker på tvers av Elisabeths apper (Tor 15.12.2026: «hver app skal ikke være siloet»).
-- Ber hun i én apps chat om en endring i en ANNEN av appene sine (Vaner, Løft, 75 Hard – eller «alle appene»),
-- legger live-svaret (vaner-claude / trening-claude) inn én rad per mål-app her og starter byggejobben for den appen.
-- vaner-agent og trening-agent viser radene som vanlige ventende meldinger (onske: true), og svar/behandlet merker dem.
-- Bare Edge-funksjonene (service role) og Tor (owner_all) kommer til. Innholdet er Elisabeths – vis det aldri til Tor.
create table if not exists public.elisabeth_onsker (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  app text not null check (app in ('vaner','loft','hard75')),
  fra_app text not null check (fra_app in ('vaner','loft','hard75')),
  tekst text not null,
  oppgave text,
  status text not null default 'ny' check (status in ('ny','behandlet')),
  opprettet timestamptz not null default now()
);
create index if not exists elisabeth_onsker_ny on public.elisabeth_onsker (app, status, opprettet);
alter table public.elisabeth_onsker enable row level security;
drop policy if exists owner_all on public.elisabeth_onsker;
create policy owner_all on public.elisabeth_onsker for all to authenticated using (public.is_owner()) with check (public.is_owner());
