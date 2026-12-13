-- Feiljakt 13.12.2026 (gk-regn-17): hvilke innboksbilag som er festet på hvilket kjøp eller bilag, husket på serveren.
-- Før lå merket bare på telefonen, så et tidsavbrudd eller den andre enheten kunne feste det samme bilaget to ganger.
create table if not exists public.regnskap_festet (
  document_id bigint not null,
  mal text not null,            -- 'kjop:<id>' eller 'bilag:<id>'
  tid timestamptz not null default now(),
  primary key (document_id, mal)
);
alter table public.regnskap_festet enable row level security;
drop policy if exists owner_all on public.regnskap_festet;
create policy owner_all on public.regnskap_festet for all using (is_owner()) with check (is_owner());
