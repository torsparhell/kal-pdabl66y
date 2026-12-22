-- Brev for Windows: «innboksen endret» via Realtime (Tor 21.12.2026, bv 34).
-- Egen rad ved siden av brev_innboks_endret: den tømmes av brev-push og gjelder bare e-post som er BORTE.
-- Denne raden oppdateres både når e-post kommer og når den forsvinner, og sier bare NÅR – aldri noe om e-posten.
create table if not exists public.brev_innboks_signal (
  id smallint primary key default 1 check (id = 1),
  tid timestamptz not null default now(),
  hva text not null default 'start'
);
alter table public.brev_innboks_signal enable row level security;
drop policy if exists owner_all on public.brev_innboks_signal;
create policy owner_all on public.brev_innboks_signal for all using (is_owner()) with check (is_owner());
insert into public.brev_innboks_signal (id) values (1) on conflict do nothing;

do $$ begin
  if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'brev_innboks_signal') then
    alter publication supabase_realtime add table public.brev_innboks_signal;
  end if;
end $$;

create or replace function public.brev_lytter_vekk(p_nokkel text) returns void
language plpgsql security definer set search_path to 'public', 'vault', 'extensions' as $$
begin
  perform brev_lytter_sjekk(p_nokkel);
  update brev_push_laas set lytter_sist = now() where id = 1;
  update brev_innboks_signal set tid = now(), hva = 'ny' where id = 1;
  perform net.http_post(
    url := 'https:/'||'/oqdjxiokzjepznvhbvkn.supabase.co/functions/v1/brev-push',
    headers := jsonb_build_object('content-type','application/json','x-brev-push',
      (select decrypted_secret from vault.decrypted_secrets where name='brev_push_cron')),
    body := '{"kilde":"lytter"}'::jsonb, timeout_milliseconds := 55000);
  update innsamling.status set igjen = true where id = 1;
  perform innsamling.kjor(array['epost']);
end $$;

create or replace function public.brev_lytter_borte(p_nokkel text, p_kontoer uuid[]) returns void
language plpgsql security definer set search_path to 'public', 'vault', 'extensions' as $$
begin
  perform brev_lytter_sjekk(p_nokkel);
  update brev_push_laas set lytter_sist = now() where id = 1;
  update brev_innboks_signal set tid = now(), hva = 'borte' where id = 1;
  insert into brev_innboks_endret (konto_id, tid)
    select distinct k, now() from unnest(coalesce(p_kontoer, '{}')) k
  on conflict (konto_id) do update set tid = excluded.tid;
  perform net.http_post(
    url := 'https:/'||'/oqdjxiokzjepznvhbvkn.supabase.co/functions/v1/brev-push',
    headers := jsonb_build_object('content-type','application/json','x-brev-push',
      (select decrypted_secret from vault.decrypted_secrets where name='brev_push_cron')),
    body := '{"kilde":"lytter-borte"}'::jsonb, timeout_milliseconds := 55000);
end $$;
