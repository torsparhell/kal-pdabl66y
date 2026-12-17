-- «Lag utkastet» live (Tor 17.12.2026: «kjør når jeg trykker Lag utkastet»): når tasks.hjelp.status blir «bestilt»,
-- lager epost-live utkastet med en gang (Sonnet + søk i innsamlet e-post → Gmail-kladd + brev_claude_utkast).
-- Med valgt bilde/vedlegg, eller etter tre mislykte forsøk, tar timesjekken den som før.
create table if not exists innsamling.live_hjelp (
  task_id   text primary key,
  lagt_inn  timestamptz not null default now(),
  startet   timestamptz,
  ferdig    timestamptz,
  forsok    int not null default 0,
  resultat  jsonb,
  feil      text,
  kost_usd  numeric(10,5) not null default 0
);
alter table innsamling.live_hjelp enable row level security;

create or replace function innsamling.live_hjelp_inn() returns trigger
language plpgsql security definer set search_path to '' as $$
begin
  if new.hjelp->>'status' = 'bestilt' and coalesce(old.hjelp->>'status', '') <> 'bestilt' then
    insert into innsamling.live_hjelp (task_id) values (new.id)
      on conflict (task_id) do update set ferdig = null, forsok = 0, startet = null, lagt_inn = now();
    perform innsamling.live_vekk();
  end if;
  return new;
end $$;
drop trigger if exists live_hjelp_inn on public.tasks;
create trigger live_hjelp_inn after update of hjelp on public.tasks
  for each row when (new.hjelp->>'status' = 'bestilt') execute function innsamling.live_hjelp_inn();

create or replace function innsamling.live_hjelp_hent() returns text
language sql security definer set search_path to '' as $$
  update innsamling.live_hjelp k set startet = now(), forsok = k.forsok + 1
  where k.task_id = (select task_id from innsamling.live_hjelp
                     where ferdig is null and forsok < 3 and (startet is null or startet < now() - interval '5 minutes')
                     order by lagt_inn limit 1 for update skip locked)
  returning k.task_id;
$$;

create or replace function innsamling.live_vekk() returns bigint
language sql security definer set search_path to '' as $$
  select net.http_post(
    url := 'https:/'||'/oqdjxiokzjepznvhbvkn.supabase.co/functions/v1/epost-live',
    headers := jsonb_build_object('content-type','application/json',
      'x-innsamler', (select decrypted_secret from vault.decrypted_secrets where name = 'innsamler_nokkel')),
    body := '{}'::jsonb, timeout_milliseconds := 150000)
  where exists (select 1 from innsamling.live_ko where ferdig is null and forsok < 3
                  and (startet is null or startet < now() - interval '5 minutes'))
     or exists (select 1 from innsamling.live_triage where ferdig is null and forsok < 3
                  and (startet is null or startet < now() - interval '5 minutes'))
     or exists (select 1 from innsamling.live_hjelp where ferdig is null and forsok < 3
                  and (startet is null or startet < now() - interval '5 minutes'));
$$;
