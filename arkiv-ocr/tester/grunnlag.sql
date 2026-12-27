-- Etterligninger av det arkivet bruker utenfor seg selv (oppdiktede data)
create role anon; create role authenticated;
create schema extensions; create schema backup; create schema vault; create schema cron;
create function public.is_owner() returns boolean language sql as 'select true';
create table cron.job (jobid bigint generated always as identity primary key, jobname text unique, schedule text, command text, active boolean default true);
create function cron.schedule(n text, s text, c text) returns bigint language sql as $$
  insert into cron.job (jobname, schedule, command) values (n, s, c) on conflict (jobname) do update set command = excluded.command returning jobid $$;
create function cron.unschedule(i bigint) returns boolean language sql as 'delete from cron.job where jobid = i returning true';
create function cron.alter_job(job_id bigint, schedule text default null, command text default null, database text default null, username text default null, active boolean default null) returns void
  language sql as $$ update cron.job j set active = coalesce(alter_job.active, j.active) where j.jobid = job_id $$;
create function backup.nettkall_send(a text, b text, c jsonb, d int) returns bigint language sql as 'select 1::bigint';
create table public.feiljakt_funn (nokkel text primary key, app text, kategori text, status text default 'ny', retting text, tekst text);
create function public.feiljakt_meld(n text, a text, t text) returns void language sql as $$
  insert into public.feiljakt_funn (nokkel, tekst) values (n, t) on conflict (nokkel) do update set tekst = excluded.tekst, status = 'ny' $$;
create table vault.decrypted_secrets (id int, name text, decrypted_secret text);
create table public.brev_push_kontoer (konto_id text, hemmelighet_id int, type text, epost text);
insert into vault.decrypted_secrets values (1, 'x', 'oppdiktet'); insert into public.brev_push_kontoer values ('k1', 1, 'gmail', 'x@test.invalid');
