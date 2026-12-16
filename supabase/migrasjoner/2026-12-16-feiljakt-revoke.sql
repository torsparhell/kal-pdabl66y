-- Feiljakt 2026-12-16: regnskap_kvittering_sak_sjekk er security definer uten eiersjekk og kunne kjøres av anon.
-- Bare cron (postgres) og regnskap_kvittering_saker() (security definer) kaller den.
revoke execute on function public.regnskap_kvittering_sak_sjekk() from public, anon, authenticated;
