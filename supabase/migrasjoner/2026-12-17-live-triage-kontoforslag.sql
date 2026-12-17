-- Live, del 2 (Tor 17.12.2026: «se på regnskap og ALLE andre steder vi kjører KI-sjekker»).
-- 1) Gjøremål Tor skriver selv (needs_triage) gjøres ordentlige med en gang av epost-live (Sonnet), ikke neste time.
-- 2) Kontoforslag i Regnskap: nye banklinjer fra Fiken får forslag med en gang de er hentet, ikke tirsdag/fredag.

-- Når noe sist ble vekket (så mange rader på rad gir ett kall, ikke hundre)
create table if not exists innsamling.live_vekket (navn text primary key, sist timestamptz not null default now());
alter table innsamling.live_vekket enable row level security;

create table if not exists innsamling.live_triage (
  task_id   text primary key,
  lagt_inn  timestamptz not null default now(),
  startet   timestamptz,
  ferdig    timestamptz,
  forsok    int not null default 0,
  resultat  jsonb,
  feil      text,
  kost_usd  numeric(10,5) not null default 0
);
alter table innsamling.live_triage enable row level security;

create or replace function innsamling.live_triage_inn() returns trigger
language plpgsql security definer set search_path to '' as $$
begin
  if new.needs_triage and not coalesce(new.done, false) and not coalesce(new.dropped, false)
     and coalesce(new.origin, '') not in ('kjede') then
    insert into innsamling.live_triage (task_id) values (new.id)
      on conflict (task_id) do update set ferdig = null, forsok = 0, startet = null
      where innsamling.live_triage.ferdig is not null and innsamling.live_triage.ferdig < now() - interval '1 minute';
    perform innsamling.live_vekk();
  end if;
  return new;
end $$;
drop trigger if exists live_triage_inn on public.tasks;
create trigger live_triage_inn after insert or update of needs_triage on public.tasks
  for each row when (new.needs_triage) execute function innsamling.live_triage_inn();

create or replace function innsamling.live_triage_hent() returns text
language sql security definer set search_path to '' as $$
  update innsamling.live_triage k set startet = now(), forsok = k.forsok + 1
  where k.task_id = (select task_id from innsamling.live_triage
                     where ferdig is null and forsok < 3 and (startet is null or startet < now() - interval '5 minutes')
                     order by lagt_inn limit 1 for update skip locked)
  returning k.task_id;
$$;

-- live_vekk ser nå på begge køene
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
                  and (startet is null or startet < now() - interval '5 minutes'));
$$;

-- Kontoforslag live: etter at nye banklinjer er lagt inn (høyst ett kall per 2 minutter)
create or replace function public.regnskap_banklinjer_live() returns trigger
language plpgsql security definer set search_path to 'public' as $$
begin
  if exists (select 1 from innsamling.live_vekket where navn = 'kontoforslag' and sist > now() - interval '2 minutes') then
    return null;
  end if;
  insert into innsamling.live_vekket (navn, sist) values ('kontoforslag', now())
    on conflict (navn) do update set sist = now();
  perform public.regnskap_ki_konto_kjor('live', true);
  return null;
end $$;
drop trigger if exists regnskap_banklinjer_live on public.regnskap_banklinjer;
create trigger regnskap_banklinjer_live after insert on public.regnskap_banklinjer
  for each statement execute function public.regnskap_banklinjer_live();

-- Sikkerhetsnett: kom det flere linjer etter kallet (innenfor 2-minuttersvinduet), tas de 15 min etter Fiken-hentingen
create or replace function public.regnskap_kontoforslag_sjekk() returns void
language plpgsql security definer set search_path to 'public' as $$
begin
  if exists (select 1 from regnskap_banklinjer b
             where b.sett > coalesce((select sist from innsamling.live_vekket where navn = 'kontoforslag'), now() - interval '1 hour')
               and not coalesce(b.ignorert, false) and not coalesce(b.behandlet, false)) then
    insert into innsamling.live_vekket (navn, sist) values ('kontoforslag', now()) on conflict (navn) do update set sist = now();
    perform regnskap_ki_konto_kjor('live', true);
  end if;
end $$;
select cron.unschedule('regnskap-kontoforslag-live') where exists (select 1 from cron.job where jobname = 'regnskap-kontoforslag-live');
select cron.schedule('regnskap-kontoforslag-live', '38 * * * *', 'select public.regnskap_kontoforslag_sjekk()');

-- Duplikatsperre i epost-live (titler som ligner over 55 % på et åpent gjøremål stoppes)
create extension if not exists pg_trgm with schema extensions;
