-- Ubetalte fakturaer skjult fra Oppfølging til saken er avklart (Tor 14.12.2026).
-- fiken.utestaende_json() hopper over fakturaene i denne tabellen.
-- Første rad: 10251 (Vy, gammel husleiefaktura 2025) er erstattet av 10262, som Vy godkjente 24.11.2026.
create table if not exists public.regnskap_skjult_faktura (
  invoice_id bigint primary key,
  grunn text not null,
  skjult_at timestamptz not null default now()
);
alter table public.regnskap_skjult_faktura enable row level security;
-- policy owner_all: for all using (public.is_owner()) with check (public.is_owner())
-- I fiken.utestaende_json(): and not exists (select 1 from public.regnskap_skjult_faktura h where h.invoice_id = u.invoice_id)
