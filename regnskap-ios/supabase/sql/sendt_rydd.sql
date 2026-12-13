-- Feiljakt 2026-12-13-regnskap-sender-skjult: vedlegg som ble stående som «sender» etter tidsavbrudd/5xx var
-- skjult for godt. Hvert 10. minutt (cron regnskap-sendt-rydd): kom fila fram i Fiken-innboksen → «sendt til innboksen»,
-- ellers «sending uvisst». Rader med «sending uvisst» vises igjen i Regnskap (koble/bilag_info/data/bilagsok) og kan sendes på nytt.
create or replace function public.regnskap_sendt_rydd() returns int
language plpgsql security definer set search_path = public, fiken as $$
declare n int := 0;
begin
  update regnskap_sendt s
     set svar = case when exists (select 1 from fiken.innboks i
                                   where (i.filnavn = s.filnavn or i.navn = s.filnavn)
                                     and coalesce(i.opprettet::timestamptz, i.forst_sett::timestamptz) >= s.sendt_at - interval '5 minutes')
                     then 'sendt til innboksen' else 'sending uvisst' end
   where s.svar = 'sender' and s.sendt_at < now() - interval '15 minutes';
  get diagnostics n = row_count;
  return n;
end $$;
revoke all on function public.regnskap_sendt_rydd() from public, anon, authenticated;
-- select cron.schedule('regnskap-sendt-rydd', '*/10 * * * *', 'select public.regnskap_sendt_rydd()');
