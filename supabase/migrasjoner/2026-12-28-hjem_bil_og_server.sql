-- Hjemme 0.8.0 (Tor 28.12.2026): bilen styres fra skjermer han har godkjent, og lista over hva i huset veggen får bruke.
-- Bare Edge-funksjonen «hjem» (service_role) leser og skriver. Appen kan bare lese loggen. Navnene på enhetene i Home
-- Assistant ligger i raden «hus» i hjem_server, aldri i repoet (det er offentlig).

create table public.hjem_server (
  id text primary key,
  data jsonb not null,
  endret timestamptz not null default now()
);
comment on table public.hjem_server is 'Hjemme: det Edge «hjem» får bruke i Home Assistant (brytere, bilen, posisjoner, bilder, godkjenningsknapper). Ingen tilgang for appene.';

create table public.hjem_bil_skjermer (
  id text primary key check (id ~ '^[0-9a-f]{32}$'),
  navn text not null check (length(navn) between 1 and 60),
  nokkel text not null check (length(nokkel) between 80 and 100),
  laget timestamptz not null default now(),
  sist timestamptz
);
comment on table public.hjem_bil_skjermer is 'Skjermer som er godkjent for å styre bilen, med den offentlige nøkkelen fra Secure Enclave. Godkjennes med en fysisk knapp hjemme.';

-- Høyst én skjerm venter om gangen, så et knappetrykk aldri kan godkjenne to
create table public.hjem_bil_venter (
  en boolean primary key default true check (en),
  id text not null check (id ~ '^[0-9a-f]{32}$'),
  navn text not null check (length(navn) between 1 and 60),
  nokkel text not null check (length(nokkel) between 80 and 100),
  knapp text not null,
  startet timestamptz not null default now()
);

-- Engangsnumrene: samme kommando kan ikke sendes to ganger
create table public.hjem_bil_nummer (nummer uuid primary key, tid timestamptz not null default now());

create table public.hjem_bil_logg (
  id bigint generated always as identity primary key,
  tid timestamptz not null default now(),
  skjerm text not null,
  navn text not null default '',
  handling text not null,
  svar text not null
);
create index hjem_bil_logg_tid on public.hjem_bil_logg (tid desc);

alter table public.hjem_server enable row level security;
alter table public.hjem_bil_skjermer enable row level security;
alter table public.hjem_bil_venter enable row level security;
alter table public.hjem_bil_nummer enable row level security;
alter table public.hjem_bil_logg enable row level security;

revoke all on public.hjem_server, public.hjem_bil_skjermer, public.hjem_bil_venter, public.hjem_bil_nummer, public.hjem_bil_logg from anon, authenticated, kjoring;
grant all on public.hjem_server, public.hjem_bil_skjermer, public.hjem_bil_venter, public.hjem_bil_nummer, public.hjem_bil_logg to service_role;
grant select on public.hjem_bil_logg to authenticated;
create policy les_eier on public.hjem_bil_logg for select to authenticated using (public.is_owner());

-- Filer fra veggen (bilder han tar på skjermen, skjermbilde til chatten). Privat.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('hjem-filer', 'hjem-filer', false, 8388608, array['image/jpeg', 'image/png', 'audio/mp4', 'audio/m4a'])
on conflict (id) do nothing;
create policy hjem_filer_eier on storage.objects for all to authenticated
  using (bucket_id = 'hjem-filer' and public.is_owner()) with check (bucket_id = 'hjem-filer' and public.is_owner());

insert into public.ki_grense (funksjon, maks_time, maks_dogn, notat)
values ('hjem-flis', 20, 40, 'Hjemme: forslag til egne fliser') on conflict (funksjon) do nothing;
