-- Ytelse 22.12.2026 (feiljakt 2026-12-22-yt-felles-05): appene sender nå også måletallene fra MetricKit (oppstartstid,
-- hengetid, rullehakk, avslutninger i bakgrunnen) til krasjrapporter, med data.type = 'metrikk'.
-- 1) Policyen slapp bare inn åtte appnavn, så Regnskap, Møter, Løft, Handle og Gjøreliste for Mac ble avvist stille
--    (derfor hadde de ingen krasjrapporter). Alle appnavnene appene bruker i Krasjrapport.start er nå med.
-- 2) Jobb sender aldri måletall (personvernløftet i jobb-ios/Jobb/Personvern.swift): avvises også her.
-- 3) Måletall beholdes i 30 dager (ett sett per app og enhet i døgnet), så tabellen ikke vokser.
drop policy if exists krasj_inn on public.krasjrapporter;
create policy krasj_inn on public.krasjrapporter for insert to anon, authenticated
with check (
  app = any (array['gjoreliste','gjoreliste-mac','referat','jobb','almanakk','brev','budsjett','hjem','vaner',
                   'regnskap','mote','loft','handle'])
  and plattform = any (array['ios','mac','android'])
  and octet_length(data::text) < 400000
  and not (app = 'jobb' and coalesce(data->>'type','') = 'metrikk')
);
select cron.schedule('krasj-metrikk-rydd', '29 3 * * *',
  $$delete from public.krasjrapporter where data->>'type' = 'metrikk' and opprettet < now() - interval '30 days'$$);
