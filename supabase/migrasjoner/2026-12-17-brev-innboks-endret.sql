-- Brev: e-post borte fra innboksen (arkivert i Gmail på nett e.l.) gir stille varsel til iPhone og Mac (Tor 17.12.2026).
-- Brev-lytteren (IMAP IDLE, EXPUNGE) kaller brev_lytter_borte; brev-push henter kontoene med brev_innboks_endret_hent.
create table if not exists public.brev_innboks_endret (
  konto_id uuid primary key,
  tid timestamptz not null default now()
);
alter table public.brev_innboks_endret enable row level security;
drop policy if exists owner_all on public.brev_innboks_endret;
create policy owner_all on public.brev_innboks_endret for all using (is_owner()) with check (is_owner());

create or replace function public.brev_lytter_borte(p_nokkel text, p_kontoer uuid[])
returns void language plpgsql security definer set search_path to 'public', 'vault', 'extensions' as $$
begin
  perform brev_lytter_sjekk(p_nokkel);
  update brev_push_laas set lytter_sist = now() where id = 1;
  insert into brev_innboks_endret (konto_id, tid)
    select distinct k, now() from unnest(coalesce(p_kontoer, '{}')) k
  on conflict (konto_id) do update set tid = excluded.tid;
  perform net.http_post(
    url := 'https:/'||'/oqdjxiokzjepznvhbvkn.supabase.co/functions/v1/brev-push',
    headers := jsonb_build_object('content-type','application/json','x-brev-push',
      (select decrypted_secret from vault.decrypted_secrets where name='brev_push_cron')),
    body := '{"kilde":"lytter-borte"}'::jsonb, timeout_milliseconds := 55000);
end $$;

create or replace function public.brev_innboks_endret_hent(p_nokkel text)
returns text[] language plpgsql security definer set search_path to 'public', 'vault' as $$
declare ut text[];
begin
  if p_nokkel is null or p_nokkel <> (select decrypted_secret from vault.decrypted_secrets where name = 'brev_push_cron') then
    raise exception 'feil nøkkel';
  end if;
  with slettet as (delete from public.brev_innboks_endret returning konto_id, tid)
  select array_agg(upper(konto_id::text)) into ut from slettet where tid > now() - interval '1 hour';
  return coalesce(ut, '{}');
end $$;

