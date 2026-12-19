-- Banklinjer: logg over hentingene, så vi kan se etter en uke hva som virket (Tor 19.12.2026).
-- Både bakgrunnsoppdateringen i Regnskap-appen (A) og døgnjobben på PC-en «visning» (B)
-- skriver én rad per forsøk. Evalueres 26.12.2026.
create table if not exists public.regnskap_hent_logg (
  id bigint generated always as identity primary key,
  kilde text not null check (kilde in ('app-bakgrunn', 'app-forgrunn', 'visning-pc')),
  startet timestamptz not null default now(),
  ferdig timestamptz,
  innlogget boolean,
  nye_linjer integer,
  totalt_linjer integer,
  feil text,
  detaljer jsonb
);

comment on table public.regnskap_hent_logg is
  'Ett forsøk på å hente banklinjer fra Fiken. kilde: app-bakgrunn (iOS-bakgrunnsoppdatering), app-forgrunn (Tor åpnet appen), visning-pc (døgnjobben på Windows-PC-en). Tor 19.12.2026.';

create index if not exists regnskap_hent_logg_startet_indeks
  on public.regnskap_hent_logg (startet desc);

alter table public.regnskap_hent_logg enable row level security;

drop policy if exists owner_all on public.regnskap_hent_logg;
create policy owner_all on public.regnskap_hent_logg
  for all using (is_owner()) with check (is_owner());

-- Ukesoversikten: én linje per kilde per døgn.
create or replace view public.regnskap_hent_status as
select
  date_trunc('day', startet)::date as dag,
  kilde,
  count(*)                                        as forsok,
  count(*) filter (where feil is null)            as uten_feil,
  count(*) filter (where innlogget is false)      as ikke_innlogget,
  sum(coalesce(nye_linjer, 0))                    as nye_linjer,
  min(startet::time)                              as forste,
  max(startet::time)                              as siste
from public.regnskap_hent_logg
group by 1, 2
order by 1 desc, 2;
