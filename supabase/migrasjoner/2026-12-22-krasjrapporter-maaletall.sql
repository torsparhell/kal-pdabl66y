-- Ytelse 22.12.2026 (feiljakt 2026-12-22-yt-felles-05): appene sender nå også måletallene fra MetricKit (oppstartstid,
-- hengetid, rullehakk, avslutninger i bakgrunnen) til krasjrapporter, med data.type = 'metrikk'.
-- 1) Policyen krasj_inn: NØYAKTIG teksten som gjelder i databasen fra 22.12.2026 kl. 03:05 (samme som
--    2026-12-22-krasj-fartsgrense-og-apper.sql + appnavnene som manglet: gjoreliste-mac, regnskap, mote, loft, handle –
--    de ble avvist stille før, derfor hadde de ingen krasjrapporter). Jobb er IKKE med: Jobb sender ingenting til
--    Tors server (Tor 22.12.2026), verken krasj eller måletall. Taket på 150 kB og lengdegrensene står.
--    Endrer du lista: ta med alt som står her – en kortere liste overskriver de andre appene.
-- 2) Måletall beholdes i 30 dager (ett sett per app og enhet i døgnet), så tabellen ikke vokser.
-- Fartsgrensa (triggeren krasjrapporter_fartsgrense) røres ikke her.
drop policy if exists krasj_inn on public.krasjrapporter;
create policy krasj_inn on public.krasjrapporter for insert to anon, authenticated
with check (
  app = any (array['gjoreliste','gjoreliste-mac','referat','almanakk','brev','budsjett','hjem','vaner','regnskap','mote','loft','handle','hard75','symptomer'])
  and plattform = any (array['ios','mac','android'])
  and octet_length(data::text) < 150000
  and octet_length(coalesce(versjon,'')) < 200
  and octet_length(coalesce(enhet,'')) < 200
);
select cron.schedule('krasj-metrikk-rydd', '29 3 * * *',
  $$delete from public.krasjrapporter where data->>'type' = 'metrikk' and opprettet < now() - interval '30 days'$$);
