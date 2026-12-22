-- Registreringen av en ny maskin for e-postkopien er åpen i 1 time, ikke 30 dager (slutt-tilgang-4, 22.12.2026). Kjørt 22.12.
create or replace function public.epostkopi_apne() returns void language sql set search_path to 'public', 'pg_temp' as $function$
  update feiljakt_status set oppdatert = now(),
    verdi = (verdi - 'nokkel_sha') || jsonb_build_object('apen_til', now() + interval '1 hour') where id = 'epostkopi';
$function$;
update feiljakt_status set verdi = verdi || jsonb_build_object('apen_til', now()) where id='epostkopi' and verdi ? 'nokkel_sha';
