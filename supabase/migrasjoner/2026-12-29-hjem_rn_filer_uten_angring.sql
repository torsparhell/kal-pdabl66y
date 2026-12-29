-- Tor 29.12.2026 («Ja gjør det»): kodefilene til Hjem (hjem_rn_filer, ca. 1 MB per utgave) logges ikke i endringsloggen og tas ikke med i øyeblikksbildene.
-- Kilden er hjem-rn/ på GitHub, og hjem-rn-kode.yml legger dem ut på nytt. hjem_innstillinger (data og hvilken utgave som gjelder) kan fortsatt angres.
do $m$
declare d text; ny text;
begin
  d := pg_get_functiondef('backup.koble_vern()'::regprocedure);
  ny := replace(d, '''regnskap_uten_betaling'')', '''regnskap_uten_betaling'', ''hjem_rn_filer'')');
  if ny = d then raise exception 'koble_vern: fant ikke stedet'; end if;
  execute ny;
  d := pg_get_functiondef('backup.ta_oyeblikk(text,text)'::regprocedure);
  ny := replace(d, '(''endringslogg'', ''elisabeth_husk'', ''elisabeth_ikoner'')', '(''endringslogg'', ''elisabeth_husk'', ''elisabeth_ikoner'', ''hjem_rn_filer'')');
  if ny = d then raise exception 'ta_oyeblikk: fant ikke stedet'; end if;
  execute ny;
end $m$;
drop trigger if exists hjem_rn_filer_logg on public.hjem_rn_filer;
drop trigger if exists hjem_rn_filer_truncvern on public.hjem_rn_filer;
delete from public.endringslogg where tabell = 'hjem_rn_filer';
delete from backup.oyeblikk where tabell = 'hjem_rn_filer';
