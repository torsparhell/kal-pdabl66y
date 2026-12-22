-- Appen Spill (22.12.2026) får sende krasjrapporter, som de andre appene. Bare navnet «spill» er lagt til i lista.
alter policy krasj_inn on public.krasjrapporter with check (
  app = any (array['gjoreliste','gjoreliste-mac','referat','almanakk','brev','budsjett','hjem','vaner','regnskap','mote','loft','handle','hard75','symptomer','spill'])
  and plattform = any (array['ios','mac','android'])
  and octet_length(data::text) < 150000
  and octet_length(coalesce(versjon, '')) < 200
  and octet_length(coalesce(enhet, '')) < 200);
