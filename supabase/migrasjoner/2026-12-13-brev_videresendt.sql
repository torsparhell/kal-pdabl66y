-- Brev: regelen «Videresend» kjører både på iPhone og Mac. Den enheten som først får lagt inn raden
-- (Message-ID + mottaker), sender; den andre ser at raden finnes og lar være (feiljakt 2026-12-12-gk-brev-36).
create table if not exists public.brev_videresendt (
  message_id text not null,
  til text not null,
  opprettet timestamptz not null default now(),
  primary key (message_id, til)
);
alter table public.brev_videresendt enable row level security;
drop policy if exists owner_all on public.brev_videresendt;
create policy owner_all on public.brev_videresendt for all using (is_owner()) with check (is_owner());
