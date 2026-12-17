-- Gjøreliste: stille push så hjemskjerm-widgeten på iPhonen oppdateres i bakgrunnen (Tor 17.12.2026).
-- Hvert 10. minutt: er noen oppgaver endret siden forrige stille push, kalles gjoreliste-push med {"stille": true}.
-- Telefonen våkner i bakgrunnen, henter lista og skriver widgeten på nytt. Apple begrenser selv hvor ofte.
create table if not exists public.gjoreliste_stille_push (
  id int primary key default 1 check (id = 1),
  sendt_at timestamptz not null default now()
);
alter table public.gjoreliste_stille_push enable row level security;
insert into public.gjoreliste_stille_push (id) values (1) on conflict do nothing;

create or replace function public.gjoreliste_stille_push_send()
returns void
language plpgsql
security definer
set search_path to 'public', 'extensions', 'vault'
as $$
declare
  sist timestamptz;
  endret timestamptz;
begin
  select sendt_at into sist from public.gjoreliste_stille_push where id = 1;
  select max(updated_at) into endret from public.tasks;
  if endret is null or endret <= sist then return; end if;
  if not exists (select 1 from public.gjoreliste_push_enheter) then return; end if;
  update public.gjoreliste_stille_push set sendt_at = now() where id = 1;
  perform net.http_post(
    url := 'https:/'||'/oqdjxiokzjepznvhbvkn.supabase.co/functions/v1/gjoreliste-push',
    headers := jsonb_build_object('content-type','application/json','x-gjoreliste-push',
      (select decrypted_secret from vault.decrypted_secrets where name = 'gjoreliste_push_nokkel')),
    body := jsonb_build_object('stille', true),
    timeout_milliseconds := 20000);
end $$;
revoke all on function public.gjoreliste_stille_push_send() from public, anon, authenticated;

select cron.schedule('gjoreliste-stille-push', '*/10 * * * *', $$select public.gjoreliste_stille_push_send()$$);
