-- Sikkerhetsprøvene 22.12.2026: regnskap_ki_sjekk_grunnlag sto åpen for alle etter at den ble laget på nytt samme morgen
-- (drop + create gir tilbake standardrettighetene: alle kan kjøre den). Brukes bare av kjøringene og regnskap-live.
-- Ingen kall utenfra i API-loggen siste døgn. Lærdom: «create or replace» beholder rettighetene, «drop + create» gjør det ikke.
revoke execute on function public.regnskap_ki_sjekk_grunnlag(timestamptz, bigint) from public, anon, authenticated;
grant execute on function public.regnskap_ki_sjekk_grunnlag(timestamptz, bigint) to service_role, kjoring;
