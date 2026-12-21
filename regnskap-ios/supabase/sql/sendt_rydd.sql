-- Feiljakt 2026-12-13-regnskap-sender-skjult: vedlegg som ble stående som «sender» etter tidsavbrudd/5xx var
-- skjult for godt. Hvert 10. minutt (cron regnskap-sendt-rydd): kom fila fram i Fiken-innboksen → «sendt til innboksen»,
-- ellers «sending uvisst». Rader med «sending uvisst» vises igjen i Regnskap (koble/bilag_info/data/bilagsok) og kan sendes på nytt.
-- Feiljakt 16.12.2026: bokforKjop og slettInnboks fjerner fila fra fiken.innboks når den er brukt. Ligger en fil
-- med samme navn på NØYAKTIG ETT kjøp i Fiken de siste 120 dagene før sendingen, kom sendingen fram og ble bokført – da er
-- den ikke «uvisst». Navnet sammenlignes uten store bokstaver, æøå og tegn (Fiken får filnavnet i Latin-1-trygg form).
-- Teksten er hentet uendret fra databasen 22.12.2026 (feiljakt 2026-12-22-fe-regnskap-06).
CREATE OR REPLACE FUNCTION public.regnskap_sendt_rydd()
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'fiken'
AS $function$
declare n int := 0;
begin
  update regnskap_sendt s
     set svar = case
       when exists (select 1 from fiken.innboks i
                     where (i.filnavn = s.filnavn or i.navn = s.filnavn)
                       and coalesce(i.opprettet::timestamptz, i.forst_sett::timestamptz) >= s.sendt_at - interval '5 minutes')
         then 'sendt til innboksen'
       when (select count(distinct k.purchase_id) from fiken.kjop k, jsonb_array_elements(coalesce(k.data->'purchaseAttachments', '[]'::jsonb)) a
                     where k.purchase_id is not null
                       and regexp_replace(replace(replace(replace(lower(a->>'filename'), 'æ', 'ae'), 'ø', 'o'), 'å', 'a'), '[^a-z0-9]', '', 'g')
                         = regexp_replace(replace(replace(replace(lower(s.filnavn), 'æ', 'ae'), 'ø', 'o'), 'å', 'a'), '[^a-z0-9]', '', 'g')
                       and coalesce(s.filnavn, '') <> ''
                       and k.dato >= (s.sendt_at - interval '120 days')::date) = 1
         then 'sendt til innboksen'
       else 'sending uvisst' end
   where s.svar = 'sender' and s.sendt_at < now() - interval '15 minutes';
  get diagnostics n = row_count;
  return n;
end $function$;
revoke all on function public.regnskap_sendt_rydd() from public, anon, authenticated;
-- select cron.schedule('regnskap-sendt-rydd', '*/10 * * * *', 'select public.regnskap_sendt_rydd()');
