-- Hjemme-ringen og bonusen «Hjemme-målet nådd». Hver prøve ruller tilbake. Feiler én, stopper fila med teksten.
\set ON_ERROR_STOP 1
create or replace function pg_temp.krev(ok boolean, hva text) returns void language plpgsql as $$
begin if not coalesce(ok, false) then raise exception 'FEIL: %', hva; end if; end $$;
create or replace function pg_temp.som(rolle text) returns void language sql as $$
  select set_config('request.jwt.claims', case rolle
    when 'tor' then '{"role":"authenticated","sub":"00000000-0000-4000-8000-000000000001"}'
    when 'knapp' then '{"role":"anon"}'
    when 'annen' then '{"role":"authenticated","sub":"00000000-0000-4000-8000-000000000002"}'
    else '' end, true) $$;
create or replace function pg_temp.idag() returns date language sql as $$ select (now() at time zone 'Europe/Oslo')::date $$;
create or replace function pg_temp.bonus(p_dag date) returns boolean language sql as $$ select exists (select 1 from wins where id = 'hjemme-' || p_dag) $$;

insert into tasks (id, t) values ('tody-bad-speil', 'Pusse speilet'), ('tody-stue-stov', 'Tørke støv'),
  ('tody-kitchen-do-the-dishes', 'Oppvask'), ('fontvann', 'Skift vann'), ('vanlig-1', 'Ringe noen');

-- 1) Et trykk på knappen hjemme (uten innlogging) tar ikke bort bonusen Tor har fått
begin;
  select pg_temp.som('tor');
  update tasks set log = jsonb_build_array(pg_temp.idag()::text) where id = 'tody-bad-speil';
  select pg_temp.krev(pg_temp.bonus(pg_temp.idag()), '1a: full ring gir bonus');
  select pg_temp.som('knapp');
  insert into chore_log (chore, log_day, pts) values ('papp-ut', pg_temp.idag(), 18);
  select pg_temp.krev(pg_temp.bonus(pg_temp.idag()), '1b: knappen hjemme (uten innlogging) tok bort bonusen');
  select pg_temp.som('annen');
  update tasks set log = jsonb_build_array(pg_temp.idag()::text) where id = 'tody-stue-stov';
  select pg_temp.krev(pg_temp.bonus(pg_temp.idag()), '1c: en annen konto tok bort bonusen');
rollback;

-- 2) Hurtigknapper fyller ikke ringen, så de gir heller ikke bonusen (ringen i appen står tom)
begin;
  select pg_temp.som('tor');
  insert into chore_log (chore, log_day, pts) values ('mat-ut', pg_temp.idag(), 18), ('papp-ut', pg_temp.idag(), 18);
  select pg_temp.krev((select count(*) = 2 from wins where id like 'chore-%'), '2a: trykkene gir fortsatt egne poeng');
  select pg_temp.krev(not pg_temp.bonus(pg_temp.idag()), '2b: bonus uten at ringen er full');
  update tasks set log = jsonb_build_array(pg_temp.idag()::text) where id = 'tody-kitchen-do-the-dishes';
  select pg_temp.krev(not pg_temp.bonus(pg_temp.idag()), '2c: oppgaven et kjedesteg krysser av, fyller ikke ringen');
rollback;

-- 3) Fontenen teller i ringen
begin;
  select pg_temp.som('tor');
  update tasks set log = jsonb_build_array(pg_temp.idag()::text) where id = 'fontvann';
  select pg_temp.krev(pg_temp.bonus(pg_temp.idag()), '3a: fontenen fyller ikke ringen');
  update tasks set log = '[]'::jsonb where id = 'fontvann';
  select pg_temp.krev(not pg_temp.bonus(pg_temp.idag()), '3b: Angre tar bonusen tilbake');
  update tasks set done = true, done_at = now() where id = 'vanlig-1';
  select pg_temp.krev(not pg_temp.bonus(pg_temp.idag()), '3c: et vanlig gjøremål fyller ikke ringen');
rollback;

-- 4) Målet er 3 på en fridag: to er ikke nok, tre er
begin;
  select pg_temp.som('tor');
  insert into config (id, tekst) values ('hjemme-mal', jsonb_build_object('standard', 1, 'dager', jsonb_build_object(pg_temp.idag()::text, 3))::text);
  update tasks set log = jsonb_build_array(pg_temp.idag()::text) where id in ('tody-bad-speil', 'fontvann');
  select pg_temp.krev(not pg_temp.bonus(pg_temp.idag()), '4a: to av tre ga bonus');
  update tasks set done = true, done_at = now() where id = 'tody-stue-stov';
  select pg_temp.krev(pg_temp.bonus(pg_temp.idag()), '4b: tre av tre ga ikke bonus');
  select pg_temp.krev((select count(*) = 1 from wins where id like 'hjemme-%'), '4c: bonusen står én gang');
rollback;

-- 5) Krysset av i går uten nett, sendt i dag: bonusen føres på i går. Angre tar den bort igjen.
begin;
  select pg_temp.som('tor');
  update tasks set log = jsonb_build_array((pg_temp.idag() - 1)::text) where id = 'tody-bad-speil';
  select pg_temp.krev(pg_temp.bonus(pg_temp.idag() - 1), '5a: avkryssingen fra i går ga ikke bonus på i går');
  select pg_temp.krev(not pg_temp.bonus(pg_temp.idag()), '5b: avkryssingen fra i går ga bonus i dag');
  update tasks set log = '[]'::jsonb where id = 'tody-bad-speil';
  select pg_temp.krev(not pg_temp.bonus(pg_temp.idag() - 1), '5c: Angre lot gårsdagens bonus stå');
rollback;
\echo Hjemme-ringen: alle prøvene er grønne
