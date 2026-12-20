-- brev-push loggførte «DELETE requires a WHERE clause» hvert minutt siden 17.12.2026 (pg_safeupdate stopper DELETE uten WHERE).
-- Følgen: varsler ble aldri fjernet på de andre enhetene, og «innboks endret» nådde aldri iPhone/Mac. Rettet 20.12.2026.
do $$ declare d text; begin
  d := replace(pg_get_functiondef('public.brev_innboks_endret_hent(text)'::regprocedure), 'delete from public.brev_innboks_endret returning', 'delete from public.brev_innboks_endret where true returning');
  execute d;
  d := replace(pg_get_functiondef('public.brev_varsel_fjern_hent(text)'::regprocedure), 'delete from public.brev_varsel_fjern returning', 'delete from public.brev_varsel_fjern where true returning');
  execute d;
end $$;
