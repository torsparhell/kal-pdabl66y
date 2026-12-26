-- Bare det funksjonene trenger. Triggeren godkjenn_overforing er skrevet av fra databasen 25.12.2026.
create role authenticated; create schema budsjett; create schema backup; create schema realtime;
create table backup.config_arkiv (id text, tekst text, oppdatert timestamptz, version int, arkivert timestamptz);
create table realtime.messages (topic text, extension text, event text, private boolean);
create function realtime.topic() returns text language sql stable as $$ select 'budsjett'::text $$;
create function realtime.send(payload jsonb, event text, topic text, private boolean default true) returns void language sql as
  $$ insert into realtime.messages (topic, extension, event, private) values (topic, 'broadcast', event, private) $$;
create function public.is_owner() returns boolean language sql stable as $$ select true $$;
create table budsjett.kontoer (id uuid primary key default gen_random_uuid(), navn text, type text, bank text, iban text);
create table budsjett.kategorier (id uuid primary key default gen_random_uuid(), navn text, skjult boolean default false);
create table budsjett.regler (monster text, kategori_id uuid, nytt_motpartnavn text, prioritet int default 100);
create table budsjett.transaksjon_deler (id uuid primary key default gen_random_uuid(), transaksjon_id uuid, kategori_id uuid, belop numeric, notat text);
create table budsjett.prognose (maned date not null, kategori_id uuid not null, belop numeric not null, endret timestamptz not null default now(), primary key (maned, kategori_id));
create table budsjett.transaksjoner (id uuid primary key default gen_random_uuid(), konto_id uuid, dato date, belop numeric, motpart text, tekst text,
  kategori_id uuid, overforing_konto_id uuid, overforing_par_id uuid, godkjent boolean default false, kilde text default 'bank',
  endret timestamptz default now(), forslag jsonb, detalj text, merke text, notat text);
create function budsjett.foresla(boolean default false) returns int language sql as $$ select 0 $$;
create function budsjett.kortregler() returns void language sql as $$ $$;
create function budsjett.autokategoriser() returns jsonb language sql as $$ select '{}'::jsonb $$;
create function budsjett.godkjenn_overforing() returns trigger language plpgsql set search_path to '' as $$
begin
  if new.overforing_konto_id is not null and new.kategori_id is null
     and not exists (select 1 from budsjett.kontoer k where k.id in (new.konto_id,new.overforing_konto_id) and (k.type='annet' or k.navn='Tors frie penger')) then
    new.godkjent := true; new.forslag := null;
  end if;
  return new;
end $$;
create trigger godkjenn_overforing before insert or update of overforing_konto_id, kategori_id on budsjett.transaksjoner
  for each row execute function budsjett.godkjenn_overforing();
