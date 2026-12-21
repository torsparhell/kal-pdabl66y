-- Fartsgrense for anonyme feilmeldinger i app_feil (kodegjennomgang 21.12.2026, gk-chrome-14).
-- Før: bare 100 i alt per 10 min. Nå også 30 per app per 10 min og 1000 i døgnet i alt.
-- Lagt inn direkte i databasen 21.12.2026; fila er fasit for hva som ble gjort.
CREATE OR REPLACE FUNCTION public.app_feil_fartsgrense()
 RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path TO ''
AS $function$
begin
  if coalesce(auth.role(), 'anon') = 'anon' then
    if (select count(*) from public.app_feil f where f.tid > now() - interval '10 minutes') >= 100
       or (select count(*) from public.app_feil f where f.app = new.app and f.tid > now() - interval '10 minutes') >= 30
       or (select count(*) from public.app_feil f where f.tid > now() - interval '1 day') >= 1000 then
      raise exception 'For mange feilmeldinger akkurat nå' using errcode = '54000';
    end if;
  end if;
  return new;
end $function$;
