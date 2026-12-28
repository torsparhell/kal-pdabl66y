-- Det av databasen som hjem-ki bygger på, forenklet. Oppdiktede data.
do $$ begin create role anon; create role authenticated; create role service_role; exception when duplicate_object then null; end $$;
create schema backup; create schema vault;
create table vault.decrypted_secrets (name text, decrypted_secret text); insert into vault.decrypted_secrets values ('hjem_push_nokkel', 'a'), ('annen', 'b');
create table public.hjem_innstillinger (id text primary key, data jsonb, updated_at timestamptz);
create table public.ki_pris (prefiks text primary key, inn numeric, ut numeric, cache_les numeric, cache_skriv numeric, notat text);
insert into public.ki_pris values ('claude-haiku-5-5', 0.1, 0.5, 0.01, 0.125), ('claude-sonnet-5-5', 2, 10, 0.1, 2.5), ('claude-opus-5-5', 4, 20, 0.2, 5);
create table public.ki_grense (funksjon text primary key, maks_time int, maks_dogn int, notat text);
create table public.ki_kall (id bigint generated always as identity, tid timestamptz default now(), funksjon text, modell text, status int, inn bigint, ut bigint, cache_les bigint, cache_skriv bigint);
create table public.cron_tikk_feil (id bigint generated always as identity, tid timestamptz default now(), del text, feil text);
create table backup.nettkall_tjeneste (tjeneste text primary key, adresse text, hode text, nokkel_navn text, metode text, forstavelse text, sti_monster text, direkte boolean);
create table backup.sendt (id bigint generated always as identity, tjeneste text, body jsonb);
create function backup.nettkall_send(p_tjeneste text, p_sti text, p_body jsonb, p_tidsgrense integer) returns bigint language sql as $$ insert into backup.sendt (tjeneste, body) select tjeneste, p_body from backup.nettkall_tjeneste where tjeneste = p_tjeneste returning id $$;
create function public.nettkall_billett_bruk(p text) returns text language sql as $$ select decrypted_secret from vault.decrypted_secrets where 'engang:' || name = p $$;
create function public.is_owner() returns boolean language sql stable as $$ select current_setting('test.eier', true) = 'ja' $$;
create function public.minutt_tikk(p_del text default 'sql', p_minutt int default null) returns text language plpgsql as $f$
declare m int := 0; n_feil int := 0;
begin
  if p_del = 'brev-spam' and m % 2 = 0 then n_feil := 0; end if;
  return n_feil::text;
end $f$;
create procedure public.minutt_tikk_kjor() language plpgsql as $f$
declare m int := 0; d text;
begin
  foreach d in array (case when m % 2 = 1 then array['innboks-skann-epost', 'fiken-les'] else array['brev-spam', 'fiken-les'] end) loop perform public.minutt_tikk(d, m); end loop;
end $f$;
