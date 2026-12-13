-- Brev for Windows kan skrive feil til app_feil (Tor 13.12.2026). Bare «windows» lagt til i plattformlista.
alter policy feil_inn on public.app_feil with check (
  app = any (array['gjoreliste','referat','jobb','almanakk','brev','budsjett','hjem','vaner','mote','regnskap','moonbum'])
  and plattform = any (array['ios','mac','android','windows'])
  and octet_length(melding) < 4000
  and octet_length(coalesce(detaljer::text,'')) < 20000);
