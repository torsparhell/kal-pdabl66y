-- Fiken-henting når et bilag sendes til Fiken (Tor 17.12.2026: «hent når noe skjer … sjekk allerede etter ett minutt
-- og så evt to min senere, og skriv ned hvor ofte den første sjekken fungerte»).
-- En e-post med vedlegg til <foreningen>@bilag.fiken.no (fra Tor eller Claude) → 1 min etter sending hentes Fiken-innboksen
-- (bare innboksen, ikke hele runden) → 2 min senere: kom bilaget? Nei → hent én gang til og se etter 2 min.
-- Utfallet ligger i innsamling.fiken_bilag_vent (sjekk1_fant / sjekk2_fant) til gjennomgang.

-- Lett henting: bare Fiken-innboksen (fiken.start() henter alt og tar lengre tid)
create or replace function fiken.hent_innboks() returns bigint
language plpgsql security definer set search_path to '' as $$
declare v_runde bigint;
begin
  if exists (select 1 from fiken.runde where status = 'pågår' and startet > now() - interval '30 minutes') then return null; end if;
  insert into fiken.runde default values returning id into v_runde;
  perform fiken.send(v_runde, 'innboks', 'inbox?status=unused&pageSize=100');
  return v_runde;
end $$;

create table if not exists innsamling.fiken_bilag_vent (
  epost_id      text primary key,
  sendt         timestamptz not null,
  oppdaget      timestamptz not null default now(),
  vedlegg       int,
  sjekk1_at     timestamptz not null,
  sjekk1_kjort  timestamptz,
  sjekk1_runde  bigint,
  sjekk1_fant   boolean,
  sjekk2_kjort  timestamptz,
  sjekk2_runde  bigint,
  sjekk2_fant   boolean,
  ferdig        timestamptz
);
alter table innsamling.fiken_bilag_vent enable row level security;

create or replace function innsamling.fiken_bilag_inn() returns trigger
language plpgsql security definer set search_path to '' as $$
begin
  if coalesce(new.til, '') ilike '%bilag.fiken.no%' and coalesce(new.vedlegg_antall, 0) > 0
     and new.dato > now() - interval '1 day' then
    insert into innsamling.fiken_bilag_vent (epost_id, sendt, vedlegg, sjekk1_at)
    values (new.id, new.dato, new.vedlegg_antall, greatest(new.dato + interval '1 minute', now()))
    on conflict do nothing;
  end if;
  return new;
end $$;
drop trigger if exists fiken_bilag_inn on innsamling.epost;
create trigger fiken_bilag_inn after insert on innsamling.epost for each row execute function innsamling.fiken_bilag_inn();

-- Kommer hvert minutt (cron). Et bilag regnes som kommet når Fiken-innboksen har et dokument opprettet etter sendingen.
create or replace function innsamling.fiken_bilag_sjekk() returns void
language plpgsql security definer set search_path to '' as $$
declare r record; fant boolean;
begin
  for r in select * from innsamling.fiken_bilag_vent where ferdig is null order by sendt loop
    fant := exists (select 1 from fiken.innboks i where i.opprettet >= r.sendt - interval '1 minute');
    if r.sjekk1_kjort is null then
      if now() >= r.sjekk1_at then
        update innsamling.fiken_bilag_vent set sjekk1_kjort = now(), sjekk1_runde = fiken.hent_innboks() where epost_id = r.epost_id;
      end if;
    elsif r.sjekk1_fant is null then
      if now() >= r.sjekk1_kjort + interval '2 minutes' then
        if fant then
          update innsamling.fiken_bilag_vent set sjekk1_fant = true, ferdig = now() where epost_id = r.epost_id;
        else
          update innsamling.fiken_bilag_vent set sjekk1_fant = false, sjekk2_kjort = now(), sjekk2_runde = fiken.hent_innboks()
           where epost_id = r.epost_id;
        end if;
      end if;
    elsif now() >= r.sjekk2_kjort + interval '2 minutes' then
      update innsamling.fiken_bilag_vent set sjekk2_fant = fant, ferdig = now() where epost_id = r.epost_id;
    end if;
  end loop;
end $$;

select cron.unschedule('fiken-bilag-vent') where exists (select 1 from cron.job where jobname = 'fiken-bilag-vent');
select cron.schedule('fiken-bilag-vent', '* * * * *',
  'select innsamling.fiken_bilag_sjekk() where exists (select 1 from innsamling.fiken_bilag_vent where ferdig is null)');

-- Sendt e-post (også til Fiken) ses bare når innsamleren kjører – lytteren følger innboksene.
-- Ekstra e-postrunde hvert 5. minutt (ingen KI, bare IMAP), så et bilag til Fiken oppdages raskt.
select cron.unschedule('innsamler-epost') where exists (select 1 from cron.job where jobname = 'innsamler-epost');
select cron.schedule('innsamler-epost', '2-59/5 * * * *', $c$select innsamling.kjor(array['epost'])$c$);
