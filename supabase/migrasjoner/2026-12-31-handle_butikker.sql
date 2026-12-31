-- Handle: butikker, sorteringsvalg og Haiku-forslag (Tor 31.12.2026)
create table if not exists public.handle_butikk (
  id text primary key default gen_random_uuid()::text,
  navn text not null,
  ring text not null default 'aldri' check (ring in ('vei_hjem','der','aldri')),
  dagligvare boolean not null default false,
  steder jsonb not null default '[]'::jsonb,
  rekkefolge integer not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create table if not exists public.handle_oppsett (
  id text primary key,
  modus text not null default 'forslag' check (modus in ('forslag','straks','av')),
  minutter integer not null default 15,
  send_listene boolean not null default true
);
alter table public.handle_butikk enable row level security;
alter table public.handle_oppsett enable row level security;
create policy owner_all on public.handle_butikk for all to authenticated using (public.is_owner()) with check (public.is_owner());
create policy owner_all on public.handle_oppsett for all to authenticated using (public.is_owner()) with check (public.is_owner());
grant select, insert, update, delete on public.handle_butikk, public.handle_oppsett to authenticated;
alter table public.hjem_liste
  add column if not exists butikk text references public.handle_butikk(id) on delete set null,
  add column if not exists forslag_butikk text references public.handle_butikk(id) on delete set null,
  add column if not exists forslag_tid timestamptz,
  add column if not exists sortert_tid timestamptz;
insert into public.handle_oppsett (id) values ('tor') on conflict (id) do nothing;
insert into public.handle_butikk (id, navn, ring, dagligvare, steder, rekkefolge) values
  ('rema','Rema','vei_hjem',true,'[{"navn":"Sennerudtoppen","sok":"REMA 1000 Sennerudtoppen Sørumsand"}]',1),
  ('kiwi','Kiwi','vei_hjem',true,'[{"navn":"Sørumsand","sok":"Kiwi Sørumsand"}]',2),
  ('clasohlson','Clas Ohlson','aldri',false,'[]',3),
  ('elkjop','Elkjøp','aldri',false,'[]',4),
  ('nettbutikk','Nettbutikk','aldri',false,'[]',5),
  ('diverse','Diverse','aldri',false,'[]',6)
on conflict (id) do nothing;
