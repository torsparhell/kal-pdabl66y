-- «Ring meg» (Tor 24.12.2026): hva han svarte i samtalen og hvordan det ble tolket (gjoreliste-ring).
create table if not exists public.gjoreliste_ring_svar (
  id bigint generated always as identity primary key,
  tid timestamptz not null default now(),
  task_id text not null,
  tekst text not null,
  handling text not null,
  til date,
  svar text
);
alter table public.gjoreliste_ring_svar enable row level security;
create policy owner_all on public.gjoreliste_ring_svar for all to authenticated using (public.is_owner()) with check (public.is_owner());
