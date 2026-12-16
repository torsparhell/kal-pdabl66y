-- Politikk i Møter (Tor 14.12.2026): artikler Tor sender inn, og hans linje per tema.
-- Kan kjøres flere ganger (feiljakt 16.12.2026): if not exists / drop … if exists før create.
create table if not exists public.politikk_standpunkter (
  tema text primary key, beskrivelse text, min_linje text, usikkert text, argumenter_mot text,
  sporsmal jsonb not null default '[]', oppdatert timestamptz default now());
create table if not exists public.politikk_kilder (
  id uuid primary key default gen_random_uuid(), tema text[] not null default '{}', tittel text not null,
  forfatter text, medium text, publisert date, lenke text,
  min_holdning text check (min_holdning in ('enig','delvis','usikker','uenig')),
  mine_ord text, ingress text, sammendrag text, punkter jsonb not null default '[]', fakta jsonb not null default '[]',
  tekst_full text, fil_sti text, fil_mime text, fil_storrelse integer,
  opprettet timestamptz default now(), oppdatert timestamptz default now(), sok tsvector);
create index if not exists politikk_kilder_tema on public.politikk_kilder using gin(tema);
create index if not exists politikk_kilder_sok_idx on public.politikk_kilder using gin(sok);
create or replace function public.politikk_kilder_sok_fyll() returns trigger language plpgsql set search_path = '' as $$
begin
  new.sok := to_tsvector('norwegian', coalesce(new.tittel,'')||' '||coalesce(new.forfatter,'')||' '||coalesce(new.sammendrag,'')||' '||coalesce(new.mine_ord,'')||' '||coalesce(new.punkter::text,'')||' '||coalesce(new.tekst_full,''));
  new.oppdatert := now();
  return new;
end $$;
drop trigger if exists politikk_kilder_sok on public.politikk_kilder;
create trigger politikk_kilder_sok before insert or update on public.politikk_kilder for each row execute function public.politikk_kilder_sok_fyll();
alter table public.politikk_standpunkter enable row level security;
alter table public.politikk_kilder enable row level security;
drop policy if exists owner_all on public.politikk_kilder;
create policy owner_all on public.politikk_kilder for all to authenticated using (public.is_owner()) with check (public.is_owner());
drop policy if exists owner_all on public.politikk_standpunkter;
create policy owner_all on public.politikk_standpunkter for all to authenticated using (public.is_owner()) with check (public.is_owner());

-- politikk_app_stotte (samme dag): status, notater, søkeord og funksjonene appen og edge mote bruker
alter table public.politikk_kilder add column if not exists mine_notater text,
  add column if not exists status text not null default 'ferdig' check (status in ('ny','ferdig','feilet'));
alter table public.politikk_standpunkter add column if not exists sokeord text[] not null default '{}',
  add column if not exists symbol text, add column if not exists rekkefolge integer not null default 0;
alter table public.mote_samtaler add column if not exists tema text;
-- politikk_treffer(tekst, sokeord, tema), politikk_for_sak(sak), politikk_saker(tema), politikk_kontekst(tekst, tema, sak):
-- se definisjonene i databasen (select pg_get_functiondef('public.politikk_kontekst'::regproc)).
-- innsamling.timesjekk() teller også politikk_kilder med status 'ny' (timekjøringen, instruks-time 4c).

-- fil_dedup (14.12.2026): fil_dedup_logg, fil_referanser() og fil_dedup_flytt() – se definisjonene i databasen.
-- Kopier av samme fil i samme bøtte: radene flyttes til én fil, workflowen fil-dedup.yml sletter kopiene.
-- komprimering_maaling: resultatet av målingen (komprimering.yml).
