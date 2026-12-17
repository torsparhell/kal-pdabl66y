-- E-post knyttet til gjøremål (Tor 17.12.2026: «den eposten burde vært KNYTTET til gjøremålet så når jeg arkiverte den
-- burde en automatisk regel også krysset av gjøremålet»). Og arkivert e-post uten kobling sjekkes av live-løpet
-- (Haiku først, Sonnet bare når den kan høre til et gjøremål) – unntatt når Tor har svart i tråden.
create table if not exists public.tasks_epost (
  task_id     text not null,
  message_id  text,
  trad        text,
  epost_id    text,
  laget       timestamptz not null default now(),
  primary key (task_id, epost_id)
);
alter table public.tasks_epost enable row level security;
drop policy if exists owner_all on public.tasks_epost;
create policy owner_all on public.tasks_epost for all using (public.is_owner()) with check (public.is_owner());
create index if not exists tasks_epost_mid on public.tasks_epost (message_id);
create index if not exists tasks_epost_trad on public.tasks_epost (trad);

-- Gamle gjøremål med lenke til e-posten i src (rfc822msgid) får kobling
insert into public.tasks_epost (task_id, message_id, trad, epost_id)
select distinct on (t.id, e.id) t.id, e.message_id, e.trad, e.id
from public.tasks t
cross join lateral jsonb_array_elements(case when jsonb_typeof(t.src) = 'array' then t.src else '[]'::jsonb end) kilde
join innsamling.epost e on e.message_id = replace(split_part(kilde->>'url', 'rfc822msgid:', 2), '%40', chr(64))
where not coalesce(t.done,false) and not coalesce(t.dropped,false) and kilde->>'url' like '%rfc822msgid:%'
on conflict do nothing;

create table if not exists innsamling.live_arkiv (
  epost_id  text primary key,
  lagt_inn  timestamptz not null default now(),
  startet   timestamptz,
  ferdig    timestamptz,
  forsok    int not null default 0,
  resultat  jsonb,
  feil      text,
  kost_usd  numeric(10,5) not null default 0
);
alter table innsamling.live_arkiv enable row level security;

create or replace function innsamling.epost_arkivert() returns trigger
language plpgsql security definer set search_path to '' as $$
declare n int;
begin
  if new.rolle <> 'innboks' or not coalesce(old.i_innboks, false) or coalesce(new.i_innboks, true) then return new; end if;
  -- 1) Knyttet til gjøremål: kryss av med en gang
  with k as (
    update public.tasks t set done = true, done_at = now(),
      note = left(concat_ws(' – ', t.note, 'krysset av: du arkiverte e-posten «' || left(coalesce(new.emne,''), 80) || '»'), 500)
    where not coalesce(t.done,false) and not coalesce(t.dropped,false)
      and t.id in (select te.task_id from public.tasks_epost te
                   where te.epost_id = new.id or (new.message_id is not null and te.message_id = new.message_id)
                      or (new.trad is not null and te.trad = new.trad))
    returning 1)
  select count(*) into n from k;
  if n > 0 then return new; end if;
  -- 2) Ikke knyttet: la live-løpet se på den – men ikke når Tor har svart i tråden, og ikke det som alt er sortert bort
  if new.dato < now() - interval '60 days' then return new; end if;
  if new.trad is not null and exists (select 1 from innsamling.epost s where s.trad = new.trad and s.rolle = 'sendt' and s.dato > new.dato) then return new; end if;
  if exists (select 1 from innsamling.live_ko k where k.epost_id = new.id and (k.steg = 'regel' or (k.steg = 'haiku'))) then return new; end if;
  insert into innsamling.live_arkiv (epost_id) values (new.id) on conflict do nothing;
  return new;
end $$;
drop trigger if exists epost_arkivert on innsamling.epost;
create trigger epost_arkivert after update of i_innboks on innsamling.epost for each row execute function innsamling.epost_arkivert();

create or replace function innsamling.live_arkiv_hent() returns text
language sql security definer set search_path to '' as $$
  update innsamling.live_arkiv k set startet = now(), forsok = k.forsok + 1
  where k.epost_id = (select epost_id from innsamling.live_arkiv
                      where ferdig is null and forsok < 3 and (startet is null or startet < now() - interval '5 minutes')
                      order by lagt_inn limit 1 for update skip locked)
  returning k.epost_id;
$$;

create or replace function innsamling.live_vekk() returns bigint
language sql security definer set search_path to '' as $$
  select net.http_post(
    url := 'https:/'||'/oqdjxiokzjepznvhbvkn.supabase.co/functions/v1/epost-live',
    headers := jsonb_build_object('content-type','application/json',
      'x-innsamler', (select decrypted_secret from vault.decrypted_secrets where name = 'innsamler_nokkel')),
    body := '{}'::jsonb, timeout_milliseconds := 150000)
  where exists (select 1 from innsamling.live_ko where ferdig is null and forsok < 3 and (startet is null or startet < now() - interval '5 minutes'))
     or exists (select 1 from innsamling.live_triage where ferdig is null and forsok < 3 and (startet is null or startet < now() - interval '5 minutes'))
     or exists (select 1 from innsamling.live_hjelp where ferdig is null and forsok < 3 and (startet is null or startet < now() - interval '5 minutes'))
     or exists (select 1 from innsamling.live_beeper where ferdig is null and forsok < 3 and (startet is null or startet < now() - interval '5 minutes'))
     or exists (select 1 from innsamling.live_arkiv where ferdig is null and forsok < 3 and (startet is null or startet < now() - interval '5 minutes'));
$$;
