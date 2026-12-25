-- Tor 25.12.2026: e-posten trengs ikke. Lenken til en ny app kommer i chatten, som nå kan åpne lenker.
-- Angre: kjør 2026-12-24-elisabeth_ny_app_epost.sql på nytt.
drop trigger if exists elisabeth_ny_app_epost on public.elisabeth_apper;
drop function if exists public.elisabeth_ny_app_epost();
