-- «(digitalt)» bak titlene settes av innsamler og ikke av appene (Tor 30.12.2026 kl. 13.08). Loggen er også hukommelsen: et møte
-- som står her, merkes aldri igjen. Kalenderne og av-knappen står i config «digitalt-merking» (bare i databasen).
create table if not exists innsamling.digitalt (
  kalender_id text not null, nokkel text not null, tittel_for text, tittel_etter text,
  utfall text not null check (utfall in ('fantes', 'merket', 'feil', 'prov')), feil text, tid timestamptz not null default now(),
  primary key (kalender_id, nokkel));
alter table innsamling.digitalt enable row level security;
revoke all on innsamling.digitalt from public, anon, authenticated;
