-- sik-supabase-2 og fe-felles-1 (gjennomgangene 22.12.2026). Migreringen heter krasj_fartsgrense_og_apper.
-- Gamle tekster: backup.config_arkiv «app_feil_fartsgrense-for-20261222».
--
-- 1) krasjrapporter tok 400 kB per rad uten innlogging og uten fartsgrense (hver rad kopieres også til endringslogg).
--    Nå, for alle andre enn Tor selv og tjenestenøkkelen:
--      høyst 20 rapporter per 10 min i alt, 8 per app per 10 min, 60 i døgnet,
--      høyst 3 MB i døgnet, og ingen nye når tabellen har 15 MB rapporter liggende.
--    Feilkode 54000 gir svar 500, så appen beholder rapporten og prøver igjen neste gang (4xx ville slettet den).
create or replace function public.krasjrapporter_fartsgrense()
 returns trigger language plpgsql security definer set search_path to ''
as $function$
declare ny_storrelse bigint := octet_length(coalesce(new.data::text, ''));
begin
  if coalesce(auth.role(), 'anon') <> 'service_role' and not coalesce(public.is_owner(), false) then
    if (select count(*) from public.krasjrapporter k where k.opprettet > now() - interval '10 minutes') >= 20
       or (select count(*) from public.krasjrapporter k where k.app = new.app and k.opprettet > now() - interval '10 minutes') >= 8
       or (select count(*) from public.krasjrapporter k where k.opprettet > now() - interval '1 day') >= 60
       or (select coalesce(sum(octet_length(k.data::text)), 0) from public.krasjrapporter k where k.opprettet > now() - interval '1 day') + ny_storrelse > 3000000
       or (select coalesce(sum(pg_column_size(k.data)), 0) from public.krasjrapporter k) > 15000000 then
      raise exception 'For mange krasjrapporter akkurat nå' using errcode = '54000';
    end if;
    -- Tidspunktet settes av databasen, så grensene ikke kan omgås med en oppdiktet dato.
    new.opprettet := now();
  end if;
  return new;
end $function$;
revoke all on function public.krasjrapporter_fartsgrense() from public, anon, authenticated;

drop trigger if exists krasjrapporter_fartsgrense on public.krasjrapporter;
create trigger krasjrapporter_fartsgrense before insert on public.krasjrapporter
  for each row execute function public.krasjrapporter_fartsgrense();

create index if not exists krasjrapporter_opprettet_idx on public.krasjrapporter (opprettet);

-- 2) Appnavnene som faktisk sendes (fe-felles-1): Løft («loft», iPhone og Android), Møter («mote»), Regnskap
--    («regnskap»), Gjøreliste Mac («gjoreliste-mac»), Handle («handle»), 75 Hard («hard75») og Symptomer («symptomer»)
--    ble avvist og slettet stille på enheten. Ingen andre navn er lagt til. Taket per rapport er senket fra 400 kB
--    til 150 kB (største som har kommet er 33 kB; Android kutter stakken ved 60 000 tegn), og versjon og enhet har
--    fått en lengdegrense (de var uten).
alter policy krasj_inn on public.krasjrapporter with check (
  app = any (array['gjoreliste','referat','jobb','almanakk','brev','budsjett','hjem','vaner',
                   'loft','mote','regnskap','gjoreliste-mac','handle','hard75','symptomer'])
  and plattform = any (array['ios','mac','android'])
  and octet_length(data::text) < 150000
  and octet_length(coalesce(versjon, '')) < 200
  and octet_length(coalesce(enhet, '')) < 200);

-- 3) app_feil (fartsgrensen fra 21.12) hadde to hull:
--    a) Den telte på «tid», som appene sender selv. Med en gammel dato i «tid» telte ingen av grensene.
--       Ny kolonne «mottatt», som databasen setter, og grensene teller på den. «tid» er urørt (når feilen skjedde).
--    b) 1000 rader à 24 kB var 24 MB i døgnet. Nå også høyst 3 MB i døgnet (største døgn til nå: 14 rader, 10 kB).
--    «handle» er lagt til i feil_inn (appen sender det navnet), og versjon og sted har fått lengdegrense.
alter table public.app_feil add column if not exists mottatt timestamptz;
update public.app_feil set mottatt = coalesce(tid, now()) where mottatt is null;
alter table public.app_feil alter column mottatt set default now();
alter table public.app_feil alter column mottatt set not null;
create index if not exists app_feil_mottatt_idx on public.app_feil (mottatt);

create or replace function public.app_feil_fartsgrense()
 returns trigger language plpgsql security definer set search_path to ''
as $function$
begin
  -- Anonyme innsendinger (appene og Chrome-utvidelsen med den offentlige nøkkelen):
  -- høyst 100 i alt per 10 min, 30 per app per 10 min (én app i løkke stenger ikke de andre ute),
  -- og 1000 i døgnet i alt (kodegjennomgang 21.12.2026, gk-chrome-14). 22.12.2026: også høyst 3 MB i døgnet,
  -- og alt telles på «mottatt» (satt her), ikke på «tid» som avsenderen velger selv.
  if coalesce(auth.role(), 'anon') = 'anon' then
    new.mottatt := now();
    if (select count(*) from public.app_feil f where f.mottatt > now() - interval '10 minutes') >= 100
       or (select count(*) from public.app_feil f where f.app = new.app and f.mottatt > now() - interval '10 minutes') >= 30
       or (select count(*) from public.app_feil f where f.mottatt > now() - interval '1 day') >= 1000
       or (select coalesce(sum(octet_length(coalesce(f.melding, '')) + octet_length(coalesce(f.detaljer::text, ''))), 0)
             from public.app_feil f where f.mottatt > now() - interval '1 day')
          + octet_length(coalesce(new.melding, '')) + octet_length(coalesce(new.detaljer::text, '')) > 3000000 then
      raise exception 'For mange feilmeldinger akkurat nå' using errcode = '54000';
    end if;
  end if;
  return new;
end $function$;

alter policy feil_inn on public.app_feil with check (
  app = any (array['gjoreliste','referat','jobb','almanakk','brev','budsjett','hjem','vaner','mote','regnskap',
                   'moonbum','tors-verktoy','loft-tor','loft','hard75','symptomer','handle'])
  and plattform = any (array['ios','mac','android','windows','chrome'])
  and octet_length(melding) < 4000
  and octet_length(coalesce(detaljer::text, '')) < 20000
  and octet_length(coalesce(versjon, '')) < 200
  and octet_length(coalesce(sted, '')) < 500);
