-- Tabellen og funksjonene slik de sto i databasen før 26.12.2026 (hentet med pg_get_functiondef). Bare til prøven.
create role anon; create role authenticated; create role service_role;
create schema vault;
create view vault.decrypted_secrets as select 'brev_push_cron'::text as name, 'n'::text as decrypted_secret;
create function public.is_owner() returns boolean language sql as 'select true';
create table public.brev_planlagt (id uuid primary key default gen_random_uuid(), konto_id uuid, send_at timestamptz, smtp_host text,
  smtp_port integer default 465, fra text, mottakere text[], raw text, message_id text, emne text, lagre_sendt boolean default false,
  status text default 'venter', feil text, forsok integer default 0,
  opprettet timestamptz default now(), sendt timestamptz);
alter table public.brev_planlagt add constraint brev_planlagt_status_check check (status = any (array['venter','sender','sendt','feil']));
create function public.brev_planlagt_avbryt(p_id uuid) returns boolean language plpgsql security definer set search_path to 'public','pg_temp' as $$
declare n int;
begin
  if not public.is_owner() then raise exception 'ikke tilgang'; end if;
  delete from brev_planlagt where id = p_id and status in ('venter','feil');
  get diagnostics n = row_count;
  return n > 0;
end $$;
create function public.brev_planlagt_hent(p_nokkel text) returns setof brev_planlagt language plpgsql security definer set search_path to 'public','vault','pg_temp' as $$
begin
  if p_nokkel is null or p_nokkel <> (select decrypted_secret from vault.decrypted_secrets where name = 'brev_push_cron') then
    raise exception 'feil nøkkel';
  end if;
  update brev_planlagt set status = 'feil', feil = 'Uvisst om den ble sendt – sjekk Sendt-mappen før du sender på nytt.'
  where status = 'sender' and coalesce(sendt, opprettet) < now() - interval '10 minutes';
  return query
    update brev_planlagt set status = 'sender', forsok = forsok + 1, sendt = now()
    where id in (select id from brev_planlagt where status = 'venter' and send_at <= now() order by send_at limit 10 for update skip locked)
    returning *;
end $$;
