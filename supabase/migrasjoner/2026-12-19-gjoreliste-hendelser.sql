-- Historikk i Gjøreliste (Tor 19.12.2026): valg i «Claude foreslår» skal synes under Historikk i Innstillinger.
create table if not exists public.gjoreliste_hendelser (
  id uuid primary key default gen_random_uuid(),
  tid timestamptz not null default now(),
  task_id text,
  tekst text not null,
  symbol text
);
create index if not exists gjoreliste_hendelser_tid on public.gjoreliste_hendelser (tid desc);
alter table public.gjoreliste_hendelser enable row level security;
create policy owner_all on public.gjoreliste_hendelser for all using (is_owner()) with check (is_owner());

-- Angre i Historikk (Tor 19.12.2026), og updated_at fordi appenes kø sender den på alle oppdateringer
alter table public.gjoreliste_hendelser add column if not exists angre jsonb, add column if not exists angret boolean default false, add column if not exists updated_at timestamptz default now();
-- gjoreliste_si manglet updated_at: alle oppdateringer fra appen fikk 400, så valgte/lukket ble aldri lagret
alter table public.gjoreliste_si add column if not exists updated_at timestamptz default now();
