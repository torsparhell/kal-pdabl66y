-- Tors verktøy (Chrome) får skrive feil til app_feil (Tor 17.12.2026)
drop policy feil_inn on public.app_feil;
create policy feil_inn on public.app_feil for insert to anon, authenticated with check (
  app = any (array['gjoreliste','referat','jobb','almanakk','brev','budsjett','hjem','vaner','mote','regnskap','moonbum','tors-verktoy'])
  and plattform = any (array['ios','mac','android','windows','chrome'])
  and octet_length(melding) < 4000 and octet_length(coalesce(detaljer::text,'')) < 20000);
