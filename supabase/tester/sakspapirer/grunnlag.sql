-- Oppdiktede møter og papirer
create role anon; create role authenticated; create role service_role;
create function public.is_owner() returns boolean language sql as 'select false';
create schema storage;
create table storage.objects (id uuid default gen_random_uuid(), bucket_id text, name text, metadata jsonb);
create table public.mote_moter (id uuid primary key, organ text, start timestamptz);
create table public.mote_dokumenter (id uuid primary key, mote_id uuid, filnavn text, sti text, tekst_md text);
insert into public.mote_moter values ('00000000-0000-4000-8000-00000000000a', 'Styret, Prøvelaget', '2026-11-04 23:30+00'), ('00000000-0000-4000-8000-00000000000b', '', '2026-11-06 10:00+00');
insert into public.mote_dokumenter values
  ('00000000-0000-4000-8000-000000000001', '00000000-0000-4000-8000-00000000000a', 'sak.pdf', '2026/a/sak.pdf', 'innhold'),
  ('00000000-0000-4000-8000-000000000002', '00000000-0000-4000-8000-00000000000b', 'innkalling', null, 'Blåbær'),
  ('00000000-0000-4000-8000-000000000003', null, 'tomt', null, '  '),
  ('00000000-0000-4000-8000-000000000004', null, 'fila er borte.pdf', '2026/borte.pdf', 'x'),
  ('00000000-0000-4000-8000-000000000005', null, 'løst.pdf', '2026/løst.pdf', null);
insert into storage.objects (bucket_id, name, metadata) values ('mote', '2026/a/sak.pdf', '{"eTag":"\"abc\"","size":7}'), ('mote', '2026/løst.pdf', '{"eTag":"\"def\"","size":9}'), ('gjoreliste', '2026/borte.pdf', '{"eTag":"\"x\"","size":1}');
