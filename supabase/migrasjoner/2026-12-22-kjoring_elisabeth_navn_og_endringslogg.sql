-- Sluttkontroll 22.12.2026 (2026-12-22-slutt-tilgang-2 og -3).
-- 1) trening_navn (navnene i Løft-delingen, også Elisabeths) ble laget etter at rollen kjoring kom, og arvet lesetilgang
--    fra standardrettighetene. Ingen kjøring bruker tabellen.
revoke all on public.trening_navn from kjoring;
-- 2) Kjøringene kunne skrive rett i endringsloggen (angre-loggen, og det som skiller Tor fra Claude). Loggen fylles av
--    triggeren logg_endring(), som har egne rettigheter, så kjøringene trenger bare å lese.
revoke insert, update on public.endringslogg from kjoring;
