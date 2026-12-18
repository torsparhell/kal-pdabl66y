-- Haiku på forhånd i Brev for Windows (Tor 18.12.2026: «når jeg trykker Haiku så er allerede det forslaget der»).
-- Hver ny e-post som e-post live ikke har sortert bort på faste regler, sendes til brev-si med Haiku. Svaret lagres
-- i brev_si (forhand = true) og gis med en gang når Tor trykker Haiku uten å si noe. Kjørt med apply_migration
-- «brev_si_forhand». Angre: select cron.unschedule('brev-si-forhand'); (brev-si spør da Haiku som før).
alter table public.brev_si add column if not exists forhand boolean not null default false;
create index if not exists brev_si_forhand_mid on public.brev_si (message_id) where forhand;

create table if not exists innsamling.brev_si_forhand_ko (
  epost_id text primary key,
  sendt    timestamptz not null default now()
);
alter table innsamling.brev_si_forhand_ko enable row level security;

insert into public.ki_grense (funksjon, maks_time, maks_dogn, notat)
values ('brev-si-forhand', 60, 300, 'Haiku-forslag til Brev for Windows lages på forhånd')
on conflict (funksjon) do nothing;

-- Høyst 6 om gangen, bare e-post fra siste døgn som live er ferdig med (ikke faste regler), én gang per e-post
create or replace function innsamling.brev_si_forhand() returns int
language plpgsql security definer set search_path to '' as $$
declare n int := 0; r record;
begin
  for r in
    select k.epost_id from innsamling.live_ko k
    join innsamling.epost e on e.id = k.epost_id
    where k.ferdig is not null and k.ferdig > now() - interval '1 day' and coalesce(k.steg, '') <> 'regel'
      and e.message_id is not null
      and not exists (select 1 from innsamling.brev_si_forhand_ko f where f.epost_id = k.epost_id)
    order by k.ferdig desc limit 6
  loop
    insert into innsamling.brev_si_forhand_ko (epost_id) values (r.epost_id) on conflict do nothing;
    perform net.http_post(
      url := 'https:/'||'/oqdjxiokzjepznvhbvkn.supabase.co/functions/v1/brev-si',
      headers := jsonb_build_object('content-type','application/json',
        'x-innsamler', (select decrypted_secret from vault.decrypted_secrets where name = 'innsamler_nokkel')),
      body := jsonb_build_object('forhand', true, 'epost_id', r.epost_id), timeout_milliseconds := 100000);
    n := n + 1;
  end loop;
  return n;
end $$;

select cron.schedule('brev-si-forhand', '1-59/2 * * * *', 'select innsamling.brev_si_forhand()');

-- Samme kveld («gjenbruk kontekst»): konteksten fra forhånds-kjøringen lagres, så det Tor sier i mikrofonen slipper
-- oppslagene. Kjørt med apply_migration «brev_si_kontekst».
alter table public.brev_si add column if not exists kontekst text;
