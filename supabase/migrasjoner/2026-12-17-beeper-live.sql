-- Beeper live (Tor 17.12.2026: «Beeper trenger bare sjekke si hvert 10. min … i gruppechater kan det komme hundre
-- meldinger på en time så da bør ikke alle sendes live»). Beeper-lytteren på Visning legger nye meldinger hit hvert
-- 10. minutt; epost-live tar én samtale om gangen i én bolk (Haiku sorterer, Sonnet lager gjøremål).
create table if not exists innsamling.beeper (
  id               text primary key,
  chat_id          text not null,
  chat_navn        text,
  nettverk         text,
  gruppe           boolean,
  fra              text,
  fra_meg          boolean,
  tid              timestamptz not null,
  tekst            text,
  hentet_at        timestamptz not null default now(),
  behandlet_at     timestamptz,
  behandlet_notat  text
);
alter table innsamling.beeper enable row level security;
create index if not exists beeper_chat_ubehandlet on innsamling.beeper (chat_id, tid) where behandlet_at is null;

create table if not exists innsamling.live_beeper (
  chat_id   text primary key,
  lagt_inn  timestamptz not null default now(),
  startet   timestamptz,
  ferdig    timestamptz,
  forsok    int not null default 0,
  resultat  jsonb,
  feil      text,
  kost_usd  numeric(10,5) not null default 0
);
alter table innsamling.live_beeper enable row level security;

create table if not exists innsamling.beeper_status (id int primary key default 1, sist timestamptz, feil text);
alter table innsamling.beeper_status enable row level security;
insert into innsamling.beeper_status (id) values (1) on conflict do nothing;

-- Nøkkelen Beeper-lytteren bruker
select vault.create_secret(encode(extensions.gen_random_bytes(24), 'hex'), 'beeper_lytter')
where not exists (select 1 from vault.secrets where name = 'beeper_lytter');

create or replace function public.beeper_sjekk(p_nokkel text) returns void
language plpgsql security definer set search_path to 'public', 'vault' as $$
begin
  if p_nokkel is null or p_nokkel <> (select decrypted_secret from vault.decrypted_secrets where name = 'beeper_lytter') then
    raise exception 'feil nøkkel';
  end if;
end $$;

create or replace function public.beeper_inn(p_nokkel text, p_meldinger jsonb) returns int
language plpgsql security definer set search_path to 'public', 'vault', 'extensions' as $$
declare n int;
begin
  perform beeper_sjekk(p_nokkel);
  with ny as (
    insert into innsamling.beeper (id, chat_id, chat_navn, nettverk, gruppe, fra, fra_meg, tid, tekst)
    select m->>'id', m->>'chat_id', m->>'chat_navn', m->>'nettverk', (m->>'gruppe')::boolean, m->>'fra', (m->>'fra_meg')::boolean,
           (m->>'tid')::timestamptz, m->>'tekst'
    from jsonb_array_elements(p_meldinger) m
    where m->>'id' is not null and m->>'chat_id' is not null
    on conflict (id) do nothing
    returning chat_id)
  , ko as (
    insert into innsamling.live_beeper (chat_id) select distinct chat_id from ny
    on conflict (chat_id) do update set ferdig = null, forsok = 0, startet = null, lagt_inn = now()
    returning 1)
  select count(*) into n from ny;
  update innsamling.beeper_status set sist = now(), feil = null where id = 1;
  if n > 0 then perform innsamling.live_vekk(); end if;
  return n;
end $$;

create or replace function public.beeper_puls(p_nokkel text, p_feil text default null) returns void
language plpgsql security definer set search_path to 'public', 'vault' as $$
begin
  perform beeper_sjekk(p_nokkel);
  update innsamling.beeper_status set feil = left(p_feil, 300) where id = 1;
end $$;

grant execute on function public.beeper_inn(text, jsonb) to anon, authenticated;
grant execute on function public.beeper_puls(text, text) to anon, authenticated;
revoke execute on function public.beeper_sjekk(text) from anon, authenticated, public;

create or replace function innsamling.live_beeper_hent() returns text
language sql security definer set search_path to '' as $$
  update innsamling.live_beeper k set startet = now(), forsok = k.forsok + 1
  where k.chat_id = (select chat_id from innsamling.live_beeper
                     where ferdig is null and forsok < 3 and (startet is null or startet < now() - interval '5 minutes')
                     order by lagt_inn limit 1 for update skip locked)
  returning k.chat_id;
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
                  and (startet is null or startet < now() - interval '5 minutes'))
     or exists (select 1 from innsamling.live_beeper where ferdig is null and forsok < 3
                  and (startet is null or startet < now() - interval '5 minutes'));
$$;
