-- Bare det gjoremal_samme_sak.sql trenger. Oppdiktede data.
create schema extensions; create extension pg_trgm schema extensions; create schema cron;
create function cron.schedule(text, text, text) returns bigint language sql as 'select 1::bigint';
create role anon; create role authenticated; create role service_role; create role kjoring;
create function public.is_owner() returns boolean language sql as 'select true';
create table public.tasks (id text primary key, t text not null, w text, p text default 'inn', c text, m int default 0, i int default 1, d date, s date, e int, docs jsonb default '[]',
  src jsonb default '[]', done boolean default false, done_at timestamptz, dropped boolean default false, dropped_at timestamptz, snooze date, deleg text, log jsonb default '[]', note text,
  needs_triage boolean default false, origin text default 'claude', created_at timestamptz default now(), updated_at timestamptz default now(), weeks jsonb not null default '[]', imp smallint,
  frist date, hast smallint, sorteres boolean not null default false, forslag jsonb not null default '[]', gjort_av text, stryk_grunn text, kjede_id text, steg smallint, steg_av smallint);
create table public.tasks_epost (task_id text, message_id text, trad text);
create schema innsamling;
create table innsamling.epost (message_id text, trad text, dato timestamptz, i_innboks boolean);
create function public.skip_duplicate_task() returns trigger language plpgsql as 'begin return new; end';
create trigger tasks_skip_duplicate before insert on public.tasks for each row execute function public.skip_duplicate_task();
create function public.brev_neste_gjoremal(p_token text default null, p_hopp text[] default '{}') returns jsonb language plpgsql as $f$
begin
  return (select jsonb_agg(t.id) from public.tasks t
   where not t.done and not t.dropped
     and t.e is null
     and t.id not like 'tody-%');
end $f$;
create table public.config (id text primary key, tekst text, version int, oppdatert text);
create table public.wins (id text primary key, t text, d date);
