-- Midlertidig nyttårsliste til Hjemme (Tody-rommet «NYE forberedelser»). Radene er lagt inn direkte.
-- Angre: drop table public.hjem_nyttaar;
create table public.hjem_nyttaar (id uuid primary key default gen_random_uuid(), rekke int not null, tekst text not null, tody_navn text not null, done boolean not null default false, done_at timestamptz);
alter table public.hjem_nyttaar enable row level security;
create policy owner_all on public.hjem_nyttaar for all to authenticated using (public.is_owner()) with check (public.is_owner());
