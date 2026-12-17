-- E-post live (Tor 17.12.2026): hver ny e-post i innboksen behandles med en gang i stedet for i timesjekken.
-- Brev-lytteren (IMAP IDLE) vekker innsamleren → innsamleren lagrer e-posten → triggeren legger den i køen
-- → Edge-funksjonen epost-live: faste regler, Haiku sorterer, Sonnet gjør jobben (gjøremål, Møter, avkryssing).
-- Det live-løpet ikke klarer, blir liggende ubehandlet og tas av timesjekken som før.

create table if not exists innsamling.live_ko (
  epost_id    text primary key,
  lagt_inn    timestamptz not null default now(),
  startet     timestamptz,
  ferdig      timestamptz,
  forsok      int not null default 0,
  steg        text,            -- regel | haiku | sonnet | ventet | gitt_opp
  kategori    text,
  resultat    jsonb,
  feil        text,
  tokens_inn  int not null default 0,
  tokens_ut   int not null default 0,
  kost_usd    numeric(10,5) not null default 0
);
alter table innsamling.live_ko enable row level security;
create index if not exists live_ko_apne on innsamling.live_ko (lagt_inn) where ferdig is null;

-- Ny e-post i innboksen (ikke gammel post innsamleren henter første gang) → køen
create or replace function innsamling.live_legg_i_ko() returns trigger
language plpgsql security definer set search_path to '' as $$
begin
  if new.rolle = 'innboks' and new.behandlet_at is null and new.dato > now() - interval '1 day' then
    insert into innsamling.live_ko (epost_id) values (new.id) on conflict do nothing;
  end if;
  return new;
end $$;
drop trigger if exists live_ko_inn on innsamling.epost;
create trigger live_ko_inn after insert on innsamling.epost for each row execute function innsamling.live_legg_i_ko();

-- Vekk epost-live (bare når køen har noe)
create or replace function innsamling.live_vekk() returns bigint
language sql security definer set search_path to '' as $$
  select net.http_post(
    url := 'https:/'||'/oqdjxiokzjepznvhbvkn.supabase.co/functions/v1/epost-live',
    headers := jsonb_build_object('content-type','application/json',
      'x-innsamler', (select decrypted_secret from vault.decrypted_secrets where name = 'innsamler_nokkel')),
    body := '{}'::jsonb, timeout_milliseconds := 150000)
  where exists (select 1 from innsamling.live_ko where ferdig is null and forsok < 3
                  and (startet is null or startet < now() - interval '5 minutes'));
$$;

-- Hent neste e-post fra køen (én om gangen, låst så to kjøringer ikke tar samme)
create or replace function innsamling.live_hent() returns text
language sql security definer set search_path to '' as $$
  update innsamling.live_ko k set startet = now(), forsok = k.forsok + 1
  where k.epost_id = (select epost_id from innsamling.live_ko
                      where ferdig is null and forsok < 3
                        and (startet is null or startet < now() - interval '5 minutes')
                        -- vent på teksten fra vedleggene (innsamleren leser dem etter e-posten), høyst 30 min
                        and (lagt_inn < now() - interval '30 minutes' or not exists (
                              select 1 from innsamling.vedlegg v where v.epost_id = live_ko.epost_id and v.tekst_status is null))
                      order by lagt_inn limit 1 for update skip locked)
  returning k.epost_id;
$$;

-- Innsamleren: «hent igjen»-flagg, så et vekk fra lytteren mens en runde pågår ikke går tapt
alter table innsamling.status add column if not exists igjen boolean not null default false;

-- Lytteren vekker nå også innsamleren (bare e-post), ikke bare Brev-varslene
create or replace function public.brev_lytter_vekk(p_nokkel text) returns void
language plpgsql security definer set search_path to 'public', 'vault', 'extensions' as $$
begin
  perform brev_lytter_sjekk(p_nokkel);
  update brev_push_laas set lytter_sist = now() where id = 1;
  perform net.http_post(
    url := 'https:/'||'/oqdjxiokzjepznvhbvkn.supabase.co/functions/v1/brev-push',
    headers := jsonb_build_object('content-type','application/json','x-brev-push',
      (select decrypted_secret from vault.decrypted_secrets where name='brev_push_cron')),
    body := '{"kilde":"lytter"}'::jsonb, timeout_milliseconds := 55000);
  -- E-post live (Tor 17.12.2026)
  update innsamling.status set igjen = true where id = 1;
  perform innsamling.kjor(array['epost']);
end $$;

-- Sikkerhetsnett: tar køen hvert 5. minutt hvis noe ble liggende (koster ingenting når køen er tom)
select cron.unschedule('epost-live') where exists (select 1 from cron.job where jobname = 'epost-live');
select cron.schedule('epost-live', '*/5 * * * *', 'select innsamling.live_vekk()');
