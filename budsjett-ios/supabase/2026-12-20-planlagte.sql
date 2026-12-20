-- FORSLAG 20.12.2026 (gren forslag/budsjett-planlagte): planlagte og gjentakende transaksjoner.
-- Kjøres først når Tor sier ja og grenen slås sammen. Privat skjema som resten av Budsjett (ikke PostgREST).
create table if not exists budsjett.planlagte (
  id uuid primary key default gen_random_uuid(),
  konto_id uuid not null references budsjett.kontoer(id) on delete cascade,
  belop numeric(14,2) not null,
  motpart text,
  kategori_id uuid references budsjett.kategorier(id) on delete set null,
  notat text,
  neste date not null,
  gjentakelse text not null default 'manedlig' check (gjentakelse in ('aldri','ukentlig','annenhver','manedlig','kvartal','arlig')),
  opprettet timestamptz not null default now()
);
