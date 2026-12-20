-- Feiljakt 20.12.2026: to hull i tilgangen (kjørt i databasen samme dag).
-- 1. regnskap_kurs_linje_til_kjop kunne kalles uten innlogging (sjekken slapp gjennom auth.uid() is null).
--    Appen kaller den innlogget; lesefunksjonen kaller den som eier.
revoke execute on function public.regnskap_kurs_linje_til_kjop(bigint, bigint) from public, anon;
-- 2. Viewet regnskap_hent_status leste hentingsloggen forbi RLS (bare tall og klokkeslett, men åpent for alle).
alter view public.regnskap_hent_status set (security_invoker = true);
